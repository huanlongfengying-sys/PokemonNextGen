extends Node2D
const Caves=preload("res://runtime/ecology/ecology_caves.gd")
const Expeditions=preload("res://runtime/ecology/ecology_cave_expeditions.gd")
const Art=preload("res://runtime/ecology/ecology_cave_art.gd")
const Terrain=preload("res://runtime/ecology/ecology_terrain.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const OrbitMesh=preload("res://runtime/ecology/ecology_orbit_mesh.gd")
var depth_terrain:Node2D
var depth_terrain_version:=-1
var native_depth_enabled:=false
var entrance_lights:Dictionary={}
var entrance_light_texture:GradientTexture2D
var entrance_occluders:Dictionary={}
var expedition_light:PointLight2D
var branch_light:PointLight2D
class WaterMask:
	var water_cells:Dictionary={}
	func key(p:Vector2i)->String:return "%d,%d"%[p.x,p.y]
var river_texture:Texture2D
var river_layer:TileMapLayer
var river_mask:=WaterMask.new()
func prepare_river_art()->void:
	if river_texture!=null:return
	var water:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/ecology/data/env4_water.png"))
	if water==null or water.is_empty():return
	var rock:=Art.load_atlas().get_image().get_region(Rect2i(32,512,32,32))
	var spec:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://native_input/27501.json"))
	var ts:=Terrain.atlas(rock,rock,water,spec.patterns)
	river_texture=ts.get_source(0).texture
	river_layer=TileMapLayer.new();river_layer.tile_set=ts;river_layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	river_layer.z_index=1
	add_child(river_layer)
	# TileMap coordinates are centered by Godot; align to native cave cells.
	river_layer.position=Vector2.ZERO
	# Draw base cave below animated river but above the black viewport.
	z_index=-2
	actor_layer.z_index=2
const Animator=preload("res://runtime/presentation/ecology_readable_animator.gd")
var world:RefCounted
var cave_id:String=""
var actor_layer:Node2D
var animator:=Animator.new()
var actors:Dictionary={}
var selected:=""
var influence_overlay:Node2D
const InfluenceOverlay=preload("res://runtime/presentation/ecology_influence_overlay.gd")
var tiles_version:int=-1
var cache_views:Array[Sprite2D]=[]
var material_views:Dictionary={}
var meat_views:Dictionary={}
var coherent_views:Dictionary={}
const CoherentView=preload("res://runtime/ecology/ecology_skill_coherent_view.gd")
const MeatView=preload("res://runtime/ecology/ecology_meat_view.gd")
var rendered_hit_serial:=0
var rendered_presentation_serial:=0
var special_event_cursor:Dictionary={}
var visual_transients:Array[Node2D]=[]
var special_lights:Array[PointLight2D]=[]
func configure(w,id:String)->bool:
	if not w.caves.has(id) or Art.load_atlas()==null: return false
	world=w; cave_id=id
	animator.visual_world=w
	if not w.events.is_empty():special_event_cursor=w.events.back()
	rendered_hit_serial=int(w.totals.get("hit_serial",0))
	rendered_presentation_serial=int(w.totals.get("presentation_serial",0))
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	actor_layer=Node2D.new(); actor_layer.y_sort_enabled=true; add_child(actor_layer)
	set_orbit_pose()
	queue_redraw()
	return true
func set_orbit_pose()->void:
	if world==null or not is_instance_valid(actor_layer):return
	# Native cave floor, water, light occluders share a single affine
	# projection. The actor parent cancels it, so all upright sprites use
	# their projected foot points instead of rotating sideways.
	transform=H.cave_transform(world);actor_layer.transform=transform.affine_inverse()
func actor_point(a:Dictionary)->Vector2:return H.cave_project(world,Caves.render_point(a))
func ice_cave()->bool:
	return world!=null and world.totals.get("kanto_landmarks_v1",{}).get("seafoam",{}).get("cave","")==cave_id
func indoor()->bool:
	return world!=null and world.caves.get(cave_id,{}).get("kind")=="interior"
func indoor_texture(name_:String)->Texture2D:return world.Entities.Buildings.texture(name_)
func _draw()->void:
	if world==null or not world.caves.has(cave_id): return
	if native_depth_enabled:return
	var c:Dictionary=world.caves[cave_id]; var atlas:=Art.load_atlas()
	if atlas==null: return
	var size:=Caves.pos(c.size)
	# Rotating near the entrance must reveal solid darkness, not the
	# engine's default grey clear color outside the cave rectangle.
	draw_rect(Rect2(Vector2(Caves.origin(c))*32.0,Vector2(size)*32.0).grow(4096),Color.BLACK)
	draw_rect(Rect2(Vector2(Caves.origin(c))*32.0,Vector2(size)*32.0),Color("161510"))
	# Sparse floor and its wall frontier: no scan of untouched solid rock.
	var visible_cells:Dictionary={}
	for k in c.tiles:
		var q:=Caves.point(k)
		visible_cells[q]=true
		for d in Caves.DIRS:
			var wall:Vector2i=q+d
			if Caves.inside(c,wall):visible_cells[wall]=true
	for p in visible_cells:
		var t:=Caves.tile(c,p)
		var dst:=Rect2(Vector2(p)*32.0,Vector2(32,32))
		if not t.is_empty():
			# Original FA_Caves plain floor and occasional native pebble
			# variants; stable per coordinate, never flicker on redraw.
			var variation:=posmod(hash(c.id+":"+Caves.key(p)),19)
			var floor_rect:=Rect2(32,512,32,32)
			if c.kind=="mountain":
				if variation==0: floor_rect=Rect2(0,576,32,32)
				elif variation==1: floor_rect=Rect2(32,704,32,32)
			else:
				floor_rect=Rect2(128+32*(variation%4),864+32*(variation%2),32,32)
			if int(t.get("mineral",0))>0:floor_rect=Rect2(0,576,32,32)
			if indoor():draw_texture_rect(indoor_texture(c.interior.floor_art),dst,false)
			elif ice_cave() and Art.ice_floor()!=null:draw_texture_rect(Art.ice_floor(),dst,false)
			else:draw_texture_rect_region(atlas,dst,floor_rect)
			if int(t.get("fungus",0))>0:
				var tex:Texture2D=animator.texture("env9_fungus")
				if tex!=null:draw_texture_rect(tex,Rect2(dst.position+Vector2(8,4),Vector2(16,28)),false)
			continue
		var left:=not Caves.tile(c,p+Vector2i.LEFT).is_empty()
		var right:=not Caves.tile(c,p+Vector2i.RIGHT).is_empty()
		var up:=not Caves.tile(c,p+Vector2i.UP).is_empty()
		var down:=not Caves.tile(c,p+Vector2i.DOWN).is_empty()
		if left or right or up or down:
			var rock:=Rect2(32,544,32,32)
			if up or down:
				if left and not right: rock=Rect2(64,544,32,32)
				elif right and not left: rock=Rect2(0,544,32,32)
			elif left and not right: rock=Rect2(64,512,32,32)
			elif right and not left: rock=Rect2(0,512,32,32)
			if indoor():
				var item:String=c.interior.decor.get(Caves.key(p),"brick_wall")
				draw_texture_rect(indoor_texture(item),dst,false)
			else:draw_texture_rect_region(atlas,dst,rock,Color(0.64,0.82,1.0) if ice_cave() else Color.WHITE if c.kind=="mountain" else Color(0.78,0.77,0.63))
	for e in c.portals:
		if e.get("aquatic",false):continue
		var dst:=Rect2(Vector2(Caves.pos(e.inside))*32.0,Vector2(32,32))
		if indoor():draw_texture_rect(indoor_texture("stairs"),dst,false)
		else:draw_texture_rect_region(atlas,dst,Rect2(128,576,32,32),Color.WHITE if e.open else Color(0.4,0.4,0.4))
	for marker in Expeditions.route_markers(c):
		var q:Vector2i=Caves.pos(marker.cell)
		draw_texture_rect_region(atlas,Rect2(Vector2(q)*32.0,Vector2(32,32)),Rect2(0,576,32,32),marker_tint(c,marker.kind))
	var relic:=Expeditions.relic_marker(c)
	if not relic.is_empty():
		var tex:=indoor_texture("chest")
		if tex!=null:draw_texture_rect(tex,Rect2(Vector2(Caves.pos(relic.cell))*32.0,Vector2(32,32)),false,Color(0.84,0.78,0.68))
	if indoor() and c.interior.next!="":draw_texture_rect(indoor_texture("stairs"),Rect2(Vector2(Caves.pos(c.interior.up))*32.0,Vector2(32,32)),false)
func sync_depth_terrain(enabled:bool)->void:
	if native_depth_enabled!=enabled:
		native_depth_enabled=enabled;queue_redraw()
	if river_layer!=null:river_layer.visible=not enabled
	if not enabled:
		if is_instance_valid(depth_terrain):depth_terrain.hide()
		return
	if not is_instance_valid(depth_terrain):
		depth_terrain=OrbitMesh.new();depth_terrain.name="CaveSurfaces";actor_layer.add_child(depth_terrain)
	depth_terrain.show();depth_terrain.set_pose(H.view_yaw(world),H.view_pitch(world))
	if depth_terrain_version==tiles_version:return
	depth_terrain_version=tiles_version
	depth_terrain.clear_chunks()
	var c:Dictionary=world.caves[cave_id];var atlas:=Art.load_atlas();var rows:Dictionary={}
	var tint:=Color(0.64,0.82,1.0) if ice_cave() else Color.WHITE if c.kind=="mountain" else Color(0.78,0.77,0.63)
	var frontier:Dictionary={}
	for k in c.tiles:
		var p:=Caves.point(k);var t:Dictionary=c.tiles[k];var variation:=posmod(hash(c.id+":"+Caves.key(p)),19)
		var floor_rect:=Rect2(32,512,32,32)
		if c.kind=="mountain":
			if variation==0:floor_rect=Rect2(0,576,32,32)
			elif variation==1:floor_rect=Rect2(32,704,32,32)
		else:floor_rect=Rect2(128+32*(variation%4),864+32*(variation%2),32,32)
		if int(t.get("mineral",0))>0:floor_rect=Rect2(0,576,32,32)
		if indoor():cave_quad(rows,indoor_texture(c.interior.floor_art),p,0.0,2,Rect2(0,0,32,32),Color.WHITE)
		elif ice_cave() and Art.ice_floor()!=null:cave_quad(rows,Art.ice_floor(),p,0.0,2,Rect2(0,0,32,32),Color.WHITE)
		else:cave_quad(rows,atlas,p,0.0,2,floor_rect,Color.WHITE)
		if river_layer!=null and river_layer.get_cell_source_id(p)>=0:depth_terrain.top(rows,river_layer,p,PackedFloat32Array([0,0,0,0,0,0,0,0,0]),true)
		if int(t.get("fungus",0))>0:
			var tex:Texture2D=animator.texture("env9_fungus")
			if tex!=null:cave_quad(rows,tex,p,0.0,5,Rect2(Vector2.ZERO,Vector2(tex.get_size())),Color.WHITE)
		for d:Vector2i in Caves.DIRS:
			var q:=p+d
			if Caves.inside(c,q) and Caves.tile(c,q).is_empty():frontier[q]=true
	for marker in Expeditions.route_markers(c):
		var q:Vector2i=Caves.pos(marker.cell)
		cave_quad(rows,atlas,q,2.0,7,Rect2(0,576,32,32),marker_tint(c,marker.kind))
	var relic:=Expeditions.relic_marker(c)
	if not relic.is_empty():
		var tex:=indoor_texture("chest")
		if tex!=null:cave_quad(rows,tex,Caves.pos(relic.cell),3.0,7,Rect2(Vector2.ZERO,Vector2(tex.get_size())),Color(0.84,0.78,0.68))
	for p:Vector2i in frontier:
		if indoor():
			var item:String=c.interior.decor.get(Caves.key(p),"brick_wall")
			var tex:=indoor_texture(item)
			cave_quad(rows,tex,p,24.0 if c.interior.decor.has(Caves.key(p)) else 32.0,2,Rect2(Vector2.ZERO,Vector2(tex.get_size())),Color.WHITE)
		else:cave_quad(rows,atlas,p,32.0,2,Rect2(32,544,32,32),tint)
		for d:Vector2i in Caves.DIRS:
			if Caves.tile(c,p+d).is_empty():continue
			var center:=Vector2(p)*32.0+Vector2(16,16);var tangent:=Vector2(-d.y,d.x)*16.0
			var a:=center+Vector2(d)*16.0-tangent;var b:=center+Vector2(d)*16.0+tangent
			var wall_tex:Texture2D=indoor_texture(c.interior.decor.get(Caves.key(p),"brick_wall")) if indoor() else atlas
			var uv:=Rect2(Vector2.ZERO,Vector2(wall_tex.get_size())) if indoor() else Rect2(32,544,32,32)
			var high:=24.0 if indoor() and c.interior.decor.has(Caves.key(p)) else 32.0
			depth_terrain.quad(rows,wall_tex,OrbitMesh.depth(high),d,Vector2.ZERO,1,0.18,1.0,PackedVector2Array([a,b,b,a]),[high,high,0.0,0.0],uv,Color.WHITE.darkened(0.20) if indoor() else tint.darkened(0.20))
	for e in c.portals:
		if not e.get("aquatic",false):
			if indoor():cave_quad(rows,indoor_texture("stairs"),Caves.pos(e.inside),0.0,5,Rect2(Vector2.ZERO,Vector2(indoor_texture("stairs").get_size())),Color.WHITE)
			else:cave_quad(rows,atlas,Caves.pos(e.inside),0.0,5,Rect2(128,576,32,32),Color.WHITE if e.open else Color(0.4,0.4,0.4))
	if indoor() and c.interior.next!="":cave_quad(rows,indoor_texture("stairs"),Caves.pos(c.interior.up),0.0,5,Rect2(Vector2.ZERO,Vector2(indoor_texture("stairs").get_size())),Color.WHITE)
	depth_terrain.chunks[Vector2i.ZERO]=depth_terrain.upload_rows(rows,Rect2i(Caves.origin(c),Caves.pos(c.size)))
func cave_quad(rows:Dictionary,tex:Texture2D,p:Vector2i,h:float,bias:int,uv:Rect2,tint:Color)->void:
	var at:=Vector2(p)*32.0
	depth_terrain.quad(rows,tex,OrbitMesh.depth(h,bias),Vector2i.ZERO,Vector2.ZERO,1,0.18,1.0,PackedVector2Array([at,at+Vector2(32,0),at+Vector2(32,32),at+Vector2(0,32)]),[h,h,h,h],uv,tint)
const VisualScope=preload("res://runtime/ecology/ecology_visual_scope.gd")
func sync_entrance_occluders(c:Dictionary)->void:
	# Native Godot light occluders at the actual rock/floor boundary.
	# Only the finite entrance-light radius is relevant, not the whole cave.
	var wanted:Dictionary={}
	if c.kind=="mountain":
		for e in c.portals:
			if e.get("aquatic",false):continue
			var center:=Caves.pos(e.inside)
			for y in range(-4,5):
				for x in range(-4,5):
					var p:=center+Vector2i(x,y)
					if Caves.tile(c,p).is_empty():continue
					for d in Caves.DIRS:
						if not Caves.tile(c,p+d).is_empty():continue
						var wall:Vector2i=p+d
						var corner:=Vector2(wall)*32.0
						wanted[wall]=PackedVector2Array([corner,corner+Vector2(32,0),corner+Vector2(32,32),corner+Vector2(0,32)])
	for key in entrance_occluders.keys():
		if not wanted.has(key):entrance_occluders[key].queue_free();entrance_occluders.erase(key)
	for key in wanted:
		if entrance_occluders.has(key):continue
		var shape:=OccluderPolygon2D.new();shape.closed=true;shape.polygon=wanted[key]
		var node:=LightOccluder2D.new();node.occluder=shape;node.occluder_light_mask=1
		add_child(node);entrance_occluders[key]=node
func local_light_texture()->GradientTexture2D:
	if entrance_light_texture==null:
		entrance_light_texture=GradientTexture2D.new();entrance_light_texture.width=224;entrance_light_texture.height=224
		entrance_light_texture.fill=GradientTexture2D.FILL_RADIAL;entrance_light_texture.fill_from=Vector2(0.5,0.5);entrance_light_texture.fill_to=Vector2(1,0.5)
		var gradient:=Gradient.new();gradient.offsets=PackedFloat32Array([0.0,0.28,1.0]);gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0.65),Color(1,1,1,0)])
		entrance_light_texture.gradient=gradient
	return entrance_light_texture
