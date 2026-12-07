extends "res://tools/qa_formal_ecology.gd"
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const UID="wild:caterpie:000025"
func start()->void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_path=path; game.input_enabled=false
	game.ecology_clock_enabled=false; game.ecology_spatial_enabled=true
	root.add_child(game)
func run()->void:
	start(); await process_frame
	var rec:Dictionary=game.get_map_data(2033)
	var road:=route_to(func(p):
		var target:Dictionary=game.edge_target(rec,p,4)
		return not target.is_empty() and target.map==game.ROAD_ID and p.x==0)
	check(follow(road) and game.request_step(4,false) and game.map_id==2076,"actual Pallet to Route 1")
	check(follow(route_to(func(p):return p==game.ROAD_GATE)) and game.interact(),"actual original grass entrance")
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://water_stuck_008.json"))
	var fixture:=Model.new(); fixture.spatial_motion_enabled=true
	if not fixture.restore(raw): check(false,"natural pre-thirst checkpoint restores"); stop(); quit(1); return
	var at:=fixture.pos(fixture.animals[UID].cell)
	var observer:=Vector2i(-1,-1)
	for d in [Vector2i(0,6),Vector2i(5,0),Vector2i(0,-6),Vector2i(4,4),Vector2i(-5,0)]:
		var c:Vector2i=at+d
		if fixture.walkable(c) and fixture.region_id(c)==fixture.region_id(at): observer=c; break
	check(observer.x>=0,"normal-size legal observation position")
	if observer.x<0: stop(); quit(1); return
	check(game.apply_snapshot({"schema":2,"map":fixture.region_id(observer),"cell":fixture.xy(observer),"direction":8,"ecology":raw}),"real main scene loads actual natural checkpoint")
	await process_frame
	var w=game.ecology
	game.world_ui.hide(); game.ecology_view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	var a:Dictionary=w.animals[UID]; var first:int=w.minute
	var before_thirst:float=a.thirst
	var before_water:int=w.totals.water_drunk
	var last_minute:int=w.minute; var max_thirst:float=a.thirst
	var origin:=Space.location(w,a,w.pos(a.cell),int(a.flight_level),Space.airborne(a))
	var previous:Vector2i=w.pos(a.cell)
	var illegal:=0; var overlaps:=0; var landings:=0
	var receipt:Dictionary={}
	var shot:=Image.create_empty(1440,960,false,Image.FORMAT_RGBA8)
	shot.fill(Color("161c20"))
	var photos:=0; var frames:=0
	var started:=Time.get_ticks_msec()
	var bus:int=AudioServer.get_bus_index("Master")
	var cap:=AudioEffectCapture.new(); cap.buffer_length=0.25
	var effect_index:=AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus,cap)
	var peak:=0.0; var drink_peak:=0.0; var drink_sound:=false; var mouth_visible:=false
	var motion_samples:=0; var observed:Dictionary={}
	game.ecology_clock_enabled=true
	while Time.get_ticks_msec()-started<60000:
		await process_frame; frames+=1
		a=w.animals[UID]
		var has_view:bool=game.ecology_view.actors.has(UID)
		var n:Node2D=game.ecology_view.actors[UID] if has_view else null
		if w.minute!=last_minute:
			var current:Vector2i=w.pos(a.cell)
			var dest:=Space.location(w,a,current,int(a.flight_level),Space.airborne(a))
			if dest!=origin:
				var seg:Dictionary=w.space_segments.get(UID,{})
				if seg.is_empty() or seg.from!=origin or seg.to!=dest or w.distance(previous,current)>1: illegal+=1
				if origin.z>0 and dest.z==0: landings+=1
			if Space.collision_count(w,a,dest,true)>0: overlaps+=1
			max_thirst=maxf(max_thirst,float(a.thirst))
			origin=dest; previous=current; last_minute=w.minute
			for e in w.events:
				if e.uid==UID and e.kind=="drink" and int(e.minute)==w.minute and e.data.resource=="water:pond": receipt=e
		if n!=null and n.visible:
			var action:String=n.get_meta("activity","")
			observed[action]=true
			var seg:Dictionary=w.space_segments.get(UID,{})
			if not seg.is_empty() and seg.minute==w.minute:
				var position:=Vector3(n.position.x-16,n.position.y-32,float(n.get_meta("physical_height",0)))
				var vector:Vector3=seg.to-seg.from
				if vector.length_squared()>0:
					var t:float=clampf((position-seg.from).dot(vector)/vector.length_squared(),0,1)
					if position.distance_to(Vector3(seg.from).lerp(seg.to,t))>1.0: illegal+=1
					if t>0.05 and t<0.95: motion_samples+=1
			if not receipt.is_empty():
				mouth_visible=mouth_visible or n.get_node("MouthContact").visible
				drink_sound=drink_sound or (n.get_node("ActionSound").playing and n.get_meta("sound_action","")=="drink")
		var samples:=cap.get_buffer(cap.get_frames_available())
		for sample in samples:
			var level:=maxf(absf(sample.x),absf(sample.y))
			peak=maxf(peak,level)
			if not receipt.is_empty() and drink_sound: drink_peak=maxf(drink_peak,level)
		if DisplayServer.get_name()!="headless" and has_view and photos<9:
			if (photos==0 or (photos<6 and int(w.minute-first)>=photos*20) or (photos>=6 and not receipt.is_empty())) and frames%4==0:
				await RenderingServer.frame_post_draw
				var im:=root.get_texture().get_image()
				var s:Sprite2D=n.get_node("Sprite")
				var screen:Vector2=root.get_canvas_transform()*s.global_position
				var crop:=Rect2i(clampi(int(screen.x)-240,0,im.get_width()-480),clampi(int(screen.y)-160,0,im.get_height()-320),480,320)
				shot.blit_rect(im.get_region(crop),Rect2i(0,0,480,320),Vector2i(photos%3*480,photos/3*320)); photos+=1
		if not receipt.is_empty():
			game.ecology_clock_enabled=false
			if mouth_visible and drink_sound and drink_peak>0.00001 and (photos>=9 or DisplayServer.get_name()=="headless"): break
			if Time.get_ticks_msec()-started>58000: break
	AudioServer.remove_bus_effect(bus,effect_index)
	game.ecology_clock_enabled=false
	check(not receipt.is_empty() and a.thirst<before_thirst and w.totals.water_drunk>before_water,"real resource consumption in main world")
	check(max_thirst<95 and a.alive,"urgent actor avoids severe thirst")
	check(illegal==0 and overlaps==0 and motion_samples>0 and landings>0,"actual continuous legal descent and landing")
	check(observed.has("fly") and observed.has("land") and observed.has("drink") and mouth_visible,"visible formal flight, landing and mouth-water contact")
	check(drink_sound and drink_peak>0.00001,"actual drinking sound and nonzero mixed output")
	if DisplayServer.get_name()!="headless": check(photos==9 and shot.save_png(ProjectSettings.globalize_path("res://formal_water_009.png"))==OK,"normal-scale unlabeled time-sampled sequence")
	check(game.save_queue.drain(),"unified QA save committed")
	var saved:Dictionary=game.snapshot(); stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(saved),"same UID, resource, thirst and state restored")
	print("FORMAL_WATER elapsed=",w.minute-first," max_thirst=",max_thirst," illegal=",illegal," overlaps=",overlaps," intermediate_frames=",motion_samples," audio_peak=",peak," drink_peak=",drink_peak," actions=",observed.keys())
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_WATER_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
