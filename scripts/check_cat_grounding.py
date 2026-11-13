"""Validate the grounding registration against source PNG alpha (requires Pillow)."""
from pathlib import Path
import re
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / '轻松频率/PetRoom.swift').read_text()
entries = re.findall(
    r'"([^"\n]+)": \.init\(bounds: CGRect\(x: (\d+), y: (\d+), width: (\d+), height: (\d+)\), contacts: \[(.*?)\]\)',
    source,
)
assets = ROOT / '轻松频率/Artwork/Cats/Mikan'
assert len(entries) == 29, f'Expected 29 registered assets, got {len(entries)}'
for name, x, y, width, height, contacts in entries:
    paths = list(assets.rglob(name + '.png'))
    assert len(paths) == 1, (name, 'missing or ambiguous asset')
    image = Image.open(paths[0])
    assert image.size == (1024, 1024), (name, 'registration expects 1024px canvas')
    measured = image.getchannel('A').point(lambda value: 255 if value > 160 else 0).getbbox()
    x, y, width, height = map(int, (x, y, width, height))
    assert measured == (x, y, x + width, y + height), (name, measured, 'recalibrate changed asset')
    for foot_x, foot_y in re.findall(r'CGPoint\(x: ([\d.]+), y: ([\d.]+)\)', contacts):
        assert x <= float(foot_x) <= x + width and y <= float(foot_y) <= y + height, (name, 'contact outside silhouette bounds')
    if name.startswith('wc_') or name in ('KittenHero', 'KittenHeroBlink', 'KittenHeroEar'):
        assert contacts, (name, 'missing paw contacts')
print('PASS: 29 source PNG registrations; walking and sitting paw contacts present and in bounds.')
