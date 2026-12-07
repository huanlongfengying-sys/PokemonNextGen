"""Authoring aid for isolated Kanto ecology declarations.

Rows classify visible anatomy, food source, and medium. Native height/weight
set provisional collision size. Original sprite sheet bounds are recorded
separately because a whole 4x4 sheet cannot measure one physical body.
Existing hand tuned declarations are never rewritten.
"""
import copy
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / 'runtime/ecology/data'
# id body food parts medium shelter. Food is an existing finite resource kind;
# empty means that this ecology currently has no honest feeding implementation.
ROWS = '''
BULBASAUR quadruped tree mouth,body ground ground
IVYSAUR quadruped tree mouth,body ground ground
VENUSAUR quadruped tree mouth,body ground ground
CHARMANDER biped meat mouth,claw,tail,body ground ground
CHARMELEON biped meat mouth,claw,tail,body ground ground
CHARIZARD winged meat mouth,claw,wing,tail,body air ground
SQUIRTLE biped tree mouth,claw,tail,body amphibious bank
WARTORTLE biped tree mouth,claw,tail,body amphibious bank
BLASTOISE quadruped tree mouth,claw,tail,body amphibious bank
EKANS serpent meat mouth,wrap,body ground ground
ARBOK serpent meat mouth,wrap,body ground ground
RAICHU biped seed mouth,claw,tail,body ground ground
SANDSHREW biped seed mouth,claw,body burrow burrow
SANDSLASH biped seed mouth,claw,body burrow burrow
NIDORANfE quadruped grass mouth,claw,body ground ground
NIDORINA quadruped grass mouth,claw,body ground ground
NIDOQUEEN biped grass mouth,claw,tail,body ground ground
NIDORANmA quadruped grass mouth,claw,body ground ground
NIDORINO quadruped grass mouth,claw,body ground ground
NIDOKING biped grass mouth,claw,tail,body ground ground
CLEFAIRY biped seed mouth,claw,body ground ground
CLEFABLE biped seed mouth,claw,wing,body ground ground
VULPIX quadruped meat mouth,claw,tail,body ground ground
NINETALES quadruped meat mouth,claw,tail,body ground ground
JIGGLYPUFF biped seed mouth,body ground ground
WIGGLYTUFF biped seed mouth,body ground ground
ZUBAT winged meat mouth,wing,body air cave
GOLBAT winged meat mouth,wing,body air cave
ODDISH biped tree mouth,body ground ground
GLOOM biped tree mouth,body ground ground
VILEPLUME biped tree mouth,body ground ground
PARAS quadruped tree mouth,claw,body ground ground
PARASECT quadruped tree mouth,claw,body ground ground
VENONAT biped tree mouth,body ground ground
VENOMOTH winged flower mouth,wing,body air tree
DIGLETT worm seed mouth,body burrow burrow
DUGTRIO worm seed mouth,body burrow burrow
MEOWTH quadruped meat mouth,claw,tail,body ground ground
PERSIAN quadruped meat mouth,claw,tail,body ground ground
PSYDUCK biped meat mouth,beak,claw,tail,body amphibious bank
GOLDUCK biped meat mouth,beak,claw,tail,body amphibious bank
MANKEY biped tree mouth,claw,tail,body climb tree
PRIMEAPE biped tree mouth,claw,body ground ground
GROWLITHE quadruped meat mouth,claw,tail,body ground ground
ARCANINE quadruped meat mouth,claw,tail,body ground ground
POLIWAG aquatic grass mouth,tail,body water water
POLIWHIRL biped grass mouth,tail,body amphibious bank
POLIWRATH biped grass mouth,body amphibious bank
ABRA biped seed mouth,claw,tail,body ground ground
KADABRA biped seed mouth,claw,tail,body ground ground
ALAKAZAM biped seed mouth,claw,body ground ground
MACHOP biped seed mouth,body ground ground
MACHOKE biped seed mouth,body ground ground
MACHAMP biped seed mouth,body ground ground
BELLSPROUT biped meat mouth,body ground ground
WEEPINBELL floating meat mouth,body ground tree
VICTREEBEL floating meat mouth,body ground tree
TENTACOOL aquatic meat mouth,wrap,body water water
TENTACRUEL aquatic meat mouth,wrap,body water water
GEODUDE floating seed mouth,body ground ground
GRAVELER quadruped seed mouth,body ground ground
GOLEM quadruped seed mouth,claw,body ground ground
PONYTA quadruped grass mouth,body ground ground
RAPIDASH quadruped grass mouth,body ground ground
SLOWPOKE quadruped meat mouth,tail,body amphibious bank
SLOWBRO biped meat mouth,claw,tail,body amphibious bank
MAGNEMITE floating none body hover ground
MAGNETON floating none body hover ground
FARFETCHD bird seed mouth,beak,wing,talon,body air tree
DODUO bird seed mouth,beak,talon,body ground ground
DODRIO bird seed mouth,beak,talon,body ground ground
SEEL aquatic meat mouth,tail,body amphibious bank
DEWGONG aquatic meat mouth,tail,body amphibious bank
GRIMER floating none mouth,body ground ground
MUK floating none mouth,body ground ground
SHELLDER aquatic meat mouth,body water water
CLOYSTER aquatic meat mouth,body water water
GASTLY floating none mouth,body hover cave
HAUNTER floating none mouth,claw,body hover cave
GENGAR biped none mouth,claw,body ground cave
ONIX serpent seed mouth,wrap,body burrow cave
DROWZEE biped seed mouth,claw,body ground ground
HYPNO biped seed mouth,claw,body ground ground
KRABBY aquatic meat mouth,claw,body amphibious bank
KINGLER aquatic meat mouth,claw,body amphibious bank
VOLTORB floating none body ground ground
ELECTRODE floating none body ground ground
EXEGGCUTE fixed none body stationary ground
EXEGGUTOR quadruped tree mouth,body ground ground
CUBONE biped meat mouth,claw,tail,body ground ground
MAROWAK biped meat mouth,claw,tail,body ground ground
HITMONLEE biped seed mouth,body ground ground
HITMONCHAN biped seed mouth,body ground ground
LICKITUNG biped meat mouth,wrap,body ground ground
KOFFING floating none mouth,body hover ground
WEEZING floating none mouth,body hover ground
RHYHORN quadruped grass mouth,body ground ground
RHYDON biped grass mouth,claw,tail,body ground ground
CHANSEY biped seed mouth,body ground ground
TANGELA biped tree mouth,wrap,body ground ground
KANGASKHAN biped grass mouth,claw,tail,body ground ground
HORSEA aquatic meat mouth,tail,body water water
SEADRA aquatic meat mouth,tail,body water water
GOLDEEN aquatic grass mouth,tail,body water water
SEAKING aquatic grass mouth,tail,body water water
STARYU aquatic meat body water water
STARMIE aquatic meat body water water
MRMIME biped seed mouth,body ground ground
SCYTHER winged meat mouth,claw,wing,body air tree
JYNX biped seed mouth,body ground ground
ELECTABUZZ biped seed mouth,claw,tail,body ground ground
MAGMAR biped meat mouth,claw,tail,body ground ground
PINSIR biped tree mouth,claw,body ground tree
TAUROS quadruped grass mouth,tail,body ground ground
MAGIKARP aquatic grass mouth,tail,body water water
GYARADOS aquatic meat mouth,wrap,tail,body water water
LAPRAS aquatic grass mouth,body amphibious bank
DITTO floating none body ground ground
EEVEE quadruped seed mouth,claw,tail,body ground ground
VAPOREON quadruped meat mouth,tail,body amphibious bank
JOLTEON quadruped meat mouth,body ground ground
FLAREON quadruped meat mouth,tail,body ground ground
PORYGON floating none body ground ground
OMANYTE aquatic meat mouth,wrap,body water water
OMASTAR aquatic meat mouth,wrap,body water water
KABUTO aquatic meat mouth,claw,body amphibious bank
KABUTOPS biped meat mouth,claw,body amphibious bank
AERODACTYL winged meat mouth,claw,wing,tail,body air cave
SNORLAX biped seed mouth,claw,body ground ground
ARTICUNO bird meat mouth,beak,wing,talon,tail,body air cave
ZAPDOS bird meat mouth,beak,wing,talon,tail,body air cave
MOLTRES bird meat mouth,beak,wing,talon,tail,body air cave
DRATINI serpent meat mouth,wrap,body amphibious bank
DRAGONAIR serpent meat mouth,wrap,body amphibious bank
DRAGONITE winged meat mouth,claw,wing,tail,body air ground
MEWTWO biped none mouth,claw,tail,body ground cave
MEW floating none mouth,tail,body hover cave
'''

