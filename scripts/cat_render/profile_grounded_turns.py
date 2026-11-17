"""Profile turning cadence and leg correction without repeating mesh audits.

Input is Dense simulator console telemetry, or a dynamics JSON plus --poses
JSON. Results describe observed motion; they do not certify visual naturalness.
"""
import argparse
import json
import math
import statistics
from pathlib import Path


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
        r = {'index': index, 'engineID': d.get('engineID', ''), 'time': d['time'], 'dt': d['dt'],
             'speed': d['speed'], 'pivoting': d.get('turnState') == 'pivot' if 'turnState' in d else d['pivoting'],
             'turnState': d.get('turnState'), 'runBlend': d['runBlend'], 'flight': d['expectedFlight'],
             'transition': d['gaitTransition'], 'maxCorrection': p['maxFootCorrection'],
             'maxFootYaw': p['maxFootYaw'], 'amplitude': p['walkAmplitude'],
             'omega': 0., 'angularAcceleration': None, 'omegaStep': None,
             'headingStep': 0., 'translationStep': 0., 'cycleHz': None, 'landings': 0}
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
            if p['runBlend'] == prevp['runBlend'] == 0 and not p['gaitTransition'] and not prevp['gaitTransition'] and p['rest'] < .99 and prevp['rest'] < .99:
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
        segments.append({'engineID': group[0]['engineID'], 'start': group[0]['time'], 'end': group[-1]['time'],
            'duration': sum(row['dt'] for row in group), 'degrees': math.degrees(sum(row['headingStep'] for row in group)),
            'pathSceneUnits': sum(row['translationStep'] for row in group),
            'maxOmegaRadiansPerSecond': max(abs(row['omega']) for row in group),
            'maxCorrectionSourceUnits': max(row['maxCorrection'] for row in group),
            'maxFootYawDegrees': math.degrees(max(row['maxFootYaw'] for row in group)),
            'stationaryCycleHzMedian': statistics.median(hz) if hz else None,
            'stationaryCycleHzP95': percentile(hz, .95), 'pawLandings': sum(row['landings'] for row in group)})
    cadence_states = {}
    for state in sorted({row['turnState'] or 'legacy' for row in rows}):
        selected = [row for row in rows if (row['turnState'] or 'legacy') == state]
        frequencies = [row['cycleHz'] for row in selected if row['cycleHz'] is not None]
        cadence_states[state] = {'samples': len(selected), 'walkCycleHzMaximum': max(frequencies) if frequencies else None,
            'walkCycleHzP95': percentile(frequencies, .95),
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
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    meta = json.loads(args.metadata.read_text())
    report = profile(records(args.input, 'groundingDynamics='), records(args.poses or args.input, 'groundingAudit='), meta['sourceStride'])
    report['input'] = str(args.input)
    args.output.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({key: value for key, value in report.items() if key not in ['largestOmegaChanges', 'largestWalkingCadences']}, indent=2))
