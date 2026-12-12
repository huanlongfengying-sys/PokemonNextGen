extends "res://tools/qa_formal_gpu_action_matrix.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const FX=preload("res://runtime/ecology/ecology_battle_vfx.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func render_sample(d,node:Node2D,raw:Vector2,h:float)->bool:
	d.seen.clear();d.submit_tree(node,raw,h,node.position);d.finish_frame()
	await process_frame;await RenderingServer.frame_post_draw
	var im:Image=d.buffer.get_texture().get_image()
	return im!=null and not im.is_empty() and im.get_used_rect().has_area()
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;g.orbit_capture(true);g.orbit_set_pose(0.31,0.76);await process_frame
	var d=g.native_orbit_depth;var v=g.ecology_view;var anim=v.animator;var raw:=Vector2(g.cell)*32.0;var h:=float(H.display_elevation(H.sample(w,raw)))
	g.set_process(false);g.set_physics_process(false)
	var before:Dictionary=w.snapshot();var failures:Array=[];var checked:=0;var captures:=0
	var ids:Dictionary={}
	for action in Actions.action_ids():ids[action]=true
	for action in ids:
		var species:=species_for(action);var a:Dictionary={}
		for candidate in w.animals.values():
			if candidate.species_id==species:a=candidate.duplicate(true);break
		if a.is_empty():a=w.animals.values()[0].duplicate(true);a.species_id=species
		a.activity=action;a.direction=6;a.alive=action not in ["dead","corpse"];a.is_egg=action=="egg";a.energy=20.0 if action=="tired" else 90.0;a.hp=0 if action=="knockdown" else maxi(1,int(a.hp))
		var n:Node2D=anim.make(a);v.actor_layer.add_child(n);n.set_meta("gait_preview",true);n.set_meta("corpse_settled",action=="corpse")
		var ok:=true;var duration:float=Actions.clip_for(action)[0]
		for i in range(3):
			g.orbit_set_pose(0.31+float(i)*TAU/3.0,0.76);d.set_pose();n.position=H.project(w,Vector3(raw.x,raw.y,0))
			anim.update(n,a,duration/3.0,1.0,true)
			var drawn:bool=await render_sample(d,n,raw,h);ok=ok and drawn
			captures+=1
		if not ok:failures.append("action:"+action)
		checked+=1;n.free()
		if checked%20==0:print("ORBIT_ACTION_MATRIX_PROGRESS ",checked,"/",ids.size())
	print("ORBIT_ACTION_MATRIX ",checked," actions; ",captures," GPU pose captures; failures=",JSON.stringify(failures))
	var stages:=["charge","flight","impact","field","release","fusion","guard","status"]
	var shapes:=["line","ball","net","cloud","part_contact","body_contact","self_boost"]
	var effect_cases:=0;var skipped:=0;var rendered:=0
	var anchor:=Node2D.new();v.actor_layer.add_child(anchor)
	for type in P.TYPES:
		for stage in stages:
			var shape:String=shapes[effect_cases%shapes.size()];var mix:Dictionary={type:55};mix[P.TYPES[(P.TYPES.find(type)+1)%P.TYPES.size()]]=45
			var program:Dictionary={"mix":mix,"carrier":shape};effect_cases+=1
			g.orbit_set_pose(float(effect_cases%8)*TAU/8.0+0.17,0.76);d.set_pose();anchor.position=H.project(w,Vector3(raw.x,raw.y,0))
			FX.sync(anchor,anim,program,shape,stage,Vector2(0,-16),48.0,Vector2.RIGHT,12,1.2,str(effect_cases))
			if FX.suppress(program,shape,stage):skipped+=1;continue
			var f=anchor.get_node_or_null("BattleVFX")
			if f==null or not f.active:failures.append("effect missing:"+str(type)+":"+stage);continue
			if await render_sample(d,anchor,raw,h):rendered+=1
			else:failures.append("effect invisible:"+str(type)+":"+stage)
			if effect_cases%32==0:print("ORBIT_VFX_MATRIX_PROGRESS ",effect_cases,"/",P.TYPES.size()*stages.size())
	anchor.free();d.seen.clear();d.finish_frame()
	if w.snapshot()!=before:failures.append("visual matrix mutated world")
	print("ORBIT_VFX_MATRIX ",effect_cases," cases; rendered=",rendered," expected suppressed=",skipped," failures=",JSON.stringify(failures))
	root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
