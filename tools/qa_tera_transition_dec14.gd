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
	a.tera_type="ELECTRIC"
	var bag=w.Trainer.bag(w,owner)
	bag.add("TERAORB");w.trainers[owner].bag=bag.snapshot()
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native combat")
	var sid:String=w.duel_of(uid)
	if not w.duels.has(sid):result();return
	g.ecology_view.sync_actors()
	await process_frame
	var node:Node2D=g.ecology_view.actors.get(uid)
	check(node!=null,"native actor view")
	if node==null:result();return
	var anim=g.ecology_view.animator
	anim.visual_world=w
	anim.update(node,a,0.016,1.0,true)
	var hp:int=a.hp
	check(g.trainer_battle_action("tera","","","always",uid).ok,"paid native Tera")
	anim.update(node,a,0.20,1.0,true)
	var mat:ShaderMaterial=node.get_node("Sprite").material
	var strength:float=mat.get_shader_parameter("tera_strength")
	check(strength>0.0 and strength<0.78,"continuous crystallization")
	var fx:Sprite2D=node.get_node_or_null("TeraTransition")
	check(fx!=null and fx.visible and fx.texture!=null,"imported crystal atlas on actual actor")
	check(node.get_node("ActionSound").stream!=null and node.get_node("ActionSound").playing,"activation audio playing")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://qa_reports/tera_transition_mid_dec14.png")==OK,"GPU formation frame")
	for i in range(3):
		check(g.orbit_set_pose(float(i)*PI*2.0/3.0,0.78),"orbit angle "+str(i))
		g.ecology_view.sync_actors()
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://qa_reports/tera_transition_angle_"+str(i)+"_dec14.png")==OK,"GPU angle "+str(i))
		node=g.ecology_view.actors.get(uid)
		if node!=null:anim.update(node,a,0.25,1.0,true)
	check(node!=null,"actor persists during orbit")
	if node==null:result();return
	mat=node.get_node("Sprite").material
	anim.update(node,a,0.7,1.0,true)
	check(is_equal_approx(float(mat.get_shader_parameter("tera_strength")),0.78),"settled crystal material")
	check(a.hp==hp and Special.state(w,a).get("type")=="ELECTRIC","visual frames do not mutate simulation")
	w.Combat.finish(w,sid,"interrupted")
	anim.update(node,a,0.20,1.0,true)
	strength=mat.get_shader_parameter("tera_strength")
	check(strength>0.0 and strength<0.78,"continuous dissolution")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://qa_reports/tera_transition_end_dec14.png")==OK,"GPU dissolution frame")
	anim.update(node,a,0.7,1.0,true)
	check(float(mat.get_shader_parameter("tera_strength"))==0.0 and not node.get_node("TeraTransition").visible,"visual state fully removed")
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
