extends RefCounted
## One data-driven atlas renderer for every registered form. Uses existing
## locomotion poses, paid field position and existing elemental artwork.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Scope=preload("res://runtime/ecology/ecology_visual_scope.gd")
const Construct=preload("res://runtime/ecology/ecology_skill_construct.gd")
static var energy_shader:Shader
# These are crop rectangles in existing local artwork. One data row per
# anatomical role, not one animation or texture per skill.
const PART_ART={
	"wing":["PIDGEOT",Rect2(4,2,25,42),"wing"],
	"hand":["shape_hands",Rect2(82,272,34,35),"side"],
	"foot":["MACHOP",Rect2(19,43,12,16),"foot"],
	"tail":["RATTATA",Rect2(35,91,19,25),"rear"],
	"claw":["SCYTHER",Rect2(8,95,26,20),"side"],
	"talon":["PIDGEOT",Rect2(20,45,12,12),"foot"],
	"mouth":["shape_bite",Rect2(28,64,140,44),"mouth"],
	"beak":["PIDGEOT",Rect2(27,27,11,13),"mouth"],
	"body":["",Rect2(),"center"]
}
static func material(tint:Color)->ShaderMaterial:
	if energy_shader==null:
		energy_shader=Shader.new()
		energy_shader.code="""shader_type canvas_item;
uniform vec4 energy_color : source_color = vec4(0.5,0.8,1.0,1.0);
varying vec4 vertex_tint;
void vertex(){ vertex_tint=COLOR; }
void fragment(){
	vec4 tex = texture(TEXTURE,UV);
	float value = dot(tex.rgb,vec3(0.299,0.587,0.114));
	vec3 light = mix(energy_color.rgb*0.35, mix(energy_color.rgb,vec3(1.0),0.75),value);
	COLOR=vec4(light,tex.a*0.92)*vertex_tint;
}"""
	var m:=ShaderMaterial.new();m.shader=energy_shader;m.set_shader_parameter("energy_color",tint)
	return m
static func direction(v:Vector3)->int:
	return (6 if v.x>=0 else 4) if absf(v.x)>absf(v.y) else (2 if v.y>=0 else 8)
static func part_texture(animator,part:String,body:Sprite2D)->Texture2D:
	var art:Array=PART_ART[part]
	var asset:String=art[0]
	var base:Texture2D=body.texture if asset=="" else animator.texture(asset)
	if base==null:return null
	var key:=part+":"+str(base.get_instance_id())
	if animator.shape_part_textures.has(key):return animator.shape_part_textures[key]
	var rect:Rect2=art[1]
	if asset=="":rect=Rect2(Vector2.ZERO,Vector2(base.get_size())/4.0)
	var source:=base.get_image().get_region(Rect2i(rect))
	var used:=source.get_used_rect()
	if used.size.x<=0 or used.size.y<=0:return null
	var crop:=AtlasTexture.new();crop.atlas=base;crop.region=Rect2(rect.position+Vector2(used.position),Vector2(used.size))
	crop.filter_clip=true;animator.shape_part_textures[key]=crop
	return crop
static func clear_parts(node:Node2D)->void:
	var old:=node.get_node_or_null("ShapeParts")
	if old!=null:
		node.remove_child(old);old.queue_free()
