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
	for row in [["BLASTOISE","BLASTOISE_1","BLASTOISINITE","WATERPULSE"],["ALAKAZAM","ALAKAZAM_1","ALAKAZITE","PSYCHIC"]]:
		if not OS.get_cmdline_user_args().is_empty() and row[0] not in OS.get_cmdline_user_args():continue
		if not g.apply_snapshot(baseline):check(false,"baseline");break
		w=g.ecology
		var pair:=actors(w,cells,row[0],owner,"CHANSEY")
		check(pair.size()==2,"native actors "+row[0])
		if pair.size()!=2:continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid]
		var unit=w.individual.unit(a)
		if not a.moves.any(func(x):return x.id==row[3]):
			unit.learn_move(row[3],0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
		var bag=w.Trainer.bag(w,owner);bag.add("MEGARINGS");bag.add(row[2]);w.trainers[owner].bag=bag.snapshot()
		check(w.Trainer.use_party_item(w,owner,uid,row[2],"held").ok,"real equipped stone")
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native encounter")
		var sid:String=w.duel_of(uid)
		if not w.duels.has(sid):continue
		w.Realtime.Command.bind_direct(w,foe)
		var view=g.ecology_view;view.sync_actors();await process_frame
		var node:Node2D=view.actors.get(uid)
		check(is_instance_valid(node),"real view")
		if not is_instance_valid(node):continue
		var anim=view.animator;anim.visual_world=w
		anim.update(node,a,0.016,1.0,true)
		var sprite:Sprite2D=node.get_node("Sprite")
		var original:Texture2D=sprite.texture
		var before_hp:int=a.hp
		var start:Dictionary=g.trainer_battle_action("mega","","","always",uid)
		check(start.ok,"actual player Mega activation "+row[0])
		if not start.ok:print(start);continue
		anim.update(node,a,0.18,1.0,true)
		var form:Texture2D=sprite.texture
		check(a.get("special_form_id","")==row[1] and form!=original,"native special form asset")
		var prior:Sprite2D=node.get_node_or_null("BattleFormPrevious")
		var flare:Sprite2D=node.get_node_or_null("BattleFormFlare")
		check(prior!=null and prior.visible and prior.texture==original and sprite.modulate.a>0 and sprite.modulate.a<1.0,"continuous real sprite crossfade")
		check(flare!=null and flare.visible and flare.texture!=null,"original donor ring and flare")
		check(node.get_node("ImpactSound").stream!=null and node.get_node("ImpactSound").playing,"actual transition sound")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://qa_reports/mega_transition_"+row[0]+"_0754_dec14.png")==OK,"Vulkan actual transition frame")
		for i in range(2):
			check(g.orbit_set_pose(float(i)*1.4,0.78),"real orbit "+str(i))
			view.sync_actors();await process_frame
			node=view.actors.get(uid)
			if is_instance_valid(node):anim.update(node,a,0.17,1.0,true)
		if not is_instance_valid(node):check(false,"visible through orbit");continue
		anim.update(node,a,0.65,1.0,true)
		sprite=node.get_node("Sprite")
		check(sprite.texture==form and sprite.modulate.a==1.0 and not node.get_node("BattleFormPrevious").visible and not node.get_node("BattleFormFlare").visible,"settled form and cleaned transient")
		check(a.hp==before_hp and a.get("special_form_id")==row[1],"presentation does not change actor")
		check(g.trainer_battle_action("move",row[3],foe,"always",uid).ok,"native player attack")
		var receipt:Dictionary={}
		for tick in range(650):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.kind=="battle_action" and e.uid==uid and e.data.get("session")==sid and e.data.get("move")==row[3] and int(e.data.get("damage",0))>0:receipt=e.data;break
			if not receipt.is_empty():break
		check(not receipt.is_empty(),"real damage after new visual")
		w.Realtime.Command.bind_direct(w,"")
		if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
		w.advance_realtime(w.Motor.DT)
		if not is_instance_valid(node):node=view.actors.get(uid)
		if is_instance_valid(node):
			anim.update(node,a,0.18,1.0,true)
			check(node.get_node("BattleFormPrevious").visible and node.get_node("BattleFormPrevious").texture==form and not a.has("special_form_id"),"real form reversal crossfade")
			anim.update(node,a,0.7,1.0,true)
			check(node.get_node("Sprite").texture==original and not node.get_node("BattleFormPrevious").visible,"native body art restored")
		check(g.apply_snapshot(g.snapshot()),"native saved completed battle")
	result()
