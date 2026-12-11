extends RefCounted
## Calibrate visible bounds, not transparent 64px cells. Sprite anchor is feet;
## other anchors are normalized within the current directional frame.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const TEMPLATES={"worm":{"mouth":[0.20,0.23],"foot":[0.5,0.95],"wing":[0.5,0.5],"material":"organic","locomotion":"crawl"},"fixed":{"mouth":[0.5,0.35],"foot":[0.5,0.92],"wing":[0.5,0.5],"material":"organic","locomotion":"none"},"winged":{"mouth":[0.5,0.48],"foot":[0.5,0.88],"wing":[0.15,0.35],"material":"organic","locomotion":"fly"},"bird":{"mouth":[0.18,0.35],"foot":[0.5,0.95],"wing":[0.35,0.55],"material":"organic","locomotion":"fly"},"biped":{"mouth":[0.5,0.18],"foot":[0.5,0.95],"wing":[0.5,0.5],"material":"organic","locomotion":"walk"},"quadruped":{"mouth":[0.15,0.35],"foot":[0.5,0.95],"wing":[0.5,0.5],"material":"organic","locomotion":"walk"},"serpent":{"mouth":[0.2,0.2],"foot":[0.5,0.95],"wing":[0.5,0.5],"material":"organic","locomotion":"crawl"},"aquatic":{"mouth":[0.2,0.4],"foot":[0.5,0.9],"wing":[0.7,0.5],"material":"organic","locomotion":"swim"},"floating":{"mouth":[0.5,0.4],"foot":[0.5,0.95],"wing":[0.5,0.5],"material":"organic","locomotion":"hover"}}
var frames:Dictionary={}
## Per-template segment parameters, consumed by the shared renderer. Non-family
## body types are reusable contracts, not a claim of tested species assets.
const SEGMENTS={"worm":[0.15,2.2,0.25],"fixed":[0.012,0.7,0.025],"winged":[0.028,3.2,0.05],"bird":[0.018,3.0,0.025],"biped":[0.05,2.0,0.08],"quadruped":[0.07,2.4,0.10],"serpent":[0.18,1.8,0.24],"aquatic":[0.12,2.8,0.16],"floating":[0.025,0.9,0.05]}
const GROUND_GAIT=["rodent_carry","crawl","seek_play","chase","climb","race_run","leaf_carry","shore_step","obstacle_step","branch_step","play_crawl"]
static func uses_ground_gait(body_type:String,action:String)->bool:
	return body_type in ["worm","serpent"] and action in GROUND_GAIT
static func gait_shape(phase:float,moving:bool)->Vector2:
	if not moving: return Vector2.ZERO
	var gather:=pow(sin(fposmod(phase,1.0)*PI),2.0)
	return Vector2(0.055*gather,0.045*gather)
## Future species provide an explicit profile and measured atlas. Capabilities
## never fabricate movement support just because a sprite exists.
const CAPABILITIES={"worm":["ground","climb","compress"],"fixed":["attached","compress"],"winged":["ground","air","wing"],"bird":["ground","air","wing","grasp"],"biped":["ground","grasp"],"quadruped":["ground","stride"],"serpent":["ground","compress"],"aquatic":["water","swim"],"floating":["air","hover"]}
# Body volumes are separate from projected opaque atlas bounds. These
# are measured conservative family values; unsupported templates need
# their own explicit measured profile before instantiation.
static func collision_volume(a:Dictionary)->Vector3:
	if preload("res://runtime/ecology/ecology_human_skill.gd").is_actor(a):return Vector3(12,10,22)
	var dims:Array=Profiles.declaration(a.get("battle_transform",{}).get("species",a.species_id)).get("volume",[0,0,0])
	var nominal:Vector3=Vector3(10,10,11) if a.is_egg else Vector3(dims[0],dims[1],dims[2])
	return nominal*Profiles.Size.geometry_axes(a)
## A single slab intersection for locomotion, limbs and material carriers.
## Solid motion uses an open interior; contact effects include the boundary.
static func sweep_fraction(from:Variant,to:Variant,center:Variant,extent:Variant,strict:bool=false,margin:float=0.0)->float:
	var delta:Variant=to-from
	var low:=0.0; var high:=1.0
	var epsilon:=0.00001 if strict else 0.000001
	for axis in range(2 if from is Vector2 else 3):
		var half:float=extent[axis]+margin
		if absf(delta[axis])<epsilon:
			var distance:=absf(from[axis]-center[axis])
			if distance>half or (strict and distance==half):return -1.0
			continue
		var x:float=(center[axis]-half-from[axis])/delta[axis]
		var y:float=(center[axis]+half-from[axis])/delta[axis]
		low=maxf(low,minf(x,y));high=minf(high,maxf(x,y))
		if low>high or (strict and low==high):return -1.0
	return low
static func supports(body_type:String,capability:String)->bool:
	return CAPABILITIES.get(body_type,[]).has(capability)
func atlas_metrics(texture:Texture2D,scale_factor:float)->Dictionary:
	var extent:=Vector2.ZERO; var minimum:=Vector2.INF
	for frame in range(16):
		var d:=bounds(texture,frame).size*scale_factor
		extent=extent.max(d); minimum=minimum.min(d)
	return {"max_px":extent,"min_px":minimum,"ground_radius_tiles":clampf(extent.x/64.0,0.15,1.5)}
