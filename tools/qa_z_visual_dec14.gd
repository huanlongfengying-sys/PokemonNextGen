extends "res://tools/qa_special_elements_dec14.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var owner:String=w.Trainer.PLAYER
	var den:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax":den=c;break
	if den.is_empty():check(false,"test location");result();return
	var mouth:Vector2i=w.pos(den.portals[0].surface)
	if not stand(g,mouth) or not g.mountain_portal() or not g.mountain_portal():check(false,"test location");result();return
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	w.minute=720
	var baseline:Dictionary=g.snapshot()
	var seen_textures:Array=[]
	for row in [["CHARMANDER","EMBER","FIRIUMZ","FIRE","z_move"],["PIKACHU","THUNDERSHOCK","ELECTRIUMZ","ELECTRIC","z_move"],["CUBONE","MUDSLAP","","GROUND","dynamax"]]:
		if not g.apply_snapshot(baseline):check(false,"visual baseline");break
		w=g.ecology
		var view=g.ecology_view
		view.animator.particles_enabled=true;view.animator.sounds_enabled=true
		var pair:=actors(w,cells,row[0],owner)
		if pair.is_empty():check(false,"visual actors "+row[0]);continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid]
		var bag=w.Trainer.bag(w,owner)
		if row[4]=="z_move":bag.add("ZRING");bag.add(row[2])
		else:bag.add("DYNAMAXBANDS")
		w.trainers[owner].bag=bag.snapshot()
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		if not w.Realtime.Group.start(w,[uid,foe],true,[edge]):check(false,"visual encounter "+row[3]);continue
		var sid:String=w.duel_of(uid)
		view.sync_actors();view.sync_realtime_actors();view.sync_vfx_events()
		if row[4]=="dynamax":
			check(g.trainer_battle_action("dynamax","","","always",uid).ok,"real Max activation "+row[3])
		check(g.trainer_battle_action("z_move" if row[4]=="z_move" else "move",row[1],foe,"always",uid).ok,"real visual order "+row[3])
		var release_seen:=false;var hit_seen:=false
		for tick in range(900):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			if row[4]=="z_move" and not release_seen and w.events.any(func(e):return e.kind=="z_power_released" and e.uid==uid and e.data.session==sid):
				view.sync_realtime_actors();view.sync_vfx_events();view.orbit_depth_actors()
				var found:=find_fx(view,"z_power_released")
				check(found!=null,"GPU release node "+row[3])
				if found!=null:
					check(found.has_node("BattleVFX") and found.get_node("BattleVFX").active,"visible native release "+row[3])
					var audio:AudioStreamPlayer2D=found.get_node("ActionSound")
					check(audio.stream!=null and audio.playing,"decoded playing release audio "+row[3])
				await capture("special_release_"+row[3].to_lower()+"_dec14")
				release_seen=true
			var hits:Array=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==uid and e.data.session==sid and e.data.has("z_conversion" if row[4]=="z_move" else "max_conversion") and int(e.data.get("damage",0))>0)
			if hits.is_empty():continue
			view.sync_realtime_actors();view.sync_vfx_events();view.orbit_depth_actors()
			var found:=find_fx(view,"z_power_settled" if row[4]=="z_move" else "battle_action")
			check(found!=null and found.has_node("BattleVFX"),"native hit visual "+row[3])
			if found!=null and found.has_node("BattleVFX"):
				var fx=found.get_node("BattleVFX")
				check(fx.active and fx.art.texture!=null,"GPU material actual "+row[3])
				if fx.art.texture!=null:seen_textures.append(hash(fx.art.texture.get_image().get_data()))
				var audio:AudioStreamPlayer2D=found.get_node("ActionSound")
				check(audio.stream!=null and audio.playing,"decoded hit audio "+row[3])
				var hit:Dictionary=hits[0].data
				var pos:Vector2=w.Motor.unpack(hit.rt.target)
				var point:Vector3=found.get_meta("depth_point")
				check(Vector2(point.x,point.y).is_equal_approx(pos),"actual impact coordinates "+row[3])
			await capture("special_hit_"+row[3].to_lower()+"_dec14")
			hit_seen=true;break
		check(hit_seen,"real completed visual encounter "+row[3])
	print("VISUAL_ATLAS_REGIONS ",seen_textures)
	check(seen_textures.size()>=2 and seen_textures[0]!=seen_textures[1],"different material atlas cells")
	result()
func find_fx(view,kind:String)->Node2D:
	for item in view.visual_transients:
		if is_instance_valid(item) and item.get_meta("special_receipt","")==kind and not item.is_queued_for_deletion():return item
	return null
