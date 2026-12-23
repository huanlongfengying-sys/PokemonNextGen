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
# Original atlas cells: art, stretch and accent for exclusive receipts only.
const GMAX_ART={
	"GMAXVINELASH":["GRASS",Vector2(1.5,0.8),"VFX_SLASH"],
	"GMAXWILDFIRE":["VFX_FLAME",Vector2(1.2,1.4),"FIRE"],
	"GMAXCANNONADE":["WATER",Vector2(1.8,0.65),"VFX_STEAM"],
	"GMAXBEFUDDLE":["BUG",Vector2(1.4,1.0),"POISON"],
	"GMAXVOLTCRASH":["ELECTRIC",Vector2(1.0,1.4),"VFX_SPARK"],
	"GMAXCHISTRIKE":["FIGHTING",Vector2(1.0,1.3),"VFX_RING"],
	"GMAXTERROR":["GHOST",Vector2(1.2,1.3),"DARK"],
	"GMAXCUDDLE":["FAIRY",Vector2(1.2,1.0),"VFX_SPARK"],
	"GMAXREPLENISH":["HEAL",Vector2(1.0,1.0),"VFX_ORB"],
	"GMAXFOAMBURST":["WATER",Vector2(1.4,1.0),"VFX_ORB"],
	"GMAXRESONANCE":["ICE",Vector2(1.4,1.0),"VFX_RING"]
}
# Existing original atlas cells, geometry, particle paths, and acceleration.
# These are presentation profiles, not additional combat moves or colliders.
# core, stretch, accent, axis (0 incoming, 1 down, 2 up), spread, gravity
const MAX_ART={
	"NORMAL":["VFX_FLASH",Vector2(1.4,0.65),"VFX_RING",0,95.0,35.0],
	"FIGHTING":["VFX_SLASH",Vector2(1.5,0.8),"FIGHTING",0,35.0,60.0],
	"FLYING":["FLYING",Vector2(1.9,0.75),"VFX_SMOKE",2,65.0,-70.0],
	"POISON":["POISON",Vector2(1.35,0.85),"VFX_SMOKE",2,150.0,45.0],
	"GROUND":["GROUND",Vector2(1.85,0.40),"ROCK",2,100.0,180.0],
	"ROCK":["ROCK",Vector2(0.95,1.55),"GROUND",1,35.0,200.0],
	"BUG":["BUG",Vector2(1.5,0.95),"VFX_SPARK",0,110.0,-15.0],
	"GHOST":["GHOST",Vector2(0.95,1.4),"DARK",2,95.0,-40.0],
	"STEEL":["STEEL",Vector2(0.6,1.75),"VFX_SLASH",1,25.0,140.0],
	"FIRE":["VFX_FLAME",Vector2(1.1,1.65),"VFX_SMOKE",2,55.0,-100.0],
	"WATER":["WATER",Vector2(1.85,0.6),"VFX_STEAM",0,50.0,110.0],
	"GRASS":["GRASS",Vector2(1.6,0.7),"VFX_SLASH",2,115.0,75.0],
	"ELECTRIC":["ELECTRIC",Vector2(0.55,1.95),"VFX_SPARK",1,30.0,0.0],
	"PSYCHIC":["PSYCHIC",Vector2(1.4,0.85),"VFX_RING",0,180.0,-20.0],
	"ICE":["ICE",Vector2(0.9,1.5),"VFX_SPARK",1,45.0,130.0],
	"DRAGON":["DRAGON",Vector2(1.45,1.2),"VFX_SMOKE",0,55.0,-30.0],
	"DARK":["DARK",Vector2(1.3,1.0),"GHOST",2,150.0,-15.0],
	"FAIRY":["FAIRY",Vector2(1.05,1.15),"VFX_SPARK",2,180.0,-55.0]
}
# Distinct motion constructions from the existing original atlas. Use
# native receipt positions; no extra projectile or collision owner.
# The seventh entry is an optional shared particle motion: twist,
# inward collapse, falling shower, or expanding shell. Existing donor cells,
# not drawn stand-ins. A visual profile does not admit an unsupported move.
const Z_ART={
	"BREAKNECKBLITZ":["VFX_FLASH",Vector2(2.0,0.42),"VFX_SMOKE",0,28.0,80.0,"wake"],
	"ALLOUTPUMMELING":["FIGHTING",Vector2(1.6,0.88),"VFX_SLASH",0,48.0,40.0,"shell"],
	"SUPERSONICSKYSTRIKE":["FLYING",Vector2(0.8,1.9),"VFX_SLASH",1,32.0,110.0,"shower"],
	"ACIDDOWNPOUR":["POISON",Vector2(1.45,1.0),"VFX_STEAM",1,88.0,150.0,"shower"],
	"TECTONICRAGE":["GROUND",Vector2(2.1,0.40),"ROCK",2,115.0,205.0,"shell"],
	"CONTINENTALCRUSH":["ROCK",Vector2(1.15,1.6),"GROUND",1,50.0,240.0,"shower"],
	"SAVAGESPINOUT":["BUG",Vector2(1.25,1.1),"VFX_SLASH",0,80.0,-10.0,"twist"],
	"NEVERENDINGNIGHTMARE":["GHOST",Vector2(1.0,1.45),"DARK",2,140.0,-70.0,"inward"],
	"CORKSCREWCRASH":["STEEL",Vector2(1.6,0.65),"VFX_RING",0,30.0,60.0,"twist"],
	"INFERNOOVERDRIVE":["VFX_FLAME",Vector2(1.15,1.85),"FIRE",2,72.0,-140.0,"shell"],
	"HYDROVORTEX":["WATER",Vector2(1.4,1.25),"VFX_STEAM",2,100.0,90.0,"twist"],
	"BLOOMDOOM":["GRASS",Vector2(1.65,0.85),"FAIRY",2,180.0,30.0,"shell"],
	"GIGAVOLTHAVOC":["ELECTRIC",Vector2(0.62,2.0),"VFX_FLASH",1,45.0,0.0,"shower"],
	"SHATTEREDPSYCHE":["PSYCHIC",Vector2(1.35,1.15),"VFX_RING",0,180.0,-12.0,"inward"],
	"SUBZEROSLAMMER":["ICE",Vector2(1.12,1.68),"VFX_SPARK",1,60.0,145.0,"shower"],
	"DEVASTATINGDRAKE":["DRAGON",Vector2(1.8,0.88),"VFX_FLAME",0,56.0,-55.0,"twist"],
	"BLACKHOLEECLIPSE":["DARK",Vector2(1.05,1.05),"GHOST",2,180.0,0.0,"inward"],
	"TWINKLETACKLE":["FAIRY",Vector2(1.30,0.98),"VFX_SPARK",0,180.0,-30.0,"shell"],
	"CATASTROPIKA":["ELECTRIC",Vector2(1.80,0.55),"VFX_SPARK",0,38.0,0.0,"wake"],
	"PULVERIZINGPANCAKE":["GROUND",Vector2(1.95,0.48),"ROCK",1,125.0,170.0,"shell"],
	"GENESISSUPERNOVA":["PSYCHIC",Vector2(1.1,1.1),"VFX_RING",0,180.0,-12.0,"shell"],
	"STOKEDSPARKSURFER":["ELECTRIC",Vector2(2.1,0.52),"WATER",0,65.0,95.0,"wake"],
	"SINISTERARROWRAID":["GHOST",Vector2(1.15,1.4),"VFX_SLASH",1,28.0,65.0,"shower"],
	"EXTREMEEVOBOOST":["HEAL",Vector2(1.45,1.15),"VFX_SPARK",2,180.0,-40.0,"shell"],
	"MALICIOUSMOONSAULT":["DARK",Vector2(0.85,1.7),"FIGHTING",1,95.0,180.0,"shell"],
	"CLANGOROUSSOULBLAZE":["DRAGON",Vector2(1.18,1.6),"VFX_RING",0,180.0,-42.0,"shell"],
	"MENACINGMOONRAZEMAELSTROM":["GHOST",Vector2(1.55,1.25),"PSYCHIC",1,60.0,-55.0,"inward"],
	"SPLINTEREDSTORMSHARDS":["ROCK",Vector2(1.45,1.15),"VFX_SLASH",1,110.0,230.0,"shower"],
	"SOULSTEALING7STARSTRIKE":["GHOST",Vector2(1.85,0.55),"FIGHTING",0,48.0,10.0,"wake"],
	"LETSSNUGGLEFOREVER":["FAIRY",Vector2(1.4,1.15),"GHOST",2,125.0,-25.0,"inward"],
	"10000000VOLTTHUNDERBOLT":["ELECTRIC",Vector2(1.45,1.75),"VFX_SPARK",1,155.0,0.0,"shower"],
	"OCEANICOPERETTA":["WATER",Vector2(1.1,1.4),"VFX_ORB",2,180.0,28.0,"shell"],
	"SEARINGSUNRAZESMASH":["STEEL",Vector2(1.9,0.60),"VFX_FLAME",0,45.0,-90.0,"wake"],
	"GUARDIANOFALOLA":["FAIRY",Vector2(1.12,1.8),"PSYCHIC",2,95.0,35.0,"shell"],
	"LIGHTTHATBURNSTHESKY":["PSYCHIC",Vector2(0.72,2.0),"VFX_FLASH",1,50.0,-20.0,"shower"]
}
var z_receipt:=false
var additive:CanvasItemMaterial
static var shared_additive:CanvasItemMaterial
static var shared_emission:CanvasItemMaterial
static var shared_emission_additive:CanvasItemMaterial
static func effect_material(emission:bool,add:bool)->CanvasItemMaterial:
	if not emission and not add:return null
	if emission:
		if shared_emission==null:
			shared_emission=CanvasItemMaterial.new()
			shared_emission.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
			shared_emission_additive=CanvasItemMaterial.new()
			shared_emission_additive.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
			shared_emission_additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
		return shared_emission_additive if add else shared_emission
	if shared_additive==null:
		shared_additive=CanvasItemMaterial.new()
		shared_additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
	return shared_additive
