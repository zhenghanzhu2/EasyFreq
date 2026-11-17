"""Reconstruct actual USDZ morph targets from Swift DEBUG audit JSON records.

The mesh comes from the exported USDZ, not the generation script. Samples may
be plain JSON, a JSON array, JSONL, or system log lines with groundingAudit=.
Every planted paw is compared against the recorded world anchor independently,
so sparse logs cannot silently combine two different contact intervals.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np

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
    geom = np.load(cache_dir / 'asset-mesh-data.npz')
    targets = np.load(cache_dir / 'exported-body-keys.npz')
    basis = targets['basis']
    edges = geom['edges']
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
        'expectedBodyKeyCount': len(targets.files) - 1,
        'maxSoleWorldError': 0., 'maxWholePawWorldError': 0.,
        'minimumMeshAboveGround': float('inf'), 'minimumPlantedFeet': 4,
        'maxSourceCorrection': 0., 'maxFootYaw': 0.,
        'assignedReadbackSamples': 0, 'bodyKeyCounts': [], 'maxAssignedWeightError': 0.,
        'engineSamples': {},
        'unknownKeys': [], 'runtimeErrors': [], 'records': [],
        'limitations': 'Checks only supplied runtime samples; does not establish inter-sample continuity or frame rate.',
    }
    assert samples, 'No runtime audit samples were found'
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
        for key, value in row['weights'].items():
            if not value:
                continue
            if key not in targets:
                summary['unknownKeys'].append(key)
                continue
            points += targets[key] * value
            if key not in [n for group in meta['correctiveNames'].values() for n in group.values()]:
                neutral += targets[key] * value
            if key in meta['frameKeys'] or key == meta['restKey']:
                pose_sum += value
        world = (yup(points) * scale + offset) @ rotation.T + root
        ground = meta['sourceGround'] * scale + offset[1]
        min_y = float(world[:, 1].min() - ground)
        summary['minimumMeshAboveGround'] = min(summary['minimumMeshAboveGround'], min_y)
        supports = sum(bool(a['planted']) for a in row['anchors'].values())
        summary['minimumPlantedFeet'] = min(summary['minimumPlantedFeet'], supports)
        errors = {}
        for name, anchor in row['anchors'].items():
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
        lower, upper, mix = row['frameLower'], row['frameUpper'], row['mix']
        influence = (1 - row['rest']) * row.get('stepAmplitude', 1.)
        reference = geom['referencePoints'] if 'referencePoints' in geom else geom['points']
        original = (reference[lower] * (1 - mix) + reference[upper] * mix) * influence + geom['restPoints'] * (1 - influence)
        summary['maxSourceCorrection'] = max(summary['maxSourceCorrection'], row.get('maxFootCorrection', 0.))
        summary['maxFootYaw'] = max(summary['maxFootYaw'], row.get('maxFootYaw', 0.))
        summary['records'].append({
            'sample': number, 'time': row['time'], 'phase': lower + mix,
            'rest': row['rest'], 'stepAmplitude': row.get('stepAmplitude', 1.),
            'poseWeightSum': pose_sum, 'minimumMeshAboveGround': min_y,
            'footErrors': errors,
            'edgeVersusUncorrectedCandidate': edge_metrics(points, neutral, edges, scale),
            'edgeVersusOriginalSource': edge_metrics(points, original, edges, scale),
        })
    summary['unknownKeys'] = sorted(set(summary['unknownKeys']))
    summary['bodyKeyCounts'] = sorted(set(summary['bodyKeyCounts']))
    summary['passedContactAndGround'] = (summary['maxSoleWorldError'] < 1e-4
        and summary['maxWholePawWorldError'] < 1e-4
        and summary['minimumMeshAboveGround'] > -1e-4
        and summary['minimumPlantedFeet'] >= 2
        and not summary['runtimeErrors'] and not summary['unknownKeys']
        and summary['maxAssignedWeightError'] < 1e-6
        and (not summary['bodyKeyCounts'] or summary['bodyKeyCounts'] == [summary['expectedBodyKeyCount']]))
    return summary


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('input', type=Path)
    parser.add_argument('--cache-dir', type=Path, required=True,
                        help='Output directory from audit_grounded_asset.py')
    parser.add_argument('--asset', type=Path, default=ASSETS / 'cat_GroundedWalk.usdz')
    parser.add_argument('--metadata', type=Path, default=ASSETS / 'grounded_cat_motion.json')
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    result = validate(args.input, args.cache_dir, args.asset, args.metadata)
    output = args.output or args.input.with_suffix('.mesh-audit.json')
    output.write_text(json.dumps(result, indent=2) + '\n')
    compact = {key: value for key, value in result.items() if key != 'records'}
    compact['meshWorstCases'] = {
        comparison: {metric: max(record[comparison][metric] for record in result['records'])
                     for metric in result['records'][0][comparison]}
        for comparison in ['edgeVersusUncorrectedCandidate', 'edgeVersusOriginalSource']}
    print(json.dumps(compact, indent=2))
    raise SystemExit(0 if result['passedContactAndGround'] else 1)
