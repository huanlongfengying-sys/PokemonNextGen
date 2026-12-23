extends RefCounted
## Small world-space textured surfaces. Geometry is presentation only;
## the existing building ledger, access and collision own all gameplay.
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
const CARDINAL=[Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT]
const ROOF_LEVEL:=48.0
## Asset families select a composition of the same surfaces, not new
## gameplay types. Unknown artwork keeps its original alpha silhouette.
const SURFACE_ART=["mat","pressure_plate","pipe","drain","conveyor","guide_rail_h","guide_rail_v","shaft","bridge"]
const TABLE_ART=["table","bench","bed","platform"]
static var silhouette_cache:Dictionary={}
static func kind(r:Dictionary)->String:
	var t:=B.type_of(r);var s:Dictionary=B.TYPES.get(t,{})
	if s.get("deck",false):return "access" if s.get("access","")!="" else "deck"
	if B.layer(t)==1 and not s.get("planter",false):return "ground"
	if s.get("roof_cover",false) or s.has("shade") or s.get("span_support",false):return "roof"
	if s.get("boundary",false) or s.get("support",false) or B.base_type(r) in ["ECO_BUILD_FENCE","ECO_BUILD_FENCE_GATE","ECO_BUILD_RAILING","ECO_BUILD_SLUICE"]:return "wall"
	if s.is_empty():return ""
	if s.get("art","") in SURFACE_ART and not s.get("solid",false):return "low_surface"
	if s.get("base_art",s.get("art","")) in TABLE_ART:return "supported_surface"
	# Fire and other animated/cutout art is still genuine depth-bearing
	# 2.5D; do not stretch a flame or a wheel onto a solid box.
	if s.has("lit_art") or s.get("art","").begins_with("item:"):return ""
	return "relief"
static func face(out:Array,tex:Texture2D,points:Array,normal:Vector2=Vector2.ZERO,shade:float=1.0,strip:bool=false)->void:
	if tex==null:return
	var size:=Vector2(tex.get_size());var top:=0.0
	if strip:size.y=maxf(1.0,minf(size.y,6.0))
	out.append({"points":points,"normal":normal,"texture":tex,"uv":PackedVector2Array([Vector2(0,top),Vector2(size.x,top),size,Vector2(0,size.y)]),"shade":shade})
static func v(p:Vector2,z:float)->Vector3:return Vector3(p.x,p.y,z)
static func corners(half:Vector2)->Array:
	return [Vector2(-half.x,-half.y),Vector2(half.x,-half.y),Vector2(half.x,half.y),Vector2(-half.x,half.y)]
static func box(out:Array,side:Texture2D,top:Texture2D,half:Vector2,z0:float,z1:float,origin:Vector2=Vector2.ZERO,strip_top:bool=false)->void:
	var c:=corners(half)
	for i in range(4):
		var j:=(i+1)%4;var a:Vector2=c[i]+origin;var b:Vector2=c[j]+origin
		var n:=Vector2(b.y-a.y,a.x-b.x).normalized()
		face(out,side,[v(a,z1),v(b,z1),v(b,z0),v(a,z0)],n,0.78 if i%2==0 else 0.65)
	face(out,top,c.map(func(p):return v(p+origin,z1)),Vector2.ZERO,1.0,strip_top)