def main():
    path = ROOT / 'species_profiles.json'
    profiles = json.loads(path.read_text(encoding='utf8'))
    catalog = json.loads((ROOT/'kanto_catalog.json').read_text(encoding='utf8'))
    native = catalog['tables']['species']
    manifest = json.loads((ROOT/'kanto_asset_manifest.json').read_text(encoding='utf8'))['species']
    rows = {}
    for line in ROWS.strip().splitlines():
        name, body, food, parts, medium, shelter = line.split()
        assert name not in rows
        rows[name] = (body, food, parts.split(','), medium, shelter)
    assert len(rows) == 137 and set(rows).issubset(native)
    predecessor = {}
    for source, target, method, value in catalog['native_evolution_edges']:
        predecessor.setdefault(target, source)
    def root_of(name):
        while name in predecessor:
            name = predecessor[name]
        return name
    template = profiles['PIKACHU']
    for name, (body, food, parts, medium, shelter) in rows.items():
        if name in profiles:
            continue
        record = native[name]
        p = copy.deepcopy(template)
        # Native height/weight are decimetres/hectograms. A footprint is
        # clamped to map cells, with species-specific mass affecting depth.
        height = max(0.1, record['height']/10)
        mass = max(0.1, record['weight']/10)
        width = max(7, min(72, round(10*math.sqrt(height)*(1.30 if body in ('quadruped','serpent','aquatic') else 1))))
        depth = max(7, min(65, round(width*(1.25 if body=='serpent' else .83))))
        volume_h = max(7, min(76, round(16*height**.65)))
        p.update(name=name, stage='adult', body=body, diet='' if food=='none' else food,
                 meal=0 if food=='none' else max(2,min(24,round(4+mass**.35))),
                 hunger_rate=0 if food=='none' else round(.16+mass**.13*.10,3),
                 fly=medium=='air', climb=medium=='climb',
                 swim=medium in ('water','amphibious'), mobile=medium!='stationary',
                 tribe_family=root_of(name).lower(), parts=parts,
                 volume=[width,depth,volume_h],
                 projection=[max(12,width*2),max(12,volume_h*2),max(80,width*depth)],
                 clearance=round(max(.32,min(2.2,width/25)),2),
                 meat=[round(min(3.0,max(.3,mass/100)),2),max(60,min(3000,round(mass*5)))],
                 offspring=root_of(name) if 'Undiscovered' not in record['egg_groups'] and name!='DITTO' else '',
                 lifespan=[max(180,min(5000,round(365+mass*1.3))),366],
                 life_stage='adult', innate_energy=[], techniques=[], asset_group='kanto/',
                 swim_depth=2 if medium=='water' else 1 if medium=='amphibious' else 0,
                 dive_depth=2 if medium=='water' else 1 if medium=='amphibious' else 0,
                 behavior='bird' if body=='bird' and medium=='air' else 'burrower' if medium=='burrow' else 'general',
                 initial_level=5, shelter=shelter, legacy_tackle=False,
                 pollinates=food=='flower' and medium=='air',
                 shore_offset=medium in ('water','amphibious'),
                 cave_refuge=shelter=='cave', grass_play=medium=='ground')
        p.pop('evolution',None); p.pop('evolution_level',None)
        p.pop('breed',None)
        levels=[(target,int(value)) for source,target,method,value in catalog['native_evolution_edges'] if source==name and method=='Level']
        if len(levels)==1: p['evolution'],p['evolution_level']=levels[0]
        profiles[name]=p
    assert len(profiles)==151 and set(profiles)==set(native)
    # The existing meat ledger owns carcasses; the environmental grass owner
    # owns grazing. Neither food is routed through flower nectar accounting.
    ectotherms=set('CHARMANDER CHARMELEON CHARIZARD SQUIRTLE WARTORTLE BLASTOISE EKANS ARBOK SANDSHREW SANDSLASH ZUBAT GOLBAT ODDISH GLOOM VILEPLUME PARAS PARASECT VENONAT VENOMOTH DIGLETT DUGTRIO POLIWAG POLIWHIRL POLIWRATH BELLSPROUT WEEPINBELL VICTREEBEL TENTACOOL TENTACRUEL SHELLDER CLOYSTER KRABBY KINGLER HORSEA SEADRA GOLDEEN SEAKING STARYU STARMIE MAGIKARP GYARADOS LAPRAS OMANYTE OMASTAR KABUTO KABUTOPS DRATINI DRAGONAIR DRAGONITE'.split())
    nocturnal=set('ZUBAT GOLBAT CLEFAIRY CLEFABLE GASTLY HAUNTER GENGAR DROWZEE HYPNO VULPIX NINETALES MEOWTH PERSIAN'.split())
    for name, (body, food, _, medium, _) in rows.items():
        p=profiles[name]
        height=max(.1,native[name]['height']/10)
        p['scale']=round(max(.35,min(2.4,.85*math.sqrt(height))),2)
        p['nocturnal_rest']=name not in nocturnal
        p['thirst_rate']=.12 if medium=='water' else .26 if medium=='air' else .22
        p['activity_energy_rate']=.29 if medium=='air' else .18 if medium=='stationary' else .24
        # Separate locomotor support from the sprite/body template.
        p['hover']=medium=='hover'
        # Physical digging is shared; rodent social/nursery behavior is not.
        if medium=='burrow':
            p['behavior']='general'
            p['dig_capable']=True
        p['respiration']={'medium':'water' if medium=='water' else 'both' if medium=='amphibious' else 'air','reserve_ticks':1200}
        p['thermal']={'optimum':25.0 if name in ectotherms else 40.0 if body=='bird' else 37.0,
                      'ambient_weight':.8 if name in ectotherms else .2,
                      'exchange':.07 if name in ectotherms else .04,
                      'tolerance':12.0 if name in ectotherms else 6.0,
                      'speed_deadband':7.0 if name in ectotherms else 3.0}
        p.pop('mouth_uv',None)
        if food == 'meat':
            p['diet']=''
            p['meat_diet']='carnivore'
        elif food == 'grass':
            p['diet']='grass'
            p['grazes']=True
    for name, p in profiles.items():
        record = native[name]
        p['native_gender_ratio'] = record['gender_ratio']
        p['native_egg_groups'] = record['egg_groups']
        p['native_offspring_options'] = record['offspring']
        p['native_height_dm'] = record['height']
        p['native_weight_hg'] = record['weight']
        p['sprite_sheet_bounds'] = manifest[name]['normal']['opaque_bounds']
        p['native_kanto_evolutions'] = [edge for edge in catalog['native_evolution_edges'] if edge[0]==name]
        p['outside_scope_evolutions'] = [edge for edge in catalog['outside_scope_evolution_edges'] if edge[0]==name]
        p['balancing_assumption'] = 'Provisional height/weight collision scale and five-minute needs rates; contact and population balance pending' if name in rows else 'Existing hand tuned ecology profile'
    path.write_text(json.dumps(profiles,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    print('Preserved existing declarations; validated 151 Kanto profiles')

if __name__=='__main__': main()