func sync_entrance_light(c:Dictionary)->void:
	# Only the short entrance apron receives daylight. Deeper galleries
	# retain the existing darkness and require a real equipped light.
	var incoming:=Climate.tint(world)
	var strength:=maxf(incoming.r,maxf(incoming.g,incoming.b)) if Climate.daylight(world) else 0.0
	var active:Dictionary={}
	for i in range(c.portals.size()):
		var e:Dictionary=c.portals[i]
		var p:=Vector2(Caves.pos(e.inside))*32.0+Vector2(16,16)
		if c.kind!="mountain" or e.get("aquatic",false) or not e.open or strength<=0.0 or not VisualScope.intersects(self,to_global(p),Vector2(112,112)):continue
		active[i]=true
		var lamp:PointLight2D=entrance_lights.get(i)
		if not is_instance_valid(lamp):
			lamp=PointLight2D.new();lamp.name="EntranceDaylight_%d"%i;lamp.texture=local_light_texture();lamp.shadow_enabled=true;lamp.shadow_item_cull_mask=1;add_child(lamp);entrance_lights[i]=lamp
		lamp.position=p;lamp.color=incoming.lightened(0.2);lamp.energy=strength*0.8;lamp.enabled=true
	for i in entrance_lights.keys():
		if not active.has(i):entrance_lights[i].queue_free();entrance_lights.erase(i)
