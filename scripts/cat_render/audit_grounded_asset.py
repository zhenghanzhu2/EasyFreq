"""Read-only Blender audit of the shipped grounded-cat USDZ.

Run: blender --background --python-exit-code 1 --python audit_grounded_asset.py --
  --output-dir /tmp/cat-grounding-audit
All lengths in this report are source asset units, not physical millimetres.
The output cache contains the actual exported mesh and each actual morph delta;
check_grounded_runtime.py uses it to reconstruct RealityKit audit weights.
"""
import argparse
import hashlib
import json
import sys
from pathlib import Path

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / '轻松频率/CatCompanion/Assets/Cat3D'


def gait_audit(poses, spec, meta, rest, *, rigid_all_phases=False, running=False):
    """Check the actual exported poses; a run's declared flight is intentional."""
    n = spec['cycleFrames']
    report = {'samplesIncludingSubframes': n * 4 + 1,
              'lengthUnit': 'source asset unit', 'minimumSupportFeet': 4,
              'minimumBodyAboveGround': float('inf'), 'maximumSoleDrift': 0.,
              'maximumSolePlaneError': 0., 'maximumRigidPawShapeError': 0.,
              'unexpectedNoSupportSamples': 0, 'flightSamples': 0,
              'flightClearanceRange': [float('inf'), 0.],
              'cycleEndpointError': float(np.linalg.norm(poses[0] - poses[-1], axis=1).max()),
              'bodyCentroidHeightByFrame': [float(p[:, 2].mean()) for p in poses],
              'supportAndHeight': []}
    previous = {}
    for quarter in range(n * 4 + 1):
        phase = quarter / 4
        lo, hi = int(phase), min(int(phase) + 1, n)
        mix = phase - lo
        pose = poses[lo] * (1 - mix) + poses[hi] * mix
        clearance = float(pose[:, 2].min() - meta['sourceGround'])
        report['minimumBodyAboveGround'] = min(report['minimumBodyAboveGround'], clearance)
        root = np.array([0, -spec['sourceStride'] * phase / n, 0])
        count = 0
        for name in meta['correctiveNames']:
            a, b = spec['frames'][lo]['feet'][name], spec['frames'][hi]['feet'][name]
            planted = a['contact'] * (1 - mix) + b['contact'] * mix >= .999
            sole = np.asarray(meta['soleIndices'][name])
            patch = np.asarray(meta['patchIndices'][name])
            center = np.asarray(a['center']) * (1 - mix) + np.asarray(b['center']) * mix
            if planted or rigid_all_phases:
                reference_center = np.asarray(meta['restFeet'][name]['center'])
                error = (pose[patch] - center) - (rest[patch] - reference_center)
                report['maximumRigidPawShapeError'] = max(report['maximumRigidPawShapeError'], float(np.linalg.norm(error, axis=1).max()))
            if not planted:
                previous.pop(name, None)
                continue
            count += 1
            world = pose[sole] + root
            previous.setdefault(name, world)
            report['maximumSoleDrift'] = max(report['maximumSoleDrift'], float(np.linalg.norm(world - previous[name], axis=1).max()))
            report['maximumSolePlaneError'] = max(report['maximumSolePlaneError'], float(np.abs(pose[sole, 2] - meta['sourceGround']).max()))
        report['minimumSupportFeet'] = min(report['minimumSupportFeet'], count)
        declared_flight = running and (spec['frames'][lo].get('flight', False) or spec['frames'][hi].get('flight', False))
        if count == 0:
            report['flightSamples'] += 1
            report['unexpectedNoSupportSamples'] += not declared_flight
            report['flightClearanceRange'][0] = min(report['flightClearanceRange'][0], clearance)
            report['flightClearanceRange'][1] = max(report['flightClearanceRange'][1], clearance)
        report['supportAndHeight'].append({'phase': phase, 'support': count, 'clearance': clearance,
                                          'bodyCentroidHeight': float(pose[:, 2].mean()),
                                          'declaredFlightNeighbour': bool(declared_flight)})
    if not report['flightSamples']:
        report['flightClearanceRange'] = None
    report['passed'] = (report['minimumBodyAboveGround'] >= -1e-5
        and report['unexpectedNoSupportSamples'] == 0
        and (running or report['minimumSupportFeet'] >= 2)
        and all(report[key] < 1e-5 for key in ['maximumSoleDrift', 'maximumSolePlaneError',
                                             'maximumRigidPawShapeError', 'cycleEndpointError']))
    return report


