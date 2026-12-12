extends "res://tools/qa_building_orbit_dec10.gd"
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
func image_of(d)->Image:
	await process_frame;await RenderingServer.frame_post_draw
	await process_frame;await RenderingServer.frame_post_draw
	return d.buffer.get_texture().get_image()
func compare_shadow(on:Image,off:Image,at:Vector2)->Dictionary:
	var dark:=0;var left:=0;var right:=0;var sum:=Vector2.ZERO
	for y in range(maxi(0,int(at.y)-200),mini(on.get_height(),int(at.y)+180)):
		for x in range(maxi(0,int(at.x)-260),mini(on.get_width(),int(at.x)+260)):
			if absf(x-at.x)<28.0:continue
			var a:=on.get_pixel(x,y);var b:=off.get_pixel(x,y)
			if a.a<0.95 or b.a<0.95:continue
			var delta:=b.get_luminance()-a.get_luminance()
			if delta<0.025:continue
			dark+=1;sum+=Vector2(x,y);left+=int(x<at.x);right+=int(x>at.x)
	return {"pixels":dark,"left":left,"right":right,"centroid":sum/maxi(1,dark)}
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;var p:=site(g);check(p.x>=0,"actual formal wall site")
	if p.x<0:result();return
	var bag=T.bag(w,T.PLAYER);bag.add("ECO_BUILD_WALL",3);w.trainers[T.PLAYER].bag=bag.snapshot()
	var wall:=install(g,"WALL",p+Vector2i.DOWN,p+Vector2i(1,1));stand(g,p)
	check(not wall.is_empty(),"actual paid wall")
	if wall.is_empty():result();return
	g.orbit_capture(true);g.orbit_set_pose(0.0,0.74);g.ecology_view.sync_actors(false);await process_frame
	var d=g.native_orbit_depth;var s=d.solar
	check(is_instance_valid(s) and s.buffer.size==Vector2i.ONE*s.SIZE,"shared live light-space GPU buffer")
	if not is_instance_valid(s):result();return
	g.set_process(false);g.set_physics_process(false)
	var day:=0
	for i in range(12):
		if Climate.daily(w,i*1440).weather=="clear":day=i;break
	var times:=[];var row:=Climate.daily(w,day*1440);times.append(day*1440+int(row.dawn)+110);times.append(day*1440+int(row.dusk)-110);times.append(day*1440+720)
	for i in range(times.size()):
		w.minute=times[i];g.refresh_climate_visual();g.sync_native_orbit_depth()
		var before:Dictionary=w.snapshot();var faces:=volume(g,wall).get_children();var ids:=[]
		for f in faces:
			if s.casters.has(f.get_instance_id()):ids.append(f.get_instance_id())
		check(ids.size()>=5,"real wall casts from complete physical surfaces "+str(i))
		var on:=await image_of(d)
		on.save_png("res://qa_reports/solar_on_dec10_"+str(i)+".png")
		await shot("solar_formal_dec10_"+str(i))
		for id in ids:s.casters[id].hide()
		var off:=await image_of(d)
		off.save_png("res://qa_reports/solar_off_dec10_"+str(i)+".png")
		var at:Vector2=d.transform_to_screen*H.project_cell(w,w.pos(wall.cell),Vector2(16,16))
		var receipt:=compare_shadow(on,off,at)
		print("SOLAR_SHADOW_RECEIPT ",i," ",receipt," state=",s.state)
		check(receipt.pixels>15 and (receipt.left>receipt.right if i==0 else receipt.right>receipt.left if i==1 else true),"actual caster changes terrain pixels in the correct sunlight direction "+str(i))
		for id in ids:s.casters[id].show()
		check(w.snapshot()==before,"lighting and shadow capture do not change world "+str(i))
	# Rotate the camera through 180 degrees while holding the world sun fixed.
	w.minute=times[0];g.refresh_climate_visual();g.sync_native_orbit_depth();var fixed:Vector3=s.state.direction
	g.orbit_set_pose(PI,0.74);g.sync_native_orbit_depth()
	var rotated_on:=await image_of(d);var rotated_ids:=[]
	for f in volume(g,wall).get_children():
		if s.casters.has(f.get_instance_id()):rotated_ids.append(f.get_instance_id());s.casters[f.get_instance_id()].hide()
	var rotated_off:=await image_of(d);var rotated_at:Vector2=d.transform_to_screen*H.project_cell(w,w.pos(wall.cell),Vector2(16,16))
	var turned:=compare_shadow(rotated_on,rotated_off,rotated_at)
	print("SOLAR_ROTATED_RECEIPT ",turned)
	check(s.state.direction==fixed and turned.pixels>15 and turned.right>turned.left,"camera rotation does not rotate world light, and shadow rotates with terrain")
	for id in rotated_ids:s.casters[id].show()
	g.orbit_set_pose(0.0,0.74)
	# The lunar phase has a real time-dependent light source, not fixed tint.
	w.minute=0;g.refresh_climate_visual();g.sync_native_orbit_depth();var full:Dictionary=s.state.duplicate();var full_tint:=Climate.tint(w)
	await shot("solar_moon_dec10")
	w.minute=15*1440;g.refresh_climate_visual();g.sync_native_orbit_depth();var dark:Dictionary=s.state.duplicate()
	check(full.moon and full.illuminated>0.99 and full.strength>0.05 and dark.moon and dark.illuminated<0.01 and dark.strength<0.01,"full/new moon change illumination at actual midnight")
	check(full_tint.get_luminance()>Climate.tint(w).get_luminance()*1.5,"moonlight contributes to nighttime ambient")
	print("SOLAR_MOON_RECEIPT ",full," new=",dark)
	w.minute=1250;g.refresh_climate_visual();g.sync_native_orbit_depth()
	var moon_on:=await image_of(d);var moon_ids:=[]
	for f in volume(g,wall).get_children():
		if s.casters.has(f.get_instance_id()):moon_ids.append(f.get_instance_id());s.casters[f.get_instance_id()].hide()
	var moon_off:=await image_of(d);var moon_at:Vector2=d.transform_to_screen*H.project_cell(w,w.pos(wall.cell),Vector2(16,16));var moon_receipt:=compare_shadow(moon_on,moon_off,moon_at)
	print("SOLAR_LUNAR_SHADOW ",moon_receipt," ",s.state)
	check(s.state.moon and moon_receipt.pixels>15 and moon_receipt.left>moon_receipt.right,"moon actually casts world shadows on GPU")
	for id in moon_ids:s.casters[id].show()
	var clear_strength:=0.0;var storm_strength:=1.0
	for i in range(20):
		w.minute=i*1440+720;var sky:=Climate.celestial(w)
		if sky.weather=="clear":clear_strength=maxf(clear_strength,sky.strength)
		if sky.weather=="storm":storm_strength=minf(storm_strength,sky.strength)
	check(clear_strength>0.7 and storm_strength<clear_strength*0.6,"actual climate attenuates directional light")
	print("SOLAR_RESULT ",count-failed,"/",count);root.remove_child(g);g.free();result()
