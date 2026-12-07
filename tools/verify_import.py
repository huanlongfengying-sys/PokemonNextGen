"""Verify the generated map corpus without loading scripts or altering source files."""
import hashlib
import json
from pathlib import Path
from collections import Counter

root = Path(__file__).resolve().parent.parent
out = root / 'imported'
src = root.parent / 'mkxp-z' / 'Data'
r = json.loads((out / 'report.json').read_text(encoding='utf-8'))
db = json.loads((root / 'imported_database_v2' / 'report.json').read_text(encoding='utf-8'))
index = json.loads((out / 'map_index.json').read_text(encoding='utf-8'))
def sha(p):
    with p.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()
files = {int(p.stem[3:]): p for p in src.glob('Map*.rxdata') if p.stem[3:].isdigit()}
counts = Counter()
seen = set()
bad = []
changed = []
for p in sorted((out / 'maps').glob('*.json')):
    m = json.loads(p.read_text(encoding='utf-8')); mid = m['id']; seen.add(mid)
    t = p.parent / m['tiles_file']
    if not t.is_file() or t.stat().st_size != m['width']*m['height']*m['layers']*2 or sha(t) != m['tiles_sha256']:
        bad.append([mid, 'tile payload'])
    if not (out / 'tilesets' / f"{m['tileset_id']}.json").exists():
        bad.append([mid, 'tileset missing'])
    if mid not in files or sha(files[mid]) != m['source']['sha256']:
        changed.append(mid)
    counts['maps'] += 1
    counts['tiles'] += m['width']*m['height']*m['layers']
    for e in m['events']:
        if e['id'] != e['fields']['id']:
            bad.append([mid, 'event id'])
        counts['events'] += 1
        for page in e['fields']['pages']:
            counts['pages'] += 1
            counts['commands'] += len(page['list'])
blocked = []
for e in r['errors']:
    mid = e['map']; p = files[mid]
    with p.open('rb') as f:
        header = f.read(17)
    blocked.append({'map':mid,'native_wrapper':header.startswith(b'CRACKERS-ASS-HOLE'),'source_sha256':sha(p)})
assert seen.isdisjoint({x['map'] for x in blocked})
assert seen | {x['map'] for x in blocked} == {x['id'] for x in index}
assert all(counts[k] == r[k] for k in ('maps','tiles','events','pages','commands'))
db_changed = [x['name'] for x in db['databases'] if sha(src / x['name']) != x['source']['sha256']]
summary = {'counts':dict(counts),'blocked_maps':len(blocked),'wrapped_maps':sum(x['native_wrapper'] for x in blocked),
           'blocked_map_sources':blocked,'invalid_exports':bad,'source_changed_since_import':changed,'database_source_changed':db_changed,
           'database_decoded':sum(x['status']=='decoded' for x in db['databases']), 'database_blocked':sum(x['status']!='decoded' for x in db['databases'])}
(root / 'verification.json').write_text(json.dumps(summary,indent=2),encoding='utf-8')
print(json.dumps({k:v for k,v in summary.items() if k!='blocked_map_sources'}))
raise SystemExit(2 if bad or changed or db_changed else 0)