func marker_tint(c:Dictionary,kind:String)->Color:
	if kind=="branch":return Color(1.0,0.72,0.28)
	if kind=="arena":return Color(1.0,0.3,0.55)
	if kind=="core":return Color(0.92,0.9,1.0)
	return Color(0.7,0.45,1.0) if c.expedition.mode=="tera" else Color(0.35,0.9,1.0)
func sync_expedition_light(c:Dictionary)->void:
	# Two reusable original-crystal footprints, never a per-tile emitter.
	var markers:=Expeditions.route_markers(c)
	for i in range(2):
		var lamp:PointLight2D=expedition_light if i==0 else branch_light
		var marker:Dictionary=markers[i] if i<markers.size() else {}
		var p:Vector2=Vector2(Caves.pos(marker.cell))*32.0+Vector2(16,16) if not marker.is_empty() else Vector2.ZERO
		if marker.is_empty() or not VisualScope.intersects(self,to_global(p),Vector2.ONE*112.0):
			if is_instance_valid(lamp):lamp.enabled=false
			continue
		if not is_instance_valid(lamp):
			lamp=PointLight2D.new();lamp.name="ExpeditionCrystalGlow" if i==0 else "ExpeditionBranchGlow"
			lamp.texture=local_light_texture();lamp.shadow_enabled=false;add_child(lamp)
			if i==0:expedition_light=lamp
			else:branch_light=lamp
		lamp.position=p;lamp.color=marker_tint(c,marker.kind);lamp.energy=0.85;lamp.enabled=true
