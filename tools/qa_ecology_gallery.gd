extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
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
	check(im!=null and not im.is_empty() and im.save_png(ProjectSettings.globalize_path("res://"+name+".png"))==OK,"real framebuffer "+name)
func run()->void:
	var g=load("res://runtime/ecology/ecology_gallery.tscn").instantiate(); root.add_child(g)
	await process_frame
	check(g.lab.render_ready and not g.lab.save_enabled and g.preview_ids.size()==1,"gallery uses real isolated lab and renderer")
	g.choose(0,"groom",1)
	await create_timer(0.08).timeout; await capture("caterpie_gallery_controls")
	g.controls.hide(); g.playback=0.5
	var id:String=g.preview_ids[0]; var node:Node2D=g.lab.actors[id]; var s:Sprite2D=node.get_node("Sprite")
	var rotations:Array=[]; var pitches:Array=[]; var has_sequence:=false; var has_particles:=false; var has_deform:=false
	for i in range(6):
		await create_timer(0.35).timeout
		rotations.append(s.rotation); has_sequence=has_sequence or node.get_node("GroomSequence").visible
		has_particles=has_particles or node.get_node("ActionParticles").emitting
		pitches.append(float(s.material.get_shader_parameter("head_pitch")))
		has_deform=has_deform or (float(s.material.get_shader_parameter("amplitude"))>=0.025 and float(s.material.get_shader_parameter("amplitude"))<=0.0451)
		await capture("caterpie_gallery_groom_%d"%i)
	# VISUAL-024 replaces the old requirement for >0.1 wave amplitude and
	# >0.3 whole-body rotation. Assert a bounded, visibly changing local curl,
	# head motion, sequence and effects instead of rewarding excessive wobble.
	check(absf(float(rotations.max())-float(rotations.min()))>0.06 and absf(float(rotations.max())-float(rotations.min()))<0.30 and float(pitches.max())-float(pitches.min())>0.035 and has_sequence and has_particles and has_deform,"bounded local curl and head motion, sequence and particles without UI")
	g.interrupt_preview(); await create_timer(0.2).timeout
	check(node.get_meta("activity")=="rest" and g.lab.world.animals[id].activity=="rest","interrupt clears action, no fake reward")
	g.playback=1.0; g.choose(2,"dance",4); g.start_actual()
	await create_timer(2.7).timeout
	check(g.actual and g.lab.world.totals.leisure_modes.get("dance",0)>0 and g.lab.world.totals.play_minutes>0,"actual multi-participant session settles through world clock")
	await capture("caterpie_gallery_group_0")
	await create_timer(0.25).timeout; await capture("caterpie_gallery_group_1")
	g.choose(0,"play_leaf",1); g.start_actual()
	await create_timer(1.7).timeout
	check(g.actual and g.lab.world.totals.leisure_modes.get("play_leaf",0)>0,"actual object play runs inside gallery")
	await capture("caterpie_gallery_leaf")
	g.choose(2,"courtship",2); await create_timer(0.2).timeout; await capture("caterpie_gallery_courtship_0")
	await create_timer(0.4).timeout; await capture("caterpie_gallery_courtship_1")
	g.choose(2,"lunge",1,7); g.start_hit(); var target:Dictionary=g.lab.world.animals[g.attack_target]; var old:int=target.hp
	await create_timer(0.43).timeout
	check(target.hp==old-3 and target.alive and g.lab.rendered_hit_serial==g.lab.world.totals.hit_serial,"damage receipt actually changes target HP once")
	await capture("caterpie_gallery_hit_0")
	await create_timer(0.15).timeout; await capture("caterpie_gallery_hit_1")
	g.choose(2,"fatal_hit",1,7); g.start_hit()
	await create_timer(0.45).timeout
	var victim:Dictionary=g.lab.world.animals[g.attack_target]
	check(not victim.alive and victim.hp==0 and Vitals.percent(victim)==0,"explicit isolated lethal fixture converts real state")
	await capture("caterpie_gallery_death_0")
	await create_timer(0.4).timeout; await capture("caterpie_gallery_death_1")
	g.choose(0,"hatch",1); await create_timer(0.6).timeout
	check(not g.lab.world.animals[g.preview_ids[0]].is_egg,"gallery actual egg hatching transition")
	var hatch_node:Node2D=g.lab.actors[g.preview_ids[0]]
	check(hatch_node.get_node("ShellLeft").visible and hatch_node.get_node("ShellRight").visible and hatch_node.get_node("ShellLeft").position.x<hatch_node.get_node("ShellRight").position.x,"egg shell visibly opens into original-texture pieces")
	await capture("caterpie_gallery_hatch")
	g.choose(2,"emerge",1); await create_timer(0.6).timeout
	check(g.lab.world.animals[g.preview_ids[0]].species_id=="BUTTERFREE","gallery actual metamorphosis transition")
	var emerge_node:Node2D=g.lab.actors[g.preview_ids[0]]
	check(emerge_node.get_node("ShellLeft").visible and emerge_node.get_node("ShellRight").visible,"pupal shell separates at genuine evolution")
	await capture("caterpie_gallery_emerge")
	print("GALLERY_QA ",checks," failed=",failures," clip_candidates=",Actions.action_ids().size())
	quit(0 if failures.is_empty() else 1)
