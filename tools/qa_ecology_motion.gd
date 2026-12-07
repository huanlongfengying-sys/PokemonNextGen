extends SceneTree
const Save=preload("res://runtime/realtime_save.gd")
const Queue=preload("res://runtime/ecology/ecology_save_queue.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); scene.save_enabled=false; scene.simulation_enabled=false; root.add_child(scene)
	await process_frame
	var base:Vector2i=scene.player_cell; var origin:Vector2=scene.player.position
	var action: String=""; var d:=Vector2i.ZERO
	for item in [["ui_right",Vector2i.RIGHT],["ui_left",Vector2i.LEFT],["ui_down",Vector2i.DOWN],["ui_up",Vector2i.UP]]:
		if scene.world.walkable(base+item[1]): action=item[0]; d=item[1]; break
	check(not action.is_empty(),"legal player input direction")
	if action.is_empty(): quit(2); return
	Input.action_press(action); scene.move_player(0.0); Input.action_release(action)
	check(scene.walking and scene.player_cell==base,"step starts without teleport or early save")
	scene.move_player(0.075)
	check(scene.player.position.distance_to(origin)>10 and scene.player.position.distance_to(origin)<22 and scene.player_cell==base,"physical midpoint and committed cell unchanged")
	scene.move_player(0.075)
	check(not scene.walking and scene.player_cell==base+d and scene.player.position.is_equal_approx(scene.feet(base+d)),"exact final cell after interpolation")
	check(scene.camera.is_current() and scene.camera.zoom==Vector2.ONE,"native pixel scale and following camera")
	var trees_ok:bool=not scene.tree_geometry.is_empty()
	for id in scene.tree_geometry:
		var g:Dictionary=scene.tree_geometry[id]
		var r:Dictionary=scene.world.resources[id]
		if g.height<128 or g.height>192 or scene.world.walkable(scene.world.pos(r.cell)): trees_ok=false
	check(trees_ok,"mature trees 128-192px tall with solid trunk cells")
	var tree_id:String=scene.tree_geometry.keys()[0]
	var saved_pos:Vector2=scene.player.position
	scene.player.position=scene.tree_geometry[tree_id].root+Vector2(0,-64)
	scene.update_tree_occlusion(1.0)
	check(is_equal_approx(scene.plants[tree_id].modulate.a,0.38),"canopy fades when player stands behind it")
	scene.player.position=saved_pos; scene.update_tree_occlusion(1.0)
	var uid:String="wild:caterpie:000001"; var a:Dictionary=scene.world.animals[uid]; var node:Node2D=scene.actors[uid]; var sprite:Sprite2D=node.get_node("Sprite")
	# Visual fixture only; natural resource consumption remains separately tested.
	a.activity="eat_leaf"; scene.sync_actors(false); scene.animation_time=0.0; scene.animate_actors(0.01)
	var p0:=sprite.position; var f0:=sprite.frame_coords
	scene.animation_time=0.11; scene.animate_actors(0.14)
	check(sprite.position!=p0 and sprite.frame_coords!=f0,"feeding changes body pose and sprite frame")
	check(node.get_node("ActionParticles").emitting,"feeding starts particle burst")
	a.activity="sleep"; scene.sync_actors(false); scene.animate_actors(0.1)
	check(node.get_node("SleepSymbol").visible,"sleep animation indicator")
	var adult:Dictionary=scene.world.animals["wild:caterpie:000007"]; adult.activity="fly"; var adult_node:Node2D=scene.actors[adult.uid]; var butterfly:Sprite2D=adult_node.get_node("Sprite")
	scene.sync_actors(false); scene.animation_time=0.0; scene.animate_actors(0.01); var old_height:=butterfly.position.y; var old_frame:=butterfly.frame_coords
	scene.animation_time=0.12; scene.animate_actors(0.12)
	check(butterfly.position.y!=old_height and butterfly.frame_coords!=old_frame,"flight wing frames and world-space altitude animation")
	check(sprite.scale.x<0.65 and butterfly.scale.x>1.05,"species-specific proportions rather than equal sprite scales")
	a.activity="play_crawl"; scene.sync_actors(false); scene.animation_time=0.0; scene.animate_actors(0.01)
	var play_before:=sprite.position
	scene.animation_time=0.12; scene.animate_actors(0.12)
	check(sprite.position!=play_before and node.get_node("ActionParticles").emitting,"social play has visible body movement and particles")
	var path:="user://ecology_motion_qa_"+str(Time.get_ticks_usec())
	var store:=Save.new(path); var queue:=Queue.new(store); var samples:Array=[]
	for i in range(30):
		var t:=Time.get_ticks_usec(); queue.enqueue({"ecology":scene.world.snapshot(),"player":[i,16]}); samples.append(Time.get_ticks_usec()-t)
	check(queue.drain() and queue.submitted==30 and queue.committed==30,"nonblocking single writer drains newest revision")
	var candidates:=Save.new(path).candidates()
	check(not candidates.is_empty() and int(candidates[0].state.player[0])==29,"latest queued snapshot physically restored")
	samples.sort(); print("QUEUE_PROFILE microseconds median=",samples[15]," max=",samples[-1])
	for suffix in [".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	if DisplayServer.get_name()!="headless":
		var frames:Array=[]; var previous:=Time.get_ticks_usec()
		for i in range(120):
			await process_frame
			var now:=Time.get_ticks_usec(); frames.append(now-previous); previous=now
		frames.sort(); print("RENDER_FRAME microseconds median=",frames[60]," p95=",frames[114]," max=",frames[-1])
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image(); check(im!=null and not im.is_empty() and im.save_png(ProjectSettings.globalize_path("res://caterpie_motion_preview.png"))==OK,"GPU animation frame captured")
	print("MOTION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
