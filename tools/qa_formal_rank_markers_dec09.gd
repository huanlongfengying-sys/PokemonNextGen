extends SceneTree
const T=preload("res://runtime/ecology/ecology_tribes.gd")
const A=T.Strategy
var checks:=0;var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("RANK ","PASS " if ok else "FAIL ",label)
func spawn(w,sp:String,p:Vector2i)->Dictionary:
	var uid:String=w.spawn(sp,p,"MALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	a.age=4320;a.stage_age=4320;a.hunger=0.0;a.thirst=0.0;a.energy=98.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest"
	return a
func role(view,a:Dictionary)->Node2D:return view.actors[a.uid].get_node("TribeLeaderMarker")
func finish(game):
	root.remove_child(game);game.free()
	print("RANK_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
func refresh(view):
	view.sync_actors(false);view.animate_actors(0.01);await process_frame;await RenderingServer.frame_post_draw
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var view=game.ecology_view
	if w==null or view==null:quit(2);return
	var at:Vector2i=game.cell
	var sites:Array=[]
	for radius in range(3,10):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				var q:Vector2i=at+Vector2i(x,y)
				if not w.walkable(q) or not view.in_actor_view({"cell":w.xy(q)},96.0) or sites.any(func(p):return w.distance(p,q)<2):continue
				if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<2):continue
				sites.append(q)
				if sites.size()>=5:break
			if sites.size()>=5:break
		if sites.size()>=5:break
	if sites.size()<5:ck(false,"five legal visible cells");finish(game);return
	var a:=spawn(w,"PIKACHU",sites[0]);var b:=spawn(w,"PIKACHU",sites[1])
	var alpha:=spawn(w,"RATICATE",sites[2]);var rival:=spawn(w,"RATTATA",sites[3]);var plain:=spawn(w,"RATTATA",sites[4])
	if [a,b,alpha,rival,plain].any(func(q):return q.is_empty()):ck(false,"five real spawned actors");finish(game);return
	w.minute=1440
	for pair in [[a,b],[b,a]]:
		pair[0].relationships[pair[1].uid]={"affinity":95,"trust":95,"contact_minutes":300,"last_contact":w.minute}
	var gid:=T.create(w,a,b)
	if gid=="":ck(false,"real tribe");finish(game);return
	var g:Dictionary=w.tribes[gid];T.elect(w,g);w.minute+=120;T.elect(w,g)
	if g.leader=="":ck(false,"elected leader");finish(game);return
	var lead:Dictionary=w.animals[g.leader];var member:Dictionary=b if lead.uid==a.uid else a
	# Controlled presentation fixture: two historical contest receipts,
	# separate from natural contest QA. No production rank flag is assigned.
	var q:Vector2i=w.pos(alpha.cell)
	var q2:=q+Vector2i(6,0) if w.inside(q+Vector2i(6,0)) else q-Vector2i(6,0)
	A.record(w,alpha,rival,{"kind":"territory","center":w.xy(q)})
	w.minute+=1440
	A.record(w,alpha,plain,{"kind":"territory","center":w.xy(q2)})
	w.individual.update_level(plain,60)
	var camera:Camera2D=game.get_viewport().get_camera_2d()
	if camera!=null:
		camera.position_smoothing_enabled=false;camera.global_position=view.feet(at);camera.force_update_scroll()
	await refresh(view)
	if not [lead,member,alpha,plain].all(func(q):return view.actors.has(q.uid)):ck(false,"formal actors visible");finish(game);return
	ck(role(view,lead).visible and role(view,lead).leader and not role(view,lead).alpha,"elected leader silver only")
	ck(role(view,alpha).visible and role(view,alpha).alpha and not role(view,alpha).leader,"level 20 independent alpha gold only")
	ck(not role(view,plain).visible and plain.level==60,"high level ordinary has no crown")
	ck(not role(view,member).visible,"ordinary tribe member has no crown")
	view.selected=alpha.uid;await refresh(view)
	ck(is_instance_valid(view.influence_overlay) and view.influence_overlay.cells.size()==2,"selected alpha shows two evidenced sectors")
	var img:=root.get_texture().get_image()
	ck(img.save_png("res://qa_reports/rank_markers_surface_dec09.png")==OK,"actual GPU screenshot")
	view.selected="";await refresh(view)
	ck(view.influence_overlay.cells.is_empty(),"deselect clears overlay")
	var p:Vector2i=w.pos(lead.cell);var p2:=p+Vector2i(6,0) if w.inside(p+Vector2i(6,0)) else p-Vector2i(6,0)
	A.record(w,lead,rival,{"kind":"territory","center":w.xy(p)});w.minute+=1440
	A.record(w,lead,plain,{"kind":"territory","center":w.xy(p2)})
	await refresh(view)
	ck(role(view,lead).alpha and role(view,lead).leader,"dual role both crown flags")
	ck(root.get_texture().get_image().save_png("res://qa_reports/rank_markers_dual_dec09.png")==OK,"actual GPU dual screenshot")
	w.minute+=4320;await refresh(view)
	ck(not role(view,lead).alpha and role(view,lead).leader and not role(view,alpha).visible,"expired alpha loses gold, leader keeps silver")
	var node:Node2D=view.actors[lead.uid];view.animator.reset(node,plain)
	ck(not node.get_node("TribeLeaderMarker").visible and not node.get_node("TribeLeaderMarker").leader and not node.get_node("TribeLeaderMarker").alpha,"pooled role cleared")
	# Cave fixture uses existing real floor geometry and the real cave view.
	# Controlled placements and history are only for the visual acceptance.
	var c:Dictionary={}
	for row in w.caves.values():
		if row.kind=="mountain" and not row.portals.is_empty():c=row;break
	if c.is_empty():ck(false,"existing mountain cave");finish(game);return
	var portal:Dictionary=c.portals[0];var mouth:Vector2i=w.pos(portal.inside)
	var spots:Array=[]
	for actor in [alpha,rival,plain]:
		var choices:Array=[]
		for k in c.tiles:
			var q3:Vector2i=w.Caves.point(k)
			if w.distance(q3,mouth)<2 or w.distance(q3,mouth)>8 or spots.any(func(t):return w.distance(q3,t)<2):continue
			if w.Caves.floor_clear(c,actor,Vector2(q3)*32.0) and not w.Caves.occupied(w,c.id,q3,actor.uid):choices.append(q3)
		choices.sort_custom(func(x,y):return w.distance(x,mouth)<w.distance(y,mouth))
		if choices.is_empty():break
		spots.append(choices[0])
	if spots.size()!=3:ck(false,"three legal cave bodies");finish(game);return
	for i in range(3):
		var actor:Dictionary=[alpha,rival,plain][i]
		actor.cell=portal.surface.duplicate();actor.erase("rt_position");actor.underground={"cave":c.id,"cell":w.xy(spots[i]),"entry":0,"since":w.minute,"intent":"shelter"}
	var first:Vector2i=spots[0];var second:=first
	var first_sector:=Vector2i(floori(first.x/6.0),floori(first.y/6.0))
	for k in c.tiles:
		var q3:Vector2i=w.Caves.point(k)
		if w.distance(q3,first)<=18 and Vector2i(floori(q3.x/6.0),floori(q3.y/6.0))!=first_sector:
			second=q3;break
	if second==first:ck(false,"two cave evidence sectors");finish(game);return
	ck(not A.influence(w,alpha).active,"surface history never transfers to cave")
	A.record(w,alpha,rival,{"kind":"territory","center":w.xy(first)});w.minute+=1440
	A.record(w,alpha,plain,{"kind":"territory","center":w.xy(second)})
	ck(game.enter_mountain(mouth,8,w.Caves.cave_map(c.id)),"real mountain scene entry")
	var cv=game.cave_view
	if cv==null:finish(game);return
	cv.selected=alpha.uid;cv.sync(0.01);await process_frame;await RenderingServer.frame_post_draw
	ck(cv.actors.has(alpha.uid) and role(cv,alpha).visible and role(cv,alpha).alpha,"cave alpha uses same gold crown")
	ck(is_instance_valid(cv.influence_overlay) and cv.influence_overlay.cells.size()>1,"cave influence is clipped to actual floor")
	ck(root.get_texture().get_image().save_png("res://qa_reports/rank_markers_cave_dec09.png")==OK,"actual GPU cave screenshot")
	cv.selected="";cv.sync(0.01)
	ck(cv.influence_overlay.cells.is_empty(),"cave deselect clears overlay")
	finish(game)
