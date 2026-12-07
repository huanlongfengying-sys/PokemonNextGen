extends "res://tools/qa_ecology_tribes.gd"
var save_path:="user://formal_tribe_qa_"+str(Time.get_ticks_usec())+".json"
var game
func start()->void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_path=save_path; game.ecology_clock_enabled=false; game.input_enabled=false
	root.add_child(game)
func stop()->void:
	root.remove_child(game); game.free()
func run()->void:
	if DisplayServer.get_name()=="headless": quit(2); return
	start(); await process_frame
	var w=game.ecology
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.tribes.clear(); w.minute=1800
	var at:=Vector2i(-1,-1)
	for y in range(10,27):
		for x in range(6,25):
			var p:=Vector2i(x,y)
			if w.walkable(p) and w.walkable(p+Vector2i(3,0)) and w.walkable(p+Vector2i(0,3)): at=p; break
		if at.x>=0: break
	var a:=adult(w,at); var b:=adult(w,at+Vector2i(3,0)); var c:=adult(w,at+Vector2i(0,3)); pair(a,b,w); pair(a,c,w); pair(b,c,w)
	bond(b,a,w,100); bond(c,a,w,100); bond(b,c,w,4); bond(c,b,w,4)
	var id:=Tribes.create(w,a,b); check(id!="" and Tribes.admit(w,id,c),"formal world fixture membership")
	if id=="": stop(); quit(1); return
	var g:Dictionary=w.tribes[id]; Tribes.elect(w,g); w.minute+=120; Tribes.elect(w,g)
	check(g.leader==a.uid,"actual election produces leader")
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact() and game.map_id==game.FOREST_ID,"actual original grass entrance")
	var view=game.ecology_view
	view.hud_canvas.hide(); view.sync_actors(false); await process_frame
	# Camera-only QA positioning; never modifies creature or player save.
	var camera:Camera2D=game.get_viewport().get_camera_2d()
	if camera!=null: camera.position_smoothing_enabled=false; camera.global_position=view.feet(at+Vector2i(1,1)); camera.force_update_scroll()
	view.animate_actors(0.1); await RenderingServer.frame_post_draw
	var marker:Node2D=view.actors[a.uid].get_node("TribeLeaderMarker")
	check(marker.is_visible_in_tree() and not view.actors[b.uid].get_node("TribeLeaderMarker").visible and not view.actors[c.uid].get_node("TribeLeaderMarker").visible,"only elected leader has crown, including hidden HUD")
	var im:=root.get_texture().get_image(); var focus:Vector2=root.get_canvas_transform()*marker.global_position
	var rect:=Rect2i(clampi(int(focus.x)-240,0,maxi(0,im.get_width()-480)),clampi(int(focus.y)-130,0,maxi(0,im.get_height()-320)),mini(480,im.get_width()),mini(320,im.get_height()))
	check(im.get_region(rect).save_png(ProjectSettings.globalize_path("res://tribe_014_formal_crown.png"))==OK,"actual GPU leader screenshot")
	view.inspector.show_actor(w,a,"巴大蝶","休息")
	check(view.inspector.meta.text.contains("3/20") and view.inspector.meta.text.contains("首领"),"inspector displays actual membership capacity and role")
	view.inspector.hide()
	var resource:Dictionary={}; var cost:=999
	for r in w.resources.values():
		if r.kind!="flower": continue
		var d:int=w.distance(w.pos(a.cell),w.pos(r.cell))
		if d>=3 and d<cost: resource=r; cost=d
	check(not resource.is_empty() and Tribes.start_mission(w,g,"patrol",resource.id,[a.uid],w.pos(resource.cell)),"formal leader accepts actual resource patrol")
	var sheet:=Image.create_empty(1440,320,false,Image.FORMAT_RGBA8); var captures:=0; var moved:=0
	view.seconds_per_tick=0.25
	for t in range(20):
		var old:Vector2i=w.pos(a.cell)
		w.tick(); view.sync_actors(); moved+=w.distance(old,w.pos(a.cell))
		await create_timer(0.27).timeout
		if captures<3 and (t<2 or a.activity=="observe") and not g.get("mission",{}).is_empty():
			if camera!=null: camera.global_position=view.actors[a.uid].global_position; camera.force_update_scroll()
			await RenderingServer.frame_post_draw
			var shot:=root.get_texture().get_image(); var point:Vector2=root.get_canvas_transform()*marker.global_position
			var crop:=Rect2i(clampi(int(point.x)-240,0,maxi(0,shot.get_width()-480)),clampi(int(point.y)-130,0,maxi(0,shot.get_height()-320)),mini(480,shot.get_width()),mini(320,shot.get_height()))
			sheet.blit_rect(shot.get_region(crop),Rect2i(0,0,480,320),Vector2i(captures*480,0)); captures+=1
		if g.get("mission",{}).is_empty(): break
	print("FORMAL_PATROL moved=",moved," captures=",captures," events=",w.events.filter(func(e):return e.kind.begins_with("tribe_mission")))
	check(moved>0 and w.events.any(func(e):return e.kind=="tribe_mission_finished" and e.data.kind=="patrol"),"formal real patrol moves and finishes")
	check(captures==3 and sheet.save_png(ProjectSettings.globalize_path("res://tribe_014_formal_patrol.png"))==OK,"actual moving and observing duty icon frames")
	check(marker.duty=="" and marker.leader,"completed duty clears icon but retains crown")
	game._commit_autosave(); check(game.save_queue.drain(),"formal single writer persists tribe")
	var first_uid:String=a.uid; var second_uid:String=b.uid; var third_uid:String=c.uid
	stop(); start(); await process_frame
	w=game.ecology; g=w.tribes.get(id,{})
	check(g.get("leader","")==first_uid and g.get("members",{}).size()==3,"formal reloaded same tribe and leader")
	if g.is_empty(): stop(); quit(1); return
	w.die(w.animals[first_uid]); game.ecology_view.sync_actors(false); game.ecology_view.animate_actors(0.1)
	check(g.leader=="" and not game.ecology_view.actors[first_uid].get_node("TribeLeaderMarker").visible,"dead leader loses crown")
	b=w.animals[second_uid]; c=w.animals[third_uid]; bond(b,c,w,70); bond(c,b,w,100)
	Tribes.elect(w,g); w.minute+=120; Tribes.elect(w,g); game.ecology_view.sync_actors(false); game.ecology_view.animate_actors(0.1)
	check(g.leader!="" and g.leader!=first_uid and game.ecology_view.actors[g.leader].get_node("TribeLeaderMarker").visible,"new elected leader receives crown")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(save_path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path+suffix))
	print("FORMAL_TRIBE_QA ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
