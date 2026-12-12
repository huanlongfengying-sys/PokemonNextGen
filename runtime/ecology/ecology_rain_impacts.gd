extends Node2D
## Presentation only. Every rain streak has one sampled world-space landing
## coordinate. A bounded sample creates decorative impacts, not every drop.
## Native atlas textures, fixed batched pools;
## no actor/physics nodes per drop, no ecology RNG or water-stock mutations.
const WEATHER_ROOT="res://runtime/ecology/data/weather/"
const ATLAS="res://runtime/ecology/data/skill_atlas/WATER.png"
const ACTION="res://runtime/ecology/data/overworld_action_fx.png"
const MAX_DROPS:=420
const MAX_HITS:=96
const MAX_SPRAY:=192
const IMPACT_STRIDE:=4
var world:RefCounted
var camera:Camera2D
var region:=Rect2i()
var weather:=""
var wind:=0.0
var rng:=RandomNumberGenerator.new()
var drops:Array[Dictionary]=[]
var impacts:Array[Dictionary]=[]
var drop_mesh:MultiMeshInstance2D
var splash_mesh:MultiMeshInstance2D
var ripple_mesh:MultiMeshInstance2D
var spray_mesh:MultiMeshInstance2D
var mist_mesh:MultiMeshInstance2D
var spawn_debt:=0.0
var landed:=0
var ground_hits:=0
var water_hits:=0
var roof_hits:=0
var last_ground:=0
var last_water:=0
var last_spray:=0
var last_drops:=0
var last_view:=Rect2()
func load_image(path:String)->Image:
	if ResourceLoader.exists(path,"Texture2D"):
		var tex:=load(path) as Texture2D
		if tex!=null:return tex.get_image()
	return Image.load_from_file(ProjectSettings.globalize_path(path))
func atlas_cell(path:String,index:int,cols:int)->Texture2D:
	var im:=load_image(path)
	if im==null or im.is_empty():return null
	var cell:=im.get_region(Rect2i((index%cols)*192,(index/cols)*192,192,192))
	var used:=cell.get_used_rect()
	return ImageTexture.create_from_image(cell.get_region(used)) if used.has_area() else null
func batch(tex:Texture2D,capacity:int,layer:int)->MultiMeshInstance2D:
	var node:=MultiMeshInstance2D.new();var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_2D;mm.use_colors=true
	var quad:=QuadMesh.new();quad.size=Vector2.ONE;mm.mesh=quad;mm.instance_count=capacity;mm.visible_instance_count=0
	node.multimesh=mm;node.texture=tex;node.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;node.z_index=layer;add_child(node);return node
func _ready()->void:
	rng.randomize()
	var streak_image:=load_image(WEATHER_ROOT+"rain_2.png")
	var streak:=ImageTexture.create_from_image(streak_image.get_region(streak_image.get_used_rect()))
	drop_mesh=batch(streak,MAX_DROPS,37)
	splash_mesh=batch(atlas_cell(ACTION,5,4),MAX_HITS,34)
	ripple_mesh=batch(atlas_cell(ATLAS,7,5),MAX_HITS,33)
	spray_mesh=batch(atlas_cell(ATLAS,13,5),MAX_SPRAY,35)
	mist_mesh=batch(atlas_cell(ATLAS,6,5),MAX_HITS,32)
	set_process(false)
func active_weather()->bool:
	return weather in ["rain","storm"] and is_instance_valid(camera) and drop_mesh!=null and drop_mesh.texture!=null
func configure(w,cam:Camera2D,kind:String,wind_value:float,area:Rect2i)->void:
	var changed:bool=w!=world or weather!=kind or region!=area
	world=w;camera=cam;weather=kind;wind=wind_value;region=area
	if changed:
		drops.clear();impacts.clear();spawn_debt=0.0;last_view=Rect2();clear_meshes()
	set_process(active_weather());visible=active_weather()
func clear_meshes()->void:
	for n in [drop_mesh,splash_mesh,ripple_mesh,spray_mesh,mist_mesh]:
		if is_instance_valid(n):n.multimesh.visible_instance_count=0
func reset_orientation()->void:
	if world==null or not is_instance_valid(camera):return
	var H=world.Entities.Heightfield;var view:=view_rect()
	for list in [drops,impacts]:
		for i in range(list.size()-1,-1,-1):
			var d:Dictionary=list[i]
			if not d.has("raw"):list.remove_at(i);continue
			d.at=H.plane_project(world,d.raw)+Vector2(16,16)-Vector2(0,d.lift)
			if not view.has_point(d.at):list.remove_at(i)
	last_view=view
func view_rect()->Rect2:
	var size:=get_viewport_rect().size/camera.zoom
	return Rect2(camera.get_screen_center_position()-size*0.5,size)
func new_drop(view:Rect2,initial:bool=false)->void:
	if drops.size()>=MAX_DROPS:return
	var target:=view.position+Vector2(rng.randf()*view.size.x,rng.randf()*view.size.y)
	var H=world.Entities.Heightfield
	var cell:Vector2i=H.pick_orbit_fast(world,target) if H.continuous_view(world) else H.pick(world,target)
	if not region.has_point(cell) or not world.inside(cell):return
	var lift:float=H.display_height(world,cell)
	var raw:Vector2=H.plane_unproject(world,target-Vector2(16,16)+Vector2(0,lift))
	if H.continuous_view(world):
		var c:=Vector2(cell)*32.0;raw=c+(raw-c).clamp(Vector2(-15,-15),Vector2(15,15))
		lift=H.display_elevation(H.visual_sample(world,raw));target=H.plane_project(world,raw)+Vector2(16,16)-Vector2(0,lift)
	var depth:=rng.randf_range(0.55,1.25)
	var duration:=rng.randf_range(0.16,0.42)
	var height:=rng.randf_range(68.0,142.0)*depth
	var drift:=Vector2(clampf(wind,-0.8,0.8)*height*(1.2 if weather=="storm" else 0.7),height)
	drops.append({"at":target,"cell":cell,"raw":raw,"lift":lift,"age":rng.randf_range(0,duration) if initial else 0.0,"life":duration,"drift":drift,"depth":depth})