func special_project(point:Vector3)->Vector2:
	return H.cave_project(world,Vector2(point.x,point.y)+Vector2(16,22),Vector2(16,22))
func special_target_point(uid:String)->Variant:
	var a:Dictionary=world.animals.get(uid,{})
	if a.get("underground",{}).get("cave","")!=cave_id:return null
	return actor_point(a)-Vector2(0,10)
func special_player_point()->Variant:
	var uid:String=str(world.get_meta("native_player_uid",""))
	var a:Dictionary=world.animals.get(uid,{})
	return actor_point(a) if a.get("underground",{}).get("cave","")==cave_id else null
func special_visible(at:Vector2,radius:float)->bool:
	return VisualScope.intersects(actor_layer,actor_layer.to_global(at),Vector2.ONE*radius)
func sync_special_lights()->void:
	# Only two temporary local lights for all paid special releases/impacts
	# and visible native carriers. No per-particle light or ecology update.
	var sources:Array=[]
	if animator.particles_enabled:
		for i in range(visual_transients.size()-1,-1,-1):
			var anchor:=visual_transients[i]
			if not is_instance_valid(anchor) or anchor.is_queued_for_deletion():continue
			var fx=anchor.get_node_or_null("BattleVFX")
			if fx==null or not fx.active or not anchor.has_meta("special_light_type") or not special_visible(anchor.position,145.0):continue
			if sources.any(func(row):return Vector2(row.at).distance_to(anchor.position)<64.0):continue
			sources.append({"at":anchor.position,"color":fx.tint,"energy":1.05*clampf(1.0-fx.age/0.80,0.0,1.0)})
			if sources.size()==2:break
		if sources.size()<2:
			for node in actors.values():
				var conversion:Dictionary=node.get_meta("rt_visual_conversion",{})
				if conversion.is_empty():continue
				var at:Vector2=node.position+Vector2(0,-16)
				if node.has_meta("rt_carrier_offset"):at+=node.get_meta("rt_carrier_offset")
				if not special_visible(at,145.0) or sources.any(func(row):return Vector2(row.at).distance_to(at)<64.0):continue
				var tint:Color=animator.SkillProgram.color({"mix":{conversion.type:100}})
				sources.append({"at":at,"color":tint,"energy":0.8})
				if sources.size()==2:break
	for i in range(2):
		if i>=sources.size():
			if i<special_lights.size():special_lights[i].enabled=false
			continue
		if i>=special_lights.size():
			var lamp:=PointLight2D.new();lamp.name="PaidSpecialLight_%d"%i;lamp.texture=local_light_texture();lamp.texture_scale=1.3;lamp.shadow_enabled=false
			actor_layer.add_child(lamp);special_lights.append(lamp)
		var lamp:PointLight2D=special_lights[i];var source:Dictionary=sources[i]
		lamp.position=source.at;lamp.color=source.color.lerp(Color.WHITE,0.42);lamp.energy=source.energy;lamp.enabled=true
