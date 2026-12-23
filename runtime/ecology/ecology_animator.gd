extends RefCounted
## Shared renderer used by the living ecology and isolated gallery. No logic writes.
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Flight=preload("res://runtime/ecology/ecology_flight_space.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const Deform=preload("res://runtime/ecology/ecology_body_deform.gdshader")
const TribeMarker=preload("res://runtime/presentation/ecology_tribe_marker.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const SkillProgram=preload("res://runtime/ecology/ecology_skill_program.gd")
const BattleVFX=preload("res://runtime/ecology/ecology_battle_vfx.gd")
const ConstructView=preload("res://runtime/ecology/ecology_construct_view.gd")
const PlayerUI=preload("res://runtime/ecology/ecology_player_ui.gd")
var body:=Body.new()
var skill_atlas:=preload("res://runtime/ecology/ecology_skill_atlas.gd").new()
var textures:Dictionary={}
var tera_texture:Texture2D
var visual_world:RefCounted
const TERA_COLORS={"NORMAL":"d9d1bf","FIRE":"ff7444","WATER":"579dff","ELECTRIC":"ffdb48","GRASS":"75c75d","ICE":"a4f4ff","FIGHTING":"ce654e","POISON":"b46cde","GROUND":"c8a36c","FLYING":"a5b9ff","PSYCHIC":"ff78a8","BUG":"a8c748","ROCK":"bda879","GHOST":"9a83cf","DRAGON":"8c75ff","DARK":"77708b","STEEL":"b8d4df","FAIRY":"ffa3da","STELLAR":"d7fbff"}
const TeraTransform=preload("res://runtime/ecology/ecology_skill_transform.gd")
const SpecialBattle=preload("res://runtime/ecology/ecology_special_battle.gd")
const VisualScope=preload("res://runtime/ecology/ecology_visual_scope.gd")
var tera_crystal_cache:Dictionary={}
var max_glow_texture:GradientTexture2D
var max_cloud_material:ShaderMaterial
func tera_badge_texture(kind:String)->Texture2D:
	if not TERA_COLORS.has(kind):return null
	if not tera_crystal_cache.has(kind):
		var im:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/pokemon_art/items/"+kind+"TERASHARD.png"))
		if im!=null and not im.is_empty():tera_crystal_cache[kind]=ImageTexture.create_from_image(im)
		else:tera_crystal_cache[kind]=null
	return tera_crystal_cache[kind]
# Visual interpolation only: the authoritative swept body is admitted at its
# full scale before activation. A pooled/offscreen body joins silently.
func max_visual_scale(node:Node2D,a:Dictionary,delta:float,near:bool)->float:
	var target:=Profiles.Size.max_scale(a) if a.alive and a.hp>0 else 1.0
	# Ordinary visible bodies pay no transition update or per-frame writes.
	if not node.has_meta("max_visual_goal"):
		var seen:bool=node.get_meta("max_visual_seen",false)
		if near and not seen:node.set_meta("max_visual_seen",true)
		if target==1.0:return 1.0
		node.set_meta("max_visual_goal",1.0 if seen and near else target)
		node.set_meta("max_visual_value",1.0 if seen and near else target)
		node.set_meta("max_visual_left",0.0)
	if not near:
		node.set_meta("max_visual_goal",target);node.set_meta("max_visual_value",target)
		node.set_meta("max_visual_left",0.0)
		return target
	var old:float=node.get_meta("max_visual_value",target)
	if target!=float(node.get_meta("max_visual_goal",target)):
		node.set_meta("max_visual_goal",target);node.set_meta("max_visual_from",old)
		node.set_meta("max_visual_left",0.72)
		play_sound(node,"earth_contact",0.68 if target>old else 1.12,"ImpactSound","max_transition")
	var remaining:float=node.get_meta("max_visual_left",0.0)
	if remaining<=0.0:return target
	var left:=maxf(0.0,remaining-maxf(delta,0.0))
	node.set_meta("max_visual_left",left)
	var value:=lerpf(float(node.get_meta("max_visual_from",target)),target,smoothstep(0.0,1.0,1.0-left/0.72))
	node.set_meta("max_visual_value",value)
	return value
func sync_max_cloud(node:Node2D,s:Sprite2D,a:Dictionary,near:bool)->void:
	var cloud:Sprite2D=node.get_node_or_null("DynamaxCloud")
	var glow:PointLight2D=node.get_node_or_null("DynamaxGlow")
	var shown:float=node.get_meta("max_visual_value",1.0)
	var active:bool=near and particles_enabled and visual_world!=null and shown>1.01 and a.alive
	var alpha:=clampf((shown-1.0)/0.5,0.0,1.0)
	if not active:
		if cloud!=null:cloud.hide()
		if glow!=null:glow.enabled=false
		return
	var dims:=body.dimensions(s)
	var at:=s.position+Vector2(0,-dims.y-12.0)
	var span:=clampf(dims.x*1.25,36.0,180.0)
	if not VisualScope.intersects(node,node.to_global(at),Vector2(span,span*0.55)):
		if cloud!=null:cloud.hide()
		if glow!=null:glow.enabled=false
		return
	if cloud==null:
		cloud=Sprite2D.new();cloud.name="DynamaxCloud";cloud.z_index=4;cloud.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR;node.add_child(cloud)
		if max_cloud_material==null:max_cloud_material=ConstructView.material(Color("f338a4"))
		cloud.material=max_cloud_material
	if glow==null:
		if max_glow_texture==null:
			max_glow_texture=GradientTexture2D.new();max_glow_texture.width=128;max_glow_texture.height=128;max_glow_texture.fill=GradientTexture2D.FILL_RADIAL;max_glow_texture.fill_from=Vector2(0.5,0.5);max_glow_texture.fill_to=Vector2(1,0.5)
			var gradient:=Gradient.new();gradient.offsets=PackedFloat32Array([0.0,0.35,1.0]);gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0.6),Color(1,1,1,0)]);max_glow_texture.gradient=gradient
		glow=PointLight2D.new();glow.name="DynamaxGlow";glow.texture=max_glow_texture;glow.color=Color("ff65bc");glow.blend_mode=Light2D.BLEND_MODE_ADD;glow.range_z_min=-1024;glow.range_z_max=4;node.add_child(glow)
	glow.enabled=true;glow.position=at;glow.texture_scale=span/75.0;glow.energy=alpha*(1.35+0.15*sin(float(Time.get_ticks_msec())*0.004))
	if skill_atlas.apply_sprite(cloud,"VFX_SMOKE",int(Time.get_ticks_msec()/30),at,span,Vector2(1,0.42),0.0,0.88*alpha):
		cloud.modulate=Color(1.0,1.0,1.0,0.88*alpha)

# Shape swaps share one visual transition, including future native forms.
# The previous atlas is a render reference only; the model's body, ability
# and type have already been committed by the original combat owner.
func sync_form_transition(node:Node2D,s:Sprite2D,a:Dictionary,near:bool,delta:float)->void:
	var form:String=a.get("special_form_id","")
	var old_form:String=node.get_meta("form_visual_id","")
	var seen:bool=node.get_meta("form_visual_seen",false)
	var ghost:Sprite2D=node.get_node_or_null("BattleFormPrevious")
	var flare:Sprite2D=node.get_node_or_null("BattleFormFlare")
	if not near or not particles_enabled:
		if ghost!=null:ghost.hide()
		if flare!=null:flare.hide()
		if node.has_meta("form_visual_left"):node.remove_meta("form_visual_left")
		node.set_meta("form_visual_seen",false)
		node.set_meta("form_visual_id",form)
		return
	if seen and old_form!=form:
		var previous:Texture2D=node.get_meta("form_visual_atlas",null)
		if previous!=null and previous!=s.texture:
			if ghost==null:
				ghost=Sprite2D.new();ghost.name="BattleFormPrevious";ghost.hframes=4;ghost.vframes=4;node.add_child(ghost)
			if flare==null:
				flare=Sprite2D.new();flare.name="BattleFormFlare";flare.z_index=3;node.add_child(flare)
			ghost.texture=previous
			ghost.frame=int(node.get_meta("form_visual_frame",s.frame))
			ghost.offset=node.get_meta("form_visual_offset",s.offset)
			ghost.scale=node.get_meta("form_visual_scale",s.scale)
			ghost.rotation=s.rotation
			ghost.z_index=s.z_index
			node.set_meta("form_visual_left",0.62)
			# The original donor impact sound is a shared release cue, not
			# a fabricated claim of the original Mega-specific recording.
			play_sound(node,"impact",0.85 if form!="" else 1.2,"ImpactSound","battle_form_transition")
		node.set_meta("form_visual_id",form)
	if not seen:
		node.set_meta("form_visual_seen",true);node.set_meta("form_visual_id",form)
	var left:float=node.get_meta("form_visual_left",0.0)
	if left>0.0 and ghost!=null and flare!=null:
		left=maxf(0.0,left-maxf(delta,0.0))
		node.set_meta("form_visual_left",left)
		var progress:=1.0-left/0.62
		var blend:=smoothstep(0.10,0.60,progress)
		ghost.position=s.position
		ghost.modulate=Color(s.modulate.r,s.modulate.g,s.modulate.b,s.modulate.a*(1.0-blend))
		ghost.visible=blend<0.999
		s.modulate.a*=blend
		var dims:=body.dimensions(s)
		var at:=s.position+Vector2(0,-dims.y*0.5)
		var span:=clampf(maxf(dims.x,dims.y)*(1.0+progress),28.0,144.0)
		if left>0.0 and VisualScope.intersects(node,node.to_global(at),Vector2.ONE*span):
			skill_atlas.apply_sprite(flare,"VFX_RING" if progress<0.35 else "VFX_FLASH",int(progress*32),at,span,Vector2(1.0,0.85),progress*PI*0.5,sin(progress*PI))
		else:flare.hide()
		if left<=0.0:
			ghost.hide()
			node.remove_meta("form_visual_left")
	elif ghost!=null:
		ghost.hide()
		if flare!=null:flare.hide()
	# Only actors with an actual form or a previously observed form retain
	# the old visual sample. Ordinary bodies need a single initial sample
	# for a potential activation; update it on asset/frame changes.
	if not seen or old_form!=form or form!="" or node.get_meta("form_visual_frame",-1)!=s.frame or node.get_meta("form_visual_atlas",null)!=s.texture:
		node.set_meta("form_visual_atlas",s.texture)
		node.set_meta("form_visual_frame",s.frame)
		node.set_meta("form_visual_offset",s.offset)
		node.set_meta("form_visual_scale",s.scale)

func sync_tera(node:Node2D,a:Dictionary,near:bool)->void:
	var state:Dictionary=TeraTransform.tera_state(visual_world,a) if visual_world!=null and near and a.alive else {}
	var material:ShaderMaterial=node.get_node("Sprite").material
	var stamp:String=str(state.get("session",""))+":"+str(state.get("type","")) if not state.is_empty() else ""
	var previous:String=node.get_meta("tera_visual_stamp","")
	var badge:Sprite2D=node.get_node_or_null("TeraBadge")
	var fx:CPUParticles2D=node.get_node_or_null("TeraBurst")
	var transition:Sprite2D=node.get_node_or_null("TeraTransition")
	if not near:
		if badge!=null:badge.hide()
		if fx!=null:fx.emitting=false;fx.hide()
		node.set_meta("tera_visual_stamp","")
		node.set_meta("tera_seen",false)
		node.set_meta("tera_transition_left",0.0)
		if transition!=null:transition.hide()
		material.set_shader_parameter("tera_strength",0.0)
		return
	if stamp==previous:return
	if badge==null and not stamp.is_empty():
		badge=Sprite2D.new();badge.name="TeraBadge";badge.scale=Vector2.ONE*0.42;badge.z_index=4;node.add_child(badge)
	if badge!=null:
		if not stamp.is_empty():
			var kind:=str(state.get("type","")).to_upper()
			badge.texture=tera_badge_texture(kind)
			badge.scale=Vector2.ONE*0.85
		badge.visible=not stamp.is_empty() and badge.texture!=null
	if particles_enabled and node.get_meta("tera_seen",false) and badge!=null:
		if fx==null:
			fx=CPUParticles2D.new();fx.name="TeraBurst";fx.amount=12;fx.one_shot=true;fx.lifetime=0.6;fx.explosiveness=1.0;fx.gravity=Vector2(0,30);fx.direction=Vector2.UP;fx.spread=180;fx.initial_velocity_min=20;fx.initial_velocity_max=65;fx.scale_amount_min=0.18;fx.scale_amount_max=0.35;fx.emitting=false;node.add_child(fx)
		fx.texture=skill_atlas.frame("ICE",0);fx.position=badge.position;fx.show();fx.restart();fx.emitting=true
		node.set_meta("tera_burst_left",0.65)
		if transition==null:
			transition=Sprite2D.new();transition.name="TeraTransition";transition.z_index=3;node.add_child(transition)
		node.set_meta("tera_transition_left",0.65)
		node.set_meta("tera_transition_ending",stamp.is_empty())
		node.set_meta("tera_transition_from",float(material.get_shader_parameter("tera_strength")))
	node.set_meta("tera_visual_stamp",stamp)
	if not node.get_meta("tera_seen",false) or not particles_enabled:
		node.set_meta("tera_transition_left",0.0)
		material.set_shader_parameter("tera_strength",0.0 if stamp.is_empty() else 0.78)
	if stamp.is_empty():return
	if tera_texture==null:
		var im:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/ecology/data/tera_pattern.png"))
		if im!=null and not im.is_empty():tera_texture=ImageTexture.create_from_image(im)
	material.set_shader_parameter("tera_pattern",tera_texture)
	material.set_shader_parameter("tera_color",Color(TERA_COLORS.get(str(state.get("type","")).to_upper(),"d7fbff")))
	# New visible actors consume existing state silently rather than replaying a burst.
	if node.get_meta("tera_seen",false):play_sound(node,"tera_activate",1.0)