def evaluated_points(obj):
    value = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = value.to_mesh()
    result = np.array([value.matrix_world @ v.co for v in mesh.vertices], dtype=float)
    value.to_mesh_clear()
    return result


def turn_gait_audit(poses, spec, meta, rest):
    """Check local canonical paws plus nominal root/foot yaw, not raw paw spin.

    Linear interpolation of stance centers approximates a circular arc. Report
    its chord error separately; actual runtime anchor correctives must remove it.
    """
    def rz(angle):
        c, s = np.cos(angle), np.sin(angle)
        return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
    n = spec['cycleFrames']
    result = {'samplesIncludingSubframes': n * 4 + 1, 'lengthUnit': 'source asset unit',
        'minimumSupportFeet': 4, 'minimumBodyAboveGround': float('inf'),
        'maximumRigidPawShapeError': 0., 'maximumSolePlaneError': 0.,
        'maximumAuthoredIntegerStanceSoleDrift': 0., 'maximumNominalSubframeStanceSoleDrift': 0.,
        'maximumStanceWorldYawDriftRadians': 0.,
        'cycleEndpointError': float(np.linalg.norm(poses[0] - poses[-1], axis=1).max()),
        'rootYawExtentRadians': spec['frames'][-1]['rootYawRadians'] - spec['frames'][0]['rootYawRadians'],
        'referenceKind': 'new authored turn; no historical source turn animation',
        'limitations': 'Nominal sole calculation includes foot yaw from metadata. Subframe center chord error still needs runtime translation correction.'}
    previous = {}
    for quarter in range(n * 4 + 1):
        phase = quarter / 4
        lo, hi, mix = int(phase), min(int(phase) + 1, n), phase % 1
        a, b = spec['frames'][lo], spec['frames'][hi]
        points = poses[lo] * (1 - mix) + poses[hi] * mix
        root_yaw = a['rootYawRadians'] * (1 - mix) + b['rootYawRadians'] * mix
        root_offset = np.asarray(a.get('rootOffset', [0, 0, 0])) * (1 - mix) + np.asarray(b.get('rootOffset', [0, 0, 0])) * mix
        result['minimumBodyAboveGround'] = min(result['minimumBodyAboveGround'], float(points[:, 2].min() - meta['sourceGround']))
        supports = 0
        for name in meta['patchIndices']:
            fa, fb = a['feet'][name], b['feet'][name]
            center = np.asarray(fa['center']) * (1 - mix) + np.asarray(fb['center']) * mix
            patch, sole = np.asarray(meta['patchIndices'][name]), np.asarray(meta['soleIndices'][name])
            expected = rest[patch] - np.asarray(meta['restFeet'][name]['center'])
            result['maximumRigidPawShapeError'] = max(result['maximumRigidPawShapeError'], float(np.linalg.norm(points[patch] - center - expected, axis=1).max()))
            if fa['contact'] * (1 - mix) + fb['contact'] * mix < .999:
                previous.pop(name, None)
                continue
            supports += 1
            foot_yaw = fa['yawRadians'] * (1 - mix) + fb['yawRadians'] * mix
            world = ((points[sole] - center) @ rz(foot_yaw).T + center) @ rz(root_yaw).T + root_offset
            previous.setdefault(name, (world, root_yaw + foot_yaw))
            distance = float(np.linalg.norm(world - previous[name][0], axis=1).max())
            result['maximumNominalSubframeStanceSoleDrift'] = max(result['maximumNominalSubframeStanceSoleDrift'], distance)
            if quarter % 4 == 0:
                result['maximumAuthoredIntegerStanceSoleDrift'] = max(result['maximumAuthoredIntegerStanceSoleDrift'], distance)
            result['maximumSolePlaneError'] = max(result['maximumSolePlaneError'], float(np.abs(world[:, 2] - meta['sourceGround']).max()))
            angle = root_yaw + foot_yaw - previous[name][1]
            result['maximumStanceWorldYawDriftRadians'] = max(result['maximumStanceWorldYawDriftRadians'], abs(float(np.arctan2(np.sin(angle), np.cos(angle)))))
        result['minimumSupportFeet'] = min(result['minimumSupportFeet'], supports)
    result['passed'] = (result['minimumSupportFeet'] >= 2 and result['minimumBodyAboveGround'] >= -1e-5
        and abs(result['rootYawExtentRadians'] - spec['sourceYawRadians']) < 1e-6
        and all(result[key] < 1e-5 for key in ['maximumRigidPawShapeError', 'maximumSolePlaneError',
            'maximumAuthoredIntegerStanceSoleDrift', 'maximumStanceWorldYawDriftRadians', 'cycleEndpointError']))
    return result


