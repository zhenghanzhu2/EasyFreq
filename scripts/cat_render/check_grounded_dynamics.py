"""Audit per-tick locomotion telemetry without mesh reconstruction.

Input: JSON array/JSONL, or console lines beginning groundingDynamics=.
Required fields: time, dt, speed, acceleration, position (or rootPosition).
Optional: target (XYZ or null), desiredSpeed, event, accelerationLimit,
brakingLimit, jerkLimit, arrivalRadius. Units are scene units and seconds.
Run each deterministic route at 60, 30, and 15 Hz; sparse half-second morph
logs cannot establish acceleration or jerk bounds.
"""
import argparse
import json
import math
from pathlib import Path


def records(path):
    raw = path.read_text()
    try:
        value = json.loads(raw)
        return value if isinstance(value, list) else value.get('samples', [value])
    except json.JSONDecodeError:
        result = []
        for line in raw.splitlines():
            if 'groundingDynamics=' in line:
                line = line.split('groundingDynamics=', 1)[1]
            elif not line.lstrip().startswith('{'):
                continue
            try:
                result.append(json.JSONDecoder().raw_decode(line.strip())[0])
            except json.JSONDecodeError:
                pass
        return result


def position(row):
    return row.get('position', row.get('rootPosition'))


def length(a):
    return math.sqrt(sum(v * v for v in a))


def audit(path, args):
    rows = records(path)
    identifiers = {str(row['engineID']) for row in rows if 'engineID' in row}
    if identifiers:
        assert all('engineID' in row for row in rows), 'Mixed tagged and untagged engine samples'
        reports = {key: audit_rows([row for row in rows if str(row['engineID']) == key], args, str(path))
                   for key in sorted(identifiers)}
        maxima = ['maximumDt', 'maximumSpeed', 'maximumPositiveAcceleration', 'maximumBrakingAcceleration',
                  'maximumStateJerk', 'maximumObservedSpeedAcceleration', 'maximumStepSpeedError',
                  'maximumGoalPlaneOvershoot']
        result = {key: max(report[key] for report in reports.values()) for key in maxima}
        result.update(input=str(path), samples=len(rows), engineStreams=len(reports),
                      minimumDt=min(report['minimumDt'] for report in reports.values()),
                      units='scene units and seconds', streams=reports,
                      passed=all(report['passed'] for report in reports.values()))
        return result
    return audit_rows(rows, args, str(path))


