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
	var uid:String=w.spawn("CHARMANDER",cells[0],"FEMALE")
	var foe:=""
	for at:Vector2i in cells:
		if w.distance(at,cells[0])<2 or w.distance(at,cells[0])>4:continue
		foe=w.spawn("CATERPIE",at,"MALE")
		if foe!="":break
	check(uid!="" and foe!="","native encounter actors")
	if uid=="" or foe=="":result();return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for actor in [a,b]:
		actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,40);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,75);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	var bag=w.Trainer.bag(w,owner)
	check(bag.add("DYNAMAXCANDY",2) and bag.add("DYNAMAXCANDYXL") and bag.add("DYNAMAXBANDS"),"actual imported item fixture")
	w.trainers[owner].bag=bag.snapshot()
	check(Special.candy(w,owner,uid,"DYNAMAXCANDY").ok and Special.candy(w,owner,uid,"DYNAMAXCANDYXL").ok and a.dynamax_level==4,"ordinary and XL candy paid on native actor")
	check(w.Trainer.bag(w,owner).quantity("DYNAMAXCANDY")==1 and w.Trainer.bag(w,owner).quantity("DYNAMAXCANDYXL")==0,"actual bag debits")
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"real group battle")
	var sid:String=w.duel_of(uid)
	if sid=="":result();return
	var s:Dictionary=w.duels[sid]
	var before:Vector3=w.SpatialMotion.volume(a)
	var identity:Array=[a.uid,a.personal_id,a.species_id,a.hp,a.iv.duplicate(true)]
	var r:Dictionary=g.trainer_battle_action("dynamax","","","always",uid)
	check(r.get("ok",false),"actual trainer Dynamax command")
	if not r.get("ok",false):
		print("DYNAMAX_DIAG ",r," scale ",Special.projected_scale(w,a)," near ",Special.near_den(w,a)," at ",a.cell," mouth ",mouth);result();return
	var form:Dictionary=Special.state(w,a)
	check(form.kind=="dynamax" and w.SpatialMotion.volume(a).x>before.x and a.dynamax_scale==form.scale,"real shared collision envelope enlarged")
	check(is_equal_approx(Special.hp_factor(w,a),1.7) and Special.normalized_damage(w,a,17)==10,"level-based normalized HP capacity")
	check([a.uid,a.personal_id,a.species_id,a.hp,a.iv]==identity and w.Realtime.TransformSkill.types(w,a)==["FIRE"],"identity HP percentage and native typing unchanged")
	check(not g.trainer_battle_action("dynamax","","","always",uid).ok,"no duplicate special form")

	var recipe:Dictionary=w.Realtime.Program.native_recipe(w,"EMBER")
	check(w.Realtime.Program.knows(w,a,recipe) and Special.max_move(w,a,recipe).get("move")=="MAXFLARE","learned native Ember converts to Max Flare")
	var reached:=false
	for tick in range(1200):
		if not w.duels.has(sid) or Special.state(w,a).is_empty():break
		if tick%60==0:g.trainer_battle_action("move","EMBER",foe,"always",uid)
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="dynamax_effect_applied" and e.uid==uid and e.data.move=="MAXFLARE"):
			reached=true;break
	check(reached,"native damaging Max Flare reaches real field effect")
	if reached and w.duels.has(sid):
		check(w.Realtime.Program.EnvironmentSkill.weather(w.duels[sid],w)=="sun","Max Flare changes shared combat weather")
		check(g.apply_snapshot(g.snapshot()),"Max weather active snapshot reload")
		w=g.ecology
		check(w.Realtime.Program.EnvironmentSkill.weather(w.duels[sid],w)=="sun","weather survives native restore")
	result()