def mesh_key_snapshot():
    return {obj.name: {key.name: np.array([obj.matrix_world @ point.co for point in key.data])
                       for key in obj.data.shape_keys.key_blocks}
            for obj in bpy.data.objects if obj.type == 'MESH' and obj.data.shape_keys is not None}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--asset', type=Path, default=ASSETS / 'cat_GroundedWalk.usdz')
    parser.add_argument('--metadata', type=Path, default=ASSETS / 'grounded_cat_motion.json')
    parser.add_argument('--reference-asset', type=Path, default=ASSETS / 'cat_Sneak.usdz')
    parser.add_argument('--run-reference-asset', type=Path, default=ASSETS / 'cat_Walk.usdz')
    parser.add_argument('--baseline', type=Path, help='Optional prior USDZ: verify every old mesh/key is preserved')
    parser.add_argument('--output-dir', type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
    args.output_dir.mkdir(parents=True, exist_ok=True)
    meta = json.loads(args.metadata.read_text())
    baseline = None
    if args.baseline:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.wm.usd_import(filepath=str(args.baseline.resolve()))
        baseline = mesh_key_snapshot()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.usd_import(filepath=str(args.asset.resolve()))
    current = mesh_key_snapshot()
    auxiliary_index = {}
    for name, keys in current.items():
        if name == meta['bodyMesh']:
            continue
        values = list(keys.items())
        auxiliary_basis = values[0][1]
        filename = 'auxiliary-' + str(len(auxiliary_index)) + '-keys.npz'
        np.savez_compressed(args.output_dir / filename, basis=auxiliary_basis,
                            **{key: points - auxiliary_basis for key, points in values[1:]})
        auxiliary_index[name] = filename
    (args.output_dir / 'auxiliary-key-index.json').write_text(json.dumps(auxiliary_index, indent=2) + '\n')
    preservation = {}
    if baseline is not None:
        for name, keys in baseline.items():
            assert name in current, 'Missing prior mesh: ' + name
            assert all(key in current[name] for key in keys), 'Missing prior shape key on ' + name
            errors = [float(np.linalg.norm(points - current[name][key], axis=1).max()) for key, points in keys.items()]
            preservation[name] = {'oldMorphTargets': len(keys) - 1,
                                  'newMorphTargets': len(current[name]) - 1,
                                  'maximumOldKeyDifferenceSourceUnits': max(errors),
                                  'oldKeysExactlyEqual': all(np.array_equal(points, current[name][key]) for key, points in keys.items())}
    body = bpy.data.objects.get(meta['bodyMesh'])
    assert body is not None and body.type == 'MESH', 'Missing body mesh'
    edges = np.array([tuple(e.vertices) for e in body.data.edges], dtype=int)
    playback = []
    for quarter in range(meta['cycleFrames'] * 4 + 1):
        frame = quarter / 4
        bpy.context.scene.frame_set(int(frame) + 1, subframe=frame % 1)
        playback.append(evaluated_points(body))
    keys = body.data.shape_keys
    keys.animation_data_clear()
    for key in keys.key_blocks:
        key.value = 0
    bpy.context.view_layer.update()
    basis = evaluated_points(body)
    deltas = {}
    for key in list(keys.key_blocks)[1:]:
        key.value = 1
        bpy.context.view_layer.update()
        deltas[key.name] = evaluated_points(body) - basis
        key.value = 0
    np.savez_compressed(args.output_dir / 'exported-body-keys.npz', basis=basis, **deltas)
    poses = np.stack([basis + deltas[name] for name in meta['frameKeys']])
    rest = basis + deltas[meta['restKey']]
    arrays = {'points': poses, 'restPoints': rest, 'edges': edges}
    if meta.get('canonicalWalkFrameKeys'):
        arrays['canonicalWalkPoints'] = np.stack([basis + deltas[name] for name in meta['canonicalWalkFrameKeys']])
    if meta.get('run'):
        arrays['runPoints'] = np.stack([basis + deltas[name] for name in meta['run']['frameKeys']])
    for name in ['turnLeft', 'turnRight']:
        if meta.get(name):
            arrays[name + 'Points'] = np.stack([basis + deltas[key] for key in meta[name]['frameKeys']])
    if args.reference_asset.is_file():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.wm.usd_import(filepath=str(args.reference_asset.resolve()))
        source = bpy.data.objects.get(meta['bodyMesh'])
        assert source is not None and len(source.data.vertices) == len(basis), 'Reference topology differs'
        reference = []
        for frame in range(1, meta['cycleFrames'] + 1):
            bpy.context.scene.frame_set(frame)
            reference.append(evaluated_points(source))
        arrays['referencePoints'] = np.stack(reference + [reference[0]])
    if meta.get('run') and args.run_reference_asset.is_file():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.wm.usd_import(filepath=str(args.run_reference_asset.resolve()))
        source = bpy.data.objects.get(meta['bodyMesh'])
        assert source is not None and len(source.data.vertices) == len(basis), 'Run reference topology differs'
        reference = []
        for frame in range(1, meta['run']['cycleFrames'] + 1):
            bpy.context.scene.frame_set(frame)
            reference.append(evaluated_points(source))
        arrays['runReferencePoints'] = np.stack(reference + [reference[0]])
    np.savez_compressed(args.output_dir / 'asset-mesh-data.npz', **arrays)

    report = {
        'asset': str(args.asset.resolve()),
        'assetSHA256': hashlib.sha256(args.asset.read_bytes()).hexdigest(),
        'metadataSHA256': hashlib.sha256(args.metadata.read_bytes()).hexdigest(),
        'lengthUnit': 'source asset unit',
        'bodyVertices': len(basis), 'morphTargets': len(deltas),
        'samplesIncludingSubframes': len(playback),
        'maximumPlaybackReconstructionError': 0.,
        'maximumSoleDrift': 0., 'maximumSolePlaneError': 0.,
        'maximumRigidPawShapeError': 0.,
        'minimumBodyAboveGround': float('inf'), 'minimumSupportFeet': 4,
        'cycleEndpointError': float(np.linalg.norm(poses[0] - poses[-1], axis=1).max()),
        'maximumBreathingSoleDelta': 0.,
        'upperBodyMorphPawDelta': {},
        'baselinePreservation': preservation,
    }
    previous = {}
    n = meta['cycleFrames']
    for quarter, actual in enumerate(playback):
        phase = quarter / 4
        lo, hi = int(phase), min(int(phase) + 1, n)
        mix = phase - lo
        pose = poses[lo] * (1 - mix) + poses[hi] * mix
        report['maximumPlaybackReconstructionError'] = max(report['maximumPlaybackReconstructionError'], float(np.linalg.norm(actual - pose, axis=1).max()))
        report['minimumBodyAboveGround'] = min(report['minimumBodyAboveGround'], float(pose[:, 2].min() - meta['sourceGround']))
        root = np.array([0, -meta['sourceStride'] * phase / n, 0])
        count = 0
        for name in meta['correctiveNames']:
            a, b = meta['frames'][lo]['feet'][name], meta['frames'][hi]['feet'][name]
            planted = a['contact'] * (1 - mix) + b['contact'] * mix >= .999
            if not planted:
                previous.pop(name, None)
                continue
            count += 1
            sole = np.asarray(meta['soleIndices'][name])
            patch = np.asarray(meta['patchIndices'][name])
            world = pose[sole] + root
            if name not in previous:
                previous[name] = world
            report['maximumSoleDrift'] = max(report['maximumSoleDrift'], float(np.linalg.norm(world - previous[name], axis=1).max()))
            report['maximumSolePlaneError'] = max(report['maximumSolePlaneError'], float(np.abs(pose[sole, 2] - meta['sourceGround']).max()))
            center = np.asarray(a['center']) * (1 - mix) + np.asarray(b['center']) * mix
            reference_center = np.asarray(meta['restFeet'][name]['center'])
            error = (pose[patch] - center) - (rest[patch] - reference_center)
            report['maximumRigidPawShapeError'] = max(report['maximumRigidPawShapeError'], float(np.linalg.norm(error, axis=1).max()))
            breath = deltas.get(meta.get('breathKey', ''), np.zeros_like(basis))
            report['maximumBreathingSoleDelta'] = max(report['maximumBreathingSoleDelta'], float(np.linalg.norm(breath[sole], axis=1).max()))
        report['minimumSupportFeet'] = min(report['minimumSupportFeet'], count)
    upper_keys = [meta.get('breathKey'), meta.get('accelerationForwardKey'), meta.get('accelerationBrakeKey'),
                  meta.get('turnLeftKey'), meta.get('turnRightKey')]
    all_paw = np.unique(np.concatenate([np.asarray(v) for v in meta['patchIndices'].values()]))
    for name in upper_keys:
        if name:
            assert name in deltas, 'Missing upper-body additive key: ' + name
            report['upperBodyMorphPawDelta'][name] = float(np.linalg.norm(deltas[name][all_paw], axis=1).max())
    report['passed'] = (report['minimumSupportFeet'] >= 2 and report['minimumBodyAboveGround'] >= -1e-5
        and all(value < 1e-5 for value in report['upperBodyMorphPawDelta'].values())
        and all(report[key] < 1e-5 for key in ['maximumPlaybackReconstructionError', 'maximumSoleDrift',
            'maximumSolePlaneError', 'maximumRigidPawShapeError', 'cycleEndpointError', 'maximumBreathingSoleDelta']))
    report['gaits'] = {}
    if 'canonicalWalkPoints' in arrays:
        report['gaits']['canonicalWalk'] = gait_audit(arrays['canonicalWalkPoints'], meta, meta, rest, rigid_all_phases=True)
    if 'runPoints' in arrays:
        report['gaits']['run'] = gait_audit(arrays['runPoints'], meta['run'], meta, rest, rigid_all_phases=True, running=True)
    for name in ['turnLeft', 'turnRight']:
        if name + 'Points' in arrays:
            report['gaits'][name] = turn_gait_audit(arrays[name + 'Points'], meta[name], meta, rest)
    report['passed'] = report['passed'] and all(gait['passed'] for gait in report['gaits'].values())
    report['passed'] = report['passed'] and all(item['oldKeysExactlyEqual'] for item in preservation.values())
    (args.output_dir / 'asset-audit.json').write_text(json.dumps(report, indent=2) + '\n')
    compact = {key: value for key, value in report.items() if key != 'gaits'}
    compact['gaits'] = {name: {key: value for key, value in gait.items() if key not in ['supportAndHeight', 'bodyCentroidHeightByFrame']}
                        for name, gait in report['gaits'].items()}
    print(json.dumps(compact, indent=2))
    if not report['passed']:
        raise RuntimeError('Grounded asset audit failed')


if __name__ == '__main__':
    main()
