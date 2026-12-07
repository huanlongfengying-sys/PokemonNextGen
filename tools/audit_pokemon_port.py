"""Static coverage inventory. Does not import/instantiate the Godot game or run tests."""
from pathlib import Path
import collections,json,re
ROOT=Path(__file__).resolve().parent.parent
DB=ROOT/'imported_database_v2'/'database'
RUNTIME=ROOT/'runtime'
def rows(name):
    return [v for _,v in json.loads((DB/(name+'.dat.json')).read_text(encoding='utf-8'))['data']['$hash']]
def ident(v): return v['$symbol'] if isinstance(v,dict) and '$symbol' in v else v
species=rows('species'); items=rows('items')
effect_source=(RUNTIME/'pokemon_item_use.gd').read_text(encoding='utf-8')+(RUNTIME/'pokemon_contest_food.gd').read_text(encoding='utf-8')
capture_source=(RUNTIME/'pokemon_capture.gd').read_text(encoding='utf-8')
evo_source=(RUNTIME/'pokemon_evolution.gd').read_text(encoding='utf-8')
declared=set(re.findall(r'"([A-Z][A-Z0-9_]+)"',effect_source))
balls=set(re.findall(r'"([A-Z][A-Z0-9_]+)"',re.search(r'const BALLS := \[(.*?)\]',capture_source,re.S).group(1)))
methods=set(re.findall(r'"([A-Za-z][A-Za-z0-9]+)"',evo_source))
field_source=(RUNTIME/'pokemon_field_items.gd').read_text(encoding='utf-8')
field_ids={'REPEL','SUPERREPEL','MAXREPEL','BLACKFLUTE','WHITEFLUTE','SACREDASH'}
pack_prefixes=set(re.findall(r'"([A-Z]+)":',re.search(r'const TYPES := \{(.*?)\}',field_source,re.S).group(1)))
pack_ids={f'{prefix}PACK{grade}' for prefix in pack_prefixes for grade in (1,2)}
forward=[(ident(s['id']),ident(e[0]),ident(e[1]),ident(e[2])) for s in species for e in s.get('evolutions',[]) if isinstance(e,list) and len(e)>=4 and not e[3]]
item_evos={param for _,_,method,param in forward if method in ['Item','ItemMale','ItemFemale','ItemDay','ItemNight','ItemHappiness'] and isinstance(param,str)}
group=collections.defaultdict(list)
for i in items:
    id=ident(i['id']); field=i['field_use']; battle=i['battle_use']; flags=i.get('flags',[])
    if 'PokeBall' in flags:
        category='ball_rule_declared' if id in balls else 'ball_effect_not_ported'
    elif field in [3,4,5] and i.get('move') is not None: category='machine_data_route'
    elif id in item_evos: category='evolution_data_route'
    elif id in pack_ids and field==2: category='machine_pack_candidate_catalog_blocked'
    elif id in field_ids and field==2: category='field_state_candidate'
    elif id in declared or id.endswith('MINT'): category='explicit_item_candidate'
    elif field!=0: category='field_effect_not_ported'
    elif battle!=0: category='battle_effect_not_ported'
    else: category='no_direct_use_or_passive_requires_owner'
    group[category].append({'id':id,'field_use':field,'battle_use':battle,'flags':flags})
evo_counts=collections.Counter(method for _,_,method,_ in forward)
art=json.loads((RUNTIME/'pokemon_art'/'manifest.json').read_text(encoding='utf-8'))
report={'status':'static inventory only; not compile or gameplay proof','item_total':len(items),'species_total':len(species),'category_counts':{k:len(v) for k,v in group.items()},'item_categories':dict(group),'evolution_method_counts':dict(evo_counts),'unported_or_special_evolution_methods':{m:n for m,n in evo_counts.items() if (m not in methods and m!='Shedinja') or m=='None'},'split_evolution_candidate_rows':evo_counts.get('Shedinja',0),'art_counts':{k:len(v) for k,v in art.items()}}
(RUNTIME/'pokemon_port_coverage.json').write_text(json.dumps(report,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
print(json.dumps({k:v for k,v in report.items() if k!='item_categories'},ensure_ascii=False))
