extends SceneTree
const Keys=["solar_enabled","solar_direction","solar_right","solar_up","solar_center","solar_span","solar_strength","solar_color"]
func _initialize():call_deferred("run")
func legacy_uniforms(s,m:ShaderMaterial,capture:bool)->void:
	m.set_shader_parameter("shadow_capture",capture);m.set_shader_parameter("solar_enabled",s.enabled and float(s.state.get("strength",0.0))>0.001)
	m.set_shader_parameter("solar_direction",s.state.get("direction",Vector3.UP));m.set_shader_parameter("solar_right",s.right);m.set_shader_parameter("solar_up",s.up);m.set_shader_parameter("solar_center",s.center);m.set_shader_parameter("solar_span",s.span)
	m.set_shader_parameter("solar_strength",float(s.state.get("strength",0.0)));m.set_shader_parameter("solar_color",s.state.get("color",Color.WHITE));m.set_shader_parameter("solar_texel",1.0/s.SIZE)
	if not capture:m.set_shader_parameter("solar_map",s.buffer.get_texture())
func legacy(s,proxies:Dictionary)->void:
	# Compare the old steady-state path only; production owns admission.
	var lit:bool=s.enabled and float(s.state.get("strength",0.0))>0.001
	s.buffer.render_target_update_mode=SubViewport.UPDATE_ALWAYS if lit else SubViewport.UPDATE_DISABLED
	for id in proxies:
		var row:Dictionary=proxies[id];var source:ShaderMaterial=row.material
		legacy_uniforms(s,source,false)
		if not s.casters.has(id):continue
		var node:MeshInstance3D=s.casters[id];node.mesh=row.node.mesh;var m:ShaderMaterial=node.material_override
		for key in s.PARAMS:
			var value:Variant=source.get_shader_parameter(key)
			if value!=null:m.set_shader_parameter(key,value)
		m.set_shader_parameter("tint",Color.WHITE);legacy_uniforms(s,m,true)
func parameters(s,proxies:Dictionary)->Dictionary:
	var all:Dictionary={}
	for id in proxies:
		var source:ShaderMaterial=proxies[id].material;var values:Array=[]
		for k in Keys:values.append(source.get_shader_parameter(k))
		if s.casters.has(id):
			var n:MeshInstance3D=s.casters[id];var m:ShaderMaterial=n.material_override
			values.append(n.mesh)
			for k in s.PARAMS+Keys+["tint","shadow_capture"]:values.append(m.get_shader_parameter(k))
		all[id]=values
	return all
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	g.orbit_capture(false);g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(4):await process_frame
	g.set_process(false);g.set_physics_process(false)
	var d=g.native_orbit_depth;var s=d.solar
	# Exercise individual caster materials; native batch shadows are tested separately.
	d.batch_enabled=false;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
	var old_us:=0;var new_us:=0;var bad:=0;var samples:=0;var count:=0
	for j in range(6):
		g.ecology.minute=480+j*95;g.climate_visual_minute=-1;g.refresh_climate_visual();g.orbit_set_pose(float(j)*0.4,0.74);d.sync(g.region_surface_nodes,g.trainer_ball_flight)
		var before:Dictionary=g.ecology.snapshot()
		var expected:=parameters(s,d.proxies)
		for i in range(8):
			var t:=Time.get_ticks_usec()
			if i%2==0:
				legacy(s,d.proxies);old_us+=Time.get_ticks_usec()-t;t=Time.get_ticks_usec();s.sync(d.proxies);new_us+=Time.get_ticks_usec()-t
			else:
				s.sync(d.proxies);new_us+=Time.get_ticks_usec()-t;t=Time.get_ticks_usec();legacy(s,d.proxies);old_us+=Time.get_ticks_usec()-t
			if expected!=parameters(s,d.proxies):bad+=1
			samples+=1
		count+=s.casters.size()
		if before!=g.ecology.snapshot():bad+=1
		await process_frame;await RenderingServer.frame_post_draw
	print("SOLAR_CACHE_RESULT ",JSON.stringify({"samples":samples,"bad":bad,"casters_mean":float(count)/6.0,"legacy_us":old_us,"cache_us":new_us}))
	root.remove_child(g);g.free();quit(0 if bad==0 and count>0 else 1)
