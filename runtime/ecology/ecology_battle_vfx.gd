extends Node2D
## Presentation only. All artwork is sampled from the retained original
## battle atlas. No hit, movement, resource or clock authority.
const MAX_ACTIVE=32
static var active_count:int=0
var active:=false
var art:Sprite2D
var halo:Sprite2D
var accent:Sprite2D
var streams:Array[CPUParticles2D]=[]
var signature:=""
var age:float=0.0
var pulse_id:=""
var mode:=""
var atlas
var tint:=Color.WHITE
var span:=32.0
var strength:=1.0
var heading:=Vector2.RIGHT
var short_contact:=false
var gas_cloud:=false
var additive:CanvasItemMaterial
const VisualScope=preload("res://runtime/ecology/ecology_visual_scope.gd")
const Semantics=preload("res://runtime/ecology/ecology_visual_semantics.gd")
static func carrier(program:Dictionary,shape:String)->String:
	return Semantics.form(program,shape)
static func contact(program:Dictionary,shape:String="")->bool:
	return Semantics.contact(program,shape)
static func plain_body(program:Dictionary)->bool:
	return Semantics.contact(program) and Semantics.neutral(program)
static func suppress(program:Dictionary,shape:String,stage:String)->bool:
	return Semantics.suppress(program,shape,stage)
static func impact_art(program:Dictionary,primary:String)->String:
	return Semantics.describe(program,"","impact").art
static func explosive(program:Dictionary,stage:String)->bool:
	return Semantics.describe(program,"",stage).burst
static func sync(parent:Node2D,animator,program:Dictionary,shape:String,stage:String,point:Vector2,size:float,dir:Vector2,tick:int,power:float=1.0,event_key:String="")->void:
	var fx=parent.get_node_or_null("BattleVFX")
	if not animator.particles_enabled or not parent.is_visible_in_tree() or stage=="" or not VisualScope.intersects(parent,parent.to_global(point),Vector2.ONE*maxf(8.0,size*power)) or suppress(program,shape,stage):
		if fx!=null: fx.stop()
		return
	if fx==null:
		if active_count>=MAX_ACTIVE: return
		fx=load("res://runtime/ecology/ecology_battle_vfx.gd").new()
		fx.name="BattleVFX"; parent.add_child(fx)
		parent.visibility_changed.connect(fx.parent_visibility,CONNECT_DEFERRED)
	fx.configure(animator,program,shape,stage,point,size,dir,tick,power,event_key)
func _ready()->void:
	z_as_relative=false; z_index=4
	for n in ["Aura","Shape","Accent"]:
		var s:=Sprite2D.new(); s.name=n; s.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR; add_child(s)
		if n!="Shape":
			if additive==null:
				additive=CanvasItemMaterial.new();additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
			s.material=additive
		if n=="Aura": halo=s
		elif n=="Shape": art=s
		else: accent=s
	for i in range(3):
		var p:=CPUParticles2D.new(); p.name="Particles%d"%i; p.emitting=false
		p.local_coords=false; p.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		p.lifetime=0.45; p.explosiveness=0.0; p.gravity=Vector2.ZERO
		p.color_ramp=Gradient.new(); p.color_ramp.set_color(0,Color.WHITE); p.color_ramp.set_color(1,Color(1,1,1,0))
		add_child(p); streams.append(p)
	hide();set_process(false)
func parent_visibility()->void:
	if not get_parent().is_visible_in_tree():
		stop()
		if get_parent().get_meta("receipt_vfx",false): get_parent().queue_free()
func stop()->void:
	if active: active_count=maxi(0,active_count-1)
	active=false; hide(); set_process(false)
	for p in streams:p.emitting=false;p.process_mode=Node.PROCESS_MODE_DISABLED
	signature=""
func _exit_tree()->void:
	if active: active_count=maxi(0,active_count-1)
	active=false
func sprite(s:Sprite2D,tex:Texture2D,extent:float,color:Color,angle:float=0.0,stretch:Vector2=Vector2.ONE)->void:
	s.visible=tex!=null
	if tex==null: return
	s.texture=tex; s.scale=stretch*extent/maxf(tex.get_width(),tex.get_height()); s.rotation=angle; s.modulate=color
