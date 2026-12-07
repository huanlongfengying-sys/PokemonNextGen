import json
from pathlib import Path
p=Path('runtime/ecology/data/species_profiles.json')
d=json.loads(p.read_text(encoding='utf8'))
for k,v in d.items():
 if v['tribe_family'] not in {'caterpie','pidgey','spearow','weedle'}: v.pop('tribe_policy',None)
# Explicit authored game ecology, not claims about canon. All 79 families.
groups={
'pack': 'pidgey spearow rattata growlithe mankey tauros doduo nidoranma nidoranfe zubat poliwag magikarp tentacool exeggcute magnemite clefairy'.split(),
'family': 'bulbasaur squirtle sandshrew pikachu vulpix eevee ponyta rhyhorn kangaskhan lapras seel dratini horsea goldeen psyduck chansey weedle'.split(),
'solitary': 'ekans onix cubone abra drowzee gastly meowth farfetchd krabby shellder hitmonchan hitmonlee jynx electabuzz magmar snorlax aerodactyl articuno zapdos moltres mewtwo mew ditto porygon scyther pinsir lickitung tangela kabuto omanyte'.split(),
}
territorial=set('ekans onix scyther pinsir farfetchd cubone krabby electabuzz magmar aerodactyl articuno zapdos moltres mewtwo growlithe mankey tauros spearow nidoranma nidoranfe rhyhorn'.split())
for name,v in d.items():
 f=v['tribe_family']; mode=next((m for m,fs in groups.items() if f in fs),'loose')
 v['social_mode']=mode
 v['territoriality']=85 if f in territorial else 50 if mode=='solitary' else 35 if mode in ('pack','family') else 15
 v['range_radius']=6 if mode=='solitary' else 9 if mode=='family' else 12 if mode=='pack' else 0
 # Use the original tribe owner, no duplicate membership. Retain old policies,
 # including Caterpie's existing loose voluntary organization.
 if mode in ('pack','family') and 'tribe_policy' not in v and v['body']!='aquatic':
  v['tribe_policy']={'maturity':2880,'weights':[0.25,0.35,0.20,0.20],'food':{'tree':'tree','grass':'grass','seed':'seed','flower':'flower','charge':'charge','root_light':'tree'}.get(v['diet'],'tree'),'tree_divisor':40,'formation':False,'patrol_record':False}
# Policies must match within family including aquatic life-stage transitions.
for v in d.values():
 f=v['tribe_family']
 policy=next((x['tribe_policy'] for x in d.values() if x['tribe_family']==f and 'tribe_policy' in x),None)
 if policy is not None: v['tribe_policy']=policy
p.write_text(json.dumps(d,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
print('species',len(d),'families',len({v['tribe_family'] for v in d.values()}))