const VisualScope=preload("res://runtime/ecology/ecology_visual_scope.gd")
const Semantics=preload("res://runtime/ecology/ecology_visual_semantics.gd")
static func sync_paid_conversion(world,node:Node2D,a:Dictionary,session:Dictionary,m:Dictionary)->void:
	# Query only an already paid native special attack. Its physical
	# carrier and coordinates stay entirely owned by the live motor.
	var conversion:Dictionary={}
	if m.get("phase")=="dash" and not session.is_empty() and not m.get("attack",{}).is_empty():
		var attack:Dictionary=m.attack
		var move:String=attack.get("program",{}).get("base","TACKLE")
		if a.has("dynamax_scale") or session.rt.get("z_used",{}).has(a.get("trainer_id","")):
			var cache_key:String=session.id+":"+str(int(attack.id))
			if node.get_meta("rt_visual_conversion_key","")!=cache_key:
				node.set_meta("rt_visual_conversion_key",cache_key)
				node.set_meta("rt_visual_conversion",world.Realtime.TransformSkill.SpecialBattle.paid_conversion(world,session,a,move))
			conversion=node.get_meta("rt_visual_conversion",{})
	if conversion.is_empty():
		if node.has_meta("rt_visual_conversion"):node.remove_meta("rt_visual_conversion")
		if m.get("phase")!="dash" and node.has_meta("rt_visual_conversion_key"):node.remove_meta("rt_visual_conversion_key")