def audit_rows(rows, args, label):
    assert len(rows) >= 2, 'At least two per-tick dynamics samples are required'
    result = {
        'input': label, 'samples': len(rows), 'units': 'scene units and seconds',
        'minimumDt': float('inf'), 'maximumDt': 0.,
        'maximumSpeed': 0., 'maximumPositiveAcceleration': 0., 'maximumBrakingAcceleration': 0.,
        'maximumStateJerk': 0., 'maximumObservedSpeedAcceleration': 0.,
        'maximumStepSpeedError': 0., 'maximumGoalPlaneOvershoot': 0.,
        'targetChanges': 0, 'arrivals': [], 'violations': [],
        'rigEpochs': 1, 'epochStartSamples': [0],
        'limitations': 'Longitudinal acceleration and target crossing checks; visual gait and animation weights are separate audits.',
    }
    previous = None
    for index, row in enumerate(rows):
        # Switching tabs may recreate the rig and its local monotonic clock.
        # Its initial pose is a new trajectory, not a physical teleport within
        # the previous trajectory. Pauses without a time reset remain one epoch.
        if previous is not None and row['time'] < previous['time'] - 1e-6:
            result['rigEpochs'] += 1
            result['epochStartSamples'].append(index)
            previous = None
        dt = row['dt']
        speed, acceleration = row['speed'], row['acceleration']
        p = position(row)
        assert p is not None and len(p) == 3, 'Missing XYZ position'
        assert all(math.isfinite(v) for v in [dt, speed, acceleration, *p]), 'Non-finite dynamics value'
        assert dt > 0, 'Nonpositive tick duration'
        result['minimumDt'] = min(result['minimumDt'], dt)
        result['maximumDt'] = max(result['maximumDt'], dt)
        result['maximumSpeed'] = max(result['maximumSpeed'], speed)
        result['maximumPositiveAcceleration'] = max(result['maximumPositiveAcceleration'], acceleration)
        result['maximumBrakingAcceleration'] = max(result['maximumBrakingAcceleration'], -acceleration)
        positive_limit = row.get('accelerationLimit', args.acceleration_limit)
        braking_limit = row.get('brakingLimit', args.braking_limit)
        jerk_limit = row.get('jerkLimit', args.jerk_limit)
        reason = []
        if speed < -1e-6:
            reason.append('negative speed')
        if acceleration > positive_limit + 1e-4 or acceleration < -braking_limit - 1e-4:
            reason.append('acceleration outside configured bound')
        if previous is not None:
            old_position = position(previous)
            delta = [a - b for a, b in zip(p, old_position)]
            measured_speed = length(delta) / dt
            speed_error = abs(measured_speed - speed)
            result['maximumStepSpeedError'] = max(result['maximumStepSpeedError'], speed_error)
            jerk = abs(acceleration - previous['acceleration']) / dt
            actual_acceleration = (speed - previous['speed']) / dt
            result['maximumStateJerk'] = max(result['maximumStateJerk'], jerk)
            result['maximumObservedSpeedAcceleration'] = max(result['maximumObservedSpeedAcceleration'], abs(actual_acceleration))
            # A target replacement changes the requested velocity, not the
            # physical state; it must still respect acceleration/jerk bounds.
            if jerk > jerk_limit + 1e-3:
                reason.append('jerk outside configured bound')
            if actual_acceleration > positive_limit + 1e-3 or actual_acceleration < -braking_limit - 1e-3:
                reason.append('observed speed changed faster than acceleration bound')
            if previous.get('target') != row.get('target'):
                result['targetChanges'] += 1
            target = previous.get('target')
            same_target = target is not None and target == row.get('target')
            cleared_target = target is not None and row.get('target') is None
            if same_target or cleared_target:
                to_goal = [a - b for a, b in zip(target, old_position)]
                distance = length(to_goal)
                new_distance = length([a - b for a, b in zip(target, p)])
                if distance > 1e-8:
                    overshoot = max(0., sum(a * b for a, b in zip(delta, to_goal)) / distance - distance)
                    result['maximumGoalPlaneOvershoot'] = max(result['maximumGoalPlaneOvershoot'], overshoot)
                    if overshoot > args.overshoot_tolerance:
                        reason.append('stepped beyond target plane')
                if cleared_target and new_distance <= row.get('arrivalRadius', args.arrival_radius) + .001:
                    arrival = {'sample': index, 'epoch': result['rigEpochs'], 'distance': new_distance,
                               'previousSpeed': previous['speed'], 'speed': speed,
                               'acceleration': acceleration}
                    result['arrivals'].append(arrival)
            # Clip-to-boundary or snap-to-target must not silently disagree
            # with the physical speed. Euler versus trapezoidal integration
            # naturally differs by at most one acceleration step.
            if speed_error > max(positive_limit, braking_limit) * dt + .005:
                reason.append('position displacement disagrees with physical speed')
        if reason:
            result['violations'].append({'sample': index, 'time': row['time'], 'reasons': reason,
                                         'speed': speed, 'acceleration': acceleration})
        previous = row
    result['passed'] = not result['violations']
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('input', type=Path)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--acceleration-limit', type=float, default=.42)
    parser.add_argument('--braking-limit', type=float, default=.60)
    parser.add_argument('--jerk-limit', type=float, default=1.8)
    parser.add_argument('--arrival-radius', type=float, default=.025)
    parser.add_argument('--overshoot-tolerance', type=float, default=.002)
    args = parser.parse_args()
    report = audit(args.input, args)
    (args.output or args.input.with_suffix('.dynamics-audit.json')).write_text(json.dumps(report, indent=2) + '\n')
    compact = {key: value for key, value in report.items() if key not in ['violations', 'epochStartSamples', 'streams']}
    if 'violations' in report:
        compact['violationCount'] = len(report['violations'])
        compact['firstViolations'] = report['violations'][:10]
    if 'streams' in report:
        compact['streamSamples'] = {key: value['samples'] for key, value in report['streams'].items()}
        compact['streamViolationCounts'] = {key: len(value['violations']) for key, value in report['streams'].items()}
    print(json.dumps(compact, indent=2))
    raise SystemExit(0 if report['passed'] else 1)
