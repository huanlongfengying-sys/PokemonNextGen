from pathlib import Path
import re,json,hashlib
root=Path(__file__).resolve().parents[1]
source=root.parent/'宝可梦超世代/dm_traits/reports/static_sa_native_source_20261128/native_404_000______.txt'
data=json.loads((root/'runtime/ecology/data/legacy_items.json').read_text(encoding='utf8'))['items']
raw=json.loads((root/'imported_database_v2/database/moves.dat.json').read_text(encoding='utf8'))
moves={v['id']['$symbol']:v['type']['$symbol'] for _,v in raw['data']['$hash']}
pool={}
for id,row in data.items():
 if row['field_use']==5 and row.get('move') in moves:
  pool.setdefault(moves[row['move']],[]).append(id)
rows={}
for id,block in re.findall(r'ItemHandlers::UseFromBag.add\(:(\w+),\s*proc\s*\{\s*\|item\|(.*?)next 1',source.read_text(encoding='utf8'),re.S):
 if 'machinepack' not in data.get(id,{}).get('flags',[]):continue
 typ=re.search(r'GameData::Move.get\(item.move\).type\s*==\s*:(\w+)',block).group(1)
 count=3 if '3.times' in block else 1
 assert len(pool[typ])>0
 rows[id]={'type':typ,'count':count}
assert set(rows)=={id for id,v in data.items() if 'machinepack' in v['flags']},(len(rows),set(rows))
out={'schema':1,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'packs':rows,'pools':{k:sorted(pool[k]) for k in {r['type'] for r in rows.values()}}}
(root/'runtime/ecology/data/legacy_machine_packs.json').write_text(json.dumps(out,separators=(',',':')),encoding='utf8')
print('native packs',len(rows),'types',len(out['pools']),'pool_items',sum(len(v) for v in out['pools'].values()))