static func play_z_resonance(world,animator,layer:Node2D,transients:Array[Node2D],e:Dictionary,player_point:Callable,target_point:Callable,visible:Callable)->void:
	if not animator.particles_enabled or e.data.get("trainer","")!=world.Trainer.PLAYER or player_point.call()==null:return
	var at:Variant=target_point.call(e.uid)
	if at==null:return
	if not visible.call(player_point.call(),32.0) or not visible.call(at,32.0):return
	var live:=0
	for fx in transients:
		if is_instance_valid(fx) and fx.has_meta("z_resonance"):live+=1
	if live>=4:return
	var ring:Texture2D=world.Entities.Buildings.texture("item:ZRING")
	var typ:String=e.data.conversion.get("type","")
	var light:Texture2D=animator.skill_atlas.frame(typ,0)
	if ring==null or light==null:return
	var anchor:=Node2D.new();anchor.name="ZTrainerResonance";anchor.set_meta("z_resonance",e.data.attack);anchor.set_meta("visual_extent",64.0)
	layer.add_child(anchor);anchor.z_index=8;anchor.position=player_point.call()
	var item:=Sprite2D.new();item.texture=ring;item.position=Vector2(0,-30);item.scale=Vector2.ONE*0.65;anchor.add_child(item)
	var wave:=Sprite2D.new();anchor.add_child(wave)
	animator.skill_atlas.apply_sprite(wave,"VFX_RING",0,Vector2(0,-16),42.0)
	var energy:=Sprite2D.new();anchor.add_child(energy)
	animator.skill_atlas.apply_sprite(energy,typ,0,Vector2(0,-24),24.0)
	for sprite in [item,wave,energy]:sprite.material=effect_material(true,false)
	var tween:=anchor.create_tween()
	# Follow current projected endpoints, including orbit and actor movement.
	tween.tween_method(func(t:float):
		if player_point.call()==null or target_point.call(e.uid)==null:anchor.queue_free();return
		anchor.position=player_point.call()
		var target:Vector2=target_point.call(e.uid)
		if not visible.call(target,32.0):anchor.queue_free();return
		var travel:=smoothstep(0.15,0.85,t)
		energy.position=Vector2(0,-24).lerp(target-anchor.position-Vector2(0,16),travel)+Vector2(0,-12*sin(travel*PI))
		item.modulate.a=1.0-smoothstep(0.28,0.75,t)
		wave.modulate.a=1.0-t
		energy.modulate.a=1.0-smoothstep(0.85,1.0,t)
	,0.0,1.0,1.05)
	tween.tween_callback(anchor.queue_free)
	transients.append(anchor)

