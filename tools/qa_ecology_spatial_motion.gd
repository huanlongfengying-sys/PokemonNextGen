extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func fixture()->Model:
	var w:=Model.new(); w.setup(); w.spatial_motion_enabled=true
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear()
	return w
func contacts(w:Model)->int:
	var ids:=w.animals.keys(); var n:=0
	for i in range(ids.size()):
		var a:Dictionary=w.animals[ids[i]]
		for j in range(i):
			var b:Dictionary=w.animals[ids[j]]
			if Space.overlaps(a,Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a)),b,Space.location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),Space.airborne(b))): n+=1
	return n
func round_trip(w:Model,ids:Array,goals:Dictionary,max_ticks:int)->Dictionary:
	var arrived:=0; var overlaps:=0; var illegal:=0
	for i in range(max_ticks):
		arrived=0
		for uid in ids:
			var a:Dictionary=w.animals[uid]; var old:=w.pos(a.cell)
			if w.approach(a,{"id":"","goal":goals[uid]},"fly"): arrived+=1
			if w.distance(old,w.pos(a.cell))>1: illegal+=1
		w.minute+=5
		overlaps=maxi(overlaps,contacts(w))
		if arrived==ids.size(): break
	return {"arrived":arrived,"overlaps":overlaps,"illegal":illegal}
func run()->void:
	var w:=fixture()
	var source:=Model.new();source.setup()
	var cases:=0;var errors:=0
	for original in source.animals.values():
		for mode in range(7):
			var b:Dictionary=original.duplicate(true)
			if mode!=0:
				b.attached="";b.erase("rt_space");b.erase("rt_air");b.erase("rt_position")
				b.space_airborne=mode==5
			if mode in [2,4,5,6]:b.rt_position=[12.5,43.875]
			if mode==3:b.rt_space={"point":[2.125,3.5,24.25]}
			if mode==4:b.rt_air=[12.0,13.0,14.0]
			if mode==6:b.alive=false;b.corpse_height=13.25
			var expected:=Space.location(source,b,source.pos(b.cell),int(b.get("flight_level",0)),Space.airborne(b))
			if expected!=Space.current_point(source,b):errors+=1
			cases+=1
	check(cases>0 and errors==0,"current position matches full projection across %d samples"%cases)
	var ids:Array=[]; var goals:Dictionary={}
	for y in [40,43]:
		for x in [9,13,17]:
			var uid:=w.spawn("BUTTERFREE",Vector2i(x,y),"FEMALE")
			ids.append(uid); goals[uid]=Vector2i(26-x,y)
			w.animals[uid].activity="rest"
	check(contacts(w)==0,"six grounded physical footprints initially separate")
	# Actual opposed movement to empty destination rows, not endpoint teleport.
	for uid in ids: goals[uid]=w.pos(w.animals[uid].cell)+Vector2i(0,-5)
	var result:=round_trip(w,ids,goals,30)
	check(result.arrived==6 and result.overlaps==0 and result.illegal==0,"six actual takeoff, motion and landing without volume overlap")
	var crossing:=fixture(); var pair:Array=[]; var exchange:Dictionary={}
	var left:=Vector2i(10,42); var right:=Vector2i(22,42)
	for p in [left,right]:
		var uid:=crossing.spawn("BUTTERFREE",p,"FEMALE")
		pair.append(uid); crossing.animals[uid].activity="rest"
		exchange[uid]=right if p==left else left
	var cross:=round_trip(crossing,pair,exchange,90)
	print("OPPOSED_FLIGHT ",JSON.stringify(cross))
	check(cross.arrived==2 and cross.overlaps==0 and cross.illegal==0,"opposed flyers exchange destinations without intersecting")
	var a:Dictionary=w.animals[ids[0]]; var old:=w.pos(a.cell)
	var target:=old+Vector2i.RIGHT
	w.player_obstacle=target
	check(not Space.landing_clear(w,a,target),"player landing reservation not ignored")
	w.player_obstacle=Vector2i(-1,-1)
	var before:=contacts(w)
	var clone:=Model.new(); clone.spatial_motion_enabled=true
	check(clone.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) and contacts(clone)==before,"physical flight data reload")
	# Stable branch occupancy: leaving slot zero cannot teleport slot one.
	var tree:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree" and w.available_cells(r,false).size()>=2: tree=r; break
	var b:=fixture(); var r:Dictionary=b.resources[tree.id]; var slots:=b.available_cells(r,false)
	var i:=b.spawn("CATERPIE",slots[0],"FEMALE"); var j:=b.spawn("CATERPIE",slots[1],"MALE")
	b.attach(b.animals[i],r.id); b.attach(b.animals[j],r.id); var fixed:=b.branch_slot(b.animals[j])
	b.detach(b.animals[i])
	check(b.branch_slot(b.animals[j])==fixed,"branch occupancy stable after departure")
	# 48 legal starts in the same actual map. Explicit fixture above normal
	# natural population cap, not a claim of new births or capacity balance.
	var dense:=fixture(); var di:Array=[]; var dest:Dictionary={}
	for y in range(33,48,2):
		for x in range(2,62,3):
			if di.size()>=48: break
			var p:=Vector2i(x,y)
			if not dense.walkable(p): continue
			var uid:=dense.spawn("BUTTERFREE",p,"FEMALE"); di.append(uid)
			dense.animals[uid].activity="rest"; dest[uid]=p+Vector2i(0,-1)
		if di.size()>=48: break
	check(di.size()==48 and contacts(dense)==0,"48 actors with distinct real volume")
	var start:=Time.get_ticks_msec(); var density:=round_trip(dense,di,dest,30)
	print("SPATIAL_DENSITY ",JSON.stringify(density)," wall_ms=",Time.get_ticks_msec()-start," waits=",dense.totals.get("space_waits",0))
	check(density.overlaps==0 and density.illegal==0,"48 actor movement does not introduce collisions or jumps")
	check(density.arrived==48,"48 actors complete actual destination landing")
	if DisplayServer.get_name()!="headless":
		var view=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); view.world=dense; view.save_enabled=false; view.simulation_enabled=false
		root.add_child(view); await process_frame; view.hud_canvas.hide(); view.player.hide(); view.player.position=view.feet(Vector2i(17,35))
		view.sync_actors(false); await create_timer(0.5).timeout
		var capture:=Image.create_empty(960,640,false,Image.FORMAT_RGBA8)
		for k in range(4):
			for uid in di:
				var p:Vector2i=dense.pos(dense.animals[uid].cell); var goal:=p+Vector2i(1 if k%2==0 else -1,0)
				dense.approach(dense.animals[uid],{"id":"","goal":goal},"fly")
			view.sync_actors(); await create_timer(0.4).timeout; await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image(); im.resize(480,320,Image.INTERPOLATE_NEAREST)
			capture.blit_rect(im,Rect2i(0,0,480,320),Vector2i(k%2*480,k/2*320))
		check(capture.save_png(ProjectSettings.globalize_path("res://spatial_005_density.png"))==OK,"actual dense GPU time samples")
	print("SPATIAL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
