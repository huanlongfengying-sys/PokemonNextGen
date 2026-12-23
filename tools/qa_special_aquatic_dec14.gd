extends "res://tools/qa_formal_buildings_dec09.gd"
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
const X=preload("res://runtime/ecology/ecology_cave_expeditions.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	var owner:String=w.Trainer.PLAYER
	var starmie:bool="--starmie" in OS.get_cmdline_user_args()
	var species:String="STARMIE" if starmie else "GYARADOS"
	var stone:String="STARMINITE" if starmie else "GYARADOSITE"
	var form_id:String="STARMIE_1" if starmie else "GYARADOS_1"
	var move:String="TACKLE" if starmie else "BITE"
	var bank:=Vector2i(-1,-1)
	var uid:=""
	var foe:=""
	var candidate_count:=0
	for value in w.water_cells.values():
		var t:Vector2i=w.pos(value)
		if w.Entities.water_depth(w,t)<2:continue
		var broad:=true
		for dy in range(-1,2):
			for dx in range(-1,2):
				if not w.Entities.liquid_at(w,t+Vector2i(dx,dy)):broad=false
		if not broad:continue
		for d in w.DIRS:
			var n:Vector2i=t+d*4
			if w.Entities.water_depth(w,n)<2 or w.region_id(t)!=w.region_id(n):continue
			for dy in range(-4,5):
				for dx in range(-4,5):
					var b:=t+Vector2i(dx,dy)
					if not w.inside(b) or not w.walkable(b) or w.region_id(b)!=w.region_id(t) or w.distance(b,n)>7 or w.distance(b,t)<3 or not w.SpatialMotion.player_clear(w,b,b):continue
					if not [t,n].all(func(z):return w.Habitat.sight_clear(w,Vector3(b.x*32.0,b.y*32.0,16),Vector3(z.x*32.0,z.y*32.0,0.1))):continue
					candidate_count+=1
					# Spawn only using native admission, after a real legal bank is selected.
					if not stand(g,b):continue
					uid=w.spawn(species,t,"GENDERLESS" if starmie else "MALE")
					if uid=="":continue
					bank=b
					for step in [d*4,d*3,d*5,Vector2i(-d.y,d.x)*4,Vector2i(d.y,-d.x)*4]:
						var dest:Vector2i=t+step
						if not w.Entities.liquid_at(w,dest) or w.distance(b,dest)>7 or w.region_id(dest)!=w.region_id(t):continue
						foe=w.spawn("HORSEA",dest,"FEMALE")
						if foe!="":break
					break
				if uid!="":break
			if uid!="":break
		if uid!="" or candidate_count>=200:break
	print("AQUATIC_CANDIDATES ",candidate_count)
	check(bank.x>=0,"native shoreline")
	check(uid!="" and foe!="","native aquatic species")
	if uid=="" or foe=="":result();return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=100.0;actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.stress=0;actor.social=20
		a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		b.relationships[a.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,65);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,70);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	var bag=w.Trainer.bag(w,owner);bag.add("MEGARINGS");bag.add(stone);w.trainers[owner].bag=bag.snapshot()
	check(w.Trainer.use_party_item(w,owner,uid,stone,"held").ok,"native stone equip")
	var order:Dictionary=g.trainer_battle_action("start","",foe,"always",uid)
	check(order.ok,"native spatial encounter")
	if not order.ok:print("AQUATIC_START ",order);result();return
	var sid:String=w.duel_of(uid)
	var activation:Dictionary=g.trainer_battle_action("mega","","","always",uid)
	var probe:=a.duplicate(false);probe.special_form_id=form_id
	print("AQUATIC_MEGA ",activation," point=",w.Motor.point3(w,a)," den=",Special.near_den(w,a)," volume=",w.SpatialMotion.volume(probe)," clear=",w.SpatialMotion.expanded_water_clear(w,probe,w.Motor.point3(w,a),w.Motor.point3(w,a),w.SpatialMotion.volume(probe)))
	check(activation.ok and a.get("special_form_id","")==form_id,"native aquatic Mega activation")
	if not activation.ok:result();return
	check(w.Realtime.TransformSkill.types(w,a)==w.Profiles.BattleForms.ROWS[form_id].types,"native Mega typing")
	if starmie:
		check(w.Realtime.TransformSkill.ability(a,w)=="HUGEPOWER" and w.Realtime.Program.AbilityEffects.stat(w,a,"ATTACK")==2.0,"native Huge Power")
		var png:=Image.load_from_file("res://runtime/ecology/data/special_forms/"+form_id+".png")
		var shiny:=Image.load_from_file("res://runtime/ecology/data/special_forms/"+form_id+"_shiny.png")
		check(png!=null and shiny!=null and png.get_size()==Vector2i(256,256) and shiny.get_size()==Vector2i(256,256),"original donor normal and shiny atlases")
		check(w.HumanNPC.E.RECIPES.get("special_stone_"+stone.to_lower(),{}).get("out")==stone,"native stone crafting recipe")
	check(g.apply_snapshot(g.snapshot()),"native aquatic form save")
	w=g.ecology;a=w.animals[uid]
	var unit=w.individual.unit(a)
	if not a.moves.any(func(x):return x.id==move):
		unit.learn_move(move,0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
	check(g.trainer_battle_action("move",move,foe,"always",uid).ok,"native aquatic move")
	var hit:=false
	for tick in range(800):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="battle_action" and e.uid==uid and e.data.get("move","")==move and int(e.data.get("damage",0))>0):hit=true;break
	check(hit,"actual aquatic Mega hit")
	check(g.apply_snapshot(g.snapshot()),"actual combat save")
	w=g.ecology;a=w.animals[uid]
	if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
	w.advance_realtime(w.Motor.DT)
	check(not a.has("special_form_id"),"aquatic reversion")
	result()