static func deformation(body_type:String,action:String,phase:float)->Vector2:
	var tuning:Array=SEGMENTS.get(body_type,SEGMENTS.fixed)
	var amplitude:=0.0
	if action in ["crawl","seek_play","chase","climb","race_run","leaf_carry","shore_step","obstacle_step","branch_step","fly","race_fly","formation_fly","glide","dive","pull_up"]:
		amplitude=float(tuning[0])
	elif action=="groom": amplitude=float(tuning[2])*absf(sin(phase*PI))
	elif action in ["eat_leaf","spin","play_leaf","leaf_push","leaf_toss","leaf_pick","leaf_pass","leaf_receive","nest_deposit"]: amplitude=float(tuning[0])*0.8
	elif body_type=="fixed" and action in ["pupa","pupa_sense","pupa_react"]: amplitude=float(tuning[0])
	return Vector2(minf(amplitude,0.035),float(tuning[1]))
static func wing_flex(body_type:String,action:String,phase:float)->float:
	if body_type not in ["winged","bird"]: return 0.0
	# The original atlas contains real wing poses. Do not layer an
	# independent second flapping oscillator over those frames.
	if action=="glide": return 0.006*sin(phase*TAU)
	if action=="groom": return 0.018*sin(phase*TAU)*sin(phase*PI)
	return 0.0
func bounds(texture:Texture2D,frame:int)->Rect2:
	var key:=str(texture.get_instance_id())+":"+str(frame)
	if not frames.has(key):
		var im:=texture.get_image(); var size:=Vector2i(im.get_width()/4,im.get_height()/4)
		var rect:=im.get_region(Rect2i(Vector2i(frame%4,frame/4)*size,size)).get_used_rect()
		frames[key]=Rect2(Vector2(rect.position)-Vector2(size)/2.0,Vector2(rect.size))
	return frames[key]
static func shader_float(material:ShaderMaterial,key:String,fallback:float=0.0)->float:
	var value:Variant=material.get_shader_parameter(key)
	return float(value) if value is float or value is int else fallback
static func mouth_uv(body_type:String,row:int,profile:Dictionary={})->Vector2:
	if profile.has("mouth_uv"):
		var point:Array=profile.mouth_uv[row]
		return Vector2(point[0],point[1])
	# Mouth, not antenna/eye. The same landmarks are used for world contact
	# placement and every food/voice effect in the renderer.
	var uv:=Vector2(TEMPLATES[body_type].mouth[0],TEMPLATES[body_type].mouth[1])
	if body_type=="worm": uv=Vector2(0.15,0.47) if row in [1,2] else Vector2(0.5,0.60)
	elif body_type=="bird": uv=Vector2(0.12,0.43) if row in [1,2] else Vector2(0.5,0.48)
	elif body_type=="quadruped": uv=Vector2(0.12,0.62) if row in [1,2] else Vector2(0.5,0.60)
	elif body_type=="winged": uv=Vector2(0.16,0.66) if row in [1,2] else Vector2(0.5,0.70)
	if row==2: uv.x=1.0-uv.x
	if row in [0,3]: uv.x=0.5
	return uv
func anchor(s:Sprite2D,a:Dictionary,kind:String)->Vector2:
	var profile:Dictionary=Profiles.get_profile(a); var t:Dictionary=TEMPLATES[profile.body]
	var b:=bounds(s.texture,s.frame)
	var uv:=Vector2(0.5,0.5)
	if t.has(kind): uv=Vector2(t[kind][0],t[kind][1])
	if kind=="mouth": uv=mouth_uv(str(profile.body),s.frame_coords.y,profile)
	if kind=="wing_left": uv=Vector2(0.15,0.35)
	if kind=="wing_right": uv=Vector2(0.85,0.35)
	if kind=="rear":
		uv=Vector2(0.80 if s.frame_coords.y==1 else 0.20 if s.frame_coords.y==2 else 0.5,0.78)
	# Match the shader's piecewise displacement in the same opaque frame.
	# This keeps food, silk, voice and wing effects on the actual segment.
	var material:=s.material as ShaderMaterial
	if material!=null:
		var side:float=shader_float(material,"side_view",1.0)
		var amp:float=shader_float(material,"amplitude")
		var wave:float=shader_float(material,"wave")
		var compress:=shader_float(material,"crawl_compress")
		var arch:=shader_float(material,"crawl_arch")
		var pitch:=shader_float(material,"head_pitch")
		if side>0.5:
			var h:=uv.x if shader_float(material,"facing_sign",1.0)>0 else 1.0-uv.x
			var envelope:=pow(sin(clampf(h,0,1)*PI),2.0)
			uv.y=1.0+(uv.y-1.0)*maxf(0.8,1.0+pitch*smoothstep(0.35,0.9,h))
			uv.y-=envelope*(arch*(0.8+0.2*h)+amp*sin(wave))
			uv.x=0.5+(uv.x-0.5)*(1.0-compress)
		else: uv.y=1.0+(uv.y-1.0)*maxf(0.8,1.0-compress*0.6+pitch)
		var flex:float=shader_float(material,"wing_flex")
		uv.y+=flex*pow(absf(uv.x-0.5)*2.0,1.6)
	return s.transform*(b.position+b.size*uv+s.offset)
func dimensions(s:Sprite2D)->Vector2:
	return bounds(s.texture,s.frame).size*s.scale.abs()
