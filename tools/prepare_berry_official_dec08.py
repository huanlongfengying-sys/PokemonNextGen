"""Official game-derived growth/flavor records; explicit ecological estimates.

ORAS ranges transcribed from the game tables documented at:
https://bulbapedia.bulbagarden.net/wiki/Berry#Pokémon_Omega_Ruby_and_Alpha_Sapphire
https://oraswiki.com/game-mechanics/berry-farming/
https://www.serebii.net/omegarubyalphasapphire/berries.shtml
Leppa minimum differs (2 vs 3); use 2 from the Bulbapedia formula table.
Fourth-generation flavor/size/firmness: PokeAPI's game-derived CSVs.
No official calorie, moisture, or fruit mass numbers are asserted.
"""
import csv,json,math
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'.motion-unification/berry-dec08'
PATH=ROOT/'runtime/ecology/data/berry_catalog.json'
def csv_rows(name):
    with (WORK/name).open(encoding='utf8') as f:return list(csv.DictReader(f))
data=json.loads(PATH.read_text(encoding='utf8'))
rows=data['rows']
items={x['id']:x['identifier'].replace('-','').upper() for x in csv_rows('items.csv')}
official={items[x['item_id']]:x for x in csv_rows('berries.csv')}
flavors={str(i):{} for i in range(1,69)}
flavor_keys=['spicy','dry','sweet','bitter','sour']
for f in csv_rows('berry_flavors.csv'):
    flavors[f['berry_id']][flavor_keys[int(f['contest_type_id'])-1]]=int(f['flavor'])
firm={x['id']:x['identifier'] for x in csv_rows('berry_firmness.csv')}
natures={}
for n in csv_rows('natures.csv'):
    like=n['likes_flavor_id'];hate=n['hates_flavor_id']
    natures[n['identifier'].upper()]={'like':flavor_keys[int(like)-1] if like!=hate and like else '', 'dislike':flavor_keys[int(hate)-1] if like!=hate and hate else ''}
groups=[
 (4,4,20,'CHERI CHESTO PECHA RAWST ASPEAR ORAN PERSIM RAZZ BLUK NANAB WEPEAR PINAP'),
 (4,2,22,'LEPPA'),
 (4,3,15,'FIGY WIKI MAGO AGUAV IAPAPA CORNN MAGOST RABUTA NOMEL SPELON PAMTRE WATMEL DURIN BELUE'),
 (8,2,18,'LUM'),(8,3,27,'SITRUS'),
 (8,2,26,'POMEG KELPSY QUALOT HONDEW GREPA TAMATO'),
 (8,2,10,'OCCA PASSHO WACAN RINDO YACHE CHOPLE KEBIA SHUCA COBA PAYAPA TANGA CHARTI KASIB HABAN COLBUR BABIRI CHILAN ROSELI'),
 (12,2,13,'LIECHI GANLON SALAC PETAYA APICOT KEE MARANGA'),
 (12,1,7,'LANSAT STARF'),(12,1,13,'ENIGMA MICLE CUSTAP JABOCA ROWAP')]
growth={k+'BERRY':(h,lo,hi) for h,lo,hi,names in groups for k in names.split()}
assert len(growth)==67
# Shape (length:diameter proxy), edible fraction, density (g/ml), kcal/g,
# water fraction. Broad analog classes, not actual fruit composition tests.
profiles={
 'berry':(.82,.86,1.02,.55,.84),
 'stone':(.84,.72,1.00,.55,.86),
 'citrus':(.88,.68,1.00,.47,.87),
 'pome':(.90,.88,.90,.52,.85),
 'elongated':(.38,.68,.96,.89,.75),
 'melon':(.79,.60,.97,.34,.91),
 'nut':(.75,.45,.80,4.7,.08),
 'tropical':(.67,.65,.98,.73,.79),
 'herbal':(.57,.48,.85,.40,.72),
}
analog={}
for group,names in {
 'stone':'CHERI PECHA PERSIM MAGO CHOPLE PAYAPA PETAYA',
 'citrus':'ORAN SITRUS ASPEAR NOMEL TAMATO',
 'pome':'LEPPA WEPEAR APICOT',
 'elongated':'NANAB RINDO HONDEW WACAN YACHE',
 'melon':'WATMEL PAMTRE',
 'nut':'CHESTO KEBIA SHUCA COBA CHARTI BABIRI GANLON SALAC KEE MARANGA',
 'tropical':'PINAP FIGY WIKI IAPAPA AGUAV DURIN POMEG RABUTA SPELON',
 'herbal':'RAWST HOPO',
}.items():
    for name in names.split():analog[name+'BERRY']=group
