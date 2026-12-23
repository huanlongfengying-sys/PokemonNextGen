extends "res://tools/qa_formal_buildings_dec09.gd"
const X=preload("res://runtime/ecology/ecology_cave_expeditions.gd")
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	var owner:String=w.Trainer.PLAYER
	var den:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax":den=c;break
	check(not den.is_empty(),"real dynamax cave location")
	if den.is_empty():result();return
	var mouth:Vector2i=w.pos(den.portals[0].surface)
	check(stand(g,mouth) and g.mountain_portal(),"actual den entrance")
	check(den.get("expedition",{}).get("mode")=="dynamax","native den discovered")
	check(g.mountain_portal(),"actual den exit")
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	check(cells.size()>=2,"legal den battle field")
	if cells.size()<2:result();return


	var baseline:Dictionary=g.snapshot()
	var cases:Array=[
		["VENUSAUR","VENUSAUR_1","VENUSAURITE","RAZORLEAF"],
		["CHARIZARD","CHARIZARD_2","CHARIZARDITEY","FLAMETHROWER"],
		["BLASTOISE","BLASTOISE_1","BLASTOISINITE","WATERPULSE"],
		["BEEDRILL","BEEDRILL_1","BEEDRILLITE","BUGBITE"],
		["PIDGEOT","PIDGEOT_1","PIDGEOTITE","GUST"],
		["PINSIR","PINSIR_1","PINSIRITE","VISEGRIP"]]
	if "--overstock-only" in OS.get_cmdline_user_args():
		cases=[["RAICHU","RAICHU_2","RAICHUNITEX","THUNDERBOLT"],["RAICHU","RAICHU_3","RAICHUNITEY","THUNDERBOLT"],["DRAGONITE","DRAGONITE_1","DRAGONINITE","WINGATTACK"]]
	for row in cases:
		if "--pinsir-only" in OS.get_cmdline_user_args() and row[0]!="PINSIR":continue
		if not g.apply_snapshot(baseline):check(false,"baseline");break
		w=g.ecology
		var uid:=""
		var chosen:=Vector2i.ZERO
		for at:Vector2i in cells:
			uid=w.spawn(row[0],at,"MALE" if row[0] not in ["MEWTWO","STARMIE"] else "GENDERLESS")
			if uid!="":chosen=at;break
		var foe:=""
		for at:Vector2i in cells:
			if w.distance(at,chosen)<2 or w.distance(at,chosen)>4:continue
			foe=w.spawn("CATERPIE",at,"FEMALE")
			if foe!="":break
		check(uid!="" and foe!="","native actors "+row[0])
		if uid=="" or foe=="":continue
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		for actor in [a,b]:
			actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
		w.Trainer.bind(w,a,owner,"POKEBALL",false)
		a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
		w.individual.update_level(a,65);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
		w.individual.update_level(b,85);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
		var bag=w.Trainer.bag(w,owner)
		if bag.quantity("MEGARINGS")==0:bag.add("MEGARINGS")
		bag.add(row[2]);w.trainers[owner].bag=bag.snapshot()
		check(w.Trainer.use_party_item(w,owner,uid,row[2],"held").ok,"equip "+row[2])
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		var started:bool=w.Realtime.Group.start(w,[uid,foe],true,[edge])
		check(started,"native encounter "+row[0])
		if not started:continue
		var sid:String=w.duel_of(uid)
		var original:Array=[a.uid,a.personal_id,a.species_id,a.hp,a.iv.duplicate(true)]
		var activation:Dictionary=g.trainer_battle_action("mega","","","always",uid)
		print("MEGA_CASE ",row[0]," ",activation)
		check(activation.ok,"player Mega "+row[0])
		if not activation.ok:
			w.Combat.finish(w,sid,"interrupted");continue
		check(w.Realtime.TransformSkill.shape(a)==row[1],"original form "+row[1])
		check([a.uid,a.personal_id,a.species_id,a.hp,a.iv]==original,"canonical identity "+row[0])
		var form:Dictionary=w.Profiles.BattleForms.ROWS[row[1]]
		check(w.Realtime.TransformSkill.types(w,a)==form.types,"native typing "+row[0])
		var expected:String=form.ability
		if expected=="TRACE":
			check(a.has("battle_trait") and w.Realtime.TransformSkill.ability(a,w)==w.Realtime.TransformSkill.ability(b,w),"Trace actual opponent")
		else:
			check(w.Realtime.TransformSkill.ability(a,w)==expected,"native ability "+expected)
		if expected=="SHADOWTAG":check(w.Realtime.Secondary.escape_locked(w,w.duels[sid],foe),"Shadow Tag native withdrawal lock")
		if expected=="SHELLARMOR":check(not w.Realtime.Program.AbilityEffects.critical_allowed(w,a,b),"Shell Armor native critical prevention")
		if expected=="THICKFAT":check(is_equal_approx(w.Realtime.Program.AbilityEffects.element(w,b,a,"FIRE",1.0),0.5),"Thick Fat actual multiplier")
		if expected=="DROUGHT":check(w.Realtime.Program.EnvironmentSkill.weather(w.duels[sid],w)=="sun","Drought actual field")
		if expected=="MEGALAUNCHER":check(is_equal_approx(w.Realtime.Program.AbilityEffects.power(w,a,60.0,"WATERPULSE",w.Realtime.Program.native_recipe(w,"WATERPULSE")),90.0),"Mega Launcher actual power")
		if expected=="ADAPTABILITY":check(w.Realtime.Program.AbilityEffects.stab(w,a,"BUG")==2.0,"Adaptability actual STAB")
		if expected=="HUGEPOWER":check(is_equal_approx(w.Realtime.Program.AbilityEffects.stat(w,a,"ATTACK"),2.0),"Huge Power existing damage multiplier")
		if expected=="MULTISCALE":check(is_equal_approx(w.Realtime.Program.AbilityEffects.damage_factor(w,b,a),0.5),"Multiscale full HP")
		if "--overstock-only" in OS.get_cmdline_user_args():
			var png:=Image.load_from_file("res://runtime/ecology/data/special_forms/"+row[1]+".png")
			var shiny:=Image.load_from_file("res://runtime/ecology/data/special_forms/"+row[1]+"_shiny.png")
			check(png!=null and shiny!=null and png.get_size()==Vector2i(256,256) and shiny.get_size()==Vector2i(256,256),"original donor normal and shiny atlases")
			check(w.HumanNPC.E.RECIPES.get("special_stone_"+str(row[2]).to_lower(),{}).get("out")==row[2],"actual evolution stone recipe")
		if expected=="AERILATE":check(w.Realtime.Program.damage_mix(w,a,w.Realtime.Program.native_recipe(w,row[3]))=={"FLYING":100},"Aerilate actual type conversion")
		check(g.apply_snapshot(g.snapshot()),"active Mega save "+row[0])
		w=g.ecology;a=w.animals[uid];b=w.animals[foe]
		# Isolated training fixture: teach a legal native species move from its own learnset.
		var unit=w.individual.unit(a)
		if not a.moves.any(func(x):return x.id==row[3]):
			unit.learn_move(row[3],0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
		check(g.trainer_battle_action("move",row[3],foe,"always",uid).ok,"native order "+row[3])
		var landed:=false
		for tick in range(1200):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			if w.events.any(func(e):return e.kind=="battle_action" and e.uid==uid and e.data.get("move")==row[3] and maxi(int(e.data.get("damage",0)),int(e.data.get("area_damage",0)))>0):
				landed=true;break
		check(landed,"actual damage "+row[0])
		check(g.apply_snapshot(g.snapshot()),"actual combat save "+row[0])
		w=g.ecology;a=w.animals[uid]
		if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
		w.advance_realtime(w.Motor.DT)
		check(not a.has("special_form_id") and not a.has("battle_trait") and a.held_item==row[2],"restore "+row[0])
	result()
