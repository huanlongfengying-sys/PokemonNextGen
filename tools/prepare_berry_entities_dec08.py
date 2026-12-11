"""Native local NM art + Essentials growth data + PokeAPI physical berry sizes.
Ecological nutrition is an explicit game-balance model, not official food data.
Never decode wrapped game assets; only use verified plaintext donors.
"""
import csv, hashlib, json, re, struct, subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT.parent/'mkxp-z'/'Graphics'
DATA=ROOT/'runtime/ecology/data'
WORK=ROOT/'.motion-unification/berry-dec08'
OWNER='berry-system-dec08'
def decode(v):
    if isinstance(v,list): return [decode(x) for x in v]
    if isinstance(v,dict):
        if '$symbol' in v:return v['$symbol']
        return {k:decode(x) for k,x in v.items()}
    return v
items={decode(v['id']):decode(v) for _,v in json.loads((ROOT/'imported_database_v2/database/items.dat.json').read_text(encoding='utf8'))['data']['$hash'] if isinstance(v,dict) and 'id' in v}
lookup={x['id']:x['identifier'].replace('-','').upper() for x in csv.DictReader((WORK/'items.csv').open(encoding='utf8'))}
official={lookup[x['item_id']]:x for x in csv.DictReader((WORK/'berries.csv').open(encoding='utf8'))}
growth={}
parts=re.split(r'\[(\w+)\]',(WORK/'essentials_berry_plants.txt').read_text(encoding='utf8'))
for ident,body in zip(parts[1::2],parts[2::2]):
    hours=re.search(r'HoursPerStage\s*=\s*(\d+)',body)
    yield_=re.search(r'Yield\s*=\s*(\d+)\s*,\s*(\d+)',body)
    dry=re.search(r'DryingPerHour\s*=\s*(\d+)',body)
    if hours and yield_:growth[ident]=(int(hours[1]),int(yield_[1]),int(yield_[2]),int(dry[1]) if dry else 10)
def copy(path,target):
    raw=path.read_bytes()
    assert raw[:8]==b'\x89PNG\r\n\x1a\n' and raw[12:16]==b'IHDR',path
    rel=target.relative_to(ROOT).as_posix()
    subprocess.run(['python','tools/maker_file_claim.py','claim',OWNER,rel],cwd=ROOT,check=True,stdout=subprocess.DEVNULL)
    try:
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes(raw)
    finally:subprocess.run(['python','tools/maker_file_claim.py','release',OWNER,rel],cwd=ROOT,check=True,stdout=subprocess.DEVNULL)
    return {'path':rel,'source':str(path),'sha256':hashlib.sha256(raw).hexdigest(),'dimensions':list(struct.unpack('>II',raw[16:24]))}
rows={}
for ident,record in sorted(official.items(),key=lambda pair:int(pair[1]['id'])):
    assert ident in items,ident
    tree=SRC/'Characters'/f'NM_berrytree_{ident}.png'
    shared=not tree.exists()
    if shared:tree=SRC/'Characters'/'NM_berrytree_ORANBERRY.png'
    icon=SRC/'Items'/f'NM_{ident}.png'
    row=items[ident]
    hours,minimum,maximum,dry=growth.get(ident,(24,2,5,10))
    mm=int(record['size'] or 65)
    # Normalized nutrition per single fruit: edible mass proxy, bounded
    # so unusually large dex dimensions do not create absurd free meals.
    nutrition=round(max(10,min(65,12+0.38*mm)),2)
    hydration=round(max(1,min(12,1.5+0.065*mm)),2)
    rows[ident]={'item':row,'size_mm':mm,'size_estimated':not bool(record['size']),
        'nutrition':nutrition,'hydration':hydration,'original_hours_per_stage':hours,
        'stage_hours':max(12,min(24,round(12+hours/2))),
        'yield_min':minimum,'yield_max':maximum,'soil_dryness':dry,
        'tree':copy(tree,DATA/'berries'/f'tree_{ident}.png'),
        'icon':copy(icon,DATA/'berries'/f'fruit_{ident}.png'),
        'shared_tree_art':shared}
