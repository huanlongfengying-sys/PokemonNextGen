"""Compile explicitly declared physiology/anatomy, not type-based guesses."""
import json, math
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'runtime/ecology'
p=json.loads((root/'data/species_profiles.json').read_text(encoding='utf8'))
native=json.loads((root/'data/kanto_catalog.json').read_text(encoding='utf8'))['tables']['species']
assert set(p)==set(native) and len(p)==151
parts={'mouth','beak','wing','talon','claw','tail','wrap','body','hand','foot'}
bodies={'worm','fixed','winged','bird','biped','quadruped','serpent','aquatic','floating'}
types={'NORMAL','FIRE','WATER','ELECTRIC','GRASS','ICE','FIGHTING','POISON','GROUND','FLYING','PSYCHIC','BUG','ROCK','GHOST','DRAGON','DARK','STEEL','FAIRY'}
for k,v in p.items():
    assert k in native and v['body'] in bodies and set(v['parts'])<=parts and len(set(v['parts']))==len(v['parts']), k
    assert set(v['innate_energy'])<=types and v['energy_policy']=='learned',k
    assert set(v['techniques'])<={'line','ball','net','cloud','part_contact','self_boost','self_heal'} and len(set(v['techniques']))==len(v['techniques']),k
    assert v['techniques'] and v['innate_energy'] and len(set(v['innate_energy']))==len(v['innate_energy']),k
    if 'part_contact' in v['techniques']: assert v['mobile'] and set(v['parts'])&{'mouth','beak','wing','claw','tail','talon','body','hand','foot'},k
    if not v['mobile']: assert all(t in {'self_heal','self_boost'} for t in v['techniques']),k
    assert all(len(v[f])==3 and all(isinstance(x,(int,float)) and math.isfinite(x) and x>0 for x in v[f]) for f in ['volume','projection']),k
    assert (v['offspring'] in p or v['offspring']=='' and 'breed' not in v) and v.get('evolution',k) in p,k
    assert v['initial_level'] in range(1,101) and v['scale']>0 and v['clearance']>0,k
    assert v['life_stage'] in ['larva','pupa','adult'] and v['behavior'] in ['general','bird','burrower'],k
    assert v['social_mode'] in ['solitary','family','pack','loose'] and type(v['territoriality']) is int and 0<=v['territoriality']<=100 and v['range_radius'] in [0,6,9,12],k
    t=v['thermal']; assert set(t)=={'optimum','ambient_weight','exchange','tolerance','speed_deadband'} and all(isinstance(x,(int,float)) and math.isfinite(x) for x in t.values()) and 0<t['optimum']<=55 and 0<=t['ambient_weight']<=1 and 0<t['exchange']<=1 and 0<=t['speed_deadband']<=t['tolerance']<=30,k
    breath=v['respiration']; assert set(breath)=={'medium','reserve_ticks'} and breath['medium'] in ['air','both','water'] and type(breath['reserve_ticks']) is int and 60<=breath['reserve_ticks']<=36000,k
    m=v['metabolism']; assert set(m)=={'residue_per_unit','deposit_threshold','susceptibility'} and set(m['residue_per_unit'])=={'leaf','seed','nectar','water','meat'} and all(type(x) is int and 0<=x<=1000 for x in m['residue_per_unit'].values()) and type(m['deposit_threshold']) is int and 100<=m['deposit_threshold']<=100000 and 0<=m['susceptibility']<=2,k
    assert v['asset_group'] in ['', 'kanto/'],k
    for suffix in ['', '_shiny']:
        asset=root/'data'/(v['asset_group']+k+suffix+'.png')
        fallback=root/'data'/(v['asset_group']+k+suffix+'.b64.txt')
        assert asset.exists() or fallback.exists(), str(asset)
    if v['life_stage']!='adult':assert v['evolution'] in p and v['evolution_level']>0,k
policies={}
for k,v in p.items():
    if 'tribe_policy' not in v: continue
    family=v['tribe_family']; policy=v['tribe_policy']
    if family not in policies: policies[family]={**policy,'mature':[]}
    assert all(policies[family][f]==x for f,x in policy.items()), family
    if v['life_stage']=='adult': policies[family]['mature'].append(k)
# Extension species is installed separately from the exact 151 Kanto records.
policies['human']={'maturity':0,'weights':[0.1,0.5,0.2,0.2],'food':'berry','tree_divisor':40,'formation':False,'patrol_record':False,'mature':['HUMAN']}
(root/'ecology_species_registry.gd').write_text('extends RefCounted\n## Generated from data/species_profiles.json by tools/build_ecology_species_registry.py.\nconst PROFILES='+json.dumps(p,ensure_ascii=False,separators=(',',':'))+'\nconst TRIBE_POLICIES='+json.dumps(policies,ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf8')
print('Validated declarations:',len(p))
