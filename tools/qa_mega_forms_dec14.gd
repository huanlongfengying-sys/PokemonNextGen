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

	var uid:=""
	var chosen:=Vector2i.ZERO
	for at:Vector2i in cells:
		uid=w.spawn("CHARIZARD",at,"FEMALE")
		if uid!="":chosen=at;break
	var foe:=""
	for at:Vector2i in cells:
		if w.distance(at,chosen)<2 or w.distance(at,chosen)>4:continue
		foe=w.spawn("CATERPIE",at,"MALE")
		if foe!="":break
	check(uid!="" and foe!="","real native Mega actors")
	if uid=="" or foe=="":result();return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for actor in [a,b]:
		actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,55);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,80);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	var bag=w.Trainer.bag(w,owner)
	check(bag.add("MEGARINGS") and bag.add("CHARIZARDITEX"),"actual imported ring and stone")
	w.trainers[owner].bag=bag.snapshot()
	check(w.Trainer.use_party_item(w,owner,uid,"CHARIZARDITEX","held").ok,"real stone bag transfer")
	check(a.held_item=="CHARIZARDITEX" and w.Trainer.bag(w,owner).quantity("CHARIZARDITEX")==0,"one stone on native actor")
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"actual Mega encounter")
	var sid:String=w.duel_of(uid)
	if sid=="":result();return
	var before:Array=[a.uid,a.personal_id,a.species_id,a.hp,a.iv.duplicate(true),a.moves.duplicate(true)]
	var oldatk:float=w.Realtime.effective_stat(w,a,"ATTACK")
	var r:Dictionary=g.trainer_battle_action("mega","","","always",uid)
	print("MEGA_DIAG ",r," cell ",a.cell," ability ",a.ability)
	check(r.get("ok",false),"formal Mega player command")
	if not r.get("ok",false):result();return
	check(Special.state(w,a).get("form")=="CHARIZARD_1" and w.Realtime.TransformSkill.shape(a)=="CHARIZARD_1","native shape projection")
	check(w.Realtime.TransformSkill.types(w,a)==["FIRE","DRAGON"] and w.Realtime.TransformSkill.ability(a,w)=="TOUGHCLAWS","actual Mega types and ability")
	check(w.Realtime.effective_stat(w,a,"ATTACK")>oldatk and w.Realtime.effective_stat(w,a,"ATTACK")==float(NextGenPokemonIndividual.stats_for_species(a,w.Profiles.BattleForms.ROWS.CHARIZARD_1).ATTACK),"original nature IV EV formula on Mega base stats")
	check([a.uid,a.personal_id,a.species_id,a.hp,a.iv,a.moves]==before,"canonical identity HP and moves unchanged")
	check(not g.trainer_battle_action("mega","","","always",uid).ok,"one Mega admission")
	check(not w.Realtime.Items.move_allowed(w,w.duels[sid],a,"FLING"),"matching stone cannot be flung")
	var swap_receipt:Dictionary=w.Realtime.Items.swap(a,b,w)
	check(not swap_receipt.swapped and w.Realtime.Items.valid_swap(swap_receipt) and a.held_item=="CHARIZARDITEX","matching stone swap rejection and receipt")
	check(is_equal_approx(w.Realtime.Program.AbilityEffects.power(w,a,80.0,"DRAGONCLAW"),104.0),"contact move Tough Claws multiplier")
	check(w.spawn("CHARIZARD_1",chosen,"MALE")=="","form cannot spawn as duplicate canonical actor")
	g.ecology_view.sync_actors()
	for i in range(3):await process_frame
	await capture("mega_charizard_x_dec14")
	var actor:Node2D=g.ecology_view.actors.get(uid)
	check(actor!=null and actor.get_meta("asset_key","")=="CHARIZARD_1"+("_shiny" if a.shiny else ""),"actual directional sprite in native actor")
	check(g.apply_snapshot(g.snapshot()),"active Mega formal snapshot reload")
	w=g.ecology;a=w.animals[uid];b=w.animals[foe]
	check(w.Realtime.TransformSkill.shape(a)=="CHARIZARD_1" and w.Realtime.TransformSkill.types(w,a)==["FIRE","DRAGON"],"restored shape and typing")
	var move:="FLAMETHROWER"
	if not w.Realtime.Program.knows(w,a,w.Realtime.Program.native_recipe(w,move)):move="EMBER"
	check(g.trainer_battle_action("move",move,foe,"always",uid).ok,"real native move ordered in Mega")
	var landed:=false
	for tick in range(1200):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="battle_action" and e.uid==uid and e.data.get("damage",0)>0):
			landed=true;break
	check(landed,"real Mega attack lands")
	check(g.apply_snapshot(g.snapshot()),"actual Mega attack proof reload")
	w=g.ecology;a=w.animals[uid]
	if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
	w.advance_realtime(w.Motor.DT)
	check(not a.has("special_form_id") and w.Realtime.TransformSkill.shape(a)=="CHARIZARD","normal body restored at battle end")
	check(w.Realtime.TransformSkill.types(w,a)==["FIRE","FLYING"] and a.held_item=="CHARIZARDITEX","original types and held stone restored")
	check(g.apply_snapshot(g.snapshot()),"post-battle snapshot")
	result()