assert len(rows)==68,len(rows)
# Fan-game sizes and ecological nutrition are balance choices, not canonical
# measurements. G. fruits use the respective original species' growth sheet
# as a donor; their fruit pixels always use the exact imported item art.
fan={
    'NERAMILBERRY':('ROSELIBERRY',31.0,5.0,21,1,4),
    'STELLARLIECHIBERRY':('LIECHIBERRY',43.0,4.0,24,1,3),
    'GPOMEGBERRY':('POMEGBERRY',42.0,6.0,22,1,4),
    'GKELPSYBERRY':('KELPSYBERRY',30.0,5.5,22,1,4),
    'GQUALOTBERRY':('QUALOTBERRY',33.0,4.5,22,1,4),
    'GHONDEWBERRY':('HONDEWBERRY',39.0,6.5,22,1,4),
    'GGREPABERRY':('GREPABERRY',35.0,7.0,22,1,4),
    'GTAMATOBERRY':('TAMATOBERRY',45.0,8.0,22,1,4),
    'AWAKABERRY':('BLUKBERRY',36.0,6.0,24,1,3),
    'MIRAGEBANANA':('NANABBERRY',51.0,5.0,18,2,5),
    'XZ_EDENBERRY':('ENIGMABERRY',60.0,9.0,24,1,2),
}
for ident,(base,nutrition,hydration,hours,minimum,maximum) in fan.items():
    exact=SRC/'Characters'/f'HS_berrytree{ident}.png'
    shared=not exact.exists()
    tree=SRC/'Characters'/f'NM_berrytree_{base}.png' if shared else exact
    rows[ident]={'item':items[ident],'fan':True,'size_mm':None,'size_estimated':True,
        'nutrition':nutrition,'hydration':hydration,'stage_hours':hours,
        'yield_min':minimum,'yield_max':maximum,'soil_dryness':growth[base][3],
        'tree':copy(tree,DATA/'berries'/f'tree_{ident}.png'),
        'icon':copy(SRC/'Items'/f'{ident}.png',DATA/'berries'/f'fruit_{ident}.png'),
        'shared_tree_art':shared,'tree_donor':base if shared else ident}
# The actual Hope field handler converts one CROSSSEED and one SACREDAQUA
# into CROSSROSE. It is not an edible berry or a naturally spawning bush.
special={}
for ident in ('CROSSSEED','SACREDAQUA','CROSSROSE'):
    special[ident]={'item':items[ident],
        'icon':copy(SRC/'Items'/f'{ident}.png',DATA/'berries'/f'fruit_{ident}.png')}
special['CROSSSEED'].update({'nutrition':0,'hydration':0,'recipe':{'SACREDAQUA':1,'CROSSROSE':1},'source_handler':'dm_traits/lib/hope_db6.rb'})
assert len(rows)==79
result={'schema':2,'source':'Local NM and Hope art and exact imported item records; Pokemon Essentials PBS/berry_plants.txt; PokeAPI berries.csv/items.csv','nutrition_model':'fictional ecological balance; 0.2 * nutrition / body food demand; hydration uses size demand; stage hours adapted to ecology time','rows':rows,'special_items':special,'excluded_fan_items':[k for k,v in items.items() if 'Berry' in v.get('flags',[]) and k not in rows and k not in special]}
result['planted_art']=copy(SRC/'Characters'/'NM_berrytreeplanted.png',DATA/'berries'/'planted.png')
(DATA/'berry_catalog.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf8')
print(json.dumps({'rows':len(rows),'exact_tree_art':sum(not r['shared_tree_art'] for r in rows.values()),'shared':[k for k,r in rows.items() if r['shared_tree_art']],'excluded_fan_items':result['excluded_fan_items']},ensure_ascii=False))
