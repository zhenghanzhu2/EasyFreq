"""Observed target-to-motion timing, separate from foot-lock correctness.

Times use the engine clock, never the UI/scenario clock. Thresholds describe
production tuning goals, not feline biomechanics. Replaced/cancelled targets
are censored; missing geometry produces null physical-foot measurements.
"""
import math
import statistics


def wrap(angle):
    return math.atan2(math.sin(angle), math.cos(angle))


def norm(values):
    return math.sqrt(sum(value * value for value in values))


def pos(row):
    return row.get('position', row.get('rootPosition'))


def anticipation_layer_angle(pose, metadata):
    left, right = metadata.get('turnLeftKey'), metadata.get('turnRightKey')
    if not left or not right:
        return None
    return (pose['weights'].get(left, 0) - pose['weights'].get(right, 0)) * metadata.get('turnLeadAngleDegrees', 8.)


def response_events(physics, poses, metadata, mesh_records=None, *, head_degrees=2.,
                    body_degrees=1., clearance=.002, alignment_degrees=5.,
                    alignment_hold=.2, forward_distance=.005):
    assert len(physics) == len(poses), 'Response timing requires dense, paired pose/physics samples'
    pose_by_clock = {}
    for index, pose in enumerate(poses):
        key = (pose.get('engineID', ''), pose['time'])
        assert key not in pose_by_clock, 'Duplicate engine clock; separate captures before profiling'
        pose_by_clock[key] = (pose, index)
    if mesh_records is not None:
        assert len(mesh_records) == len(poses), 'Geometry report does not cover the same dense pose capture'
        assert all(abs(record['time'] - pose['time']) < 1e-5 for record, pose in zip(mesh_records, poses)), 'Geometry and pose clocks differ'
    streams = {}
    for row in physics:
        key = (row.get('engineID', ''), row['time'])
        assert key in pose_by_clock, 'Missing dense pose for dynamics tick'
        pose, index = pose_by_clock[key]
        geometry = mesh_records[index] if mesh_records is not None else None
        streams.setdefault(key[0], []).append((row, pose, geometry))
    result = []
    for identifier, stream in streams.items():
        pending = None
        previous = None
        epoch = 0
        for pair in stream:
            row = pair[0]
            if previous is not None and row['time'] <= previous[0]['time']:
                if pending:
                    pending['endReason'] = 'engineClockReset'
                    result.append(pending)
                pending, previous = None, None
                epoch += 1
            target = row.get('target')
            old = previous[0] if previous else None
            changed = old is None or target != old.get('target')
            if old is not None and 'targetRevision' in row:
                changed |= row['targetRevision'] != old.get('targetRevision')
            if changed:
                if pending:
                    pending['endReason'] = 'targetCleared' if target is None else 'targetReplaced'
                    pending['endTime'] = row.get('targetReceivedTime', row['time']) if target is not None else row['time']
                    result.append(pending)
                    pending = None
                if target is not None:
                    explicit_time = row.get('targetReceivedTime')
                    if explicit_time is not None:
                        assert explicit_time <= row['time'] + 1e-5, 'Target timestamp is ahead of engine clock'
                    pending = {'engineID': identifier, 'epoch': epoch,
                        'targetRevision': row.get('targetRevision'), 'target': target,
                        'time': explicit_time if explicit_time is not None else row['time'],
                        'timeOrigin': 'controllerTargetReceivedTime' if explicit_time is not None else 'firstObservedTargetChange',
                        'leftCensored': previous is None,
                        'baseline': previous or pair, 'pairs': [], 'endReason': 'captureEnd'}
            if pending:
                pending['pairs'].append(pair)
            previous = pair
        if pending:
            result.append(pending)
    return [_measure(event, metadata, head_degrees, body_degrees, clearance,
                     alignment_degrees, alignment_hold, forward_distance) for event in result if event['pairs']]


