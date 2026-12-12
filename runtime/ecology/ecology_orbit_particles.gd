extends RefCounted
## Existing CPU emitter is the descriptor; Godot owns particle integration.
## No per-skill particle implementation or separate gameplay clock.
const PARAMS=["amount","lifetime","one_shot","preprocess","explosiveness","randomness","fixed_fps","fract_delta","speed_scale","spread","initial_velocity_min","initial_velocity_max","angular_velocity_min","angular_velocity_max","linear_accel_min","linear_accel_max","radial_accel_min","radial_accel_max","tangential_accel_min","tangential_accel_max","damping_min","damping_max","angle_min","angle_max","scale_amount_min","scale_amount_max","scale_amount_curve","color","color_ramp","color_initial_ramp"]
static func pulse(source:CPUParticles2D)->void:
	source.set_meta("depth_emission_serial",int(source.get_meta("depth_emission_serial",0))+1)
	source.restart()
static func make(buffer:SubViewport)->CPUParticles3D:
	var node:=CPUParticles3D.new();node.emitting=false;node.local_coords=false;node.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_DISABLE_Z,true)
	node.custom_aabb=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000));node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	buffer.add_child(node);return node
static func sync(row:Dictionary,source:CPUParticles2D,texture:Texture2D,center:Vector3)->void:
	var node:CPUParticles3D=row.node
	var values:Array=[]
	for key in PARAMS:values.append(source.get(key))
	values.append_array([source.direction,source.gravity,source.emission_shape,source.emission_sphere_radius,source.emission_rect_extents,source.local_coords,texture.get_instance_id()])
	if row.signature!=values:
		for i in range(PARAMS.size()):
			if values[i]!=null:node.set(PARAMS[i],values[i])
		node.direction=Vector3(source.direction.x,source.direction.y,0);node.gravity=Vector3(source.gravity.x,source.gravity.y,0)
		node.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE if source.emission_shape==CPUParticles2D.EMISSION_SHAPE_SPHERE else CPUParticles3D.EMISSION_SHAPE_BOX if source.emission_shape==CPUParticles2D.EMISSION_SHAPE_RECTANGLE else CPUParticles3D.EMISSION_SHAPE_POINT
		node.emission_sphere_radius=source.emission_sphere_radius;node.emission_box_extents=Vector3(source.emission_rect_extents.x,source.emission_rect_extents.y,0.0)
		node.local_coords=source.local_coords
		var quad:=QuadMesh.new();quad.size=Vector2(texture.get_size());node.mesh=quad
		row.signature=values
	node.position=center
	var serial:Variant=source.get_meta("depth_emission_serial",0)
	if source.emitting and (not row.get("was_emitting",false) or row.get("serial",-1)!=serial):node.restart();node.emitting=true
	elif not source.emitting and not source.one_shot:node.emitting=false
	row.was_emitting=source.emitting;row.serial=serial