static func play_special_receipt(world,animator,layer:Node2D,transients:Array[Node2D],e:Dictionary,index:int,cave_id:String,project:Callable,visible:Callable,player_point:Callable,target_point:Callable)->void:
	var d:Dictionary=e.data
	if not world.animals.has(e.uid):return
	var a:Dictionary=world.animals[e.uid]
	if a.get("underground",{}).get("cave","")!=cave_id:return
	var conversion:Dictionary=d.get("conversion",d.get("max_conversion",{}))
	var transform:bool=e.kind in ["special_form_activated","special_form_visual_ended"]
	var form:Dictionary=d.get("form",{})
	if transform and form.get("kind")!="mega":return
	var released:bool=e.kind=="z_power_released" or e.kind=="special_form_activated"
	var typ:String=str(conversion.get("type",""))
	if transform:typ=str(world.Realtime.TransformSkill.types(world,a)[0])
	if typ=="":return
	var program:Dictionary=world.Realtime.Program.native_recipe(world,str(conversion.get("base","")))
	if program.is_empty():program={"mix":{typ:100},"carrier":"area"}
	program=program.duplicate(true);program.mix={typ:100}
	program.visual_z=e.kind.begins_with("z_power")
	program.visual_z_move=str(conversion.get("move","")) if program.visual_z else ""
	program.visual_max=d.has("max_conversion")
	program.visual_gmax=str(conversion.get("move","")) if str(conversion.get("move","")).begins_with("GMAX") else ""
	program.visual_mega=transform
	var point:Vector3=world.Motor.point3(world,a)
	if cave_id!="":
		var local:Vector2=world.Motor.point(a)
		point=Vector3(local.x,local.y,0.0)
	if e.kind=="z_power_released":play_z_resonance(world,animator,layer,transients,e,player_point,target_point,visible)
	var impacts:Array=[]
	if not released and not transform and int(conversion.get("power",0))>0:
		# The hit receipt owns the impact point and carrier. A missed
		# conversion must never create a pretend target impact.
		var seen:Dictionary={}
		for j in range(index-1,maxi(-1,index-80),-1):
			var hit:Dictionary=world.events[j];var hd:Dictionary=hit.data
			var rt:Dictionary=hd.get("rt",{})
			if hit.kind!="hit" or hd.get("attacker")!=e.uid or hd.get("session")!=d.session or int(rt.get("attack",-1))!=int(d.get("attack",d.get("rt",{}).get("attack",-1))) or seen.has(hit.uid):continue
			if rt.get("cave","")!=cave_id or not rt.get("target") is Array or not rt.get("source") is Array:continue
			var target:Vector2=world.Motor.unpack(rt.target);var source:Vector2=world.Motor.unpack(rt.source)
			var direction:Vector2=world.Entities.Heightfield.plane_project(world,target-source).normalized()
			var visual:Dictionary=animator.BattleVFX.Semantics.receipt_program(program,rt)
			impacts.append([Vector3(target.x,target.y,float(rt.get("target_z",0))),direction,visual])
			seen[hit.uid]=true
			if impacts.size()>=4:break
		if impacts.is_empty():return
	else:
		program.visual_form="area"
		impacts.append([point,Vector2.RIGHT,program])
	var stage:="release" if released else "impact"
	for impact in impacts:
		if transients.size()>=64:break
		var at:Vector2=project.call(impact[0])
		if not visible.call(at,100.0):continue
		var anchor:=Node2D.new();anchor.name="SpecialPowerRelease" if released else "SpecialPowerImpact"
		anchor.set_meta("receipt_vfx",true);anchor.set_meta("depth_point",impact[0]);anchor.set_meta("visual_extent",110.0)
		anchor.set_meta("special_receipt",e.kind)
		anchor.set_meta("special_light_type",typ)
		anchor.set_meta("exclusive_move",program.visual_gmax if program.visual_gmax!="" else program.visual_z_move)
		layer.add_child(anchor);anchor.position=at
		var visual:Dictionary=impact[2]
		var shape:String=animator.BattleVFX.Semantics.form(visual,visual.get("carrier","area"))
		var strength:float=1.7 if d.has("max_conversion") else 1.5
		animator.BattleVFX.sync(anchor,animator,visual,shape,stage,Vector2.ZERO,58.0 if released else 76.0,impact[1],int(d.get("tick",0)),strength,str(d.get("session",""))+":"+str(d.get("attack",index))+":"+str(e.kind))
		var audio:=AudioStreamPlayer2D.new();audio.name="ActionSound";audio.volume_db=-14.0;audio.max_distance=360.0;anchor.add_child(audio)
		var key:="tera_activate" if released or transform else "skill_"+typ
		var pitch:=0.86 if released else 0.78
		if not released and program.visual_z_move=="PULVERIZINGPANCAKE":key="impact";pitch=0.62
		elif not released and program.visual_z_move=="CATASTROPIKA":pitch=1.1
		if not animator.play_sound(anchor,key,pitch,"ActionSound","special_"+stage) and not released:animator.play_sound(anchor,"impact",0.8,"ActionSound","special_"+stage)
		if not anchor.has_node("BattleVFX"):
			if audio.playing:audio.finished.connect(anchor.queue_free)
			else:anchor.queue_free()
		transients.append(anchor)