static func relief(out:Array,tex:Texture2D,dim:Vector2,base:float,thickness:float)->void:
	# Extrude the original opaque artwork, including irregular outlines.
	# Side pixels sample its existing silhouette boundary; no generated art.
	var size:=Vector2(tex.get_size());var half:=dim.x*0.5;var thick:=thickness*0.5
	for side in [-1.0,1.0]:
		var y:float=side*thick
		face(out,tex,[Vector3(-half,y,base+dim.y),Vector3(half,y,base+dim.y),Vector3(half,y,base),Vector3(-half,y,base)],Vector2(0,side),1.0 if side>0 else 0.86)
	var key:=tex.get_instance_id()
	if not silhouette_cache.has(key):
		var bitmap:=BitMap.new();bitmap.create_from_image_alpha(tex.get_image(),0.35)
		silhouette_cache[key]=bitmap.opaque_to_polygons(Rect2i(Vector2i.ZERO,Vector2i(size)),1.5)
	for contour:PackedVector2Array in silhouette_cache[key]:
		for i in range(contour.size()):
			var a:=contour[i];var b:=contour[(i+1)%contour.size()];var normal2:Vector2=(b-a).orthogonal().normalized()
			var p:Vector2=a/size*dim;var q:Vector2=b/size*dim
			var normal:=Vector2(normal2.x,0)
			# Front/back quads provide the alpha-cut silhouette. Contour
			# walls provide real thickness; both sides sample nearby art.
			var points:=[Vector3(p.x-half,-thick,base+dim.y-p.y),Vector3(q.x-half,-thick,base+dim.y-q.y),Vector3(q.x-half,thick,base+dim.y-q.y),Vector3(p.x-half,thick,base+dim.y-p.y)]
			var inner:=normal2*1.0
			var aa:Vector2=(a+inner).clamp(Vector2.ZERO,size-Vector2.ONE*0.5);var bb:Vector2=(b+inner).clamp(Vector2.ZERO,size-Vector2.ONE*0.5)
			out.append({"points":points,"normal":normal,"texture":tex,"uv":PackedVector2Array([aa,bb,bb,aa]),"shade":0.74})
static func access_direction(w,r:Dictionary)->Vector2:
	var p:Vector2i=w.pos(r.cell)
	for d in CARDINAL:
		if B.elevated(B.elevated_at(p+d,w.resources)):return Vector2(d)
	return Vector2.UP
static func ground_profile(w,r:Dictionary)->PackedFloat32Array:
	return H.visual_profile(w,w.pos(r.cell))
static func profile_lift(profile:PackedFloat32Array,p:Vector2)->float:
	for i in range(1,9):
		var j:=i%8+1;var a:Vector2=H.SURFACE_POINTS[i];var b:Vector2=H.SURFACE_POINTS[j]
		var u:=p.cross(b)/a.cross(b);var v0:=a.cross(p)/a.cross(b)
		if u>=-0.0001 and v0>=-0.0001 and u+v0<=1.0001:
			return H.display_elevation(profile[0])*(1.0-u-v0)+H.display_elevation(profile[i])*u+H.display_elevation(profile[j])*v0-H.display_elevation(profile[0])
	return 0.0
