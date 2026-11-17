"""Profile turning cadence and leg correction without repeating mesh audits.

Input is Dense simulator console telemetry, or a dynamics JSON plus --poses
JSON. Results describe observed motion; they do not certify visual naturalness.
"""
import argparse
import hashlib
import json
import math
import statistics
from pathlib import Path

from turn_response_metrics import attach_scenario_labels, response_events, stop_responses, summarize_responses


def records(path, marker):
    raw = path.read_text()
    try:
        value = json.loads(raw)
        return value if isinstance(value, list) else value['samples']
    except json.JSONDecodeError:
        result = []
        for line in raw.splitlines():
            if marker in line:
                result.append(json.JSONDecoder().raw_decode(line.split(marker, 1)[1])[0])
        return result


def percentile(values, fraction):
    if not values:
        return None
    data = sorted(values)
    p = fraction * (len(data) - 1)
    lo, mix = int(p), p % 1
    return data[lo] * (1 - mix) + data[min(lo + 1, len(data) - 1)] * mix


def length(values):
    return math.sqrt(sum(value * value for value in values))


def profile(physics, poses, stride):
    by_time = {(row.get('engineID', ''), row['time']): row for row in poses}
    rows, previous = [], None
    for index, d in enumerate(physics):
        p = by_time.get((d.get('engineID', ''), d['time']))
        assert p is not None, 'Dense pose and physics sample clocks must match'
        dedicated = d.get('turnState') in ['turnEnter', 'turnStep', 'turnJunction', 'turnHold', 'turnExit']
        r = {'index': index, 'engineID': d.get('engineID', ''), 'time': d['time'], 'dt': d['dt'],
             'speed': d['speed'], 'pivoting': (d.get('turnState') == 'pivot' or dedicated) if 'turnState' in d else d['pivoting'],
             'dedicatedTurn': dedicated,
             'turnState': d.get('turnState'), 'runBlend': d['runBlend'], 'flight': d['expectedFlight'],
             'transition': d['gaitTransition'], 'maxCorrection': p['maxFootCorrection'],
             'maxFootYaw': p['maxFootYaw'], 'amplitude': p['walkAmplitude'],
             'omega': 0., 'angularAcceleration': None, 'omegaStep': None,
             'headingStep': 0., 'translationStep': 0., 'cycleHz': None, 'dedicatedTurnCycleHz': None, 'landings': 0}
        if previous and previous.get('engineID', '') == d.get('engineID', '') and 0 < d['time'] - previous['time'] <= .1:
            before = rows[-1]
            delta = math.atan2(math.sin(d['heading'] - previous['heading']), math.cos(d['heading'] - previous['heading']))
            r['headingStep'] = delta
            r['omega'] = delta / d['dt']
            if before.get('hasPrevious'):
                r['omegaStep'] = r['omega'] - before['omega']
                r['angularAcceleration'] = r['omegaStep'] / ((d['dt'] + previous['dt']) * .5)
            r['hasPrevious'] = True
            r['translationStep'] = length([a - b for a, b in zip(d['position'], previous['position'])])
            prevp = by_time[(previous.get('engineID', ''), previous['time'])]
            if dedicated and p.get('dedicatedTurnBlend', 0) > .001 and prevp.get('dedicatedTurnBlend', 0) > .001 and p.get('dedicatedTurnSide') == prevp.get('dedicatedTurnSide'):
                advance = (p['dedicatedTurnPhase'] - prevp['dedicatedTurnPhase']) % 1
                if advance < .2:
                    r['dedicatedTurnCycleHz'] = advance / d['dt']
            if not dedicated and not before['dedicatedTurn'] and p['runBlend'] == prevp['runBlend'] == 0 and not p['gaitTransition'] and not prevp['gaitTransition'] and p['rest'] < .99 and prevp['rest'] < .99:
                advance = (p['phaseDistance'] - prevp['phaseDistance']) % stride
                # A phase reset to rest is not one accelerated cycle.
                if advance < stride * .2:
                    r['cycleHz'] = advance / stride / d['dt']
            r['landings'] = sum(p['anchors'][name]['planted'] and not prevp['anchors'][name]['planted'] for name in p['anchors'])
        rows.append(r)
        previous = d
    groups, current = [], []
    for row in rows:
        if row['pivoting']:
            if current and current[-1]['engineID'] != row['engineID']:
                groups.append(current)
                current = []
            current.append(row)
        elif current:
            groups.append(current)
            current = []
    if current:
        groups.append(current)
    segments = []
    for group in groups:
        hz = [row['cycleHz'] for row in group if row['speed'] < .025 and row['cycleHz'] is not None]
        native_hz = [row['dedicatedTurnCycleHz'] for row in group if row['dedicatedTurnCycleHz'] is not None and row['dedicatedTurnCycleHz'] > 0]
        segments.append({'engineID': group[0]['engineID'], 'start': group[0]['time'], 'end': group[-1]['time'],
            'duration': sum(row['dt'] for row in group), 'degrees': math.degrees(sum(row['headingStep'] for row in group)),
            'pathSceneUnits': sum(row['translationStep'] for row in group),
            'maxOmegaRadiansPerSecond': max(abs(row['omega']) for row in group),
            'maxCorrectionSourceUnits': max(row['maxCorrection'] for row in group),
            'maxFootYawDegrees': math.degrees(max(row['maxFootYaw'] for row in group)),
            'stationaryCycleHzMedian': statistics.median(hz) if hz else None,
            'stationaryCycleHzP95': percentile(hz, .95),
            'dedicatedTurnActiveCycleHzMedian': statistics.median(native_hz) if native_hz else None,
            'pawLandings': sum(row['landings'] for row in group)})
    cadence_states = {}
    for state in sorted({row['turnState'] or 'legacy' for row in rows}):
        selected = [row for row in rows if (row['turnState'] or 'legacy') == state]
        frequencies = [row['cycleHz'] for row in selected if row['cycleHz'] is not None]
        native_frequencies = [row['dedicatedTurnCycleHz'] for row in selected if row['dedicatedTurnCycleHz'] is not None]
        cadence_states[state] = {'samples': len(selected), 'walkCycleHzMaximum': max(frequencies) if frequencies else None,
            'walkCycleHzP95': percentile(frequencies, .95),
            'dedicatedTurnCycleHzMaximum': max(native_frequencies) if native_frequencies else None,
            'maxCorrectionSourceUnits': max(row['maxCorrection'] for row in selected),
            'maxFootYawDegrees': math.degrees(max(row['maxFootYaw'] for row in selected))}
    return {'samples': len(rows), 'pivotSegments': segments, 'cadenceByTurnState': cadence_states,
        'largestWalkingCadences': sorted([row for row in rows if row['cycleHz'] is not None], key=lambda row: row['cycleHz'], reverse=True)[:12],
        'flightRotationDegrees': math.degrees(sum(abs(row['headingStep']) for row in rows if row['flight'])),
        'bridgeRotationDegrees': math.degrees(sum(abs(row['headingStep']) for row in rows if row['transition'])),
        'turnCorrectionP95SourceUnits': percentile([row['maxCorrection'] for row in rows if abs(row['omega']) > .1], .95),
        'straightCorrectionP95SourceUnits': percentile([row['maxCorrection'] for row in rows if abs(row['omega']) < .01 and row['speed'] > .1], .95),
        'largestOmegaChanges': sorted([row for row in rows if row['omegaStep'] is not None], key=lambda row: abs(row['omegaStep']), reverse=True)[:12],
        'limitations': 'No geometry is reconstructed. Zero floor drift is established by the separate full-paw audit, not by these telemetry values. Cadence/foot yaw describe motion but need visual review.'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('input', type=Path)
    parser.add_argument('--poses', type=Path)
    parser.add_argument('--metadata', type=Path, required=True)
    parser.add_argument('--mesh-report', type=Path, help='Full mesh audit of this exact capture: supplies physical paw clearance')
    parser.add_argument('--scenario-events', type=Path, help='Optional scenario log; its clock is not used for response latency')
    parser.add_argument('--head-response-degrees', type=float, default=2.)
    parser.add_argument('--body-response-degrees', type=float, default=1.)
    parser.add_argument('--foot-clearance', type=float, default=.002, help='Source-independent world scene units')
    parser.add_argument('--alignment-degrees', type=float, default=5.)
    parser.add_argument('--alignment-hold', type=float, default=.2)
    parser.add_argument('--forward-distance', type=float, default=.005)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    meta = json.loads(args.metadata.read_text())
    dynamics = records(args.input, 'groundingDynamics=')
    poses = records(args.poses or args.input, 'groundingAudit=')
    report = profile(dynamics, poses, meta['sourceStride'])
    geometry = None
    if args.mesh_report:
        mesh = json.loads(args.mesh_report.read_text())
        pose_sha = hashlib.sha256((args.poses or args.input).read_bytes()).hexdigest()
        assert mesh['inputSHA256'] == pose_sha, 'Mesh audit belongs to a different pose capture'
        geometry = mesh['records']
    report['responses'] = response_events(dynamics, poses, meta, geometry,
        head_degrees=args.head_response_degrees, body_degrees=args.body_response_degrees,
        clearance=args.foot_clearance, alignment_degrees=args.alignment_degrees,
        alignment_hold=args.alignment_hold, forward_distance=args.forward_distance)
    scenario = [row for row in records(args.scenario_events or args.input, 'agileTurnScenario=')
                if 'step' in row and isinstance(row.get('event'), str)]
    attach_scenario_labels(report['responses'], scenario)
    report['scenarioEvents'] = scenario
    report['responseSummary'] = summarize_responses(report['responses'])
    report['stopResponses'] = stop_responses(dynamics, poses, geometry)
    report['movingStopCoverage'] = sum(event['explicitStopRevision'] and not event['alreadyStoppedAtRequest'] for event in report['stopResponses'])
    report['responseDefinitions'] = {'anticipationLayerChangeDegrees': args.head_response_degrees,
        'anticipationMeasurement': 'Only the additive lead-left/right layer. Dedicated turn poses may also rotate the head/shoulders; this is not total anatomical head angle.',
        'bodyChangeDegrees': args.body_response_degrees, 'physicalFootClearanceSceneUnits': args.foot_clearance,
        'alignmentToleranceDegrees': args.alignment_degrees, 'alignmentHoldSeconds': args.alignment_hold,
        'forwardDistanceSceneUnits': args.forward_distance,
        'timingOrigin': 'Controller targetReceivedTime if present; otherwise first observed target change. Neither is touchscreen end-to-end latency.',
        'censoring': 'Targets replaced/cleared before a threshold or capture end yield null; initial targets without a pre-request baseline are excluded from summaries.',
        'tuningGoals': 'Stationary body response <=.25s; near-180 alignment around 2–2.5s and 6–8 landings are production goals, not biological facts. Moving/airborne retargets are reported separately.'}
    report['input'] = str(args.input)
    report['inputSHA256'] = hashlib.sha256(args.input.read_bytes()).hexdigest()
    args.output.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({key: value for key, value in report.items() if key not in ['largestOmegaChanges', 'largestWalkingCadences', 'responses']}, indent=2))
