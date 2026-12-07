extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var view=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	view.save_enabled=false; view.simulation_enabled=false
	root.add_child(view); await process_frame
	view.set_process(false); view.hud_canvas.hide()
	var a:Dictionary=view.world.animals["wild:caterpie:000001"]
	var node:Node2D=view.actors[a.uid]
	var player:AudioStreamPlayer2D=node.get_node("ActionSound")
	var impact:AudioStreamPlayer2D=node.get_node("ImpactSound")
	# Anchor the actual audio listener beside the actor; the gallery camera
	# can otherwise leave the spatial source outside the audible radius.
	root.audio_listener_enable_2d=true
	var listener:=AudioListener2D.new(); view.add_child(listener); listener.global_position=node.global_position; listener.make_current()
	var bus:=AudioServer.get_bus_count()
	AudioServer.add_bus(); AudioServer.set_bus_name(bus,"EcologyQACapture")
	var cap:=AudioEffectCapture.new(); cap.buffer_length=2.0
	AudioServer.add_bus_effect(bus,cap)
	player.bus="EcologyQACapture"; impact.bus="EcologyQACapture"
	await create_timer(0.2).timeout; cap.clear_buffer()
	for action in ["call","answer"]:
		a.activity=action; view.animator.change(node,a,false,true)
		check(not player.playing,action+" silent in preparation")
		view.animator.update(node,a,0.30,1.0,true)
		check(player.playing and player.stream!=null and node.get_node("VoiceWave").visible,action+" starts original audio with voice wave")
		check(is_equal_approx(player.pitch_scale,0.92 if action=="call" else 1.16),action+" distinct pitch")
		await create_timer(0.35).timeout
		var samples:=cap.get_buffer(cap.get_frames_available()); var peak:=0.0
		for sample in samples: peak=maxf(peak,maxf(absf(sample.x),absf(sample.y)))
		check(samples.size()>0 and peak>0.00001,action+" mixed audio contains nonzero signal")
		print("AUDIO_SAMPLE ",action," frames=",samples.size()," peak=",peak)
		await create_timer(0.65).timeout; cap.clear_buffer()
	view.animator.damage_feedback(node,a,node.global_position-Vector2(32,0),3,false,"TACKLE")
	a.activity="hurt"; view.animator.change(node,a,false,true)
	check(impact.playing and impact.stream!=null,"actual impact channel survives action transition")
	await create_timer(0.25).timeout
	var samples:=cap.get_buffer(cap.get_frames_available()); var peak:=0.0
	for sample in samples: peak=maxf(peak,maxf(absf(sample.x),absf(sample.y)))
	check(samples.size()>0 and peak>0.00001,"impact channel mixes actual audio")
	view.animator.reset(node,a)
	check(not impact.playing and not player.playing,"pooled renderer stops both audio channels")
	AudioServer.remove_bus(bus)
	print("AUDIO_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