static func geometry(w,r:Dictionary,tex:Texture2D,profile:PackedFloat32Array=PackedFloat32Array())->Array:
	var out:Array=[];var t:=B.type_of(r);var s:Dictionary=B.TYPES[t];var typ:=kind(r)
	if profile.is_empty():profile=ground_profile(w,r)
	var upper:=32.0 if B.upper(r) else 0.0
	var storeys:=preload("res://runtime/ecology/ecology_kanto_floors.gd").height_for(w,r)
	var material:String=s.get("material","wood")
	var floor_tex:=B.texture(material+"_floor" if material in ["stone","brick","steel","glass"] else "floor")
	var wall_tex:=B.texture(material+"_wall" if material in ["stone","brick","steel","glass"] else "wall")
	match typ:
		"low_surface":
			var span:=Vector2(s.size)*0.5;var z:=upper+1.0
			box(out,tex,tex,span,upper,z)
		"supported_surface":
			var span:=Vector2(s.size)*0.5;var tall:=clampf(float(s.size.y)*0.34,8.0,18.0)
			var leg:=Vector2.ONE*2.0
			for x in [-1.0,1.0]:
				for y in [-1.0,1.0]:box(out,wall_tex,wall_tex,leg,upper,upper+tall-3.0,Vector2(x,y)*(span-Vector2.ONE*3.0),true)
			box(out,wall_tex,tex,span,upper+tall-3.0,upper+tall)
		"relief":
			var dim:Vector2=s.size
			relief(out,tex,dim,upper,clampf(float(s.get("collision_half_width",dim.x*0.25))*2.0,4.0,dim.x*0.6))
		"ground":
			# Exactly the terrain's own eight support triangles. Adjacent
			# floor/foundation/road tiles meet on walkable inclines without
			# lifting the physical ground or inventing a separate collision map.
			var dims:=Vector2(tex.get_size());var base:=H.display_elevation(profile[0])
			# A single material, one center fan, exactly the same eight
			# triangles in the same order. Keep explicit indices for Canvas2D.
			var merge:bool=w.get_meta("exact_ground_face_merge",true)
			var fans:Array=[]
			if merge:fans.append([0,1,2,3,4,5,6,7,8,1])
			else:
				for i in range(1,9):fans.append([0,i,i%8+1])
			for ids in fans:
				var points:Array=[];var uv:=PackedVector2Array()
				for j in ids:
					var p:Vector2=H.SURFACE_POINTS[j]
					points.append(v(p,H.display_elevation(profile[j])-base))
					uv.append((p+Vector2(16,16))/32.0*dims)
				out.append({"points":points,"normal":Vector2.ZERO,"texture":tex,"uv":uv,"shade":1.0,"ground_fan":merge})
		"roof":
			# Roofs are shelter, not walkable upper decks. Align with the full
			# standard wall collision height; walkable platforms remain at 32.
			var span:=Vector2(s.size)*0.5
			var rise:Array=r.building.get("roof_rise",[])
			if rise.size()==4:
				var c:=corners(span)
				for i in range(4):
					var j:=(i+1)%4;var a:Vector2=c[i];var b:Vector2=c[j]
					var n:=Vector2(b.y-a.y,a.x-b.x).normalized()
					var rim:=B.layer_at(w,w.pos(r.cell)+Vector2i(n.round()),0).is_empty()
					var lower_a:float=ROOF_LEVEL-3.0 if rim else ROOF_LEVEL+rise[i]-3.0
					var lower_b:float=ROOF_LEVEL-3.0 if rim else ROOF_LEVEL+rise[j]-3.0
					face(out,tex,[v(a,ROOF_LEVEL+rise[i]),v(b,ROOF_LEVEL+rise[j]),v(b,lower_b),v(a,lower_a)],n,0.72,true)
				var points:Array=[]
				for i in range(4):points.append(v(c[i],ROOF_LEVEL+rise[i]))
				face(out,tex,points,Vector2.ZERO,1.0)
			else:
				box(out,tex,tex,span,ROOF_LEVEL-3.0,ROOF_LEVEL,Vector2.ZERO,true)
			# Keep the original full roof image on the roof face.
			out[-1].uv=PackedVector2Array([Vector2.ZERO,Vector2(tex.get_width(),0),Vector2(tex.get_size()),Vector2(0,tex.get_height())])
		"deck":
			box(out,wall_tex,floor_tex,Vector2(16,16),28.0,32.0,Vector2.ZERO,false)
		"wall":
			var half:float=s.get("collision_half_width",16.0);var tall:float=2.0*float(s.get("collision_height",16.0))
			if r.building.get("open",false):
				# Open passage remains open; the original open-door art is used on a thin, fixed world-space jamb.
				box(out,tex,wall_tex,Vector2(2,half),upper,upper+tall,Vector2(-half+2,0),true)
			else:box(out,tex,tex,Vector2(half,half),upper,upper+tall,Vector2.ZERO,true)
		"access":
			var d:=access_direction(w,r);var tangent:=Vector2(-d.y,d.x);var mode:String=s.get("access","")
			if mode=="ladder" or mode=="perch":
				var a:Vector2=-d*8.0-tangent*8.0;var b:Vector2=-d*8.0+tangent*8.0
				face(out,tex,[v(a,32),v(b,32),v(b,0),v(a,0)],-d)
				face(out,tex,[v(b,32),v(a,32),v(a,0),v(b,0)],d,0.82)
				box(out,wall_tex,floor_tex,Vector2(8,8),29,32)
			else:
				var steps:=4 if mode=="stairs" else 1
				for i in range(steps):
					var lo:=lerpf(-16,16,float(i)/steps);var hi:=lerpf(-16,16,float(i+1)/steps)
					var z0:=32.0*float(i)/steps;var z1:=32.0*float(i+1)/steps
					var a:=d*lo-tangent*8.0;var b:=d*lo+tangent*8.0;var c:=d*hi+tangent*8.0;var e:=d*hi-tangent*8.0
					var front_z:=z1 if steps>1 else z0
					face(out,tex,[v(a,front_z),v(b,front_z),v(c,z1),v(e,z1)])
					if steps>1:face(out,tex,[v(b,z1),v(a,z1),v(a,z0),v(b,z0)],-d,0.72)
					face(out,wall_tex,[v(a,front_z),v(e,z1),v(e,0),v(a,0)],-tangent,0.68)
					face(out,wall_tex,[v(c,z1),v(b,front_z),v(b,0),v(c,0)],tangent,0.68)
					if i==steps-1:face(out,wall_tex,[v(e,z1),v(c,z1),v(c,0),v(e,0)],d,0.72)
	if typ=="roof" and storeys>0:
		for row in out:
			for i in range(row.points.size()):
				var point:Vector3=row.points[i];point.z+=48.0*storeys;row.points[i]=point
	elif typ=="wall" and storeys>0:
		var wall_side:=B.texture("city_window_blue") if s.get("boundary",false) and (s.get("daylight",0.0)>0.0 or B.gate(t)) else tex
		for level in range(1,storeys+1):
			box(out,wall_side,wall_tex,Vector2(16,16),48.0*level,48.0*(level+1),Vector2.ZERO,true)
	# Join structural bases to the existing support profile rather than
	# leaving a floating strip above lower ground on slopes. Their upper
	# planes and the collision/route heights are unchanged.
	if typ in ["wall","access","low_surface","supported_surface","relief"] and not B.upper(r):
		for row in out:
			for i in range(row.points.size()):
				var p:Vector3=row.points[i]
				if is_zero_approx(p.z):p.z=profile_lift(profile,Vector2(p.x,p.y));row.points[i]=p
	return out
