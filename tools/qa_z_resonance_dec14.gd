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
	
	if den.is_empty():result();return
	var mouth:Vector2i=w.pos(den.portals[0].surface)
	if not stand(g,mouth) or not g.mountain_portal() or not g.mountain_portal():check(false,"den discovery setup");result();return
	
	
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	
	if cells.size()<2:result();return


	var pair:=actors(w,cells,"PIKACHU",owner,"CHANSEY")
	check(not pair.is_empty(),"native visual actors")
	if pair.is_empty():result();return
	var uid:String=pair[0];var foe:String=pair[1]
	var a:Dictionary=w.animals[uid]
	var u=w.individual.unit(a)
	u.learn_move("THUNDERBOLT",0 if a.moves.size()>=4 else -1);a.merge(u.state,true)
	var bag=w.Trainer.bag(w,owner)
	bag.add("ZRING");bag.add("ELECTRIUMZ");w.trainers[owner].bag=bag.snapshot()
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native combat")
	var sid:String=w.duel_of(uid)
	if not w.duels.has(sid):result();return
	var view=g.ecology_view
	check(g.orbit_set_pose(0.0,0.78),"initial orbit")
	await process_frame
	view.sync_actors();view.sync_vfx_events()
	check(g.trainer_battle_action("z_move","THUNDERBOLT",foe,"always",uid).ok,"paid player Z order")
	var release:Dictionary={}
	for i in range(900):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		for e in w.events:
			if e.uid==uid and e.kind=="z_power_released":release=e;break
		if not release.is_empty():break
	check(not release.is_empty(),"real paid release")
	if release.is_empty():result();return
	view.sync_actors();view.sync_vfx_events()
	var fx:Node2D=view.actor_layer.get_node_or_null("ZTrainerResonance")
	check(is_instance_valid(fx) and fx.get_meta("z_resonance")==release.data.attack,"trainer resonance from actual release")
	if not is_instance_valid(fx):result();return
	check(fx.get_child_count()==3 and fx.get_child(0).texture!=null and fx.get_child(2).texture!=null,"original ring and shared atlas")
	var sounds=view.actor_layer.get_children().filter(func(n):return n.has_meta("special_receipt") and n.get_meta("special_receipt")=="z_power_released")
	check(sounds.any(func(n):return n.get_node("ActionSound").playing and n.get_node("ActionSound").stream!=null),"paid release audio playing")
	var before=w.snapshot()
	await create_timer(0.30).timeout
	check(is_instance_valid(fx) and fx.get_child(2).position.distance_to(Vector2(0,-24))>4,"energy moved before camera rotation")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://qa_reports/z_resonance_charge_dec14.png")==OK,"GPU charge frame")
	check(g.orbit_set_pose(1.1,0.78),"second orbit")
	await create_timer(0.25).timeout
	print("ORBIT_FX_LIVE ",is_instance_valid(fx)," pos ",fx.get_child(2).position if is_instance_valid(fx) else Vector2.INF)
	check(is_instance_valid(fx) and fx.get_child(2).position.distance_to(Vector2(0,-24))>4,"energy moved from trainer")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://qa_reports/z_resonance_transfer_dec14.png")==OK,"GPU transfer frame")
	await create_timer(0.8).timeout
	check(not is_instance_valid(fx),"bounded visual expires")
	check(w.snapshot()==before,"rendering does not change simulation")
	var hit:Dictionary={}
	for i in range(900):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		for e in w.events:
			if e.uid==uid and e.kind=="battle_action" and e.data.has("z_conversion"):hit=e.data;break
		if not hit.is_empty():break
	check(int(hit.get("damage",0))>0,"real native Z damage")
	check(g.apply_snapshot(g.snapshot()),"native snapshot after hit")
	result()

func actors(w,cells:Array,species:String,owner:String,target_species:String="CATERPIE")->Array:
	var uid:="";var chosen:=Vector2i.ZERO
	for at:Vector2i in cells:
		uid=w.spawn(species,at,"GENDERLESS" if species=="MEW" else "MALE")
		if uid!="":chosen=at;break
	if uid=="":return []
	var foe:=""
	for at:Vector2i in cells:
		if w.distance(at,chosen)<2 or w.distance(at,chosen)>4:continue
		foe=w.spawn(target_species,at,"FEMALE")
		if foe!="":break
	if foe=="":return []
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for actor in [a,b]:
		actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
		if actor.held_item!="":actor.held_item=""
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,35);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,55 if target_species=="CHANSEY" else 95);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	return [uid,foe]
