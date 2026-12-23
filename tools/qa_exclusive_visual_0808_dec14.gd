extends "res://tools/qa_max_transition_dec14.gd"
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
	var cases:Array=[["PIKACHU","VOLTTACKLE","PIKANIUMZ","CATASTROPIKA","ELECTRIC","VFX_SPARK"],["SNORLAX","GIGAIMPACT","SNORLIUMZ","PULVERIZINGPANCAKE","GROUND","ROCK"],["PIKACHU","ELECTROBALL","MAXSOUP","GMAXVOLTCRASH","ELECTRIC","VFX_SPARK"]]
	for row in cases:
		if not OS.get_cmdline_user_args().is_empty() and row[3] not in OS.get_cmdline_user_args():continue
		if not g.apply_snapshot(baseline):check(false,"baseline");break
		w=g.ecology
		var view=g.ecology_view
		view.animator.particles_enabled=true;view.animator.sounds_enabled=true
		var pair:=actors(w,cells,row[0],owner,"CHANSEY")
		check(pair.size()==2,"native pair "+row[3])
		if pair.size()!=2:continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		w.Realtime.Items.write_held(w,b,"ROCKYHELMET")
		if row[0]=="SNORLAX":w.individual.update_level(a,60);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
		if not a.moves.any(func(slot):return slot.id==row[1]):
			var u=w.individual.unit(a);u.learn_move(row[1],0 if a.moves.size()>=4 else -1);a.merge(u.state,true)
		var maxed:bool=row[2]=="MAXSOUP"
		var bag=w.Trainer.bag(w,owner);bag.add("ZRING");bag.add("DYNAMAXBANDS");bag.add(row[2]);w.trainers[owner].bag=bag.snapshot()
		if maxed:check(Special.max_soup(w,owner,uid).ok,"actual paid soup")
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native encounter")
		var sid:String=w.duel_of(uid)
		if not w.duels.has(sid):continue
		w.Realtime.Command.bind_direct(w,foe)
		view.sync_actors();await process_frame
		w.Realtime.Command.bind_direct(w,foe)
		if maxed:check(g.trainer_battle_action("dynamax","","","always",uid).ok,"actual Gmax activation")
		check(g.trainer_battle_action("move" if maxed else "z_move",row[1],foe,"always",uid).ok,"actual exclusive player order")
		var receipt:Dictionary={};var release_seen:=false;var flight_seen:=false
		for tick in range(900):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			if tick%2==0:
				view.sync_realtime_actors();view.sync_vfx_events();view.orbit_depth_actors()
				if not maxed and not release_seen:
					var release:=find_exclusive(view,"z_power_released",row[3])
					if release!=null:
						var fx=release.get_node("BattleVFX");var snd:AudioStreamPlayer2D=release.get_node("ActionSound")
						check(fx.art.texture==view.animator.skill_atlas.frame(row[4],0) or fx.art.texture!=null and fx.signature.contains(row[3]),"actual exclusive release construction")
						check(snd.stream!=null and snd.playing,"actual release audio")
						release_seen=true
				var node:Node2D=view.actors.get(uid)
				if not flight_seen and is_instance_valid(node) and node.get_meta("rt_visual_conversion",{}).get("move")==row[3]:
					view.animator.update(node,a,0.016,1.0,true)
					for anchor in node.get_children():
						var f=anchor.get_node_or_null("BattleVFX")
						if f!=null and f.active and f.mode=="flight" and f.signature.contains(row[3]):
							check(f.art.texture!=null,"actual exclusive flight art "+row[3])
							flight_seen=true;break
			for e in w.events:
				if e.uid!=uid or e.kind!="battle_action" or e.data.get("session")!=sid:continue
				if e.data.get("max_conversion",e.data.get("z_conversion",{})).get("move")==row[3] and int(e.data.get("damage",0))>0:receipt=e.data;break
			if not receipt.is_empty():break
		check(not receipt.is_empty(),"real paid native hit "+row[3])
		if receipt.is_empty():
			print("TRACE ",w.events.filter(func(e):return e.uid==uid and e.kind in ["trainer_order_expired","battle_action","z_power_released"]).slice(-5));continue
		check(maxed or release_seen,"real release witnessed "+row[3])
		check(flight_seen,"real flight witnessed "+row[3])
		view.sync_realtime_actors();view.sync_vfx_events();view.orbit_depth_actors()
		var anchor:=find_exclusive(view,"battle_action" if maxed else "z_power_settled",row[3])
		check(anchor!=null,"actual exclusive impact")
		if anchor!=null:
			var fx=anchor.get_node("BattleVFX");var snd:AudioStreamPlayer2D=anchor.get_node("ActionSound")
			var stamp:int=0 if not maxed else int(receipt.get("tick",0))
			check(fx.art.texture==view.animator.skill_atlas.frame(row[4],stamp) and fx.accent.texture==view.animator.skill_atlas.frame(row[5],stamp+8),"actual original atlas core and accent "+row[3])
			check(snd.stream!=null and snd.playing,"actual impact sound "+row[3])
			var pos:Vector2=w.Motor.unpack(receipt.rt.target);var depth:Vector3=anchor.get_meta("depth_point")
			check(Vector2(depth.x,depth.y).is_equal_approx(pos),"actual paid impact location")
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png("res://qa_reports/exclusive_"+row[3]+"_0808_dec14.png")==OK,"actual Vulkan frame")
			check(g.orbit_set_pose(1.25,0.78),"second orbit camera")
			view.orbit_depth_actors();await process_frame
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png("res://qa_reports/exclusive_orbit_"+row[3]+"_0808_dec14.png")==OK,"actual orbit frame")
		w.Realtime.Command.bind_direct(w,"")
		check(g.apply_snapshot(g.snapshot()),"native save after visual")
	result()
func find_exclusive(view,kind:String,id:String)->Node2D:
	for item in view.visual_transients:
		if is_instance_valid(item) and item.get_meta("special_receipt","")==kind and item.get_meta("exclusive_move","")==id and not item.is_queued_for_deletion() and item.has_node("BattleVFX"):return item
	return null