func sync_special_receipts()->void:
	for i in range(visual_transients.size()-1,-1,-1):
		var fx:=visual_transients[i]
		if not is_instance_valid(fx) or fx.is_queued_for_deletion():visual_transients.remove_at(i);continue
		if fx.has_meta("depth_point"):fx.position=special_project(fx.get_meta("depth_point"))
		if not special_visible(fx.position,float(fx.get_meta("visual_extent",32.0))):
			fx.hide();fx.queue_free();visual_transients.remove_at(i)
	if world.events.is_empty() or is_same(special_event_cursor,world.events.back()):return
	var start:int=world.events.size()-1
	while start>=0 and not is_same(world.events[start],special_event_cursor):start-=1
	if start<0:start=maxi(-1,world.events.size()-32)
	special_event_cursor=world.events.back()
	for i in range(start+1,world.events.size()):
		var e:Dictionary=world.events[i]
		if e.minute!=world.minute:continue
		if e.kind in ["z_power_released","z_power_settled","special_form_activated","special_form_visual_ended"] or e.kind=="battle_action" and e.data.has("max_conversion"):
			animator.BattleVFX.play_special_receipt(world,animator,actor_layer,visual_transients,e,i,cave_id,special_project,special_visible,special_player_point,special_target_point)
func sync(delta:float)->void:
	if world==null or not world.caves.has(cave_id): return
	var c:Dictionary=world.caves[cave_id]
	sync_entrance_light(c)
	sync_expedition_light(c)
	var area:=VisualScope.rect(self)
	var version:=hash([c.tiles,c.portals,c.get("river",{}).get("cells",{}),c.get("river",{}).get("stock",0)>0,Expeditions.route_markers(c),Expeditions.relic_marker(c)])
	if tiles_version!=version:
		tiles_version=version;queue_redraw();sync_entrance_occluders(c)
		if int(c.get("river",{}).get("stock",0))>0:
			prepare_river_art()
			if river_layer!=null:
				river_layer.clear();river_mask.water_cells=c.river.cells
				for k in c.river.cells:
					var p:=Caves.point(k)
					river_layer.set_cell(p,0,Vector2i(Terrain.water_pattern(river_mask,p)+2,0))
		elif river_layer!=null:river_layer.clear()
	for uid in actors.keys():
		var a:Dictionary=world.animals.get(uid,{})
		if a.get("underground",{}).get("cave","")!=cave_id or (not a.get("alive",false) and int(a.get("corpse_until",-1))<=world.minute):
			actors[uid].queue_free(); actors.erase(uid)
		elif not area.intersects(VisualScope.body_rect(world,a,actor_layer.to_global(actor_point(a)))):
			VisualScope.stop_actor(actors[uid]);actors[uid].hide();actors[uid].queue_free();actors.erase(uid)
	for a in world.animals.values():
		if a.get("underground",{}).get("cave","")!=cave_id or (not a.alive and int(a.get("corpse_until",-1))<=world.minute): continue
		if not area.intersects(VisualScope.body_rect(world,a,actor_layer.to_global(actor_point(a)))):continue
		if not actors.has(a.uid):
			var node:=animator.make(a); actor_layer.add_child(node); actors[a.uid]=node
		var node:Node2D=actors[a.uid]
		var tribe:Dictionary=world.tribes.get(world.Tribes.group_of(world,a.uid),{})
		animator.TribeMarker.bind_role(world,node,a,tribe)
		var old:=node.position
		node.position=actor_point(a); node.set_meta("physical_height",0.0); node.set_meta("target_position",node.position)
		var session:Dictionary=world.duels.get(world.duel_of(a.uid),{})
		var motor:Dictionary=session.get("rt",{}).get("motors",{}).get(a.uid,{})
		node.set_meta("rt_phase",motor.get("phase",""))
		node.set_meta("rt_program",motor.get("attack",{}).get("program",{}))
		animator.BattleVFX.sync_paid_conversion(world,node,a,session,motor)
		var charge:Dictionary={}
		if motor.get("phase")=="windup":
			charge=world.Realtime.Program.selected(world,session,a)
			if charge.is_empty(): charge=world.Realtime.Program.native_recipe(world,"TACKLE")
		node.set_meta("rt_charge_program",charge)
		node.set_meta("rt_heading",H.plane_project(world,world.Motor.unpack(motor.get("heading",[1.0,0.0]))))
		node.set_meta("rt_release",session.get("id","")+":"+str(motor.attack.id) if motor.get("attack",{}).has("id") else "")
		var recipe:Dictionary=motor.get("attack",{}).get("program",{})
		var offsets:Array=[]
		node.set_meta("rt_carrier_recipes",[])
		if motor.get("phase")=="dash" and not recipe.get("coalesce",false) and world.Realtime.Program.ranged(str(recipe.get("base",""))):
			if recipe.carrier=="compound":
				var shapes:Array=[]; var headings:Array=[]; var recipes:Array=[]
				for st in world.Realtime.Compound.visuals(a,motor,false,world):
					offsets.append(H.plane_project(world,st.point-world.Motor.point(a))); shapes.append(st.shape); headings.append(H.plane_project(world,st.heading).normalized()); recipes.append(st.recipe)
				node.set_meta("rt_carrier_shapes",shapes); node.set_meta("rt_carrier_headings",headings); node.set_meta("rt_carrier_recipes",recipes)
			else:
				for point in world.Realtime.Carrier.visual_points(motor,world): offsets.append(H.plane_project(world,point-world.Motor.point(a)))
		node.set_meta("rt_carrier_offsets",offsets)
		if not offsets.is_empty(): node.set_meta("rt_carrier_offset",offsets[0])
		elif node.has_meta("rt_carrier_offset"): node.remove_meta("rt_carrier_offset")
		if motor.get("phase")=="dash" and world.Realtime.Program.melee(str(recipe.get("base",""))):
			var age:int=int(motor.age)
			if world.Realtime.Combo.count(recipe.base)>0: age=mini(world.Realtime.BodySkill.ACTIVE,world.Realtime.Combo.local_age(age))
			var origin:Vector2=world.Motor.point(a)
			node.set_meta("rt_body_offset",H.plane_project(world,Vector2(world.Realtime.BodySkill.program_state(a,recipe,origin,world.Motor.unpack(motor.heading),age,motor.attack.get("body_trace",{})).point)-origin))
		elif node.has_meta("rt_body_offset"): node.remove_meta("rt_body_offset")
		var tick:int=int(session.get("rt",{}).get("ticks",0))
		var buff:Dictionary=motor.get("body_boost",{})
		node.set_meta("rt_net_bound",int(motor.get("net_until",0))>tick)
		node.set_meta("rt_boost_program",{"base":buff.move,"carrier":"self_boost","mix":buff.mix} if not buff.is_empty() and int(buff.until)>tick else {})
		node.set_meta("rt_age",int(motor.get("age",0)))
		node.set_meta("rt_stun",int(motor.get("stun",0)))
		node.set_meta("rt_travel",node.position-old)
		node.set_meta("physical_motion",true)
		animator.change(node,a,false,true)
	for receipt in world.events:
		var serial:int=int(receipt.data.get("presentation_serial",0))
		if serial<=rendered_presentation_serial: continue
		rendered_presentation_serial=serial
		if receipt.minute!=world.minute or receipt.data.get("cave","")!=cave_id or not actors.has(receipt.uid): continue
		if receipt.kind not in ["meat_eaten","eat_seed","drink","feed_chick"]: continue
		var node:Node2D=actors[receipt.uid]
		node.set_meta("food_receipt",receipt)
		node.set_meta("food_age",0.0)
	# Recompute the mouth target from the two real cave bodies each frame.
	# A paid delivery only remains visible while both still occupy adjacent
	# stationary cells in this cave; movement cannot leave a hanging tether.
	for uid in actors:
		var node:Node2D=actors[uid]
		if node.has_meta("care_anchor"): node.remove_meta("care_anchor")
		if node.has_meta("care_range"): node.remove_meta("care_range")
		if not node.has_meta("food_receipt"): continue
		var receipt:Dictionary=node.get_meta("food_receipt")
		if receipt.kind!="feed_chick" or str(receipt.data.get("cave",""))!=cave_id or float(node.get_meta("food_age",0.0))>=0.85: continue
		var child_id:String=str(receipt.data.get("child",""))
		if not actors.has(child_id) or not world.animals.has(child_id): continue
		var adult:Dictionary=world.animals[uid]
		var child:Dictionary=world.animals[child_id]
		var from:Dictionary=adult.get("underground",{})
		var to:Dictionary=child.get("underground",{})
		if from.get("cave","")!=cave_id or to.get("cave","")!=cave_id or from.has("motion") or to.has("motion"): continue
		if Caves.pos(from.cell).distance_to(Caves.pos(to.cell))!=1.0: continue
		var child_node:Node2D=actors[child_id]
		var child_sprite:Sprite2D=child_node.get_node("Sprite")
		node.set_meta("care_anchor",child_node.to_global(animator.body.anchor(child_sprite,child,"mouth")))
		node.set_meta("care_range",42.0)
	var wanted:Dictionary={}
	for group in world.Realtime.EntityRuntime.Dynamic.current_groups(world):
		if group[0].region=="cave:"+cave_id: CoherentView.sync_group(world,actor_layer,coherent_views,wanted,animator,group)
	for key in coherent_views.keys():
		if not wanted.has(key): coherent_views[key].queue_free(); coherent_views.erase(key)
	var min_at:=Vector2.INF;var max_at:=-Vector2.INF
	for corner in [area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)]:
		var at:=to_local(corner)/32.0;min_at=min_at.min(at);max_at=max_at.max(at)
	var lo:=Vector2i(min_at.floor());var hi:=Vector2i(max_at.ceil())
	MeatView.sync(world,actor_layer,meat_views,animator,cave_id,Rect2i(lo,hi-lo).grow(1))
	for uid in actors:
		var a:Dictionary=world.animals[uid]
		if H.view_turn(world)!=0:a=a.duplicate(false);a.direction=H.view_facing(world,int(a.direction))
		animator.update(actors[uid],a,delta,1.0,true)
	if not is_instance_valid(influence_overlay) and actors.has(selected):
		influence_overlay=InfluenceOverlay.new();influence_overlay.z_index=1;add_child(influence_overlay)
	if is_instance_valid(influence_overlay):influence_overlay.update_selection(world,selected if actors.has(selected) else "",cave_id)
	for receipt in world.events:
		if receipt.kind!="hit" or int(receipt.data.get("serial",0))<=rendered_hit_serial: continue
		rendered_hit_serial=int(receipt.data.serial)
		if receipt.data.get("rt",{}).get("cave","")!=cave_id or not actors.has(receipt.uid): continue
		var source:Vector2=world.Motor.unpack(receipt.data.rt.source)+Vector2(16,32)
		var move:String=str(receipt.data.get("move","TACKLE"))
		var program:Dictionary=receipt.data.get("program",{})
		if program.is_empty(): program=world.Realtime.Program.native_recipe(world,move)
		program=animator.BattleVFX.Semantics.receipt_program(program,receipt.data.rt)
		animator.damage_feedback(actors[receipt.uid],world.animals[receipt.uid],actor_layer.to_global(H.cave_project(world,source)),int(receipt.data.amount),bool(receipt.data.fatal),move,program)
	sync_special_receipts()
	sync_special_lights()
	# Actual cached food batches get a visible original seed icon, never
	# decorative stock before anything has been deposited.
	while cache_views.size()>c.cache.size(): cache_views.pop_back().queue_free()
	var sites:Array=[]
	for k in c.tiles:
		if c.tiles[k].room=="storage": sites.append(Caves.point(k))
	sites.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
	sync_materials(c,sites)
	if sites.is_empty(): return
	while cache_views.size()<c.cache.size():
		var i:=cache_views.size(); var s:=Sprite2D.new(); s.texture=animator.texture("seed_food"); s.scale=Vector2.ONE*0.25
		actor_layer.add_child(s); cache_views.append(s)
	for i in range(cache_views.size()):cache_views[i].position=H.cave_transform(world)*(Vector2(sites[i%sites.size()])*32.0+Vector2(16+(i/sites.size())*3,24))
