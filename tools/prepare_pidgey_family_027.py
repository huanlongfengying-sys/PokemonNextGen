from pathlib import Path
import json,hashlib,struct,shutil
root=Path.cwd()
def edit(rel, pairs):
    p=root/rel; s=p.read_text(encoding='utf-8-sig')
    for old,new in pairs:
        assert old in s,(rel,old[:100])
        s=s.replace(old,new,1)
    p.write_text(s,encoding='utf-8')
e='runtime/ecology/'
edit('tools/prepare_ecology_catalog.py',[("['CATERPIE','METAPOD','BUTTERFREE']","['CATERPIE','METAPOD','BUTTERFREE','PIDGEY','PIDGEOTTO','PIDGEOT']")])
import runpy
runpy.run_path(str(root/'tools/prepare_ecology_catalog.py'))
src=root.parent/'mkxp-z'; out=root/e/'data'; manifest=json.loads((out/'manifest.json').read_text(encoding='utf-8'))
assets={}
for name in ('PIDGEY','PIDGEOTTO','PIDGEOT'):
    for key,rel in [(name,f'Graphics/Characters/FA_{name}.png'),(name+'_shiny',f'Graphics/Characters/NM_Followers shiny/{name}.png')]:
        data=(src/rel).read_bytes(); assert data[:8]==b'\x89PNG\r\n\x1a\n'; dst=out/(key+'.png'); dst.write_bytes(data)
        manifest['assets'][key]={'path':'res://runtime/ecology/data/'+dst.name,'source':rel,'sha256':hashlib.sha256(data).hexdigest(),'size':struct.unpack('>II',data[16:24])}
    rel=f'Audio/SE/NM_Cries/{name}.ogg'; data=(src/rel).read_bytes(); dst=out/('se_cry_'+name+'.ogg'); dst.write_bytes(data)
    manifest['sounds']['cry_'+name]={'path':'res://runtime/ecology/data/'+dst.name,'source':rel,'sha256':hashlib.sha256(data).hexdigest()}
rel='Graphics/Items/APRIPLUM_SEED.png'; data=(src/rel).read_bytes(); dst=out/'seed_food.png'; dst.write_bytes(data)
manifest['assets']['seed_food']={'path':'res://runtime/ecology/data/'+dst.name,'source':rel,'sha256':hashlib.sha256(data).hexdigest(),'size':struct.unpack('>II',data[16:24])}
raw=json.loads((root/'imported_database_v2/database/species.dat.json').read_text(encoding='utf-8'))['data']['$hash']
for _,v in raw:
    if isinstance(v,dict) and v.get('id',{}).get('$symbol') in ('PIDGEY','PIDGEOTTO','PIDGEOT'):
        manifest['species'][v['id']['$symbol']]=v
