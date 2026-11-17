"""Reconstruct actual USDZ morph targets from Swift DEBUG audit JSON records.

The mesh comes from the exported USDZ, not the generation script. Samples may
be plain JSON, a JSON array, JSONL, or system log lines with groundingAudit=.
Every planted paw is compared against the recorded world anchor independently,
so sparse logs cannot silently combine two different contact intervals.
"""
import argparse
import hashlib
import itertools
import json
from pathlib import Path

import numpy as np

from paw_footprints import convex_hull_indices, projection_overlap

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / '轻松频率/CatCompanion/Assets/Cat3D'


def read_samples(path):
    raw = path.read_text()
    try:
        value = json.loads(raw)
        if isinstance(value, list):
            return value
        if 'samples' in value:
            return value['samples']
        return [value]
    except json.JSONDecodeError:
        records = []
        for line in raw.splitlines():
            if 'groundingAudit=' in line:
                line = line.split('groundingAudit=', 1)[1]
            elif not line.lstrip().startswith('{'):
                continue
            try:
                records.append(json.JSONDecoder().raw_decode(line.strip())[0])
            except json.JSONDecodeError:
                continue
        return records


def yup(a):
    return np.stack((a[..., 0], a[..., 2], -a[..., 1]), axis=-1)


def yaw(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def edge_metrics(points, neutral, edges, scale):
    old = np.linalg.norm(neutral[edges[:, 0]] - neutral[edges[:, 1]], axis=1)
    new = np.linalg.norm(points[edges[:, 0]] - points[edges[:, 1]], axis=1)
    ratio = new / np.maximum(old, 1e-8)
    extension = (new - old) * scale
    meaningful = old > .008
    return {
        'ratioP99': float(np.quantile(ratio, .99)),
        'maxRatioEdgesAbove0_008SourceUnits': float(ratio[meaningful].max()),
        'maxExtensionSceneUnits': float(extension.max()),
        'countRatioAbove2AndExtensionAbove0_02SceneUnits': int(np.sum((ratio > 2) & (extension > .02))),
    }


def validate(path, cache_dir, asset, metadata):
    samples = read_samples(path)
    meta = json.loads(metadata.read_text())
    packed_geometry = np.load(cache_dir / 'asset-mesh-data.npz')
    geom = {key: packed_geometry[key] for key in packed_geometry.files}
    packed_targets = np.load(cache_dir / 'exported-body-keys.npz')
    targets = {key: packed_targets[key] for key in packed_targets.files}
    auxiliary_index = cache_dir / 'auxiliary-key-index.json'
    auxiliary_targets = {}
    if auxiliary_index.exists():
        for name, filename in json.loads(auxiliary_index.read_text()).items():
            packed = np.load(cache_dir / filename)
            auxiliary_targets[name] = {key: packed[key] for key in packed.files}
    basis = targets['basis']
    edges = geom['edges']
    sole_hulls = {name: convex_hull_indices(yup(geom['restPoints'][np.asarray(indices)])[:, [0, 2]])
                  for name, indices in meta['soleIndices'].items()}
    turn_families = {name: meta[name] for name in ['turnLeft', 'turnRight'] if meta.get(name)}
    turn_keys = {name: list(gait['frameKeys']) for name, gait in turn_families.items()}
    pose_keys = (list(meta['frameKeys']) + list(meta.get('canonicalWalkFrameKeys', []))
                 + list(meta.get('run', {}).get('frameKeys', []))
                 + [key for keys in turn_keys.values() for key in keys] + [meta['restKey']])
    correction_keys = {name for group in meta['correctiveNames'].values() for name in group.values()}
    source_poses = {}
    walk_reference = geom['referencePoints'] if 'referencePoints' in geom else geom['points']
    for keys in [meta['frameKeys'], meta.get('canonicalWalkFrameKeys', [])]:
        source_poses.update({key: walk_reference[index] for index, key in enumerate(keys)})
    if meta.get('run'):
        run_reference = geom['runReferencePoints'] if 'runReferencePoints' in geom else geom['runPoints']
        source_poses.update({key: run_reference[index] for index, key in enumerate(meta['run']['frameKeys'])})
    # Dedicated turns are newly authored, not a historical source animation.
    # Their uncorrected exported poses are the explicit reference; never treat
    # these weights as unknown/additive keys or silently omit their pose mass.
    for name, keys in turn_keys.items():
        reference = geom.get(name + 'ReferencePoints')
        for index, key in enumerate(keys):
            assert key in targets, 'Missing dedicated turn key: ' + key
            source_poses[key] = reference[index] if reference is not None else basis + targets[key]
    source_poses[meta['restKey']] = geom['restPoints']
    asset_sha = hashlib.sha256(asset.read_bytes()).hexdigest()
    provenance = json.loads((cache_dir / 'asset-audit.json').read_text())
    assert provenance['assetSHA256'] == asset_sha, 'Asset changed; regenerate the Blender audit cache'
    assert provenance['metadataSHA256'] == hashlib.sha256(metadata.read_bytes()).hexdigest(), 'Metadata changed; regenerate the Blender audit cache'
    summary = {
        'samples': len(samples), 'input': str(path),
        'inputSHA256': hashlib.sha256(path.read_bytes()).hexdigest(),
        'asset': str(asset.resolve()),
        'assetSHA256': asset_sha,
        'positionUnit': 'scene unit; source morph deltas use source asset units',
        'expectedBodyKeyCount': len(targets) - 1,
        'maxSoleWorldError': 0., 'maxWholePawWorldError': 0.,
        'minimumMeshAboveGround': float('inf'), 'minimumPlantedFeet': 4,
        'maxSourceCorrection': 0., 'maxFootYaw': 0.,
        'assignedReadbackSamples': 0, 'bodyKeyCounts': [], 'maxAssignedWeightError': 0.,
        'engineSamples': {},
        'maxPoseWeightSumError': 0., 'intentionalFlightSamples': 0,
        'unexpectedNoSupportSamples': 0, 'insufficientSupportSamples': 0,
        'flightClearanceRangeSceneUnits': [float('inf'), 0.],
        'runSamples': 0, 'transitionSamples': 0, 'transitionKindsSeen': [],
        'dedicatedTurnSamples': 0, 'dedicatedTurnSidesSeen': [], 'flightWithDedicatedTurnPoseSamples': 0,
        'sourceReferenceKinds': {'walk': 'original Sneak when available', 'run': 'original Walk when available',
                                 **{name: 'authored turn reference; no original turn animation' for name in turn_families}},
        'groundedPawPairSamples': 0, 'overlappingGroundedPawPairSamples': 0,
        'minimumGroundedPawCenterDistanceSceneUnits': float('inf'),
        'maximumGroundedPawProjectionOverlapSceneUnits': 0.,
        'groundedPawFootprintOverlapPairs': {}, 'worstPawFootprintOverlaps': [],
        'groundedPawFootprintOverlapByTurnState': {},
        'pawFootprintDefinition': 'Convex hull of all sole vertices in world XZ, both full soles within 1e-5 of ground, overlap tolerance 1e-6 scene units. Conservative toe-gap envelope, not full leg collision proof.',
        'consecutivePosePairs': 0, 'consecutiveTransitionPairs': 0,
        'maximumFullMeshVertexStepSceneUnits': 0., 'maximumFullMeshVertexSpeedSceneUnitsPerSecond': 0.,
        'maximumBodyPoseShapeStepSceneUnits': 0.,
        'continuousPlantedFootPairs': 0, 'touchdownPairs': 0, 'liftoffPairs': 0,
        'maxContinuousPlantedSoleDrift': 0.,
        'maxTransitionSoleStepSceneUnits': 0., 'maxTransitionSoleSpeedSceneUnitsPerSecond': 0.,
        'maxTouchdownSoleStepSceneUnits': 0., 'maxLiftoffSoleStepSceneUnits': 0.,
        'nearGroundFootPairs': 0, 'maxNearGroundSoleHorizontalStep': 0.,
        'nearGroundVisualFootPairs': 0, 'maxSoleHorizontalStepWithin0_00001Ground': 0.,
        'maxOrdinaryRunSoleSpeedSceneUnitsPerSecond': 0.,
        'maxOrdinaryWalkSoleSpeedSceneUnitsPerSecond': 0.,
        'transitionBoundaryPairs': 0, 'maxTransitionBoundarySoleStepSceneUnits': 0.,
        'auxiliaryMinimumAboveGround': {},
        'worstEvents': {},
        'maxIdleEligibleSecondsWithoutRest': 0., 'postMotionRestSamples': 0,
        'tinyResidualMotionSamples': 0,
        'unknownKeys': [], 'runtimeErrors': [], 'records': [],
        'limitations': 'Checks only supplied runtime samples; does not establish inter-sample continuity or frame rate.',
    }
    assert samples, 'No runtime audit samples were found'
    previous_by_engine = {}
    idle_by_engine = {}
    for number, row in enumerate(samples):
        if 'engineID' in row:
            identifier = str(row['engineID'])
            summary['engineSamples'][identifier] = summary['engineSamples'].get(identifier, 0) + 1
        if 'maxAssignedWeightError' in row:
            summary['assignedReadbackSamples'] += 1
            summary['maxAssignedWeightError'] = max(summary['maxAssignedWeightError'], row['maxAssignedWeightError'])
            summary['bodyKeyCounts'].append(row.get('bodyKeyCount', 0))
        if row.get('groundedError'):
            summary['runtimeErrors'].append(row['groundedError'])
        scale = row['scale']
        offset = np.asarray(row['offset'])
        root = np.asarray(row['rootPosition'])
        rotation = yaw(row['heading'])
        points = basis.copy()
        neutral = basis.copy()
        pose_sum = 0.
        original = np.zeros_like(basis)
        for key, value in row['weights'].items():
            if not value:
                continue
            if key not in targets:
                summary['unknownKeys'].append(key)
                continue
            points += targets[key] * value
            if key not in correction_keys:
                neutral += targets[key] * value
            if key in pose_keys:
                pose_sum += value
                original += source_poses[key] * value
        original += basis * (1 - pose_sum)
        summary['maxPoseWeightSumError'] = max(summary['maxPoseWeightSumError'], abs(pose_sum - 1))
        world = (yup(points) * scale + offset) @ rotation.T + root
        ground = meta['sourceGround'] * scale + offset[1]
        min_y = float(world[:, 1].min() - ground)
        auxiliary_worlds = {}
        for mesh_name, auxiliary in auxiliary_targets.items():
            auxiliary_points = auxiliary['basis'].copy()
            for key, value in row['weights'].items():
                if value and key in auxiliary:
                    auxiliary_points += auxiliary[key] * value
            auxiliary_world = (yup(auxiliary_points) * scale + offset) @ rotation.T + root
            auxiliary_worlds[mesh_name] = auxiliary_world
            auxiliary_minimum = float(auxiliary_world[:, 1].min() - ground)
            summary['auxiliaryMinimumAboveGround'][mesh_name] = min(summary['auxiliaryMinimumAboveGround'].get(mesh_name, float('inf')), auxiliary_minimum)
            min_y = min(min_y, auxiliary_minimum)
        summary['minimumMeshAboveGround'] = min(summary['minimumMeshAboveGround'], min_y)
        supports = sum(bool(a['planted']) for a in row['anchors'].values())
        summary['minimumPlantedFeet'] = min(summary['minimumPlantedFeet'], supports)
        run_blend = row.get('runBlend', 0.)
        transition_value = row.get('gaitTransition', row.get('transition'))
        transition = transition_value not in [None, False, '', 'none', 'steady']
        identifier = str(row.get('engineID', 'unlabelled'))
        idle = idle_by_engine.setdefault(identifier, {'moved': False, 'start': None, 'time': row['time']})
        if row['time'] < idle['time']:
            idle.update(moved=False, start=None)
        idle['time'] = row['time']
        speed, acceleration = row.get('speed', 0.), row.get('acceleration', 0.)
        idle['moved'] |= speed > .02
        summary['tinyResidualMotionSamples'] += (0 < abs(speed) < 1e-30 or 0 < abs(acceleration) < 1e-30)
        eligible = (row.get('target') is None and abs(speed) < .001 and abs(acceleration) < .01 and not transition)
        if idle['moved'] and eligible and row['rest'] < .95:
            if idle['start'] is None:
                idle['start'] = row['time']
            summary['maxIdleEligibleSecondsWithoutRest'] = max(summary['maxIdleEligibleSecondsWithoutRest'], row['time'] - idle['start'])
        else:
            idle['start'] = None
        summary['postMotionRestSamples'] += idle['moved'] and eligible and row['rest'] >= .95
        summary['runSamples'] += run_blend >= .999 and not transition
        summary['transitionSamples'] += transition
        if transition:
            summary['transitionKindsSeen'].append(str(transition_value))
        expected_flight = bool(row.get('expectedFlight', False))
        active_turn_sides = [name for name, keys in turn_keys.items() if sum(row['weights'].get(key, 0) for key in keys) > .001]
        summary['dedicatedTurnSamples'] += bool(active_turn_sides)
        summary['dedicatedTurnSidesSeen'].extend(active_turn_sides)
        summary['flightWithDedicatedTurnPoseSamples'] += bool(active_turn_sides) and expected_flight
        if supports == 0:
            if expected_flight and run_blend >= .999 and not transition:
                summary['intentionalFlightSamples'] += 1
                summary['flightClearanceRangeSceneUnits'][0] = min(summary['flightClearanceRangeSceneUnits'][0], min_y)
                summary['flightClearanceRangeSceneUnits'][1] = max(summary['flightClearanceRangeSceneUnits'][1], min_y)
            else:
                summary['unexpectedNoSupportSamples'] += 1
        required_support = 0 if expected_flight and run_blend >= .999 and not transition else (1 if run_blend >= .999 and not transition else 2)
        summary['insufficientSupportSamples'] += supports < required_support
        errors = {}
        foot_positions = {}
        foot_summaries = {}
        for name, anchor in row['anchors'].items():
            sole_world = world[np.asarray(meta['soleIndices'][name])]
            foot_positions[name] = sole_world
            foot_summaries[name] = {'centerWorld': sole_world.mean(axis=0).tolist(),
                                    'minimumAboveGround': float(sole_world[:, 1].min() - ground),
                                    'maximumAboveGround': float(sole_world[:, 1].max() - ground),
                                    'planted': bool(anchor['planted'])}
            if not anchor['planted']:
                continue
            center = np.asarray(meta['restFeet'][name]['center'])
            contact_rotation = yaw(anchor['yaw'])
            for kind, indices in [('sole', meta['soleIndices'][name]), ('paw', meta['patchIndices'][name])]:
                ids = np.asarray(indices)
                expected = yup(geom['restPoints'][ids] - center) * scale @ contact_rotation.T + np.asarray(anchor['position'])
                err = float(np.linalg.norm(world[ids] - expected, axis=1).max())
                errors[name + ':' + kind] = err
                metric = 'maxSoleWorldError' if kind == 'sole' else 'maxWholePawWorldError'
                summary[metric] = max(summary[metric], err)
        grounded_feet = [name for name, points in foot_positions.items()
                         if float(np.abs(points[:, 1] - ground).max()) <= 1e-5]
        overlapping_pairs = []
        for first, second in itertools.combinations(grounded_feet, 2):
            summary['groundedPawPairSamples'] += 1
            a, b = foot_positions[first][:, [0, 2]], foot_positions[second][:, [0, 2]]
            center_distance = float(np.linalg.norm(a.mean(axis=0) - b.mean(axis=0)))
            summary['minimumGroundedPawCenterDistanceSceneUnits'] = min(summary['minimumGroundedPawCenterDistanceSceneUnits'], center_distance)
            ah, bh = a[sole_hulls[first]], b[sole_hulls[second]]
            overlap = projection_overlap(ah, bh)
            summary['maximumGroundedPawProjectionOverlapSceneUnits'] = max(summary['maximumGroundedPawProjectionOverlapSceneUnits'], overlap)
            if overlap > 1e-6:
                summary['overlappingGroundedPawPairSamples'] += 1
                pair_name = '/'.join(sorted([first, second]))
                summary['groundedPawFootprintOverlapPairs'][pair_name] = summary['groundedPawFootprintOverlapPairs'].get(pair_name, 0) + 1
                state = row.get('turnState', 'unlabelled')
                summary['groundedPawFootprintOverlapByTurnState'][state] = summary['groundedPawFootprintOverlapByTurnState'].get(state, 0) + 1
                event = {'sample': number, 'time': row['time'], 'feet': [first, second],
                    'projectionOverlapSceneUnits': overlap, 'centerDistanceSceneUnits': center_distance,
                    'turnState': row.get('turnState'), 'dedicatedTurnPhase': row.get('dedicatedTurnPhase'),
                    'dedicatedTurnBlend': row.get('dedicatedTurnBlend'), 'runBlend': run_blend,
                    'hullsWorldXZ': {first: ah.tolist(), second: bh.tolist()}}
                summary['worstPawFootprintOverlaps'].append(event)
                summary['worstPawFootprintOverlaps'] = sorted(summary['worstPawFootprintOverlaps'],
                    key=lambda value: value['projectionOverlapSceneUnits'], reverse=True)[:12]
                overlapping_pairs.append({'feet': [first, second], 'projectionOverlapSceneUnits': overlap})
        identifier = str(row.get('engineID', 'unlabelled'))
        previous = previous_by_engine.get(identifier)
        sample_dt = row['time'] - previous['time'] if previous is not None else None
        full_mesh_step, body_pose_step = None, None
        # Half-second logs cannot distinguish a planted paw from a new stance.
        # Only adjacent dense samples qualify for continuous foot-lock checks.
        if sample_dt is not None and 1e-6 < sample_dt <= .1:
            summary['consecutivePosePairs'] += 1
            meshes = {meta['bodyMesh']: (world, previous['bodyWorld']),
                      **{name: (value, previous['auxiliaryWorlds'][name]) for name, value in auxiliary_worlds.items()}}
            full_mesh_step = 0.
            for mesh_name, (current_points, previous_points) in meshes.items():
                vertex_steps = np.linalg.norm(current_points - previous_points, axis=1)
                vertex = int(np.argmax(vertex_steps))
                mesh_step = float(vertex_steps[vertex])
                full_mesh_step = max(full_mesh_step, mesh_step)
                if mesh_step > summary['maximumFullMeshVertexStepSceneUnits']:
                    summary['maximumFullMeshVertexStepSceneUnits'] = mesh_step
                    summary['worstEvents']['fullMeshStep'] = {'sample': number, 'previousSample': previous['sample'],
                        'time': row['time'], 'mesh': mesh_name, 'vertex': vertex, 'stepSceneUnits': mesh_step,
                        'turnState': row.get('turnState'), 'targetRevision': row.get('targetRevision')}
            body_pose_step = float(np.linalg.norm(points - previous['bodySource'], axis=1).max() * scale)
            summary['maximumBodyPoseShapeStepSceneUnits'] = max(summary['maximumBodyPoseShapeStepSceneUnits'], body_pose_step)
            summary['maximumFullMeshVertexSpeedSceneUnitsPerSecond'] = max(summary['maximumFullMeshVertexSpeedSceneUnitsPerSecond'], full_mesh_step / sample_dt)
            bridge_pair = transition or previous['transition']
            boundary_pair = transition != previous['transition']
            summary['consecutiveTransitionPairs'] += bridge_pair
            summary['transitionBoundaryPairs'] += boundary_pair
            for name, foot_patch in foot_positions.items():
                if name not in previous['positions']:
                    continue
                step = float(np.linalg.norm(foot_patch - previous['positions'][name], axis=1).max())
                planted, old_planted = row['anchors'][name]['planted'], previous['planted'][name]
                on_plane = np.max(np.abs(foot_patch[:, 1] - ground)) < 1e-7
                previously_on_plane = np.max(np.abs(previous['positions'][name][:, 1] - ground)) < 1e-7
                if (np.max(np.abs(foot_patch[:, 1] - ground)) < 1e-5
                        and np.max(np.abs(previous['positions'][name][:, 1] - ground)) < 1e-5):
                    summary['nearGroundVisualFootPairs'] += 1
                    horizontal_step = float(np.linalg.norm((foot_patch - previous['positions'][name])[:, [0, 2]], axis=1).max())
                    summary['maxSoleHorizontalStepWithin0_00001Ground'] = max(summary['maxSoleHorizontalStepWithin0_00001Ground'], horizontal_step)
                if on_plane and previously_on_plane:
                    summary['nearGroundFootPairs'] += 1
                    horizontal_step = float(np.linalg.norm((foot_patch - previous['positions'][name])[:, [0, 2]], axis=1).max())
                    if horizontal_step > summary['maxNearGroundSoleHorizontalStep']:
                        summary['maxNearGroundSoleHorizontalStep'] = horizontal_step
                        summary['worstEvents']['nearGroundSlide'] = {'sample': number, 'previousSample': previous['sample'],
                            'time': row['time'], 'foot': name, 'distanceSceneUnits': horizontal_step,
                            'previousPlanted': bool(old_planted), 'planted': bool(planted), 'engineID': identifier}
                if planted and old_planted:
                    summary['continuousPlantedFootPairs'] += 1
                    summary['maxContinuousPlantedSoleDrift'] = max(summary['maxContinuousPlantedSoleDrift'], step)
                if bridge_pair:
                    summary['maxTransitionSoleStepSceneUnits'] = max(summary['maxTransitionSoleStepSceneUnits'], step)
                    summary['maxTransitionSoleSpeedSceneUnitsPerSecond'] = max(summary['maxTransitionSoleSpeedSceneUnitsPerSecond'], step / sample_dt)
                else:
                    metric = 'maxOrdinaryRunSoleSpeedSceneUnitsPerSecond' if run_blend >= .999 and previous['runBlend'] >= .999 else 'maxOrdinaryWalkSoleSpeedSceneUnitsPerSecond'
                    summary[metric] = max(summary[metric], step / sample_dt)
                if boundary_pair:
                    summary['maxTransitionBoundarySoleStepSceneUnits'] = max(summary['maxTransitionBoundarySoleStepSceneUnits'], step)
                if planted and not old_planted:
                    summary['touchdownPairs'] += 1
                    if step > summary['maxTouchdownSoleStepSceneUnits']:
                        summary['maxTouchdownSoleStepSceneUnits'] = step
                        summary['worstEvents']['touchdown'] = {'sample': number, 'previousSample': previous['sample'],
                            'time': row['time'], 'foot': name, 'distanceSceneUnits': step, 'engineID': identifier}
                if old_planted and not planted:
                    summary['liftoffPairs'] += 1
                    summary['maxLiftoffSoleStepSceneUnits'] = max(summary['maxLiftoffSoleStepSceneUnits'], step)
        previous_by_engine[identifier] = {'time': row['time'], 'positions': foot_positions,
                                          'bodyWorld': world, 'bodySource': points, 'auxiliaryWorlds': auxiliary_worlds,
                                          'sample': number,
                                          'transition': transition,
                                          'runBlend': run_blend,
                                          'planted': {name: anchor['planted'] for name, anchor in row['anchors'].items()}}
        lower, mix = row.get('frameLower', row.get('walkFrameLower', 0)), row.get('mix', row.get('walkMix', 0))
        summary['maxSourceCorrection'] = max(summary['maxSourceCorrection'], row.get('maxFootCorrection', 0.))
        summary['maxFootYaw'] = max(summary['maxFootYaw'], row.get('maxFootYaw', 0.))
        summary['records'].append({
            'sample': number, 'time': row['time'], 'phase': lower + mix,
            'rest': row['rest'], 'stepAmplitude': row.get('stepAmplitude', 1.),
            'runBlend': run_blend, 'transition': transition_value,
            'dedicatedTurnSides': active_turn_sides,
            'turnState': row.get('turnState'),
            'targetRevision': row.get('targetRevision'),
            'maximumFullMeshVertexStepSceneUnits': full_mesh_step,
            'maximumBodyPoseShapeStepSceneUnits': body_pose_step,
            'overlappingGroundedPawPairs': overlapping_pairs,
            'expectedFlight': expected_flight, 'plantedFeet': supports,
            'sampleInterval': sample_dt, 'feet': foot_summaries,
            'poseWeightSum': pose_sum, 'minimumMeshAboveGround': min_y,
            'footErrors': errors,
            'edgeVersusUncorrectedCandidate': edge_metrics(points, neutral, edges, scale),
            'edgeVersusOriginalSource': edge_metrics(points, original, edges, scale),
        })
    summary['unknownKeys'] = sorted(set(summary['unknownKeys']))
    summary['bodyKeyCounts'] = sorted(set(summary['bodyKeyCounts']))
    summary['transitionKindsSeen'] = sorted(set(summary['transitionKindsSeen']))
    summary['dedicatedTurnSidesSeen'] = sorted(set(summary['dedicatedTurnSidesSeen']))
    summary['passedGroundedPawFootprintSeparation'] = (summary['groundedPawPairSamples'] > 0
                                                     and summary['overlappingGroundedPawPairSamples'] == 0)
    if not summary['groundedPawPairSamples']:
        summary['minimumGroundedPawCenterDistanceSceneUnits'] = None
        summary['maximumGroundedPawProjectionOverlapSceneUnits'] = None
    if not summary['intentionalFlightSamples']:
        summary['flightClearanceRangeSceneUnits'] = None
    summary['passedContactAndGround'] = (summary['maxSoleWorldError'] < 1e-4
        and summary['maxWholePawWorldError'] < 1e-4
        and summary['minimumMeshAboveGround'] > -1e-4
        and summary['unexpectedNoSupportSamples'] == 0
        and summary['insufficientSupportSamples'] == 0
        and summary['flightWithDedicatedTurnPoseSamples'] == 0
        and summary['maxPoseWeightSumError'] < 1e-5
        and summary['maxContinuousPlantedSoleDrift'] < 1e-4
        and summary['maxNearGroundSoleHorizontalStep'] < 1e-4
        and summary['maxSoleHorizontalStepWithin0_00001Ground'] < 1e-4
        and not summary['runtimeErrors'] and not summary['unknownKeys']
        and summary['maxAssignedWeightError'] < 1e-6
        and (not summary['bodyKeyCounts'] or summary['bodyKeyCounts'] == [summary['expectedBodyKeyCount']]))
    if not summary['continuousPlantedFootPairs']:
        summary['maxContinuousPlantedSoleDrift'] = None
    if not summary['consecutivePosePairs']:
        summary['maximumFullMeshVertexStepSceneUnits'] = None
        summary['maximumFullMeshVertexSpeedSceneUnitsPerSecond'] = None
        summary['maximumBodyPoseShapeStepSceneUnits'] = None
    if not summary['consecutiveTransitionPairs']:
        summary['maxTransitionSoleStepSceneUnits'] = None
        summary['maxTransitionSoleSpeedSceneUnitsPerSecond'] = None
    if not summary['touchdownPairs']:
        summary['maxTouchdownSoleStepSceneUnits'] = None
    if not summary['liftoffPairs']:
        summary['maxLiftoffSoleStepSceneUnits'] = None
    if not summary['nearGroundFootPairs']:
        summary['maxNearGroundSoleHorizontalStep'] = None
    if not summary['nearGroundVisualFootPairs']:
        summary['maxSoleHorizontalStepWithin0_00001Ground'] = None
    if not summary['transitionBoundaryPairs']:
        summary['maxTransitionBoundarySoleStepSceneUnits'] = None
    return summary


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('input', type=Path)
    parser.add_argument('--cache-dir', type=Path, required=True,
                        help='Output directory from audit_grounded_asset.py')
    parser.add_argument('--asset', type=Path, default=ASSETS / 'cat_GroundedWalk.usdz')
    parser.add_argument('--metadata', type=Path, default=ASSETS / 'grounded_cat_motion.json')
    parser.add_argument('--require-run-coverage', action='store_true',
                        help='Require dense samples of running, intentional flight, and both transition directions')
    parser.add_argument('--require-idle-rest', action='store_true',
                        help='Require returning to rest after movement; reject lingering tiny-motion states')
    parser.add_argument('--require-disjoint-paw-footprints', action='store_true',
                        help='Also require no convex sole-footprint overlap between simultaneously grounded paws')
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    result = validate(args.input, args.cache_dir, args.asset, args.metadata)
    if args.require_run_coverage:
        result['passedRunCoverage'] = (result['runSamples'] > 0 and result['intentionalFlightSamples'] > 0
                                      and len(result['transitionKindsSeen']) >= 2
                                      and result['consecutiveTransitionPairs'] >= 4)
    if args.require_idle_rest:
        result['passedIdleRest'] = (result['postMotionRestSamples'] > 0
                                   and result['maxIdleEligibleSecondsWithoutRest'] < 4
                                   and result['tinyResidualMotionSamples'] == 0)
    output = args.output or args.input.with_suffix('.mesh-audit.json')
    output.write_text(json.dumps(result, indent=2) + '\n')
    compact = {key: value for key, value in result.items() if key != 'records'}
    compact['meshWorstCases'] = {
        comparison: {metric: max(record[comparison][metric] for record in result['records'])
                     for metric in result['records'][0][comparison]}
        for comparison in ['edgeVersusUncorrectedCandidate', 'edgeVersusOriginalSource']}
    print(json.dumps(compact, indent=2))
    raise SystemExit(0 if result['passedContactAndGround'] and result.get('passedRunCoverage', True)
                     and result.get('passedIdleRest', True)
                     and (not args.require_disjoint_paw_footprints or result['passedGroundedPawFootprintSeparation']) else 1)