var particles_enabled:=true
var sounds_enabled:=true
var sound_cache:Dictionary={}
var audio_last:Dictionary={}
var particle_textures:Dictionary={}
var shell_textures:Dictionary={}
var prey_textures:Dictionary={}
var shape_part_textures:Dictionary={}
func prey_texture(id:String)->Texture2D:
	if id=="": return null
	if prey_textures.has(id): return prey_textures[id]
	var base:=texture(id)
	if base==null: return null
	var im:=base.get_image(); var frame:=im.get_region(Rect2i(0,0,base.get_width()/4,base.get_height()/4))
	prey_textures[id]=ImageTexture.create_from_image(frame.get_region(frame.get_used_rect()))
	return prey_textures[id]
func texture(id:String)->Texture2D:
	if not textures.has(id):
		var im:=Image.new()
		var path:="res://runtime/ecology/data/"+Profiles.asset_group(id)+id+".png"
		if FileAccess.file_exists(path):
			if im.load(ProjectSettings.globalize_path(path))!=OK: return null
		else:
			var text:=FileAccess.get_file_as_string("res://runtime/ecology/data/"+id+".b64.txt").replace("\n","").replace("\r","").strip_edges()
			if text.is_empty() or im.load_png_from_buffer(Marshalls.base64_to_raw(text))!=OK: return null
		textures[id]=ImageTexture.create_from_image(im)
	return textures[id]
func line(parent:Node,name:String,color:Color,width:float)->Line2D:
	var l:=Line2D.new(); l.name=name; l.default_color=color; l.width=width; l.antialiased=false; l.hide(); parent.add_child(l); return l
func particle_texture(kind:String)->Texture2D:
	if kind not in ["dust","leaf","spark"]: return null
	if particle_textures.has(kind): return particle_textures[kind]
	var im:=texture("leaf_fx" if kind=="leaf" else "overworld_action_fx").get_image()
	var rect:=Rect2i(0,192,192,192) if kind=="leaf" else Rect2i(384,192,192,192) if kind=="spark" else Rect2i(0,0,192,192)
	var frame:=im.get_region(rect); var crop:=frame.get_used_rect()
	particle_textures[kind]=ImageTexture.create_from_image(frame.get_region(crop))
	return particle_textures[kind]
func make(a:Dictionary)->Node2D:
	var node:=Node2D.new(); node.name=str(a.uid).replace(":","_")
	var shadow:=Polygon2D.new(); shadow.name="GroundShadow"; shadow.color=Color(0.08,0.14,0.12,0.25); node.add_child(shadow)
	var s:=Sprite2D.new(); s.name="Sprite"; s.hframes=4; s.vframes=4; s.texture=texture("egg" if a.is_egg else Profiles.asset(a)); s.offset=Vector2(0,-20); node.add_child(s)
	var crown:=TribeMarker.new(); crown.name="TribeLeaderMarker"; node.add_child(crown)
	var material:=ShaderMaterial.new(); material.shader=Deform; s.material=material
	reset_deform(s)
	for part in ["ShellLeft","ShellRight"]:
		var shell:=Sprite2D.new(); shell.name=part; shell.z_index=1; shell.hide(); node.add_child(shell)
	var carried:=Sprite2D.new(); carried.name="CarriedLeaf"; carried.texture=particle_texture("leaf"); carried.scale=Vector2.ONE*0.55; carried.hide(); node.add_child(carried)
	var food:=Sprite2D.new(); food.name="FoodLeaf"; food.texture=particle_texture("leaf"); food.hide(); node.add_child(food)
	line(node,"MouthContact",Color("657449"),1.2)
	var fx:=CPUParticles2D.new(); fx.name="ActionParticles"; fx.emitting=false; fx.amount=9; fx.lifetime=0.45; fx.one_shot=true; fx.explosiveness=0.8; fx.gravity=Vector2(0,25); fx.direction=Vector2(0,-1); fx.spread=80; fx.initial_velocity_min=15; fx.initial_velocity_max=36; fx.scale_amount_min=1; fx.scale_amount_max=2; node.add_child(fx)
	var glow:=Sprite2D.new(); glow.name="SkillGlow"; glow.texture=particle_texture("spark"); glow.z_index=1; glow.hide(); node.add_child(glow)
	for name in ["SkillNet","SkillNetB","SkillNetC","SkillBind","SkillShield","SkillMix0A","SkillMix0B","SkillMix1A","SkillMix1B","SkillMix2A","SkillMix2B","SkillWave","SkillImpact","SkillImpactMix"]:
		var net:=Sprite2D.new(); net.name=name; net.texture=texture("skill_net"); net.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR; net.z_index=2; net.hide(); node.add_child(net)
	for name in ["ChargeVFXAnchor","ReleaseVFXAnchor","StatusVFXAnchor"]:
		var anchor:=Node2D.new(); anchor.name=name; node.add_child(anchor)
	var seq:=Sprite2D.new(); seq.name="GroomSequence"; seq.texture=texture("overworld_action_fx"); seq.hframes=4; seq.vframes=2; seq.frame=6; seq.z_index=2; seq.hide(); node.add_child(seq)
	var symbol:=Label.new(); symbol.name="SleepSymbol"; symbol.text="zZ"; symbol.add_theme_font_size_override("font_size",14); symbol.add_theme_color_override("font_color",Color("e9f6ff")); symbol.add_theme_color_override("font_outline_color",Color("28434a")); symbol.add_theme_constant_override("outline_size",3); symbol.mouse_filter=Control.MOUSE_FILTER_IGNORE; symbol.hide(); node.add_child(symbol)
	line(node,"Ripple",Color("91e1ee"),1.5); line(node,"Silk",Color("fff6da"),1.6); line(node,"Impact",Color("fff4db"),3.0)
	var hit:=CPUParticles2D.new(); hit.name="MaterialHit"; hit.emitting=false; hit.one_shot=true; hit.lifetime=0.65; hit.explosiveness=1.0; hit.gravity=Vector2(0,95); hit.spread=55; hit.initial_velocity_min=25; hit.initial_velocity_max=85; hit.scale_amount_min=1.0; hit.scale_amount_max=3.0; node.add_child(hit)
	line(node,"HitArc",Color("fff3d2"),2.5)
	line(node,"BattleCue",Color("c9e6df"),2.0)
	line(node,"VoiceWave",Color("f8eed4"),1.5)
	line(node,"WoundMark",Color("9c7960"),1.4)
	line(node,"CompetitiveTrailA",Color("d9f5ec"),1.6)
	line(node,"CompetitiveTrailB",Color("d9f5ec"),1.6)
	line(node,"HealthTrack",Color("282c31"),4.0).z_index=5
	line(node,"HealthFill",Color("72d477"),2.0).z_index=6
	line(node,"StaminaTrack",Color("233b40"),4.0).z_index=5
	line(node,"StaminaFill",Color("75cddd"),2.0).z_index=6
	var sound:=AudioStreamPlayer2D.new(); sound.name="ActionSound"; sound.volume_db=-22; sound.max_distance=340; node.add_child(sound)
	var impact_sound:=AudioStreamPlayer2D.new(); impact_sound.name="ImpactSound"; impact_sound.volume_db=-20; impact_sound.max_distance=340; node.add_child(impact_sound)
	node.set_meta("activity",""); node.set_meta("action_age",0.0); node.set_meta("burst_cycle",-1); node.set_meta("phase","prepare"); node.set_meta("interruptions",0)
	return node
func hp_strip(node:Node2D,name:String)->Sprite2D:
	var strip:Sprite2D=node.get_node_or_null(name)
	if strip==null:
		strip=Sprite2D.new();strip.name=name;strip.texture=PlayerUI.texture("hp");strip.region_enabled=true;strip.centered=false;strip.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;strip.scale=Vector2(0.25,0.50);strip.z_index=7;node.add_child(strip)
	return strip
func hp_texture_update(node:Node2D,ratio:float,y:float,delta:float,show_bar:bool)->void:
	if not show_bar:
		for name in ["NativeHP","NativeHPTrail"]:
			var s:Node2D=node.get_node_or_null(name)
			if s!=null:s.hide()
		for key in ["hp_visual_ratio","hp_visual_target","hp_visual_delay"]:
			if node.has_meta(key):node.remove_meta(key)
		return
	var fill:=hp_strip(node,"NativeHP");var trail:=hp_strip(node,"NativeHPTrail")
	trail.z_index=6
	var last:float=node.get_meta("hp_visual_ratio",ratio)
	var previous:float=node.get_meta("hp_visual_target",ratio)
	if ratio<previous:node.set_meta("hp_visual_delay",0.18)
	var delay:float=maxf(0.0,float(node.get_meta("hp_visual_delay",0.0))-delta)
	node.set_meta("hp_visual_delay",delay);node.set_meta("hp_visual_target",ratio)
	last=maxf(ratio,last) if delay>0.0 else move_toward(last,ratio,delta*1.8)
	node.set_meta("hp_visual_ratio",last)
	fill.region_rect=Rect2(0,0 if ratio>0.5 else 6 if ratio>0.2 else 12,maxf(1.0,96.0*ratio),6)
	trail.region_rect=Rect2(0,6,maxf(1.0,96.0*last),6)
	fill.position=Vector2(-12,y-1.5);trail.position=fill.position
	fill.visible=ratio>0.0;trail.visible=last>ratio+0.004;trail.modulate=Color(1,1,1,0.8)
func reset_deform(s:Sprite2D)->void:
	var material:=s.material as ShaderMaterial
	material.set_shader_parameter("side_view",1.0)
	material.set_shader_parameter("amplitude",0.0)
	material.set_shader_parameter("wave",0.0)
	material.set_shader_parameter("wing_flex",0.0)
	material.set_shader_parameter("facing_sign",1.0)
	material.set_shader_parameter("crawl_compress",0.0)
	material.set_shader_parameter("crawl_arch",0.0)
	material.set_shader_parameter("head_pitch",0.0)
	material.set_shader_parameter("hit_flash",0.0)
	material.set_shader_parameter("tera_strength",0.0)
