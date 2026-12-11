extends Node2D
## Menu owns a transient presentation of the production scene. No journal is loaded or created.
const FORMAL=preload("res://runtime/formal_ecology.tscn")
const Save=preload("res://runtime/realtime_save.gd")
const Anim=preload("res://runtime/ecology/ecology_animator.gd")
var game:Node2D
var ui:CanvasLayer
var menu:VBoxContainer
var notice:Label
var subject:Label
var music:AudioStreamPlayer
var ambience:Array[CPUParticles2D]=[]
var focus_uid:String=""
var shot_elapsed:=0.0
var shot_index:=0
var shots:=0
var motion_enabled:=true
var entering:=false
var ready_for_view:=false
var rng:=RandomNumberGenerator.new()
var used:Array[String]=[]
var start_button:Button
var screen_fade:ColorRect
var focus_point:=Vector2.ZERO
var aim_zoom:=1.4
var shot_zoom:=1.4
var settings:VBoxContainer
var last_species:String=""
var checked_shots:=0
var invalid_shots:=0
var focus_check_elapsed:=0.0
var shot_group:=false
var particle_enabled:=true
var shot_tween:Tween
var focus_retry:=0.0
var observation_lamp:PointLight2D
func _ready()->void:
	rng.randomize()
	make_ui()
	call_deferred("start_observation")
func style(bg:Color,edge:Color)->StyleBoxFlat:
	var s:=StyleBoxFlat.new();s.bg_color=bg;s.border_color=edge
	s.set_border_width_all(1);s.set_corner_radius_all(3)
	s.content_margin_left=14;s.content_margin_right=14;s.content_margin_top=7;s.content_margin_bottom=7
	return s
func label(parent:Node,content:String,px:int,color:Color)->Label:
	var l:=Label.new();l.text=content;l.add_theme_font_size_override("font_size",px);l.add_theme_color_override("font_color",color);l.add_theme_color_override("font_outline_color",Color("14231d"));l.add_theme_constant_override("outline_size",4);parent.add_child(l);return l
func button(parent:Node,content:String,callback:Callable)->Button:
	var b:=Button.new();b.text=content;b.alignment=HORIZONTAL_ALIGNMENT_LEFT;b.custom_minimum_size=Vector2(246,42)
	b.add_theme_font_size_override("font_size",19);b.add_theme_color_override("font_color",Color("f4eedb"));b.add_theme_color_override("font_hover_color",Color("fff5ce"));b.add_theme_stylebox_override("normal",style(Color(0.08,0.13,0.12,0.83),Color("557464")));b.add_theme_stylebox_override("hover",style(Color("335447"),Color("e8c97e")));b.add_theme_stylebox_override("pressed",style(Color("243e36"),Color("e8c97e")));b.add_theme_stylebox_override("focus",style(Color(0,0,0,0),Color("e8c97e")))
	parent.add_child(b);b.pressed.connect(callback);return b
func make_ui()->void:
	ui=CanvasLayer.new();ui.layer=100;add_child(ui)
	var root:=Control.new();root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);root.mouse_filter=Control.MOUSE_FILTER_IGNORE;ui.add_child(root)
	var shade:=ColorRect.new();shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var sh:=Shader.new();sh.code="shader_type canvas_item; void fragment(){float a=0.84*(1.0-smoothstep(0.04,0.63,UV.x));float v=pow(abs(UV.y-0.5)*2.0,3.0)*0.28;COLOR=vec4(0.025,0.052,0.042,max(a,v));}"
	var mat:=ShaderMaterial.new();mat.shader=sh;shade.material=mat;root.add_child(shade)
	var frame:=MarginContainer.new();frame.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE);frame.offset_left=48;frame.offset_right=360;frame.offset_top=36;frame.offset_bottom=-32;frame.mouse_filter=Control.MOUSE_FILTER_IGNORE;root.add_child(frame)
	menu=VBoxContainer.new();menu.alignment=BoxContainer.ALIGNMENT_CENTER;menu.add_theme_constant_override("separation",11);menu.mouse_filter=Control.MOUSE_FILTER_IGNORE;frame.add_child(menu)
	label(menu,"P O K É M O N",20,Color("e9d29a"))
	label(menu,"宝可梦 新世代",40,Color("fff7dc"))
	label(menu,"N E X T   G E N E R A T I O N",13,Color("c3d7c6"))
	var gap:=Control.new();gap.custom_minimum_size.y=22;menu.add_child(gap)
	var has_save:=Save.new(Save.FORMAL_PATH).has_history()
	start_button=button(menu,"继续游戏" if has_save else "开始新世界",enter_game)
	button(menu,"切换观察镜头",func():choose_shot(true))
	button(menu,"设置",toggle_settings)
	button(menu,"退出游戏",func():get_tree().quit())
	settings=VBoxContainer.new();settings.hide();menu.add_child(settings)
	var m:=CheckButton.new();m.text="动态特写";m.button_pressed=true;settings.add_child(m);m.toggled.connect(func(v:bool):motion_enabled=v)
	var p:=CheckButton.new();p.text="环境粒子";p.button_pressed=true;settings.add_child(p);p.toggled.connect(func(v:bool):
		particle_enabled=v
		for fx in ambience:fx.emitting=v)
	var vol:=HSlider.new();vol.min_value=0;vol.max_value=1;vol.step=0.05;vol.value=0.35;settings.add_child(label_row("音乐音量"));settings.add_child(vol);vol.value_changed.connect(func(v:float):if is_instance_valid(music):music.volume_db=linear_to_db(maxf(v,0.001)))
	notice=label(menu,"正在观察自然生态…",14,Color("b6c9b8"))
	var bottom:=MarginContainer.new();bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE);bottom.offset_left=24;bottom.offset_right=-24;bottom.offset_top=-48;bottom.offset_bottom=-16;bottom.mouse_filter=Control.MOUSE_FILTER_IGNORE;root.add_child(bottom)
	subject=label(bottom,"关都 · 自然生态观察",15,Color("f1ead6"));subject.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;subject.mouse_filter=Control.MOUSE_FILTER_IGNORE
	screen_fade=ColorRect.new();screen_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);screen_fade.color=Color(0.025,0.05,0.04,0.0);screen_fade.mouse_filter=Control.MOUSE_FILTER_IGNORE;root.add_child(screen_fade)
	start_button.grab_focus()
