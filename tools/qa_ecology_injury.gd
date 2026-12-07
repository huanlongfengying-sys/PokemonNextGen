extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var w:=Model.new(); w.setup()
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear()
	var id:=w.spawn("CATERPIE",Vector2i(16,16),"FEMALE")
	var other:=w.spawn("CATERPIE",Vector2i(17,16),"MALE")
	var a:Dictionary=w.animals[id]; var b:Dictionary=w.animals[other]
	a.activity="rest"; b.activity="rest"; b.hunger=5; b.thirst=5
	var view=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	view.world=w; view.save_enabled=false; view.simulation_enabled=false
	root.add_child(view); await process_frame; view.hud_canvas.hide()
	view.player.position=view.feet(Vector2i(16,16)); view.player.hide(); view.camera.zoom=Vector2(2,2); view.sync_actors(false)
	var hp:int=b.hp
	check(w.hit(a,b,4,false,{"trauma":true}),"authoritative injury contact")
	check(b.hp==hp-4 and Vitals.percent(b)<100 and not b.has("health") and Injury.pain(b)>0 and b.wound>0 and b.bleeding>0,"contact damages sole HP; wounds and pain retain distinct causes")
	view.sync_actors()
	var node:Node2D=view.actors[b.uid]
	var previous_hp:int=b.hp
	var frames:=Image.create_empty(960,480,false,Image.FORMAT_RGBA8)
	for i in range(4):
		await create_timer(0.16).timeout
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			var screen:=root.get_canvas_transform()*node.global_position
			var rect:=Rect2i(clampi(int(screen.x)-120,0,im.get_width()-240),clampi(int(screen.y)-120,0,im.get_height()-240),240,240)
			var panel:=im.get_region(rect); panel.resize(480,240,Image.INTERPOLATE_NEAREST)
			frames.blit_rect(panel,Rect2i(0,0,480,240),Vector2i(i%2*480,i/2*240))
	check(node.get_node("WoundMark").visible and b.hp==previous_hp,"wound rendering cannot mutate HP")
	await create_timer(0.8).timeout
	check(not node.get_node("HitArc").visible and node.get_meta("activity")!="hurt","single receipt ends impact without looping")
	if DisplayServer.get_name()!="headless": check(frames.save_png(ProjectSettings.globalize_path("res://injury_005_actual.png"))==OK,"actual GPU injury frame series")
	b.activity="rest"; var old_health:float=Vitals.percent(b)
	Injury.tick(w,b)
	check(Vitals.percent(b)<old_health and b.hp<=previous_hp,"bleeding affects the same HP balance, including fractional loss")
	var copy:=Model.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) and copy.animals[b.uid].wound==b.wound and copy.animals[b.uid].bleeding==b.bleeding,"mid-injury reload preserves state")
	var bad:=w.snapshot(); bad.animals[b.uid].bleeding=101
	check(not copy.restore(bad),"corrupt wound rejected")
	for i in range(90):
		w.minute+=5; Injury.tick(w,b)
	check(b.alive and b.bleeding==0 and b.wound==0 and Injury.pain(b)==0,"adequate rest heals without instant health reset")
	view.sync_actors(); view.animate_actors(0.016); await process_frame
	check(not node.get_node("WoundMark").visible,"healed wound no longer rendered")
	var max_damage:int=b.hp
	check(w.hit(a,b,max_damage,false) and b.hp==0 and b.alive,"KO remains alive")
	check(not w.hit(a,b,1,true,{"trauma":true}),"cannot apply another hit to incapacitated actor")
	print("INJURY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
