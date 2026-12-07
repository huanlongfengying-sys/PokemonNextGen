extends SceneTree
## Technical native gate for the shipped formal presentation owner. It does
## not claim independent no-text visual or audio acceptance.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Primitives=preload("res://runtime/ecology/ecology_pose_primitives.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Readable=preload("res://runtime/presentation/ecology_readable_animator.gd")
const RETIRED=["ARTICUNO","ZAPDOS","MOLTRES","MEWTWO","MEW"]
var failures:Array[String]=[]
var checks:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures.append(label)
		push_error("FAIL "+label)

func finish(game:Node=null)->void:
	if game!=null:
		root.remove_child(game)
		game.free()
	print("KANTO_UNIVERSAL_ANIMATION_LIVE checks=",checks," failures=",failures.size())
	if failures.is_empty(): print("KANTO_UNIVERSAL_ANIMATION_LIVE_OK")
	quit(0 if failures.is_empty() else 1)

func camera_site(w,at:Vector2i)->Vector2i:
	# Keep the player out of the subject's silhouette in ordinary-zoom captures.
	for radius in [5,6,7,8,9,10,11,12,4,3,2,1]:
		for y in range(at.y-radius,at.y+radius+1):
			for x in range(at.x-radius,at.x+radius+1):
				if maxi(absi(x-at.x),absi(y-at.y))!=radius: continue
				var p:=Vector2i(x,y)
				if w.region_id(p)==w.region_id(at) and w.walkable(p) and w.SpatialMotion.player_clear(w,p,p): return p
	return Vector2i(-1,-1)