func label_row(content:String)->Label:
	var l:=Label.new();l.text=content;return l
func toggle_settings()->void:
	settings.visible=not settings.visible
func start_observation()->void:
	if entering:return
	game=FORMAL.instantiate();game.observation_mode=true;game.autosave_enabled=false;game.input_enabled=false
	add_child(game);move_child(game,0)
	if game.ecology==null or not is_instance_valid(game.ecology_view):
		notice.text="观察画面暂不可用，仍可进入游戏";return
	game.set_physics_process(false);game.set_process_input(false);game.set_process_unhandled_input(false);game.set_process_unhandled_key_input(false)
	game.sprite.hide();game.player_hud.hide();game.world_ui.hide();game.ecology_view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker):game.gate_marker.hide()
	game.camera.position_smoothing_enabled=false
	game.ecology.player_obstacle=Vector2i(-1,-1)
	ready_for_view=true
	# Observation rig illuminates only the focal area at night. It is not
	# a trainer, ecology resource, or gameplay light source.
	observation_lamp=PointLight2D.new();observation_lamp.name="NightObservationLamp";observation_lamp.color=Color("ffdfa6");observation_lamp.energy=0.84
	var radial:=GradientTexture2D.new();radial.width=256;radial.height=256;radial.fill=GradientTexture2D.FILL_RADIAL;radial.fill_from=Vector2(0.5,0.5);radial.fill_to=Vector2(1.0,0.5)
	var gradient:=Gradient.new();gradient.offsets=PackedFloat32Array([0.0,0.33,1.0]);gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0.55),Color(1,1,1,0.0)]);radial.gradient=gradient;observation_lamp.texture=radial;observation_lamp.texture_scale=1.0;observation_lamp.enabled=false;add_child(observation_lamp)
	choose_shot(false)
	var a:=Anim.new()
	for spec in [["leaf",28,8.0,Vector2(12,6),Color(0.76,0.88,0.56,0.72),0.16,0.34],["spark",46,6.0,Vector2(4,-3),Color(1.0,0.91,0.55,0.68),0.09,0.22],["dust",28,9.0,Vector2(3,-2),Color(0.83,0.91,0.78,0.28),0.13,0.34]]:
		var fx:=CPUParticles2D.new();fx.texture=a.particle_texture(spec[0]);fx.amount=spec[1];fx.lifetime=spec[2];fx.preprocess=spec[2];fx.emission_shape=CPUParticles2D.EMISSION_SHAPE_RECTANGLE;fx.emission_rect_extents=Vector2(200,130);fx.gravity=spec[3];fx.direction=Vector2(1,-0.3);fx.spread=120;fx.initial_velocity_min=3;fx.initial_velocity_max=12;fx.scale_amount_min=spec[5];fx.scale_amount_max=spec[6];fx.color=spec[4];fx.z_index=20;fx.local_coords=false;fx.emitting=particle_enabled;add_child(fx);fx.position=game.camera.global_position;ambience.append(fx)
	music=AudioStreamPlayer.new();var stream:=AudioStreamOggVorbis.load_from_file("res://runtime/presentation/title_music.ogg")
	if stream!=null:stream.loop=true;music.stream=stream;music.volume_db=linear_to_db(0.35);add_child(music);music.play()
	notice.text="实时观察 · 不影响正式存档"
