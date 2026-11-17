"""Audit per-tick locomotion telemetry without mesh reconstruction.

Input: JSON array/JSONL, or console lines beginning groundingDynamics=.
Required fields: time, dt, speed, acceleration, position (or rootPosition).
Optional: target (XYZ or null), desiredSpeed, event, accelerationLimit,
brakingLimit, jerkLimit, arrivalRadius. Units are scene units and seconds.
--check-turns independently differentiates heading and checks the optional
yawVelocity/yawAcceleration angular telemetry (radians and seconds).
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


def wrap_angle(value):
    return math.atan2(math.sin(value), math.cos(value))


def audit_turns(rows, args):
    """Angular continuity is separate from sole locking and visual judgement."""
    result = {'units': 'radians, scene units, and seconds', 'samples': len(rows),
              'maximumYawVelocity': 0., 'maximumYawAcceleration': 0., 'maximumYawJerk': 0.,
              'maximumObservedYawVelocity': 0., 'maximumObservedYawAcceleration': 0.,
              'maximumObservedYawVelocityStep': 0., 'maximumHeadingIntegrationError': 0.,
              'maximumHeadingIntegrationBudgetFraction': 0.,
              'turnStateSamples': {}, 'pivotAngleTravel': 0., 'pivotRootPathLength': 0.,
              'maximumPivotRootSpeed': 0., 'flightAngleTravel': 0., 'bridgeAngleTravel': 0.,
              'brakeAndWaitAngleTravel': 0., 'settledAfterTurningSamples': 0,
              'angularDirectionReversals': 0, 'violations': [],
              'limitations': 'Bounds establish continuity, not natural appearance. Small curved-run steering is allowed; pivot must use grounded walk. Foot twist and cadence need pose telemetry.'}
    previous = None
    measured_previous = None
    saw_turn = False
    for index, row in enumerate(rows):
        if previous is not None and row['time'] < previous['time'] - 1e-6:
            previous, measured_previous, saw_turn = None, None, False
        required = ['heading', 'yawVelocity', 'yawAcceleration', 'turnState']
        missing = [key for key in required if key not in row]
        if missing:
            result['violations'].append({'sample': index, 'time': row['time'], 'reasons': ['missing angular telemetry: ' + ', '.join(missing)]})
            previous, measured_previous = None, None
            continue
        dt = row['dt']
        velocity, acceleration = row['yawVelocity'], row['yawAcceleration']
        assert all(math.isfinite(value) for value in [velocity, acceleration, row['heading']]), 'Non-finite angular telemetry'
        speed_limit = row.get('angularSpeedLimit', args.angular_speed_limit)
        acceleration_limit = row.get('angularAccelerationLimit', args.angular_acceleration_limit)
        jerk_limit = row.get('angularJerkLimit', args.angular_jerk_limit)
        state = row['turnState']
        result['turnStateSamples'][state] = result['turnStateSamples'].get(state, 0) + 1
        result['maximumYawVelocity'] = max(result['maximumYawVelocity'], abs(velocity))
        result['maximumYawAcceleration'] = max(result['maximumYawAcceleration'], abs(acceleration))
        reason = []
        if abs(velocity) > speed_limit + 1e-4:
            reason.append('angular velocity outside configured bound')
        if abs(acceleration) > acceleration_limit + 1e-4:
            reason.append('angular acceleration outside configured bound')
        dedicated = state in ['turnEnter', 'turnStep', 'turnJunction', 'turnHold', 'turnExit']
        pivot = state == 'pivot' or dedicated
        if pivot:
            saw_turn = True
            result['maximumPivotRootSpeed'] = max(result['maximumPivotRootSpeed'], row['speed'])
            if row.get('expectedFlight', False) or row.get('runBlend', 0) > .001 or row.get('gaitTransition', 0) != 0:
                reason.append('pivot began before grounded walk was established')
            if row['speed'] > args.pivot_speed_tolerance:
                reason.append('pivot began before longitudinal braking completed')
        if saw_turn and state == 'none' and row['speed'] == 0 and row['acceleration'] == 0 and velocity == 0 and acceleration == 0:
            result['settledAfterTurningSamples'] += 1
        if previous is not None:
            delta = wrap_angle(row['heading'] - previous['heading'])
            measured = delta / dt
            result['maximumObservedYawVelocity'] = max(result['maximumObservedYawVelocity'], abs(measured))
            integration_error = abs(delta - (velocity + previous['yawVelocity']) * .5 * dt)
            result['maximumHeadingIntegrationError'] = max(result['maximumHeadingIntegrationError'], integration_error)
            # The native turn uses an analytic C2 curve; trapezoidal velocity
            # integration is not exact. If |d²omega/dt²| <= J, its quadrature
            # error is bounded by J*dt³/12, even across a C2 segment boundary.
            # Add Float32 endpoint quantization rather than an arbitrary A*dt².
            step_jerk_limit = max(jerk_limit, previous.get('angularJerkLimit', args.angular_jerk_limit))
            heading_roundoff = 2e-6 + max(1., abs(row['heading']), abs(previous['heading'])) * 2 ** -23
            integration_budget = heading_roundoff + step_jerk_limit * dt ** 3 / 12
            result['maximumHeadingIntegrationBudgetFraction'] = max(result['maximumHeadingIntegrationBudgetFraction'], integration_error / integration_budget)
            if integration_error > integration_budget:
                reason.append('heading displacement disagrees with angular state')
            observed_state_acceleration = abs(velocity - previous['yawVelocity']) / dt
            jerk = abs(acceleration - previous['yawAcceleration']) / dt
            result['maximumYawJerk'] = max(result['maximumYawJerk'], jerk)
            if observed_state_acceleration > acceleration_limit + 1e-3:
                reason.append('observed yaw state changed faster than angular acceleration bound')
            if jerk > jerk_limit + 1e-3:
                reason.append('angular jerk outside configured bound')
            if abs(measured) > speed_limit + 1e-3:
                reason.append('heading changed faster than angular velocity bound')
            if measured_previous is not None:
                step = abs(measured - measured_previous)
                observed_acceleration = step / ((dt + previous['dt']) * .5)
                result['maximumObservedYawVelocityStep'] = max(result['maximumObservedYawVelocityStep'], step)
                result['maximumObservedYawAcceleration'] = max(result['maximumObservedYawAcceleration'], observed_acceleration)
                roundoff = 4e-6 / (min(dt, previous['dt']) ** 2)
                if observed_acceleration > acceleration_limit + max(.01, roundoff):
                    reason.append('heading angular acceleration outside configured bound')
                if measured * measured_previous < 0 and abs(measured) > .001 and abs(measured_previous) > .001:
                    result['angularDirectionReversals'] += 1
            measured_previous = measured
            if pivot:
                result['pivotAngleTravel'] += abs(delta)
                result['pivotRootPathLength'] += length([a - b for a, b in zip(position(row), position(previous))])
            if row.get('expectedFlight', False):
                result['flightAngleTravel'] += abs(delta)
            if row.get('gaitTransition', 0) != 0:
                result['bridgeAngleTravel'] += abs(delta)
            if state in ['brake', 'waitLanding']:
                result['brakeAndWaitAngleTravel'] += abs(delta)
        if reason:
            result['violations'].append({'sample': index, 'time': row['time'], 'turnState': state, 'reasons': reason,
                                         'yawVelocity': velocity, 'yawAcceleration': acceleration})
        previous = row
    if args.require_turn_coverage:
        if result['pivotAngleTravel'] < math.radians(20):
            result['violations'].append({'reasons': ['insufficient pivot coverage (less than 20 degrees)']})
        if result['settledAfterTurningSamples'] == 0:
            result['violations'].append({'reasons': ['no exact settled state observed after turning']})
    result['passed'] = not result['violations']
    return result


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
    if args.check_turns or args.require_turn_coverage:
        result['turns'] = audit_turns(rows, args)
        result['passed'] = result['passed'] and result['turns']['passed']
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
    parser.add_argument('--check-turns', action='store_true', help='Require angular telemetry and audit heading continuity')
    parser.add_argument('--require-turn-coverage', action='store_true', help='Also require a >=20 degree pivot and subsequent exact rest')
    parser.add_argument('--angular-speed-limit', type=float, default=.85)
    parser.add_argument('--angular-acceleration-limit', type=float, default=2.4)
    parser.add_argument('--angular-jerk-limit', type=float, default=12.)
    parser.add_argument('--pivot-speed-tolerance', type=float, default=.025)
    args = parser.parse_args()
    report = audit(args.input, args)
    (args.output or args.input.with_suffix('.dynamics-audit.json')).write_text(json.dumps(report, indent=2) + '\n')
    compact = {key: value for key, value in report.items() if key not in ['violations', 'epochStartSamples', 'streams']}
    if 'turns' in compact:
        compact['turns'] = {key: value for key, value in report['turns'].items() if key != 'violations'}
        compact['turns']['violationCount'] = len(report['turns']['violations'])
        compact['turns']['firstViolations'] = report['turns']['violations'][:10]
    if 'violations' in report:
        compact['violationCount'] = len(report['violations'])
        compact['firstViolations'] = report['violations'][:10]
    if 'streams' in report:
        compact['streamSamples'] = {key: value['samples'] for key, value in report['streams'].items()}
        compact['streamViolationCounts'] = {key: len(value['violations']) for key, value in report['streams'].items()}
        compact['streamTurnViolationCounts'] = {key: len(value['turns']['violations']) for key, value in report['streams'].items() if 'turns' in value}
    print(json.dumps(compact, indent=2))
    raise SystemExit(0 if report['passed'] else 1)