func sync_materials(c:Dictionary,sites:Array)->void:
	var wanted:Dictionary={}
	var textures:Dictionary={"branch":"env_branch","wood":"env_wood","stone":"env3_rock"}
	var i:=0
	if not sites.is_empty():
		for kind in textures:
			for n in range(int(c.get("materials",{}).get(kind,0))):
				var id:String=str(kind)+":"+str(n)
				wanted[id]=true
				if not material_views.has(id):
					var s:=Sprite2D.new(); s.texture=animator.texture(textures[kind]); s.z_index=1
					if s.texture!=null: s.scale=Vector2.ONE*(14.0/maxf(s.texture.get_width(),s.texture.get_height()))
					actor_layer.add_child(s); material_views[id]=s
				var v:Sprite2D=material_views[id]
				var offset:=i/sites.size()
				v.position=H.cave_transform(world)*(Vector2(sites[i%sites.size()])*32.0+Vector2(6+int(offset)%4*6,6+int(offset)/4*6))
				i+=1
	for id in material_views.keys():
		if not wanted.has(id): material_views[id].queue_free(); material_views.erase(id)
func describe(at:Vector2i)->String:
	var meat_info:String=MeatView.describe_at(world,cave_id,at,1)
	if meat_info!="": return meat_info
	var c:Dictionary=world.caves[cave_id]; var t:=Caves.tile(c,at)
	var expedition:String=Expeditions.description(c,at)
	if expedition!="":return expedition
	if indoor():
		if at==Caves.pos(c.interior.down):return Caves.Floors.name_of(c)+" · Z 下楼"
		if at==Caves.pos(c.interior.up) and c.interior.next!="":return Caves.Floors.name_of(c)+" · Z 上楼"
		return Caves.Floors.name_of(c)
	if c.get("river",{}).get("cells",{}).has(Caves.key(at)):return "Underground river | Water %d / %d | Depth %d"%[c.river.stock,Caves.river_capacity(c),Caves.river_depth(c,at)]
	var name:String={"passage":"通道","hall":"入口大厅","chamber":"洞室","alcove":"岩壁凹室","rest":"休息室","nursery":"育幼室","storage":"储藏室"}.get(t.get("room",""),"岩壁")
	var occupants:=0
	for a in world.animals.values():
		if a.alive and a.get("underground",{}).get("cave","")==cave_id: occupants+=1
	return "%s · 宽度 %dpx · 洞内精灵 %d · 储粮 %d"%[name,t.get("width",0),occupants,c.cache.size()]