func configure(animator,program:Dictionary,shape:String,stage:String,point:Vector2,size:float,dir:Vector2,tick:int,power:float,event_key:String)->void:
	if not active:
		if active_count>=MAX_ACTIVE: return
		active_count+=1; active=true; modulate.a=1.0; show()
		for p in streams:p.process_mode=Node.PROCESS_MODE_INHERIT
		set_process(true)
	# Cancel the atlas sprite's scale and rotation. All sizes remain
	# world pixels, including on stretched beams and small bodies.
	global_transform=Transform2D(0.0,get_parent().to_global(point))
	atlas=animator.skill_atlas; span=clampf(size,16.0,110.0); strength=clampf(power,0.65,2.1)
	heading=dir.normalized() if dir.length_squared()>0.001 else Vector2.RIGHT
	var visual:=Semantics.describe(program,shape,stage)
	var elements:Array=atlas.ordered({"mix":visual.mix})
	var primary:String=elements[0] if not elements.is_empty() else "NORMAL"
	var secondary:String=elements[1] if elements.size()>1 else primary
	var components:Array=visual.components
	var extra:Dictionary=components[1+posmod(int(tick/6),components.size()-1)] if components.size()>1 else {}
	var accent_kind:String=extra.get("art","VFX_FLASH")
	var form:String=visual.form
	var key:=stage+":"+form+":"+str(visual.art)+":"+str(visual.part)+":"+str(visual.components.map(func(row):return [row.art,roundi(float(row.share)*20.0)]))
	var changed:=key!=signature or (event_key!="" and event_key!=pulse_id)
	signature=key; pulse_id=event_key; mode=stage
	if changed: age=0.0
	tint=animator.SkillProgram.color({"mix":visual.mix}) if not visual.mix.is_empty() else Color("fff2ce")
	if tint.a<=0.0: tint=Color.WHITE
	art.position=Vector2.ZERO;accent.position=Vector2.ZERO
	var phase:=float(tick)*0.17
	var swell:=1.0+0.12*sin(phase)
	var impact:=stage in ["impact","release","fusion","space"]
	gas_cloud=visual.gas
	short_contact=contact(program,shape) and stage in ["impact","flight"]
	if gas_cloud:
		configure_gas(visual,stage,tick,changed)
		return
	if short_contact:
		configure_contact(program,primary,stage,tick,changed)
		return
	if accent.material==null:
		accent.material=additive
	var blast:bool=visual.burst
	var charge:=stage=="charge"
	var field:=stage in ["field","guard","status"]
	var burst_progress:=clampf(age/0.52,0.0,1.0)
	var fade:=1.0-burst_progress if impact else 1.0
	var extent:=span*strength*swell
	var shape_stretch:=Vector2(1.55,0.55) if form=="line" else Vector2(1.15,0.72) if form in ["cloud","area"] or field else Vector2.ONE
	var bright:=tint.lerp(Color.WHITE,0.42)
	var core:String=visual.art
	var ring_scale:float=(1.4+burst_progress*1.45) if blast else 1.35 if charge or field else 1.05
	sprite(halo,atlas.frame("VFX_RING",0),extent*ring_scale,Color(bright.r,bright.g,bright.b,0.72*fade if blast else 0.38 if charge or field else 0.18),phase*0.5,Vector2(1.0,0.70) if field else Vector2.ONE)
	sprite(art,atlas.frame(core,tick),extent*(1.15+burst_progress*0.8 if blast else 0.82 if impact else 1.05),Color(1,1,1,0.86*fade if impact else 0.74),heading.angle() if shape=="line" else -phase*0.22,shape_stretch)
	var extra_props:Dictionary=extra.get("values",{})
	var luminous:bool=float(extra_props.get("emission",0))>=35.0
	if not luminous:accent.material=null
	var accent_color:=Color(bright.r,bright.g,bright.b,0.72) if luminous else Color(1,1,1,0.72)
	accent_color.a*=fade
	sprite(accent,atlas.frame(accent_kind,tick+8),extent*(0.72+burst_progress if blast else clampf(sqrt(float(extra.get("share",0.20))),0.22,0.85)),accent_color,phase*0.7)
	if blast:
		sprite(art,atlas.frame("VFX_BLAST",mini(24,int(burst_progress*24.0))),extent*(1.0+burst_progress*0.9),Color(bright.r,bright.g,bright.b,0.90*fade))
	elif impact:
		halo.hide()
		sprite(art,atlas.frame(core,tick),extent*0.7,Color(bright.r,bright.g,bright.b,0.88*fade),heading.angle(),shape_stretch)
		if stage=="space":
			sprite(halo,atlas.frame("VFX_RING",tick),extent*0.85,Color(bright.r,bright.g,bright.b,0.55*fade),0.0,Vector2(0.65,1.0))
	elif charge:
		sprite(art,atlas.frame("VFX_ORB",tick),extent*0.62,Color(bright.r,bright.g,bright.b,0.95))
	elif stage=="flight":
		# Flying effects are elongated wakes, not identical shield bubbles.
		sprite(halo,atlas.frame("VFX_FLASH",4),extent*1.28,Color(bright.r,bright.g,bright.b,0.62),heading.angle(),Vector2(1.55,0.45))
		halo.position=-heading*extent*0.24
		if shape=="part_contact" or shape=="body_contact":
			sprite(art,atlas.frame("VFX_SLASH",tick),extent*1.15,Color.WHITE,heading.angle(),Vector2(1.1,0.8))
	else:
		halo.position=Vector2.ZERO
	if stage!="flight": halo.position=Vector2.ZERO
	if stage=="flight":
		for p in streams: p.direction=-heading
	if not changed: return
	for i in range(streams.size()):
		var p:=streams[i]
		p.emitting=false
		if i>=int(visual.layers): continue
		var component:Dictionary=components[i%components.size()] if not components.is_empty() else {}
		var props:Dictionary=component.get("values",visual.properties)
		p.texture=atlas.frame(str(component.get("art",visual.particle)),0)
		var tex_size:float=maxf(1.0,maxf(p.texture.get_width(),p.texture.get_height())) if p.texture!=null else 1.0
		var particle_size:float=(3.0 if i==0 else 5.0 if i==1 else 8.0)*sqrt(strength)
		p.amount=clampi(roundi((38.0 if i==0 else 28.0 if i==1 else 22.0)*strength),12,55) if blast else clampi(roundi((12.0 if i==0 else 8.0 if i==1 else 5.0)*strength),4,20)
		p.one_shot=impact; p.explosiveness=0.93 if impact else 0.0
		p.lifetime=(0.38 if i==0 else 0.56 if i==1 else 0.80) if blast else (0.18 if i==0 else 0.28 if i==1 else 0.40)
		p.direction=-heading if stage=="flight" else Vector2.UP if primary in ["FIRE","POISON"] else heading
		p.spread=35.0 if stage=="flight" else 180.0
		p.initial_velocity_min=18.0*strength if not charge else 2.0
		p.initial_velocity_max=(175.0 if blast else 55.0 if impact else 72.0 if stage=="flight" else 32.0)*strength
		p.gravity=Vector2(0,clampf(float(props.get("density",0))*0.8-float(props.get("buoyancy",0))*0.7,-70.0,80.0))
		p.spread=lerpf(p.spread,180.0,float(props.get("diffusion",0))/150.0)
		if components.size()>1:p.amount=clampi(roundi(float(p.amount)*maxf(0.15,float(component.share))),2,20)
		p.scale_amount_min=particle_size*0.45/tex_size; p.scale_amount_max=particle_size/tex_size
		p.color=Color(bright.r,bright.g,bright.b,0.95) if i==0 else Color.WHITE if i==1 else Color(1,1,1,0.80)
		p.emission_shape=CPUParticles2D.EMISSION_SHAPE_SPHERE if field or charge else CPUParticles2D.EMISSION_SHAPE_POINT
		p.emission_sphere_radius=span*0.38
		p.local_coords=charge
		p.radial_accel_min=-95.0 if charge else 0.0; p.radial_accel_max=-60.0 if charge else 0.0
		p.tangential_accel_min=15.0 if charge else 0.0; p.tangential_accel_max=35.0 if charge else 0.0
		preload("res://runtime/ecology/ecology_orbit_particles.gd").pulse(p); p.emitting=true
