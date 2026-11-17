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


def evaluated_points(obj):
    value = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = value.to_mesh()
    result = np.array([value.matrix_world @ v.co for v in mesh.vertices], dtype=float)
    value.to_mesh_clear()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--asset', type=Path, default=ASSETS / 'cat_GroundedWalk.usdz')
    parser.add_argument('--metadata', type=Path, default=ASSETS / 'grounded_cat_motion.json')
    parser.add_argument('--reference-asset', type=Path, default=ASSETS / 'cat_Sneak.usdz')
    parser.add_argument('--output-dir', type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
    args.output_dir.mkdir(parents=True, exist_ok=True)
    meta = json.loads(args.metadata.read_text())
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.usd_import(filepath=str(args.asset.resolve()))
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
    upper_keys = [meta.get('breathKey'), meta.get('accelerationForwardKey'), meta.get('accelerationBrakeKey')]
    all_paw = np.unique(np.concatenate([np.asarray(v) for v in meta['patchIndices'].values()]))
    for name in upper_keys:
        if name:
            assert name in deltas, 'Missing upper-body additive key: ' + name
            report['upperBodyMorphPawDelta'][name] = float(np.linalg.norm(deltas[name][all_paw], axis=1).max())
    report['passed'] = (report['minimumSupportFeet'] >= 2 and report['minimumBodyAboveGround'] >= -1e-5
        and all(value < 1e-5 for value in report['upperBodyMorphPawDelta'].values())
        and all(report[key] < 1e-5 for key in ['maximumPlaybackReconstructionError', 'maximumSoleDrift',
            'maximumSolePlaneError', 'maximumRigidPawShapeError', 'cycleEndpointError', 'maximumBreathingSoleDelta']))
    (args.output_dir / 'asset-audit.json').write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))
    if not report['passed']:
        raise RuntimeError('Grounded asset audit failed')


if __name__ == '__main__':
    main()