(out/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
edit(e+'ecology_individual.gd',[('["CATERPIE","METAPOD","BUTTERFREE"]','["CATERPIE","METAPOD","BUTTERFREE","PIDGEY","PIDGEOTTO","PIDGEOT"]')])
edit(e+'ecology_profiles.gd',[
('"tribe_family":"caterpie"}\n}', '''"tribe_family":"caterpie"},
	"PIDGEY":{"stage":"鸟类","body":"bird","scale":0.72,"diet":"seed","meal":5,"hunger_rate":0.30,"fly":true,"climb":false,"swim":false,"mobile":true,"nocturnal_rest":true,"tribe_family":"pidgey","initial_level":5,"evolution":"PIDGEOTTO","evolution_level":18},
	"PIDGEOTTO":{"stage":"鸟类","body":"bird","scale":0.92,"diet":"seed","meal":7,"hunger_rate":0.32,"fly":true,"climb":false,"swim":false,"mobile":true,"nocturnal_rest":true,"tribe_family":"pidgey","initial_level":18,"evolution":"PIDGEOT","evolution_level":36},
	"PIDGEOT":{"stage":"鸟类","body":"bird","scale":1.05,"diet":"seed","meal":9,"hunger_rate":0.35,"fly":true,"climb":false,"swim":false,"mobile":true,"nocturnal_rest":true,"tribe_family":"pidgey","initial_level":36}
}'''),
('static func flies(a:Dictionary)->bool:', '''static func bird(a:Dictionary)->bool:
	return get_profile(a).get("body","")=="bird"
static func same_family(a:Dictionary,b:Dictionary)->bool:
	return get_profile(a).get("tribe_family","")!="" and get_profile(a).get("tribe_family","")==get_profile(b).get("tribe_family","")
static func offspring(a:Dictionary)->String:
	return "PIDGEY" if bird(a) else "CATERPIE"
static func flies(a:Dictionary)->bool:'''),
('return (0.30 if a.is_egg else','if bird(a) and not a.is_egg: return float({"PIDGEY":0.65,"PIDGEOTTO":1.0,"PIDGEOT":1.5}[a.species_id])*Size.scale(a)\n\treturn (0.30 if a.is_egg else'),
('return (26+posmod','if bird(a): return (65+posmod(int(a.personal_id),25))*1440\n\treturn (26+posmod')])
edit(e+'ecology_body.gd',[
('"biped":{"mouth"','"bird":{"mouth":[0.18,0.35],"foot":[0.5,0.95],"wing":[0.35,0.55],"material":"organic","locomotion":"fly"},"biped":{"mouth"'),
('"biped":[0.05','"bird":[0.018,3.0,0.025],"biped":[0.05'),
('"biped":["ground"','"bird":["ground","air","wing","grasp"],"biped":["ground"'),
('"BUTTERFREE":Vector3(34,19,22)}','"BUTTERFREE":Vector3(34,19,22),"PIDGEY":Vector3(11,10,12),"PIDGEOTTO":Vector3(23,17,20),"PIDGEOT":Vector3(32,24,28)}'),
('if body_type!="winged":','if body_type not in ["winged","bird"]:'),
('elif body_type=="winged": uv=','elif body_type=="bird": uv=Vector2(0.12,0.43) if row in [1,2] else Vector2(0.5,0.48)\n\telif body_type=="winged": uv=')])
edit(e+'ecology_spatial_motion.gd',[
('"egg":Vector3(16,17,147)}','"PIDGEY":Vector3(22,22,220),"PIDGEOTTO":Vector3(47,39,650),"PIDGEOT":Vector3(63,57,1250),"egg":Vector3(16,17,147)}'),
('a.species_id not in ["CATERPIE","BUTTERFREE"]','not Profiles.get_profile(a).get("mobile",false)')])
edit(e+'ecology_motor.gd',[
('a.species_id not in ["CATERPIE","BUTTERFREE"]','not Profiles.get_profile(a).get("mobile",false)'),
('(j.air and a.species_id!="BUTTERFREE")','(j.air and not Profiles.flies(a))')])
edit(e+'ecology_resource_contact.gd',[
('"BUTTERFREE":[Vector2(48,36),Vector2(42,36),Vector2(42,36),Vector2(48,36)]}', '"BUTTERFREE":[Vector2(48,36),Vector2(42,36),Vector2(42,36),Vector2(48,36)],"PIDGEY":[Vector2(26,28),Vector2(28,26),Vector2(28,26),Vector2(26,28)],"PIDGEOTTO":[Vector2(50,42),Vector2(38,36),Vector2(38,36),Vector2(46,38)],"PIDGEOT":[Vector2(60,54),Vector2(52,46),Vector2(52,46),Vector2(58,50)]}')])
edit(e+'ecology_tribes.gd',[
('"weights":[0.15,0.40,0.20,0.25]}}','"weights":[0.15,0.40,0.20,0.25]},"pidgey":{"mature":["PIDGEY","PIDGEOTTO","PIDGEOT"],"maturity":2880,"weights":[0.20,0.30,0.25,0.25]}}')])
edit(e+'ecology_courtship.gd',[
('a.species_id=="BUTTERFREE" and a.stage_age>=1440 and a.nectar_eaten>=ceili(24*w.Profiles.Size.demand(a,w.Profiles.get_profile(a)))','(a.species_id=="BUTTERFREE" and a.stage_age>=1440 and a.nectar_eaten>=ceili(24*w.Profiles.Size.demand(a,w.Profiles.get_profile(a))) or w.Profiles.bird(a) and a.age>=2880 and a.get("seed_eaten",0)>=20)'),
('var best:Dictionary={}; var best_cost:=99999','if not w.Profiles.same_family(a,b): return false\n\tvar best:Dictionary={}; var best_cost:=99999'),
('or related(a,b): continue','or related(a,b) or not w.Profiles.same_family(a,b): continue'),
('a.species_id!="BUTTERFREE" or not all.has','(a.species_id!="BUTTERFREE" and not w.Profiles.bird(a)) or not all.has'),
('return b.gender!=a.gender and other.get','return w.Profiles.same_family(a,b) and b.gender!=a.gender and other.get')])
edit(e+'ecology_nests.gd',[
('a.species_id!="BUTTERFREE" or b.species_id!="BUTTERFREE"','not w.Profiles.flies(a) or not w.Profiles.flies(b) or not w.Profiles.same_family(a,b)')])
edit(e+'caterpie_world.gd',[
('const SPECIES := ["CATERPIE","METAPOD","BUTTERFREE"]','const Birds=preload("res://runtime/ecology/ecology_birds.gd")\nvar bird_family_enabled:=false\nconst SPECIES := ["CATERPIE","METAPOD","BUTTERFREE","PIDGEY","PIDGEOTTO","PIDGEOT"]'),
('elif size_variation_enabled: initialized=false; return\n\nfunc add_resource','elif size_variation_enabled: initialized=false; return\n\tif bird_family_enabled: Birds.install(self)\n\nfunc add_resource'),
('else 10),"gender"','else 10 if species=="BUTTERFREE" else int(Profiles.FAMILY[species].initial_level)),"gender"'),
('if r.kind in ["flower","leaf","grass"] and walkable(at,fly):','if r.kind in ["flower","leaf","grass","seed"] and walkable(at,fly):'),
('resources[target.id].kind in ["tree","flower","water","grass"]','resources[target.id].kind in ["tree","flower","water","grass","seed"]'),
('if r.kind in ["water","flower"] and r.stock<=0:','if r.kind in ["water","flower","seed"] and r.stock<=0:'),
('r.kind not in ["tree","flower","water","grass"]','r.kind not in ["tree","flower","water","grass","seed"]'),
('if r.kind=="flower" and distance','if r.kind in ["flower","seed"] and distance'),
('if not approach(a,t,"fly" if a.species_id=="BUTTERFREE" else "crawl"): return','if not approach(a,t,"fly" if Profiles.flies(a) else "crawl"): return'),
('if not approach(a,t,"fly" if a.species_id=="BUTTERFREE" else "crawl"): return','if not approach(a,t,"fly" if Profiles.flies(a) else "crawl"): return'),
('if not approach(a,t,"fly" if a.species_id=="BUTTERFREE" else "crawl"): return','if not approach(a,t,"fly" if Profiles.flies(a) else "crawl"): return'),
('Profiles.Size.meal(a,10 if kind=="tree" else 4,profile)','Profiles.Size.meal(a,int(profile.meal),profile)'),
('else:\n\t\ta.nectar_eaten=int(a.nectar_eaten)+amount','elif kind=="seed":\n\t\tBirds.eat_seed(self,a,amount)\n\telse:\n\t\ta.nectar_eaten=int(a.nectar_eaten)+amount'),
('SpatialMotion.stage_clear(self,a,"CATERPIE",false)','SpatialMotion.stage_clear(self,a,a.species_id,false)'),
('a.stage_age=0; a.activity="hatch"; a.hunger=30; totals.hatches+=1','a.stage_age=0; a.activity="hatch"; a.hunger=30; totals.hatches+=1\n\t\t\t\t\tif Profiles.bird(a): Birds.hatched(self,a)'),
('if a.species_id=="BUTTERFREE":\n\t\tvar span','if a.species_id=="BUTTERFREE" or Profiles.bird(a):\n\t\tvar span'),
('if a.has("rt_walk") or a.has("rt_space"): return\n\t# A distant water','if a.has("rt_walk") or a.has("rt_space"): return\n\tif Profiles.bird(a) and Birds.tick(self,a): return\n\t# A distant water'),
('var uid:=spawn("CATERPIE",pos(a.cell)','var uid:=spawn(Profiles.offspring(a),pos(a.cell)'),
('if not Courtship.ready(self,a) or not Courtship.ready(self,b)','if not Profiles.same_family(a,b) or not Courtship.ready(self,a) or not Courtship.ready(self,b)'),
('if r.kind not in ["tree","flower","water"]: continue','if r.kind not in ["tree","flower","water","seed"]: continue'),
('else 2 if r.kind=="flower" else 8)','else 2 if r.kind in ["flower","seed"] else 8)'),
('elif r.kind=="water": totals.water_growth','elif r.kind=="seed": totals.seed_growth=int(totals.get("seed_growth",0))+grow\n\t\t\telif r.kind=="water": totals.water_growth'),
('r.get("kind") not in ["tree","flower","water","grass","leaf"]','r.get("kind") not in ["tree","flower","water","grass","leaf","seed"]'),
('if not Needs.validate(converted): return false','if not Birds.valid(self,converted,s.animals,s.resources): return false\n\t\tif not Needs.validate(converted): return false'),
])
edit(e+'caterpie_lab.gd',[
('"BUTTERFREE":"巴大蝶"}','"BUTTERFREE":"巴大蝶","PIDGEY":"波波","PIDGEOTTO":"比比鸟","PIDGEOT":"大比鸟"}'),
('elif r.kind=="leaf":\n\t\t\t# A single authentic leaf','elif r.kind=="seed":\n\t\t\ts.texture=texture("seed_food"); s.position.y=-5; s.scale=Vector2.ONE*(14.0/maxf(s.texture.get_width(),s.texture.get_height())); s.visible=r.stock>0\n\t\telif r.kind=="leaf":\n\t\t\t# A single authentic leaf'),
('else: s.modulate=Color.WHITE if int(r.stock)>0 else Color(0.64,0.72,0.55)','elif r.kind=="seed": s.visible=r.stock>0\n\t\telse: s.modulate=Color.WHITE if int(r.stock)>0 else Color(0.64,0.72,0.55)'),
('"BUTTERFREE":0,"egg":0}','"BUTTERFREE":0,"PIDGEY":0,"PIDGEOTTO":0,"PIDGEOT":0,"egg":0}'),
('counts.CATERPIE,counts.METAPOD,counts.BUTTERFREE,counts.egg,world.totals.leaf_eaten,world.totals.nectar_eaten,world.totals.pollinations,world.totals.evolutions]','counts.CATERPIE,counts.METAPOD,counts.BUTTERFREE,counts.egg,world.totals.leaf_eaten,world.totals.nectar_eaten,world.totals.pollinations,world.totals.evolutions]\n\tif counts.PIDGEY+counts.PIDGEOTTO+counts.PIDGEOT>0: hud.text+="\\n波波 %d · 比比鸟 %d · 大比鸟 %d · 种子 %d"%[counts.PIDGEY,counts.PIDGEOTTO,counts.PIDGEOT,world.totals.get("seed_eaten",0)]'),
('"leaf":"落叶"}[r.kind]','"leaf":"落叶","seed":"种子食源"}[r.kind]'),
('["eat_leaf","nectar","drink"]:', '["eat_leaf","nectar","drink","eat_seed","feed_chick"]:'),
])
edit(e+'ecology_actions.gd',[
('"eat_leaf":[0.8,"mouth","leaf",9]','"eat_seed":[0.8,"mouth","leaf",4],"feed_chick":[0.95,"mouth","heart",4],"eat_leaf":[0.8,"mouth","leaf",9]')])
edit(e+'ecology_pose_primitives.gd',[
('"contact":["eat_leaf"','"contact":["eat_seed","feed_chick","eat_leaf"'),
('"eat_leaf": head(p,','"eat_seed","feed_chick","eat_leaf": head(p,')])
edit('runtime/overworld.gd',[
('var ecology_spatial_enabled:=false','var ecology_birds_enabled:=false # explicit isolated family candidate\nvar ecology_spatial_enabled:=false'),
('ecology.setup()','ecology.bird_family_enabled=ecology_birds_enabled; ecology.setup()'),
('else: replacement.setup()','else: replacement.bird_family_enabled=ecology_birds_enabled; replacement.setup()')])
print('bird catalog, assets, shared modules patched')