func reset(node:Node2D,a:Dictionary)->void:
	ConstructView.clear_parts(node)
	# A pooled node is only presentation. Clear all previous UID state and FX.
	for k in node.get_meta_list(): node.remove_meta(k)
	node.get_node("TribeLeaderMarker").update_role(false,"",false);node.get_node("TribeLeaderMarker").hide()
	for name in ["NativeHP","NativeHPTrail","NativeSP"]:
		var strip:Node2D=node.get_node_or_null(name)
		if strip!=null:strip.hide()
	node.name=str(a.uid).replace(":","_")
	node.set_meta("activity",""); node.set_meta("action_age",0.0); node.set_meta("burst_cycle",-1); node.set_meta("phase","prepare"); node.set_meta("interruptions",0)
	var s:Sprite2D=node.get_node("Sprite"); s.texture=texture("egg" if a.is_egg else Profiles.asset(a)); s.frame=0; s.position=Vector2.ZERO; s.rotation=0; s.scale=Vector2.ONE; s.offset=Vector2(0,-20); s.modulate=Color.WHITE;s.z_index=0
	reset_deform(s)
	var max_glow:PointLight2D=node.get_node_or_null("DynamaxGlow")
	if max_glow!=null:max_glow.enabled=false
	for part in ["TeraBadge","TeraBurst","TeraTransition","DynamaxCloud","BattleFormPrevious","BattleFormFlare"]:
		var effect:Node2D=node.get_node_or_null(part)
		if effect!=null:
			effect.hide()
			if effect is CPUParticles2D:effect.emitting=false
	node.get_node("ActionParticles").emitting=false; node.get_node("MaterialHit").emitting=false; node.get_node("ActionSound").stop()
	node.get_node("ImpactSound").stop()
	for anchor in node.get_children():
		var fx=anchor.get_node_or_null("BattleVFX")
		if fx!=null: fx.stop()
	for name in ["SkillGlow","SkillNet","SkillNetB","SkillNetC","SkillBind","SkillShield","SkillMix0A","SkillMix0B","SkillMix1A","SkillMix1B","SkillMix2A","SkillMix2B","SkillWave","SkillImpact","SkillImpactMix","GroomSequence","SleepSymbol","Ripple","Silk","Impact","HitArc","ShellLeft","ShellRight","CarriedLeaf","FoodLeaf","MouthContact","BattleCue","VoiceWave","WoundMark","CompetitiveTrailA","CompetitiveTrailB","StaminaTrack","StaminaFill","HealthTrack","HealthFill"]: node.get_node(name).hide()
	var names:=lane_names()
	for i in range(3,names.size()):
		for extra in [names[i],"SkillMix%dA"%i,"SkillMix%dB"%i]:
			if node.has_node(extra): node.get_node(extra).hide()
func lane_names()->Array[String]:
	var names:Array[String]=["SkillNet","SkillNetB","SkillNetC","SkillNetD","SkillNetE","SkillNetF"]
	for i in range(6,SkillProgram.Delivery.MAX_BRANCHES): names.append("SkillLane%d"%i)
	return names
func shell_parts(old:Texture2D,frame:int)->Array:
	var key:=str(old.get_instance_id())+":"+str(frame)
	if shell_textures.has(key): return shell_textures[key]
	var cell:=Vector2(old.get_width()/4.0,old.get_height()/4.0); var b:=body.bounds(old,frame)
	var top_left:=Vector2(frame%4,frame/4)*cell+b.position+cell*0.5
	var half:=floorf(b.size.x/2.0); var out:Array=[]
	for side in range(2):
		var tex:=AtlasTexture.new(); tex.atlas=old
		tex.region=Rect2(top_left+Vector2(half*side,0),Vector2(half if side==0 else b.size.x-half,b.size.y)); tex.filter_clip=true
		out.append(tex)
	shell_textures[key]=out; return out
func update_shell(node:Node2D,age:float,near:bool)->void:
	var left:Sprite2D=node.get_node("ShellLeft"); var right:Sprite2D=node.get_node("ShellRight")
	left.hide(); right.hide()
	if not near or not node.has_meta("previous_texture") or age<0.35 or age>0.95: return
	var tex:Texture2D=node.get_meta("previous_texture"); var frame:int=int(node.get_meta("previous_frame",0))
	var pieces:=shell_parts(tex,frame); var scale_factor:float=float(node.get_meta("previous_scale",1.0))
	var origin:Vector2=node.to_local(node.get_meta("previous_origin",node.global_position))
	var bounds:=body.bounds(tex,frame); var t:=clampf((age-0.35)/0.6,0.0,1.0)
	for i in range(2):
		var shell:Sprite2D=left if i==0 else right; var sign_x:float=-1.0 if i==0 else 1.0
		shell.texture=pieces[i]; shell.scale=Vector2.ONE*scale_factor
		shell.position=origin+Vector2(sign_x*(bounds.size.x*scale_factor*0.25+18*t),-bounds.size.y*scale_factor*0.5-12*sin(t*PI)+7*t)
		shell.rotation=sign_x*(0.15+1.1*t); shell.modulate=Color(1,1,1,1.0-t*t); shell.show()
func ring(center:Vector2,rx:float,ry:float)->PackedVector2Array:
	var pts:=PackedVector2Array()
	for i in range(25): pts.append(center+Vector2(cos(i*TAU/24.0)*rx,sin(i*TAU/24.0)*ry))
	return pts
const DAMAGE_COLORS={"NORMAL":"fff4de","FIGHTING":"ff8f73","FIRE":"ff8c50","WATER":"73caff","ELECTRIC":"ffe45f","GRASS":"9bef81","ICE":"a6edff","POISON":"d69cff","GROUND":"e3b77d","FLYING":"b6dcff","PSYCHIC":"ffa8e0","BUG":"d3e878","ROCK":"e1cb9b","GHOST":"bba6ff","DRAGON":"9faaff","DARK":"c4b5d0","STEEL":"d2e2ea","FAIRY":"ffbfe9"}
func floating_damage(node:Node2D,a:Dictionary,amount:int,element:String)->void:
	if amount<=0 or not node.is_inside_tree() or not is_instance_valid(node.get_parent()): return
	var sprite:Sprite2D=node.get_node("Sprite")
	var start:=node.to_global(body.anchor(sprite,a,"hit"))+Vector2(float(posmod(int(node.get_meta("hit_visual_serial",0)),3)-1)*6,-8)
	floating_damage_at(node.get_parent(),start,amount,element)
func floating_damage_at(parent:Node2D,start:Vector2,amount:float,element:String)->void:
	if amount<=0 or not is_instance_valid(parent) or not parent.is_inside_tree():return
	var label:=Label.new(); label.name="DamageNumber"; label.text=str(int(amount)) if is_equal_approx(amount,roundf(amount)) else "%.1f"%amount
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE; label.z_index=20
	label.set_meta("damage_amount",amount);label.set_meta("damage_element",element)
	label.add_theme_font_size_override("font_size",12)
	label.add_theme_color_override("font_color",Color(DAMAGE_COLORS.get(element,"fff4de")))
	label.add_theme_color_override("font_outline_color",Color("24202b")); label.add_theme_constant_override("outline_size",3)
	# Independent world-space label: survives containment, actor pooling and
	# movement. Every real hit gets exactly one label.
	parent.add_child(label)
	label.global_position=start-Vector2(label.get_minimum_size().x*0.5,8)
	label.pivot_offset=label.get_minimum_size()*0.5
	label.scale=Vector2.ONE*0.72
	var tween:=label.create_tween().set_parallel(true)
	tween.tween_property(label,"global_position",label.global_position+Vector2(0,-28),0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label,"scale",Vector2.ONE*1.18,0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label,"modulate:a",0.0,0.55).set_delay(0.30)
	tween.chain().tween_callback(label.queue_free)
func damage_feedback(node:Node2D,a:Dictionary,from:Vector2,amount:int,fatal:bool,move:String="",program:Dictionary={})->void:
	# This path is called only from the world's actual damage receipt.
	var s:Sprite2D=node.get_node("Sprite"); var center:=body.anchor(s,a,"hit")
	var direction:Vector2=(node.global_position-from).normalized()
	if direction.is_zero_approx(): direction=Vector2.RIGHT
	node.set_meta("hit_direction",direction)
	var hit_kind:String=SkillProgram.FORMS.get(move,"")
	var element:String="FIGHTING" if hit_kind in ["part_contact","body_contact"] else "NORMAL"
	var types:=skill_atlas.ordered(program)
	if not types.is_empty(): element=types[0]
	if types.size()>1: node.set_meta("hit_secondary_element",types[1])
	elif node.has_meta("hit_secondary_element"): node.remove_meta("hit_secondary_element")
	node.set_meta("hit_element",element)
	floating_damage(node,a,amount,element)
	var hit_program:Dictionary=program if not program.is_empty() else {"base":move,"carrier":hit_kind,"mix":{element:100}}
	node.set_meta("hit_program",hit_program)
	var contact_hit:bool=BattleVFX.contact(hit_program)
	node.set_meta("hit_power",clampf(0.9+float(amount)/maxf(1.0,float(a.get("max_hp",a.get("hp",1))))*1.8+(0.4 if fatal else 0.0),1.0,2.1))
	node.set_meta("hit_visual_serial",int(node.get_meta("hit_visual_serial",0))+1)
	var hit:CPUParticles2D=node.get_node("MaterialHit")
	hit.position=center; hit.direction=direction
	var material:String=Body.TEMPLATES[Profiles.get_profile(a).body].material
	hit.color=Color("c8b765") if fatal and material=="organic" else Color("e9d6a7") if move!="" else Color("b6b1a4")
	if float(a.get("bleeding",0))>0 and material=="organic": hit.color=Color("a99a53")
	hit.amount=5 if contact_hit else mini(24,10+amount) if fatal else mini(14,5+amount)
	hit.lifetime=0.18 if contact_hit else 0.40
	hit.initial_velocity_min=12.0 if contact_hit else 25.0;hit.initial_velocity_max=36.0 if contact_hit else 65.0
	hit.texture=skill_atlas.frame("VFX_SPARK" if contact_hit else element,0) if move!="" else null
	# Texture pixels are not particle pixels: a full sprite at 1x was
	# covering the entire struck creature in the formal scene.
	var extent:float=maxf(hit.texture.get_width(),hit.texture.get_height()) if hit.texture!=null else 1.0
	hit.scale_amount_min=(1.5 if contact_hit else 3.0)/extent; hit.scale_amount_max=(3.0 if contact_hit else 6.0)/extent
	preload("res://runtime/ecology/ecology_orbit_particles.gd").pulse(hit); hit.emitting=particles_enabled
	var arc:Line2D=node.get_node("HitArc")
	var perpendicular:=direction.orthogonal()
	var radius:=clampf(body.dimensions(s).x*0.30,5.0,10.0)
	arc.width=1.5; arc.points=PackedVector2Array([center-direction*radius*0.65-perpendicular*radius,center+direction*radius*0.65,center-direction*radius*0.25+perpendicular*radius])
	node.set_meta("hit_remaining",0.22 if contact_hit else 0.38); node.set_meta("hit_pose_remaining",0.6); arc.show()
	play_sound(node,"impact",1.0,"ImpactSound")
func cue_attack(node:Node2D,action:String,target:Vector2,move:String,effect:String)->void:
	node.set_meta("battle_pose",action); node.set_meta("battle_remaining",0.42 if action=="throw" else 0.80)
	node.set_meta("battle_target",target); node.set_meta("battle_move",move); node.set_meta("battle_effect",effect)
	node.set_meta("desired",""); node.set_meta("activity","")
func cue_hit(node:Node2D,data:Dictionary,source:Vector2,delay:float=0.30)->void:
	if node.has_meta("battle_pose"): node.remove_meta("battle_pose")
	node.set_meta("pending_hit",{"delay":delay,"source":source,"amount":int(data.amount),"fatal":bool(data.fatal),"move":str(data.get("move",""))})
func cue_reaction(node:Node2D,action:String,delay:float=0.0)->void:
	if action not in ["greet","happy","sad","flinch","startle"]: return
	node.set_meta("reaction",{"action":action,"delay":delay,"left":float(Actions.clip_for(action)[0])})
func action_for(a:Dictionary)->String:
	if not a.alive: return "dead"
	if a.is_egg: return "egg"
	if int(a.hp)==0: return "knockdown"
	if a.activity=="rest" and (a.energy<45 or a.sleep_pressure>65): return "tired"
	if a.activity=="rest" and Injury.needs_rest(a): return "tired"
	if Profiles.rodent(a):
		if a.activity=="eat_seed": return "rodent_nibble"
		if a.activity in ["crawl","leaf_carry"] and (a.has("cave_food") or a.has("meat_carry") or a.has("material_carry")): return "rodent_carry"
	return str(a.activity)
