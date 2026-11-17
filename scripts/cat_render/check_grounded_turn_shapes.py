"""Check appended head-leading shapes from an actual-USD cache, using numpy.

Run audit_grounded_asset.py with --baseline first. This checks exported deltas,
not the Blender author's arrays. Distances are source asset units. The optional
author shape file supplies region indices only; its deltas are not used.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np


def arrays(path):
    with np.load(path) as archive:
        return {key: archive[key] for key in archive.files}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache-dir', type=Path, required=True)
    parser.add_argument('--metadata', type=Path, required=True)
    parser.add_argument('--regions', type=Path, help='Optional turn-shapes.npz: indices only')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    meta = json.loads(args.metadata.read_text())
    static = json.loads((args.cache_dir / 'asset-audit.json').read_text())
    assert static['metadataSHA256'] == hashlib.sha256(args.metadata.read_bytes()).hexdigest(), 'Stale metadata cache'
    assert static['baselinePreservation'] and all(row['oldKeysExactlyEqual'] for row in static['baselinePreservation'].values()), 'Baseline export preservation was not established'
    keys = arrays(args.cache_dir / 'exported-body-keys.npz')
    geometry = arrays(args.cache_dir / 'asset-mesh-data.npz')
    auxiliary = json.loads((args.cache_dir / 'auxiliary-key-index.json').read_text())
    regions = arrays(args.regions) if args.regions else {}
    left, right = meta['turnLeftKey'], meta['turnRightKey']
    paw = np.unique(np.concatenate(list(meta['patchIndices'].values())))
    report = {'assetSHA256': static['assetSHA256'], 'metadataSHA256': static['metadataSHA256'],
              'lengthUnit': 'source asset unit', 'turnKeys': [left, right],
              'oldKeysExactlyPreserved': True, 'pawDelta': {}, 'verticalDelta': {},
              'fixedRegionDelta': {}, 'auxiliaryDelta': {}, 'cases': 0,
              'minimumBodyHeight': float('inf'), 'maximumAdditionalEdgeExtension': 0.,
              'maximumAffectedLongEdgeRatio': 0., 'maximumCaseAffectedLongEdgeRatioP99': 0.,
              'longEdgeMinimumLength': .004,
              'limitations': 'Edge statistics compare each posed mesh with and without the head keys. They expose local deformation but are not a visual-naturalness pass.'}
    for key in [left, right]:
        assert key in keys, 'Missing actual exported head key'
        report['pawDelta'][key] = float(np.linalg.norm(keys[key][paw], axis=1).max())
        report['verticalDelta'][key] = float(np.abs(keys[key][:, 2]).max())
        if 'fixedZeroIndices' in regions:
            report['fixedRegionDelta'][key] = float(np.linalg.norm(keys[key][regions['fixedZeroIndices']], axis=1).max())
    for mesh, filename in auxiliary.items():
        data = arrays(args.cache_dir / filename)
        report['auxiliaryDelta'][mesh] = {key: float(np.linalg.norm(data[key], axis=1).max()) for key in [left, right]}
    poses = [('legacyWalk', geometry['points'])]
    poses += [(key, geometry[array]) for key, array in [('canonicalWalk', 'canonicalWalkPoints'), ('run', 'runPoints')] if array in geometry]
    poses += [('rest', geometry['restPoints'][None])]
    edges = geometry['edges']
    a, b = edges[:, 0], edges[:, 1]
    affected = (np.linalg.norm(keys[left][a] - keys[left][b], axis=1) > 1e-10) | (np.linalg.norm(keys[right][a] - keys[right][b], axis=1) > 1e-10)
    lead_cases = [(0., 0.), (1., 0.), (0., 1.), (.5, .5), (1., 1.)]
    for gait, gait_poses in poses:
        for frame, pose in enumerate(gait_poses):
            for amplitude in [.28, .70, 1.]:
                for lean_forward, lean_back in [(0, 0), (1, 0), (0, 1), (1, 1)]:
                    neutral = (geometry['restPoints'] * (1 - amplitude) + pose * amplitude
                               + keys[meta['accelerationForwardKey']] * lean_forward
                               + keys[meta['accelerationBrakeKey']] * lean_back)
                    lengths = np.linalg.norm(neutral[a] - neutral[b], axis=1)
                    long_edges = affected & (lengths > report['longEdgeMinimumLength'])
                    for left_weight, right_weight in lead_cases:
                        points = neutral + keys[left] * left_weight + keys[right] * right_weight
                        changed = np.linalg.norm(points[a] - points[b], axis=1)
                        extension = float((changed - lengths).max())
                        ratios = changed[long_edges] / lengths[long_edges]
                        report['cases'] += 1
                        report['minimumBodyHeight'] = min(report['minimumBodyHeight'], float(points[:, 2].min() - meta['sourceGround']))
                        report['maximumAffectedLongEdgeRatio'] = max(report['maximumAffectedLongEdgeRatio'], float(ratios.max()))
                        report['maximumCaseAffectedLongEdgeRatioP99'] = max(report['maximumCaseAffectedLongEdgeRatioP99'], float(np.quantile(ratios, .99)))
                        if extension > report['maximumAdditionalEdgeExtension']:
                            report['maximumAdditionalEdgeExtension'] = extension
                            report['worstExtensionCase'] = {'gait': gait, 'frame': frame, 'amplitude': amplitude,
                                'leanForward': lean_forward, 'leanBack': lean_back, 'left': left_weight, 'right': right_weight,
                                'edge': edges[int(np.argmax(changed - lengths))].tolist()}
    zeros = [*report['pawDelta'].values(), *report['verticalDelta'].values(), *report['fixedRegionDelta'].values()]
    zeros += [value for mesh in report['auxiliaryDelta'].values() for value in mesh.values()]
    report['passedStructuralAndGround'] = all(value == 0 for value in zeros) and report['minimumBodyHeight'] >= -1e-7
    args.output.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))
    raise SystemExit(0 if report['passedStructuralAndGround'] else 1)


if __name__ == '__main__':
    main()
