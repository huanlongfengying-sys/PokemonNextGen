"""Materialize only original visual assets for chosen converted maps; no artwork generation."""
import argparse
import ast
import hashlib
import json
from pathlib import Path
import re
import shutil

ROOT = Path(__file__).resolve().parent.parent
p = argparse.ArgumentParser()
p.add_argument('ids', nargs='+', type=int)
p.add_argument('--source', type=Path, default=ROOT.parent / 'mkxp-z')
p.add_argument('--imported', type=Path, default=ROOT / 'imported')
a = p.parse_args()
src = a.source.resolve()
out = ROOT / 'native_input'
out.mkdir(exist_ok=True)
manifest = json.loads((a.imported / 'assets_manifest.json').read_text(encoding='utf-8'))
paths = {r['path'].casefold(): r['path'] for r in manifest}
stems = {}
for r in manifest:
    path = Path(r['path'])
    stems.setdefault(path.with_suffix('').as_posix().casefold(), []).append(r['path'])
pattern_path = src / 'dm_traits/reports/static_sa_native_source_20261128/native_079_000_TileDrawingHelper.txt'
native = pattern_path.read_text(encoding='utf-8')
literal = re.search(r'AUTOTILE_PATTERNS\s*=\s*(\[\s*\[\[.*?\n\s*\])', native, re.S).group(1)
patterns = [pattern for group in ast.literal_eval(literal) for pattern in group]
assert len(patterns) == 48 and all(len(v) == 4 and all(1 <= n <= 48 for n in v) for v in patterns)
def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()

def asset(folder, name, missing, used):
    if not isinstance(name, str) or not name:
        return ''
    key = (folder + '/' + name).casefold()
    matches = [paths[key]] if key in paths else stems.get(key, [])
    # RPGXP images normally use PNG. Do not silently pick arbitrary ambiguous names.
    png = [x for x in matches if x.lower().endswith('.png')]
    if len(png) == 1:
        matches = png
    if len(matches) != 1:
        missing.append({'folder': folder, 'name': name, 'candidates': matches})
        return ''
    rel = matches[0]
    f = (src / rel).resolve()
    if not f.is_relative_to(src):
        raise ValueError('source path escape')
    with f.open('rb') as stream:
        signature = stream.read(17)
    if signature.startswith(b'CRACKERS-ASS-HOLE'):
        missing.append({'folder': folder, 'name': name, 'reason': 'native wrapped asset', 'path': rel, 'sha256': sha(f)})
        return ''
    if f.suffix.lower() == '.png' and not signature.startswith(b'\x89PNG\r\n\x1a\n'):
        missing.append({'folder': folder, 'name': name, 'reason': 'not a PNG', 'path': rel, 'sha256': sha(f)})
        return ''
    target = out / 'assets' / rel
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists() or sha(target) != sha(f):
        shutil.copy2(f, target)
    digest = sha(f)
    assert sha(target) == digest
    used[rel] = digest
    return 'res://native_input/assets/' + rel

for map_id in a.ids:
    m = json.loads((a.imported / 'maps' / f'{map_id}.json').read_text(encoding='utf-8'))
    ts = json.loads((a.imported / 'tilesets' / f"{m['tileset_id']}.json").read_text(encoding='utf-8'))['fields']
    missing, used = [], {}
    regular = asset('Graphics/Tilesets', ts['tileset_name'], missing, used)
    auto = [asset('Graphics/Autotiles', n, missing, used) for n in ts['autotile_names']]
    sprites = []
    for e in m['events']:
        f = e['fields']; pages = f['pages']; g = pages[0]['graphic'] if pages else {}
        name = g.get('character_name', '')
        sprites.append({'id': e['id'], 'x': f['x'], 'y': f['y'], 'name': f['name'],
                        'graphic': g, 'texture': asset('Graphics/Characters', name, missing, used)})
    raw = a.imported / 'maps' / m['tiles_file']
    assert sha(raw) == m['tiles_sha256'] and raw.stat().st_size == 2 * m['width'] * m['height'] * m['layers']
    dest = out / f'{map_id}.tiles'
    shutil.copy2(raw, dest)
    assert sha(dest) == m['tiles_sha256']
    spec = dict(id=map_id, name=m['name'], width=m['width'], height=m['height'], layers=m['layers'],
                tileset_id=m['tileset_id'], tile_file='res://native_input/'+dest.name,
                regular=regular, autotiles=auto, patterns=patterns, events=sprites,
                priorities=ts['priorities']['values'], passages=ts['passages']['values'],
                terrain_tags=ts['terrain_tags']['values'], source_sha256=m['source']['sha256'],
                asset_sha256=used, missing_assets=missing, pattern_sha256=sha(pattern_path))
    (out / f'{map_id}.json').write_text(json.dumps(spec, ensure_ascii=False), encoding='utf-8')
    print(f"Map {map_id}: {m['width']}x{m['height']}x{m['layers']}, assets={len(used)}, missing={len(missing)}")
