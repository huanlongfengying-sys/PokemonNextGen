extends SceneTree
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); scene.save_enabled=false; scene.simulation_enabled=false; root.add_child(scene)
	await process_frame
	var id:String="wild:caterpie:000007"; var a:Dictionary=scene.world.animals[id]; var node:Node2D=scene.actors[id]
	scene.world.detach(a); a.activity="rest"; scene.sync_actors(false)
	check(not Profiles.airborne(a),"resting winged creature is grounded")
	a.activity="fly"; scene.sync_actors(true)
	check(node.get_meta("activity")=="takeoff","real flight transition starts at takeoff")
	scene.animate_actors(0.75)
	check(node.get_meta("activity")=="fly","takeoff completes into normal flight")
	a.activity="drink"; scene.sync_actors(true)
	check(node.get_meta("activity")=="land","arrival at drinking action lands")
	scene.animate_actors(0.8)
	check(node.get_meta("activity")=="drink" and not Profiles.airborne(a),"landing completes into ground interaction")
	a.activity="sleep"; scene.sync_actors(false); a.activity="rest"; scene.sync_actors(true)
	check(node.get_meta("activity")=="wake","sleep interruption produces wake transition")
	scene.animate_actors(0.8)
	check(node.get_meta("activity")=="rest","wake completes without changing model action")
	var before:int=scene.pool_created; var old_pos:Vector2=scene.player.position
	var uid:String="wild:caterpie:000001"; var old_node:Node2D=scene.actors[uid]
	scene.player.position=Vector2(1950,1450); scene.camera.force_update_scroll(); scene.refresh_actor_visibility()
	check(not scene.actors.has(uid) and scene.actor_pool.has(old_node) and not old_node.visible,"out-of-range node returned to pool")
	scene.player.position=old_pos; scene.camera.force_update_scroll(); scene.refresh_actor_visibility(); scene.animate_actors(0.2)
	check(scene.actors.has(uid) and scene.pool_reused>0 and scene.pool_created==before,"return to view reuses allocated nodes")
	var all_correct:=true
	for actor_id in scene.actors:
		var view:Node2D=scene.actors[actor_id]
		if str(view.name)!=str(actor_id).replace(":","_") or view.get_meta("desired")!=scene.animator.action_for(scene.world.animals[actor_id]): all_correct=false
	check(all_correct,"pooled views have correct current UID and animation, no stale action")
	check(scene.world.animals.size()==8 and scene.world.minute==0,"visibility changes preserve all authoritative individuals and time")
	print("POOL_QA ",checks," failed=",failures," created=",scene.pool_created," reused=",scene.pool_reused)
	quit(0 if failures.is_empty() else 1)
