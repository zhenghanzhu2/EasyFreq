"""Validate actual RGBA deliverables before video encoding. Requires Pillow.

python3 check_render_sequence.py /path/to/frames --count 144 --width 768 --height 768
"""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('directory', type=Path)
parser.add_argument('--count', required=True, type=int)
parser.add_argument('--width', required=True, type=int)
parser.add_argument('--height', required=True, type=int)
parser.add_argument('--fps', type=int, default=24)
args = parser.parse_args()
expected = [f'{index:04d}.png' for index in range(1, args.count + 1)]
actual = sorted(path.name for path in args.directory.glob('*.png'))
if actual != expected:
    raise SystemExit(f'Frame list mismatch. Missing: {sorted(set(expected)-set(actual))}; extra: {sorted(set(actual)-set(expected))}')
hashes = []
edge_max = 0
first = last = None
for name in expected:
    path = args.directory / name
    with Image.open(path) as image:
        image.load()
        if image.mode != 'RGBA' or image.size != (args.width, args.height):
            raise SystemExit(f'{name}: expected RGBA {args.width}x{args.height}, got {image.mode} {image.size}')
        alpha = image.getchannel('A')
        if alpha.getextrema() != (0, 255):
            raise SystemExit(f'{name}: missing transparent or opaque pixels')
        edges = [alpha.crop(box).getextrema()[1] for box in (
            (0, 0, args.width, 1), (0, args.height-1, args.width, args.height),
            (0, 0, 1, args.height), (args.width-1, 0, args.width, args.height))]
        edge_max = max(edge_max, *edges)
        if max(edges) > 0:
            raise SystemExit(f'{name}: shadow reaches canvas edge, alpha={max(edges)}')
        hashes.append(hashlib.sha256(image.tobytes()).hexdigest())
        if first is None:
            first = image.copy()
        last = image.copy()
if len(set(hashes)) <= 1:
    raise SystemExit('All frames are identical: this is a static placeholder, not the final animation')
print(json.dumps({'frames': len(actual), 'fps': args.fps, 'durationSeconds': len(actual)/args.fps,
                  'size': [args.width, args.height], 'uniquePixelFrames': len(set(hashes)),
                  'maximumCanvasEdgeAlpha': edge_max,
                  'firstLastMeanChannelDifference': ImageStat.Stat(ImageChops.difference(first, last)).mean}, indent=2))