# Only actual living, exposed non-human bodies can become observation subjects.
func eligible(w,a:Dictionary)->bool:
	if not a.get("alive",false) or a.get("is_egg",false) or a.get("species_id","")=="HUMAN" or not w.visible_body(a):return false
	if w.Defense.concealed(w,a) or a.get("attached","")!="":return false
	var p:Vector2i=w.pos(a.cell)
	return w.inside(p)
func focus_sprite(uid:String)->Sprite2D:
	if not is_instance_valid(game) or not is_instance_valid(game.ecology_view):return null
	var actor:Node2D=game.ecology_view.actors.get(uid)
	if not is_instance_valid(actor) or not actor.is_visible_in_tree():return null
	var sp:=actor.get_node_or_null("Sprite") as Sprite2D
	if sp==null or not sp.is_visible_in_tree() or sp.texture==null or sp.modulate.a*sp.self_modulate.a<0.45:return null
	return sp
func sprite_world_center(sp:Sprite2D)->Vector2:
	return sp.to_global(sp.get_rect().get_center())
func visible_subject(uid:String)->bool:
	if not ready_for_view or not game.ecology.animals.has(uid) or not eligible(game.ecology,game.ecology.animals[uid]):return false
	var sp:=focus_sprite(uid)
	if sp==null:return false
	var bounds:Rect2=sp.get_global_transform_with_canvas()*sp.get_rect()
	var screen:=get_viewport_rect().size
	# Main subject must be on the unshaded right-hand side and large enough to read.
	var safe:=Rect2(Vector2(screen.x*0.43,screen.y*0.10),Vector2(screen.x*0.54,screen.y*0.77))
	return safe.has_point(bounds.get_center()) and bounds.size.x>=20.0 and bounds.size.y>=20.0 and safe.intersection(bounds).get_area()>=bounds.get_area()*0.70
func position_camera(at:Vector2,zoom_value:float,snap:bool)->void:
	var screen:=get_viewport_rect().size
	var aim:=at-Vector2(screen.x*0.22,-screen.y*0.035)/zoom_value
	if snap:focus_point=aim
	game.camera.global_position=focus_point
	game.camera.zoom=Vector2.ONE*zoom_value
	game.camera.force_update_scroll()
func candidate_score(w,a:Dictionary,group:bool,peers:Array)->float:
	var p:Vector2i=w.pos(a.cell)
	var region:Rect2i=w.active_region_rect(w.region_id(p))
	if not region.grow(-7).has_point(p):return -10000.0
	var score:=rng.randf_range(0,2)
	var species:String=a.species_id
	if species!=last_species:score+=5.0
	if species in ["CATERPIE","BUTTERFREE","PIDGEY","PIKACHU","ODDISH","RATTATA","CLEFAIRY","EEVEE","PSYDUCK"]:score+=2.0
	if a.get("activity","idle") not in ["idle","rest","sleep","egg"]:score+=4.0
	if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"):score+=2.0
	var nearby:=0
	for b in peers:
		if b.uid!=a.uid and w.pos(b.cell).distance_squared_to(p)<=36:nearby+=1
	score+=minf(nearby,4)*(5.0 if group else 1.5)
	var scenery:=0
	var water:=0
	for y in range(-5,6):
		for x in range(-5,6):
			var q:=p+Vector2i(x,y)
			if w.water_cells.has(w.key(q)):water+=1
			if w.resource_topology_cells.has(q):scenery+=1
	score+=minf(scenery,18)*0.32
	if water>0 and water<90:score+=2.5
	# Strongly penalize canopy-obscured ground bodies without manipulating native art.
	if w.static_resource_near(p,1,["tree"]):score-=7.0
	if used.has(str(a.uid)):score-=30.0
	if str(a.uid)==focus_uid:score-=80.0
	return score
func load_subject_region(w,p:Vector2i)->bool:
	var dest_id:int=w.region_id(p)
	if game.map_id==dest_id:return true
	var area:Rect2i=w.active_region_rect(dest_id)
	var anchor:=Vector2i(-1,-1)
	for radius in range(1,10):
		for y in range(p.y-radius,p.y+radius+1):
			for x in range(p.x-radius,p.x+radius+1):
				var q:=Vector2i(x,y)
				if area.has_point(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):anchor=q;break
			if anchor.x>=0:break
		if anchor.x>=0:break
	if anchor.x<0 or not game.load_map(dest_id,anchor,2):return false
	game.sprite.hide();game.player_hud.hide();game.world_ui.hide();game.ecology_view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker):game.gate_marker.hide()
	game.camera.position_smoothing_enabled=false
	return true
