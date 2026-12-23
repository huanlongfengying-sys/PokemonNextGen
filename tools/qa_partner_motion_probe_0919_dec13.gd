extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
func run():
	for path in ["partner_natural_navigation_0916_dec13.json","partner_natural_resume_retry_0846_dec13.json"]:
		var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/"+path));var snap:Dictionary=doc.state
		var w:=S.restore_native(snap.regional_world.active,snap.ecology)
		if w==null:print("RESTORE_FAILED ",path);continue
		var uid:String=snap.native_player_uid;var a:Dictionary=w.animals[uid];var at:Vector2i=w.pos(a.cell)
		w.set_meta("native_player_uid",uid);w.set_meta("direct_control_uid",uid);w.player_obstacle=at
		var f:Vector3=w.Motor.point3(w,a)
		print("MOTION_PROBE ",path," ",at," ",f," mobile=",w.Profiles.mobile(a)," nav=",w.Motor.navigation_allowed(w,a)," ground=",w.Motor.ground_actor(a)," cont=",w.continuous_ground_enabled," shape=",w.SpatialMotion.cached_shape(w,a)," duel=",w.duel_of(uid)," busy=",w.biology_pending())
		for d in w.DIRS:
			var q:Vector2i=at+d;var dest:=Vector3(q.x*32,q.y*32,0)
			print("EDGE ",d," surface=",w.Entities.surface_passable(w,a,q)," height=",w.Entities.Heightfield.edge_allowed(w,at,q)," solid=",w.SpatialMotion.solid_clear(w,a,f,dest)," clear=",w.Motor.clear3(w,a,f,dest)," neighbor=",w.resource_at(q)," raw=",w.walkable(q))
			print("POINT ",w.Motor.clear3(w,a,f,f+Vector3(d.x*16,d.y*16,0)))
			if w.Realtime.Command.direct_step(w,uid,d):
				for i in range(120):
					w.advance_realtime(w.Motor.DT)
					if not a.has("rt_walk"):break
				print("PAID_MOTION ",at," -> ",a.cell," energy=",a.energy);break
	quit()
