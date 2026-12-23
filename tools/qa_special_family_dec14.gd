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


	var cases:Array=[
		["ALAKAZAM","ALAKAZAM_1","ALAKAZITE","CONFUSION"],
		["GENGAR","GENGAR_1","GENGARITE","SHADOWBALL"],
		["SLOWBRO","SLOWBRO_2","SLOWBRONITE","WATERGUN"],
		["AERODACTYL","AERODACTYL_1","AERODACTYLITE","BITE"],
		["MEWTWO","MEWTWO_2","MEWTWONITEY","CONFUSION"]]
	for row in cases:
		var uid:=""
		var chosen:=Vector2i.ZERO
		for at:Vector2i in cells:
			uid=w.spawn(row[0],at,"MALE" if row[0]!="MEWTWO" else "GENDERLESS")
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
		if expected=="INSOMNIA":check(w.Realtime.StatusSkill.immune("SLEEP","HYPNOSIS",form.types,expected,""),"Insomnia native status prevention")
		check(g.apply_snapshot(g.snapshot()),"active Mega save "+row[0])
		w=g.ecology;a=w.animals[uid];b=w.animals[foe]
		check(g.trainer_battle_action("move",row[3],foe,"always",uid).ok,"native order "+row[3])
		var landed:=false
		for tick in range(1200):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			if w.events.any(func(e):return e.kind=="battle_action" and e.uid==uid and e.data.get("damage",0)>0):
				landed=true;break
		check(landed,"actual damage "+row[0])
		check(g.apply_snapshot(g.snapshot()),"actual combat save "+row[0])
		w=g.ecology;a=w.animals[uid]
		if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
		w.advance_realtime(w.Motor.DT)
		check(not a.has("special_form_id") and not a.has("battle_trait") and a.held_item==row[2],"restore "+row[0])
	result()