func land(d:Dictionary)->void:
	landed+=1
	# Cosmetic sampling is independent of the ecology RNG and precipitation.
	if landed%IMPACT_STRIDE!=0:return
	if impacts.size()>=MAX_HITS:return
	var cell:Vector2i=d.cell
	if not world.inside(cell) or not region.has_point(cell):return
	var roof:bool=not world.Entities.Buildings.layer_at(world,cell,0).is_empty()
	var water:bool=not roof and world.Entities.liquid_at(world,cell)
	if roof:roof_hits+=1
	elif water:water_hits+=1
	else:ground_hits+=1
	impacts.append({"at":d.at,"raw":d.raw,"lift":d.lift,"age":0.0,"life":rng.randf_range(0.48,0.82) if water else rng.randf_range(0.19,0.34),"water":water,"depth":d.depth,"phase":rng.randf()*TAU})
func put(node:MultiMeshInstance2D,i:int,at:Vector2,size:Vector2,color:Color,angle:float=0.0)->void:
	if i>=node.multimesh.instance_count:return
	node.multimesh.set_instance_transform_2d(i,Transform2D(angle,size,0.0,at));node.multimesh.set_instance_color(i,color)
func _process(delta:float)->void:
	if not active_weather():return
	var view:=view_rect()
	var dt:=minf(delta,0.08)
	if not last_view.has_area() or not last_view.intersects(view) or last_view.get_center().distance_to(view.get_center())>maxf(view.size.x,view.size.y)*0.7:
		drops.clear();impacts.clear()
		for i in range(180 if weather=="rain" else 300):new_drop(view,true)
	last_view=view
	# Screen-relative budget keeps a close-up dense without simulating offscreen rain.
	var rate:=390.0 if weather=="rain" else 670.0
	spawn_debt+=dt*rate;var count:=mini(90,int(spawn_debt));spawn_debt-=count
	for i in range(count):new_drop(view)
	var n:=0
	for i in range(drops.size()-1,-1,-1):
		var d:Dictionary=drops[i];d.age+=dt
		if not view.has_point(d.at):
			drops[i]=drops.back();drops.pop_back();continue
		if d.age>=d.life:
			land(d);drops[i]=drops.back();drops.pop_back();continue
		var left:float=1.0-float(d.age)/float(d.life)
		var at:Vector2=d.at-d.drift*left
		var scale_value:float=d.depth
		var length:=float(32 if weather=="rain" else 49)*scale_value
		var tex_size:=Vector2(length*0.28,length)
		var angle:=atan2(-float(d.drift.x),float(d.drift.y))
		if not view.intersects(Rect2(at-Vector2.ONE*length*0.5,Vector2.ONE*length)):continue
		put(drop_mesh,n,at,tex_size,Color(0.86,0.95,1.0,minf(0.95,0.88*scale_value)),angle);n+=1
	last_drops=n;drop_mesh.multimesh.visible_instance_count=n
	var g:=0;var r:=0;var spray:=0;var mist:=0
	for i in range(impacts.size()-1,-1,-1):
		var h:Dictionary=impacts[i];h.age+=dt
		if h.age>=h.life or not view.has_point(h.at):
			impacts[i]=impacts.back();impacts.pop_back();continue
		var progress:float=float(h.age)/float(h.life)
		var at:Vector2=h.at;var depth:float=h.depth
		if h.water:
			var width:float=(5.0+32.0*progress)*depth
			put(ripple_mesh,r,at,Vector2(width,width*0.44),Color(0.84,0.95,1.0,0.90*(1.0-progress)));r+=1
		else:
			var width:float=(8.0+10.0*progress)*depth
			put(splash_mesh,g,at-Vector2(0,1),Vector2(width,width*0.65),Color(0.84,0.96,1.0,0.95*(1.0-progress)));g+=1
		if not h.water and h.age<0.22:
			var t:float=float(h.age)/0.22
			for k in range(1 if weather=="rain" else 2):
				var heading:float=h.phase+float(k)*PI
				var offset:=Vector2(cos(heading)*t*13.0,sin(heading)*t*5.0-sin(t*PI)*10.0)*depth
				put(spray_mesh,spray,at+offset,Vector2.ONE*(2.5+depth*1.8),Color(0.80,0.94,1.0,0.96*(1.0-t)));spray+=1
		if not h.water and weather=="storm" and h.phase<TAU*0.25:
			put(mist_mesh,mist,at,Vector2(10+14*progress,4+6*progress),Color(0.69,0.80,0.86,0.22*(1.0-progress)));mist+=1
	last_ground=g;last_water=r;last_spray=spray
	splash_mesh.multimesh.visible_instance_count=g;ripple_mesh.multimesh.visible_instance_count=r;spray_mesh.multimesh.visible_instance_count=mini(spray,MAX_SPRAY);mist_mesh.multimesh.visible_instance_count=mist