static func sync(w,r:Dictionary,s:Sprite2D,node:Node2D,native:bool=false)->bool:
	var typ:=kind(r);var group:Node2D=node.get_node_or_null("BuildingVolume")
	if not H.continuous_view(w) or typ=="" or s.texture==null:
		if group!=null:group.hide()
		return false
	if group==null:
		group=Node2D.new();group.name="BuildingVolume";node.add_child(group)
	group.show();s.hide()
	var revision:Array=[w.get_instance_id(),w.pos(r.cell),w.presentation_height_at(w.pos(r.cell),true)]
	if group.get_meta("support_revision",[])!=revision:
		group.set_meta("support_revision",revision);group.set_meta("support_profile",ground_profile(w,r))
	var profile:PackedFloat32Array=group.get_meta("support_profile")
	var rise:Array=r.building.get("roof_rise",[])
	var rim:=0
	if typ=="roof" and rise.size()==4:
		var at:Vector2i=w.pos(r.cell)
		var roof_stamp:Array=[w.get_instance_id(),at,B.topology_epoch(w)]
		if group.get_meta("roof_rim_stamp",[])!=roof_stamp:
			for i in range(CARDINAL.size()):
				if B.layer_at(w,at+CARDINAL[i],0).is_empty():rim|=1<<i
			group.set_meta("roof_rim_stamp",roof_stamp);group.set_meta("roof_rim",rim)
		else:rim=int(group.get_meta("roof_rim",0))
	var key:=[B.type_of(r),s.texture.get_instance_id(),r.building.get("open",false),B.upper(r),access_direction(w,r) if typ=="access" else Vector2.ZERO,profile,rise.duplicate(),preload("res://runtime/ecology/ecology_kanto_floors.gd").height_for(w,r),typ=="ground" and w.get_meta("exact_ground_face_merge",true),rim]
	if group.get_meta("geometry_key",[])!=key:
		for child in group.get_children():group.remove_child(child);child.queue_free()
		group.set_meta("face_rows",geometry(w,r,s.texture,profile))
		group.set_meta("geometry_key",key)
		group.set_meta("geometry_generation",int(group.get_meta("geometry_generation",0))+1)
		group.set_meta("projected_pose",Vector2(INF,INF))
	var alpha:=s.self_modulate.a if typ=="roof" else float(B.TYPES[B.type_of(r)].get("visual_alpha",1.0))
	group.modulate=Color(s.modulate.r,s.modulate.g,s.modulate.b,alpha)
	group.set_meta("native_faces",native)
	# Opaque native volumes are data, not a second scene graph of faces.
	# Only the actual compatibility/transparent executor needs polygons.
	var direct:bool=native and alpha>=0.99
	group.set_meta("direct_faces",direct)
	if direct:
		for child in group.get_children():group.remove_child(child);child.queue_free()
	else:
		ensure_polygons(group)
		if not native:project_faces(w,group)
	return true