func configure_gas(visual:Dictionary,stage:String,tick:int,changed:bool)->void:
	# Dark smoke uses ordinary alpha blending, never additive glow.
	# Reuse donor cloud cells and bounded world-space particles.
	halo.hide();accent.hide()
	var props:Dictionary=visual.properties
	var extent:=clampf(span*(0.85+float(props.diffusion)/250.0),18.0,110.0)
	var shade:=clampf(1.0-float(props.density)/50.0,0.55,1.0)
	var color:=Color(shade,shade,shade,clampf(0.45+float(props.opacity)/200.0,0.45,0.95))
	sprite(art,atlas.frame(visual.art,tick),extent,color,0.0,Vector2(1.15,0.85))
	art.position=Vector2(0,-extent*0.12)
	if visual.components.size()>1:
		var extra:Dictionary=visual.components[1+posmod(int(tick/6),visual.components.size()-1)]
		accent.material=null
		sprite(accent,atlas.frame(extra.art,tick+4),extent*sqrt(float(extra.share)),Color(1,1,1,0.7),0.0,Vector2(1.15,0.85))
	if not changed: return
	for i in range(streams.size()):
		var p:=streams[i];p.emitting=false
		if i>=visual.components.size(): continue
		var row:Dictionary=visual.components[i]
		var values:Dictionary=row.values
		p.texture=atlas.frame(row.art,0)
		var tex_size:float=maxf(1.0,maxf(p.texture.get_width(),p.texture.get_height())) if p.texture!=null else 1.0
		p.amount=clampi(roundi(8.0*strength*float(row.share)),2,16)
		p.one_shot=stage in ["impact","release","fusion"]
		p.explosiveness=0.25 if p.one_shot else 0.0
		p.lifetime=0.45+float(values.opacity)/220.0;p.direction=Vector2.UP;p.spread=30.0+float(values.diffusion)*0.3
		p.initial_velocity_min=5.0;p.initial_velocity_max=20.0
		p.gravity=Vector2(0,-maxf(2.0,float(values.buoyancy)*0.2));p.scale_amount_min=extent*0.22/tex_size;p.scale_amount_max=extent*0.46/tex_size
		p.color=color;p.emission_shape=CPUParticles2D.EMISSION_SHAPE_SPHERE;p.emission_sphere_radius=extent*0.20
		p.local_coords=false;p.radial_accel_min=0;p.radial_accel_max=0;p.tangential_accel_min=0;p.tangential_accel_max=0
		preload("res://runtime/ecology/ecology_orbit_particles.gd").pulse(p);p.emitting=true
