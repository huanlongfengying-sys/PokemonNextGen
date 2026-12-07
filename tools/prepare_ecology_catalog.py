"""Extract exact family data and dependencies; preserve imported record semantics."""
import json, hashlib
from pathlib import Path
root=Path(__file__).resolve().parents[1]
source=root/'imported_database_v2/database'
out=root/'runtime/ecology/data/individual_catalog.json'
def decode(v):
    if isinstance(v,list): return [decode(x) for x in v]
    if isinstance(v,dict):
        if '$symbol' in v: return v['$symbol']
        if '$hash' in v: return {str(decode(k)):decode(x) for k,x in v['$hash']}
        return {k:decode(x) for k,x in v.items()}
    return v
def load(name):
    p=source/(name+'.dat.json'); raw=p.read_bytes(); rows=json.loads(raw)['data']['$hash']
    return {decode(v['id']):decode(v) for _,v in rows if isinstance(v,dict) and 'id' in v},hashlib.sha256(raw).hexdigest()
species,hs=load('species'); profiles=json.loads((root/'runtime/ecology/data/species_profiles.json').read_text(encoding='utf8')); family={k:species[k] for k,v in profiles.items() if v['behavior']!='burrower'}
moves,hm=load('moves'); abilities,ha=load('abilities'); items,hi=load('items')
move_ids={m for s in family.values() for _,m in s['moves']} | {'ELECTROWEB','SHADOWBALL','EMBER','WATERGUN','POISONSTING','ICEBEAM','THUNDERSHOCK','PROTECT','BITE','CRUNCH','PECK','WINGATTACK','SCRATCH','IRONTAIL','HARDEN','IRONDEFENSE','AGILITY','SWORDSDANCE','CALMMIND','NASTYPLOT','BULKUP','BIND','WRAP','RECOVER','ROOST','SLACKOFF','SOFTBOILED','COUNTER','DOUBLEHIT','FURYSWIPES','FURYATTACK','GROWL','SCREECH','QUICKATTACK','EARTHQUAKE','DISCHARGE','MINIMIZE','DIG','MIMIC','TRANSFORM'}
move_ids.update(json.loads((root/"runtime/ecology/data/showdown_generated_recipes.json").read_text(encoding="utf-8")))
ability_ids={a for s in family.values() for a in s['abilities']+s['hidden_abilities']}
item_ids=set('POKEBALL MUSCLEBAND WISEGLASSES LIFEORB SILKSCARF CHARCOAL MYSTICWATER MAGNET MIRACLESEED NEVERMELTICE BLACKBELT POISONBARB SOFTSAND SHARPBEAK TWISTEDSPOON SILVERPOWDER HARDSTONE SPELLTAG DRAGONFANG BLACKGLASSES METALCOAT FAIRYFEATHER ORANBERRY SITRUSBERRY CHERIBERRY CHESTOBERRY PECHABERRY RAWSTBERRY ASPEARBERRY LUMBERRY EVIOLITE LEFTOVERS SHELLBELL ROCKYHELMET FOCUSSASH SOOTHEBELL SAFETYGOGGLES'.split())
print('Unavailable exact native items:',sorted(item_ids-items.keys()))
out.write_text(json.dumps({'schema':1,'source_sha256':{'species':hs,'moves':hm,'abilities':ha,'items':hi},'tables':{'species':family,'moves':{k:moves[k] for k in sorted(move_ids)},'abilities':{k:abilities[k] for k in sorted(ability_ids)},'items':{k:items[k] for k in sorted(item_ids & items.keys())}}},ensure_ascii=False,indent=2),encoding='utf-8')
print('Exact family records:',len(family),'moves:',len(move_ids),'abilities:',len(ability_ids),'bytes:',out.stat().st_size)

# The same declarations compile the optional burrowing behavior catalog.
burrowers={k:species[k] for k,v in profiles.items() if v['behavior']=='burrower'}
bm={m for row in burrowers.values() for _,m in row['moves']}
ba={a for row in burrowers.values() for a in row['abilities']+row['hidden_abilities']}
(out.parent/'rodent_catalog.json').write_text(json.dumps({'schema':1,'tables':{'species':burrowers,'moves':{k:moves[k] for k in sorted(bm)},'abilities':{k:abilities[k] for k in sorted(ba)}}},ensure_ascii=False,indent=2),encoding='utf8')
