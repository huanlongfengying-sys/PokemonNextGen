"""Copy original pixel art and exact imported species records into the ecology prototype."""
import json, hashlib, shutil, struct
from pathlib import Path
root=Path(__file__).resolve().parent.parent
src=root.parent/'mkxp-z'
out=root/'runtime'/'ecology'/'data'; out.mkdir(parents=True,exist_ok=True)
assets={'CATERPIE':'Graphics/Characters/FA_CATERPIE.png','METAPOD':'Graphics/Characters/FA_METAPOD.png','BUTTERFREE':'Graphics/Characters/FA_BUTTERFREE.png','tree':'Graphics/Characters/FA_Object tree 1.png','tree_alt':'Graphics/Characters/FA_Object tree 2.png','flower':'Graphics/Autotiles/FA_Flowers1.png','flower_alt':'Graphics/Autotiles/FA_Flowers2.png','terrain':'Graphics/Tilesets/FA_Outside.png','water':'Graphics/Autotiles/FA_Sea.png','player':'Graphics/Characters/FA_trchar000_1.png'}
assets.update({'mature_tree':'Graphics/Characters/PA_Object tree 1.png','overworld_action_fx':'Graphics/Animations/NM_Overworld dust and grass.png'})
assets.update({'CATERPIE_shiny':'Graphics/Characters/NM_Followers shiny/CATERPIE.png','METAPOD_shiny':'Graphics/Characters/NM_Followers shiny/METAPOD.png','BUTTERFREE_shiny':'Graphics/Characters/FA_BUTTERFREE Shiny.png'})
assets.update({'emotion_music':'Graphics/Animations/IN_emotion_smile-music.png','emotion_heart':'Graphics/Animations/IN_emotion_heart-rage.png','emotion_question':'Graphics/Animations/NM_Overworld exclaim.png'})
assets.update({'egg':'Graphics/Characters/FA_Object egg.png'})
assets.update({'grass_shelter':'Graphics/Characters/DMWildReserve_nest.png','leaf_fx':'Graphics/Animations/NM_PRAS- Magical Leaf.png','emotion_sad':'Graphics/Animations/IN_emotion_sad-cheer.png','emotion_sleep':'Graphics/Animations/IN_emotion_sleep-tired.png'})
manifest={}
for key,rel in assets.items():
    source=src/rel; data=source.read_bytes(); assert data[:8]==b'\x89PNG\r\n\x1a\n',rel
    target=out/(key+'.png'); shutil.copyfile(source,target); assert target.read_bytes()==data
    manifest[key]={'path':'res://runtime/ecology/data/'+target.name,'source':rel,'sha256':hashlib.sha256(data).hexdigest(),'size':struct.unpack('>II',data[16:24])}
rows=json.loads((root/'imported_database_v2/database/species.dat.json').read_text(encoding='utf-8'))['data']['$hash']
records={v['id']['$symbol']:v for k,v in rows if v['id']['$symbol'] in ('CATERPIE','METAPOD','BUTTERFREE')}
assert set(records)=={'CATERPIE','METAPOD','BUTTERFREE'}
assert [e[:3] for e in records['CATERPIE']['evolutions'] if not e[3]]==[[{'$symbol':'METAPOD'},{'$symbol':'Level'},7]]
assert [e[:3] for e in records['METAPOD']['evolutions'] if not e[3]]==[[{'$symbol':'BUTTERFREE'},{'$symbol':'Level'},10]]
sounds={}
for key,rel in {'water':'Audio/SE/Anim/HS8_Water1.ogg','air':'Audio/SE/Anim/HS8_Wind1.ogg','impact':'Audio/SE/Anim/HS8_hit.ogg',**{"cry_"+name:"Audio/SE/NM_Cries/"+name+".ogg" for name in ("CATERPIE","METAPOD","BUTTERFREE")}}.items():
    data=(src/rel).read_bytes(); assert data[:4]==b'OggS',rel
    dst=out/('se_'+key+'.ogg'); dst.write_bytes(data)
    sounds[key]={'path':'res://runtime/ecology/data/'+dst.name,'source':rel,'sha256':hashlib.sha256(data).hexdigest()}
(out/'manifest.json').write_text(json.dumps({'assets':manifest,'sounds':sounds,'species':records,'rules':{'minutes_per_tick':5,'leaf_meal':10,'larval_leaf_requirement':180,'pupal_minutes':1440,'egg_minutes':1440,'nectar_meal':4,'initial_population':8}},ensure_ascii=False,indent=2),encoding='utf-8')
print('Copied and hash-verified',len(manifest),'original assets; 3 exact species records')