def _measure(event, metadata, head_degrees, body_degrees, clearance, alignment_degrees, hold, forward_distance):
    baseline, baseline_pose, baseline_geometry = event['baseline']
    pairs = event['pairs']
    origin = pos(baseline)
    vector = [a - b for a, b in zip(event['target'], origin)]
    distance = math.hypot(vector[0], vector[2])
    desired = math.atan2(vector[0], vector[2]) if distance > 1e-8 else baseline['heading']
    initial_angle = wrap(desired - baseline['heading'])
    direction = 1 if initial_angle >= 0 else -1
    head_start = anticipation_layer_angle(baseline_pose, metadata)
    first = {key: None for key in ['anticipationLayerResponseSeconds', 'logicalLiftoffSeconds', 'physicalLiftoffSeconds',
        'bodyResponseSeconds', 'turn90Seconds', 'turn175Seconds', 'forwardMotionSeconds',
        'speedAbove0_02Seconds', 'stableAlignmentStartSeconds', 'stableAlignmentConfirmedSeconds']}
    eligible_feet = {name for name, anchor in baseline_pose['anchors'].items() if anchor['planted']}
    if baseline_geometry:
        eligible_feet = {name for name in eligible_feet if baseline_geometry['feet'][name]['minimumAboveGround'] <= 1e-5}
    previous_heading, previous_pose = baseline['heading'], baseline_pose
    turned, wrong_travel, maximum_wrong, overshoot = 0., 0., 0., 0.
    logical_landings = 0
    footfalls_at_alignment = None
    alignment_start = None
    root_path, prior_position = 0., origin
    max_gap, last_time = 0., None
    for row, pose, geometry in pairs:
        elapsed = max(0., row['time'] - event['time'])
        if last_time is not None:
            gap = row['time'] - last_time
            max_gap = max(max_gap, gap)
            if gap > .100001:
                alignment_start = None
        last_time = row['time']
        def reached(name, condition):
            if first[name] is None and condition:
                first[name] = elapsed
        lead = anticipation_layer_angle(pose, metadata)
        reached('anticipationLayerResponseSeconds', lead is not None and head_start is not None and direction * (lead - head_start) >= head_degrees)
        reached('logicalLiftoffSeconds', any(not pose['anchors'][name]['planted'] for name in eligible_feet))
        if geometry is not None:
            reached('physicalLiftoffSeconds', any(geometry['feet'][name]['minimumAboveGround'] >= clearance for name in eligible_feet))
        delta = direction * wrap(row['heading'] - previous_heading)
        turned += delta
        previous_heading = row['heading']
        wrong_travel += max(0., -delta)
        maximum_wrong = max(maximum_wrong, -turned)
        reached('bodyResponseSeconds', turned >= math.radians(body_degrees))
        reached('turn90Seconds', abs(initial_angle) >= math.radians(90) - 1e-6 and turned >= math.pi / 2)
        reached('turn175Seconds', abs(initial_angle) >= math.radians(175) and turned >= math.radians(175))
        current_position = pos(row)
        root_path += norm([a - b for a, b in zip(current_position, prior_position)])
        prior_position = current_position
        progress = sum((current_position[i] - origin[i]) * vector[i] for i in [0, 2]) / max(distance, 1e-8)
        reached('forwardMotionSeconds', progress >= forward_distance)
        reached('speedAbove0_02Seconds', row['speed'] >= .02)
        logical_landings += sum(pose['anchors'][name]['planted'] and not previous_pose['anchors'][name]['planted'] for name in pose['anchors'])
        previous_pose = pose
        to_goal = [a - b for a, b in zip(event['target'], current_position)]
        # Use current bearing when the cat follows an arc. Once at the goal,
        # retain the previous bearing to avoid a singular atan2(0, 0) event.
        if math.hypot(to_goal[0], to_goal[2]) > 1e-5:
            desired = math.atan2(to_goal[0], to_goal[2])
        error = wrap(desired - row['heading'])
        if first['stableAlignmentConfirmedSeconds'] is None:
            overshoot = max(overshoot, -direction * error)
        if abs(error) <= math.radians(alignment_degrees):
            if alignment_start is None:
                alignment_start = elapsed
            if elapsed - alignment_start >= hold - 1e-8 and first['stableAlignmentConfirmedSeconds'] is None:
                first['stableAlignmentStartSeconds'] = alignment_start
                first['stableAlignmentConfirmedSeconds'] = elapsed
                footfalls_at_alignment = logical_landings
        else:
            alignment_start = None
    stationary = (abs(baseline['speed']) < .001 and abs(baseline.get('yawVelocity', 0)) < .01
                  and baseline_pose.get('rest', 0) >= .95)
    return {key: value for key, value in event.items() if key not in ['baseline', 'pairs']} | {
        'availableSeconds': max(0., pairs[-1][0]['time'] - event['time']),
        'initialRequestedDegrees': math.degrees(initial_angle), 'initialDistanceSceneUnits': distance,
        'startsStationary': stationary, 'startsRunning': baseline_pose.get('runBlend', 0) >= .999,
        'startsInFlight': baseline_pose.get('expectedFlight', False),
        'initialAnticipationLayerAngleDegrees': head_start,
        'physicalFootGeometryAvailable': baseline_geometry is not None,
        'eligibleGroundedFeetAtRequest': len(eligible_feet), **first,
        'footfallsBeforeStableAlignment': footfalls_at_alignment,
        'footfallsInObservedEvent': logical_landings,
        'maximumWrongWayAngleDegrees': math.degrees(maximum_wrong),
        'wrongWayTravelDegrees': math.degrees(wrong_travel),
        'overshootBeforeStableAlignmentDegrees': math.degrees(max(0., overshoot)),
        'rootPathInObservedEventSceneUnits': root_path, 'maximumSampleGapSeconds': max_gap,
        'alignmentObserved': first['stableAlignmentConfirmedSeconds'] is not None,
        'rightCensoredBeforeAlignment': first['stableAlignmentConfirmedSeconds'] is None,
    }