func change(node:Node2D,a:Dictionary,transition:bool=false,near:bool=true)->void:
	var desired:=action_for(a); var action:=desired; var s:Sprite2D=node.get_node("Sprite")
	if desired not in ["hatch","emerge"] and node.has_meta("stage_settled"): node.remove_meta("stage_settled")
	if desired==node.get_meta("stage_settled",""): desired="rest"
	if bool(node.get_meta("arrival_climb",false)):
		var motion:Variant=node.get_meta("motion",null)
		if a.alive and a.hp>0 and a.attached!="" and motion is Tween and motion.is_running(): desired="climb"
		else: node.set_meta("arrival_climb",false)
	if not a.alive:
		for k in ["battle_pose","pending_hit","transition"]:
			if node.has_meta(k): node.remove_meta(k)
		desired="corpse" if node.get_meta("corpse_settled",false) else "dead"
	elif node.has_meta("pending_hit"): desired="game_ready"
	elif node.has_meta("battle_pose"): desired=str(node.get_meta("battle_pose"))
	elif desired=="hurt" and a.has("last_hit_minute") and float(node.get_meta("hit_pose_remaining",0.0))<=0: desired="tired" if Injury.needs_rest(a) else "rest"
	elif a.has("battle_action_minute") and desired in ["lunge","bite","gust","guard","silk_cast"]: desired="game_ready"
	elif node.has_meta("reaction") and float(node.get_meta("reaction").delay)<=0 and (desired in ["rest","chat","companion","game_ready","dance","aerial_show","watch","happy","greet"] or (a.get("leisure_id","")=="" and desired in ["chase","race_run","race_fly","game_found","leaf_receive","formation_fly","stretch","roll","jump","look","listen","sniff","play_leaf","leaf_pass","splash"])):
		desired=str(node.get_meta("reaction").action)
	if a.alive and a.hp>0 and node.get_meta("rt_phase","")!="":
		desired="hurt" if int(node.get_meta("rt_stun",0))>0 else (str(a.activity) if a.activity in ["dive","bite","slash","guard","gust","silk_cast","call"] else "lunge") if node.get_meta("rt_phase")=="dash" else "game_ready" if node.get_meta("rt_phase")=="windup" else str(a.activity)
	var route:Dictionary=a.get("rt_space",{})
	var was_route:bool=node.get_meta("continuous_space_pose",false)
	node.set_meta("continuous_space_pose",not route.is_empty())
	if a.alive and a.hp>0 and not route.is_empty():
		desired="crawl" if route.action=="climb" and float(route.point[2])==0.0 and float(route.route[int(route.leg)][2])==0.0 else route.action
		if route.action in ["drink_approach","food_approach"]: desired="crawl"
		elif Profiles.flies(a) and route.action!="hop":
			var z:float=float(route.point[2]); var dest:float=float(route.from[2] if route.returning else route.to[2]); var origin:float=float(route.to[2] if route.returning else route.from[2])
			desired="crawl" if z<=0.001 and dest<=0.001 and origin<=0.001 else "takeoff" if origin<=0.001 and z<12.0 and dest>0.0 else "land" if dest<=0.001 and z<12.0 and origin>0.0 else str(a.activity) if a.activity in ["glide","dive","pull_up","bank_turn","land","formation_fly","race_fly","chase"] else "fly"
	if not route.is_empty() or was_route:
		transition=false
		if node.has_meta("transition"): node.remove_meta("transition")
	action=desired
	var in_air:=Profiles.airborne(a)
	var previous:String=node.get_meta("desired","")
	var air_changed:bool=Profiles.flies(a) and bool(node.get_meta("airborne",false))!=in_air
	if transition and near and previous!="" and a.alive and a.hp>0 and not a.is_egg and desired not in ["hatch","emerge","hurt","knockdown","dead"] and (air_changed or (previous=="sleep" and desired!="sleep")):
		action="wake" if previous=="sleep" and desired!="sleep" else "takeoff" if in_air else "land"
		node.set_meta("transition",action); node.set_meta("desired",desired)
	elif node.get_meta("desired","")==desired and node.has_meta("transition"):
		action=str(node.get_meta("transition"))
	elif node.get_meta("desired","")!=desired:
		if node.has_meta("transition"): node.remove_meta("transition")
		if transition and near and previous!="" and a.alive and a.hp>0 and not a.is_egg and desired not in ["hatch","emerge","hurt","knockdown","dead"]:
			if previous=="sleep" and desired!="sleep": action="wake"
			elif Profiles.flies(a) and bool(node.get_meta("airborne",false))!=in_air: action="takeoff" if in_air else "land"
			if action!=desired: node.set_meta("transition",action)
		node.set_meta("desired",desired)
	node.set_meta("airborne",in_air)
	var next:=texture("egg" if a.is_egg else Profiles.asset(a))
	if next!=null and s.texture!=next and node.get_meta("asset_key","")!=("egg" if a.is_egg else Profiles.asset(a)):
		if action in ["emerge","hatch"]:
			node.set_meta("previous_texture",s.texture); node.set_meta("previous_frame",s.frame)
			node.set_meta("previous_scale",(1.0 if action=="hatch" else 0.72)*Profiles.Size.scale(a))
			node.set_meta("previous_origin",node.get_meta("evolution_origin",node.global_position))
			node.set_meta("stage_transition",action)
		s.texture=next
	if node.has_meta("stage_transition"):
		if not a.alive or a.hp<=0 or desired=="hurt": node.remove_meta("stage_transition")
		else: action=str(node.get_meta("stage_transition"))
	node.set_meta("asset_key","egg" if a.is_egg else Profiles.asset(a))
	if node.get_meta("activity")!=action:
		# Interruption must clear the visible object immediately, even if
		# playback is paused or the renderer has not reached its next frame.
		node.get_node("FoodLeaf").hide()
		node.get_node("MouthContact").hide()
		if node.has_meta("food_receipt") and action not in ["eat_meat","eat_leaf","eat_seed","rodent_nibble","feed_chick","nectar","drink","eat_waste","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","climb","land"]:
			node.remove_meta("food_receipt")
			if node.has_meta("food_anchor"): node.remove_meta("food_anchor")
		if action not in ["emerge","hatch"] and node.has_meta("previous_texture"):
			node.remove_meta("previous_texture"); s.texture=next
		if node.get_meta("phase") == "execute": node.set_meta("interruptions",int(node.get_meta("interruptions"))+1)
		node.set_meta("activity",action); node.set_meta("action_age",float(posmod(hash(a.uid),180))/1000.0 if action in ["dance","aerial_show","courtship","companion"] else 0.0); node.set_meta("burst_cycle",-1); node.set_meta("phase","prepare")
		node.set_meta("groom_burst",-1)
		if node.has_meta("sound_action"): node.remove_meta("sound_action")
		var fx:CPUParticles2D=node.get_node("ActionParticles"); fx.emitting=false
		node.get_node("ActionSound").stop()
		if near and action not in ["call","answer"]: burst(node,a,action,0)
func play_sound(node:Node2D,key:String,pitch:float,channel:String="ActionSound",event_class:String="")->bool:
	if not sounds_enabled: return false
	var now:=Time.get_ticks_msec()
	var cooldown_key:String=key if event_class=="" else event_class+":"+key
	if now-int(audio_last.get(cooldown_key,-5000))<600: return false
	if not sound_cache.has(key):
		var folder:String=Profiles.asset_group(key.trim_prefix("cry_")) if key.begins_with("cry_") else ""
		var base:="res://runtime/ecology/data/"+folder+"se_"+key
		if FileAccess.file_exists(base+".ogg"):
			sound_cache[key]=AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(base+".ogg"))
		elif FileAccess.file_exists(base+".wav"):
			sound_cache[key]=AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(base+".wav"))
		else: return false
	var player:AudioStreamPlayer2D=node.get_node(channel); player.stream=sound_cache[key]
	if player.stream==null: return false
	player.pitch_scale=pitch; player.play(); audio_last[cooldown_key]=now
	return true
func action_sound_key(a:Dictionary,action:String,receipt:Dictionary={}) -> String:
	if action in ["call","answer","solo_call","alarm_call","chick_beg"]: return "cry_"+str(a.species_id)
	if action in ["rest","sleep","pupa","pupa_rest","fly","crawl","corpse","egg","watch","listen","pond_watch","dawn_watch","branch_rest","absorb_root_light"]: return ""
	if action in ["drink","nectar"]: return "sip_contact"
	if action in ["swim","water_dive","play_water","bathe","splash"]: return "water"
	if action in ["burrow_dig","rock_climb","dust_bath"]: return "earth_contact"
	if action=="hop": return "leap"
	if action=="eat_waste": return "chew_contact"
	if action=="absorb_charge": return "skill_ELECTRIC"
	if action=="absorb_life_energy": return "dream_contact"
	if action=="absorb_gas": return "air"
	if action in ["eat_seed","rodent_nibble"] and receipt.get("data",{}).get("source_kind","")=="fruit": return "fruit_contact"
	if action in ["eat_seed","rodent_nibble"]: return "chew_contact"
	if action in ["eat_leaf","eat_seed","rodent_nibble","play_leaf","leaf_push","leaf_toss","leaf_pick","leaf_balance","leaf_carry","nest_deposit","leaf_pass","leaf_receive","hide","groom","beak_rub","climb","branch_step","nest_build"]: return "foliage_contact"
	if action=="absorb_fruit": return "fruit_contact"
	if action=="eat_meat": return "bite_contact"
	if action=="feed_chick":
		return "water" if receipt.get("data",{}).get("kind","")=="water" else "bite_contact" if receipt.get("data",{}).get("meat",false) else "foliage_contact"
	var effect:String=Actions.clip_for(action)[2]
	return effect if effect in ["air","impact","water"] else ""
func burst(node:Node2D,a:Dictionary,action:String,cycle:int)->void:
	if action not in Actions.action_ids(): return
	if Body.uses_ground_gait(str(Profiles.get_profile(a).body),action) and float(node.get_meta("gait_quiet",0.12))>=0.10: return
	var clip:Array=Actions.clip_for(action); var fx:CPUParticles2D=node.get_node("ActionParticles")
	var key:=action_sound_key(a,action,node.get_meta("food_receipt",{}))
	if int(clip[3])<=0:
		if key!="" and play_sound(node,key,1.12 if action=="chick_beg" else 0.94): node.set_meta("sound_action",action)
		node.set_meta("burst_cycle",cycle)
		return
	if clip[2]=="impact" and (node.get_meta("rt_phase","")!="" or node.has_meta("battle_pose") or a.has("battle_action_minute") or (action=="hurt" and node.has_meta("hit_direction"))): return
	var s:Sprite2D=node.get_node("Sprite"); fx.position=body.anchor(s,a,str(clip[1])); fx.color=Color(Actions.COLORS.get(clip[2],"dddac9")); fx.amount=int(clip[3])
	if action in ["lunge","slash","fatal_hit"]: fx.color=Color("f5e2bc")
	fx.texture=particle_texture(str(clip[2]))
	if fx.texture!=null:
		fx.scale_amount_min=0.22 if action=="groom" else 0.30; fx.scale_amount_max=0.42 if action=="groom" else 0.60; fx.color=Color.WHITE
	else:
		fx.scale_amount_min=2.0; fx.scale_amount_max=3.0
	fx.lifetime=0.65 if action=="groom" else 0.45
	fx.direction=Vector2(1,-0.5) if action=="groom" else Vector2(0,-1)
	fx.gravity=Vector2(0,25); fx.spread=80; fx.initial_velocity_min=15; fx.initial_velocity_max=36
	if clip[2]=="dust" and action in ["crawl","race_run","chase","seek_play","game_ready"]:
		var heading:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.DOWN)
		fx.direction=(-heading+Vector2(0,-0.15)).normalized(); fx.gravity=Vector2(0,50); fx.spread=38
		fx.amount=3; fx.scale_amount_min=0.09; fx.scale_amount_max=0.17; fx.initial_velocity_min=5; fx.initial_velocity_max=14; fx.lifetime=0.32
		fx.position=effect_anchor(s,a,clip,action)
	if action=="shake" and node.has_meta("water_anchor"):
		fx.texture=particle_texture("water"); fx.color=Color.WHITE; fx.amount=5
		fx.scale_amount_min=0.14; fx.scale_amount_max=0.23; fx.spread=100; fx.gravity=Vector2(0,60)
		fx.position=body.anchor(s,a,"foot"); fx.initial_velocity_min=10; fx.initial_velocity_max=22
	if particles_enabled: preload("res://runtime/ecology/ecology_orbit_particles.gd").pulse(fx); fx.emitting=true
	if key!="" and play_sound(node,key,1.16 if action=="answer" else 0.92 if action=="call" else 1.0): node.set_meta("sound_action",action)
	node.set_meta("burst_cycle",cycle)
func effect_anchor(s:Sprite2D,a:Dictionary,clip:Array,action:String)->Vector2:
	var at:=body.anchor(s,a,str(clip[1]))
	if action=="shake" and s.get_parent().has_meta("water_anchor"): return body.anchor(s,a,"foot")
	if clip[2]=="water" and s.get_parent().has_meta("water_anchor"):
		return s.get_parent().to_local(s.get_parent().get_meta("water_anchor"))
	if clip[2]=="dust" and action in ["crawl","race_run","chase","seek_play","game_ready"]:
		var d:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.DOWN)
		at=body.anchor(s,a,"foot")-d*5+Vector2(0,2)
	return at