func run()->void:
	var main:=str(ProjectSettings.get_setting("application/run/main_scene"))
	check(main=="res://runtime/formal_ecology.tscn","formal scene remains the default entry")
	if main!="res://runtime/formal_ecology.tscn": finish(); return
	var game=load(main).instantiate()
	game.autosave_enabled=false
	game.ecology_clock_enabled=false
	game.input_enabled=false
	root.add_child(game)
	await process_frame
	if game.ecology==null or not game.ecology.initialized or game.ecology_view==null:
		check(false,"formal world and presentation scene initialize")
		finish(game); return
	var w=game.ecology
	var view=game.ecology_view
	check(w.map_width==384 and w.map_height==288 and preload("res://tools/qa_formal_founder_policy.gd").valid(w),"v3 map and current founders preserved")
	check(view.animator.get_script()==Readable,"formal scene uses the shared readable animator")
	var manifest:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_asset_manifest.json"))
	if not manifest is Dictionary or not manifest.get("species",{}) is Dictionary:
		check(false,"local source and license manifest exists")
		finish(game); return
	check(manifest.get("license_status","")!="","local redistribution status is explicit")
	var bodies:Dictionary={}
	var active:=0
	for id in Profiles.FAMILY:
		if id in RETIRED: continue
		active+=1
		var p:Dictionary=Profiles.FAMILY[id]
		var body_type:=str(p.get("body",""))
		bodies[body_type]=id
		check(Body.TEMPLATES.has(body_type),id+" has a measured body template")
		var provenance:Dictionary=manifest.species.get(id,{})
		for suffix in ["","_shiny"]:
			var path:String="res://runtime/ecology/data/"+str(Profiles.asset_group(id))+str(id)+suffix+".png"
			var entry:Dictionary=provenance.get("normal" if suffix=="" else "shiny",{})
			var source_path:String=str(entry.get("path",""))
			check(FileAccess.file_exists(path) and FileAccess.file_exists(source_path) and entry.get("source","")!="" and entry.get("output_sha256","")==FileAccess.get_sha256(path) and entry.get("output_sha256","")==FileAccess.get_sha256(source_path),id+suffix+" renderer atlas and manifest source hash")
		var cry:String="res://runtime/ecology/data/"+str(Profiles.asset_group(id))+"se_cry_"+str(id)+".ogg"
		var voice:Dictionary=provenance.get("cry",{})
		var voice_path:String=str(voice.get("path",""))
		check(FileAccess.file_exists(cry) and FileAccess.file_exists(voice_path) and voice.get("source","")!="" and voice.get("output_sha256","")==FileAccess.get_sha256(cry) and voice.get("output_sha256","")==FileAccess.get_sha256(voice_path),id+" renderer cry and manifest source hash")
	check(active==146,"146 active Kanto species")
	check(bodies.size()==9,"all nine actual body families represented")
	check(Leisure.MODES.size()>=36,"36 naturally schedulable leisure modes")
	var unique:Dictionary={}
	for action in Actions.action_ids(): unique[action]=true
	check(unique.size()>=79,"79 required visible action names")
	check(unique.size()>=90,"90 existing action clips retained")
	var examples:Dictionary={}
	for a in w.animals.values():
		var kind:=str(Profiles.get_profile(a).get("body",""))
		if not examples.has(kind): examples[kind]=a
	for kind in bodies:
		# Evolved and pupa bodies are absent from the base-form founder set.
		# Their pose fixture inherits a real founder schema and substitutes the
		# registered species; this is an atlas check, not a natural sighting.
		var a:Dictionary=examples.get(kind,examples.values()[0]).duplicate(true)
		a.species_id=bodies[kind]
		a.is_egg=false
		for action in unique:
			var clip:Array=Actions.clip_for(action)
			var pose:Dictionary=Actions.pose(action,float(clip[0])*0.42,a)
			var primitive_action:String={"eat_waste":"eat_meat","absorb_charge":"sunbathe","absorb_gas":"drink","absorb_life_energy":"nectar","absorb_root_light":"sunbathe","absorb_fruit":"eat_seed"}.get(action,action)
			check(Primitives.group(primitive_action)!="" and pose.primitive!="" and pose.phase=="execute" and pose.row>=0 and pose.row<4,kind+" / "+action+" native timed pose")
	# These are event vocabulary checks, including a true negative. No paid
	# receipt is fabricated or inserted into the world ledger by this test.
	check(Readable.receipt_matches_action("eat_meat",{"kind":"meat_eaten"}),"paid meat event maps to eating pose")
	check(Readable.receipt_matches_action("rodent_nibble",{"kind":"eat_seed"}),"paid seed event maps to burrower nibble")
	check(Readable.receipt_matches_action("drink",{"kind":"drink"}),"paid water event maps to drinking")
	check(Readable.receipt_matches_action("eat_waste",{"kind":"waste_eaten"}),"paid waste event maps to eating pose")
	check(not Readable.receipt_matches_action("eat_meat",{"kind":"eat_seed"}),"unrelated food event cannot authorize meat pose")
	check(not Readable.receipt_matches_action("eat_waste",{"kind":"eat_seed"}),"seed event cannot authorize waste eating")
	check(not Readable.receipt_matches_action("feed_chick",{"kind":"chick_food_collected"}),"collection alone cannot authorize parent-child feeding")
	var prey_image:Texture2D=view.animator.prey_texture("CATERPIE")
	check(prey_image!=null and prey_image.get_width()>0 and prey_image.get_height()>0,"whole-prey handoff uses a cropped local atlas frame")
	check(Body.uses_ground_gait("worm","crawl") and Body.uses_ground_gait("serpent","crawl") and not Body.uses_ground_gait("fixed","crawl"),"serpent crawl uses measured travel; fixed body cannot walk")
	# The formal spawn region is the narrow western strip; founders may all
	# start in the eastern region. Enter the founder's actual production region.
	var founder:Dictionary={}
	var camera_cell:=Vector2i(-1,-1)
	for a in w.animals.values():
		if not w.visible_body(a) or not a.alive: continue
		var site:=camera_site(w,w.pos(a.cell))
		if site.x<0: continue
		founder=a
		camera_cell=site
		break
	check(not founder.is_empty(),"formal world contains an actual visible founder")
	if founder.is_empty(): finish(game); return
	var founder_cell:Vector2i=w.pos(founder.cell)
	check(camera_cell.x>=0,"founder has a legal nearby camera position")
	if not view.render_region.has_point(founder_cell):
		check(game.enter_forest(w.region_id(camera_cell),camera_cell,2),"production region transition reaches founder")
		view=game.ecology_view
	check(view.render_region.has_point(founder_cell),"founder is in the production view region")
	view.player_cell=camera_cell
	view.player.position=view.feet(view.player_cell)
	game.player.position=view.player.position
	game.cell=camera_cell
	w.player_obstacle=camera_cell
	game.camera.force_update_scroll()
	await process_frame
	view.sync_actors(false)
	var rendered:=0
	var unpaid_clean:=0
	for uid in view.actors:
		if not w.animals.has(uid): continue
		var node:Node2D=view.actors[uid]
		var sprite:Sprite2D=node.get_node("Sprite")
		if sprite.texture!=null and sprite.texture.get_width()>0 and sprite.texture.get_height()>0 and node.has_node("GroundShadow") and node.has_node("CareContact"):
			rendered+=1
			if not node.has_meta("food_receipt") and not node.get_node("FoodLeaf").visible and not node.get_node("CareContact").visible:
				unpaid_clean+=1
	check(rendered>0,"formal camera section has live atlas actors and pooled contact geometry")
	check(unpaid_clean>0,"unpaid live actors do not show feeding props or parent-child contact")
	# Run the production fixed-step clock, including physical travel and
	# biology. A biology-only tick cannot establish real food contact.
	var paid_seen:=false
	var paid_visible:=false
	var tick_started:=Time.get_ticks_msec()
	var event_cursor:int=int(w.totals.get("presentation_serial",0))
	for second in range(1440):
		w.advance_realtime(1.0)
		if second%60==59: print("KANTO_UNIVERSAL_ANIMATION_LIVE_PROGRESS seconds=",second+1," elapsed_ms=",Time.get_ticks_msec()-tick_started," minute=",w.minute," subtick=",w.rt_subtick)
		var candidate:Dictionary={}
		for event in w.events:
			if int(event.data.get("presentation_serial",0))<=event_cursor: continue
			if event.kind in ["meat_eaten","eat_leaf","eat_seed","feed_chick","nectar","drink","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit"] and w.animals.has(event.uid) and w.visible_body(w.animals[event.uid]) and not w.animals[event.uid].has("underground"):
				candidate=event
				break
		event_cursor=int(w.totals.get("presentation_serial",0))
		if candidate.is_empty(): continue
		paid_seen=true
		print("KANTO_UNIVERSAL_ANIMATION_LIVE_RECEIPT second=",second," kind=",candidate.kind," uid=",candidate.uid," serial=",candidate.data.get("presentation_serial",0))
		var eater:Dictionary=w.animals[candidate.uid]
		var eater_cell:Vector2i=w.pos(eater.cell)
		if not view.render_region.has_point(eater_cell):
			var entry:=camera_site(w,eater_cell)
			if entry.x<0 or not game.enter_forest(w.region_id(entry),entry,2): continue
			view=game.ecology_view
		var paid_site:=camera_site(w,eater_cell)
		if paid_site.x<0: continue
		view.player_cell=paid_site
		view.player.position=view.feet(view.player_cell)
		game.player.position=view.player.position
		game.cell=paid_site
		w.player_obstacle=paid_site
		game.camera.force_update_scroll()
		await process_frame
		view.sync_actors(false)
		if not view.actors.has(candidate.uid): continue
		var live:Node2D=view.actors[candidate.uid]
		if not live.has_meta("food_receipt") or live.get_meta("food_receipt").data.get("presentation_serial",0)!=candidate.data.get("presentation_serial",0): continue
		view.animator.update(live,eater,0.35,1.0,true)
		var kind:String=str(candidate.kind)
		var visual:bool=live.get_node("FoodLeaf").visible if kind in ["meat_eaten","eat_leaf","eat_seed","absorb_fruit"] else live.get_node("MouthContact").visible if kind in ["drink","nectar","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit"] else live.get_node("CareContact").visible
		if visual:
			paid_visible=true
			var capture_dir:=OS.get_environment("KANTO_CAPTURE_DIR")
			if DisplayServer.get_name()!="headless" and capture_dir!="":
				# Freeze the ecology clock, not the actor animation, and
				# record actual production sprites at ordinary camera zoom.
				game.set_process(false)
				if is_instance_valid(game.world_ui): game.world_ui.hide()
				if is_instance_valid(view.hud_canvas): view.hud_canvas.hide()
				var panel:=Image.create_empty(960,640,false,Image.FORMAT_RGBA8)
				var signatures:Dictionary={}
				var previous_pixels:=PackedByteArray()
				var changed_frames:=0
				var frames:=0
				var heard_route:=false
				var node_view:=live.get_node("Sprite") as Sprite2D
				for frame in range(6):
					if frame>0: view.animator.update(live,eater,0.10,1.0,true)
					await process_frame
					await RenderingServer.frame_post_draw
					var im:=root.get_texture().get_image()
					var point:=root.get_canvas_transform()*live.global_position
					var rect:=Rect2i(clampi(int(point.x)-160,0,im.get_width()-320),clampi(int(point.y)-210,0,im.get_height()-320),320,320)
					var sample:=im.get_region(rect)
					# Only the subject/contact area counts. Animated water or foliage
					# elsewhere in the camera crop cannot prove actor motion.
					var pixels:=sample.get_region(Rect2i(112,160,96,96)).get_data()
					if frame>0 and pixels!=previous_pixels: changed_frames+=1
					previous_pixels=pixels
					panel.blit_rect(sample,Rect2i(0,0,320,320),Vector2i(frame%3*320,frame/3*320))
					signatures[str(node_view.frame_coords)+str(node_view.scale)+str(live.get_node("FoodLeaf").visible)+str(live.get_node("FoodLeaf").scale)]=true
					frames+=1
					if live.get_meta("sound_action","")==live.get_meta("activity","") and live.get_node("ActionSound").stream!=null: heard_route=true
				if kind!="absorb_root_light": check(heard_route,"natural paid action routes a decoded sound during execution")
				print("KANTO_AUDIO_ROUTE kind=",kind," playback_trigger=",heard_route)
				check(panel.save_png(capture_dir+"/paid_action_sheet.png")==OK and frames==6 and changed_frames>0,"GPU capture six frames with actor-area pixel motion")
				print("KANTO_GPU_CAPTURE kind=",kind," actor=",eater.species_id," signatures=",signatures.size()," changed_frames=",changed_frames," file=",capture_dir+"/paid_action_sheet.png")
			break
	check(paid_seen,"natural production tick emits a paid food or water receipt")
	check(paid_visible,"paid receipt drives a visible contact or portion on its real actor")
	finish(game)
