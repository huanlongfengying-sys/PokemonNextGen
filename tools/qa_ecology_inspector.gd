extends SceneTree
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func capture(name:String)->void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	check(im!=null and not im.is_empty() and im.save_png(ProjectSettings.globalize_path("res://"+name+".png"))==OK,"actual framebuffer: "+name)
func run()->void:
	var lab=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); lab.save_enabled=false; lab.simulation_enabled=false; root.add_child(lab)
	await process_frame
	var a:Dictionary=lab.world.animals["wild:caterpie:000001"]
	# Observation fixture places test camera near an existing creature, not live player.
	var center:Vector2i=lab.world.pos(a.cell)
	var observation:=center+Vector2i(3,0)
	for offset in [Vector2i(3,0),Vector2i(-3,0),Vector2i(2,2),Vector2i(-2,-2)]:
		if lab.world.walkable(center+offset): observation=center+offset; break
	lab.player_cell=observation; lab.player.position=lab.feet(lab.player_cell)
	lab.selected=a.uid; lab.update_hud(); await process_frame
	check(lab.inspector.visible and lab.inspector.heading.text.contains("绿毛虫") and lab.inspector.battle.text.contains("物攻"),"selected real actor shows six-stat inspector")
	check(lab.inspector.gauges.hp.bar.value==a.hp and lab.inspector.gauges.food.bar.value==100-a.hunger and lab.inspector.gauges.energy.bar.value==a.energy,"visible HP, food and SP use same canonical record")
	check(not lab.inspector.gauges.has("health") and not lab.inspector.gauges.has("stamina") and not lab.inspector.gauges.has("mood") and not lab.inspector.gauges.has("safe"),"no duplicate or derived primary gauges")
	check(lab.inspector.position.x>=0 and lab.inspector.position.x+lab.inspector.size.x<=root.size.x+1,"inspector panel stays inside viewport")
	await capture("caterpie_A_inspector_preview")
	var pupa:Dictionary=lab.world.animals["wild:caterpie:000006"]; lab.selected=pupa.uid; lab.update_hud(); await process_frame
	check(not lab.inspector.gauges.entertainment.row.visible and not lab.inspector.gauges.food.row.visible and lab.inspector.gauges.reserve.row.visible,"pupa shows relevant meters only")
	await capture("caterpie_A_pupa_preview")
	var event:=InputEventKey.new(); event.keycode=KEY_H; event.pressed=true; lab._unhandled_key_input(event)
	check(not lab.hud_canvas.visible,"hide all interface for visual-only inspection")
	# Actual groom choice from low cleanliness (controlled initial condition).
	a.cleanliness=45; a.hunger=10; a.thirst=10; a.energy=90; a.sleep_pressure=10; a.activity="rest"
	lab.advance()
	check(a.activity=="groom" and a.cleanliness>45,"real simulation selects cleaning")
	var sprite:Sprite2D=lab.actors[a.uid].get_node("Sprite")
	var last:=Vector2.ZERO; var changed:=0; var particles_seen:=false; var sequence_seen:=false
	# Cover the full 1.2s grooming cycle, including its late polish phase.
	for i in range(8):
		await create_timer(0.15).timeout
		var pose:=Vector2(sprite.rotation,sprite.position.y)
		if i>0 and pose.distance_to(last)>0.02: changed+=1
		last=pose
		particles_seen=particles_seen or lab.actors[a.uid].get_node("ActionParticles").emitting
		sequence_seen=sequence_seen or lab.actors[a.uid].get_node("GroomSequence").visible
		await capture("caterpie_A_groom_frame_%d"%i)
	check(changed>=3 and particles_seen and sequence_seen,"actual elapsed grooming: distinct body poses, separate native sequence and particles")
	for i in range(2):
		lab.advance(); await create_timer(0.8).timeout
	check(a.groom_minutes==0 and a.cleanliness>75 and a.memories.any(func(e):return e.kind=="groom_completed"),"visible cleaning completes real need cycle")
	print("INSPECTOR_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