static func ensure_polygons(group:Node2D)->void:
	if group.get_child_count()>0:return
	for row in group.get_meta("face_rows",[]):
		var poly:=Polygon2D.new();poly.texture=row.texture;poly.uv=row.uv
		poly.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;poly.color=Color(row.shade,row.shade,row.shade,1.0);poly.set_meta("world_face",row.points);poly.set_meta("normal",row.normal);poly.set_meta("shade",row.shade);group.add_child(poly)
		if row.get("ground_fan",false):poly.set_meta("ground_fan",true)
		if group.get_meta("direct_faces",false):poly.visibility_layer=1<<19
	group.set_meta("projected_pose",Vector2(INF,INF))

# Compatibility polygon projection is only needed for flat rendering
# and legacy on-demand picking. Native depth consumes world_face directly.
static func project_faces(w,group:Node2D)->void:
	ensure_polygons(group)
	var pose:=Vector2(H.view_yaw(w),H.view_pitch(w))
	if group.get_meta("projected_pose",Vector2(INF,INF))==pose:return
	group.set_meta("projected_pose",pose)
	var order:Array=[]
	for poly:Polygon2D in group.get_children():
		var normal:Vector2=poly.get_meta("normal");poly.visible=normal==Vector2.ZERO or H.plane_project(w,normal).y>0.0001
		if not poly.visible:continue
		var points:=PackedVector2Array();var depth:=0.0
		for p:Vector3 in poly.get_meta("world_face"):
			# Building support is the center cell's actual level, not a new terrain owner.
			var q:=H.plane_project(w,Vector2(p.x,p.y));points.append(q-Vector2(0,p.z+H.foot_offset(w)));depth+=q.y
		poly.polygon=points;var shade:float=poly.get_meta("shade");poly.color=Color(shade,shade,shade,1.0)
		if poly.get_meta("ground_fan",false):
			var triangles:Array[PackedInt32Array]=[]
			for i in range(1,9):triangles.append(PackedInt32Array([0,i,i+1]))
			poly.polygons=triangles
		order.append([poly,depth/float(points.size())])
	# Back-to-front faces within each volume; the existing world y-sort owns actors.
	order.sort_custom(func(a,b):return a[1]<b[1])
	for i in range(order.size()):group.move_child(order[i][0],i)