func configure_contact(program:Dictionary,primary:String,stage:String,tick:int,changed:bool)->void:
	# Actual contact is a local flash/scratch, not an expanding energy ball.
	# Body movement and victim recoil remain the main readable animation.
	var is_hit:=stage=="impact"
	var progress:=clampf(age/0.22,0.0,1.0)
	var size:=clampf(span*0.45,8.0,18.0)
	halo.hide();halo.position=Vector2.ZERO;accent.hide()
	var kind:=impact_art(program,primary)
	var visual:=Semantics.describe(program,"",stage)
	if not is_hit: kind="VFX_SLASH" if visual.part in ["wing","claw","tail","talon"] or float(program.get("visual_speed",0.0))>120.0 else visual.art
	sprite(art,atlas.frame(kind,tick),size,Color(1,1,1,0.80*(1.0-progress) if is_hit else 0.38),heading.angle(),Vector2(1.0,0.65) if is_hit else Vector2(1.4,0.35))
	art.position=Vector2.ZERO if is_hit else -heading*size*0.5
	if not changed: return
	for i in range(streams.size()):
		var p:=streams[i];p.emitting=false
		if i>0: continue
		p.texture=atlas.frame(visual.particle,0)
		var tex_size:float=maxf(1.0,maxf(p.texture.get_width(),p.texture.get_height())) if p.texture!=null else 1.0
		p.amount=6 if is_hit else 4;p.one_shot=is_hit;p.explosiveness=1.0 if is_hit else 0.0
		p.lifetime=0.18 if is_hit else 0.12;p.direction=heading if is_hit else -heading;p.spread=45.0 if is_hit else 22.0
		p.initial_velocity_min=10.0;p.initial_velocity_max=48.0 if is_hit else 28.0
		p.gravity=Vector2.ZERO;p.scale_amount_min=1.5/tex_size;p.scale_amount_max=3.0/tex_size
		p.color=Color("fff4d3") if Semantics.neutral(program) else tint.lerp(Color.WHITE,0.4);p.emission_shape=CPUParticles2D.EMISSION_SHAPE_POINT;p.local_coords=false
		p.radial_accel_min=0;p.radial_accel_max=0;p.tangential_accel_min=0;p.tangential_accel_max=0
		preload("res://runtime/ecology/ecology_orbit_particles.gd").pulse(p);p.emitting=true
func _process(delta:float)->void:
	if not active: return
	if not VisualScope.intersects(self,global_position,Vector2.ONE*span*strength*1.5):
		stop()
		if get_parent().get_meta("receipt_vfx",false):get_parent().queue_free()
		return
	age+=delta
	if mode in ["impact","release","fusion","space"]:
		modulate.a=clampf(1.0-age/(0.22 if short_contact else 0.80),0.0,1.0)
		if gas_cloud:
			art.scale*=1.0+delta*0.45
			art.position.y-=delta*8.0
		elif mode!="impact":
			halo.scale*=1.0+delta*1.8
			art.scale*=1.0+delta*0.9
	else: modulate.a=1.0
	if mode in ["impact","release","fusion","space"] and age>(0.22 if short_contact else 0.80):
		stop()
		if get_parent().get_meta("receipt_vfx",false): get_parent().queue_free()
