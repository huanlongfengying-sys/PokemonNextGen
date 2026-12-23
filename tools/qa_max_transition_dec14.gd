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
	cells.sort_custom(func(a,b):return open_score(w,a)>open_score(w,b))



	var baseline:Dictionary=g.snapshot()
	for row in [["RATTATA","ASSURANCE","MAXDARKNESS",110,false],["PIKACHU","ELECTROBALL","GMAXVOLTCRASH",130,true]]:
		if not OS.get_cmdline_user_args().is_empty() and row[0] not in OS.get_cmdline_user_args():continue
		if not g.apply_snapshot(baseline):check(false,"baseline");break
		w=g.ecology
		var pair:=actors(w,cells,row[0],owner,"CHANSEY")
		check(not pair.is_empty(),"native pair "+row[0])
		if pair.is_empty():continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		if not a.moves.any(func(x):return x.id==row[1]):
			var unit=w.individual.unit(a);unit.learn_move(row[1],0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
		var bag=w.Trainer.bag(w,owner);bag.add("DYNAMAXBANDS")
		if row[4]:bag.add("MAXSOUP")
		w.trainers[owner].bag=bag.snapshot()
		if row[4]:check(Special.max_soup(w,owner,uid).ok,"paid Gmax factor")
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native combat "+row[0])
		var sid:String=w.duel_of(uid)
		if not w.duels.has(sid):continue
		# The opposing actor is a real direct-controlled actor, not a dummy
		# with invulnerability or modified collisions. No attack command.
		check(w.Realtime.Command.bind_direct(w,foe),"native idle opposing control")
		var view=g.ecology_view
		view.sync_actors();await process_frame
		var node:Node2D=view.actors.get(uid)
		check(is_instance_valid(node),"native visible actor")
		if not is_instance_valid(node):continue
		var anim=view.animator;anim.visual_world=w
		anim.update(node,a,0.016,1.0,true)
		var old_volume:Vector3=w.SpatialMotion.volume(a)
		var start:Dictionary=g.trainer_battle_action("dynamax","","","always",uid)
		check(start.ok,"player Max activation "+row[0])
		if not start.ok:print(start);continue
		var target:float=a.dynamax_scale
		var volume:Vector3=w.SpatialMotion.volume(a)
		check(volume.length()>old_volume.length() and target>=1.5,"authoritative full collision already admitted")
		anim.update(node,a,0.18,1.0,true)
		var mid:float=node.get_meta("max_visual_value",0.0)
		check(mid>1.0 and mid<target,"continuous growth "+row[0])
		check(w.SpatialMotion.volume(a)==volume,"visual does not change collision")
		var cloud:Sprite2D=node.get_node_or_null("DynamaxCloud")
		check(cloud!=null and cloud.visible and cloud.texture!=null,"real cloud atlas")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://qa_reports/max_growth_"+row[0]+"_dec14.png")==OK,"GPU growth")
		for i in range(2):
			check(g.orbit_set_pose(float(i)*1.2,0.78),"orbit "+str(i))
			view.sync_actors();await process_frame
			node=view.actors.get(uid)
			if is_instance_valid(node):anim.update(node,a,0.20,1.0,true)
		check(is_instance_valid(node),"orbit actor remains")
		if not is_instance_valid(node):continue
		anim.update(node,a,0.8,1.0,true)
		check(is_equal_approx(float(node.get_meta("max_visual_value")),target),"settled real body scale")
		check(anim.texture(w.Profiles.asset(a))!=null,"actual form art")
		if row[4]:check(a.get("special_form_id")=="PIKACHU_900","actual Gmax form")
		var order:Dictionary=g.trainer_battle_action("move",row[1],foe,"always",uid)
		check(order.ok,"player order "+row[1])
		var receipt:Dictionary={}
		for tick in range(900):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.uid==uid and e.kind=="battle_action" and e.data.get("max_conversion",{}).get("move")==row[2] and e.data.get("max_conversion",{}).get("base")==row[1]:receipt=e.data;break
			if not receipt.is_empty():break
			if tick%5==0 and w.duels.has(sid):
				view.sync_realtime_actors()
				if is_instance_valid(node) and not node.get_meta("rt_visual_conversion",{}).is_empty():
					anim.update(node,a,0.016,1.0,true)
					if not node.get_meta("qa_paid_flight",false):
						node.set_meta("qa_paid_flight",true)
						check(node.get_meta("rt_visual_conversion").move==row[2],"paid flight conversion")
			# A missed command may be retried through the original queue
			# only while the original three-action budget still permits it.
			if tick%30==0 and w.duels.has(sid) and Special.state(w,a).get("kind")=="dynamax" and not w.duels[sid].rt.motors[uid].has("trainer_order") and w.duels[sid].rt.motors[uid].phase=="ready":
				g.trainer_battle_action("move",row[1],foe,"always",uid)
		print("MAX_VISUAL_NATIVE ",row[0]," ",receipt.get("max_conversion",{})," damage ",receipt.get("damage",0))
		if receipt.is_empty():print("TRACE ",w.events.filter(func(e):return e.uid==uid and e.kind in ["rt_move_released","battle_action","trainer_order_expired","trainer_order_cancelled","dynamax_action_settled"]).slice(-8))
		check(int(receipt.get("damage",0))>0 and receipt.get("max_conversion",{}).get("power")==row[3],"actual converted damage "+row[1])
		view.sync_actors();view.sync_vfx_events()
		var visuals:Array=view.visual_transients.filter(func(n):return is_instance_valid(n) and n.has_node("BattleVFX") and n.get_meta("special_receipt","")=="battle_action")
		check(not visuals.is_empty(),"actual Max impact VFX")
		if not visuals.is_empty():
			var v:Node2D=visuals.back();var fx=v.get_node("BattleVFX")
			check(fx.art.visible and fx.art.texture!=null and fx.accent.visible and fx.accent.texture!=null,"distinct atlas core/accent")
			check(v.get_node("ActionSound").playing,"actual impact sound")
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png("res://qa_reports/max_impact_"+row[0]+"_dec14.png")==OK,"GPU impact frame")
		w.Realtime.Command.bind_direct(w,"")
		if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
		w.advance_realtime(w.Motor.DT)
		if not is_instance_valid(node):node=view.actors.get(uid)
		if is_instance_valid(node):
			anim.update(node,a,0.18,1.0,true)
			var shrink:float=node.get_meta("max_visual_value",0.0)
			check(shrink>1.0 and shrink<target,"continuous shrink")
			check(not a.has("dynamax_scale"),"authoritative body restored")
			anim.update(node,a,0.8,1.0,true)
			check(float(node.get_meta("max_visual_value"))==1.0 and not node.get_node("DynamaxCloud").visible,"cloud and scaling restored")
		check(g.apply_snapshot(g.snapshot()),"actual battle and restore save")
	result()

func open_score(w,at:Vector2i)->int:
	var score:=0
	for dy in range(-2,3):
		for dx in range(-2,3):
			var p:=at+Vector2i(dx,dy)
			if w.inside(p) and w.walkable(p) and w.resource_at(p)=="":score+=1
	return score
func actors(w,cells:Array,species:String,owner:String,target_species:String="CATERPIE")->Array:
	var uid:="";var chosen:=Vector2i.ZERO
	for at:Vector2i in cells:
		uid=w.spawn(species,at,"GENDERLESS" if species=="MEW" else "MALE")
		if uid!="":chosen=at;break
	if uid=="":return []
	var foe:=""
	for at:Vector2i in cells:
		if w.distance(at,chosen)<2 or w.distance(at,chosen)>(3 if species=="RATTATA" else 4):continue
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