## The same root-and-tip pose works for every anatomical component. The
## existing contact endpoint owns strike extension; pose timing owns idle
## flex/gait and flight. Neither creates physical movement or a hit.
static func sync_parts(animator,node:Node2D,body:Sprite2D,a:Dictionary,age:float,near:bool)->void:
	var shape:Dictionary=a.get("body_shape",{})
	var parts:Dictionary=shape.get("parts",{})
	if not near or parts.is_empty() or not a.alive or a.hp<=0 or a.is_egg:
		clear_parts(node);return
	var group:Node2D=node.get_node_or_null("ShapeParts")
	if group==null:
		group=Node2D.new();group.name="ShapeParts";node.add_child(group)
	var wanted:Dictionary={}
	var dims:Vector2=animator.body.dimensions(body)
	var tint:Color=animator.SkillProgram.color({"mix":shape.mix})
	var flying:=Profiles.airborne(a)
	var facing:=Vector2.LEFT if body.frame_coords.y==1 else Vector2.RIGHT if body.frame_coords.y==2 else Vector2.DOWN if body.frame_coords.y==0 else Vector2.UP
	for part in parts:
		if not PART_ART.has(part):continue
		var tex:=part_texture(animator,part,body)
		if tex==null:continue
		var count:int=int(parts[part][0]);var length_scale:float=float(parts[part][1])/100.0
		var role:String=PART_ART[part][2]
		for i in range(count):
			var key:=str(part)+"_"+str(i);wanted[key]=true
			var limb:Sprite2D=group.get_node_or_null(key)
			if limb==null:
				limb=Sprite2D.new();limb.name=key;limb.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;group.add_child(limb)
				limb.material=material(tint)
			limb.texture=tex
			var side:float=-1.0 if i%2==0 else 1.0
			var pair_shift:float=float(i/2)*dims.y*0.16
			var anchor:String=role if role in ["mouth","rear","foot","center"] else "wing_left" if side<0 else "wing_right"
			var origin:Vector2=animator.body.anchor(body,a,anchor)
			var base_dir:=Vector2(side,0.0)
			if role=="foot":base_dir=Vector2(side*0.3,1.0);origin.x+=side*dims.x*0.22
			elif role=="rear":base_dir=-facing
			elif role=="mouth":base_dir=facing
			elif role=="center":base_dir=Vector2(side*0.5,0.3)
			origin.y+=pair_shift
			var extent:float=maxf(5.0,dims.length()*(0.58 if role=="wing" else 0.28))*length_scale
			var oscillation:=sin(age*TAU*(3.5 if flying and role=="wing" else 1.0)+float(i/2)*0.7)
			var angle:=oscillation*(0.85 if flying and role=="wing" else 0.08 if role=="wing" else 0.16)
			if role=="foot":angle=sin(float(node.get_meta("gait_phase",0.0))*TAU+float(i)*PI)*0.45
			var vector:=base_dir.normalized().rotated(angle*side)*extent
			if i==0 and node.get_meta("rt_phase","")=="dash" and node.get_meta("rt_visual_part","")==part and node.has_meta("rt_body_offset"):
				var endpoint:Vector2=node.get_meta("rt_body_offset")+Vector2(0,animator.body.anchor(body,a,"center").y)
				vector=endpoint-origin
			# The donor limb points left; transform its root toward the
			# requested endpoint. The mirror retains the original pixels.
			var source_size:=Vector2(tex.get_size())
			limb.position=origin
			limb.offset=Vector2(-source_size.x*0.42,0.0)
			limb.scale=Vector2.ONE*maxf(0.05,vector.length()/maxf(source_size.x,source_size.y))
			limb.rotation=vector.angle()-PI
			limb.z_index=-1 if role=="wing" or role=="rear" else 1
			limb.show()
	for child in group.get_children():
		if not wanted.has(str(child.name)):group.remove_child(child);child.queue_free()
## The field motor's last successful transport is the only seat witness.
## No persistent passenger state and no change to the body world position.
static func seat(w,node:Node2D,a:Dictionary,views:Dictionary)->Vector2:
	var id:String=w.get_meta("construct_support",{}).get(a.uid,"")
	if id=="" or not w.world_fields.has(id):return Vector2.ZERO
	var root:Node2D=views.get("world:"+id+":body")
	if root==null or not root.visible:return Vector2.ZERO
	var c:=Construct.policy(w.world_fields[id].field.paid.program)
	return node.to_local(root.to_global(Vector2(0,-float(c.width)*0.45)))