func choose_shot(fade:bool)->void:
	if not ready_for_view or entering:return
	var w=game.ecology
	var peers:Array=[]
	for a in w.animals.values():
		if eligible(w,a):peers.append(a)
	if peers.is_empty():return
	var group:=shot_index%3==2
	var candidates:Array=[]
	for a in peers:candidates.append({"uid":str(a.uid),"score":candidate_score(w,a,group,peers)})
	candidates.sort_custom(func(a,b):return a.score>b.score)
	var prior:=focus_uid
	for row in candidates:
		if row.score<=-10000:continue
		var uid:String=row.uid
		if not w.animals.has(uid):continue
		var a:Dictionary=w.animals[uid];var p:Vector2i=w.pos(a.cell)
		if not load_subject_region(w,p):continue
		game.cell=p;game.player.position=game.feet(p);w.player_obstacle=Vector2i(-1,-1)
		var z:=1.9 if group else 3.05
		position_camera(game.player.position-Vector2(0,14),z,true)
		game.ecology_view.sync_actors(false);game.ecology_view.embedded_visual_tick(0.0)
		var sp:=focus_sprite(uid)
		if sp==null:invalid_shots+=1;continue
		var native_rect:Rect2=sp.global_transform*sp.get_rect()
		var native_extent:=maxf(native_rect.size.x,native_rect.size.y)
		# Small species get a true macro shot; large ones keep their body in frame.
		z=clampf((68.0 if group else 112.0)/maxf(12.0,native_extent),1.8 if group else 2.5,2.7 if group else 4.3)
		position_camera(sprite_world_center(sp),z,true)
		if not visible_subject(uid):invalid_shots+=1;continue
		focus_uid=uid;last_species=str(a.species_id);used.append(uid)
		if used.size()>maxi(6,peers.size()/2):used.pop_front()
		shot_group=group;shot_elapsed=0.0;shot_index+=1;shots+=1;checked_shots+=1;shot_zoom=z;aim_zoom=z
		if fade:
			if shot_tween!=null and shot_tween.is_running():shot_tween.kill()
			screen_fade.color.a=0.72;shot_tween=create_tween();shot_tween.tween_property(screen_fade,"color:a",0.0,0.52)
		print("TITLE_SHOT_VALID ",uid," ",a.species_id," ",p," zoom=",z," group=",group," visible=",visible_subject(uid))
		return
	# Never mark a failed or empty composition as an accepted shot. Retry from live bodies.
	focus_uid=prior;focus_retry=0.2
func _process(delta:float)->void:
	if not ready_for_view or entering:return
	shot_elapsed+=delta;focus_check_elapsed+=delta;focus_retry=maxf(0.0,focus_retry-delta)
	var w=game.ecology
	if not w.animals.has(focus_uid) or not eligible(w,w.animals[focus_uid]):
		if focus_retry<=0.0:choose_shot(true);focus_retry=0.3
		return
	var a:Dictionary=w.animals[focus_uid];var p:Vector2i=w.pos(a.cell)
	if not game.ecology_region_rect(game.map_id).has_point(p):choose_shot(true);return
	var sp:=focus_sprite(focus_uid)
	if sp==null:
		if focus_retry<=0.0:choose_shot(true);focus_retry=0.3
		return
	var at:=sprite_world_center(sp)
	game.cell=p;game.player.position=game.feet(p)
	if motion_enabled:aim_zoom=shot_zoom*(1.0+0.16*smoothstep(0.0,1.0,clampf((shot_elapsed-1.0)/7.0,0.0,1.0)))
	var z:=lerpf(game.camera.zoom.x,aim_zoom,1.0-exp(-delta*1.2))
	var target:=at-Vector2(get_viewport_rect().size.x*0.22,-get_viewport_rect().size.y*0.035)/z
	focus_point=focus_point.lerp(target,1.0-exp(-delta*5.0));position_camera(at,z,false)
	if focus_check_elapsed>=0.15:
		focus_check_elapsed=0.0
		if not visible_subject(focus_uid):
			position_camera(at,z,true)
			if not visible_subject(focus_uid):choose_shot(true);return
	if motion_enabled and shot_elapsed>10.0:choose_shot(true)
	for fx in ambience:
		fx.position=game.camera.get_screen_center_position();fx.emission_rect_extents=get_viewport_rect().size/(2.0*game.camera.zoom.x)
	if is_instance_valid(observation_lamp):
		observation_lamp.position=at;observation_lamp.enabled=not w.Climate.daylight(w)
	subject.text="关都 · "+w.Profiles.name_of(str(a.species_id))+(" · 群体观察" if shot_group else " · 生态特写")
func enter_game()->void:
	if entering:return
	entering=true;start_button.disabled=true;notice.text="正在进入正式世界…"
	if is_instance_valid(music):music.stop()
	if is_instance_valid(game):game.set_process(false)
	get_tree().change_scene_to_packed(FORMAL)