def summarize_responses(events):
    fields = ['anticipationLayerResponseSeconds', 'physicalLiftoffSeconds', 'bodyResponseSeconds',
              'turn90Seconds', 'turn175Seconds', 'stableAlignmentStartSeconds',
              'forwardMotionSeconds', 'footfallsBeforeStableAlignment']
    groups = {}
    for label, select in [('stationaryLarge', lambda e: e['startsStationary'] and abs(e['initialRequestedDegrees']) >= 120),
                          ('stationaryNear180', lambda e: e['startsStationary'] and abs(e['initialRequestedDegrees']) >= 170),
                          ('moving', lambda e: not e['startsStationary'])]:
        selected = [event for event in events if select(event) and not event['leftCensored']]
        summary = {'events': len(selected), 'alignmentObservedEvents': sum(event['alignmentObserved'] for event in selected),
                   'censoredBeforeAlignmentEvents': sum(event['rightCensoredBeforeAlignment'] for event in selected)}
        for field in fields:
            values = [event[field] for event in selected if event[field] is not None]
            summary[field] = {'observations': len(values), 'minimum': min(values) if values else None,
                              'median': statistics.median(values) if values else None, 'maximum': max(values) if values else None}
        groups[label] = summary
    return groups


def attach_scenario_labels(events, scenario):
    """Match target coordinates in event order; never equate the two clocks."""
    cursor = 0
    for event in events:
        match = next((index for index in range(cursor, len(scenario))
                      if scenario[index].get('target') is not None
                      and max(abs(a - b) for a, b in zip(event['target'], scenario[index]['target'])) < 1e-5), None)
        if match is not None:
            label = scenario[match]
            event.update(scenarioLabel=label['event'], scenarioStep=label.get('step'),
                         scenarioClockTime=label.get('time'), scenarioMatch='ordered target coordinates; separate clock')
            cursor = match + 1


def stop_responses(physics, poses, mesh_records=None):
    """Separate explicit stop revisions from automatic target clear/arrival."""
    lookup = {(pose.get('engineID', ''), pose['time']): (pose, index) for index, pose in enumerate(poses)}
    streams = {}
    for row in physics:
        pose, index = lookup[(row.get('engineID', ''), row['time'])]
        streams.setdefault(row.get('engineID', ''), []).append((row, pose, mesh_records[index] if mesh_records is not None else None))
    result = []
    for identifier, stream in streams.items():
        pending, previous = None, None
        for row, pose, geometry in stream:
            if previous is not None and row['time'] <= previous[0]['time']:
                if pending is not None:
                    pending['endReason'] = 'engineClockReset'
                pending, previous = None, None
            old, old_pose = (previous[0], previous[1]) if previous else (None, None)
            revision = old is not None and 'targetRevision' in row and row['targetRevision'] != old.get('targetRevision')
            cleared = old is not None and old.get('target') is not None and row.get('target') is None
            if pending is not None and (row.get('target') is not None or revision):
                pending['endReason'] = 'newTarget' if row.get('target') is not None else 'repeatedStop'
                pending = None
            if row.get('target') is None and (revision or cleared):
                already = (all(key in old and old[key] == 0 for key in ['speed', 'acceleration', 'yawVelocity', 'yawAcceleration'])
                           and old_pose.get('rest', 0) >= .95 and all(anchor['planted'] for anchor in old_pose['anchors'].values()))
                pending = {'engineID': identifier, 'time': row.get('targetReceivedTime', row['time']) if revision else row['time'],
                    'targetRevision': row.get('targetRevision'), 'explicitStopRevision': revision,
                    'alreadyStoppedAtRequest': already, 'initialSpeed': old['speed'],
                    'initialYawVelocity': old.get('yawVelocity'),
                    'initialAirborneFeet': sum(not anchor['planted'] for anchor in old_pose['anchors'].values()),
                    'allFeetPlantedSeconds': None, 'allFeetAtGroundSeconds': None,
                    'exactZeroMotionSeconds': None, 'completeRestSeconds': None, 'endReason': 'captureEnd'}
                result.append(pending)
            if pending is not None:
                elapsed = max(0., row['time'] - pending['time'])
                held = all(anchor['planted'] for anchor in pose['anchors'].values())
                grounded = geometry is not None and all('maximumAboveGround' in foot
                    and max(abs(foot['minimumAboveGround']), abs(foot['maximumAboveGround'])) <= 1e-5 for foot in geometry['feet'].values())
                zero = all(key in row and row[key] == 0 for key in ['speed', 'acceleration', 'yawVelocity', 'yawAcceleration'])
                for key, condition in [('allFeetPlantedSeconds', held), ('allFeetAtGroundSeconds', grounded),
                                       ('exactZeroMotionSeconds', zero), ('completeRestSeconds', held and zero and pose.get('rest', 0) >= .95)]:
                    if condition and pending[key] is None:
                        pending[key] = elapsed
                pending['availableSeconds'] = elapsed
            previous = (row, pose, geometry)
    for event in result:
        event['restObserved'] = event['completeRestSeconds'] is not None
    return result
