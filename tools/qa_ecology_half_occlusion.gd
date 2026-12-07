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
func actor(species:String)->Dictionary:
	return {"species_id":species,"is_egg":false}
func entry(a:Dictionary,p:Vector3,q:Vector3)->Array:
	return [q,p,q,Vector3.ZERO,Space.projection_body(a),p!=q]
func run()->void:
	var a:=actor("BUTTERFREE"); var b:=actor("BUTTERFREE")
	var p:=Vector3(320,320,88)
	var right:=p+Vector3(32,80,52); var left:=p+Vector3(-32,-80,-52)
	var aa:=Space.projection_body(a); var bb:=Space.projection_body(b)
	check(Space.projection_area(aa,p,bb,right)>0 and not Space.projected_overlap(a,p,b,right),"positive projected contact within half-body planning budget allowed")
	check(not Space.overlaps(a,p,b,right),"legal partial cover is not physical penetration")
	check(Space.projection_permits(a,p,p,[entry(b,right,right)]),"single allowed neighbour accepted")
	check(not Space.projection_permits(a,p,p,[entry(b,left,left),entry(b,right,right)]),"two individually legal covers cannot cumulatively hide over half")
	check(not Space.projection_permits(b,right,right,[entry(a,p,p),entry(b,left,left)]),"new mover may not overload an already partially covered neighbour")
	var full:=p+Vector3(0,52,52)
	check(not Space.overlaps(a,p,b,full) and Space.projected_overlap(a,p,b,full),"full silhouette cover forbidden even at separate altitude")
	check(not Space.projection_permits(a,p,p,[entry(b,full,full)]),"full cover rejected")
	var f:=p+Vector3(-96,52,52); var t:=p+Vector3(96,52,52)
	check(not Space.projected_overlap(a,p,b,f) and not Space.projected_overlap(a,p,b,t) and not Space.projection_permits(a,p,p,[entry(b,f,t)]),"clear endpoints cannot hide a full-cover swept crossing")
	var worm:=actor("CATERPIE"); var mixed:=p+Vector3(0,52,52)
	check(Space.projected_overlap(worm,p,b,mixed),"small body cannot disappear underneath large wings")
	check(Space.projection_permits(a,p,p+Vector3(-96,0,0),[entry(b,full,full)]),"legacy excessive cover may recover by separating")
	# Actual model occupancy/permits integration, not only isolated math.
	var w:=Model.new(); w.setup(); w.spatial_motion_enabled=true
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear()
	var u:=w.spawn("BUTTERFREE",Vector2i(10,10),"FEMALE")
	var v:=w.spawn("BUTTERFREE",Vector2i(11,14),"MALE")
	var wa:Dictionary=w.animals[u]; var wb:Dictionary=w.animals[v]
	wa.space_airborne=true; wa.flight_level=0
	wb.space_airborne=true; wb.flight_level=3
	var wp:=Space.location(w,wa,w.pos(wa.cell),0,true)
	var wq:=Space.location(w,wb,w.pos(wb.cell),3,true)
	check(Space.projection_area(Space.projection_body(wa),wp,Space.projection_body(wb),wq)>0 and Space.collision_count(w,wa,wp,true)==0,"actual registry accepts partial cover")
	check(not Space.permits(w,wa,wp,wq),"actual registry still rejects physical body intersection")
	if DisplayServer.get_name()!="headless":
		# Actual shared renderer on a controlled pair at legal 3D coordinates.
		# No completed gameplay, resource or relationship is fabricated.
		wa.activity="fly"; wb.activity="fly"
		var view=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
		view.world=w; view.save_enabled=false; view.simulation_enabled=false
		root.add_child(view); await process_frame
		view.hud_canvas.hide(); view.player.hide(); view.player.position=view.feet(Vector2i(10,10))
		view.sync_actors(false)
		var audit=preload("res://tools/qa_ecology_render_occlusion.gd").new()
		var positive:=0; var worst:=0.0; var violations:=0
		var sheet:=Image.create_empty(1440,640,false,Image.FORMAT_RGBA8)
		for k in range(24):
			await create_timer(0.08).timeout
			var sprites:Array=[view.actors[u].get_node("Sprite"),view.actors[v].get_node("Sprite")]
			var result:Dictionary=audit.audit(sprites)
			if result.pairs>0: positive+=1
			worst=maxf(worst,float(result.worst)); violations=maxi(violations,int(result.violations))
			if k%4==0:
				await RenderingServer.frame_post_draw
				var im:=root.get_texture().get_image(); im.resize(480,320,Image.INTERPOLATE_NEAREST)
				sheet.blit_rect(im,Rect2i(0,0,480,320),Vector2i((k/4)%3*480,(k/4)/3*320))
		print("REAL_ALPHA_PAIR samples=24 positive=",positive," max_ratio=",worst," violations=",violations)
		check(positive>0 and violations==0,"actual animated opaque silhouettes overlap partially and remain individually visible")
		check(sheet.save_png(ProjectSettings.globalize_path("res://half_occlusion_011_actual.png"))==OK,"unlabeled actual shared-renderer frame sequence")
	print("HALF_OCCLUSION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