static func sync(w,layer:Node2D,views:Dictionary,wanted:Dictionary,animator,id:String,row:Dictionary,st:Dictionary)->bool:
	var f:Dictionary=row.field;var p:Dictionary=f.paid.program;var c:=Construct.policy(p)
	var form:String=c.get("form","")
	if form=="":return false
	var at:Vector3=st.point;var pos:Vector2=w.Entities.Heightfield.project(w,at,Vector2(16,22))
	var span:=float(c.width)*2.0
	if not Scope.intersects(layer,layer.to_global(pos),Vector2.ONE*(span+12.0)):return true
	var tex:Texture2D=animator.texture(form)
	if tex==null:return false
	var key:="world:"+id+":body";wanted[key]=true
	if not views.has(key):
		var root:=Node2D.new();root.z_index=1;layer.add_child(root);views[key]=root
		var sprite:=Sprite2D.new();sprite.name="Form";sprite.hframes=4;sprite.vframes=4;sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;root.add_child(sprite)
		sprite.material=material(w.Realtime.Program.color(p))
	var root:Node2D=views[key];var sprite:Sprite2D=root.get_node("Form")
	var tick:int=int(row.get("last_frame",f.start));var age:=maxi(0,tick-int(f.start))
	var prior:Vector3=w.WorldFields.center_at(f,tick-1,row.get("motion",[]))
	var delta:=at-prior;var moving:=delta.length()>0.01
	var facing:Vector3=delta if moving else st.heading
	var screen:Vector2=w.Entities.Heightfield.project_heading(w,facing)
	var actor:Dictionary={"species_id":form,"is_egg":false,"alive":true,"hp":1,"attached":"","direction":direction(Vector3(screen.x,screen.y,0)),"activity":"rest","space_airborne":at.z>0.01}
	var action:="rest"
	if at.z>0.01 and Profiles.flies(actor):action="fly"
	elif moving:action="swim" if Profiles.aquatic_resident(actor) else "crawl"
	actor.activity=action
	var pose:=Actions.pose(action,float(age)*w.Motor.DT,actor)
	# Existing ground gait is driven by the actual swept motion, not a
	# separately running clock. No advance while the field is stationary.
	if action=="crawl" or action=="swim":
		var phase:float=float(root.get_meta("gait_phase",0.0))
		if tick!=int(root.get_meta("gait_tick",-1)):
			var previous:Vector3=root.get_meta("gait_point",prior)
			phase=fposmod(phase+minf(previous.distance_to(at),span)/maxf(4.0,span*0.6),1.0)
			root.set_meta("gait_phase",phase);root.set_meta("gait_tick",tick);root.set_meta("gait_point",at)
		pose.frame=int(phase*4.0) if moving else 0
	var frame:=clampi(int(pose.frame),0,3)
	sprite.texture=tex;sprite.frame_coords=Vector2i(frame,int(actor.direction)/2-1)
	var bounds:Rect2=animator.body.bounds(tex,sprite.frame)
	var extent:Vector2=animator.body.atlas_metrics(tex,1.0).max_px if not root.has_meta("atlas_extent") else root.get_meta("atlas_extent")
	root.set_meta("atlas_extent",extent)
	var factor:=span/maxf(1.0,maxf(extent.x,extent.y))
	sprite.offset=Vector2(-bounds.get_center().x,-bounds.end.y)
	sprite.scale=Vector2(pose.scale)*factor;sprite.rotation=pose.rotation
	sprite.position=Vector2(0,span*0.25)
	root.position=pos
	root.set_meta("depth_point",at)
	var remaining:=float(w.WorldFields.source_budget(row))/maxf(1.0,float(f.paid.stamina_cost))
	sprite.modulate=Color(1,1,1,clampf(0.55+remaining*0.45,0.55,1.0))
	# The exact same visible-only VFX pipeline used for other carriers.
	# Keep the readable silhouette in front of the elemental halo.
	animator.BattleVFX.sync(root,animator,p,"ball","field",Vector2(0,span*0.2),span*0.55,screen,age,0.5)
	return true