static func carrier(program:Dictionary,shape:String)->String:
	return Semantics.form(program,shape)
static func contact(program:Dictionary,shape:String="")->bool:
	return Semantics.contact(program,shape)
static func plain_body(program:Dictionary)->bool:
	return Semantics.contact(program) and Semantics.neutral(program)
static func converted_visual(program:Dictionary,c:Dictionary)->Dictionary:
	if c.is_empty() or not c.get("type") is String or int(c.get("power",0))<=0:return program
	var out:=program.duplicate(false)
	out.erase("visual_materials")
	out.mix={c.type:100}
	out.visual_z=c.has("crystal")
	out.visual_z_move=str(c.move) if out.visual_z else ""
	out.visual_max=not out.visual_z
	out.visual_gmax=str(c.move) if str(c.move).begins_with("GMAX") else ""
	return out
static func suppress(program:Dictionary,shape:String,stage:String)->bool:
	if stage=="release" and (program.get("visual_z",false) or program.get("visual_max",false)):return false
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
			additive=effect_material(false,true)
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
	# Energy from a paid special move is visible in real darkness; normal
	# non-emissive attacks retain ambient lighting. Shared immutable mats.
	var emissive:bool=program.get("visual_z",false) or program.get("visual_max",false) or program.get("visual_mega",false)
	additive=effect_material(emissive,true)
	art.material=effect_material(emissive,false);halo.material=additive;accent.material=additive
	for stream in streams:stream.material=effect_material(emissive,false)
	var visual:=Semantics.describe(program,shape,stage)
	var elements:Array=atlas.ordered({"mix":visual.mix})
	var primary:String=elements[0] if not elements.is_empty() else "NORMAL"
	var secondary:String=elements[1] if elements.size()>1 else primary
	var components:Array=visual.components
	var extra:Dictionary=components[1+posmod(int(tick/6),components.size()-1)] if components.size()>1 else {}
	var accent_kind:String=extra.get("art","VFX_FLASH")
	var form:String=visual.form
	var key:=stage+":"+form+":"+str(visual.art)+":"+str(visual.part)+":"+str(visual.components.map(func(row):return [row.art,roundi(float(row.share)*20.0)]))
	key+=":"+str(program.get("visual_z",false))+":"+str(program.get("visual_max",false))+":"+str(program.get("visual_gmax",""))+":"+str(program.get("visual_z_move",""))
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
	var exclusive:Array=GMAX_ART.get(str(program.get("visual_gmax","")),[])
	var max_profile:Array=[]
	if stage in ["impact","flight","release"]:
		if program.get("visual_max",false):
			max_profile=MAX_ART.get(primary,[])
			# An exclusive G-Max attack uses its own atlas construction
			# during launch, flight and impact, not merely the last frame.
			if not max_profile.is_empty() and not exclusive.is_empty():
				max_profile=max_profile.duplicate()
				for i in range(3):max_profile[i]=exclusive[i]
		elif program.get("visual_z",false):max_profile=Z_ART.get(str(program.get("visual_z_move","")),[])
	if not max_profile.is_empty():gas_cloud=false
	short_contact=contact(program,shape) and stage in ["impact","flight"] and exclusive.is_empty() and max_profile.is_empty() and not program.get("visual_z",false)
	if gas_cloud and exclusive.is_empty() and max_profile.is_empty():
		configure_gas(visual,stage,tick,changed)
		return
	if short_contact:
		configure_contact(program,primary,stage,tick,changed)
		return
	if accent.material==null:
		accent.material=additive
	z_receipt=bool(program.get("visual_z",false))
	var empowered:bool=z_receipt or program.get("visual_max",false) or program.get("visual_mega",false)
	var blast:bool=visual.burst or (empowered and stage=="impact")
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
	if not luminous:accent.material=effect_material(emissive,false)
	var accent_color:=Color(bright.r,bright.g,bright.b,0.72) if luminous else Color(1,1,1,0.72)
	accent_color.a*=fade
	sprite(accent,atlas.frame(accent_kind,tick+8),extent*(0.72+burst_progress if blast else clampf(sqrt(float(extra.get("share",0.20))),0.22,0.85)),accent_color,phase*0.7)
	if blast:
		var burst_art:String=core if empowered else "VFX_BLAST"
		sprite(art,atlas.frame(burst_art,mini(24,int(burst_progress*24.0))),extent*(1.0+burst_progress*0.9),Color(bright.r,bright.g,bright.b,0.90*fade),heading.angle(),shape_stretch)
	elif impact:
		halo.hide()
		sprite(art,atlas.frame(core,tick),extent*0.7,Color(bright.r,bright.g,bright.b,0.88*fade),heading.angle(),shape_stretch)
		if stage=="space":
			sprite(halo,atlas.frame("VFX_RING",tick),extent*0.85,Color(bright.r,bright.g,bright.b,0.55*fade),0.0,Vector2(0.65,1.0))
	elif charge:
		sprite(art,atlas.frame("VFX_ORB",tick),extent*0.62,Color(bright.r,bright.g,bright.b,0.95))
	if z_receipt and stage=="release":
		sprite(halo,atlas.frame("VFX_RING",0),extent*1.5,Color(1,0.84,0.38,0.85))
		sprite(art,atlas.frame(core,tick),extent*0.86,Color(bright.r,bright.g,bright.b,0.95),heading.angle(),shape_stretch)
		sprite(accent,atlas.frame("VFX_SPARK",tick),extent*1.1,Color(1,0.94,0.65,0.9))
		accent.material=additive
	elif z_receipt and stage=="impact":
		accent.material=additive
		sprite(accent,atlas.frame("VFX_FLASH",4),extent*1.4,Color(1,0.92,0.68,0.8))
	elif stage=="flight":
		# Flying effects are elongated wakes, not identical shield bubbles.
		sprite(halo,atlas.frame("VFX_FLASH",4),extent*1.28,Color(bright.r,bright.g,bright.b,0.62),heading.angle(),Vector2(1.55,0.45))
		halo.position=-heading*extent*0.24
		if shape=="part_contact" or shape=="body_contact":
			sprite(art,atlas.frame("VFX_SLASH",tick),extent*1.15,Color.WHITE,heading.angle(),Vector2(1.1,0.8))
	else:
		halo.position=Vector2.ZERO
	if not max_profile.is_empty():
		var axis:Vector2=heading if stage=="flight" or max_profile[3]==0 else Vector2.DOWN if max_profile[3]==1 else Vector2.UP
		var angle:float=heading.angle() if stage=="flight" or max_profile[3]==0 else 0.0
		sprite(art,atlas.frame(max_profile[0],tick),extent*1.35,Color.WHITE,angle,max_profile[1])
		art.position=-axis*extent*0.20 if max_profile[3]!=0 else Vector2.ZERO
		accent.material=additive
		sprite(accent,atlas.frame(max_profile[2],tick+8),extent*0.95,Color(bright.r,bright.g,bright.b,0.85),angle)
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
		if not max_profile.is_empty():
			p.texture=atlas.frame(max_profile[2] if i==0 else max_profile[0],tick+i*4)
			tex_size=maxf(1.0,maxf(p.texture.get_width(),p.texture.get_height())) if p.texture!=null else 1.0
			p.direction=-heading if stage=="flight" else heading if max_profile[3]==0 else Vector2.DOWN if max_profile[3]==1 else Vector2.UP
			p.spread=minf(45.0,float(max_profile[4])) if stage=="flight" else float(max_profile[4]);p.gravity=Vector2(0,float(max_profile[5]))
			p.amount=mini(p.amount,28)
		if components.size()>1:p.amount=clampi(roundi(float(p.amount)*maxf(0.15,float(component.share))),2,20)
		p.scale_amount_min=particle_size*0.45/tex_size; p.scale_amount_max=particle_size/tex_size
		p.color=Color(bright.r,bright.g,bright.b,0.95) if i==0 else Color.WHITE if i==1 else Color(1,1,1,0.80)
		p.emission_shape=CPUParticles2D.EMISSION_SHAPE_SPHERE if field or charge else CPUParticles2D.EMISSION_SHAPE_POINT
		p.emission_sphere_radius=span*0.38
		p.local_coords=charge
		p.radial_accel_min=-95.0 if charge else 0.0; p.radial_accel_max=-60.0 if charge else 0.0
		p.tangential_accel_min=15.0 if charge else 0.0; p.tangential_accel_max=35.0 if charge else 0.0
		p.position=Vector2.ZERO
		if max_profile.size()>6:
			match str(max_profile[6]):
				"twist":
					p.tangential_accel_min=80.0;p.tangential_accel_max=150.0
					p.radial_accel_min=-45.0;p.radial_accel_max=-20.0
				"inward":
					if impact:
						p.emission_shape=CPUParticles2D.EMISSION_SHAPE_SPHERE
						p.emission_sphere_radius=span*0.65
						p.radial_accel_min=-200.0;p.radial_accel_max=-120.0
						p.initial_velocity_min=2.0;p.initial_velocity_max=28.0
				"shower":
					if impact:
						p.position=Vector2(0,-span*0.48)
						p.emission_shape=CPUParticles2D.EMISSION_SHAPE_RECTANGLE
						p.emission_rect_extents=Vector2(span*0.35,span*0.10)
				"shell":
					if impact:
						p.emission_shape=CPUParticles2D.EMISSION_SHAPE_SPHERE
						p.emission_sphere_radius=span*0.22
						p.radial_accel_min=35.0;p.radial_accel_max=85.0
				"wake":
					p.direction=-heading;p.spread=minf(p.spread,45.0)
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
		var p:=streams[i];p.emitting=false;p.position=Vector2.ZERO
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
	var empowered:bool=program.get("visual_z",false) or program.get("visual_max",false)
	var size:=clampf(span*(0.70 if empowered else 0.45),8.0,46.0 if empowered else 18.0)
	halo.hide();halo.position=Vector2.ZERO;accent.hide()
	var kind:=impact_art(program,primary)
	var visual:=Semantics.describe(program,"",stage)
	if not is_hit: kind="VFX_SLASH" if visual.part in ["wing","claw","tail","talon"] or float(program.get("visual_speed",0.0))>120.0 else visual.art
	sprite(art,atlas.frame(kind,tick),size,Color(1,1,1,0.80*(1.0-progress) if is_hit else 0.38),heading.angle(),Vector2(1.0,0.65) if is_hit else Vector2(1.4,0.35))
	art.position=Vector2.ZERO if is_hit else -heading*size*0.5
	if not changed: return
	for i in range(streams.size()):
		var p:=streams[i];p.emitting=false;p.position=Vector2.ZERO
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
