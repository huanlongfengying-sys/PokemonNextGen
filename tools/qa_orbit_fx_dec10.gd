extends "res://tools/qa_building_orbit_dec10.gd"
const ParticleAdapter=preload("res://runtime/ecology/ecology_orbit_particles.gd")
func frame_pixels(im:Image)->int:
	var count:=0
	for y in range(im.get_height()/2-70,im.get_height()/2+60):
		for x in range(im.get_width()/2-80,im.get_width()/2+80):
			if im.get_pixel(x,y).a>0.15:count+=1
	return count
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();var p:=site(g)
	check(p.x>=0 and stand(g,p),"actual formal terrain and native actor")
	if p.x<0:result();return
	var bag=T.bag(w,T.PLAYER);bag.add("ECO_BUILD_WALL",1);w.trainers[T.PLAYER].bag=bag.snapshot()
	var wall:=install(g,"WALL",p+Vector2i.DOWN,p+Vector2i(1,1));stand(g,p)
	check(not wall.is_empty(),"paid wall placement")
	if wall.is_empty():result();return
	g.orbit_capture(true);g.orbit_set_pose(0.0,0.74);await process_frame
	var d=g.native_orbit_depth;var n:Node2D=g.ecology_view.actors[g.native_avatar.body(g).uid]
	var fx:CPUParticles2D=n.get_node("ActionParticles");fx.texture=g.ecology_view.animator.particle_texture("spark");fx.amount=16;fx.lifetime=2.0;fx.one_shot=true;fx.explosiveness=1.0;fx.gravity=Vector2.ZERO;fx.initial_velocity_min=0;fx.initial_velocity_max=0;fx.scale_amount_min=0.6;fx.scale_amount_max=0.6;fx.position=Vector2(0,-24);fx.color=Color.WHITE
	# Individual-proxy isolation is the unbatched reference path.
	d.batch_enabled=false
	ParticleAdapter.pulse(fx);fx.emitting=true;g.set_process(false);g.sync_native_orbit_depth()
	check(d.proxies.has(fx.get_instance_id()),"actual animator emitter submitted to same depth buffer")
	if not d.proxies.has(fx.get_instance_id()):result();return
	var row:Dictionary=d.proxies[fx.get_instance_id()]
	check(row.node is CPUParticles3D and row.node.amount==fx.amount and row.node.one_shot and fx.visibility_layer==d.MASK,"native particle parameters and source suppression")
	for r in d.proxies.values():r.node.visible=r.source==fx
	for i in range(6):await process_frame
	await RenderingServer.frame_post_draw
	var im:Image=d.buffer.get_texture().get_image();var pixels:=frame_pixels(im);print("PARTICLE_PIXELS ",pixels);check(pixels>2,"actual GPU particle pixels rendered")
	im.save_png("res://qa_reports/orbit_fx_particle_only_dec10.png")
	for r in d.proxies.values():r.node.visible=r.source==fx or r.source in volume(g,wall).get_children()
	await process_frame;await RenderingServer.frame_post_draw
	var occluded:Image=d.buffer.get_texture().get_image();occluded.save_png("res://qa_reports/orbit_fx_wall_dec10.png")
	for r in d.proxies.values():r.node.visible=r.source in volume(g,wall).get_children()
	await process_frame;await RenderingServer.frame_post_draw
	var wall_only:Image=d.buffer.get_texture().get_image();var behind:=0;var blocked:=0
	for y in range(im.get_height()/2-70,im.get_height()/2+60):
		for x in range(im.get_width()/2-80,im.get_width()/2+80):
			if im.get_pixel(x,y).a<0.15 or wall_only.get_pixel(x,y).a<0.95:continue
			behind+=1
			if occluded.get_pixel(x,y).is_equal_approx(wall_only.get_pixel(x,y)):blocked+=1
	print("PARTICLE_OCCLUSION ",blocked,"/",behind);check(behind>5 and blocked==behind,"all overlapping particle pixels behind opaque wall are occluded")
	# Existing additive aura is retained, not silently downgraded to mix.
	var aura:=Sprite2D.new();aura.texture=fx.texture;aura.position=Vector2(0,-24);aura.modulate=Color(1,0.5,0.25,0.6);n.add_child(aura)
	var blend:=CanvasItemMaterial.new();blend.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;aura.material=blend
	g.sync_native_orbit_depth();check(d.proxies.has(aura.get_instance_id()) and d.proxies[aura.get_instance_id()].material.shader==d.additive_shader,"existing additive material keeps native add blend")
	aura.queue_free()
	var serial:int=fx.get_meta("depth_emission_serial");ParticleAdapter.pulse(fx);fx.emitting=true;g.sync_native_orbit_depth()
	check(int(row.serial)==serial+1,"repeated emission uses actual receipt serial")
	fx.hide();g.sync_native_orbit_depth();check(not d.proxies.has(fx.get_instance_id()),"hidden emitter proxy released")
	print("ORBIT_FX_RESULT ",count-failed,"/",count);root.remove_child(g);g.free();result()