func update(node:Node2D,a:Dictionary,delta:float,speed:float=1.0,near:bool=true)->void:
	sync_tera(node,a,near)
	if near:node.set_meta("tera_seen",true)
	var track:Line2D=node.get_node("StaminaTrack"); var fill:Line2D=node.get_node("StaminaFill")
	var show_battle:bool=near and node.get_meta("rt_phase","")!="" and a.alive
	var show_stamina:bool=show_battle and a.has("skill_clock")
	var hp_track:Line2D=node.get_node("HealthTrack"); var hp_fill:Line2D=node.get_node("HealthFill")
	var hp_ratio:=1.0
	if show_battle:
		var stamp:Array=[a.species_id,a.get("level",1),a.get("iv",{}).get("HP",0),a.get("ev",{}).get("HP",0)]
		if node.get_meta("battle_hp_stamp",[])!=stamp:
			node.set_meta("battle_hp_stamp",stamp); node.set_meta("battle_hp_max",Vitals.maximum(a))
		hp_ratio=clampf(float(a.hp)/maxf(1.0,float(node.get_meta("battle_hp_max",1))),0.0,1.0)
	hp_track.visible=show_battle; hp_fill.visible=show_battle and hp_ratio>0.0
	if show_battle:
		var y:float= -2.0-float(node.get_meta("physical_height",0.0))
		hp_track.points=PackedVector2Array([Vector2(-12,y),Vector2(12,y)])
		hp_fill.points=PackedVector2Array([Vector2(-12,y),Vector2(-12+24*hp_ratio,y)])
		hp_fill.default_color=Color("72d477") if hp_ratio>0.5 else Color("f5cc58") if hp_ratio>0.2 else Color("f56a67")
	hp_texture_update(node,hp_ratio,-2.0-float(node.get_meta("physical_height",0.0)),delta,show_battle)
	track.visible=show_stamina; fill.visible=show_stamina and Stamina.state(a).value>0
	if show_stamina:
		var width:=24.0; var y:=3.0-float(node.get_meta("physical_height",0.0))
		track.points=PackedVector2Array([Vector2(-width/2,y),Vector2(width/2,y)])
		fill.points=PackedVector2Array([Vector2(-width/2,y),Vector2(-width/2+width*float(Stamina.state(a).value)/Stamina.MAX,y)])
		var sp:=hp_strip(node,"NativeSP");sp.texture=PlayerUI.stamina_texture();sp.region_rect=Rect2(0,0,maxf(1.0,96.0*float(Stamina.state(a).value)/Stamina.MAX),6);sp.position=Vector2(-12,y-1.5);sp.visible=fill.visible
	else:
		var sp:Node2D=node.get_node_or_null("NativeSP")
		if sp!=null:sp.hide()
	if node.has_meta("reaction"):
		var reaction:Dictionary=node.get_meta("reaction")
		if reaction.delay>0: reaction.delay=maxf(0,float(reaction.delay)-delta)
		else: reaction.left=float(reaction.left)-delta
		if reaction.left<=0 or not a.alive or a.hp<=0: node.remove_meta("reaction")
	if node.has_meta("hit_pose_remaining"): node.set_meta("hit_pose_remaining",maxf(0.0,float(node.get_meta("hit_pose_remaining"))-delta))
	if node.has_meta("battle_pose"):
		var remaining:float=float(node.get_meta("battle_remaining"))-delta
		node.set_meta("battle_remaining",remaining)
		if remaining<=0: node.remove_meta("battle_pose")
	if node.has_meta("pending_hit") and a.alive:
		var pending:Dictionary=node.get_meta("pending_hit"); pending.delay=float(pending.delay)-delta
		if pending.delay<=0:
			node.remove_meta("pending_hit")
			damage_feedback(node,a,pending.source,pending.amount,pending.fatal,pending.move)
			node.set_meta("desired",""); node.set_meta("activity","")
	change(node,a,false,near)
	var action:String=node.get_meta("activity"); var age:float=float(node.get_meta("action_age"))+maxf(delta,0.0)*speed; node.set_meta("action_age",age)
	if node.has_meta("stage_transition") and age>=float(Actions.clip_for(action)[0]):
		node.set_meta("stage_settled",action)
		node.remove_meta("stage_transition"); change(node,a,false,near)
		action=str(node.get_meta("activity")); age=0.0
	if node.has_meta("transition") and age>=float(Actions.clip_for(action)[0]):
		node.remove_meta("transition"); change(node,a,false,near)
		action=str(node.get_meta("activity")); age=0.0
	var s:Sprite2D=node.get_node("Sprite"); var p:=Actions.pose(action,age,a); var profile:Dictionary=Profiles.get_profile(a); var factor:float=Profiles.FAMILY.get(a.get("battle_transform",{}).get("species",a.species_id),profile).scale*Profiles.Size.geometry_scale(a)
	factor*=max_visual_scale(node,a,delta,near)/maxf(1.0,Profiles.Size.max_scale(a))
	if action=="throw" and Profiles.asset(a)=="player":
		var native_throw:=texture("player_throw")
		if native_throw!=null:s.texture=native_throw;node.set_meta("throw_atlas",true)
	elif node.get_meta("throw_atlas",false):
		s.texture=texture("egg" if a.is_egg else Profiles.asset(a));node.remove_meta("throw_atlas")
	var exercise:Dictionary=a.get("rt_space",{})
	if exercise.get("action","") in ["hop","roll"]:
		# Show the real excursion. A roll unwinds on the return path, and
		# its angle stops when the body is blocked. Hop height belongs to z.
		var origin:=Vector3(float(exercise.from[0]),float(exercise.from[1]),float(exercise.from[2]))
		var peak:=Vector3(float(exercise.route[1][0]),float(exercise.route[1][1]),float(exercise.route[1][2]))
		var current:=Vector3(float(exercise.point[0]),float(exercise.point[1]),float(exercise.point[2]))
		var f:=clampf(current.distance_to(origin)/maxf(0.001,peak.distance_to(origin)),0,1)
		if action=="roll":
			p.rotation=PI*f*(1.0 if int(exercise.exercise_direction) in [2,6] else -1.0); p.scale=Vector2.ONE
		elif action=="hop":
			p.scale=Vector2(1.0+0.025*(1.0-f),1.0-0.06*(1.0-f)); p.head_pitch=0.06*f
		p.position=Vector2.ZERO
	if node.has_meta("travel_row") and action in ["fly","takeoff","land","crawl","race_run","race_fly","chase","seek_play","formation_fly","glide","dive","pull_up"]:
		p.row=int(node.get_meta("travel_row"))
	if a.alive and not a.is_egg and Injury.infected(a) and action in ["rest","tired","sleep","pupa_rest"]:
		# Infection is persistent body feedback, not an independently
		# simulated sickness meter. Keep the actor on its committed anchor.
		var breathing:=sin(age*TAU*1.7)
		p.scale.y*=0.94+0.055*breathing
		p.rotation+=0.06*sin(age*TAU*0.85)
	if action=="eat_leaf" and a.attached!="":
		p.row=1 if int(node.get_meta("branch_facing",2))==4 else 2 if int(node.get_meta("branch_facing",2))==6 else 0
	if action in ["drink","nectar"] and node.has_meta("food_receipt") and node.has_meta("food_anchor"):
		var target:Vector2=node.to_local(node.get_meta("food_anchor"))+Vector2(0,float(node.get_meta("physical_height",0.0)))
		if not node.get_meta("food_receipt").data.has("contact") and target.length()>2.0: p.row=(2 if target.x>0 else 1) if absf(target.x)>absf(target.y) else (0 if target.y>0 else 3)
	if action=="chase":
		var role:String=node.get_meta("chase_role","")
		var side:=1.0 if int(a.direction)==6 else -1.0 if int(a.direction)==4 else 0.0
		if role=="runner":
			if profile.fly: p.rotation+=sin(age*TAU*1.2)*0.035
		elif role=="pursuer":
			if profile.fly: p.rotation+=side*0.045
	# Shared gait: distance drives the original atlas poses. No artificial bob.
	var actual_point:=Vector3(node.position.x,node.position.y,float(node.get_meta("physical_height",0.0)))
	var last_point:Vector3=node.get_meta("gait_last_point",actual_point)
	node.set_meta("gait_last_point",actual_point)
	var traveled:=actual_point.distance_to(last_point)
	var worm_gait:bool=Body.uses_ground_gait(str(profile.body),action) and a.alive and a.hp>0 and not a.is_egg
	var ground_stride:bool=(profile.body in ["bird","biped","quadruped"] and action in Body.GROUND_GAIT or profile.body=="aquatic" and action in ["swim","water_dive"]) and float(node.get_meta("physical_height",0.0))<=0.001 and not Profiles.airborne(a) and a.alive and a.hp>0 and not a.is_egg
	var gait:=Vector2.ZERO
	if worm_gait or ground_stride:
		var preview:bool=node.get_meta("gait_preview",false)
		var distance:=maxf(delta,0.0)*10.0 if preview else traveled if delta>0.0 and traveled<24.0 else 0.0
		var stride:=maxf(4.0,12.0*Profiles.Size.scale(a))
		var phase:=fposmod(float(node.get_meta("gait_phase",0.0))+distance/stride,1.0)
		node.set_meta("gait_phase",phase)
		# Hold the last pose between 60 Hz motor steps at higher render FPS.
		var quiet:float=0.0 if distance>0.0001 else float(node.get_meta("gait_quiet",0.12))+maxf(delta,0.0)
		node.set_meta("gait_quiet",quiet)
		var moving:bool=quiet<0.10
		gait=Body.gait_shape(phase,moving) if worm_gait else Vector2.ZERO
		p.frame=int(phase*4.0)%4 if moving else 0
		p.row=3 if action in ["climb","branch_step"] else int(a.direction)/2-1
		var travel:=actual_point-last_point
		if not preview and action not in ["climb","branch_step"] and Vector2(travel.x,travel.y).length()>0.0001:
			p.row=(2 if travel.x>0 else 1) if absf(travel.x)>absf(travel.y) else (0 if travel.y>0 else 3)
		p.scale=Vector2.ONE; p.position=Vector2.ZERO; p.rotation=0.0
		if not moving: node.get_node("ActionParticles").emitting=false
	else:
		node.set_meta("gait_phase",0.0); node.set_meta("gait_quiet",0.12)
	# A genuine model flight band is smoothly approached between five-minute
	# steps. Ground anchors and creature cell coordinates remain unchanged.
	var flight_goal:float=Flight.height(a) if Profiles.airborne(a) else 0.0
	if a.get("space_airborne",false) and Profiles.airborne(a):
		# Align the candidate physical altitude to the sprite's world height
		# (the legacy base action height is already included in the pose).
		flight_goal+=36.0+float(p.height)+20.0
	var flight_height:float=move_toward(float(node.get_meta("flight_height",flight_goal)),flight_goal,maxf(delta,0.0)*160.0)
	node.set_meta("flight_height",flight_height)
	if bool(node.get_meta("physical_motion",false)):
		# Shared physical anchor determines altitude. Local posture can
		# flex wings and body but cannot add unreserved flight translation.
		p.height=-20.0-float(node.get_meta("physical_height",0.0))
		if a.has("rt_space"): p.position=Vector2.ZERO
		if Profiles.flies(a):
			p.position=Vector2(p.position).limit_length(3.0)
			p.scale=Vector2(p.scale).clamp(Vector2(0.9,0.9),Vector2(1.08,1.08))
			p.rotation=clampf(float(p.rotation),-0.14,0.14)
	elif Profiles.flies(a) and a.alive: p.height-=flight_height
	if a.is_egg:
		factor=Profiles.Size.scale(a)
		p.rotation=0.065*sin(age*TAU*1.2)*pow(sin(age*TAU*0.45),2.0) if a.stage_age>=1200 else 0.0
		if not bool(node.get_meta("physical_motion",false)): p.height=-12
		p.scale=Vector2.ONE; p.row=0
	if action in ["dead","knockdown"]:
		var reserved_height:float=p.height
		p=Actions.pose(action,minf(age,0.89),a)
		if bool(node.get_meta("physical_motion",false)): p.height=reserved_height
	if action=="dead" and age>=0.89: node.set_meta("corpse_settled",true)
	if action=="hurt" and node.has_meta("hit_direction"):
		# Local reaction only, not authoritative knockback/teleport. Limit it
		# to the reserved body pose; real time displacement is a later owner.
		p.position=Vector2(node.get_meta("hit_direction"))*minf(8.0,Profiles.Size.impulse_response(a,absf(p.position.x),profile))
	if bool(node.get_meta("physical_motion",false)) and bool(node.get_meta("body_size_mode",a.has("size_value"))) and action in ["hop","dance","startle"] and not Profiles.flies(a):
		# Small ground creatures must not visually jump into another animal's
		# reserved airspace. Retain the body squash, turn and spring sequence;
		# actual travel/jump height must come from an authoritative segment.
		p.position=Vector2(p.position).limit_length(3.0*Profiles.Size.scale(a))
	if node.get_meta("rt_phase","")!="" and a.alive and a.hp>0:
		# All travel and recoil come from the model. Local squash telegraphs
		# the actual wind-up, never adds a second lunge or collision displacement.
		p.position=Vector2.ZERO
		if node.get_meta("rt_phase")=="windup":
			var f:=clampf(float(node.get_meta("rt_age",0))/18.0,0,1)
			p.scale=Vector2(1.0+0.035*f,1.0-0.09*f); p.head_pitch=-0.08*f
		elif node.get_meta("rt_phase")=="dash": p.scale=Vector2.ONE; p.head_pitch=0.08
	if action in ["emerge","hatch"] and node.has_meta("previous_texture"):
		if age<0.35:
			s.texture=node.get_meta("previous_texture"); factor=float(node.get_meta("previous_scale",1.0))
			p.scale=Vector2.ONE; p.rotation=0.05*sin(age*25)*sin(age/0.35*PI); p.head_pitch=0.0
			p.position=node.to_local(node.get_meta("previous_origin",node.global_position)); p.height=-20; p.frame=int(node.get_meta("previous_frame",0))%4; p.row=int(node.get_meta("previous_frame",0))/4
		else: s.texture=texture(Profiles.asset(a))
	# The gallery may show the isolated jump trajectory, but never let a
	# presentation-only hop move the authoritative ecology body in midair.
	if action=="hop" and bool(node.get_meta("gait_preview",false)):
		p.position.y=-6.0*Actions.Primitives.pulse(float(p.t),0.25,0.75)*Profiles.Size.scale(a)
	update_shell(node,age,near)
	if age>0.95 and node.has_meta("previous_texture"): node.remove_meta("previous_texture")
	# Apply altitude as world-space vertical translation. Putting it into the
	# sprite's local offset rotated the entire height vector with every body
	# tilt, causing high flyers to swing sideways into neighbouring lanes.
	s.frame_coords=Vector2i(int(p.frame),int(p.row)); s.rotation=p.rotation; s.position=Vector2(p.position)+Vector2(0,float(p.height)+20.0); s.scale=Vector2(p.scale)*factor
	if a.get("body_shape",{}).has("axes"):
		var axes:Vector3=Profiles.Size.geometry_axes(a)/Profiles.Size.geometry_scale(a)
		s.scale*=Vector2(axes.x if int(p.row) in [1,2] else axes.y,axes.z)
	if node.has_meta("construct_seat"):
		s.position=node.get_meta("construct_seat");s.z_index=2
	else:s.z_index=0
	s.modulate.a=0.55 if action=="hide" and a.alive else 1.0
	if float(node.get_meta("physical_height",0.0))<0.0:
		s.modulate=Color(0.65,0.85,0.96,0.62)
	elif action!="hide": s.modulate=Color.WHITE
	if node.get_meta("rt_phased",false): s.modulate.a=0.04
	# Correct opaque-foot baseline in all directional frames; flight height is world-space.
	var bounds:=body.bounds(s.texture,s.frame); s.offset=Vector2(-bounds.get_center().x,-bounds.end.y)
	if action=="roll" and a.alive:
		# Roll about its center with the lower edge supported, not around
		# the foot like a clock hand. No second world displacement.
		var center_local:=bounds.get_center()+s.offset
		var center_offset:Vector2=(center_local*s.scale).rotated(s.rotation)
		var half:=bounds.size*s.scale.abs()*0.5
		var bottom:=absf(sin(s.rotation))*half.x+absf(cos(s.rotation))*half.y
		s.position=Vector2(0,float(p.height)+20.0-bottom)-center_offset
	if bool(node.get_meta("physical_motion",false)) and bool(node.get_meta("body_size_mode",a.has("size_value"))) and action in ["dead","corpse","knockdown"]:
		# Rotate around the visible body's center, not around the atlas feet.
		# A dead pupa must not swing a full body length into adjacent airspace.
		var pivot:=bounds.get_center()+s.offset
		s.position=Vector2(0,float(p.height)+20.0)+pivot*factor-(pivot*s.scale).rotated(s.rotation)
	var material:ShaderMaterial=s.material
	var cell:=Vector2(s.texture.get_width()/4.0,s.texture.get_height()/4.0)
	material.set_shader_parameter("frame_uv",Vector4(s.frame_coords.x/4.0,s.frame_coords.y/4.0,0.25,0.25))
	material.set_shader_parameter("opaque_min",(bounds.position+cell*0.5)/cell)
	material.set_shader_parameter("opaque_size",bounds.size/cell)
	material.set_shader_parameter("wave",PI/2.0)
	material.set_shader_parameter("side_view",1.0 if s.frame_coords.y in [1,2] else 0.0)
	material.set_shader_parameter("facing_sign",-1.0 if s.frame_coords.y==1 else 1.0)
	material.set_shader_parameter("crawl_compress",gait.x)
	material.set_shader_parameter("crawl_arch",gait.y)
	material.set_shader_parameter("amplitude",0.0 if a.is_egg or worm_gait or ground_stride else float(p.get("flex",0.0)))
	var pitch:float=0.0 if a.is_egg or worm_gait or ground_stride or not a.alive or a.hp<=0 else float(p.get("head_pitch",0.0))
	if s.frame_coords.y==3: pitch*=0.35
	elif s.frame_coords.y==0: pitch*=0.65
	material.set_shader_parameter("head_pitch",pitch)
	material.set_shader_parameter("wing_flex",0.0 if a.is_egg else Body.wing_flex(str(profile.body),action,float(p.t)))
	ConstructView.sync_parts(self,node,s,a,age,near)
	sync_form_transition(node,s,a,near,delta)
	sync_max_cloud(node,s,a,near)
	# Reuse the imported battle-animation atlas; no new crown or drawn art.
	var tera_transition:Sprite2D=node.get_node_or_null("TeraTransition")
	var transition_left:float=float(node.get_meta("tera_transition_left",0.0))
	if transition_left>0.0 and near:
		transition_left=maxf(0.0,transition_left-delta)
		node.set_meta("tera_transition_left",transition_left)
		var ending:bool=node.get_meta("tera_transition_ending",false)
		var progress:float=clampf(1.0-transition_left/0.65,0.0,1.0)
		material.set_shader_parameter("tera_strength",lerpf(float(node.get_meta("tera_transition_from",0.0)),0.0 if ending else 0.78,smoothstep(0.0,1.0,progress)))
		if tera_transition!=null:
			var dims:=body.dimensions(s)
			var anchor:=s.position+Vector2(0,-dims.y*0.5)
			var span:=clampf(maxf(dims.x,dims.y)*1.8,32.0,128.0)
			if transition_left>0.0 and particles_enabled and VisualScope.intersects(node,node.to_global(anchor),Vector2.ONE*span):
				skill_atlas.apply_sprite(tera_transition,"ICE",int(progress*32),anchor,span,Vector2.ONE,0.0,sin(progress*PI))
			else:tera_transition.hide()
	elif tera_transition!=null:tera_transition.hide()
	var tera_badge:Sprite2D=node.get_node_or_null("TeraBadge")
	if tera_badge!=null and tera_badge.visible:
		tera_badge.position=s.position+Vector2(0,-body.dimensions(s).y-13.0)
	var tera_fx:CPUParticles2D=node.get_node_or_null("TeraBurst")
	if tera_fx!=null and tera_fx.visible:
		var left:=maxf(0.0,float(node.get_meta("tera_burst_left",0.0))-delta)
		node.set_meta("tera_burst_left",left)
		var anchor:=s.position+Vector2(0,-body.dimensions(s).y-13.0)
		if left<=0.0 or not near or not VisualScope.intersects(node,node.to_global(anchor),Vector2(150,150)):tera_fx.emitting=false;tera_fx.hide()
		else:tera_fx.position=anchor
	var hit_arc:Line2D=node.get_node("HitArc")
	var remaining:float=maxf(0.0,float(node.get_meta("hit_remaining",0.0))-delta)
	node.set_meta("hit_remaining",remaining); hit_arc.visible=near and remaining>0; hit_arc.modulate.a=minf(1.0,remaining*4.0)
	material.set_shader_parameter("hit_flash",clampf((remaining-(0.14 if BattleVFX.contact(node.get_meta("hit_program",{})) else 0.29))*12.0,0.0,0.85) if near else 0.0)
	var skill_impact:Sprite2D=node.get_node("SkillImpact"); skill_impact.hide()
	var impact_mix:Sprite2D=node.get_node("SkillImpactMix"); impact_mix.hide()
	if near and remaining>0.0:
		var hit_program:Dictionary=node.get_meta("hit_program",{})
		var contact_hit:bool=BattleVFX.contact(hit_program)
		var hit_tick:=int(((0.22 if contact_hit else 0.38)-remaining)*60.0)
		var hit_element:String=node.get_meta("hit_element","FIGHTING")
		var hit_art:String=BattleVFX.impact_art(hit_program,hit_element)
		var hit_span:float=clampf(body.dimensions(s).x*0.65,8.0,18.0) if contact_hit else 24.0
		skill_atlas.apply_sprite(skill_impact,hit_art,hit_tick,body.anchor(s,a,"hit"),hit_span,Vector2.ONE,0,minf(1.0,remaining*5.0))
		if node.has_meta("hit_secondary_element") and not contact_hit: skill_atlas.apply_sprite(impact_mix,str(node.get_meta("hit_secondary_element")),hit_tick+4,body.anchor(s,a,"hit"),14.0,Vector2.ONE,0,minf(0.85,remaining*4.0))
		BattleVFX.sync(skill_impact,self,hit_program,str(hit_program.get("carrier","ball")),"impact",Vector2.ZERO,hit_span if contact_hit else 32.0,node.get_meta("hit_direction",Vector2.RIGHT),hit_tick,float(node.get_meta("hit_power",1.0)),str(node.get_meta("hit_visual_serial",0)))
	var center:=body.anchor(s,a,"center"); var foot:=body.anchor(s,a,"foot"); var dims:=body.dimensions(s)
	var glow:Sprite2D=node.get_node("SkillGlow")
	var skill:Dictionary=node.get_meta("rt_program",{})
	# The native legacy TACKLE motor deliberately stores no program in
	# its paid attack. Reconstruct only the presentation recipe; do not
	# modify the authoritative attack or fabricate an elemental cast.
	if skill.is_empty() and node.get_meta("rt_phase","")=="dash" and str(node.get_meta("rt_release",""))!="":
		skill={"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":100}}
	var conversion:Dictionary=node.get_meta("rt_visual_conversion",{}) if node.get_meta("rt_phase","")=="dash" else {}
	var paid_visual:=BattleVFX.converted_visual(skill,conversion)
	var local_strike:bool=SkillProgram.melee(str(skill.get("base",""))) and node.has_meta("rt_body_offset")
	var boost:Dictionary=node.get_meta("rt_boost_program",{})
	var elements:=skill_atlas.ordered(skill)
	var primary:String=elements[0] if not elements.is_empty() else "NORMAL"
	var tick:int=int(node.get_meta("rt_age",0))
	var charge:Dictionary=node.get_meta("rt_charge_program",{})
	if charge.is_empty() and node.get_meta("rt_phase","")=="windup":
		charge={"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":100}}
	var charge_anchor:Node2D=node.get_node("ChargeVFXAnchor")
	var charging:bool=near and a.alive and node.get_meta("rt_phase","")=="windup"
	if near and node.get_meta("rt_phased",false):
		charging=true; charge=skill
	BattleVFX.sync(charge_anchor,self,charge,"ball","charge" if charging else "",center,30.0+minf(18.0,float(tick)),node.get_meta("rt_heading",Vector2.RIGHT),tick,0.85+minf(0.5,float(tick)/36.0))
	var dash_glow:bool=node.get_meta("rt_phase","")=="dash" and SkillProgram.valid_program(skill) and (skill.get("carrier")=="body_contact" or local_strike or SkillProgram.boost(str(skill.get("base",""))) or SkillProgram.recovery(str(skill.get("base",""))))
	glow.visible=near and a.alive and a.hp>0 and (dash_glow or not boost.is_empty()) and glow.texture!=null
	if glow.visible:
		var aura_kind:String="HEAL" if SkillProgram.recovery(str(skill.get("base",""))) else primary if dash_glow else skill_atlas.ordered(boost)[0]
		var art:Texture2D=skill_atlas.frame("VFX_RING" if skill.has("formation") and dash_glow else aura_kind,tick)
		if art!=null: glow.texture=art
		glow.position=node.get_meta("rt_body_offset")+Vector2(0,center.y) if local_strike and dash_glow else center
		var pulse:=0.92+0.12*sin(float(node.get_meta("rt_age",0))*0.45)
		var span:=clampf(dims.length()*(0.28 if BattleVFX.contact(skill) and dash_glow else 0.36 if local_strike and dash_glow else 0.75),8.0,18.0 if BattleVFX.contact(skill) and dash_glow else 48.0)
		if skill.has("formation") and dash_glow:span=SkillProgram.Formation.radius(skill)*2.0
		glow.scale=Vector2.ONE*(span*pulse/maxf(1.0,maxf(glow.texture.get_width(),glow.texture.get_height())))
		glow.rotation=SkillProgram.Formation.phase(skill,tick) if skill.has("formation") and dash_glow else float(node.get_meta("rt_age",0))*0.05
		glow.modulate=Color(1,1,1,0.35 if BattleVFX.contact(skill) and dash_glow else 0.9 if dash_glow else 0.52)
		if skill.has("formation") and dash_glow:glow.modulate=SkillProgram.color(skill).lerp(Color.WHITE,0.45);glow.modulate.a=0.95
		var visual_skill:Dictionary=(paid_visual if dash_glow else boost).duplicate(false)
		visual_skill.visual_part=node.get_meta("rt_visual_part","")
		visual_skill.visual_speed=Vector2(node.get_meta("rt_travel",Vector2.ZERO)).length()*60.0
		BattleVFX.sync(glow,self,visual_skill,"ball" if skill.has("formation") and dash_glow else str(skill.get("carrier","ball")) if dash_glow else "ball","flight" if dash_glow else "status",Vector2.ZERO,span,node.get_meta("rt_heading",Vector2.RIGHT),tick,1.0)
	sync_formation_core(glow,skill if dash_glow and glow.visible else {},tick)
	var offsets:Array=node.get_meta("rt_carrier_offsets",[])
	var flight:bool=near and a.alive and node.get_meta("rt_phase","")=="dash" and SkillProgram.valid_program(skill) and SkillProgram.ranged(str(skill.get("base","TACKLE")))
	var bound:bool=near and a.alive and bool(node.get_meta("rt_net_bound",false))
	var visible_forms:Array=node.get_meta("rt_carrier_shapes",[])
	# Lazily pool extra carrier sprites only for a larger cast.
	var names:=lane_names()
	for i in range(3,mini(offsets.size(),names.size())):
		if node.has_node(names[i]): continue
		for child_name in [names[i],"SkillMix%dA"%i,"SkillMix%dB"%i]:
			var fx:=Sprite2D.new(); fx.name=child_name; fx.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR; fx.z_index=2; fx.hide(); node.add_child(fx)
	for i in range(names.size()):
		if not node.has_node(names[i]): continue
		var net:Sprite2D=node.get_node(names[i])
		var l1:Sprite2D=node.get_node("SkillMix%dA"%i); var l2:Sprite2D=node.get_node("SkillMix%dB"%i)
		l1.hide(); l2.hide(); net.visible=flight and i<offsets.size()
		if not net.visible:
			sync_formation_core(net,{},tick)
			continue
		var visible_form:String=visible_forms[i] if i<visible_forms.size() else skill.get("carrier","")
		var recipes:Array=node.get_meta("rt_carrier_recipes",[])
		var lane:Dictionary=recipes[i] if i<recipes.size() else skill
		lane=BattleVFX.converted_visual(lane,conversion)
		var visual:=BattleVFX.Semantics.describe(lane,visible_form,"flight")
		var lane_elements:=skill_atlas.ordered({"mix":visual.mix})
		var lane_primary:String=visual.art
		var at:Vector2=offsets[i]+Vector2(0,-10)
		var span:float=42.0 if visible_form=="net" else 36.0 if visible_form=="ball" else 46.0 if visible_form=="cloud" else 21.0 if visible_form=="part_contact" else 40.0
		var headings:Array=node.get_meta("rt_carrier_headings",[])
		var rotation:float=headings[i].angle() if visible_form=="line" and i<headings.size() else offsets[i].angle() if visible_form=="line" and offsets[i].length()>0.1 else 0.0
		var stretch:=Vector2(1.5,0.65) if visible_form=="line" else Vector2.ONE
		if lane.has("formation"):
			span=SkillProgram.Formation.radius(lane)*2.0
			rotation=SkillProgram.Formation.phase(lane,tick)
			lane_primary="VFX_RING"
		if visible_form=="net":
			net.texture=texture("skill_net"); net.position=at; net.scale=Vector2.ONE*span/maxf(net.texture.get_width(),net.texture.get_height()); net.rotation=0; net.modulate=SkillProgram.color(lane).lerp(Color.WHITE,0.35)
			skill_atlas.apply_sprite(l1,lane_primary,tick,at,span*0.55,Vector2.ONE,0.0,0.9)
			if visual.components.size()>1:
				var extra:Dictionary=visual.components[1+posmod(int(tick/6),visual.components.size()-1)]
				skill_atlas.apply_sprite(l2,extra.art,tick+8,at,span*sqrt(float(extra.share)),Vector2.ONE,0.0,0.8)
		else:
			skill_atlas.apply_sprite(net,lane_primary,tick,at,span,stretch,rotation)
			for j in range(1,mini(visual.components.size(),3)):
				var layer:Sprite2D=l1 if j==1 else l2
				var count:int=visual.components.size()-1
				var component:Dictionary=visual.components[1+posmod(j-1+int(tick/12)*2,count)]
				var ratio:float=float(component.share)
				skill_atlas.apply_sprite(layer,component.art,tick+j*4,at+Vector2(cos(tick*0.18+j*PI),sin(tick*0.18+j*PI))*span*0.15,span*(0.28+sqrt(ratio)*0.65),stretch,rotation,0.88)
		sync_formation_core(net,lane,tick)
		var dir:Vector2=headings[i] if i<headings.size() else offsets[i].normalized()
		BattleVFX.sync(net,self,lane,visible_form,"flight",Vector2.ZERO,span,dir,tick,(1.0+0.15*minf(3.0,float(lane_elements.size()-1)))*sqrt(float(lane.get("output",100))/100.0))
	var wave:Sprite2D=node.get_node("SkillWave")
	wave.hide()
	if near and a.alive and node.get_meta("rt_phase","")=="dash" and (SkillProgram.area(str(skill.get("base",""))) or SkillProgram.sound(str(skill.get("base","")))):
		var extent:float=minf(128.0,12.0+float(tick)*8.0)
		skill_atlas.apply_sprite(wave,primary,tick,center,extent*2.0,Vector2(1.0,0.6),0,0.62)
		BattleVFX.sync(wave,self,paid_visual,"cloud","field",Vector2.ZERO,extent*1.4,Vector2.RIGHT,tick,1.1)
	var release_key:String=str(node.get_meta("rt_release",""))
	if near and node.get_meta("rt_phase","")=="dash" and release_key!="" and release_key!=node.get_meta("visual_release",""):
		node.set_meta("visual_release",release_key)
		BattleVFX.sync(node.get_node("ReleaseVFXAnchor"),self,paid_visual,str(skill.get("carrier","ball")),"release",center,26.0,node.get_meta("rt_heading",Vector2.RIGHT),tick,1.0,release_key)
		if not BattleVFX.contact(skill) and skill_atlas.audio.has(primary): play_sound(node,"skill_"+primary,1.0,"ActionSound")
		if particles_enabled and not skill.is_empty() and not BattleVFX.suppress(skill,"ball","release"):
			var burst_fx:CPUParticles2D=node.get_node("ActionParticles")
			burst_fx.texture=skill_atlas.frame(primary,tick); burst_fx.position=center
			burst_fx.amount=18; burst_fx.lifetime=0.3; burst_fx.color=Color.WHITE
			var size:float=maxf(1.0,maxf(burst_fx.texture.get_width(),burst_fx.texture.get_height())) if burst_fx.texture!=null else 1.0
			burst_fx.scale_amount_min=2.5/size; burst_fx.scale_amount_max=5.0/size
			preload("res://runtime/ecology/ecology_orbit_particles.gd").pulse(burst_fx); burst_fx.emitting=true
	var bind:Sprite2D=node.get_node("SkillBind")
	bind.visible=bound and bind.texture!=null
	if bind.visible:
		bind.position=center; bind.scale=Vector2.ONE*clampf(maxf(dims.x,dims.y)+12.0,22.0,62.0)/maxf(bind.texture.get_width(),bind.texture.get_height()); bind.modulate=Color("d7efad")
		BattleVFX.sync(bind,self,{"mix":{"BUG":100}},"net","status",Vector2.ZERO,32.0,Vector2.RIGHT,tick,0.8)
	var shield:Sprite2D=node.get_node("SkillShield")
	shield.texture=skill_atlas.frame("HEAL",tick)
	var guard_radius:int=int(node.get_meta("rt_guard_radius",0))
	shield.visible=near and a.alive and (guard_radius>0 or (node.get_meta("rt_phase","")=="dash" and SkillProgram.barrier(str(skill.get("base",""))))) and shield.texture!=null
	if shield.visible:
		shield.position=center; shield.scale=Vector2.ONE*(2.0*guard_radius if guard_radius>0 else clampf(maxf(dims.x,dims.y)+20.0,28.0,80.0))/maxf(shield.texture.get_width(),shield.texture.get_height())
		shield.modulate=Color("b6f9ff") if guard_radius>0 else SkillProgram.color(skill).lerp(Color("b6f9ff"),0.6); shield.modulate.a=0.72
		BattleVFX.sync(shield,self,{"mix":{"PSYCHIC":100}},"ball","guard",Vector2.ZERO,clampf(float(guard_radius)*2.0,28,80),Vector2.RIGHT,tick,0.9)
	var status_element:String={"POISON":"POISON","BURN":"FIRE","PARALYSIS":"ELECTRIC","FROZEN":"ICE","SLEEP":"PSYCHIC"}.get(str(a.get("status","")),"")
	BattleVFX.sync(node.get_node("StatusVFXAnchor"),self,{"mix":{status_element:100}} if status_element!="" else {},"ball","status" if near and a.alive and status_element!="" else "",center,24.0,Vector2.RIGHT,int(age*60),0.7)
	var crown:Node2D=node.get_node("TribeLeaderMarker")
	var leader:bool=bool(node.get_meta("tribe_leader",false)); var duty:String=node.get_meta("tribe_mission","")
	var alpha:bool=bool(node.get_meta("regional_alpha",false)) and a.hp>0
	crown.update_role(leader,duty,alpha)
	crown.visible=near and a.alive and not a.is_egg and (leader or alpha or duty!="")
	if crown.visible:
		var outline:Rect2=s.transform*Rect2(body.bounds(s.texture,s.frame).position+s.offset,body.bounds(s.texture,s.frame).size)
		crown.position=Vector2(outline.get_center().x,outline.position.y-7.0)
	# Two pooled wake strokes only while a real reserved competitive move
	# interpolates. No fake extra movement, labels, or idle speed particles.
	var motion:Variant=node.get_meta("motion") if node.has_meta("motion") else null
	var competition:Vector2=node.get_meta("competitive_motion",Vector2.ZERO)
	var racing:bool=action in ["race_fly","race_run"]
	var dash:bool=node.get_meta("rt_phase","")=="dash" and Vector2(node.get_meta("rt_travel",Vector2.ZERO)).length()>0.05
	if dash: competition=Vector2(node.get_meta("rt_travel"))*24.0
	var trailing:bool=near and particles_enabled and (dash or (competition.length()>1.0 and motion is Tween and motion.is_running() and (racing or action=="chase")))
	for i in range(2):
		var trail:Line2D=node.get_node("CompetitiveTrailA" if i==0 else "CompetitiveTrailB")
		trail.visible=trailing
		if not trailing: continue
		var direction:=competition.normalized(); var side:=direction.orthogonal(); var sign_value:=1.0 if i==0 else -1.0
		var role:String=node.get_meta("chase_role","")
		var span:=clampf(dims.x*0.23,4.0,11.0)
		var start:=center-direction*maxf(5.0,dims.x*0.30)+side*span*sign_value
		var length:float=clampf(competition.length()*0.8,8.0,20.0) if dash else clampf(competition.length()*0.8,13.0,27.0) if racing else 15.0 if role=="runner" else 23.0
		var curve:=0.0 if racing or dash else sin(age*TAU*3.0+i)*4.0
		trail.points=PackedVector2Array([start,start-direction*length*0.55+side*curve,start-direction*length+side*curve*0.6])
		trail.default_color=Color("e2f8ef") if profile.fly else Color("d3b896")
		trail.width=1.8 if racing else 1.4
		trail.modulate.a=0.72 if racing else 0.56+0.16*absf(sin(age*TAU*2.0))
	var mark:Line2D=node.get_node("WoundMark")
	mark.visible=near and a.alive and float(a.get("wound",0))>0
	if mark.visible:
		var span:=clampf(dims.x*0.14,2.5,7.0)
		var anchor:=body.anchor(s,a,"hit")
		mark.points=PackedVector2Array([anchor+Vector2(-span,-span),anchor+Vector2(span*0.4,span),anchor+Vector2(span,span*0.2)])
		mark.default_color=Color("857640") if Injury.infected(a) else Color("a99a53") if float(a.get("bleeding",0))>0 else Color("887763")
		if Injury.infected(a):
			mark.width=1.8
		else: mark.width=1.4
		mark.modulate.a=clampf(float(a.get("wound",0))*0.12+0.35,0.35,0.9)
	var carried:Sprite2D=node.get_node("CarriedLeaf")
	var meat_pack:Dictionary=a.get("meat_carry",a.get("bird_carry",{}))
	var real_meat:bool=meat_pack.get("meat",false)
	var bird_pack:String="meat" if real_meat else str(a.get("cave_food",{}).get("kind",node.get_meta("bird_carry","")))
	var carried_material:String=a.get("material_carry",{}).get("kind","")
	carried.visible=a.alive and a.hp>0 and ((bool(node.get_meta("carrying_leaf",false)) and not bool(node.get_meta("leaf_in_transfer",false))) or bird_pack in ["seed","prey","water","meat"])
	carried.texture=texture("meat_raw") if real_meat else texture("seed_food") if bird_pack=="seed" else prey_texture(str(node.get_meta("bird_carry_asset",""))) if bird_pack=="prey" else particle_texture("water") if bird_pack=="water" else particle_texture("leaf")
	if carried_material in ["branch","wood","stone"]:
		carried.texture=texture({"branch":"env_branch","wood":"env_wood","stone":"env3_rock"}[carried_material])
		carried.visible=a.alive and a.hp>0
	if carried.texture==null: carried.hide(); carried.texture=particle_texture("leaf")
	# Use the measured opaque leaf size, with a readable offset outside the
	# head rather than a tiny decoration centered on the face.
	var mouth:=body.anchor(s,a,"mouth")
	var heading:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.DOWN)
	var food:Sprite2D=node.get_node("FoodLeaf")
	var contact:Line2D=node.get_node("MouthContact")
	var actual_food:bool=node.has_meta("food_receipt") and str(node.get_meta("food_receipt").kind)==("eat_seed" if action=="rodent_nibble" else "meat_eaten" if action=="eat_meat" else "waste_eaten" if action=="eat_waste" else action)
	var food_age:float=float(node.get_meta("food_age",0.0))
	if actual_food:
		food_age+=delta; node.set_meta("food_age",food_age)
	var food_progress:=clampf(food_age/(0.46 if action=="eat_leaf" else 0.85),0.0,1.0)
	var packed_water:bool=actual_food and node.get_meta("food_receipt").data.get("kind")=="water" and (action=="feed_chick" or (action=="drink" and node.get_meta("food_receipt").data.get("carried",false)))
	food.visible=near and actual_food and (packed_water or action in ["eat_meat","eat_leaf","eat_seed","rodent_nibble","absorb_fruit"] or (action=="feed_chick" and (node.get_meta("food_receipt").data.get("kind")=="seed" or node.get_meta("food_receipt").data.get("meat",false)))) and food_progress<1.0
	if food.visible:
		food.texture=texture("food_berry_red" if int(node.get_meta("food_receipt").data.get("variant",0))==1 else "food_berry_blue") if action=="absorb_fruit" or node.get_meta("food_receipt").data.get("source_kind","")=="fruit" else texture("meat_raw") if action=="eat_meat" or (action=="feed_chick" and node.get_meta("food_receipt").data.get("meat",false)) else particle_texture("water") if packed_water else texture("seed_food") if action in ["eat_seed","rodent_nibble"] or (action=="feed_chick" and node.get_meta("food_receipt").data.get("kind")=="seed") else particle_texture("leaf")
		var bite_fraction:=clampf(1.0-floorf(food_progress*4.0)/4.0,0.18,1.0)
		if food.texture==null: food.texture=texture("seed_food")
		if food.texture==null: food.hide(); return
		var length:float=maxf(food.texture.get_width(),food.texture.get_height())
		var facing:Vector2=[Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP][s.frame_coords.y]
		food.position=(center if action=="absorb_fruit" else mouth)+facing*(3.0+5.0*bite_fraction)+Vector2(0,2)
		food.scale=Vector2.ONE*(minf(14.0,maxf(5.0,dims.x*0.55))*bite_fraction/maxf(1.0,length)); food.rotation=s.rotation
	contact.visible=near and actual_food and food_progress<1.0 and action in ["nectar","drink","eat_waste","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light"] and node.has_meta("food_anchor") and p.phase=="execute"
	if contact.visible:
		var tip:Vector2=node.to_local(node.get_meta("food_anchor"))
		var intake:Vector2=center if action in ["absorb_charge","absorb_root_light"] else mouth
		var reach:=intake+(tip-intake).limit_length(38.0)
		contact.default_color=Color("f3e45e") if action=="absorb_charge" else Color("ab8fcb") if action in ["absorb_gas","absorb_life_energy"] else Color("9fc66a") if action in ["absorb_root_light","absorb_fruit"] else Color("716052") if action=="nectar" else Color("896780") if action=="eat_waste" else Color("92cbd8")
		contact.points=PackedVector2Array([intake,intake.lerp(reach,0.5)+Vector2(0,2),reach])
	carried.position=mouth+heading*6
	var leaf_size:float=maxf(carried.texture.get_width(),carried.texture.get_height())
	carried.scale=Vector2.ONE*((clampf(pow(float(meat_pack.get("amount",0))/1000.0,0.333)*14.0,6.0,24.0) if real_meat else float(node.get_meta("bird_carry_extent",16.0)) if bird_pack=="prey" else 16.0)/maxf(1,leaf_size))
	if action=="leaf_balance": carried.position=center+Vector2(0,-dims.y*0.65); carried.rotation=0.25*sin(age*TAU*2)
	else: carried.rotation=s.rotation
	var shadow:Polygon2D=node.get_node("GroundShadow")
	# Perched bodies have a small contact shadow on the real branch instead
	# of losing their silhouette against the identically colored canopy.
	shadow.visible=true
	shadow.position=foot+Vector2(0,1) if a.attached!="" else Vector2.ZERO
	shadow.polygon=ring(Vector2.ZERO,maxf(4.0,dims.x*0.40),maxf(2.0,dims.x*0.12))
	shadow.color.a=0.30 if a.attached!="" else 0.18 if profile.fly else 0.27
	var seq:Sprite2D=node.get_node("GroomSequence"); seq.visible=near and p.sequence!=""
	if seq.visible:
		var ids:Dictionary={"polish":"overworld_action_fx","music":"emotion_music","heart":"emotion_heart","question":"emotion_question","sleep":"emotion_sleep"}
		seq.texture=texture(ids[p.sequence]); seq.hframes=4 if p.sequence=="polish" else 5; seq.vframes=2; seq.frame=int(p.sequence_frame)
		var cell_size:=Vector2(seq.texture.get_width()/float(seq.hframes),seq.texture.get_height()/float(seq.vframes))
		var target_size:=clampf(dims.x*0.65,12.0,24.0)
		seq.scale=Vector2.ONE*(target_size/maxf(cell_size.x,cell_size.y)); seq.position=center+Vector2(0,-dims.y*0.5-target_size*0.5-3.0); seq.modulate=Color.WHITE
	var sleep:Label=node.get_node("SleepSymbol"); sleep.hide()
	var ripple:Line2D=node.get_node("Ripple"); ripple.visible=near and action in ["drink","play_water","bathe","splash"] and not packed_water
	if ripple.visible:
		var at:=node.to_local(node.get_meta("water_anchor",node.to_global(foot+Vector2(0,4))))
		ripple.points=ring(at,5+13*float(p.t),2+5*float(p.t)); ripple.modulate.a=1.0-float(p.t)
	var voice:Line2D=node.get_node("VoiceWave")
	voice.visible=near and action in ["call","answer","alarm_call","chick_beg"] and float(p.t)>0.22 and float(p.t)<0.86
	if voice.visible:
		var vocal:=clampf((float(p.t)-0.22)/0.64,0,1)
		if action=="answer": vocal=fmod(vocal*2,1.0)
		var points:=PackedVector2Array()
		for i in range(13):
			var theta:=lerpf(-0.75,0.75,i/12.0)
			points.append(mouth+heading.rotated(theta)*(8+vocal*20))
		voice.points=points; voice.modulate.a=1.0-vocal
	var silk:Line2D=node.get_node("Silk"); silk.visible=near and action=="spin"
	if silk.visible:
		var pts:=PackedVector2Array()
		for i in range(36):
			var f:=i/35.0; pts.append(center+Vector2(sin(f*TAU*4)*maxf(5.0,dims.x*0.52),lerpf(-dims.y*0.55,dims.y*0.55,f)))
		silk.points=pts; silk.modulate.a=clampf(float(p.t)*2,0.3,1)
	var impact:Line2D=node.get_node("Impact"); impact.visible=near and action in ["slash","lunge","fatal_hit","hurt"] and p.phase=="execute"
	if node.get_meta("rt_phase","")!="" or a.has("battle_action_minute") or (action=="hurt" and node.has_meta("hit_direction")): impact.hide()
	if impact.visible:
		var facing:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.RIGHT)
		var side:=facing.orthogonal()
		impact.points=PackedVector2Array([center+facing*4-side*18,center+facing*14-side*5,center+facing*12+side*12])
	var cue:Line2D=node.get_node("BattleCue")
	cue.hide()
	if near and node.has_meta("battle_pose") and action in ["gust","silk_cast"] and float(p.t)>0.18 and float(p.t)<0.82:
		var to:Vector2=node.to_local(node.get_meta("battle_target"))
		var progress:=clampf((float(p.t)-0.18)/0.64,0.0,1.0)
		var start:=body.anchor(s,a,"wing" if action=="gust" else "mouth")
		var end:=start.lerp(to,progress)
		var points:=PackedVector2Array()
		for i in range(11):
			var f:=i/10.0
			points.append(start.lerp(end,f)+(end-start).normalized().orthogonal()*sin(f*TAU*2-progress*TAU)*(6.0 if action=="gust" else 2.0))
		cue.default_color=Color("cceee7") if action=="gust" else Color("fff6da")
		cue.width=3.0 if action=="gust" else 1.8; cue.points=points; cue.show()
	var clip:Array=Actions.clip_for(action); var cycle:=floori(age/float(clip[0])); var fx:CPUParticles2D=node.get_node("ActionParticles")
	if near and (particles_enabled or sounds_enabled) and p.phase=="execute" and int(node.get_meta("burst_cycle"))!=cycle and (action not in ["call","answer"] or float(p.t)>0.22): burst(node,a,action,cycle)
	if near and particles_enabled and action=="groom" and float(p.t)>=0.35 and float(p.t)<0.70 and int(node.get_meta("groom_burst",-1))!=cycle:
		node.set_meta("groom_burst",cycle); burst(node,a,action,cycle)
	if not near or not particles_enabled: fx.emitting=false
	fx.position=effect_anchor(s,a,clip,action); node.set_meta("phase",p.phase)

## Reuse the actual atlas texture; the inner ring shares the parent
## transform and budget, and is pooled only when differential flow exists.
func sync_formation_core(sprite:Sprite2D,p:Dictionary,tick:int)->void:
	var core:Sprite2D=sprite.get_node_or_null("FormationCore")
	if not p.get("formation",{}).has("shear") or not sprite.visible:
		if core!=null:core.hide()
		return
	if core==null:
		core=Sprite2D.new();core.name="FormationCore";core.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR;sprite.add_child(core)
	core.texture=sprite.texture
	core.scale=Vector2.ONE*0.55
	var flow:=SkillProgram.Formation.flow(p,tick)
	core.rotation=float(flow.core_phase)-float(flow.shell_phase)
	core.modulate=Color(1.0,0.85,0.55,0.9);core.show()
