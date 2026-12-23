import csv,io,json,re,urllib.request,hashlib,collections
from pathlib import Path
base='https://raw.githubusercontent.com/PokeAPI/pokeapi/master/data/v2/csv/'
hashes={}
def load(name):
 b=urllib.request.urlopen(base+name+'.csv',timeout=20).read()
 hashes[name]=hashlib.sha256(b).hexdigest()
 return list(csv.DictReader(io.StringIO(b.decode('utf-8'))))
loc={r['id']:r['identifier'] for r in load('locations') if r['region_id']=='1'}
areas={r['id']:loc[r['location_id']] for r in load('location_areas') if r['location_id'] in loc}
slots={r['id']:int(r['rarity']) for r in load('encounter_slots') if r['encounter_method_id'] in ('1','2','3','4','5','6')}
versions={r['id']:r['identifier'] for r in load('versions') if r['identifier'] in ('firered','leafgreen')}
print('versions',versions,'locations',sorted(loc.values()),flush=True)
scope=json.loads(Path('.godotmaker/KANTO_SCOPE.json').read_text(encoding='utf-8'))
root={s:f['root'] for f in scope['families'] for s in f['members']}
species=scope['species']
# original index is explicitly 001..151
assert species[0]=='BULBASAUR' and species[-1]=='MEW'
res=collections.defaultdict(dict)
for r in load('encounters'):
 if r['version_id'] not in versions or r['location_area_id'] not in areas or r['encounter_slot_id'] not in slots:continue
 num=int(r['pokemon_id'])
 if not 1<=num<=151:continue
 name=root[species[num-1]]
 place=areas[r['location_area_id']]
 res[place][name]=max(res[place].get(name,0),slots.get(r['encounter_slot_id'],1))
out={'source':base,'versions':versions,'sha256':hashes,'locations':dict(res)}
Path('runtime/ecology/data/kanto_regional_encounters.json').write_text(json.dumps(out,indent=2,ensure_ascii=False),encoding='utf-8')
print('output',len(res),'families',len({s for row in res.values() for s in row}),flush=True)

