extends "res://tools/qa_formal_buildings_dec09.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720
	g.input_enabled=true
	var p:=site(g)
	check(p.x>=0 and stand(g,p+Vector2i.DOWN),"legal native building site")
	if p.x<0:result();return
	var bag=T.bag(w,T.PLAYER);bag.add("ECO_BUILD_FLOOR",2);w.trainers[T.PLAYER].bag=bag.snapshot()
	var first:=place(g,"ECO_BUILD_FLOOR",p,p+Vector2i.DOWN);var second:=place(g,"ECO_BUILD_FLOOR",p+Vector2i.RIGHT,p+Vector2i.RIGHT+Vector2i.DOWN)
	check(first and second,"two actual paid floor pieces")
	g.input_enabled=true;g.orbit_capture(true);g.orbit_set_pose(0.71,0.76)
	var v=g.ecology_view;v.sync_actors(false)
	var r:Dictionary=B.layer_at(w,p,1);var q:Dictionary=B.layer_at(w,p+Vector2i.RIGHT,1)
	check(not r.is_empty() and not q.is_empty() and v.plants.has(r.id) and v.plants.has(q.id),"both floor pieces visible in production scene")
	if r.is_empty() or q.is_empty() or not v.plants.has(r.id) or not v.plants.has(q.id):result();return
	await process_frame;await process_frame
	var s:Sprite2D=v.plants[r.id];var t:Sprite2D=v.plants[q.id];var before:Dictionary=w.snapshot()
	for i in range(4):
		g.orbit_set_pose(float(i)*1.27+0.13,0.76);await process_frame
		var right:=s.to_global(Vector2(s.texture.get_width()*0.5,0));var left:=t.to_global(Vector2(-t.texture.get_width()*0.5,0))
		check(right.distance_to(left)<0.001,"rotated floor shared edge "+str(i))
	var after:Dictionary=w.snapshot()
	if before!=after:print("ORBIT_SNAPSHOT_DIFF ",before.keys().filter(func(k):return before[k]!=after.get(k)))
	check(after==before,"floor rendering changes no resources or stock")
	await capture("mouse_orbit_buildings_dec10")
	var target:Dictionary={};var launch:=Vector2i(-1,-1);var player:Dictionary=g.player_native_actor()
	for a in w.animals.values():
		if a.uid==player.uid or not T.quiet(w,a) or a.hp<=0 or a.has("underground"):continue
		var at:Vector2i=w.pos(a.cell)
		for d in w.DIRS:
			var z:Vector2i=at+d*3
			if not w.inside(z) or not w.walkable(z) or w.region_id(z)!=w.region_id(at) or w.resource_at(z)!="" or not w.SpatialMotion.player_clear(w,z,z):continue
			if T.capture_reason(w,T.PLAYER,z,a)!="" or H.height(w,z)!=H.height(w,at):continue
			target=a;launch=z;break
		if not target.is_empty():break
	check(not target.is_empty() and stand(g,launch),"actual legal capture target and native thrower")
	if target.is_empty():result();return
	await process_frame;g.ecology_view.sync_actors(false)
	var old:int=T.bag(w,T.PLAYER).quantity("POKEBALL")
	var reply:Dictionary=g.trainer_action("throw",target.uid)
	check(reply.get("pending",false) and g.trainer_ball_flight!=null,"actual rotated-view throw")
	if g.trainer_ball_flight==null:result();return
	var f=g.trainer_ball_flight;var flight:=false;var open:=false;var shake:=false;var aligned:=true
	for i in range(340):
		if g.trainer_ball_flight==null:break
		g.orbit_set_pose(float(i)*0.031+0.28,0.78);g.tick_trainer_ball(0.016)
		if f.finished:break
		if f.phase=="flight":
			flight=true;aligned=aligned and f.sprite.position.distance_to(H.project(w,H.relative(w,T.ball_point(f.token,f.point))))<0.01
		elif f.phase=="open":
			open=true;aligned=aligned and f.sprite.position.distance_to(H.project(w,H.relative(w,f.impact_point)))<0.01
			if is_instance_valid(f.ray):aligned=aligned and f.ray.position.distance_to((Vector2(f.echo_body.position)+f.sprite.position)*0.5)<0.01
		elif f.phase=="shake":
			shake=true;aligned=aligned and f.sprite.position.distance_to(f.ground)<0.01
		if i==30:await capture("mouse_orbit_ball_dec10")
	check(flight and open and shake and aligned,"paid flight, capture ray and ball shaking follow moving camera")
	check(g.trainer_ball_flight==null and T.bag(w,T.PLAYER).quantity("POKEBALL")==old-1 and w.events.filter(func(e):return e.kind=="trainer_ball_thrown" and e.uid==target.uid).size()==1,"one native settlement and no duplicate ball charge")
	print("ORBIT_VISUAL_RESULT ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