# Older saves' stage progress must be converted once, not clamped/reset.
for id,r in rows.items():
    r.setdefault('legacy_stage_hours',r['stage_hours'])
    if id in official:
        o=official[id]
        r['official_size_mm']=int(o['size']) if o['size'] else None
        r['firmness']=firm.get(o['firmness_id'])
        r['flavors']=flavors[o['id']] or None
        r['flavor_source']='Gen IV game data via PokeAPI' if r['flavors'] is not None else 'not documented'
        later={'ROSELIBERRY':[0,0,25,10,0],'KEEBERRY':[30,30,10,10,10],'MARANGABERRY':[10,10,30,30,10]}
        if id in later:
            r['flavors']=dict(zip(flavor_keys,later[id]))
            r['flavor_source']='Gen VIII documented game flavor table'
        if id=='ROSELIBERRY':r['official_size_mm']=35;r['firmness']='hard'
        if id in growth:
            h,lo,hi=growth[id];r.update(stage_hours=h,yield_min=lo,yield_max=hi,growth_source='ORAS')
        else:r['growth_source']='ecology estimate (Legends Arceus has no equivalent ORAS individual crop)'
        r['soil_dryness']=int(o['soil_dryness']) if o['soil_dryness'] else None
        kind=analog.get(id,'berry')
    else:
        base=r.get('tree_donor','LIECHIBERRY' if id=='STELLARLIECHIBERRY' else '')
        kind=analog.get(base,'berry')
        r['official_size_mm']=None;r['firmness']=None
        r['flavors']=None;r['flavor_source']='not documented in imported fan source'
        r['growth_source']='fan ecology estimate'
    if id=='MIRAGEBANANA':kind='elongated'
    if id=='XZ_EDENBERRY':kind='tropical'
    # A missing size is explicitly an estimated length, never a dex fact.
    length=r['official_size_mm'] or (110 if id=='MIRAGEBANANA' else 95 if id=='XZ_EDENBERRY' else 65)
    aspect,edible,density,kcal,water=profiles[kind]
    # Pokemon berries are intentionally nutrient-dense fictional foods.
    # Keep their physical edible mass, but use a 1.5x energy concentration.
    kcal *= 1.5
    total_g=math.pi/6*(length/10)**3*aspect**2*density
    edible_g=total_g*edible
    r.update(size_mm=length,size_estimated=r['official_size_mm'] is None,food_analog=kind,
        fruit_mass_g=round(total_g,3),edible_mass_g=round(edible_g,3),
        nutrient_density_factor=1.5,energy_kcal=round(edible_g*kcal,3),water_g=round(edible_g*water,3),
        nutrition=round(max(.05,edible_g*kcal/.8),3),
        hydration=round(max(.01,edible_g*water/3),3),
        nutrition_source='estimated ellipsoid volume, edible fraction and food analog, 1.5x fictional berry energy concentration; 0.8 kcal/unit, 3 g water/unit')
    # Unknown fruit may be explicitly experimented with by a trainer, but
    # autonomous animals never treat it as known safe forage.
    r['wild_food']=id!='XZ_EDENBERRY'
# Game-specific donut calories are genuine official mechanics, not measured
# biological kcal. Preserve separately from ecosystem nutrition.
za_groups={60:'ASPEAR CHERI CHESTO ORAN PECHA PERSIM RAWST',65:'GREPA HONDEW KELPSY LUM POMEG QUALOT SITRUS TAMATO',70:'BABIRI CHARTI CHILAN CHOPLE COBA COLBUR HABAN KASIB KEBIA OCCA PASSHO PAYAPA RINDO ROSELI SHUCA TANGA WACAN YACHE'}
for cal,names in za_groups.items():
    for name in names.split():rows[name+'BERRY']['za_donut_calories']=cal
data['za_calories_source']='Legends Z-A Mega Dimension donut ingredient energy (Dittobase table); not ecological kcal'
# Fan donor flavor inheritance is an explicit design assumption, not a
# verified fan-game number. Novel fruit uses a distinct ecological profile.
custom={
 'HOPOBERRY':[5,20,0,15,5],
 'NERAMILBERRY':[0,15,10,5,20],
 'STELLARLIECHIBERRY':[35,10,30,5,0],
 'AWAKABERRY':[5,10,25,5,10],
 'MIRAGEBANANA':[0,5,30,5,0],
 'XZ_EDENBERRY':[10,10,20,10,15],
}
for ident,values in custom.items():
    rows[ident]['flavors']=dict(zip(flavor_keys,values))
    rows[ident]['flavor_source']='PKSA ecological estimate'
for ident in ('GPOMEGBERRY','GKELPSYBERRY','GQUALOTBERRY','GHONDEWBERRY','GGREPABERRY','GTAMATOBERRY'):
    rows[ident]['flavors']=dict(rows[ident[1:]]['flavors'])
    rows[ident]['flavor_source']='PKSA estimate inherited from corresponding official berry'
for ident,amount,desc in [('LEPPABERRY',20,'食用后恢复20点体力（最高100），不清除招式冷却。'),('HOPOBERRY',15,'食用后恢复15点体力（最高100），不清除招式冷却。')]:
    r=rows[ident]
    r.setdefault('original_description',r['item']['real_description'])
    r['item']['real_description']=desc
    r['ecology_effect']={'kind':'stamina','amount':amount,'source':'PKSA realtime adaptation'}
data.update(schema=3,natures=natures,nutrition_model='Estimated fruit mass and composition, 1.5x energy concentration for fictional nutrient-dense berries; not official nutrition. 6 kg reference: 400 kcal and 300 g water per 100 need points; existing metabolic scaling.',growth_conflict={'LEPPABERRY':'Bulbapedia formula 2-22; Serebii/ORASwiki 3-22. Chosen 2-22.'})
assert len(natures)==25 and len(rows)==79 and sum(r['flavors'] is not None for r in rows.values())==79
PATH.write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf8')
print('OFFICIAL',len(growth),'flavors',sum(r['flavors'] is not None for r in rows.values()),'natures',len(natures))
for id in ('CHERIBERRY','ORANBERRY','SITRUSBERRY','WATMELBERRY','LEPPABERRY','HOPOBERRY'):
    r=rows[id];print(id,r['stage_hours'],r['yield_min'],r['yield_max'],r['flavors'],r['edible_mass_g'],r['nutrition'],r['hydration'])
