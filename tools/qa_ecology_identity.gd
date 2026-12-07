extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Individual=preload("res://runtime/pokemon_individual.gd")
const Needs=preload("res://runtime/ecology/ecology_needs.gd")
const Save=preload("res://runtime/realtime_save.gd")
var failed:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failed.append(label)
	print("PASS " if ok else "FAIL ",label)
func normalized(a:Variant)->String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a)),"",true)
func run()->void:
	var w:=Model.new(); w.setup()
	if not w.initialized or w.animals.size()!=8: check(false,"world initialized"); quit(1); return
	var a:Dictionary=w.animals["wild:caterpie:000001"]
	check(a.species_id=="CATERPIE" and not a.has("species") and not a.has("egg") and a.custody=="wild" and a.ball=="","one canonical species, egg, custody and identity record")
	var p:=Individual.new(w.individual.catalog)
	check(p.create("CATERPIE",50,"qa:reference",RandomNumberGenerator.new(),{"nature":"HARDY"}),"shared native-compatible individual constructor")
	for stat in Individual.STATS: p.state.iv[stat]=0; p.state.ev[stat]=0
	check(p.stats()=={"HP":105,"ATTACK":35,"DEFENSE":40,"SPECIAL_ATTACK":25,"SPECIAL_DEFENSE":25,"SPEED":50},"independent six-stat reference at Lv50 IV0 EV0")
	p.state.stat_nature="ADAMANT"
	check(p.stats().ATTACK==38 and p.stats().SPECIAL_ATTACK==22 and p.stats().HP==105,"nature modifier excludes HP and rounds down")
	var before:=a.duplicate(true); var uid:String=a.uid
	check(w.individual.update_level(a,7) and a.exp==343 and a.level==7,"real level and medium growth experience agree")
	var old_hp:int=a.hp; var old_max:int=w.individual.stats(a).HP
	check(w.evolve(a,"METAPOD",7) and a.uid==uid and a.personal_id==before.personal_id and a.iv==before.iv and a.nature==before.nature,"same individual through metamorphosis")
	check(a.ability=="SHEDSKIN" and a.moves.any(func(m):return m.id=="HARDEN") and a.hp==old_hp+int(w.individual.stats(a).HP)-old_max,"ability transition, learned Harden and max HP delta")
	check(w.evolve(a,"BUTTERFREE",10) and a.level==10 and a.exp==1000 and a.ability=="COMPOUNDEYES" and a.moves.any(func(m):return m.id=="GUST"),"final evolution updates canonical battle state and move set")
	check(w.individual.damage(a,999) and a.hp==0 and a.alive and Vitals.percent(a)==0 and not a.has("health"),"zero HP is incapacitation, not death")
	a.hunger=80; a.thirst=75; var cell:Array=a.cell.duplicate(); w.tick_animal(a)
	check(a.alive and a.hp==0 and a.cell==cell and a.hunger>80,"incapacitated individual cannot walk and biological needs continue")
	a.hunger=20; a.thirst=20; a.activity="rest"; w.minute+=Vitals.KO_REST_MINUTES; w.individual.rest_recovery(w,a)
	check(a.hp==1 and a.alive,"safe rest restores HP without spawning a replacement")
	var pa:Dictionary=w.animals["wild:caterpie:000007"]; var pb:Dictionary=w.animals["wild:caterpie:000008"]
	for stat in Individual.STATS: pa.iv[stat]=0; pb.iv[stat]=31
	pa.hp=w.individual.stats(pa).HP; pb.hp=w.individual.stats(pb).HP
	var egg_id:=w.spawn("CATERPIE",Vector2i(10,15),"FEMALE",true,[pa.uid,pb.uid]); var egg:Dictionary=w.animals.get(egg_id,{})
	var inherited:=0
	if not egg.is_empty():
		for stat in Individual.STATS:
			if egg.iv[stat]==0 or egg.iv[stat]==31: inherited+=1
	check(not egg.is_empty() and egg.is_egg and inherited>=3 and egg.moves.is_empty() and egg.egg_steps==3840,"three distinct parent IV inheritances and native egg metadata")
	if egg.is_empty(): quit(1); return
	var egg_personal:int=egg.personal_id
	for i in range(288): w.tick_animal(egg)
	check(not egg.is_egg and egg.egg_steps==0 and egg.uid==egg_id and egg.personal_id==egg_personal and egg.moves.size()==2,"incubation projection and hatch preserve identity, initialize real moves")
	var b:Dictionary=w.animals["wild:caterpie:000002"]
	var healthy:=Needs.mood(b); b.hunger=95; b.thirst=90; Needs.before_action(b)
	check(Needs.mood(b)<healthy and b.stress>0,"real unmet needs lower derived mood and raise stress")
	b.hunger=10; b.thirst=10; b.energy=90; b.cleanliness=50; b.sleep_pressure=10
	for i in range(3): w.tick_animal(b)
	check(b.cleanliness>80 and b.groom_minutes==0 and w.events.any(func(e):return e.uid==b.uid and e.kind=="groom_completed"),"self-grooming actively restores cleanliness over 15 minutes")
	b.sleep_pressure=90; b.energy=90; w.tick_animal(b)
	check(b.activity in ["crawl","sleep"],"sleep pressure can independently initiate shelter seeking")
	# Schema 1 migration fixture matches the original pre-unification record layout.
	var legacy:=w.snapshot(); legacy.schema=1
	var old_keys:Array=["uid","level","gender","personal_id","cell","direction","hunger","thirst","energy","age","stage_age","leaf_eaten","nectar_eaten","reserve","activity","target","attached","alive","parents","last_breed","last_flower","pollination_pollen","entertainment","social","play_partner","play_minutes"]
	for id in legacy.animals.keys():
		var canonical:Dictionary=legacy.animals[id]; var v:Dictionary={"species":canonical.species_id,"egg":canonical.is_egg}
		for k in old_keys: v[k]=canonical[k]
		v.health=Vitals.percent(canonical)
		v.friends={}
		for friend in canonical.relationships: v.friends[friend]=canonical.relationships[friend].affinity
		legacy.animals[id]=v
	var migrated:=Model.new(); var loaded:=migrated.restore(JSON.parse_string(JSON.stringify(legacy)))
	check(loaded and migrated.animals.size()==w.animals.size(),"legacy schema migration preserves population")
	if loaded:
		var all_same:=true
		for id in legacy.animals:
			var x:Dictionary=legacy.animals[id]; var y:Dictionary=migrated.animals[id]
			for k in old_keys:
				if normalized(x[k])!=normalized(y[k]): all_same=false
			if absf(float(x.health)-Vitals.percent(y))>0.001: all_same=false
			for friend in x.friends:
				if y.relationships[friend].affinity!=x.friends[friend] or y.relationships[friend].contact_minutes!=0: all_same=false
		check(all_same and normalized(legacy.resources)==normalized(migrated.resources) and legacy.rng_state==str(migrated.rng.state),"legacy identity, relationships, stock and RNG unchanged")
	var saved:=w.snapshot(); var recovered:=Model.new()
	check(recovered.restore(JSON.parse_string(JSON.stringify(saved))),"new schema full state restore")
	var intact:=normalized(recovered.snapshot()); var bad:=saved.duplicate(true); bad.animals[uid].hp=9999
	check(not recovered.restore(bad) and normalized(recovered.snapshot())==intact,"bad HP rejected atomically")
	bad=saved.duplicate(true); bad.animals[uid].species="CATERPIE"
	check(not recovered.restore(bad) and normalized(recovered.snapshot())==intact,"duplicate conflicting species alias rejected")
	bad=saved.duplicate(true); bad.animals[uid].sleep_pressure=101
	check(not recovered.restore(bad),"out-of-range need rejected")
	bad=saved.duplicate(true); bad.next_uid=1
	check(not recovered.restore(bad),"UID counter cannot overwrite current population")
	# Read-only check of actual existing trial save, never write to the live path.
	var candidates:=Save.new("user://caterpie_ecology_lab.json").candidates()
	if not candidates.is_empty():
		var existing:Dictionary=candidates[0].state.get("ecology",{}); var probe:=Model.new()
		check(probe.restore(existing) and probe.animals.size()==existing.animals.size() and probe.minute==existing.minute,"actual existing trial save read-only compatibility")
		print("ACTUAL_TRIAL_SCHEMA ",existing.schema," count=",existing.animals.size()," minute=",existing.minute)
	else: print("SKIP actual trial save not present; fixture covered")
	print("IDENTITY_QA ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
