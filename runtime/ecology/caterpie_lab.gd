extends Node2D
## Independent map slice, using original asset pixels. No storyline or party activation.
const Model = preload("res://runtime/ecology/caterpie_world.gd")
const Save = preload("res://runtime/realtime_save.gd")
const SaveQueue = preload("res://runtime/ecology/ecology_save_queue.gd")
const Inspector = preload("res://runtime/ecology/ecology_inspector.gd")
const Profiles = preload("res://runtime/ecology/ecology_profiles.gd")
const Animator=preload("res://runtime/ecology/ecology_animator.gd")
const ConstructView=preload("res://runtime/ecology/ecology_construct_view.gd")
const Terrain=preload("res://runtime/ecology/ecology_terrain.gd")
const Canopy=preload("res://runtime/ecology/ecology_canopy.gdshader")
const CaveArt=preload("res://runtime/ecology/ecology_cave_art.gd")
const RaidExpeditions=preload("res://runtime/ecology/ecology_cave_expeditions.gd")
const RaidColumnShader=preload("res://runtime/ecology/raid_beam.gdshader")
const SkillEditor=preload("res://runtime/ecology/ecology_skill_editor.gd")
signal skill_changed
var skill_editor:AcceptDialog
var research_pending:Dictionary={}
var animator:=Animator.new()
var resource_reactions:Dictionary={}
var field_views:Dictionary={}
var vfx_event_cursor:Dictionary={}
var rendered_hit_serial:=0
var rendered_battle_serial:=0
var rendered_leaf_serial:=0
var rendered_presentation_serial:=0
var leaf_transfers:Dictionary={}
var leaf_transfer_pool:Array[Sprite2D]=[]
var meat_views:Dictionary={}
const MeatView=preload("res://runtime/ecology/ecology_meat_view.gd")
var interaction_notice:=""
var notice_until:=0
const DATA := "res://runtime/ecology/data/"
const TILE := 32
const NAMES := {"CATERPIE":"绿毛虫","METAPOD":"铁甲蛹","BUTTERFREE":"巴大蝶","PIDGEY":"波波","PIDGEOTTO":"比比鸟","PIDGEOT":"大比鸟","RATTATA":"小拉达","RATICATE":"拉达"}
const ACTIONS := {"egg":"蛋","hatch":"孵化","crawl":"爬行","fly":"飞行","eat_leaf":"食叶","nectar":"采蜜","drink":"饮水","sleep":"睡眠","pupa":"蛹期","emerge":"羽化","rest":"休息","search_failed":"找不到资源","spin":"吐丝","idle":"观察","dead":"死亡","dance":"舞蹈","aerial_show":"飞行表演","watch":"观看表演","chat":"交流","climb":"攀爬","hop":"蹦跳","roll":"打滚","sunbathe":"晒太阳","sniff":"闻花","observe":"观察环境","play_leaf":"玩落叶","hide":"草丛藏身","play_water":"水边嬉戏","bathe":"水边洗澡","companion":"同伴陪伴","courtship":"求偶展示","pupa_rest":"蛹期休息","pupa_sense":"蛹期感知","pupa_react":"感受到附近活动"}
var world := Model.new()
func presentation_owner_id()->int:return int(world.get_meta("presentation_owner_id",world.get_instance_id()))
func bind_presentation_world(w:Model)->void:
	if world==w:return
	world=w;roof_scope_stamp.clear();roof_faded.clear();tree_fade_ids.clear();pose_decor_receipt.clear();local_resource_minute=-1;local_static_stamp.clear();local_mobile_rows=[];scope_plant_count=-1;scope_cpu_stamp.clear();resource_visual_inputs.clear()

var texture_cache: Dictionary = {}
var actors: Dictionary = {}
var actor_pool:Array[Node2D]=[]
var pool_created:=0
var pool_reused:=0
const RENDER_RADIUS:=1120.0
const SECTION_SIZE:=17
var loaded_sections:Dictionary={}
var section_retention_enabled:=true
# The current region owns all static terrain geometry. Camera-local
# sections remain only an admission scope for dynamic presentation.
var full_region_render_enabled:=true
func full_region_render()->bool:return full_region_render_enabled and streaming() and direct_terrain_active()
func terrain_region()->Rect2i:return render_region if full_region_render() else visual_region()
var section_rect:=Rect2i()
var last_visibility_rect:=Rect2i()
var visibility_elapsed:=0.0
var field_elapsed:=0.0
var local_resources:Array=[]
var local_resource_minute:=-1
var local_resource_topology:Array=[]
var local_static_stamp:Array=[]
var local_static_rows:Array=[]
var local_mobile_rows:Array=[]
var local_static_rebuilds:=0
var local_static_reuses:=0
var terrain_cells_written:=0
var terrain_specs_reused:=0
var terrain_spec_reuse_enabled:=true
var sparse_soil_render_enabled:=true
var soil_section_index_enabled:=true
var soil_index_owner:Dictionary={}
var soil_index_size:=-1
var soil_sections:Dictionary={}
var soil_index_visits:=0
var soil_append_index_enabled:=true
var soil_addition_cursor:=0
var soil_index_full_builds:=0
var soil_index_appends:=0
func index_soil_row(p:Vector2i,k:String)->void:
	var section:Vector2i=world.search_section(p)
	if not soil_sections.has(section):soil_sections[section]=[]
	soil_sections[section].append([p,k])

func indexed_soil_keys(area:Rect2i)->Array:
	if not area.has_area():return []
	# Soil membership is append-only in the live model. A restored map
	# owns a new dictionary; its derived presentation index is replaced.
	if not is_same(soil_index_owner,world.soil) or soil_index_size!=world.soil.size():
		var log:Array=world.presentation_soil_additions
		var incremental:bool=soil_append_index_enabled and is_same(soil_index_owner,world.soil) and soil_index_size>=0 and soil_addition_cursor<=log.size() and world.soil.size()-soil_index_size==log.size()-soil_addition_cursor
		if incremental:
			for i in range(soil_addition_cursor,log.size()):
				var row:Array=log[i]
				index_soil_row(row[0],row[1]);soil_index_appends+=1
		else:
			soil_sections.clear();soil_index_full_builds+=1
			for k in world.soil:
				var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
				index_soil_row(p,k)
		soil_index_owner=world.soil;soil_index_size=world.soil.size();soil_addition_cursor=log.size()
	var lo:Vector2i=world.search_section(area.position)
	var hi:Vector2i=world.search_section(area.end-Vector2i.ONE)
	var rows:Array=[]
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			for row in soil_sections.get(Vector2i(x,y),[]):
				soil_index_visits+=1
				if area.has_point(row[0]):rows.append(row)
	rows.sort_custom(func(a,b):return a[0].y<b[0].y if a[0].y!=b[0].y else a[0].x<b[0].x)
	var keys:Array=[]
	for row in rows:keys.append(row[1])
	return keys
var direct_terrain_enabled:=true
# Replaces the hidden TileMap cell store in native continuous mode.
# Terrain, water and snow still use their existing authoritative data.
var native_ground_specs:Dictionary={}
func direct_terrain_active()->bool:return embedded and orbit_active() and direct_terrain_enabled
func spec_at(p:Vector2i)->Array:
	var q:Vector4i=native_ground_specs.get(p,Vector4i(-1,0,0,0))
	return [q.x,q.y,q.z,q.w,OrbitMesh.DIRS.find(waterfall_candidates.get(p,Vector2i.ZERO))+1]
var resource_render_candidates:=0
static var rock_face_textures:Dictionary={}
var height_waterfall_layer:TileMapLayer
var waterfall_candidates:Dictionary={}
var waterfall_specs:Dictionary={}
var height_faces:TileMapLayer
var rendered_height_revision:=-1
var rendered_water_minute:=-1
var rendered_water_height_revision:=-1
var water_render_world:=0
var water_render_scope:=Rect2i()
var water_render_topology:Dictionary={}
var water_render_basins:Dictionary={}
var water_render_media:Dictionary={}
var water_render_special:Dictionary={}
var water_render_fall_sites:Dictionary={}
var water_height_dirty:Dictionary={}
var exact_fall_geometry_enabled:=true
var water_render_fall_visits:=0
var sparse_water_render_enabled:=true
var water_render_cell_visits:=0
var water_scope_delta_enabled:=true
func water_keys_in_area(area:Rect2i)->Array:
	var keys:Array=[]
	if not area.has_area():return keys
	if area==render_region and full_region_render():return world.water_cells.keys()
	if area.get_area()<world.water_cells.size():
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var k:=world.key(Vector2i(x,y))
				if world.water_cells.has(k):keys.append(k)
	else:
		for k in world.water_cells:
			if area.has_point(world.pos(world.water_cells[k])):keys.append(k)
	return keys
func water_entering_keys(area:Rect2i,prior:Rect2i)->Array:
	var overlap:=area.intersection(prior)
	if not overlap.has_area():return water_keys_in_area(area)
	var keys:Array=[]
	for strip in [Rect2i(area.position,Vector2i(area.size.x,overlap.position.y-area.position.y)),Rect2i(Vector2i(area.position.x,overlap.end.y),Vector2i(area.size.x,area.end.y-overlap.end.y)),Rect2i(Vector2i(area.position.x,overlap.position.y),Vector2i(overlap.position.x-area.position.x,overlap.size.y)),Rect2i(Vector2i(overlap.end.x,overlap.position.y),Vector2i(area.end.x-overlap.end.x,overlap.size.y))]:
		keys.append_array(water_keys_in_area(strip))
	return keys
func water_refresh_keys(layer:TileMapLayer,area:Rect2i)->Array:
	var media:Dictionary={}
	var special:Dictionary={}
	for id in world.resource_kind_index.get("water",[]):
		var r:Dictionary=world.resources.get(id,{})
		if r.is_empty():continue
		var e:Dictionary=r.get("environment",{})
		media[id]=e.get("water_medium","fresh")
		for kind in ["frozen","contaminated"]:
			for k in e.get(kind,{}):
				if int(e[kind][k])>world.minute and world.water_cells.has(k):special[k]=int(special.get(k,0)) | (1 if kind=="frozen" else 2)
	for k in world.ambient_energy:
		if int(world.ambient_energy[k].get("solute",0))>=60 and world.water_cells.has(k):special[k]=int(special.get(k,0)) | 4
	var index:Dictionary=world.get_meta("water_basin_index",{})
	var topology_changed:=water_render_topology!=world.water_cells or water_render_basins!=index or water_render_media!=media
	var full:=not sparse_water_render_enabled or rendered_water_minute<0 or water_render_world!=presentation_owner_id() or topology_changed or (not water_scope_delta_enabled and water_render_scope!=area)
	var keys:Array=[]
	if full:
		# Only actual topology changes can alter dry coast materials.
		if water_render_world==presentation_owner_id() and topology_changed:
			var changed:Dictionary={}
			for k in water_render_topology:
				if not world.water_cells.has(k) or water_render_basins.get(k,"")!=index.get(k,"") or water_render_media.get(water_render_basins.get(k,""),"")!=media.get(index.get(k,""),""):changed[k]=water_render_topology[k]
			for k in world.water_cells:
				if not water_render_topology.has(k) or water_render_basins.get(k,"")!=index.get(k,"") or water_render_media.get(water_render_basins.get(k,""),"")!=media.get(index.get(k,""),""):changed[k]=world.water_cells[k]
			var affected:Dictionary={}
			for cell in changed.values():
				var p:Vector2i=world.pos(cell);affected[p]=true
				for d in world.DIRS:affected[p+d]=true;affected[p+d*2]=true
			for p in affected:
				if area.has_point(p) and not world.water_cells.has(world.key(p)):write_ground_cell(layer,p)
		keys=water_keys_in_area(area)
		water_render_scope=area;water_render_world=presentation_owner_id()
		water_render_topology=world.water_cells.duplicate(true);water_render_basins=index.duplicate();water_render_media=media
		water_render_fall_sites.clear()
		water_add_fall_sites(keys)
	else:
		if water_render_scope!=area:
			keys=water_entering_keys(area,water_render_scope)
			for p in water_render_fall_sites.keys():
				if not area.has_point(p):water_render_fall_sites.erase(p)
		# Only the locally affected water columns and falls need refreshed
		# heights. Other river basins and waterfalls retain their records.
		for k in water_height_dirty:
			if not world.water_cells.has(k):continue
			var p:Vector2i=world.pos(world.water_cells[k])
			if area.has_point(p):
				if not keys.has(k):keys.append(k)
				water_render_fall_sites.erase(p)
		water_add_fall_sites(keys)
		water_render_scope=area
		var dirty:=water_render_special.duplicate()
		dirty.merge(special,true)
		for k in dirty:
			if water_render_special.get(k,0)!=special.get(k,0) and world.water_cells.has(k) and area.has_point(world.pos(world.water_cells[k])) and not keys.has(k):keys.append(k)
		water_render_special=special
	water_height_dirty.clear()
	return keys
func water_add_fall_sites(keys:Array)->void:
	var H=Model.Entities.Heightfield
	var base:PackedByteArray=H.base_grid(world) if H.enabled(world) else PackedByteArray()
	var edits:Dictionary=world.totals.get("surface_height_edits",{})
	if not base.is_empty():
		for k in keys:
			var p:Vector2i=world.pos(world.water_cells[k])
			var h:int=H.read_height(world,p,base,edits)
			if h<=H.MAX_WALK_RISE:continue
			if exact_fall_geometry_enabled:
				var possible:=false
				for d in world.DIRS:
					var q:Vector2i=p+d
					if world.inside(q) and world.water_cells.has(world.key(q)) and h-H.read_height(world,q,base,edits)>H.MAX_WALK_RISE:
						possible=true;break
				if not possible:continue
			water_render_fall_sites[p]=true
var rendered_height_edits:Dictionary={}
var local_height_resource_updates:=0
func refresh_height_resource_cells(changed:Dictionary)->void:
	if changed.is_empty():return
	# Exact world membership is shared with construction/picking. A single
	# paid edit never schedules all of the city's static presentation donors.
	var ids:Dictionary={}
	for p in changed:
		for dy in range(-1,2):
			for dx in range(-1,2):
				for id in world.resource_topology_cells.get(p+Vector2i(dx,dy),{}):
					if (dx==0 and dy==0) or world.resources.get(id,{}).get("kind","")=="structure":ids[id]=true
	for id in ids:
		if not plants.has(id) or not world.resources.has(id):continue
		local_height_resource_updates+=1
		sync_resource_presentation(world.resources[id],false)
var animation_calls_last:=0
var visibility_scans:=0
const OrbitMesh=preload("res://runtime/ecology/ecology_orbit_mesh.gd")
const BuildingOrbit=preload("res://runtime/ecology/ecology_building_orbit.gd")
var orbit_mesh:Node2D
var terrain_region_residency:Dictionary={}
func orbit_active()->bool:return Model.Entities.Heightfield.continuous_view(world)
func orbit_mark(p:Vector2i)->void:
	if is_instance_valid(orbit_mesh):orbit_mesh.mark_cell(p,SECTION_SIZE)
func sync_orbit_mesh()->void:
	if not orbit_active():return
	if not is_instance_valid(orbit_mesh):
		orbit_mesh=OrbitMesh.new();orbit_mesh.name="OrbitTerrain";add_child(orbit_mesh)
		orbit_mesh.native_batches=embedded and DisplayServer.get_name()!="headless"
		orbit_mesh.native_records=orbit_mesh.native_batches and full_region_render()
		get_node("Terrain").hide();get_node("Terrain").enabled=false
		for layer in [height_faces,height_waterfall_layer,snow_layer]:
			if is_instance_valid(layer):layer.hide();layer.enabled=false
		orbit_mesh.set_pose(Model.Entities.Heightfield.view_yaw(world),Model.Entities.Heightfield.view_pitch(world))
	orbit_mesh.sync(self)
func orbit_depth(node:Node2D,h:float,bias:int=7)->void:
	if not is_instance_valid(node):return
	var previous:int=int(node.get_meta("orbit_applied_depth",-9999))
	var base:int=int(node.get_meta("orbit_native_depth",node.z_index)) if previous==node.z_index else node.z_index
	var z:=OrbitMesh.depth(h,bias+base) if orbit_active() else base
	if previous==z and node.z_index==z and int(node.get_meta("orbit_native_depth",-9999))==base:return
	node.set_meta("orbit_native_depth",base)
	node.z_index=z;node.set_meta("orbit_applied_depth",z)
func orbit_resource_depth(r:Dictionary,node:Node2D,h:float)->void:
	var lift:=0.0;var bias:=7
	if r.kind=="structure":
		var typ:=BuildingOrbit.kind(r)
		if typ in ["roof","deck"]:lift=BuildingOrbit.ROOF_LEVEL if typ=="roof" else 32.0;bias=5
		elif typ=="ground":bias=4
		elif world.Entities.Buildings.upper(r):lift=32.0
	orbit_depth(node,h+lift,bias)
func orbit_depth_all()->void:
	if not orbit_active():return
	var H=Model.Entities.Heightfield
	for id in resource_draw_ids():
		if world.resources.has(id):
			var r:Dictionary=world.resources[id]
			var node:Node2D=plants[id].get_parent()
			if node.visible:orbit_resource_depth(r,node,H.height(world,world.pos(r.cell)))
	orbit_depth_actors()
	for id in cave_entrances:
		var node:Node2D=cave_entrances[id]
		orbit_depth(node,float(node.get_meta("orbit_support",0)))
	for id in soil_views:
		var p:=Vector2i(int(str(id).get_slice(",",0)),int(str(id).get_slice(",",1)))
		orbit_depth(soil_views[id],H.height(world,p),5)
func orbit_depth_actors()->void:
	if not orbit_active():return
	var H=Model.Entities.Heightfield
	for uid in actors:
		if world.animals.has(uid):orbit_depth(actors[uid],H.height(world,world.pos(world.animals[uid].cell))+float(actors[uid].get_meta("physical_height",0.0)))
var orbit_visibility_pending:=false
var coalesced_region_pose_enabled:=true
var pending_region_pose:=false
var pose_decor_receipt:Array=[]
var pose_decor_reuses:=0
var camera_only_section_reuses:=0
var native_decor_revision:=0
func decor_pose_stamp()->Array:
	# Retain the proven local decor scope; stable geometry within it has
	# independent per-donor ownership receipts.
	return [presentation_owner_id(),world.minute,world.presentation_topology_revision,world.presentation_height_revision,section_rect,world.caves.size()]
var full_region_prune_stamp:Array=[]
var full_region_prune_visits:=0
var delta_resource_prune_enabled:=true
var delta_resource_prune_visits:=0
var resource_scope_passes:=0

func reproject_orbit_entities(coalesce:bool=false)->void:
	if not orbit_active():return
	if coalesce and coalesced_region_pose_enabled and full_region_render():
		pending_region_pose=true;orbit_visibility_pending=true
		return
	pending_region_pose=false
	apply_orbit_pose(coalesce)
func apply_orbit_pose(coalesce:bool=false,sections_refreshed:bool=false)->void:
	var H=Model.Entities.Heightfield
	if is_instance_valid(orbit_mesh):orbit_mesh.set_pose(H.view_yaw(world),H.view_pitch(world))
	# Read the authoritative terrain once and share one projection basis
	# across the entire visual pass. No per-resource height cache to invalidate.
	var base:PackedByteArray=H.base_grid(world) if H.enabled(world) else PackedByteArray()
	var edits:Dictionary=world.totals.get("surface_height_edits",{})
	var projection:=Transform2D(H.plane_project(world,Vector2.RIGHT),H.plane_project(world,Vector2.DOWN),H.view_anchor(world,Vector2(16,32)))
	# Rotation must invalidate only the camera envelope. The existing
	# resource-scope stamp already contains yaw/pitch/section bounds, so
	# don't force a second scope traversal when the same pose was published.
	update_resource_scope(false,true,projection,base,edits)
	var samples:Dictionary={}
	for uid in actors.keys():
		if not world.animals.has(uid):continue
		var a:Dictionary=world.animals[uid];var n:Node2D=actors[uid]
		var old:Variant=n.get_meta("motion") if n.has_meta("motion") else null
		if old is Tween and old.is_running():old.kill()
		var loc:Vector3=world.SpatialMotion.location(world,a,world.pos(a.cell),int(a.get("flight_level",0)),world.SpatialMotion.airborne(a))
		set_physical_sample(n,loc);n.set_meta("target_position",n.position);n.set_meta("target_height",loc.z)
		samples[uid]=loc
		if n.has_meta("travel_row"):n.remove_meta("travel_row")
	if not sections_refreshed:
		for id in soil_views:
			var p:=Vector2i(int(str(id).get_slice(",",0)),int(str(id).get_slice(",",1)))
			var h:int=H.read_height(world,p,base,edits) if not base.is_empty() else 0
			soil_views[id].position=projection*(Vector2(p)*32.0)-Vector2(0,roundi(H.display_elevation(h))+16)
			orbit_depth(soil_views[id],h,5)
		for id in track_views:
			if world.resources.has(id):track_views[id].position=feet(world.pos(world.resources[id].cell))-Vector2(0,16)
		var decor_receipt:Array=decor_pose_stamp()
		if not full_region_render() or pose_decor_receipt!=decor_receipt:
			make_cave_entrances();sync_nests();MeatView.sync(world,actor_layer,meat_views,animator,"",visual_region())
			pose_decor_receipt=decor_receipt
		else:
			# Camera-facing mountain mouths and local raid lights are the only
			# genuinely pose-sensitive parts of immutable cave/nest geometry.
			# No nest stock lookup, scene tree rebuild or meat scan on yaw alone.
			refresh_cave_pose();pose_decor_reuses+=1
		for id in cave_entrances:
			var node:Node2D=cave_entrances[id]
			orbit_depth(node,float(node.get_meta("orbit_support",0)))
	# The embedded visual pass follows the input pose in this frame.
	# It owns current realtime effects, visibility and animation after
	# simulation; avoid running them twice on drag frames.
	if coalesce:
		orbit_visibility_pending=true;field_elapsed=1.0/30.0
	else:
		refresh_actor_visibility();sync_realtime_actors(true,samples);orbit_depth_actors()

# Camera sections are presentation only. The original world remains authoritative.
func streaming()->bool:
	return world.expanded_formal_kanto and embedded
func view_cell(p:Vector2i)->Vector2i:return Model.Entities.Heightfield.view_cell(world,p)
func camera_pixel_rect(padding:float=0.0)->Rect2:
	var screen:=get_viewport_rect().size
	var focus:=feet(player_cell) if not is_instance_valid(player) else player.position
	var cam:=get_viewport().get_camera_2d()
	var zoom:=Vector2.ONE
	if is_instance_valid(cam): zoom=cam.zoom
	var half:=screen/Vector2(maxf(zoom.x,0.01),maxf(zoom.y,0.01))*0.5
	if is_instance_valid(cam) and render_ready:
		focus=cam.get_screen_center_position()
	elif not orbit_active():
		var projected:Rect2i=Model.Entities.Heightfield.view_rect(world,render_region)
		var bounds:=Rect2(Vector2(projected.position*TILE),Vector2(projected.size*TILE))
		focus.x=clampf(focus.x,bounds.position.x+half.x,maxf(bounds.position.x+half.x,bounds.end.x-half.x))
		focus.y=clampf(focus.y,bounds.position.y+half.y,maxf(bounds.position.y+half.y,bounds.end.y-half.y))
	return Rect2(focus-half,half*2.0).grow(padding)
func camera_cells(padding:float=0.0)->Rect2i:
	var rect:=camera_pixel_rect(padding)
	if orbit_active():
		var H=Model.Entities.Heightfield
		rect.size.y+=H.MAX_DISPLAY_HEIGHT
		var a:=Vector2.INF;var b:=-Vector2.INF
		for point in [rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]:
			var q:Vector2=H.plane_unproject(world,point-Vector2(16,16))/32.0
			a=a.min(q);b=b.max(q)
		return Rect2i(Vector2i(a.floor())-Vector2i.ONE,Vector2i(b.ceil()-a.floor())+Vector2i.ONE*2).intersection(render_region)
	var first:=Vector2i(floori(rect.position.x/TILE),floori(rect.position.y/TILE))
	var last:=Vector2i(ceili(rect.end.x/TILE),ceili(rect.end.y/TILE))
	if Model.Entities.Heightfield.enabled(world):last.y+=ceili(float(Model.Entities.Heightfield.MAX_DISPLAY_HEIGHT)/TILE)
	return Model.Entities.Heightfield.world_rect(world,Rect2i(first,last-first)).intersection(render_region)
func visual_region()->Rect2i:
	return section_rect if streaming() and section_rect.has_area() else render_region
func in_actor_view(a:Dictionary,buffer:float=160.0)->bool:
	if not streaming(): return render_region.has_point(world.pos(a.cell)) and feet(world.pos(a.cell)).distance_to(player.position)<=RENDER_RADIUS+128
	if not render_region.has_point(world.pos(a.cell)): return false
	var rect:=camera_pixel_rect(buffer)
	return rect.has_point(feet(world.pos(a.cell))) or rect.has_point(feet(world.pos(a.cell))-Vector2(0,float(a.get("flight_level",0))*32.0))
const VisualScope=preload("res://runtime/ecology/ecology_visual_scope.gd")
var resource_scope_stamp:Array=[]
var resident_resource_stamp:Array=[]
var resource_admitted:Dictionary={}
var native_depth_owner:Node
var resource_gpu_dirty:Dictionary={}
var native_scope_reentry_reuse_enabled:=true
var native_scope_reentry_reuses:=0
var resource_change_dispatch_enabled:=true
var resource_visual_inputs:Dictionary={}
var resource_unchanged_skips:=0
var resource_visual_dispatches:=0
var unchanged_plain_buildings:=0
var plain_building_dispatch_enabled:=true
var unchanged_roof_dispatch_enabled:=true
var unchanged_roofs:=0
var exact_pose_dispatch_enabled:=true
var unchanged_tree_dispatch_enabled:=true
var unchanged_trees:=0
var building_pose_only:=0
func unchanged_native_resource(r:Dictionary,s:Sprite2D,node:Node2D)->bool:
	if resource_change_dispatch_enabled and plain_building_dispatch_enabled and r.kind=="structure":
			# The same change-dispatch owner can also avoid reconfiguring
		# inert building donors. The scope owner still projects on turns.
		# Powered, fuelled, roof, tower and animated donors stay dynamic.
		var B=Model.Entities.Buildings
		var kind:String=B.type_of(r)
		var spec:Dictionary=B.TYPES.get(kind,{})
		var roof:bool=spec.get("form","")=="roof"
		if not spec.is_empty() and B.power_role(r)=="" and B.duration(kind)==0 and not spec.get("requires_water",false) and not spec.get("night_light",false) and not spec.get("signal_lamp",false) and (not roof or (unchanged_roof_dispatch_enabled and orbit_active() and not roof_cutaway(world.player_obstacle,world.pos(r.cell)))) and not r.building.has("tower") and not resource_reactions.has(r.id):
			var key:Array=[s.get_instance_id(),kind,B.art(r,world.minute),r.building.hp,world.pos(r.cell),B.upper(r),world.presentation_height_at(world.pos(r.cell),true),r.building.get("open",false)]
			if roof:key.append_array([B.topology_epoch(world),r.building.get("roof_rise",[]).duplicate(),s.self_modulate.a,roof_faded.has(r.id)])
			elif spec.get("access","")!="":key.append(B.topology_epoch(world))
			var prior:Dictionary=resource_visual_inputs.get(r.id,{})
			if prior.get("building_key",[])==key and (not roof or not roof_faded.has(r.id)):
				var target:=feet(world.pos(r.cell))
				if node.position==target or (exact_pose_dispatch_enabled and orbit_active() and is_instance_valid(native_depth_owner) and native_depth_owner.active):
					if node.position!=target:
						node.position=target
						if native_volume_pose_ready(node):pose_building_plane(r,s,node,true)
						else:project_building_plane(r,s,node)
						building_pose_only+=1
					resource_unchanged_skips+=1;unchanged_plain_buildings+=1;unchanged_roofs+=int(roof);return true
			resource_visual_inputs[r.id]={"building_key":key};return false
		resource_visual_inputs.erase(r.id)
		return false
	# Mature tree geometry has a much smaller visual input than its food,
	# growth and ecological history. Keep live canopy animation and hit
	# feedback; avoid reconfiguring the same tree merely as its age advances.
	if resource_change_dispatch_enabled and unchanged_tree_dispatch_enabled and r.kind=="tree" and r.has("environment") and not r.environment.get("legacy_geometry",false) and not resource_reactions.has(r.id):
		var art:String=Model.Entities.art(r)
		if art!="" and tree_geometry.has(r.id):
			var key:Array=[s.get_instance_id(),art,Model.Entities.tree_size(r),int(r.environment.get("art_revision",1)),float(r.environment.health),render_refuge_occupant(r.id),world.pos(r.cell),world.presentation_height_at(world.pos(r.cell))]
			var prior:Dictionary=resource_visual_inputs.get(r.id,{})
			if prior.get("tree_key",[])==key:
				var target:=feet(world.pos(r.cell))
				if node.position!=target:node.position=target;tree_geometry[r.id].root=target
				resource_unchanged_skips+=1;unchanged_trees+=1;return true
			resource_visual_inputs[r.id]={"tree_key":key};return false
	if r.kind=="tree":resource_visual_inputs.erase(r.id)
	# Only GPU-owned static artwork can skip the legacy configurator.
	# Moving, destructible feedback, climate-sensitive and occluding
	# donors still use their original executor.
	if not resource_change_dispatch_enabled or r.kind not in ["grass","shrub","flower","seed","berry","shell","sand","mud","litter","humus","bamboo","roots","floating","rubble","sediment","quicksand","log","stump","mound"]:return false
	if not native_resource_scope_managed(r.id,r,s,node) or resource_reactions.has(r.id):
		resource_visual_inputs.erase(r.id);return false
	var prior:Dictionary=resource_visual_inputs.get(r.id,{})
	var owner:String=render_refuge_occupant(r.id)
	var revision:int=world.presentation_height_at(world.pos(r.cell))
	if prior.get("owner") == owner and prior.get("height")==revision and prior.get("sprite")==s.get_instance_id() and prior.get("resource")==r:
		resource_unchanged_skips+=1;return true
	resource_visual_inputs[r.id]={"owner":owner,"height":revision,"sprite":s.get_instance_id(),"resource":r.duplicate(true)}
	return false

var native_projection_skips:=0
func native_resource_scope_managed(id:String,r:Dictionary,s:Sprite2D,node:Node2D)->bool:
	return is_instance_valid(native_depth_owner) and native_depth_owner.native_scope_managed(id,r,s,node)
var resource_storage:Node2D
var resource_local:Dictionary={}
# Presentation index: the local set is shared by resource admission and
# nest lookup. CPU-only donors are a derived subset of that same set.
var exact_scope_index_enabled:=true
var scope_source:Array=[]
var scope_plant_count:=-1
var scope_candidates:Dictionary={}
var scope_cpu_source:Dictionary={}
var scope_cpu_stamp:Array=[]
var scope_cpu_ids:Array=[]
var scope_cpu_rebuilds:=0
var scope_cpu_visits:=0
var scope_cpu_delta_visits:=0
var scope_gpu_skips:=0

func resource_draw_ids()->Array:
	return resource_admitted.keys() if full_region_render() else plants.keys()
func park_resource(id:String)->void:
	if not plants.has(id) or not is_instance_valid(resource_storage):return
	var node:Node2D=plants[id].get_parent()
	node.hide()
	if node.get_parent()!=resource_storage:node.reparent(resource_storage)
func admit_resource(id:String)->void:
	if not plants.has(id) or not world.resources.has(id) or not is_instance_valid(resource_storage):return
	var node:Node2D=plants[id].get_parent()
	if node.get_parent()!=resource_storage:return
	var r:Dictionary=world.resources[id]
	var upper:bool=r.kind=="structure" and Model.Entities.Buildings.layer(Model.Entities.Buildings.type_of(r))==1
	node.reparent(building_floor_layer if upper else actor_layer)
func resource_scope_candidates()->Dictionary:
	var rows:=visible_resources()
	if exact_scope_index_enabled and is_same(rows,scope_source) and plants.size()==scope_plant_count:return scope_candidates
	var local:Dictionary={}
	for r in rows:
		if plants.has(r.id):local[r.id]=true
	scope_source=rows;scope_plant_count=plants.size();scope_candidates=local
	return local
func cpu_resource_scope(local_ids:Dictionary)->Array:
	if not exact_scope_index_enabled or not is_instance_valid(native_depth_owner):return local_ids.keys()
	# Batch membership has its own world-event journal. A single tree
	# becoming dynamic or a cave entering native ownership must never
	# invalidate the entire local CPU set, even though the diagnostic
	# resident_membership_revision increases.
	var stamp:Array=[native_depth_owner.get_instance_id(),native_depth_owner.resident_auto_scope_active()]
	if scope_cpu_stamp==stamp:
		# A view change never changes the executor of objects already in
		# the same native resident registry. Visit only entering/leaving IDs
		# and exact GPU receipts, not the whole local candidate collection.
		var changed:Dictionary={}
		if not is_same(local_ids,scope_cpu_source):
			for id in scope_cpu_source:
				if not local_ids.has(id):scope_cpu_ids.erase(id)
			for id in local_ids:
				if not scope_cpu_source.has(id):changed[id]=true
			scope_cpu_source=local_ids
		for id in resource_gpu_dirty:
			if local_ids.has(id):changed[id]=true
		for id in native_depth_owner.resident_scope_dirty:
			if local_ids.has(id):changed[id]=true
		native_depth_owner.resident_scope_dirty.clear()
		for id in changed:
			if not plants.has(id) or not world.resources.has(id):continue
			scope_cpu_delta_visits+=1
			var s:Sprite2D=plants[id];var n:Node2D=s.get_parent()
			if native_resource_scope_managed(id,world.resources[id],s,n):
				scope_cpu_ids.erase(id)
				if n.visible or n.get_parent()!=resource_storage:park_resource(id)
				native_projection_skips+=1;scope_gpu_skips+=1
			elif not scope_cpu_ids.has(id):scope_cpu_ids.append(id)
		return scope_cpu_ids
	scope_cpu_source=local_ids;scope_cpu_stamp=stamp;scope_cpu_ids=[];scope_cpu_rebuilds+=1
	native_depth_owner.resident_scope_dirty.clear()
	for id in local_ids:
		if not plants.has(id) or not world.resources.has(id):continue
		var s:Sprite2D=plants[id];var n:Node2D=s.get_parent()
		if native_resource_scope_managed(id,world.resources[id],s,n):
			if n.visible or n.get_parent()!=resource_storage:park_resource(id)
			native_projection_skips+=1;scope_gpu_skips+=1
		else:scope_cpu_ids.append(id)
	return scope_cpu_ids
func resource_scope_key(area:Rect2)->Array:
	var H=Model.Entities.Heightfield
	return [area,H.view_yaw(world),H.view_pitch(world),world.minute,plants.size(),section_rect,resource_membership_stamp()]
func resource_shadow_axis()->Vector2:
	var sky:Dictionary=world.Climate.celestial(world)
	if float(sky.strength)<=0.001:return Vector2.ZERO
	var d:Vector3=sky.direction
	return Model.Entities.Heightfield.plane_project(world,-Vector2(d.x,d.y)/maxf(0.035,d.z))+Vector2.DOWN
# Only ordinary resource roots with the existing identity layer may
# use a proposed position. Buildings and moving leaves keep their pose.
func resource_plain_root(r:Dictionary,node:Node2D)->bool:
	return r.kind not in ["structure","leaf"] and (node.get_parent()==actor_layer or (full_region_render() and node.get_parent()==resource_storage)) and node.get_parent().transform==Transform2D.IDENTITY and node.rotation==0.0 and node.scale==Vector2.ONE and node.skew==0.0
func resource_in_scope(r:Dictionary,s:Sprite2D,area:Rect2,cast:Vector2,inverse:Variant=null,proposed:Variant=null)->bool:
	var local:Transform2D=global_transform.affine_inverse() if inverse==null else inverse
	var body:Rect2
	if proposed is Vector2:
		body=(Transform2D(0.0,proposed)*s.transform*s.get_rect()).grow(12.0)
	else:body=VisualScope.sprite_rect(s,self,local).grow(12.0)
	# Structural faces rotate independently of their donor sprite. Their
	# tile-sized support and upper floor are included before projecting.
	if r.kind=="structure":
		var foot:Vector2=local*s.get_parent().global_position
		body=body.merge(Rect2(foot-Vector2(48,96),Vector2(96,112)))
	if area.intersects(body):return true
	if visual_lit_buildings.has(r.id):
		var foot:Vector2=local*s.get_parent().global_position
		if area.intersects(Rect2(foot-Vector2.ONE*190.0,Vector2.ONE*380.0)):return true
	if cast==Vector2.ZERO:return false
	# A light-facing billboard can be wider in the ground plane than its
	# screen-facing silhouette. Bound this turn and the maximum height to
	# a lower receiver, including the exaggerated terrain relief.
	var footprint:=body.grow(maxf(16.0,body.size.x*0.5))
	var height:float=Model.Entities.Heightfield.MAX_DISPLAY_HEIGHT+maxf(64.0,body.size.y)+32.0
	return area.intersects(VisualScope.swept_rect(footprint,cast*height))
func update_resource_scope(force:bool=false,reproject:bool=false,projection:Transform2D=Transform2D.IDENTITY,base:PackedByteArray=PackedByteArray(),edits:Dictionary={})->void:
	if not orbit_active() or (not streaming() and not reproject):return
	var area:=camera_pixel_rect()
	var key:=resource_scope_key(area)
	if not force and resource_scope_stamp==key:return
	resource_scope_stamp=key;resource_scope_passes+=1
	begin_refuge_render()
	var cast:=resource_shadow_axis()
	var local:=global_transform.affine_inverse()
	var H=Model.Entities.Heightfield
	# Only the spatially admitted donor set is projected. All other static
	# donors remain resident and hidden until a new spatial admission.
	var local_ids:Dictionary=resource_scope_candidates() if full_region_render() else {}
	var candidates:Array=local_ids.keys() if full_region_render() else plants.keys()
	if full_region_render():
		for id in resource_admitted:
			if not local_ids.has(id):park_resource(id)
		resource_admitted.clear()
		for id in local_ids:
			if not resource_local.has(id) and world.resources.has(id):
				# The resident GPU row already owns its immutable appearance.
				# Crossing a camera envelope is not a world/art/health change.
				# A real visual receipt still sets resource_gpu_dirty, while
				# moving, translucent and reaction donors retain the old path.
				var r:Dictionary=world.resources[id]
				var native_ready:bool=native_scope_reentry_reuse_enabled and is_instance_valid(native_depth_owner) and native_depth_owner.resident_resource_ids.has(id) and not resource_gpu_dirty.has(id)
				if native_ready:
					var s:Sprite2D=plants[id]
					native_ready=native_resource_scope_managed(id,r,s,s.get_parent())
				if native_ready:native_scope_reentry_reuses+=1
				else:sync_resource_presentation(r,false)
		resource_local=local_ids
		if exact_scope_index_enabled:candidates=cpu_resource_scope(local_ids)
	scope_cpu_visits+=candidates.size()
	for id in candidates:
		if not world.resources.has(id):continue
		if not full_region_render():admit_resource(id)
		var s:Sprite2D=plants[id];var node:Node2D=s.get_parent()
		var r:Dictionary=world.resources[id]
		if native_resource_scope_managed(id,r,s,node):
			if node.visible or node.get_parent()!=resource_storage:park_resource(id)
			native_projection_skips+=1;continue
		var p:Vector2i=world.pos(r.cell);var h:=0;var proposed:Variant=null
		var plain:=resource_plain_root(r,node)
		if reproject:
			h=H.read_height(world,p,base,edits) if not base.is_empty() else 0
			var pos:=projection*(Vector2(p)*32.0)-Vector2(0,roundi(H.display_elevation(h)))
			if plain:proposed=pos
			else:node.position=pos
		elif plain and not node.visible:
			# Hidden donors need not track every camera turn. Test their
			# current canonical pose before publishing any Node2D transform.
			proposed=feet(p)
		var admitted:=resource_in_scope(r,s,area,cast,local,proposed)
		if full_region_render():
			if admitted:
				resource_admitted[id]=true;admit_resource(id)
			else:
				park_resource(id);continue
		if not reproject and node.visible==admitted:continue
		if admitted and proposed is Vector2:node.position=proposed
		if admitted and tree_geometry.has(id):tree_geometry[id].root=node.position
		node.visible=admitted
		if admitted:
			if r.kind=="structure":project_building_plane(r,s,node)
			orbit_resource_depth(r,node,h if reproject else H.height(world,p))
	end_refuge_render()
var visual_transients:Array[Node2D]=[]
var capture_hidden_uid:=""
var capture_hidden_at:=Vector2.ZERO
var visual_lit_buildings:Dictionary={}
var shared_building_light:GradientTexture2D
var visible_building_flows:Dictionary={}
var electric_building_views:Dictionary={}
var last_electric_visual_minute:=-1
func effect_visible(pos:Vector2,radius:float=0.0)->bool:
	var bounds:=camera_pixel_rect()
	return bounds.has_point(pos) if radius<=0.0 else bounds.intersects(Rect2(pos-Vector2.ONE*radius,Vector2.ONE*radius*2.0))
func actor_foot(a:Dictionary)->Vector2:
	if world.spatial_motion_enabled:
		var loc:Vector3=world.SpatialMotion.location(world,a,world.pos(a.cell),int(a.get("flight_level",0)),world.SpatialMotion.airborne(a))
		return Model.Entities.Heightfield.project_body(world,a,loc)
	return feet(world.pos(a.cell))-Vector2(0,float(a.get("flight_level",0))*32.0)
func actor_visible(a:Dictionary,area:Rect2)->bool:
	return render_region.has_point(world.pos(a.cell)) and area.intersects(VisualScope.body_rect(world,a,actor_foot(a)))
func actor_node_visible(uid:String)->bool:
	if not actors.has(uid) or not world.animals.has(uid):return false
	var n:Node2D=actors[uid]
	return camera_pixel_rect().intersects(VisualScope.body_rect(world,world.animals[uid],n.position-Vector2(0,float(n.get_meta("physical_height",0.0)))))
func update_local_effects()->void:
	for i in range(visual_transients.size()-1,-1,-1):
		var fx:=visual_transients[i]
		if not is_instance_valid(fx) or fx.is_queued_for_deletion():visual_transients.remove_at(i);continue
		if fx.has_meta("z_resonance") and is_instance_valid(player):fx.position=player.position
		if not effect_visible(fx.global_position,float(fx.get_meta("visual_extent",32.0))):
			fx.hide();fx.queue_free();visual_transients.remove_at(i)
	# One update per ecological minute, only admitted/presented lights.
	if last_electric_visual_minute!=world.minute:
		last_electric_visual_minute=world.minute
		for id in electric_building_views.keys():
			if not plants.has(id) or not world.resources.has(id):electric_building_views.erase(id);continue
			var sprite:Sprite2D=plants[id];var r:Dictionary=world.resources[id]
			var lit:bool=Model.Entities.Buildings.visual_lit(world,r)
			if lit!=bool(sprite.get_meta("electric_lit",false)):
				configure_building(r,sprite,sprite.get_parent());resource_gpu_dirty[id]=true
	for id in visible_building_flows.keys():
		if not plants.has(id) or not world.resources.has(id):visible_building_flows.erase(id);continue
		var sprite:Sprite2D=plants[id]
		var r:Dictionary=world.resources[id]
		if Model.Entities.Buildings.art(r,world.minute)!="city_fountain":
			configure_building(r,sprite,sprite.get_parent());continue
		if sprite.hframes==4 and effect_visible(sprite.get_parent().global_position,48.0):
			sprite.frame=posmod(int(Time.get_ticks_msec()/180),4)
	for id in visual_lit_buildings.keys():
		if not plants.has(id) or not world.resources.has(id):visual_lit_buildings.erase(id);continue
		var s:Sprite2D=plants[id];var n:Node2D=s.get_parent();var r:Dictionary=world.resources[id]
		var light:PointLight2D=n.get_node_or_null("CampfireLight")
		var flame:AnimatedSprite2D=n.get_node_or_null("CampfireFlame")
		var lit:bool=Model.Entities.Buildings.visual_lit(world,r)
		var body_on:=effect_visible(n.global_position,32.0)
		var light_on:=lit and effect_visible(n.global_position,190.0)
		if light_on and light==null:configure_building(r,s,n);continue
		if light!=null:light.enabled=light_on
		if flame!=null:
			if lit and body_on:
				flame.show();s.hide()
				if not flame.is_playing():flame.play("default")
			else:flame.stop();flame.hide();s.show()
		elif lit and body_on and Model.Entities.Buildings.type_of(r) in ["ECO_BUILD_FIRE","ECO_BUILD_SMELTER"]:configure_building(r,s,n)


func stream_sections()->bool:
	if not streaming(): return false
	var layer:TileMapLayer=get_node_or_null("Terrain")
	if layer==null: return false
	var rect:=camera_cells(128.0 if orbit_active() else 256.0)
	if not rect.has_area(): return false
	var begin:=Vector2i(floori(float(rect.position.x)/SECTION_SIZE),floori(float(rect.position.y)/SECTION_SIZE))
	var end:=Vector2i(floori(float(rect.end.x-1)/SECTION_SIZE),floori(float(rect.end.y-1)/SECTION_SIZE))
	var desired:Dictionary={}
	var H=Model.Entities.Heightfield
	var screen:=camera_pixel_rect(128.0)
	var orbit:=orbit_active()
	var projection:=Transform2D(H.plane_project(world,Vector2.RIGHT),H.plane_project(world,Vector2.DOWN),Vector2(16,16)) if orbit else Transform2D.IDENTITY
	for y in (range(begin.y,end.y+1) if not full_region_render() else []):
		for x in range(begin.x,end.x+1):
			var k:=Vector2i(x,y)
			if orbit and not (section_retention_enabled and loaded_sections.has(k)):
				# Existing sections inside the current streaming envelope remain
				# resident. The native camera/light bounds still cull their draws.
				# Never allocate a new off-screen section just for retention.
				# Reject sections that cannot project into the padded viewport,
				# even at the tallest real terrain elevation. Do not fill an
				# all-direction square when looking almost horizontally.
				var bounds:=Rect2i(k*SECTION_SIZE,Vector2i.ONE*SECTION_SIZE).intersection(render_region)
				var a:=Vector2(bounds.position)*32.0-Vector2(16,16);var b:=Vector2(bounds.end)*32.0+Vector2(16,16)
				var lo:=Vector2.INF;var hi:=-Vector2.INF
				for p in [a,Vector2(a.x,b.y),b,Vector2(b.x,a.y)]:
					var q:Vector2=projection*Vector2(p);lo=lo.min(q);hi=hi.max(q)
				lo.y-=H.MAX_DISPLAY_HEIGHT
				if not screen.intersects(Rect2(lo,hi-lo)):continue
			desired[k]=true
	var revision:int=world.totals.get("surface_height_revision",0)
	var height_changed:bool=revision!=rendered_height_revision
	var next_rect:=Rect2i(begin*SECTION_SIZE,(end-begin+Vector2i.ONE)*SECTION_SIZE).intersection(render_region)
	if full_region_render():
		var lo:=Vector2i((Vector2(render_region.position)/SECTION_SIZE).floor())
		var hi:=Vector2i((Vector2(render_region.end-Vector2i.ONE)/SECTION_SIZE).floor())
		if loaded_sections.size()==(hi.x-lo.x+1)*(hi.y-lo.y+1):
			desired=loaded_sections
		else:
			desired.clear()
			for y in range(lo.y,hi.y+1):
				for x in range(lo.x,hi.x+1):desired[Vector2i(x,y)]=true
		# No geometry or ground cell changes on camera movement alone.
		if not height_changed and is_same(desired,loaded_sections):
			if section_rect==next_rect:return false
			# Moving the camera changes only the presentation envelope. The
			# resource query must see the new envelope, but it is NOT a section
			# rebuild: otherwise refresh_sections() synchronously invokes
			# prune/make/soil/cave/nest and creates a first-turn frame spike.
			section_rect=next_rect;local_resource_minute=-1;camera_only_section_reuses+=1
			return false
	if desired==loaded_sections and not height_changed and section_rect==next_rect:return false
	var dirty:Dictionary={}
	var changed_heights:Dictionary={}
	var base:PackedByteArray=H.grid(world) if H.enabled(world) else PackedByteArray()
	var current_edits:Dictionary={}
	var direct:=direct_terrain_active()
	var rocks:=layer.tile_set.has_source(1);var coast:=layer.tile_set.has_source(2)
	var materials:Dictionary={}
	var ground_read:Dictionary={}
	var prior_region:Dictionary=terrain_region_residency.get(OrbitMesh.region_identity(self),{}) if terrain_spec_reuse_enabled and direct and full_region_render() and loaded_sections.is_empty() else {}
	if prior_region.is_empty() and terrain_spec_reuse_enabled and direct and full_region_render() and loaded_sections.is_empty():
		prior_region=OrbitMesh.read_disk_region(self)
		if not prior_region.is_empty():terrain_region_residency[OrbitMesh.region_identity(self)]=prior_region
	var same_heights:bool=not prior_region.is_empty() and prior_region.heights==base
	if height_changed:
		var edits:Dictionary=world.totals.get("surface_height_edits",{})
		var keys:=rendered_height_edits.duplicate()
		keys.merge(edits,true)
		for key in keys:
			if rendered_height_edits.get(key,-1)==edits.get(key,-1):continue
			var p:=Vector2i(int(str(key).get_slice(",",0)),int(str(key).get_slice(",",1)))
			changed_heights[p]=true
			# Material and face selection use the four adjacent supports.
			for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				dirty[p+d]=true
			if is_instance_valid(orbit_mesh):
				# A cliff's lower edge also reads its adjacent corner profile.
				for dy in range(-2,3):
					for dx in range(-2,3):orbit_mesh.mark_cell(p+Vector2i(dx,dy),SECTION_SIZE)
		rendered_height_edits=edits.duplicate()
		for p in changed_heights:
			for dy in range(-1,2):
				for dx in range(-1,2):
					var q:Vector2i=p+Vector2i(dx,dy)
					var water_key:String=world.key(q)
					if world.water_cells.has(water_key):water_height_dirty[water_key]=true
	rendered_height_revision=revision
	for k in loaded_sections:
		if desired.has(k): continue
		if is_instance_valid(orbit_mesh):orbit_mesh.mark(k)
		var area:=Rect2i(k*SECTION_SIZE,Vector2i(SECTION_SIZE,SECTION_SIZE)).intersection(render_region)
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var p:=Vector2i(x,y)
				if direct_terrain_active():native_ground_specs.erase(p)
				else:
					layer.erase_cell(view_cell(p))
					if is_instance_valid(height_faces):height_faces.erase_cell(view_cell(p))
	for k in desired:
		if loaded_sections.has(k): continue
		var area:=Rect2i(k*SECTION_SIZE,Vector2i(SECTION_SIZE,SECTION_SIZE)).intersection(render_region)
		var cached:Array=orbit_mesh.cached_ground_row(self,k,layer.tile_set) if terrain_spec_reuse_enabled and direct_terrain_active() and is_instance_valid(orbit_mesh) else []
		if cached.is_empty() and not prior_region.is_empty() and prior_region.chunks.has(k) and (same_heights or OrbitMesh.height_neighborhood_equal(prior_region.heights,base,area,Vector2i(world.map_width,world.map_height))):cached=prior_region.chunks[k][0]
		var reuse:bool=not cached.is_empty() and cached[2]==area
		var values:PackedInt32Array=cached[7] if reuse else PackedInt32Array()
		if direct and ground_read.is_empty():ground_read=Terrain.ground_read(world,coast)
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var p:=Vector2i(x,y)
				if direct:
					var q:=Vector4i(-1,0,0,0)
					if reuse:
						var i:int=((y-area.position.y)*area.size.x+x-area.position.x)*7
						q=Vector4i(values[i],values[i+1],values[i+2],values[i+3])
					if reuse and Terrain.reusable_dry(world,p,q,base,ground_read,coast):terrain_specs_reused+=1
					else:
						var spec:=Terrain.ground_spec(world,p,rocks,coast,true,base,current_edits,ground_read)
						q=Vector4i(spec[0],spec[1],spec[2],spec[3]);terrain_cells_written+=1
					var material:=Vector3i(q.x,q.y,q.z)
					if not materials.has(material):
						Terrain.apply_material(layer.tile_set,[q.x,q.y,q.z,q.w]);materials[material]=true
					native_ground_specs[p]=q
				else:write_ground_cell(layer,p,base,current_edits)
		if direct and is_instance_valid(orbit_mesh):orbit_mesh.mark(k)
	for p:Vector2i in dirty:
		if not render_region.has_point(p):continue
		var k:=Vector2i(floori(float(p.x)/SECTION_SIZE),floori(float(p.y)/SECTION_SIZE))
		if loaded_sections.has(k) and desired.has(k):write_ground_cell(layer,p,base,current_edits)
	if not loaded_sections.is_empty():
		refresh_height_resource_cells(changed_heights)
		if not changed_heights.is_empty():resource_scope_stamp.clear()
	loaded_sections=desired
	section_rect=next_rect
	local_resource_minute=-1
	return true

func visible_resources()->Array:
	if not streaming(): return world.resources.values()
	var membership:=resource_membership_stamp()
	var area:=visual_region().grow(2).intersection(render_region)
	var stamp:Array=[membership,area]
	if local_resource_minute==world.minute and local_static_stamp==stamp:return local_resources
	local_resource_topology=membership
	resource_render_candidates=0
	var rebuilt:=local_static_stamp!=stamp
	if rebuilt:
		local_static_stamp=stamp;local_static_rows=[];local_static_rebuilds+=1
		if area.has_area():
			var lo:Vector2i=world.search_section(area.position)
			var hi:Vector2i=world.search_section(area.end-Vector2i.ONE)
			var seen:Dictionary={}
			for sections in world.resource_sections.values():
				for y in range(lo.y,hi.y+1):
					for x in range(lo.x,hi.x+1):
						for id in sections.get(Vector2i(x,y),{}):seen[id]=true
			for id in seen:
				var r:Dictionary=world.resources.get(id,{})
				resource_render_candidates+=1
				if not r.is_empty() and area.has_point(world.pos(r.cell)):local_static_rows.append(r)
	else:local_static_reuses+=1
	var mobile:Array=[]
	if area.has_area():
		for kind in ["leaf","water"]:
			for id in world.resource_kind_index.get(kind,[]):
				var r:Dictionary=world.resources.get(id,{})
				resource_render_candidates+=1
				if not r.is_empty() and area.has_point(world.pos(r.cell)):mobile.append(r)
	var same:=mobile.size()==local_mobile_rows.size()
	if same:
		for i in range(mobile.size()):
			if not is_same(mobile[i],local_mobile_rows[i]):same=false;break
	if rebuilt or not same:
		local_mobile_rows=mobile;local_resources=local_static_rows+mobile
	local_resource_minute=world.minute
	return local_resources

func prune_far_resources()->void:
	var area:=visual_region().grow(2)
	var ids:Array
	if full_region_render() and coalesced_region_pose_enabled:
		var stamp:Array=resource_membership_stamp()
		if stamp==full_region_prune_stamp:ids=resource_local.keys()
		else:
			var prior:Array=full_region_prune_stamp
			var delta:Variant=resource_topology_delta(prior,stamp) if delta_resource_prune_enabled else null
			if delta is Dictionary:
				delta.merge(resource_local,true)
				for id in world.resource_kind_index.get("leaf",[]):delta[id]=true
				ids=delta.keys();delta_resource_prune_visits+=ids.size()
			else:ids=plants.keys()
			full_region_prune_stamp=stamp
	else:ids=plants.keys()
	full_region_prune_visits+=ids.size()
	for id in ids:
		if not plants.has(id):continue
		if world.resources.has(id) and render_region.has_point(world.pos(world.resources[id].cell)):
			if area.has_point(world.pos(world.resources[id].cell)) or (full_region_render() and world.resources[id].kind!="leaf"):continue
		var node:Node2D=plants[id].get_parent()
		node.queue_free(); plants.erase(id); tree_geometry.erase(id); tree_fade_ids.erase(id);resource_reactions.erase(id);resource_admitted.erase(id);resource_local.erase(id)
		scope_plant_count=-1;scope_cpu_stamp.clear();resource_visual_inputs.erase(id);resource_gpu_dirty[id]=true
	for k in soil_views.keys():
		var point:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if visual_region().has_point(point): continue
		soil_views[k].queue_free(); soil_views.erase(k)

func refresh_sections(finalize:bool=true)->bool:
	var profile:=view_profile_stamp()
	# A fresh full-region direct stream writes the exact live water
	# specification along with dry terrain. The following topology pass
	# still owns waterfall and special-water tracking, not a second fill.
	var prefilled:bool=full_region_render() and loaded_sections.is_empty() and world.get_meta("exact_water_prefilled",true)
	if not stream_sections(): return false
	profile=view_profile_stage("section_stream",profile)
	begin_refuge_render()
	prune_far_resources();profile=view_profile_stage("section_prune",profile)
	make_resources();profile=view_profile_stage("section_make",profile)
	make_cave_entrances(); sync_soil();profile=view_profile_stage("section_soil",profile)
	if not full_region_render() or rendered_water_minute!=world.minute or rendered_water_height_revision!=rendered_height_revision:sync_water_state(prefilled)
	profile=view_profile_stage("section_water",profile)
	sync_nests()
	MeatView.sync(world,actor_layer,meat_views,animator,"",visual_region())
	pose_decor_receipt=decor_pose_stamp()
	end_refuge_render()
	if finalize and orbit_active():sync_orbit_mesh();orbit_depth_all()
	return true

func reorient_view()->void:
	# Rotate only loaded presentation cells. Existing entity nodes and the
	# authoritative terrain, ecology, movement and inventories are retained.
	var layer:TileMapLayer=get_node_or_null("Terrain")
	if layer==null:return
	if orbit_active() and streaming():render_region=Rect2i(0,0,world.map_width,world.map_height)
	if is_instance_valid(orbit_mesh):orbit_mesh.clear_chunks()
	layer.clear();native_ground_specs.clear();loaded_sections.clear();section_rect=Rect2i();last_visibility_rect=Rect2i();rendered_water_minute=-1;resource_scope_stamp.clear();resource_local={};resource_admitted.clear();scope_plant_count=-1;scope_cpu_stamp.clear();full_region_prune_stamp.clear();resident_resource_stamp.clear();pose_decor_receipt.clear()
	if is_instance_valid(height_faces):height_faces.clear()
	if is_instance_valid(height_waterfall_layer):height_waterfall_layer.clear()
	if is_instance_valid(snow_layer):snow_layer.clear()
	snow_drawn.clear();snow_hour=-1;local_resource_minute=-1
	for i in range(visual_transients.size()-1,-1,-1):
		var fx:=visual_transients[i]
		# Z resonance reprojects both live endpoints every animation step.
		if is_instance_valid(fx) and fx.has_meta("z_resonance"):continue
		if is_instance_valid(fx):fx.queue_free()
		visual_transients.remove_at(i)
	for fx in field_views.values():
		if is_instance_valid(fx):fx.queue_free()
	field_views.clear()
	if not streaming():
		for y in range(render_region.position.y,render_region.end.y):
			for x in range(render_region.position.x,render_region.end.x):write_ground_cell(layer,Vector2i(x,y))
	sync_actors(false);sync_realtime_actors();sync_waterfall_visibility();sync_orbit_mesh();orbit_depth_all()

var plants: Dictionary = {}
var tree_geometry: Dictionary = {}
var tree_fade_ids:Dictionary={}
var idle_canopy_materials:Dictionary={}
func idle_canopy(atlas_factor:float)->ShaderMaterial:
	# All unbent crowns use one immutable material for each atlas layout.
	# The existing canopy shader is copied only for a tree that actually
	# bends on screen, instead of allocating thousands of idle materials.
	var key:int=1 if atlas_factor==1.0 else 4
	if not idle_canopy_materials.has(key):
		var canopy:=ShaderMaterial.new();canopy.shader=Canopy
		canopy.set_shader_parameter("bend",0.0)
		canopy.set_shader_parameter("branch",0.5)
		canopy.set_shader_parameter("atlas_factor",float(key))
		idle_canopy_materials[key]=canopy
	return idle_canopy_materials[key]
func restore_idle_canopy(s:Sprite2D)->void:
	var material:=s.material as ShaderMaterial
	if material==null or material.shader!=Canopy:return
	if absf(float(material.get_shader_parameter("branch"))-0.5)>0.00001:return
	var atlas:float=float(material.get_shader_parameter("atlas_factor"))
	if atlas!=1.0 and atlas!=4.0:return
	if absf(float(material.get_shader_parameter("bend")))>0.000001:return
	s.material=idle_canopy(atlas)
var soil_views:Dictionary={}
var track_views:Dictionary={}
var soil_layer:Node2D
var snow_layer:TileMapLayer
var snow_drawn:Dictionary={}
var snow_hour:int=-1
var snow_rect:=Rect2i()
var sparse_snow_enabled:=true
var snow_candidate_visits:=0
func soil_keys(area:Rect2i)->Array:
	if soil_section_index_enabled and full_region_render() and area.get_area()<render_region.get_area():return indexed_soil_keys(area)
	var keys:Array=[]
	if sparse_soil_render_enabled and world.soil.size()<area.get_area():
		var rows:Array=[]
		for k in world.soil:
			var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
			if area.has_point(p):rows.append([p,k])
		rows.sort_custom(func(a,b):return a[0].y<b[0].y if a[0].y!=b[0].y else a[0].x<b[0].x)
		for row in rows:keys.append(row[1])
	else:
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var k:=world.key(Vector2i(x,y))
				if world.soil.has(k):keys.append(k)
	return keys
func sync_snow(candidates:Variant=null)->void:
	if not is_instance_valid(snow_layer):return
	var area:=terrain_region()
	if full_region_render():candidates=null
	var hour:=int(world.minute/60)
	if hour==snow_hour and area==snow_rect:return
	snow_hour=hour;snow_rect=area
	var mask:Dictionary={}
	var scan:Array
	if sparse_snow_enabled and full_region_render():
		scan=world.presentation_snow_keys()
		# Preserve the reference's canonical y/x ordering and exactly
		# the same area halo, including the native autotile neighbors.
		var rows:Array=[];var halo:=area.grow(1)
		for k in scan:
			var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
			if halo.has_point(p):rows.append([p,k])
		rows.sort_custom(func(a,b):return a[0].y<b[0].y if a[0].y!=b[0].y else a[0].x<b[0].x)
		scan=[]
		for row in rows:scan.append(row[1])
	else:scan=soil_keys(area.grow(1)) if candidates==null else candidates
	snow_candidate_visits+=scan.size()
	for k in scan:
		var amount:int=world.soil.get(k,{}).get("snowpack",0)
		if amount>0 and not world.water_cells.has(k):mask[k]=amount
	var next:Dictionary={}
	for k in mask:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if not area.has_point(p):continue
		var tile:=Vector2i(Terrain.mask_pattern(world,mask,p),0)
		var alt:=1 if int(mask[k])<10 else 2 if int(mask[k])<25 else 0
		alt=projected_tile(snow_layer,tile,alt,p)
		var q:=view_cell(p)
		if direct_terrain_active():
			next[p]=Vector2i(tile.x,alt)
			if snow_drawn.get(p)!=next[p]:orbit_mark(p)
		else:
			next[p]=true
			if snow_layer.get_cell_atlas_coords(q)!=tile or snow_layer.get_cell_alternative_tile(q)!=alt:snow_layer.set_cell(q,0,tile,alt);orbit_mark(p)
	for p in snow_drawn:
		if not next.has(p):
			if not direct_terrain_active():snow_layer.erase_cell(view_cell(p))
			orbit_mark(p)
	snow_drawn=next
var cave_entrances:Dictionary={}
var raid_columns:Dictionary={}
var raid_light_texture:GradientTexture2D
var raid_column_texture:Texture2D
var raid_column_texture_checked:=false
var cave_inspection:Node2D
var cave_inspection_panel:PanelContainer
var cave_hidden_controls:Array[Control]=[]
var nest_views:Dictionary={}
var actor_layer: Node2D
var player: Sprite2D
var camera: Camera2D
var player_cell := Vector2i(16,16)
var facing := 2
const WALK_SECONDS := 0.15
var walk_elapsed := 0.0
var walking := false
var walk_from := Vector2.ZERO
var walk_to := Vector2.ZERO
var walk_cell := Vector2i.ZERO
var animation_time := 0.0
var time_accum := 0.0
var seconds_per_tick := 0.8
var paused := false
var save_enabled := false
var save_path:="user://caterpie_ecology_lab.json"
var simulation_enabled := true
var save_store: RefCounted
var save_queue: RefCounted
var save_blocked := false
var save_status_pending := false
var hud: Label
var detail: Label
var inspector: PanelContainer
var hud_canvas: CanvasLayer
var formal_inspect_open:=false
var selected := ""
const InfluenceOverlay=preload("res://runtime/presentation/ecology_influence_overlay.gd")
var influence_overlay:Node2D
var render_ready := false
var embedded := false
var embedded_speed:=1.0
var embedded_actual_speed:=0.0
var embedded_clock_debt:=0.0
var render_region:=Rect2i(0,0,Model.WIDTH,Model.HEIGHT)
var region_name:="常磐林缘"

func image_file(id:String) -> Image:
	var im:=Image.new()
	if im.load(ProjectSettings.globalize_path(DATA+id+".png"))!=OK: return null
	return im

func texture(id:String) -> Texture2D:
	if not texture_cache.has(id):
		# Optional original track art is absent for some species. Keep the
		# ecological trace and fieldwork entry; avoid repeated disk errors.
		if not FileAccess.file_exists(DATA+id+".png"):
			texture_cache[id]=null
			return null
		var im:=image_file(id)
		if im==null:
			texture_cache[id]=null
			return null
		texture_cache[id]=ImageTexture.create_from_image(im)
		# This cache loads original art once and never writes its pixels.
		texture_cache[id].set_meta("immutable_native_art",true)
	return texture_cache[id]

func feet(p:Vector2i) -> Vector2: return Model.Entities.Heightfield.project_cell(world,p)

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	# This scene is only a presentation of the formal owner or a transient
	# in-memory fixture. It must never load or create a second journal.
	save_enabled=false
	if world.kanto_test_profile and not embedded: render_region=Rect2i(0,0,world.map_width,world.map_height)
	if orbit_active() and streaming():render_region=Rect2i(0,0,world.map_width,world.map_height)
	if save_enabled:
		save_store=Save.new(save_path)
		for entry in save_store.candidates():
			var s:Dictionary=entry.state
			if world.restore(s.get("ecology")):
				if s.get("player") is Array and s.player.size()==2 and world.walkable(world.pos(s.player)): player_cell=world.pos(s.player)
				save_store.adopt(entry); break
		if not world.initialized and save_store.has_history(): save_blocked=true
		if not save_blocked: save_queue=SaveQueue.new(save_store)
	if not world.initialized: world.setup()
	if world.initialized and world.environment_enabled: Model.Entities.Next.install(world)
	rendered_hit_serial=int(world.totals.get("hit_serial",0))
	rendered_battle_serial=int(world.totals.get("battle_serial",0))
	rendered_leaf_serial=int(world.totals.get("leaf_transfer_serial",0))
	rendered_presentation_serial=int(world.totals.get("presentation_serial",0))
	if not world.events.is_empty(): vfx_event_cursor=world.events.back()
	make_ground()
	actor_layer=Node2D.new(); actor_layer.y_sort_enabled=true; add_child(actor_layer)
	building_floor_layer=Node2D.new();building_floor_layer.name="BuiltFloors";add_child(building_floor_layer);move_child(building_floor_layer,actor_layer.get_index())
	# Static donors outside the local presentation scope remain resident,
	# but a single hidden subtree excludes them from the sorted draw layer.
	resource_storage=Node2D.new();resource_storage.name="ResidentResourceStorage";add_child(resource_storage);resource_storage.hide()
	make_resources()
	make_cave_entrances()
	player=Sprite2D.new(); player.texture=texture("player"); player.hframes=4; player.vframes=4; player.offset=Vector2(0,-player.texture.get_height()/8.0); player.position=feet(player_cell); actor_layer.add_child(player)
	camera=Camera2D.new(); camera.limit_left=0; camera.limit_top=0; camera.limit_right=world.map_width*TILE; camera.limit_bottom=world.map_height*TILE; camera.zoom=Vector2.ONE; player.add_child(camera); camera.enabled=true; camera.make_current()
	make_hud()
	if embedded:
		player.hide(); camera.enabled=false
		set_process(false); set_process_unhandled_key_input(false)
		hud_canvas.layer=2
	if full_region_render():sync_water_state(world.get_meta("exact_water_prefilled",true) and native_ground_specs.size()==render_region.get_area())
	sync_actors(false); render_ready=true
	if full_region_render():update_resource_scope(true)
	commit()

var region_terrain_art_cache:Dictionary={}
func region_terrain_art(geography:bool,biome:String,environment:bool,landforms:bool)->Dictionary:
	# Static preview alternatives have no per-cell texture-origin offsets.
	# Reuse them across strips, but never share mutable active-map tiles.
	var palette:=Terrain.palette_name(biome)
	var key:=[geography,palette,environment,landforms]
	if not region_terrain_art_cache.has(key):region_terrain_art_cache[key]=terrain_art(geography,palette,environment,landforms)
	return region_terrain_art_cache[key]
func terrain_art(geography:bool,biome:String,environment:bool,landforms:bool)->Dictionary:
	var terrain:=image_file("terrain")
	var water:=image_file("water")
	var grass:=terrain.get_region(Rect2i(32,0,32,32)) # native tile ID 385
	var grass2:=terrain.get_region(Rect2i(64,0,32,32)) # native tile ID 386
	var common_ground:=terrain.get_region(Rect2i(32,0,64,32))
	if environment:
		var unified:=image_file("env3_ground")
		if unified!=null:
			grass=unified.get_region(Rect2i(0,0,32,32))
			grass2=unified.get_region(Rect2i(32,0,32,32))
			common_ground=unified.get_region(Rect2i(0,0,64,32))
		var muted_water:=image_file("env4_water")
		if muted_water!=null: water=muted_water
		if geography:
			var palette:String={"rainforest":"rainforest","grassland":"grassland","savanna":"grassland","desert":"desert","wetland":"wetland","snow":"snow","tundra":"snow","taiga":"rainforest","volcanic":"volcanic"}.get(biome,"")
			if palette!="":
				var native_ground:=image_file("geo_ground_"+palette)
				if native_ground!=null:
					grass=native_ground.get_region(Rect2i(0,0,32,32))
					grass2=native_ground.get_region(Rect2i(32,0,32,32))
	# Keep the source tiles and select quarters from actual water neighbours.
	var spec:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://native_input/27501.json"))
	var patterns:Array=spec.patterns
	var ts:=Terrain.atlas(grass,grass2,water,patterns)
	if environment:
		# The same native palette source IDs are installed in active terrain
		# and the read-only adjacent region strips. No painted transition art.
		for i in range(Terrain.PALETTES.size()):
			var palette:String=Terrain.PALETTES[i]
			var native_ground:Image=common_ground if palette=="forest" else image_file("geo_ground_"+palette)
			if native_ground==null:native_ground=common_ground
			var source:=TileSetAtlasSource.new();source.texture=texture("geo_ground_"+palette) if palette!="forest" else texture("env3_ground")
			if source.texture==null:source.texture=ImageTexture.create_from_image(native_ground)
			source.texture_region_size=Vector2i(32,32)
			ts.add_source(source,Terrain.PALETTE_SOURCE+i);source.create_tile(Vector2i.ZERO);source.create_tile(Vector2i(1,0))
	if geography:
		var road:=TileSetAtlasSource.new()
		road.texture=Model.Entities.Buildings.texture("road")
		if road.texture!=null:
			road.texture_region_size=Vector2i(32,32);ts.add_source(road,Terrain.ROAD_SOURCE);road.create_tile(Vector2i.ZERO)
		var beach:=image_file("geo_ground_coast")
		if beach!=null:
			var beach_source:=TileSetAtlasSource.new()
			beach_source.texture=texture("geo_ground_coast")
			beach_source.texture_region_size=Vector2i(32,32)
			ts.add_source(beach_source,2)
			beach_source.create_tile(Vector2i.ZERO);beach_source.create_tile(Vector2i(1,0))
	if landforms:
		# Existing cave donor atlas: a native mineral ground tile, not
		# grass painted brown and not an independent rock entity.
		var stone:=image_file("height_top_rock")
		if stone!=null:
			var rock_source:=TileSetAtlasSource.new()
			rock_source.texture=texture("height_top_rock")
			rock_source.texture_region_size=Vector2i(32,32)
			ts.add_source(rock_source,1)
			for i in range(stone.get_width()/32):rock_source.create_tile(Vector2i(i,0))
	return {"tileset":ts,"grass":grass,"grass2":grass2,"patterns":patterns}
func make_ground() -> void:
	var art:=terrain_art(world.totals.get("world_geography_v3",false),world.get_meta("regional_climate",{}).get("biome","forest"),world.environment_enabled,world.totals.get("natural_landforms_v2",false))
	var patterns:Array=art.patterns
	var layer:=TileMapLayer.new(); layer.name="Terrain"; layer.tile_set=art.tileset; add_child(layer)
	if Model.Entities.Heightfield.enabled(world):
		height_faces=make_height_faces(art.grass,art.grass2)
		layer.y_sort_enabled=true
		height_waterfall_layer=height_overlay("TerrainWaterfalls","height_waterfall",true)
	if streaming():
		stream_sections()
	else:
		for y in range(render_region.position.y,render_region.end.y):
			for x in range(render_region.position.x,render_region.end.x): write_ground_cell(layer,Vector2i(x,y))
	if world.environment_enabled:
		var snow_path:="res://runtime/ecology/data/weather/snow_ground.png"
		var snow_image:Image=null
		if ResourceLoader.exists(snow_path,"Texture2D"):snow_image=load(snow_path).get_image()
		else:snow_image=Image.load_from_file(snow_path)
		if snow_image!=null and not snow_image.is_empty():
			snow_layer=TileMapLayer.new();snow_layer.name="SnowSurface";snow_layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
			snow_layer.tile_set=Terrain.snow_atlas(snow_image,patterns);add_child(snow_layer)
		soil_layer=Node2D.new(); soil_layer.name="SoilSurface"; add_child(soil_layer)
		sync_soil()

func height_overlay(layer_name:String,asset:String,animated:bool)->TileMapLayer:
	var art:=texture(asset)
	if art==null:return null
	var layer:=TileMapLayer.new();layer.name=layer_name;layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var ts:=TileSet.new();ts.tile_size=Vector2i(32,32)
	var src:=TileSetAtlasSource.new();src.texture=art
	src.texture_region_size=Vector2i(32,32 if animated else 16)
	ts.add_source(src,0);src.create_tile(Vector2i.ZERO)
	if animated:
		src.set_tile_animation_columns(Vector2i.ZERO,4)
		src.set_tile_animation_frames_count(Vector2i.ZERO,4)
		for frame in range(4):src.set_tile_animation_frame_duration(Vector2i.ZERO,frame,0.12)
	for i in range(1,5):
		src.create_alternative_tile(Vector2i.ZERO,i)
		var data:=src.get_tile_data(Vector2i.ZERO,i)
		var d:Vector2i=[Vector2i.DOWN,Vector2i.UP,Vector2i.RIGHT,Vector2i.LEFT][i-1]
		data.transpose=d.x!=0
		data.flip_v=d.y<0
		data.flip_h=d.x<0
		if not animated:data.texture_origin=d*8
	layer.tile_set=ts;add_child(layer);return layer
func height_alternative(d:Vector2i)->int:
	return 1 if d==Vector2i.DOWN else 2 if d==Vector2i.UP else 3 if d==Vector2i.RIGHT else 4
func waterfall_face(p:Vector2i,d:Vector2i)->Vector2i:
	var H=Model.Entities.Heightfield
	var drop:int=H.display_height(world,p)-H.display_height(world,p+d)
	d=H.view_direction(world,d)
	if d==Vector2i.UP:return Vector2i(0,projected_tile(height_waterfall_layer,Vector2i.ZERO,height_alternative(d),p))
	if drop<=0:return Vector2i(0,projected_tile(height_waterfall_layer,Vector2i.ZERO,1,p))
	var ts:=height_waterfall_layer.tile_set
	if not ts.has_source(drop):
		var donor:=texture("height_waterfall").get_image()
		donor.convert(Image.FORMAT_RGBA8)
		var strip:=Image.create(128,drop,false,Image.FORMAT_RGBA8)
		for frame in range(4):
			for y in range(0,drop,32):
				strip.blit_rect(donor,Rect2i(frame*32,0,32,mini(32,drop-y)),Vector2i(frame*32,y))
		var src:=TileSetAtlasSource.new();src.texture=ImageTexture.create_from_image(strip);src.texture_region_size=Vector2i(32,drop)
		ts.add_source(src,drop);src.create_tile(Vector2i.ZERO)
		src.set_tile_animation_columns(Vector2i.ZERO,4);src.set_tile_animation_frames_count(Vector2i.ZERO,4)
		for frame in range(4):src.set_tile_animation_frame_duration(Vector2i.ZERO,frame,0.12)
	var src:=ts.get_source(drop) as TileSetAtlasSource
	var alt:=1+int(H.height(world,p)/8)+16*height_alternative(d)
	if not src.has_alternative_tile(Vector2i.ZERO,alt):
		src.create_alternative_tile(Vector2i.ZERO,alt)
		src.get_tile_data(Vector2i.ZERO,alt).texture_origin=Vector2i(-16*d.x,H.display_height(world,p)-16*d.y-int(drop/2))
	return Vector2i(drop,alt)
func projected_tile(layer:TileMapLayer,tile:Vector2i,base:int,p:Vector2i,source:int=0)->int:
	# Continuous terrain geometry already carries elevation per vertex.
	# Do not allocate thousands of unused height-offset TileSet alternatives.
	if orbit_active():return base
	var h:int=Model.Entities.Heightfield.height(world,p)
	if h==0:return base
	var atlas:=layer.tile_set.get_source(source) as TileSetAtlasSource
	var alt:=64+base*16+int(h/8)
	if not atlas.has_alternative_tile(tile,alt):
		atlas.create_alternative_tile(tile,alt)
		var original:=atlas.get_tile_data(tile,base);var data:=atlas.get_tile_data(tile,alt)
		data.modulate=original.modulate;data.flip_h=original.flip_h;data.flip_v=original.flip_v;data.transpose=original.transpose
		# Godot TileMapLayer subtracts texture_origin from the destination.
		# Positive origin moves the artwork UP, matching project_cell.
		data.texture_origin=original.texture_origin+Vector2i(0,Model.Entities.Heightfield.display_height(world,p))
	return alt
func rock_face_texture(art:Texture2D,pixels:int)->Texture2D:
	if rock_face_textures.has(pixels):return rock_face_textures[pixels]
	var donor:=art.get_image()
	donor.convert(Image.FORMAT_RGBA8)
	var face:=Image.create(donor.get_width(),pixels,false,Image.FORMAT_RGBA8)
	for x in range(0,donor.get_width(),32):
		for y in range(0,pixels,32):
			# Preserve the original pixel tiles; alternate native rock courses.
			var variant:=posmod(x/32+y/32,donor.get_width()/32)*32
			face.blit_rect(donor,Rect2i(variant,0,32,mini(32,pixels-y)),Vector2i(x,y))
	var tex:=ImageTexture.create_from_image(face)
	rock_face_textures[pixels]=tex
	return tex
func make_height_faces(ground:Image,ground2:Image)->TileMapLayer:
	var art:=texture("height_face_rock")
	if art==null:return null
	var layer:=TileMapLayer.new();layer.name="HeightFaces";layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var ts:=TileSet.new();ts.tile_size=Vector2i(32,32)
	# Rock atlas sources are created only when a visible drop needs them.
	# Shallow terraces use the actual biome's two ground tiles, not a
	# temperate grass strip pasted across volcanic or snowy terrain.
	var face:=Image.create(64,8,false,Image.FORMAT_RGBA8)
	face.blit_rect(ground,Rect2i(0,24,32,8),Vector2i.ZERO)
	face.blit_rect(ground2,Rect2i(0,24,32,8),Vector2i(32,0))
	var src:=TileSetAtlasSource.new();src.texture=ImageTexture.create_from_image(face);src.texture_region_size=Vector2i(32,8)
	ts.add_source(src,1008);src.create_tile(Vector2i.ZERO);src.create_tile(Vector2i(1,0))
	layer.tile_set=ts;add_child(layer);return layer
func write_height_face(p:Vector2i)->void:
	if orbit_active() or not is_instance_valid(height_faces):return
	var H=Model.Entities.Heightfield
	var front:Vector2i=H.tile_direction(world,Vector2i.DOWN)
	var right:Vector2i=H.tile_direction(world,Vector2i.RIGHT)
	var drop:int=H.height(world,p)-H.height(world,p+front)
	if drop<=0:
		height_faces.erase_cell(view_cell(p));return
	var h:int=Model.Entities.Heightfield.height(world,p)
	var top:int=Model.Entities.Heightfield.display_height(world,p)
	var pixels:int=top-Model.Entities.Heightfield.display_height(world,p+front)
	if pixels<=0:height_faces.erase_cell(view_cell(p));return
	var source:=1008 if pixels==8 and not Model.Entities.Heightfield.rocky(world,p) and height_faces.tile_set.has_source(1008) else pixels
	if not height_faces.tile_set.has_source(source):
		var tex:=rock_face_texture(texture("height_face_rock"),pixels)
		var src:=TileSetAtlasSource.new();src.texture=tex;src.texture_region_size=Vector2i(32,pixels)
		height_faces.tile_set.add_source(src,source)
		for i in range(tex.get_width()/32):src.create_tile(Vector2i(i,0))
	var atlas:=height_faces.tile_set.get_source(source) as TileSetAtlasSource
	var tile:=Vector2i(posmod(hash(p),atlas.texture.get_width()/32),0)
	var side:=clampi(roundi(float(H.height(world,p+right)-H.height(world,p-right))/16.0),-2,2)
	var alt:=1+int(h/8)+11*(side+2)
	if not atlas.has_alternative_tile(tile,alt):
		atlas.create_alternative_tile(tile,alt)
		var data:=atlas.get_tile_data(tile,alt)
		data.texture_origin=Vector2i(0,top-16-int(pixels/2))
		var tone:=1.0+float(side)*0.055
		data.modulate=(Color(0.82,0.82,0.78) if source==1008 else Color(0.70,0.66,0.63))*Color(tone,tone,tone)
	height_faces.set_cell(view_cell(p),source,tile,alt)
func write_ground_cell(layer:TileMapLayer,p:Vector2i,base:PackedByteArray=PackedByteArray(),edits:Dictionary={})->void:
	var spec:=Terrain.ground_spec(world,p,layer.tile_set.has_source(1),layer.tile_set.has_source(2),true,base,edits);Terrain.apply_material(layer.tile_set,spec)
	var source:int=spec[0];var tile:int=spec[1];var alt:int=spec[2]
	if direct_terrain_active():
		native_ground_specs[p]=Vector4i(source,tile,alt,spec[3])
	else:
		layer.set_cell(view_cell(p),source,Vector2i(tile,0),projected_tile(layer,Vector2i(tile,0),alt,p,source))
		write_height_face(p)
	orbit_mark(p)
	terrain_cells_written+=1

var water_prefilled_skips:=0
func sync_water_state(prefilled:bool=false)->void:
	var layer:TileMapLayer=get_node_or_null("Terrain")
	if layer==null: return
	var old_falls:=waterfall_candidates.duplicate()
	waterfall_candidates.clear()
	waterfall_specs.clear()
	var area:=terrain_region()
	var whole:=full_region_render()
	var keys:Array=[]
	var sparse:=whole or sparse_water_render_enabled
	if sparse:keys=water_refresh_keys(layer,area)
	elif streaming() and area.get_area()<world.water_cells.size():
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var k:=world.key(Vector2i(x,y))
				if world.water_cells.has(k):keys.append(k)
	else:keys=world.water_cells.keys()
	if not sparse:water_render_scope=Rect2i()
	rendered_water_minute=world.minute;rendered_water_height_revision=rendered_height_revision
	water_render_cell_visits+=keys.size()
	if prefilled:
		water_prefilled_skips+=keys.size()
		keys=[]
	for k in keys:
		if not world.water_cells.has(k):continue
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if not area.has_point(p):continue
		var spec:=Terrain.water_spec(world,p)
		Terrain.apply_material(layer.tile_set,spec)
		var tile:=Vector2i(spec[1],0)
		var alt:=projected_tile(layer,tile,spec[2],p)
		var q:=view_cell(p)
		if direct_terrain_active():
			var next:=Vector4i(0,tile.x,alt,spec[3])
			if native_ground_specs.get(p,Vector4i(-1,0,0,0))!=next:native_ground_specs[p]=next;orbit_mark(p)
		elif layer.get_cell_alternative_tile(q)!=alt or layer.get_cell_atlas_coords(q)!=tile:layer.set_cell(q,0,tile,alt);orbit_mark(p)
		if not sparse and is_instance_valid(height_waterfall_layer):
			var direction:=Terrain.fall_direction(world,p)
			if direction!=Vector2i.ZERO:waterfall_candidates[p]=direction
	if sparse and is_instance_valid(height_waterfall_layer):
		for p in water_render_fall_sites:
			water_render_fall_visits+=1
			var direction:=Terrain.fall_direction(world,p)
			if direction!=Vector2i.ZERO:waterfall_candidates[p]=direction
	if orbit_active():
		for p in old_falls:
			if old_falls[p]!=waterfall_candidates.get(p,Vector2i.ZERO):orbit_mark(p)
		for p in waterfall_candidates:
			if waterfall_candidates[p]!=old_falls.get(p,Vector2i.ZERO):orbit_mark(p)
	sync_waterfall_visibility()

func sync_waterfall_visibility()->void:
	if not is_instance_valid(height_waterfall_layer):return
	# OrbitTerrain already owns the physical animated cliff surfaces.
	# The hidden flat-view waterfall must not allocate a second atlas.
	if orbit_active():
		if not height_waterfall_layer.get_used_cells().is_empty():height_waterfall_layer.clear()
		return
	if waterfall_candidates.is_empty() and height_waterfall_layer.get_used_cells().is_empty():return
	var active_rect:=camera_cells()
	var visible:Dictionary={}
	for p:Vector2i in waterfall_candidates:
		if not active_rect.has_point(p) or not effect_visible(feet(p)-Vector2(0,16),32.0):continue
		var q:=view_cell(p)
		visible[q]=true
		if not waterfall_specs.has(p):waterfall_specs[p]=waterfall_face(p,waterfall_candidates[p])
		var spec:Vector2i=waterfall_specs[p]
		if height_waterfall_layer.get_cell_source_id(q)!=spec.x or height_waterfall_layer.get_cell_alternative_tile(q)!=spec.y:
			height_waterfall_layer.set_cell(q,spec.x,Vector2i.ZERO,spec.y)
	for p in height_waterfall_layer.get_used_cells():
		if not visible.has(p):height_waterfall_layer.erase_cell(p)

func sync_soil()->void:
	if not is_instance_valid(soil_layer): return
	var area:=visual_region()
	var keys:Array=soil_keys(area.grow(1)) if streaming() else world.soil.keys()
	sync_snow(keys if streaming() else null)
	sync_tracks()
	for k in keys:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if not area.has_point(p): continue
		var data:Dictionary=world.soil[k]
		var slime:int=Model.Entities.Next.slime_at(world,p)
		if int(data.disturbed)<=0 and slime<8:
			if soil_views.has(k): soil_views[k].queue_free(); soil_views.erase(k)
			continue
		if not soil_views.has(k):
			var s:=Sprite2D.new(); s.texture=texture("env7_dust"); s.position=feet(p)-Vector2(0,16); soil_layer.add_child(s); soil_views[k]=s
		soil_views[k].position=feet(p)-Vector2(0,16)
		soil_views[k].texture=texture("env17_mud" if slime>=8 else "env7_dust")
		soil_views[k].modulate=Color(0.55,0.68,0.38,clampf(float(slime)/32.0,0.35,0.9)) if slime>=8 else Color(0.78,0.74,0.65,clampf(float(data.disturbed)/40.0,0.25,1.0))

func sync_tracks()->void:
	var seen:Dictionary={}
	for r in visible_resources():
		var tr:Dictionary=r.get("environment",{}).get("track",{})
		if tr.is_empty() or not visual_region().has_point(world.pos(r.cell)): continue
		var age:int=world.minute-int(tr.minute); var life:int=Model.Entities.Thermal.track_lifetime(r)
		if age>=life: continue
		var tex:=texture(Model.Entities.Thermal.track_asset(tr.species))
		if tex==null: continue
		seen[r.id]=true
		if not track_views.has(r.id):
			var marker:=Sprite2D.new(); marker.name="Footprint"; marker.z_index=1
			actor_layer.add_child(marker) if is_instance_valid(actor_layer) else soil_layer.add_child(marker)
			track_views[r.id]=marker
		var marker:Sprite2D=track_views[r.id]
		marker.texture=tex; marker.position=feet(world.pos(r.cell))-Vector2(0,16)
		marker.scale=Vector2.ONE*0.8
		marker.rotation={2:0.0,4:PI/2,6:-PI/2,8:PI}.get(int(tr.direction),0.0)
		marker.modulate=Color(0.56,0.16,0.12,0.78*(1.0-float(age)/life)) if tr.get("blood",false) else Color(0.42,0.30,0.18,0.68*(1.0-float(age)/life))
	for id in track_views.keys():
		if not seen.has(id): track_views[id].queue_free(); track_views.erase(id)

# A render transaction never advances ecology. Build the refuge owner
# projection once, retaining the same first concealed actor and rule.
var refuge_render_depth:=0
var refuge_render_owners:Dictionary={}
var roof_render_context:Dictionary={}
func begin_refuge_render()->void:
	if refuge_render_depth==0:
		refuge_render_owners.clear()
		roof_render_context.clear()
		for a in world.animals.values():
			var id:String=a.get("defense",{}).get("refuge","")
			if id!="" and not refuge_render_owners.has(id) and world.Defense.concealed(world,a):
				refuge_render_owners[id]=a.uid
	refuge_render_depth+=1
func end_refuge_render()->void:
	refuge_render_depth-=1
	if refuge_render_depth==0:refuge_render_owners.clear();roof_render_context.clear()
func render_refuge_occupant(id:String)->String:
	return str(refuge_render_owners.get(id,"")) if refuge_render_depth>0 else world.Defense.occupant(world,id)
var building_floor_layer:Node2D
var presentation_topology_enabled:=true
func resource_membership_stamp()->Array:
	# The authoritative topology revision changes on resource addition,
	# movement/removal/rebuild. Count catches direct removals as well.
	return [presentation_owner_id(),world.resources.size(),world.presentation_topology_revision if presentation_topology_enabled and world.expanded_formal_kanto else world.native_ground_static_epoch]
# All presentation consumers use the same authoritative topology journal.
func resource_topology_delta(prior:Array,stamp:Array)->Variant:
	if not presentation_topology_enabled or not world.expanded_formal_kanto or prior.size()!=3 or prior[0]!=stamp[0]:return null
	var delta:Variant=world.presentation_changes_since(int(prior[2]))
	if delta is Dictionary and delta.is_empty() and prior[1]!=stamp[1]:return null
	return delta
var delta_resource_make_enabled:=true
var lazy_cpu_donors_enabled:=true
var direct_parked_donors_enabled:=true
var direct_parked_donor_count:=0
var resource_make_full_scans:=0
var resource_make_delta_visits:=0
var resource_make_candidates:=0
var resource_make_reuse_enabled:=true
var resource_make_reuses:=0
var resource_make_source:Array=[]
var resource_make_key:Array=[]
func make_resources() -> void:
	begin_refuge_render()
	var stamp:=resource_membership_stamp()
	var whole:=full_region_render() and resident_resource_stamp!=stamp
	var local_area:=visual_region().grow(2)
	var candidates:Array=visible_resources()
	var local_source:Array=candidates
	var make_key:Array=[stamp,local_area,plants.size(),lazy_cpu_donors_enabled]
	if resource_make_reuse_enabled and full_region_render() and not whole and is_same(local_source,resource_make_source) and make_key==resource_make_key:
		resource_make_reuses+=1;end_refuge_render();return
	if whole:
		var delta:Variant=resource_topology_delta(resident_resource_stamp,stamp) if delta_resource_make_enabled else null
		if delta is Dictionary:
			# Only new or changed topology IDs can need a region-owned
			# donor. The local set also admits CPU-only trees/buildings.
			var changed:Array=[]
			for id in delta:
				if world.resources.has(id):changed.append(world.resources[id])
			resource_make_delta_visits+=changed.size()
			candidates=changed+candidates
		else:
			candidates=world.resources.values();resource_make_full_scans+=1
		resident_resource_stamp=stamp
	resource_make_candidates+=candidates.size()
	for r in candidates:
		if r.kind=="water" or plants.has(r.id) or not render_region.has_point(world.pos(r.cell)): continue
		# Trees now use the same static world-owned resident rows as other
		# opaque vegetation. Only dynamic actors, leaves and structures need
		# on-demand CPU donor creation; no second tree presentation renderer.
		var local_only:bool=r.kind=="leaf" or (lazy_cpu_donors_enabled and r.kind=="structure")
		if (not whole or local_only) and (streaming() or r.kind!="leaf") and not local_area.has_point(world.pos(r.cell)): continue
		make_resource_donor(r)
	resource_make_source=local_source
	resource_make_key=[stamp,local_area,plants.size(),lazy_cpu_donors_enabled]
	end_refuge_render()

func make_resource_donor(r:Dictionary)->void:
	if plants.has(r.id):return
	var node:=Node2D.new(); node.position=feet(world.pos(r.cell)); node.name=str(r.id).replace(":","_")
	# Region-owned donors start at their actual owner. No add to the
	# sorted live actor tree followed by an immediate reparent.
	var direct_park:bool=direct_parked_donors_enabled and full_region_render() and r.kind!="structure" and is_instance_valid(resource_storage) and resource_storage.global_transform==actor_layer.global_transform
	if direct_park:
		node.hide();resource_storage.add_child(node);direct_parked_donor_count+=1
	else:actor_layer.add_child(node)
	if r.kind=="structure" and Model.Entities.Buildings.layer(Model.Entities.Buildings.type_of(r))==1:
		node.reparent(building_floor_layer)
	var n:=int(str(r.id).get_slice(":",1))
	var s:=Sprite2D.new(); s.texture=texture("mature_tree" if r.kind=="tree" else "grass_shelter" if r.kind=="grass" else "leaf_fx" if r.kind=="leaf" else "flower" if n%2==0 else "flower_alt")
	if r.kind=="flower" and world.environment_enabled:
		s.texture=texture("env3_flower" if n%2==0 else "env3_flower_alt")
	if r.kind=="structure":
		configure_building(r,s,node)
	elif r.kind=="berry" or Model.Entities.Berries.is_plant(r):
		configure_berry(r,s,node)
	elif r.has("environment") and Model.Entities.art(r)!="" and not r.environment.get("legacy_geometry",false):
		configure_entity(r,s,node)
	elif r.kind=="tree":
		# Original PA tree uses a 64x64 frame. Root stays on its single trunk
		# cell; broad canopy is visual coverage, not impassable ground.
		s.hframes=4; s.vframes=4; s.frame_coords=Vector2i(0,0)
		var scale_factor:float=[2.0,2.5,3.0][n%3]
		s.scale=Vector2.ONE*scale_factor; s.position.y=-32*scale_factor
		s.material=idle_canopy(4.0)
		tree_geometry[r.id]={"height":64*scale_factor,"width":64*scale_factor,"scale":scale_factor,"root":node.position}
	elif r.kind=="grass":
		# Real refuge entity; only native foliage pixels, never its baked
		# ground rectangle. Layered over a grounded occupant.
		s.texture=texture("tall_grass_refuge"); s.position.y=-32; node.z_index=1
	elif r.kind=="shrub":
		s.texture=texture("shrub_refuge"); s.position.y=-23; node.z_index=1
	elif r.kind=="dust":
		s.texture=texture("env7_dust" if world.environment_enabled else "bird_dust_ground"); s.position.y=-16; node.z_index=0
	elif r.kind=="seed":
		s.texture=texture("seed_food"); s.position.y=-5; s.scale=Vector2.ONE*(14.0/maxf(s.texture.get_width(),s.texture.get_height())); s.visible=r.stock>0
	elif r.kind=="leaf":
		# A single authentic leaf from the original 192px animation atlas.
		s.texture=animator.particle_texture("leaf"); s.position.y=-5
		s.scale=Vector2.ONE*(16.0/maxf(1.0,maxf(s.texture.get_width(),s.texture.get_height()))); s.visible=r.stock>0
	else:
		s.region_enabled=true; s.region_rect=Rect2(0,0,32,32); s.position.y=-16
		if r.kind=="flower" and r.has("environment"):
			var f:=Model.Entities.flower_scale(r)
			s.scale=Vector2.ONE*f; s.position.y=-16*f
	node.add_child(s); plants[r.id]=s;resource_gpu_dirty[r.id]=true
	if full_region_render():park_resource(r.id)
	if r.has("environment"):s.set_meta("resource_health",float(r.environment.health))

## Existing art only. Cosmetic copies are local and disappear automatically;
## the resource node is immediately replaced by the authoritative stump/rubble.
func resource_break_feedback(r:Dictionary,s:Sprite2D,before:float)->void:
	var donor:Node2D=s.get_parent()
	if native_resource_scope_managed(r.id,r,s,donor):
		var current:=feet(world.pos(r.cell))
		if effect_visible(to_global(current+s.position),32.0):
			admit_resource(r.id);donor.position=current;donor.show()
			resource_admitted[r.id]=true;resource_gpu_dirty[r.id]=true
	if not s.is_visible_in_tree() or not effect_visible(s.global_position,32.0):return
	var now:float=float(r.building.hp if r.kind=="structure" else r.environment.health)
	var destroyed:bool=before>0 and now<=0
	if not destroyed and r.kind not in ["tree","rock","log","ore","structure"]:return
	var root_fx:=Node2D.new();actor_layer.add_child(root_fx)
	root_fx.global_position=s.get_parent().global_position;root_fx.z_index=6
	var raw:=Vector2(world.pos(r.cell))*32.0;root_fx.set_meta("depth_point",Vector3(raw.x,raw.y,0.0))
	root_fx.set_meta("visual_extent",72.0);visual_transients.append(root_fx)
	var t:=create_tween().bind_node(root_fx).set_parallel(true)
	if destroyed and r.kind=="tree":
		var falling:=s.duplicate() as Sprite2D
		falling.material=null;falling.rotation=0;root_fx.add_child(falling)
		var sign_x:float=-1.0 if root_fx.global_position.x<player.global_position.x else 1.0
		t.tween_property(root_fx,"rotation",sign_x*1.43,0.68).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(falling,"modulate:a",0.0,0.22).set_delay(0.57)
	elif not destroyed:
		resource_reactions[r.id]=0.65
		var original:=s.position
		var shake:=create_tween().bind_node(s)
		s.set_meta("visual_shake",shake)
		shake.tween_property(s,"position",original+Vector2(3,0),0.045)
		shake.tween_property(s,"position",original-Vector2(3,0),0.045)
		shake.tween_property(s,"position",original,0.055)
	var particles:=CPUParticles2D.new()
	particles.emitting=false;particles.one_shot=true;particles.amount=14 if destroyed else 5
	particles.lifetime=0.62 if destroyed else 0.30;particles.explosiveness=1.0
	particles.texture=animator.particle_texture("leaf") if r.kind=="tree" else texture("env9_log") if r.kind=="structure" else texture("env3_rock")
	particles.direction=Vector2(0,-1);particles.spread=80;particles.gravity=Vector2(0,165)
	particles.initial_velocity_min=30;particles.initial_velocity_max=88 if destroyed else 45
	particles.scale_amount_min=0.12;particles.scale_amount_max=0.33
	particles.position=Vector2(0,-12);root_fx.add_child(particles);particles.emitting=true
	t.tween_interval(0.85 if destroyed else 0.42)
	t.chain().tween_callback(root_fx.queue_free)
	root_fx.set_meta("resource_break",r.id if destroyed else "")

func configure_berry(r:Dictionary,s:Sprite2D,node:Node2D)->void:
	var tex:=Model.Entities.Berries.texture(r)
	if tex==null:return
	s.texture=tex;s.hframes=1;s.vframes=1;s.region_enabled=false;s.material=null
	var plant:=Model.Entities.Berries.is_plant(r)
	var height:float=clampf(24.0+24.0*float(r.environment.size),24.0,64.0) if plant else 14.0
	if plant:height*=0.48+0.13*float(Model.Entities.Berries.stage(r))
	s.scale=Vector2.ONE*(height/maxf(1.0,tex.get_height() if plant else maxf(tex.get_width(),tex.get_height())))
	s.position=Vector2(0,-height/2.0 if plant else -5.0)
	s.visible=bool(r.environment.health>0) if plant else int(r.stock)>0
	node.z_index=1 if plant and render_refuge_occupant(r.id)!="" else 0
	s.self_modulate=Color.WHITE

var roof_scope_stamp:Array=[]
var roof_room_index:Dictionary={}
var roof_tower_index:Dictionary={}
var roof_faded:Dictionary={}
var roof_scope_visits:=0
var roof_scope_index_enabled:=true
func roof_scope_candidates(at:Vector2i,under_roof:bool,rooms:Dictionary,previous:String,inside:String)->Array:
	var B=Model.Entities.Buildings
	var ids:Array=world.resource_kind_index.get("structure",[])
	var stamp:Array=[presentation_owner_id(),B.topology_epoch(world),ids.size()]
	if not roof_scope_index_enabled:return ids
	if roof_scope_stamp!=stamp:
		roof_scope_stamp=stamp;roof_room_index.clear();roof_tower_index.clear()
		var all_rooms:Dictionary=B.rooms(world)
		for id in ids:
			var r:Dictionary=world.resources.get(id,{})
			var tower:String=r.get("building",{}).get("tower","")
			if tower!="":
				if not roof_tower_index.has(tower):roof_tower_index[tower]=[]
				roof_tower_index[tower].append(id)
			if B.TYPES.get(B.type_of(r),{}).get("form","")!="roof":continue
			var pos:Vector2i=world.pos(r.cell)
			if all_rooms.has(pos):
				var room:Vector2i=all_rooms[pos]
				if not roof_room_index.has(room):roof_room_index[room]=[]
				roof_room_index[room].append(id)
		return ids
	var candidates:Dictionary=roof_faded.duplicate()
	if previous!=inside:
		for tower in [previous,inside]:
			for id in roof_tower_index.get(tower,[]):candidates[id]=true
	if under_roof:
		if rooms.has(at):
			for id in roof_room_index.get(rooms[at],[]):candidates[id]=true
		else:
			for id in world.indexed_resource_ids("structure",at,3):candidates[id]=true
	return candidates.keys()
func refresh_roof_visibility(at:Vector2i)->void:
	var B=Model.Entities.Buildings
	if world.resource_kind_index.get("structure",[]).is_empty():return
	var towers:Dictionary=world.totals.get("kanto_towers_v1",{})
	var inside:=""
	for mark in towers:
		var r:Array=towers[mark].rect
		if Rect2i(r[0],r[1],r[2],r[3]).grow(-1).has_point(at):inside=mark;break
	var previous:String=get_meta("tower_cutaway","")
	set_meta("tower_cutaway",inside)
	# All real structures already have a canonical kind index. A movement
	# within the city must not re-enumerate every tree and wild resource.
	var under_roof:bool=B.TYPES.get(B.type_of(B.layer_at(world,at,0)),{}).get("form","")=="roof"
	var rooms:Dictionary=B.rooms(world) if under_roof else {}
	var candidates:=roof_scope_candidates(at,under_roof,rooms,previous,inside)
	roof_scope_visits+=candidates.size()
	for id in candidates:
		if not plants.has(id) or not world.resources.has(id):
			roof_faded.erase(id);continue
		var r:Dictionary=world.resources.get(id,{})
		var roof:bool=B.TYPES.get(B.type_of(r),{}).get("form","")=="roof"
		var tower:String=r.get("building",{}).get("tower","")
		var tower_changed:bool=tower!="" and previous!=inside and tower in [previous,inside]
		if not roof and not tower_changed:continue
		var sprite:Sprite2D=plants[id];var node:Node2D=sprite.get_parent()
		if roof:
			var p:Vector2i=world.pos(r.cell)
			var faded:bool=under_roof and (rooms.has(p) and rooms[p]==rooms[at] if rooms.has(at) else not rooms.has(p) and world.distance(at,p)<=3)
			var alpha:float=0.22 if faded else 1.0-float(B.TYPES[B.type_of(r)].get("roof_daylight",0.0))*0.45
			var shade:Node=node.get_node_or_null("RoofDayShade")
			# An unfaded unchanged roof has no changing cutaway or light.
			# Faded roofs still update their live lighting every movement.
			if not faded and not tower_changed and is_equal_approx(sprite.self_modulate.a,alpha) and (shade==null or not shade.visible):continue
			update_roof_light(r,sprite,node,faded)
		project_building_plane(r,sprite,node)
func roof_cutaway(at:Vector2i,p:Vector2i)->bool:
	var B=Model.Entities.Buildings
	var context:Dictionary=roof_render_context if refuge_render_depth>0 and roof_render_context.get("at",Vector2i(-999,-999))==at else {}
	if context.is_empty():
		var under:bool=B.TYPES.get(B.type_of(B.layer_at(world,at,0)),{}).get("form","")=="roof"
		context={"at":at,"under":under,"rooms":B.rooms(world) if under else {}}
		if refuge_render_depth>0:roof_render_context=context
	if not context.under:return false
	var rooms:Dictionary=context.rooms
	if rooms.has(at):return rooms.has(p) and rooms[p]==rooms[at]
	# In an incomplete shelter preserve the original local reveal.
	return not rooms.has(p) and world.distance(at,p)<=3
func pick_building(screen:Vector2,center:Vector2i,radius:int=8,opaque_only:bool=false)->Dictionary:
	if not orbit_active():return {}
	var best:Dictionary={};var rank:=-INF
	for id in world.indexed_resource_ids("structure",center,radius):
		if not plants.has(id) or not world.resources.has(id):continue
		var r:Dictionary=world.resources[id];var sprite:Sprite2D=plants[id];var node:Node2D=sprite.get_parent()
		var resident:bool=is_instance_valid(native_depth_owner) and native_depth_owner.native_structure_owned(id)
		if not resident and not node.is_visible_in_tree():continue
		var group:Node2D=node.get_node_or_null("BuildingVolume");var hit:=false
		if is_instance_valid(group) and group.visible:
			if group.modulate.a<0.5 or (opaque_only and BuildingOrbit.kind(r)=="ground"):continue
			if group.get_meta("direct_faces",false):
				var H=Model.Entities.Heightfield
				var transform:Transform2D=get_global_transform_with_canvas()*Transform2D(0.0,feet(world.pos(r.cell)))*group.transform if resident else group.get_global_transform_with_canvas()
				var local:=transform.affine_inverse()*screen
				for face in group.get_meta("face_rows",[]):
					if face.normal!=Vector2.ZERO and H.plane_project(world,face.normal).y<=0.0001:continue
					var points:=PackedVector2Array()
					for p:Vector3 in face.points:points.append(H.plane_project(world,Vector2(p.x,p.y))-Vector2(0,p.z+H.foot_offset(world)))
					if face.get("ground_fan",false):
						for i in range(1,9):
							if Geometry2D.is_point_in_polygon(local,PackedVector2Array([points[0],points[i],points[i+1]])):hit=true;break
					elif Geometry2D.is_point_in_polygon(local,points):hit=true
					if hit:break
			elif group.get_meta("native_faces",false):BuildingOrbit.project_faces(world,group)
			for poly:Polygon2D in group.get_children():
				if group.get_meta("direct_faces",false):break
				if not poly.visible:continue
				var local:=poly.get_global_transform_with_canvas().affine_inverse()*screen
				if poly.get_meta("ground_fan",false):
					for i in range(1,9):
						if Geometry2D.is_point_in_polygon(local,PackedVector2Array([poly.polygon[0],poly.polygon[i],poly.polygon[i+1]])):hit=true;break
					if hit:break
				elif Geometry2D.is_point_in_polygon(local,poly.polygon):hit=true;break
		elif not opaque_only and sprite.is_visible_in_tree():
			var local:=sprite.get_global_transform_with_canvas().affine_inverse()*screen
			hit=sprite.get_rect().has_point(local) and sprite.is_pixel_opaque(local)
		if not hit:continue
		var projected_y:float=(global_transform*feet(world.pos(r.cell))).y if resident else node.global_position.y
		var score:=float(node.z_index)*100000.0+projected_y
		if score>rank:rank=score;best={"resource":r,"depth":node.z_index,"y":projected_y}
	return best
func update_roof_light(r:Dictionary,s:Sprite2D,node:Node2D,faded:bool)->void:
	if faded:roof_faded[r.id]=true
	else:roof_faded.erase(r.id)
	# The roof artwork remains an ordinary sprite. Only an intersecting,
	# revealed tile gets the small local illumination overlay.
	node.modulate.a=1.0
	s.self_modulate.a=0.22 if faded else 1.0-float(Model.Entities.Buildings.TYPES[Model.Entities.Buildings.type_of(r)].get("roof_daylight",0.0))*0.45
	var shadow:Polygon2D=node.get_node_or_null("RoofDayShade")
	var visible_now:=faded and effect_visible(node.global_position,32.0)
	if not visible_now:
		if shadow!=null:shadow.hide()
		return
	var B=Model.Entities.Buildings
	var alpha:=clampf((world.Climate.light(world)-B.local_light(world,world.pos(r.cell)))*0.85,0.0,0.85)
	if alpha<=0.001:
		if shadow!=null:shadow.hide()
		return
	if shadow==null:
		shadow=Polygon2D.new();shadow.name="RoofDayShade"
		shadow.polygon=PackedVector2Array([Vector2(-16,-32),Vector2(16,-32),Vector2(16,0),Vector2(-16,0)])
		node.add_child(shadow);node.move_child(shadow,0)
	shadow.color=Color(0,0,0,alpha);shadow.show()
func native_volume_pose_ready(node:Node2D)->bool:
	if not is_instance_valid(native_depth_owner) or not native_depth_owner.active or not native_depth_owner.world_billboards_enabled or not native_depth_owner.batch_enabled or not native_depth_owner.shared_pose_enabled:return false
	var group:Node2D=node.get_node_or_null("BuildingVolume")
	return is_instance_valid(group) and group.visible and group.get_meta("direct_faces",false)
func project_building_plane(r:Dictionary,s:Sprite2D,node:Node2D)->void:
	var native:=get_node_or_null("NativeOrbitDepth")
	var native_faces:bool=is_instance_valid(native) and native.active and native.view==self and native.world_billboards_enabled and native.batch_enabled and native.shared_pose_enabled
	var volume:=BuildingOrbit.sync(world,r,s,node,native_faces)
	pose_building_plane(r,s,node,volume)
func pose_building_plane(r:Dictionary,s:Sprite2D,node:Node2D,volume:bool)->void:
	if not orbit_active():return
	var B=Model.Entities.Buildings;var kind:String=B.type_of(r)
	if not volume and B.layer(kind)!=1 and B.TYPES[kind].get("form","")!="roof" and kind!="ECO_BUILD_MAT":return
	if s.texture==null:return
	var H=Model.Entities.Heightfield;var scale_factor:Vector2=B.TYPES[kind].size/s.texture.get_size()
	var at:=Vector2(0,-16-(32 if B.upper(r) else 0))
	if not volume or BuildingOrbit.kind(r)=="ground":s.transform=Transform2D(H.plane_project(world,Vector2.RIGHT)*scale_factor.x,H.plane_project(world,Vector2.DOWN)*scale_factor.y,at)
	var shadow:Polygon2D=node.get_node_or_null("RoofDayShade")
	if shadow!=null:shadow.transform=Transform2D(H.plane_project(world,Vector2.RIGHT),H.plane_project(world,Vector2.DOWN),Vector2(0,-16)+H.plane_project(world,Vector2(0,16)))
func configure_building(r:Dictionary,s:Sprite2D,node:Node2D)->void:
	var B=Model.Entities.Buildings
	var kind:String=B.type_of(r)
	if B.TYPES[kind].get("night_light",false):
		electric_building_views[r.id]=true;s.set_meta("electric_lit",B.visual_lit(world,r))
	else:electric_building_views.erase(r.id)
	var name:String=B.art(r,world.minute)
	if B.TYPES[kind].get("signal_lamp",false) and B.visual_lit(world,r):name="lamp_on"
	if name=="fire_on" and effect_visible(node.global_position,32.0):name=["fire_on","fire_on2","fire_on3"][posmod(int(Time.get_ticks_msec()/180),3)]
	var tex:Texture2D=B.texture(name)
	if tex==null:return
	s.texture=tex;s.hframes=1;s.vframes=1;s.region_enabled=false;s.material=null;s.visible=true
	var dim:Vector2=B.TYPES[kind].size
	if B.TYPES[kind].get("axis_art","")==name:dim=Vector2(dim.y,dim.x)
	s.scale=dim/tex.get_size();s.position=Vector2(0,-dim.y/2)
	if name=="city_fountain":
		var frames:=B.texture("city_fountain_frames")
		if frames!=null:
			s.texture=frames;s.hframes=4;s.frame=0
			s.scale=dim/(frames.get_size()/Vector2(4,1))
			visible_building_flows[r.id]=true
	else:visible_building_flows.erase(r.id)
	s.modulate=Color.WHITE.lerp(Color("a0a0a0"),1.0-float(r.building.hp)/float(B.TYPES[kind].hp))
	s.self_modulate.a=float(B.TYPES[kind].get("visual_alpha",1.0))
	node.z_index=0
	if B.upper(r):
		s.position.y-=32
		node.z_index=2
	if B.TYPES[kind].get("furniture_support",false):
		s.position.y=-32
		node.z_index=1
	if kind=="ECO_BUILD_MAT":
		s.position.y=-dim.y/2-(32 if B.upper(r) else 0)
		node.z_index=1 if B.upper(r) else -1
	if B.TYPES[kind].get("form","")=="roof":
		node.z_index=4
		update_roof_light(r,s,node,roof_cutaway(world.player_obstacle,world.pos(r.cell)))
		s.position.y=-16
	project_building_plane(r,s,node)
	var lamp:PointLight2D=node.get_node_or_null("CampfireLight")
	var anim:AnimatedSprite2D=node.get_node_or_null("CampfireFlame")
	if B.visual_lit(world,r):
		visual_lit_buildings[r.id]=true
		if kind in ["ECO_BUILD_FIRE","ECO_BUILD_SMELTER"] and effect_visible(node.global_position,32.0):
			if anim==null:
				anim=AnimatedSprite2D.new();anim.name="CampfireFlame";anim.sprite_frames=B.animation() if kind=="ECO_BUILD_FIRE" else B.smelter_animation();anim.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
				anim.position=s.position;anim.scale=s.scale;node.add_child(anim)
			anim.show();s.hide()
			if not anim.is_playing():anim.play("default")
		elif anim!=null:anim.stop();anim.hide()
		if not effect_visible(node.global_position,190.0):
			if lamp!=null:lamp.enabled=false
			return
		if lamp==null:
			lamp=PointLight2D.new();lamp.name="CampfireLight";lamp.position=Vector2(0,-32 if kind=="ECO_BUILD_LAMP" else -12);lamp.color=Color("ffc280");lamp.energy=0.95 if kind=="ECO_BUILD_LAMP" else 1.15
			if shared_building_light==null:
				shared_building_light=GradientTexture2D.new();shared_building_light.width=256;shared_building_light.height=256;shared_building_light.fill=GradientTexture2D.FILL_RADIAL;shared_building_light.fill_from=Vector2(0.5,0.5);shared_building_light.fill_to=Vector2(1,0.5)
				var gradient:=Gradient.new();gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)]);shared_building_light.gradient=gradient
			lamp.texture=shared_building_light;lamp.texture_scale=1.45
			if B.TYPES[kind].get("night_light",false):
				var spec:Dictionary=B.TYPES[kind]
				lamp.position=Vector2(0,-float(spec.get("light_height",58.0)));lamp.color=spec.light_color;lamp.energy=float(spec.get("light_energy",0.90));lamp.texture_scale=float(spec.get("light_scale",1.05))
			if B.TYPES[kind].get("signal_lamp",false):lamp.energy=0.42;lamp.texture_scale=0.85
			node.add_child(lamp)
		lamp.enabled=true
	else:
		visual_lit_buildings.erase(r.id)
		if kind=="ECO_BUILD_LAMP" or B.TYPES[kind].get("signal_lamp",false):s.modulate=s.modulate.darkened(0.45)
		if lamp!=null:lamp.enabled=false
		if anim!=null:anim.stop();anim.hide()

func configure_entity(r:Dictionary,s:Sprite2D,node:Node2D)->void:
	var art:String=Model.Entities.art(r)
	if Model.Entities.Next.frozen_puddle(world,r):art="env17_ice"
	if Model.Entities.Next.ice_column(world,r):art="env17_icicle"
	var cooled:bool=r.kind=="lava" and r.stock==0 and int(r.environment.products.stone)>0
	if cooled:art="env3_rock"
	if art=="": return
	var tex:=texture(art)
	if tex==null: return
	s.hframes=1; s.vframes=1; s.region_enabled=false; s.texture=tex
	s.visible=true
	var height:float=32.0; var width:float=32.0
	if r.kind in Model.Entities.Next.KINDS:
		var geom:=Model.Entities.Next.geometry(r)
		width=geom.x; height=geom.y; s.visible=r.stock>0 or r.kind=="hive" or cooled
		if r.kind=="web":width=40.0;height=width*float(tex.get_height())/float(tex.get_width())
		if Model.Entities.Next.ice_column(world,r):width=20.0;height=clampf(float(r.stock)*4.0,16.0,48.0)
		if cooled:width=24.0;height=20.0
		node.z_index=1 if r.kind in Model.Entities.Next.COVER and render_refuge_occupant(r.id)!="" else 0
	elif r.kind in Model.Entities.More.KINDS:
		var geom:=Model.Entities.More.geometry(r)
		width=geom.x; height=geom.y
		if r.kind=="ore":
			height=32.0 if art!="env9_ore" else 40.0
			width=height*float(tex.get_width())/float(tex.get_height())
			if width>32.0:height*=32.0/width;width=32.0
		s.visible=r.stock>0
		# Only a real hiding occupant needs foliage above its body. Otherwise
		# the normal feet-based Y order keeps ground moss below tree crowns.
		node.z_index=1 if r.kind in Model.Entities.More.COVER and render_refuge_occupant(r.id)!="" else 0
	match r.kind:
		"tree":
			height=Model.Entities.height(r) if r.environment.health>0 else 18.0*Model.Entities.tree_size(r)
			width=Model.Entities.width(r) if r.environment.health>0 else 26.0*Model.Entities.tree_size(r)
			if art=="env17_dead_tree":height=48.0*Model.Entities.tree_size(r);width=24.0*Model.Entities.tree_size(r)
			tree_geometry[r.id]={"height":height,"width":width,"scale":height/64.0,"root":node.position}
			if r.environment.health>0:
					if not s.material is ShaderMaterial or s.material.shader!=Canopy or s.material==idle_canopy(4.0):
						s.material=idle_canopy(1.0)
				# A legacy four-frame canopy may already own a ShaderMaterial.
				# Its old UV factor must not survive the safe single-image upgrade.
					if s.material!=idle_canopy(1.0):s.material.set_shader_parameter("atlas_factor",1.0)
			else: s.material=null
		"grass":
			var geom:=Model.Entities.cover_geometry(r)
			width=geom.x; height=geom.y; node.z_index=1
		"shrub":
			var geom:=Model.Entities.cover_geometry(r)
			width=geom.x; height=geom.y; node.z_index=1
		"rock":
			height=22.0*float(r.environment.size); width=height
			if art.begins_with("env4_ridge_"): height=32.0; width=32.0
			if r.environment.health<=0: height*=0.45; width*=0.8
	s.scale=Vector2(width/tex.get_width(),height/tex.get_height())
	s.position=Vector2(0,-height/2.0)
	if r.kind in ["rock","ore"]:
		var region:Rect2i=Model.Entities.Heightfield.view_rect(world,render_region)
		var lo:=Vector2(region.position*TILE)+Vector2(width,height)*0.5
		var hi:=Vector2(region.end*TILE)-Vector2(width,height)*0.5
		var center:=node.position+s.position
		s.position=Vector2(clampf(center.x,lo.x,maxf(lo.x,hi.x)),clampf(center.y,lo.y,maxf(lo.y,hi.y)))-node.position
	s.set_meta("entity_art",art)
	s.set_meta("entity_geometry",Vector2(width,height))
	s.self_modulate=Color(1.0,0.76+0.24*float(r.environment.health)/100.0,0.7+0.3*float(r.environment.health)/100.0)
	if r.kind=="web":s.self_modulate.a=clampf(0.45+0.55*float(r.stock)/maxf(1.0,float(r.capacity)),0.0,1.0)

func refresh_cave_pose()->void:
	# Only south-facing entrances and real raid lights depend on yaw.
	# Actual cave states and nest materials are owned by their event sync.
	var south:bool=Model.Entities.Heightfield.plane_project(world,Vector2.DOWN).y>0.15
	for id in cave_entrances:
		var s:Sprite2D=cave_entrances[id]
		if not is_instance_valid(s):continue
		if s.get_meta("native_world_kind","")=="mountain":s.visible=south
		var column:Sprite2D=raid_columns.get(id)
		if not is_instance_valid(column):continue
		var p:Vector2i=s.get_meta("native_world_cell",Vector2i(-1,-1))
		if not world.inside(p):continue
		column.position=feet(p)-Vector2(0,96)
		var lit:bool=s.visible and bool(s.get_meta("native_portal_open",false)) and VisualScope.intersects(self,to_local(column.global_position),Vector2(52,124))
		if column.visible!=lit:column.visible=lit
		var glow:=s.get_node_or_null("RaidGroundGlow") as PointLight2D
		if glow!=null and glow.enabled!=lit:glow.enabled=lit

func make_cave_entrances()->void:
	var active:Dictionary={}
	if not world.caves_enabled:
		if not cave_entrances.is_empty():native_decor_revision+=1
		for s in cave_entrances.values(): s.queue_free()
		for beam in raid_columns.values(): beam.queue_free()
		cave_entrances.clear();raid_columns.clear(); return
	var area:=visual_region()
	var facing:Vector2=Model.Entities.Heightfield.plane_project(world,Vector2.DOWN)
	for c in world.caves.values():
		if c.kind=="interior":continue
		for i in range(c.portals.size()):
			if c.kind=="hollow" and i==0: continue
			var e:Dictionary=c.portals[i]; var p:Vector2i=world.pos(e.surface); var id:String=c.id+":"+str(i)
			if not area.has_point(p): continue
			active[id]=true
			var s:Sprite2D=cave_entrances.get(id)
			if not is_instance_valid(s):
				s=Sprite2D.new()
				s.texture=texture("env4_mountain_mouth" if c.kind=="mountain" else "env7_burrow") if world.environment_enabled else CaveArt.portal(c.kind)
				if c.kind=="mountain" and world.totals.get("natural_landforms_v2",false):s.texture=CaveArt.portal(c.kind)
				if s.texture==null: s.free(); continue
				if c.kind=="burrow": s.scale=Vector2.ONE*(1.0 if world.environment_enabled else 0.75)
				elif world.environment_enabled: s.scale=Vector2.ONE*(32.0/float(s.texture.get_width()))
				actor_layer.add_child(s); cave_entrances[id]=s;native_decor_revision+=1
				if c.kind=="mountain":
					var marker:=Label.new(); marker.name="PortalLabel"
					marker.scale=Vector2.ONE/s.scale
					marker.position=Vector2(-47.0/s.scale.x,-float(s.texture.get_height())/2.0-19.0/s.scale.y)
					marker.add_theme_font_size_override("font_size",14); marker.add_theme_constant_override("outline_size",4); marker.add_theme_color_override("font_outline_color",Color("29261f")); s.add_child(marker)
					var raid_mode:String=RaidExpeditions.mode(c)
					if raid_mode in ["dynamax","adventure"]:
						if not raid_column_texture_checked:
							raid_column_texture_checked=true
							var source:Image=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/ecology/data/raid_beam.png"))
							if source!=null and not source.is_empty():raid_column_texture=ImageTexture.create_from_image(source)
						# Missing cosmetic art never disables the functional cave mouth.
						# The original XP donor's electric beam is rotated into a column;
						# its native alpha and texture detail remain intact. The beam
						# never affects collision, minutes, or world power reserves.
						var column:=Sprite2D.new();column.name="RaidColumn";column.texture=raid_column_texture
						column.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
						column.rotation=-PI*0.5;column.scale=Vector2(0.35,0.21)
						# The beam rises above the mountain's opaque orbit faces.
						# The cave entrance is suppressed in the native GPU depth pass;
						# this independent viewport-cullable sprite remains on the canvas.
						column.z_as_relative=false;column.z_index=-500
						var mat:=ShaderMaterial.new();mat.shader=RaidColumnShader
						mat.set_shader_parameter("beam_color",Color(1.0,0.13,0.38,0.78) if raid_mode=="dynamax" else Color(0.40,0.75,1.0,0.72))
						column.material=mat;actor_layer.add_child(column);raid_columns[id]=column
						if raid_light_texture==null:
							raid_light_texture=GradientTexture2D.new();raid_light_texture.width=128;raid_light_texture.height=128
							raid_light_texture.fill=GradientTexture2D.FILL_RADIAL;raid_light_texture.fill_from=Vector2(0.5,0.5);raid_light_texture.fill_to=Vector2(1,0.5)
							var grad:=Gradient.new();grad.offsets=PackedFloat32Array([0.0,0.22,1.0]);grad.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0.55),Color(1,1,1,0)])
							raid_light_texture.gradient=grad
						var glow:=PointLight2D.new();glow.name="RaidGroundGlow";glow.texture=raid_light_texture
						glow.position=Vector2(0,float(s.texture.get_height())*0.5)
						glow.scale=Vector2.ONE/s.scale;glow.energy=0.72;glow.shadow_enabled=false
						glow.color=Color(1,0.26,0.48) if raid_mode=="dynamax" else Color(0.4,0.8,1.0)
						s.add_child(glow)
			# Exact physical owner. Canvas still hosts labels, lamps and the
			# original picking donor, but static mouths no longer need a
			# projected camera position to publish native GPU geometry.
			var mouth_offset:=Vector2(0,-float(s.texture.get_height())*s.scale.y/2.0)
			var tint:Color=Color.WHITE if e.open else Color(0.45,0.45,0.45)
			if s.get_meta("native_world_cell",Vector2i(-1,-1))!=p or s.get_meta("native_world_anchor",Vector2.INF)!=mouth_offset or (c.kind=="mountain" and s.modulate!=tint):native_decor_revision+=1
			s.set_meta("native_world_cell",p)
			s.set_meta("native_world_kind",c.kind)
			s.set_meta("native_portal_open",bool(e.open))
			s.set_meta("native_world_anchor",mouth_offset)
			s.set_meta("native_world_target",{"portal":id,"cell":p})
			s.set_meta("depth_target",{"portal":id,"cell":p})
			s.position=feet(p)+mouth_offset
			s.set_meta("orbit_support",Model.Entities.Heightfield.height(world,p))
			if c.kind=="mountain":
				# The physical entrance faces south. Do not paint a front-facing
				# black hole on the reverse side of its supporting mountain.
				s.visible=facing.y>0.15
				s.modulate=tint
			var column:Sprite2D=raid_columns.get(id)
			if column!=null:
				# A beam and its light are disabled when their entire footprint
				# leaves the actual viewport, independent of prefetch sections.
				column.position=feet(p)-Vector2(0,96)
				var lit:bool=s.visible and e.open and VisualScope.intersects(self,to_local(column.global_position),Vector2(52,124))
				column.visible=lit
				var glow:=s.get_node_or_null("RaidGroundGlow") as PointLight2D
				if glow!=null:glow.enabled=lit
			var label:=s.get_node_or_null("PortalLabel") as Label
			if label!=null: label.text=("山洞入口 · E" if embedded else "山洞入口 · Z") if e.open else "山洞封闭"
	for id in cave_entrances.keys():
		if not active.has(id): cave_entrances[id].queue_free(); cave_entrances.erase(id);native_decor_revision+=1
	for id in raid_columns.keys():
		if not active.has(id):raid_columns[id].queue_free();raid_columns.erase(id)

func make_actor(a:Dictionary) -> Node2D:
	var node:Node2D
	if actor_pool.is_empty():
		node=animator.make(a); actor_layer.add_child(node); pool_created+=1
	else:
		node=actor_pool.pop_back();node.process_mode=Node.PROCESS_MODE_INHERIT;animator.reset(node,a); pool_reused+=1
	node.show(); return node

func release_actor(uid:String)->void:
	if not actors.has(uid): return
	var node:Node2D=actors[uid]; actors.erase(uid)
	var old:Variant=node.get_meta("motion") if node.has_meta("motion") else null
	if old is Tween and old.is_running(): old.kill()
	VisualScope.stop_actor(node)
	ConstructView.clear_parts(node)
	node.hide();node.process_mode=Node.PROCESS_MODE_DISABLED
	node.name="pool_%d"%node.get_instance_id()
	if actor_pool.size()<32: actor_pool.append(node)
	else: node.queue_free()

func refresh_actor_visibility()->void:
	visibility_scans+=1
	var visible_area:=camera_pixel_rect()
	for uid in actors.keys():
		if not world.animals.has(uid):release_actor(uid)
	var fresh:Array=[]
	for a in world.animals.values():
		var visible:=world.visible_body(a) and actor_visible(a,visible_area)
		if not visible:release_actor(a.uid)
		elif not actors.has(a.uid):fresh.append(a)
	# Consume the already tested candidates. Do not enumerate the population
	# again merely because one actor crossed the viewport edge.
	if not fresh.is_empty():sync_actors(false,true,fresh)

func sync_resource_presentation(r:Dictionary,animate:bool)->void:
	if not plants.has(r.id): return
	if r.kind=="structure" and is_instance_valid(native_depth_owner) and native_depth_owner.native_structure_owned(r.id):return
	var s:Sprite2D=plants[r.id]
	if unchanged_native_resource(r,s,s.get_parent()):return
	resource_gpu_dirty[r.id]=true;resource_visual_dispatches+=1
	if r.kind!="leaf":s.get_parent().position=feet(world.pos(r.cell))
	if tree_geometry.has(r.id):tree_geometry[r.id].root=s.get_parent().position
	if r.has("environment"):
		var health:float=float(r.environment.health)
		var previous:float=float(s.get_meta("resource_health",health))
		if animate and previous>health:resource_break_feedback(r,s,previous)
		s.set_meta("resource_health",health)
	if r.kind=="structure":
		configure_building(r,s,s.get_parent())
	elif r.kind=="berry" or Model.Entities.Berries.is_plant(r):
		configure_berry(r,s,s.get_parent())
	elif r.has("environment") and Model.Entities.art(r)!="" and not r.environment.get("legacy_geometry",false):
		configure_entity(r,s,s.get_parent())
		if r.kind=="tree": s.z_index=1 if render_refuge_occupant(r.id)!="" else 0
	elif r.kind=="tree":
		# The native subsequent rows depict a tree being cut down, not leaf
		# consumption. Keep the mature trunk and canopy until actual felling.
		s.frame_coords=Vector2i(0,0)
		s.z_index=1 if render_refuge_occupant(r.id)!="" else 0
		var fullness:=float(r.stock)/float(r.capacity)
		s.self_modulate=Color(1.0,0.85+0.15*fullness,0.75+0.25*fullness)
	elif r.kind=="leaf":
		s.visible=int(r.stock)>0 and r.get("carrier","")=="" and render_region.has_point(world.pos(r.cell))
		var parent:Node2D=s.get_parent()
		var dest:=feet(world.pos(r.cell))
		if parent.position.distance_to(dest)>0.1:
			var old:Variant=parent.get_meta("leaf_motion") if parent.has_meta("leaf_motion") else null
			if old is Tween and old.is_running(): old.kill()
			if animate and s.visible and effect_visible(parent.position,12.0) and r.get("last_move",{}).get("minute",-1)==world.minute:
				var motion:=create_tween()
				motion.tween_property(parent,"position",dest,0.45)
				if bool(r.last_move.get("toss",false)):
					var jump:=create_tween(); jump.tween_property(s,"position:y",-23.0,0.2); jump.tween_property(s,"position:y",-5.0,0.25)
				parent.set_meta("leaf_motion",motion)
			else: parent.position=dest
	elif r.kind=="seed": s.visible=r.stock>0
	elif r.kind=="flower" and r.has("environment"):
		var f:=Model.Entities.flower_scale(r)
		s.scale=Vector2.ONE*f; s.position.y=-16*f
		s.modulate=Color.WHITE if int(r.stock)>0 else Color(0.64,0.72,0.55)
	else: s.modulate=Color.WHITE if int(r.stock)>0 else Color(0.64,0.72,0.55)

var view_profile_enabled:=false
var view_profile_max:Dictionary={}
func view_profile_stamp()->int:return Time.get_ticks_usec() if view_profile_enabled else 0
func view_profile_stage(key:String,stamp:int)->int:
	if not view_profile_enabled:return 0
	var now:=Time.get_ticks_usec()
	view_profile_max[key]=maxi(int(view_profile_max.get(key,0)),now-stamp)
	return now
func sync_actors(animate:bool=true,fresh_only:bool=false,candidates:Variant=null) -> void:
	var profile:=view_profile_stamp()
	begin_refuge_render()
	var streamed:=streaming()
	var changed:=false
	if streamed:
		# Section refresh already owns resource membership and associated
		# water, cave, soil and nest visuals. Finish the mesh once below.
		changed=refresh_sections(false)
		profile=view_profile_stage("actor_sections",profile)
		if not changed and not fresh_only:
			local_resource_minute=-1;prune_far_resources()
	if not changed and not (streamed and fresh_only):
		make_cave_entrances()
		MeatView.sync(world,actor_layer,meat_views,animator,"",visual_region())
		if world.environment_enabled:
			make_resources();profile=view_profile_stage("actor_make_resources",profile)
			sync_soil();profile=view_profile_stage("actor_soil",profile)
			sync_water_state();profile=view_profile_stage("actor_water",profile)
		sync_nests()
	profile=view_profile_stage("actor_membership",profile)
	for uid in actors.keys():
		if not world.animals.has(uid): release_actor(uid)
	# One publication has one immutable visible-resource membership.
	# Use that same admission result for both art and carrier lookup.
	var resource_rows:=visible_resources()
	if not (streamed and fresh_only):
		for r in resource_rows:sync_resource_presentation(r,animate)
	profile=view_profile_stage("actor_resource_visuals",profile)
	var carried_by:Dictionary={}
	var physical_duration:=clampf(seconds_per_tick*0.9,0.05,0.65)
	var physical_hold:=0.0
	if world.size_variation_enabled:
		for receipt in world.recent_events("battle_action"):
			if receipt.minute==world.minute and receipt.data.get("knockback",{}).get("result","")=="displaced":
				physical_hold=minf(0.30,physical_duration*0.45); break
	for r in resource_rows:
		if r.kind=="leaf" and r.get("carrier","")!="": carried_by[r.carrier]=true
	var actor_area:=camera_pixel_rect()
	for a in (world.animals.values() if candidates==null else candidates):
		if candidates==null:
			if not world.visible_body(a) or not actor_visible(a,actor_area):
				release_actor(a.uid);continue
		var fresh:=not actors.has(a.uid)
		if fresh_only and not fresh: continue
		if fresh: actors[a.uid]=make_actor(a)
		var node:Node2D=actors[a.uid]; var s:Sprite2D=node.get_node("Sprite"); var fx:CPUParticles2D=node.get_node("ActionParticles")
		var live_motor:Dictionary=realtime_motor(a.uid)
		var was_realtime:bool=node.get_meta("rt_phase","")!=""
		var was_walking:bool=node.get_meta("rt_life_walk",false)
		node.set_meta("rt_life_walk",a.has("rt_walk") or a.has("rt_space"))
		node.set_meta("rt_phase",live_motor.get("phase",""))
		node.set_meta("rt_phased",world.Realtime.SpaceSkill.phased_motor(live_motor))
		node.set_meta("rt_program",live_motor.get("attack",{}).get("program",{}))
		sync_body_skill_visual(node,a,live_motor)
		if not live_motor.is_empty(): node.set_meta("rt_stun",int(live_motor.get("stun",0)))
		var tribe:Dictionary=world.tribes.get(world.Tribes.group_of(world,a.uid),{})
		animator.TribeMarker.bind_role(world,node,a,tribe)
		# Presentation derives role from the active authoritative round, not
		# from a second, randomly chosen animation state.
		var chase:Dictionary=world.activities.get(a.get("leisure_id",""),{})
		var game:Dictionary=chase.get("game",{})
		var runner_index:=int(game.get("runner",-1))
		var order:Array=game.get("order",[])
		node.set_meta("chase_role","runner" if runner_index>=0 and runner_index<order.size() and order[runner_index]==a.uid else "pursuer" if chase.get("mode","")=="chase" and runner_index>=0 else "")
		node.set_meta("competitive_motion",Vector2.ZERO)
		if fresh and not a.alive: node.set_meta("corpse_settled",true)
		node.visible=true; node.set_meta("carrying_leaf",carried_by.has(a.uid))
		node.set_meta("bird_carry",str(a.get("bird_carry",{}).get("kind","")))
		var prey_id:String=a.get("bird_carry",{}).get("prey","")
		if world.animals.has(prey_id):
			var prey:Dictionary=world.animals[prey_id]
			node.set_meta("bird_carry_asset",world.Profiles.asset(prey)); node.set_meta("bird_carry_extent",clampf(world.SpatialMotion.volume(prey).x*2.0,12.0,96.0))
		else:
			node.set_meta("bird_carry_asset",""); node.set_meta("bird_carry_extent",16.0)
		if node.has_meta("water_anchor"): node.remove_meta("water_anchor")
		if str(a.target).begins_with("water:"):
			for d in world.DIRS:
				var at:Vector2i=world.pos(a.cell)+d
				if world.water_cells.has(world.key(at)):
					node.set_meta("water_anchor",feet(world.pos(a.cell))+Vector2(d)*16.0); break
		if a.activity in ["hatch","emerge"] and not fresh and node.get_meta("asset_key","")!=Profiles.asset(a):
			node.set_meta("evolution_origin",s.global_position)
		var p:=feet(world.pos(a.cell))
		var physical_height:=0.0
		var loc:=Vector3.ZERO
		var support:=NAN
		var segment:Dictionary={}
		if a.attached!="" and world.resources.has(a.attached) and world.resources[a.attached].kind=="tree":
			var r:Dictionary=world.resources[a.attached]; var slot:int=world.branch_slot(a)
			var geo:Dictionary=tree_geometry[r.id]; var factor:float=geo.scale
			var branch:float=[-17.0,17.0,0.0][clampi(slot,0,2)]
			var crown:float=-56.0 if world.spatial_motion_enabled and slot==2 else -31.0 if slot==2 else -39.0
			p=feet(world.pos(r.cell))+Vector2(branch*factor,crown*factor)
			if r.has("environment") and not r.environment.get("legacy_geometry",false):
				var anchor:=Model.Entities.branch_anchor(r,slot); p=feet(world.pos(r.cell))+Vector2(anchor.x,-anchor.y)
			# Visible among the branches rather than hidden completely by the tree.
			node.z_index=0 if world.Defense.concealed(world,a) else 1
		else: node.z_index=1 if Profiles.airborne(a) else 0
		# Use exactly the simulation's world-space anchors and the same
		# interpolation fraction on all three axes. Do not independently
		# smooth altitude at another velocity (causes swept-path mismatches).
		node.set_meta("physical_motion",world.spatial_motion_enabled)
		node.set_meta("body_size_mode",world.size_variation_enabled)
		if node.has_meta("travel_row"): node.remove_meta("travel_row")
		if world.spatial_motion_enabled:
			loc=world.SpatialMotion.location(world,a,world.pos(a.cell),int(a.get("flight_level",0)),world.SpatialMotion.airborne(a))
			var H=Model.Entities.Heightfield
			support=H.display_elevation(H.sample(world,Vector2(loc.x,loc.y)))
			p=H.project(world,Vector3(loc.x,loc.y,0),Vector2(16,32),support);physical_height=loc.z
			if physical_height>32.0 and (Model.Entities.Buildings.deck_supported(world,a) or a.get("rt_space",{}).get("action","") in ["building_walk","building_cross"]):node.z_index=2
			if not a.alive and physical_height>0.0: node.z_index=1
			var seg:Dictionary=world.space_segments.get(a.uid,{})
			if not seg.is_empty() and int(seg.minute)==world.minute:
				segment=seg
				var movement:Vector3=seg.to-seg.from
				if game.get("phase","") in ["chase","race"] and a.activity in ["chase","race_fly","race_run"] and Vector2(movement.x,movement.y).length()>1.0:
					node.set_meta("competitive_motion",Vector2(movement.x,movement.y-movement.z))
				if Vector2(movement.x,movement.y).length()>1.0:
					node.set_meta("travel_row",2 if movement.x>0 else 1 if movement.x<0 else 0 if movement.y>0 else 3)
					if absf(movement.y)>absf(movement.x): node.set_meta("travel_row",0 if movement.y>0 else 3)
		var previous_target:Vector2=node.get_meta("target_position",node.position)
		var previous_height:float=float(node.get_meta("target_height",physical_height))
		var climbing:bool=not fresh and animate and world.Profiles.capability(a,"climb") and a.attached!="" and node.get_meta("attached_tree","")!=a.attached
		node.set_meta("attached_tree",a.attached)
		node.set_meta("branch_facing",6 if world.branch_slot(a)==0 else 4 if world.branch_slot(a)==1 else 2)
		if a.attached=="" or not animate: node.set_meta("arrival_climb",false)
		if fresh or not animate or not live_motor.is_empty() or a.has("rt_walk") or a.has("rt_space") or ((was_realtime or was_walking) and segment.is_empty()):
			var old:Variant=node.get_meta("motion") if node.has_meta("motion") else null
			if old is Tween and old.is_running(): old.kill()
			node.position=p
			node.set_meta("physical_height",physical_height)
			if world.spatial_motion_enabled:
				node.set_meta("render_actor_uid",a.uid);set_physical_sample(node,loc,support)
		elif previous_target.distance_to(p)>0.1 or absf(previous_height-physical_height)>0.1:
			var old:Variant=node.get_meta("motion") if node.has_meta("motion") else null
			if old is Tween and old.is_running(): old.kill()
			var duration:=clampf(seconds_per_tick*0.9,0.05,0.65)
			var motion:=create_tween()
			if world.size_variation_enabled and not segment.is_empty():
				# Use the committed path exactly, not the last partially rendered
				# frame. Every actor shares the same acceleration / braking curve.
				var from:Vector3=segment.from; var to:Vector3=segment.to
				set_physical_sample(node,from)
				motion.tween_method(func(t:float):set_physical_sample(node,world.SpatialMotion.Dynamics.sample_segment(from,to,t,physical_duration,physical_hold)),0.0,physical_duration,physical_duration)
				if climbing: node.set_meta("arrival_climb",true)
			elif climbing and not world.spatial_motion_enabled:
				# The caterpillar follows the trunk and then the branch,
				# rather than playing a floating meal en route to the tree.
				duration=minf(duration,0.36)
				var trunk:Vector2=feet(world.pos(world.resources[a.attached].cell))
				var mid:=Vector2(trunk.x,p.y)
				motion.tween_property(node,"position",mid,duration*0.65)
				motion.tween_property(node,"position",p,duration*0.35)
				node.set_meta("arrival_climb",true)
			else:
				motion.set_parallel(true)
				motion.tween_property(node,"position",p,duration)
				if world.spatial_motion_enabled:
					motion.tween_method(func(h:float):node.set_meta("physical_height",h),float(node.get_meta("physical_height",previous_height)),physical_height,duration)
				if climbing: node.set_meta("arrival_climb",true)
			node.set_meta("motion",motion)
		node.set_meta("target_position",p)
		node.set_meta("target_height",physical_height)
		animator.change(node,a,animate and not fresh,node.position.distance_to(player.position)<660)
		if a.activity in ["eat_leaf","nectar","drink","spin","climb","sniff","play_leaf","hide","play_water","bathe","courtship","nest_build","nest_deposit","splash","leaf_push","leaf_toss","leaf_pick","flower_watch","pond_watch","scent_check","branch_step"] and world.resources.has(a.target): resource_reactions[a.target]=0.65
		if a.activity=="game_search" and world.resources.has(a.target) and int(world.resources[a.target].get("last_interaction",-1))==world.minute: resource_reactions[a.target]=0.65
	profile=view_profile_stage("actor_body",profile)
	sync_damage_receipts(physical_hold)
	for receipt in world.events:
		if receipt.kind!="battle_action" or int(receipt.data.get("serial",0))<=rendered_battle_serial: continue
		rendered_battle_serial=int(receipt.data.serial)
		if receipt.data.has("rt"): continue
		if actor_node_visible(receipt.uid) and Model.Combat.SUPPORTED.has(receipt.data.move):
			var target:Vector2=feet(world.pos(receipt.data.to))+Vector2(0,-12)
			if actors.has(receipt.data.target):
				var other:Node2D=actors[receipt.data.target]; var sprite:Sprite2D=other.get_node("Sprite")
				target=other.to_global(animator.body.anchor(sprite,world.animals[receipt.data.target],"hit"))
			animator.cue_attack(actors[receipt.uid],Model.Combat.SUPPORTED[receipt.data.move],target,str(receipt.data.move),str(receipt.data.effect))
			if receipt.data.effect=="miss" and actor_node_visible(receipt.data.target): animator.cue_reaction(actors[receipt.data.target],"flinch",0.30)
	for receipt in world.events:
		if receipt.kind!="leaf_passed" or int(receipt.data.get("serial",0))<=rendered_leaf_serial: continue
		rendered_leaf_serial=int(receipt.data.serial)
		if actor_node_visible(receipt.uid) and actor_node_visible(receipt.data.to) and plants.has(receipt.data.resource):
			start_leaf_transfer(receipt)
	for receipt in world.events:
		var serial:int=int(receipt.data.get("presentation_serial",0))
		if serial<=0: continue
		var paid:bool=receipt.kind in ["meat_eaten","eat_leaf","eat_seed","feed_chick","nectar","drink","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit"]
		var new_event:bool=serial>rendered_presentation_serial
		rendered_presentation_serial=maxi(rendered_presentation_serial,serial)
		if not actor_node_visible(receipt.uid) or receipt.minute!=world.minute: continue
		var node:Node2D=actors[receipt.uid]; var a:Dictionary=world.animals[receipt.uid]
		if paid:
			if not new_event:continue
			var expected:String="eat_meat" if receipt.kind=="meat_eaten" else "eat_waste" if receipt.kind=="waste_eaten" else str(receipt.kind)
			if str(a.activity)!=expected or serial<=int(node.get_meta("last_paid_food_serial",0)): continue
			node.set_meta("last_paid_food_serial",serial)
			node.set_meta("food_receipt",receipt)
			node.set_meta("food_age",0.0)
			node.set_meta("burst_cycle",-1)
			if node.get_meta("activity","")==expected: node.set_meta("action_age",0.0)
			if node.has_meta("food_anchor"): node.remove_meta("food_anchor")
			if receipt.kind=="eat_leaf" and plants.has(receipt.data.resource):
				var canopy:=plants[receipt.data.resource].material as ShaderMaterial
				if canopy!=null: canopy.set_shader_parameter("branch",[0.18,0.82,0.5][clampi(world.branch_slot(a),0,2)])
			if receipt.data.has("contact"): node.set_meta("food_anchor",world.Motor.unpack(receipt.data.contact))
			elif receipt.kind=="drink" and not receipt.data.get("carried",false) and node.has_meta("water_anchor"): node.set_meta("food_anchor",node.get_meta("water_anchor"))
			elif plants.has(receipt.data.get("resource","")):
				var source:Sprite2D=plants[receipt.data.resource]
				var resource:Dictionary=world.resources.get(receipt.data.resource,{})
				var anchor:=source.global_position
				if orbit_active() and not source.get_parent().visible and not resource.is_empty() and resource_plain_root(resource,source.get_parent()):
					anchor=to_global(feet(world.pos(resource.cell))+source.position)
				node.set_meta("food_anchor",anchor)
		elif new_event and receipt.kind=="social_contact_started" and actors.has(receipt.data.partner): animator.cue_reaction(node,"greet")
		elif new_event and receipt.kind=="competition_warning":
			animator.cue_reaction(node,"startle")
			if actors.has(receipt.data.other): animator.cue_reaction(actors[receipt.data.other],"flinch",0.15)
		elif new_event and receipt.kind=="competition_yielded": animator.cue_reaction(node,"flinch")
		elif new_event and receipt.kind in ["leisure_completed","game_completed","courtship_completed"] and Model.Needs.mood(a)>=60: animator.cue_reaction(node,"happy",0.40)
		elif new_event and receipt.kind in ["leisure_declined","courtship_declined"] and Model.Needs.mood(a)<55: animator.cue_reaction(node,"sad")
	profile=view_profile_stage("actor_receipts",profile)
	end_refuge_render()
	update_hud()
	if orbit_active():
		if not pending_region_pose:update_resource_scope(true)
		profile=view_profile_stage("actor_scope",profile)
		sync_orbit_mesh();orbit_depth_all()
		profile=view_profile_stage("actor_mesh_depth",profile)

func set_physical_sample(node:Node2D,point:Vector3,support:float=NAN)->void:
	var H=Model.Entities.Heightfield
	if is_nan(support):support=H.display_elevation(H.sample(world,Vector2(point.x,point.y)))
	node.position=H.project(world,Vector3(point.x,point.y,0),Vector2(16,32),support)
	var a:Dictionary=world.animals.get(node.get_meta("render_actor_uid",""),{})
	var h:=H.body_elevation(world,a,point,support)
	node.set_meta("physical_height",h-support)
	node.set_meta("render_elevation",h)
	node.set_meta("render_world_point",Vector2(point.x,point.y))

func realtime_motor(uid:String)->Dictionary:
	if not world.realtime_combat_enabled: return {}
	var external:Dictionary=world.get_meta("human_combat_motor",{})
	if external.get("uid","")==uid:return external
	var id:=world.duel_of(uid)
	if id=="" or world.duels[id].phase!="realtime": return {}
	return world.duels[id].rt.motors.get(uid,{})
func sync_damage_receipts(physical_hold:float=0.30)->void:
	if rendered_hit_serial>=int(world.totals.get("hit_serial",0)): return
	for receipt in world.events:
		if receipt.kind!="hit" or int(receipt.data.get("serial",0))<=rendered_hit_serial: continue
		rendered_hit_serial=int(receipt.data.serial)
		if receipt.data.get("rt",{}).has("cave"): continue
		if actor_node_visible(receipt.uid):
			var from:Vector2=feet(world.pos(receipt.data.from)) if receipt.data.has("from") else actors[receipt.data.attacker].global_position if actors.has(receipt.data.attacker) else actors[receipt.uid].global_position
			if receipt.data.has("player_contact"):
				animator.damage_feedback(actors[receipt.uid],world.animals[receipt.uid],from,int(receipt.data.amount),false,str(receipt.data.move),receipt.data.program)
			elif receipt.data.has("rt"):
				var raw:Vector2=world.Motor.unpack(receipt.data.rt.source)
				var at:Vector2=Model.Entities.Heightfield.project(world,Vector3(raw.x,raw.y,0))
				var program:Dictionary=receipt.data.get("program",{})
				if program.is_empty():
					for paid in world.events:
						if paid.kind=="rt_move_released" and paid.uid==receipt.data.attacker and paid.data.get("session","")==receipt.data.get("session","") and paid.data.get("attack",-1)==receipt.data.rt.get("attack",-2):
							program=paid.data.get("program",{}); break
				if program.is_empty(): program=Model.Realtime.Program.native_recipe(world,str(receipt.data.get("move","TACKLE")))
				program=animator.BattleVFX.Semantics.receipt_program(program,receipt.data.rt)
				animator.damage_feedback(actors[receipt.uid],world.animals[receipt.uid],at,int(receipt.data.amount),bool(receipt.data.fatal),str(receipt.data.get("move","TACKLE")),program)
			elif str(receipt.data.get("session",""))!="": animator.cue_hit(actors[receipt.uid],receipt.data,from,physical_hold if physical_hold>0.0 else 0.30)
			else: animator.damage_feedback(actors[receipt.uid],world.animals[receipt.uid],from,int(receipt.data.amount),bool(receipt.data.fatal))

func sync_realtime_actors(update_fields:bool=true,samples:Dictionary={})->void:
	sync_damage_receipts()
	if update_fields: sync_field_views()
	if not world.realtime_combat_enabled: return
	var area:=camera_pixel_rect()
	for uid in actors.keys():
		if not world.animals.has(uid): continue
		var node:Node2D=actors[uid]; var m:=realtime_motor(uid); var previous:bool=node.get_meta("rt_phase","")!=""
		var a:Dictionary=world.animals[uid]
		var walking:bool=a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("corpse_height"); var was_walking:bool=node.get_meta("rt_life_walk",false)
		if m.is_empty() and not previous and not walking and not was_walking: continue
		node.set_meta("rt_life_walk",walking)
		var old:Variant=node.get_meta("motion") if node.has_meta("motion") else null
		if old is Tween and old.is_running(): old.kill()
		var previous_position:=node.position
		var at:Vector3
		if samples.has(uid):
			at=samples[uid]
		else:
			at=world.SpatialMotion.location(world,a,world.pos(a.cell),int(a.get("flight_level",0)),world.SpatialMotion.airborne(a))
			set_physical_sample(node,at)
		# Offscreen buffered bodies retain only their actual position. Do not
		# evaluate projectile graphics, shader state or bone/skill rendering.
		if not area.intersects(VisualScope.body_rect(world,a,node.position-Vector2(0,at.z))):
			release_actor(uid);continue
		node.z_index=1 if at.z>0 and not world.Defense.concealed(world,a) else 0
		if at.z>32.0 and (Model.Entities.Buildings.deck_supported(world,a) or a.get("rt_space",{}).get("action","") in ["building_walk","building_cross"]):node.z_index=2
		node.set_meta("target_position",node.position); node.set_meta("target_height",at.z)
		node.set_meta("rt_phase",m.get("phase","")); node.set_meta("rt_stun",int(m.get("stun",0)))
		node.set_meta("rt_phased",world.Realtime.SpaceSkill.phased_motor(m))
		node.set_meta("rt_program",m.get("attack",{}).get("program",{}))
		sync_body_skill_visual(node,a,m)
		if m.get("player_external",false):
			if node.has_meta("rt_visual_conversion"):node.remove_meta("rt_visual_conversion")
			node.set_meta("rt_charge_program",m.get("attack",{}).get("program",{}) if m.phase=="windup" else {})
			node.set_meta("rt_heading",Model.Entities.Heightfield.plane_project(world,world.Motor.unpack(m.heading)))
			node.set_meta("rt_age",m.age)
			node.set_meta("rt_release","human:"+str(m.get("attack",{}).id) if m.get("attack",{}).has("id") else "")
			node.set_meta("rt_carrier_offsets",[]);node.set_meta("rt_carrier_recipes",[])
			node.set_meta("rt_guard_radius",0);node.set_meta("rt_net_bound",false)
			node.set_meta("rt_travel",node.position-previous_position)
			if node.has_meta("rt_carrier_offset"):node.remove_meta("rt_carrier_offset")
			continue
		var session:Dictionary=world.duels.get(world.duel_of(uid),{})
		animator.BattleVFX.sync_paid_conversion(world,node,a,session,m)
		var charge:Dictionary={}
		if m.get("phase")=="windup":
			charge=Model.Realtime.Program.selected(world,session,a)
			if charge.is_empty(): charge=Model.Realtime.Program.native_recipe(world,"TACKLE")
		node.set_meta("rt_charge_program",charge)
		node.set_meta("rt_heading",Model.Entities.Heightfield.plane_project(world,Model.Realtime.Motor.unpack(m.get("heading",[1.0,0.0]))))
		node.set_meta("rt_net_bound",int(m.get("net_until",0))>int(session.get("rt",{}).get("ticks",0)))
		node.set_meta("rt_guard_radius",int(m.get("guard_field",{}).get("radius",0)) if Model.Realtime.Program.Payload.Guard.active(m.get("guard_field",{}),int(session.get("rt",{}).get("ticks",0))) else 0)
		if m.get("phase")=="dash" and not m.get("attack",{}).get("program",{}).get("coalesce",false) and Model.Realtime.Program.ranged(str(m.get("attack",{}).get("program",{}).get("base","TACKLE"))):
			var offsets:Array=[]
			if m.attack.program.carrier=="compound":
				var spatial:bool=session.get("airborne_combat",false)
				var shapes:Array=[]; var headings:Array=[]; var recipes:Array=[]
				for st in Model.Realtime.Compound.visuals(a,m,spatial,world):
					var origin:Vector3=world.Motor.point3(world,a)
					var target:=Vector3(st.point.x,st.point.y,st.point.z if spatial else origin.z)
					offsets.append(Model.Entities.Heightfield.project_delta(world,origin,target))
					shapes.append(st.shape); headings.append(Model.Entities.Heightfield.project_heading(world,Vector3(st.heading.x,st.heading.y,st.heading.z if spatial else 0.0)).normalized()); recipes.append(animator.BattleVFX.Semantics.live_program(st.recipe,st.get("resume",{}),int(st.get("visual_age",m.age)),st.shape))
				node.set_meta("rt_carrier_shapes",shapes); node.set_meta("rt_carrier_headings",headings); node.set_meta("rt_carrier_recipes",recipes)
			elif session.get("airborne_combat",false):
				for carrier in Model.Realtime.AirSkill.visual_points(a,m,world):
					offsets.append(Model.Entities.Heightfield.project_delta(world,world.Motor.point3(world,a),carrier))
			else:
				for carrier in Model.Realtime.Carrier.visual_points(m,world):
					var origin:Vector3=world.Motor.point3(world,a)
					offsets.append(Model.Entities.Heightfield.project_delta(world,origin,Vector3(carrier.x,carrier.y,origin.z)))
			node.set_meta("rt_carrier_offsets",offsets)
			if m.attack.program.carrier!="compound":
				var recipes:Array=[]
				var age:=maxi(0,int(m.age)-int(m.attack.program.get("delay",0)))
				for i in Model.Realtime.Program.Delivery.visible_indices(m.attack.program,age,int(m.attack.get("spent_children",0))):
					if int(m.attack.get("spent_children",0))&(1<<i): continue
					var seed:=Model.Realtime.Program.Delivery.resume_for(world,m,i)
					recipes.append(animator.BattleVFX.Semantics.live_program(m.attack.program,seed,age,""))
				node.set_meta("rt_carrier_recipes",recipes)
				var headings:Array=Model.Realtime.AirSkill.visual_headings(a,m,world) if session.get("airborne_combat",false) else Model.Realtime.Carrier.visual_headings(m,world)
				node.set_meta("rt_carrier_headings",headings.map(func(h):return Model.Entities.Heightfield.plane_project(world,h).normalized()))
				node.set_meta("rt_carrier_shapes",Model.Realtime.AirSkill.visual_shapes(a,m,world) if session.get("airborne_combat",false) else Model.Realtime.Carrier.visual_shapes(m,world))
				node.set_meta("rt_carrier_shape",Model.Realtime.Carrier.current_shape(m.attack,maxi(0,int(m.age)-int(m.attack.program.get("delay",0)))))
			if not offsets.is_empty(): node.set_meta("rt_carrier_offset",offsets[0])
			elif node.has_meta("rt_carrier_offset"): node.remove_meta("rt_carrier_offset")
		else:
			node.set_meta("rt_carrier_offsets",[])
			node.set_meta("rt_carrier_recipes",[])
			if node.has_meta("rt_carrier_offset"): node.remove_meta("rt_carrier_offset")
		node.set_meta("rt_age",int(m.get("age",0)))
		node.set_meta("rt_release",world.duel_of(uid)+":"+str(m.get("attack",{}).id) if m.get("attack",{}).has("id") else "")
		node.set_meta("rt_travel",node.position-previous_position)

## Independent world-space effect presentation uses the original atlas,
## not the caster's pooled body node or a second gameplay simulation.
const CoherentView=preload("res://runtime/ecology/ecology_skill_coherent_view.gd")
var fire_visual_stamp:Array=[]
var fire_visual_cells:Dictionary={}
func sync_fire_views(wanted:Dictionary)->void:
	if world.ambient_energy.is_empty():
		fire_visual_stamp.clear();fire_visual_cells.clear();return
	var stamp:Array=[presentation_owner_id(),world.minute,world.ambient_energy.size(),world.events.back() if not world.events.is_empty() else {}]
	if stamp!=fire_visual_stamp:
		fire_visual_stamp=stamp;fire_visual_cells.clear()
		for key in world.ambient_energy:
			var heat:int=world.ambient_energy[key].get("heat",0)
			if heat<world.AmbientTransport.IGNITION_HEAT or "|" in key:continue
			var p:Vector2i=world.AmbientTransport.point(key)
			if not world.AmbientTransport.fuel_at(world,p).is_empty():fire_visual_cells[key]=heat
	if fire_visual_cells.is_empty():return
	var phase:int=Time.get_ticks_msec()/40
	for cell_key in fire_visual_cells:
		var p:Vector2i=world.AmbientTransport.point(cell_key)
		var at:=Vector3(p.x*32.0,p.y*32.0,0.0)
		var projected:=feet(p)-Vector2(0,12)
		if not effect_visible(projected,32.0):continue
		var key:String="fire:"+cell_key;wanted[key]=true
		if not field_views.has(key):
			var node:=Sprite2D.new();node.z_index=2;actor_layer.add_child(node);field_views[key]=node
		var sprite:Sprite2D=field_views[key];sprite.set_meta("depth_point",at)
		var span:=clampf(24.0+float(fire_visual_cells[cell_key])/40.0,24.0,54.0)
		animator.skill_atlas.apply_sprite(sprite,"VFX_FLAME",phase+posmod(hash(cell_key),24),projected,span,Vector2.ONE,0.0,0.92)
func sync_field_views()->void:
	if not is_instance_valid(actor_layer): return
	sync_vfx_events()
	var wanted:Dictionary={}
	if world.realtime_combat_enabled:
		for session in world.duels.values():
			if session.phase!="realtime": continue
			for field in session.rt.get("fields",{}).values():
				var attack:Dictionary=field.attack
				var p:Dictionary=attack.program
				var age:=int(session.rt.ticks)-int(attack.start)-int(p.get("delay",0))
				for i in range(Model.Realtime.Carrier.children(p).size()):
					if int(attack.get("spent_children",0))&(1<<i): continue
					var key:String=session.id+":"+str(int(attack.id))+":"+str(i)
					var branch:=Model.Realtime.Carrier.branch_attack(attack,i)
					var elements:=animator.skill_atlas.ordered(branch.program if p.carrier=="compound" else p)
					var child:Dictionary=Model.Realtime.Carrier.children(p)[i]
					var heading:=Model.Realtime.Motor.unpack(field.heading).rotated(deg_to_rad(Model.Realtime.Program.Delivery.initial_angle(p,i)))
					var raw:Vector2=Model.Realtime.Carrier.point(branch,heading,age)
					var depth_point:=Vector3(raw.x,raw.y,0.0)
					var pos:Vector2=Model.Entities.Heightfield.project(world,Vector3(raw.x,raw.y,0),Vector2(16,22))
					var shape:=Model.Realtime.Carrier.current_shape(branch,age)
					var fusion:Dictionary=attack.get("fusion_seeds",{}).get(str(i),{})
					if not fusion.is_empty():
						var st:=Model.Realtime.Program.Delivery.resume_state(fusion,p.carrier,age)
						var at:Variant=st.point; shape=st.shape
						depth_point=Vector3(at.x,at.y,at.z if at is Vector3 else 0.0)
						pos=Model.Entities.Heightfield.project(world,Vector3(at.x,at.y,at.z if at is Vector3 else 0.0),Vector2(16,22))
						var dir:Variant=st.heading
						heading=Vector2(dir.x,dir.y-(dir.z if dir is Vector3 else 0.0)).normalized()
					elif field.has("air_heading"):
						var h:=Model.Realtime.Motor.unpack3(field.air_heading).rotated(Vector3.BACK,deg_to_rad(Model.Realtime.Program.Delivery.initial_angle(p,i)))
						var state:=Model.Realtime.AirSkill.state3(branch.program if p.carrier=="compound" else p,0 if p.carrier=="compound" else i,Model.Realtime.Motor.unpack3(attack.origin),h,age,{})
						var at:Vector3=state.point; pos=Model.Entities.Heightfield.project(world,at,Vector2(16,22)); shape=state.shape
						depth_point=at
					heading=Model.Entities.Heightfield.plane_project(world,heading).normalized()
					if not effect_visible(pos,64.0): continue
					wanted[key]=true
					if not field_views.has(key):
						var sprite:=Sprite2D.new(); sprite.z_index=2; actor_layer.add_child(sprite); field_views[key]=sprite
					var sprite:Sprite2D=field_views[key]
					sprite.set_meta("depth_point",depth_point)
					var life:=Model.Realtime.Program.Delivery.policy(p,i)
					var active_phase:=posmod(age-int(life.start),int(life.interval))<8
					var span:float=42.0 if shape=="net" else 36.0 if shape=="ball" else 46.0 if shape=="cloud" else 40.0
					var scale:=1.18 if active_phase else 0.88
					if shape=="net":
						sprite.texture=animator.texture("skill_net"); sprite.position=pos; sprite.rotation=0
						sprite.scale=Vector2.ONE*span*scale/maxf(sprite.texture.get_width(),sprite.texture.get_height())
						sprite.modulate=Model.Realtime.Program.color(branch.program if p.carrier=="compound" else p).lerp(Color.WHITE,0.35); sprite.modulate.a=0.95 if active_phase else 0.65
						sprite.show()
					else:
						animator.skill_atlas.apply_sprite(sprite,str(elements[0]),age,pos,span*scale,Vector2(1.5,0.65) if shape=="line" else Vector2.ONE,heading.angle() if shape=="line" else 0.0,0.95 if active_phase else 0.65)
					var visual_recipe:Dictionary=branch.program if p.carrier=="compound" else p
					visual_recipe=animator.BattleVFX.Semantics.live_program(visual_recipe,fusion,age,shape)
					if shape!="net":
						var visual:Dictionary=animator.BattleVFX.Semantics.describe(visual_recipe,shape,"field")
						animator.skill_atlas.apply_sprite(sprite,visual.art,age,pos,span*scale,Vector2(1.5,0.65) if shape=="line" else Vector2.ONE,heading.angle() if shape=="line" else 0.0,0.95 if active_phase else 0.65)
					animator.BattleVFX.sync(sprite,animator,visual_recipe,shape,"field",Vector2.ZERO,span*scale,heading,age,1.2)
		for group in world.Realtime.EntityRuntime.Dynamic.current_groups(world):
			if group[0].region.begins_with("cave:"): continue
			var at:Vector3=group[0].segment.to
			if not effect_visible(Model.Entities.Heightfield.project(world,at,Vector2(16,22)),64.0): continue
			CoherentView.sync_group(world,actor_layer,field_views,wanted,animator,group)
		for id in world.world_fields:
			var row:Dictionary=world.world_fields[id]
			if not row.field.has("training_target"):continue
			var state:=world.WorldFields.visible_state(row)
			var at:Vector3=state.point
			var pos:=Model.Entities.Heightfield.project(world,at,Vector2(16,22))
			if not effect_visible(pos,64.0):continue
			var key:String="world:"+id;wanted[key]=true
			if not field_views.has(key):
				var node:=Sprite2D.new();node.z_index=2;actor_layer.add_child(node);field_views[key]=node
			var sprite:Sprite2D=field_views[key];var p:Dictionary=row.field.paid.program;var shape:String=state.shape;var age:int=row.next-1
			sprite.set_meta("depth_point",at)
			var heading:=Model.Entities.Heightfield.project_heading(world,Vector3(state.heading.x,state.heading.y,state.heading.z)).normalized()
			var visual:Dictionary=animator.BattleVFX.Semantics.describe(p,shape,"field")
			animator.skill_atlas.apply_sprite(sprite,visual.art,age,pos,36.0,Vector2(1.5,0.65) if shape=="line" else Vector2.ONE,heading.angle(),1.0)
			animator.BattleVFX.sync(sprite,animator,p,shape,"field",Vector2.ZERO,36.0,heading,age,1.0)
		for group in world.WorldFields.entity_groups(world):
			var id:String=group[0]
			var f:Dictionary=world.world_fields[id].field; var p:Dictionary=f.paid.program
			var live_state:=world.WorldFields.visible_state(world.world_fields[id]); var at:Vector3=live_state.point; var shape:String=live_state.shape; var pos:=Model.Entities.Heightfield.project(world,at,Vector2(16,22))
			if live_state.has("construct_points"):
				sync_construct_segments(id,f,live_state,wanted)
				continue
			if ConstructView.sync(world,actor_layer,field_views,wanted,animator,id,world.world_fields[id],live_state):continue
			if not effect_visible(pos,64.0): continue
			var key:String="world:"+id; wanted[key]=true
			if not field_views.has(key):
				var node:=Sprite2D.new(); node.z_index=2; actor_layer.add_child(node); field_views[key]=node
			var sprite:Sprite2D=field_views[key]; var age:int=world.WorldFields.frame(world)-int(f.start)+int(p.delivery.start)
			sprite.set_meta("depth_point",at)
			var active_phase:=posmod(age-int(p.delivery.start),int(p.delivery.interval))<8
			var span:float=42.0 if shape=="net" else 36.0 if shape=="ball" else 46.0 if shape=="cloud" else 40.0
			if p.get("delivery",{}).has("construct"):span=float(p.delivery.construct.width)*2.0
			var scale:=1.18 if active_phase else 0.88
			# One sprite per converged physical entity, scaled by the
			# actual remaining contribution budget, not source count.
			scale*=sqrt(float(world.WorldFields.entity_budget(world,group))/maxf(1.0,float(world.WorldFields.source_budget(world.world_fields[id]))))
			var visual_mix:Dictionary={};var visual_materials:Dictionary={}
			for member in group:
				var member_row:Dictionary=world.world_fields[member]
				var member_field:Dictionary=member_row.field
				var seed:=world.WorldFields.current_seed(member_field,int(member_row.get("last_frame",member_field.start)),member_row.get("motion",[]))
				var units:int=world.WorldFields.source_budget(member_row)
				var member_age:int=world.WorldFields.frame(world)-int(member_field.start)+int(member_field.paid.program.delivery.start)
				var actual:Dictionary=animator.BattleVFX.Semantics.live_program(member_field.paid.program,seed,member_age,shape,units)
				for kind in actual.get("visual_materials",{}): visual_materials[kind]=int(visual_materials.get(kind,0))+int(actual.visual_materials[kind])
			visual_mix=Model.Realtime.Program.Payload.Chemistry.impact_mix(visual_materials)
			var visual_program:Dictionary={"mix":visual_mix if not visual_mix.is_empty() else p.mix,"visual_materials":visual_materials}
			if p.has("formation"):visual_program.formation=p.formation;span=Model.Realtime.Program.Formation.radius(p)*2.0
			if shape=="net":
				sprite.texture=animator.texture("skill_net"); sprite.position=pos; sprite.rotation=0
				sprite.scale=Vector2.ONE*span*scale/maxf(sprite.texture.get_width(),sprite.texture.get_height()); sprite.modulate=Model.Realtime.Program.color(p).lerp(Color.WHITE,0.35); sprite.modulate.a=0.95 if active_phase else 0.65; sprite.show()
			else:
				var visual:Dictionary=animator.BattleVFX.Semantics.describe(visual_program,shape,"field"); var heading:Vector2=Model.Entities.Heightfield.project_heading(world,Vector3(live_state.heading.x,live_state.heading.y,live_state.heading.z))
				animator.skill_atlas.apply_sprite(sprite,"VFX_RING" if p.has("formation") else visual.art,age,pos,span*scale,Vector2(1.5,0.65) if shape=="line" else Vector2.ONE,Model.Realtime.Program.Formation.phase(p,age) if p.has("formation") else heading.angle() if shape=="line" else 0.0,0.95 if active_phase else 0.65)
			animator.sync_formation_core(sprite,p,age)
			animator.BattleVFX.sync(sprite,animator,visual_program,shape,"field",Vector2.ZERO,span*scale,Model.Entities.Heightfield.project_heading(world,Vector3(live_state.heading.x,live_state.heading.y,live_state.heading.z)),age,1.2)
	sync_fire_views(wanted)
	for key in field_views.keys():
		if wanted.has(key): continue
		field_views[key].queue_free(); field_views.erase(key)

## No effect is a new simulation action. Only freshly committed original
## receipts trigger one-shot bursts. Reloading a scene starts at its tail.
func sync_construct_segments(id:String,f:Dictionary,st:Dictionary,wanted:Dictionary)->void:
	var points:Array=st.construct_points;var p:Dictionary=f.paid.program
	var width:float=float(p.delivery.construct.width)*2.0
	var visual:Dictionary={}
	for i in range(1,points.size()):
		var a:Vector3=points[i-1];var b:Vector3=points[i]
		var from:=Model.Entities.Heightfield.project(world,a,Vector2(16,22));var to:=Model.Entities.Heightfield.project(world,b,Vector2(16,22))
		var middle:Vector2=(from+to)*0.5;var d:=to-from
		if not camera_pixel_rect().intersects(Rect2(from.min(to)-Vector2.ONE*width,from.max(to)-from.min(to)+Vector2.ONE*width*2)):continue
		if visual.is_empty():visual=animator.BattleVFX.Semantics.describe(p,"line","field")
		var key:="world:"+id+":segment:"+str(i);wanted[key]=true
		if not field_views.has(key):
			var node:=Sprite2D.new();node.z_index=2;actor_layer.add_child(node);field_views[key]=node
		var sprite:Sprite2D=field_views[key]
		sprite.set_meta("depth_point",(a+b)*0.5)
		var tex:Texture2D=animator.skill_atlas.frame(visual.art,world.WorldFields.frame(world)-int(f.start))
		if tex==null:continue
		sprite.texture=tex;sprite.position=middle;sprite.rotation=d.angle()
		sprite.scale=Vector2(maxf(1.0,d.length()+width*0.5)/maxf(1.0,tex.get_width()),width/maxf(1.0,tex.get_height()));sprite.modulate=Color.WHITE;sprite.show()

func play_facility_fx(id:String,kind:String,item:String="")->void:
	var r:Dictionary=world.resources.get(id,{})
	if r.is_empty():return
	var at:=feet(world.pos(r.cell))
	if not effect_visible(at,48.0):return
	var B=Model.Entities.Buildings
	var frames:SpriteFrames=B.technology_animation(kind)
	if frames.get_frame_count("default")==0:return
	var anchor:=Node2D.new();anchor.name="TechnologyReceiptFX";anchor.set_meta("visual_extent",64.0)
	actor_layer.add_child(anchor);anchor.position=at
	var fx:=AnimatedSprite2D.new();fx.name="MachineOperation";fx.sprite_frames=frames;fx.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	fx.position=Vector2(0,-16);anchor.add_child(fx)
	if kind=="ball_press" and item!="":
		var ball:=Sprite2D.new();ball.texture=B.texture("item:"+item);ball.position=Vector2(0,-32);ball.scale=Vector2(0.65,0.65);anchor.add_child(ball)
		var tween:=ball.create_tween();tween.tween_property(ball,"position:y",-48.0,0.45)
	fx.animation_finished.connect(anchor.queue_free);fx.play("default")
	visual_transients.append(anchor)
# A paid Z release alone authorizes the trainer-to-partner presentation.
# The ring is original local item art; all light cells use the shared atlas.
func special_project(point:Vector3)->Vector2:
	return Model.Entities.Heightfield.project(world,point,Vector2(16,22))
func special_player_point()->Variant:
	return player.position if is_instance_valid(player) else null
func special_target_point(uid:String)->Variant:
	var a:Dictionary=world.animals.get(uid,{})
	return special_project(world.Motor.point3(world,a)) if not a.is_empty() and not a.has("underground") else null
func play_special_receipt(e:Dictionary,index:int)->void:
	animator.BattleVFX.play_special_receipt(world,animator,actor_layer,visual_transients,e,index,"",special_project,effect_visible,special_player_point,special_target_point)
func sync_vfx_events()->void:
	if world.events.is_empty(): return
	if is_same(vfx_event_cursor,world.events.back()): return
	var start:=world.events.size()-1
	while start>=0 and not is_same(world.events[start],vfx_event_cursor): start-=1
	# If the bounded history rolled over, only the recent window may be
	# shown. Old effects must never be replayed after a scene restore.
	if start<0: start=maxi(-1,world.events.size()-32)
	vfx_event_cursor=world.events.back()
	for i in range(start+1,world.events.size()):
		var e:Dictionary=world.events[i]; var d:Dictionary=e.data
		if e.minute!=world.minute: continue
		if e.kind=="building_service":
			if d.service!="teleport":play_facility_fx(d.id,d.service)
			continue
		if e.kind=="building_automatic_craft":
			play_facility_fx(d.id,"ball_press",d.item);continue
		if e.kind=="building_teleport":
			play_facility_fx(d.source,"teleport");play_facility_fx(d.destination,"teleport");continue
		if e.kind=="building_alarm":
			var position:=feet(world.pos(d.cell))
			if not animator.sounds_enabled or not effect_visible(position,32.0):continue
			var anchor:=Node2D.new();anchor.name="BuildingAlarmSound";actor_layer.add_child(anchor);anchor.position=position
			var player:=AudioStreamPlayer2D.new();player.name="ActionSound";player.volume_db=-18.0;player.max_distance=340.0;anchor.add_child(player)
			player.finished.connect(anchor.queue_free)
			if animator.play_sound(anchor,"building_alarm",1.0):
				anchor.set_meta("visual_extent",32.0);visual_transients.append(anchor)
			else:anchor.queue_free()
			continue
		if e.kind in ["z_power_released","z_power_settled","special_form_activated","special_form_visual_ended"] or e.kind=="battle_action" and d.has("max_conversion"):
			play_special_receipt(e,i)
			if e.kind!="battle_action":continue
		if not animator.particles_enabled:continue
		var mix:Dictionary={}; var material:Dictionary={}; var actual_form:="ball"; var at:=Vector2.ZERO; var stage:=""; var power:=1.0
		if e.kind=="battle_action" and d.get("effect")=="space" and d.get("rt",{}).has("space"):
			for end in ["from","to"]:
				var raw:=Model.Motor.unpack(d.rt.space[end]);var position:=Model.Entities.Heightfield.project(world,Vector3(raw.x,raw.y,0),Vector2(16,22))
				if not effect_visible(position,48.0): continue
				var portal:=Node2D.new(); portal.name="ReceiptVFX"; portal.set_meta("receipt_vfx",true); actor_layer.add_child(portal); portal.position=position
				portal.set_meta("depth_point",Vector3(raw.x,raw.y,0.0))
				animator.BattleVFX.sync(portal,animator,d.program,"self_space","space",Vector2.ZERO,48.0,Vector2.RIGHT,0,1.3,str(i)+end)
				if not portal.has_node("BattleVFX"): portal.queue_free()
				else:portal.set_meta("visual_extent",72.0);visual_transients.append(portal)
			continue
		elif e.kind in ["world_field_fused","skill_carrier_collision_fused"]:
			var center:=Model.Motor.unpack3(d.solution.center)
			at=Model.Entities.Heightfield.project(world,center,Vector2(16,22)); stage="fusion"; power=1.65
			for row in d.solution.get("chemistry",{}).get("sources",{}).values():
				for k in row: material[k]=int(material.get(k,0))+int(row[k])
			if not material.is_empty():
				mix=Model.Realtime.Program.Payload.Chemistry.impact_mix(material)
				actual_form=animator.BattleVFX.Semantics.material_form(material,"ball")
			if mix.is_empty():
				for source in d.sources:
					var p:Dictionary=source.get("paid",source.get("field",{}).get("paid",{})).get("program",{})
					for k in p.get("mix",{}): mix[k]=int(mix.get(k,0))+int(p.mix[k])
		elif e.kind=="world_field_pulse":
			var center:=world.WorldFields.center_at(d.field,int(d.frame),d.get("motion",[]))
			at=Model.Entities.Heightfield.project(world,center,Vector2(16,22)); stage="release"; power=0.9
			mix=d.field.paid.program.mix
			actual_form=str(d.field.paid.program.get("carrier","ball"))
		elif e.kind=="skill_material_contact" or (e.kind=="world_field_ended" and d.has("material")):
			var r:Dictionary=d if e.kind=="skill_material_contact" else d.material
			at=Model.Motor.unpack(r.at)+Vector2(16,22); stage="impact"; mix={r.element:100}; power=1.15
		elif e.kind=="skill_target_contact":
			var point:=Model.Motor.unpack(d.contact)
			at=Model.Entities.Heightfield.project(world,Vector3(point.x,point.y,0),Vector2(16,22));stage="impact";mix=d.program.mix;actual_form=d.program.carrier
		elif e.kind=="vegetation_burned":
			at=feet(world.pos(d.cell));stage="impact";mix={"FIRE":100};actual_form="cloud";power=0.75
		elif e.kind in ["surface_phase_change","surface_vent"]:
			at=feet(world.pos(d.cell));stage="impact";material={"steam":int(d.amount)};mix={"FIRE":50,"WATER":50};actual_form="cloud"
		if stage=="" or not effect_visible(at,48.0): continue
		var anchor:=Node2D.new(); anchor.name="ReceiptVFX"; anchor.set_meta("receipt_vfx",true); actor_layer.add_child(anchor); anchor.position=at
		if e.kind in ["world_field_fused","skill_carrier_collision_fused"]:anchor.set_meta("depth_point",Model.Motor.unpack3(d.solution.center))
		elif e.kind=="world_field_pulse":anchor.set_meta("depth_point",world.WorldFields.center_at(d.field,int(d.frame),d.get("motion",[])))
		animator.BattleVFX.sync(anchor,animator,{"mix":mix,"visual_materials":material,"visual_form":actual_form},actual_form,stage,Vector2.ZERO,48.0,Vector2.RIGHT,0,power,str(i))
		if not anchor.has_node("BattleVFX"): anchor.queue_free()
		else:anchor.set_meta("visual_extent",72.0);visual_transients.append(anchor)

func sync_body_skill_visual(node:Node2D,a:Dictionary,m:Dictionary)->void:
	var p:Dictionary=m.get("attack",{}).get("program",{})
	if m.get("phase")=="dash" and Model.Realtime.Program.melee(str(p.get("base",""))):
		var origin:=world.Motor.point(a)
		var age:int=int(m.age)
		if Model.Realtime.Combo.count(p.base)>0: age=mini(Model.Realtime.BodySkill.ACTIVE,Model.Realtime.Combo.local_age(age))
		var state:=Model.Realtime.BodySkill.program_state(a,p,origin,world.Motor.unpack(m.heading),age,m.attack.get("body_trace",{}))
		var offset:=Model.Entities.Heightfield.project_delta(world,Vector3(origin.x,origin.y,0),Vector3(state.point.x,state.point.y,0))
		node.set_meta("rt_visual_part",str(state.get("part","")))
		if m.has("air_heading"):
			var at:=world.Motor.point3(world,a)
			var air_state:=Model.Realtime.BodySkill.program_state(a,p,at,world.Motor.unpack3(m.air_heading),age,m.attack.get("body_trace",{}))
			node.set_meta("rt_visual_part",str(air_state.get("part","")))
			offset=Model.Entities.Heightfield.project_delta(world,at,Vector3(air_state.point))
		node.set_meta("rt_body_offset",offset)
	elif node.has_meta("rt_body_offset"): node.remove_meta("rt_body_offset")
	if not node.has_meta("rt_body_offset") and node.has_meta("rt_visual_part"): node.remove_meta("rt_visual_part")
	var session:Dictionary=world.duels.get(world.duel_of(a.uid),{})
	var buff:Dictionary=m.get("body_boost",{})
	node.set_meta("rt_boost_program",{"base":buff.move,"carrier":"self_boost","mix":buff.mix} if not buff.is_empty() and int(buff.until)>int(session.get("rt",{}).get("ticks",0)) else {})

func start_leaf_transfer(receipt:Dictionary)->void:
	var id:String=receipt.data.resource
	if leaf_transfers.has(id): finish_leaf_transfer(id)
	var from:Node2D=actors[receipt.uid]; var to:Node2D=actors[receipt.data.to]
	var s:Sprite2D
	if leaf_transfer_pool.is_empty():
		s=Sprite2D.new(); actor_layer.add_child(s)
	else: s=leaf_transfer_pool.pop_back()
	s.texture=plants[id].texture; s.scale=plants[id].scale; s.z_index=4
	s.rotation=0.0; s.modulate=Color.WHITE; s.show()
	var mouth:Vector2=from.to_global(animator.body.anchor(from.get_node("Sprite"),world.animals[receipt.uid],"mouth"))
	s.global_position=mouth
	leaf_transfers[id]={"sprite":s,"source":receipt.uid,"target":receipt.data.to,"origin":mouth,"age":0.0}
	for uid in [receipt.uid,receipt.data.to]: actors[uid].set_meta("leaf_in_transfer",true)
	plants[id].hide()
func finish_leaf_transfer(id:String)->void:
	if not leaf_transfers.has(id): return
	var f:Dictionary=leaf_transfers[id]
	for uid in [f.source,f.target]:
		if actors.has(uid): actors[uid].set_meta("leaf_in_transfer",false)
	if is_instance_valid(f.sprite):
		f.sprite.hide()
		f.sprite.rotation=0.0
		if leaf_transfer_pool.size()<8: leaf_transfer_pool.append(f.sprite)
		else: f.sprite.queue_free()
	leaf_transfers.erase(id)
	if plants.has(id) and world.resources.has(id):
		var r:Dictionary=world.resources[id]
		plants[id].visible=r.stock>0 and r.get("carrier","")=="" and render_region.has_point(world.pos(r.cell))
func animate_leaf_transfers(delta:float)->void:
	for id in leaf_transfers.keys():
		var f:Dictionary=leaf_transfers[id]; f.age=float(f.age)+delta
		if not actor_node_visible(f.target) or not actor_node_visible(f.source) or not world.resources.has(id): finish_leaf_transfer(id); continue
		var r:Dictionary=world.resources[id]; var target:Node2D=actors[f.target]
		var mouth:Vector2=target.to_global(animator.body.anchor(target.get_node("Sprite"),world.animals[f.target],"mouth"))
		var t:=clampf(float(f.age)/0.40,0,1)
		var end:=mouth
		if t>=1 and r.get("carrier","")=="":
			end=mouth.lerp(feet(world.pos(r.cell))+Vector2(0,-5),clampf((float(f.age)-0.40)/0.18,0,1))
		f.sprite.global_position=Vector2(f.origin).lerp(end,t)+Vector2(0,-9*sin(t*PI))
		f.sprite.rotation=0.4*sin(t*TAU); plants[id].hide()
		if f.age>=0.58: finish_leaf_transfer(id)

func sync_nests()->void:
	var active:Dictionary={}
	for id in (resource_scope_candidates().keys() if full_region_render() else tree_geometry.keys()):
		if not tree_geometry.has(id) or not world.resources.has(id):continue
		var r:Dictionary=world.resources[id]
		for n in world.Nests.entries(r):
			var key:String=n.id
			active[key]=true
			if not nest_views.has(key):
				var s:=Sprite2D.new(); s.texture=texture("grass_shelter"); s.hframes=4; s.vframes=4; s.frame=0
				s.z_index=1; actor_layer.add_child(s); nest_views[key]=s;native_decor_revision+=1
			var view:Sprite2D=nest_views[key]; var factor:float=tree_geometry[id].scale
			var before_cell:Vector2i=view.get_meta("native_world_cell",Vector2i(-1,-1))
			var before_anchor:Vector2=view.get_meta("native_world_anchor",Vector2.INF)
			var before_scale:Vector2=view.scale
			var before_tint:Color=view.modulate
			view.position=feet(world.pos(r.cell))+Vector2(0,-31.0*factor+9)
			if r.has("environment") and not r.environment.get("legacy_geometry",false):
				var slot:int=clampi(int(n.get("slot",0)),0,maxi(0,Model.Entities.tree_slots(r)-1))
				if world.animals.has(n.egg): slot=world.branch_slot(world.animals[n.egg])
				var anchor:=Model.Entities.branch_anchor(r,slot)
				view.position=feet(world.pos(r.cell))+Vector2(anchor.x,-anchor.y+7.0)
			view.scale=Vector2.ONE*(0.55+0.30*sqrt(float(n.materials)/4.0))
			view.modulate=Color(1,1,1,minf(1.0,0.60+0.40*float(n.materials)/4.0))
			var nest_cell:Vector2i=world.pos(r.cell)
			view.set_meta("native_world_cell",nest_cell)
			view.set_meta("native_world_anchor",view.position-feet(nest_cell))
			view.set_meta("native_world_target",{"nest":key,"cell":nest_cell})
			view.set_meta("depth_target",{"nest":key,"cell":nest_cell})
			if before_cell!=view.get_meta("native_world_cell",Vector2i(-1,-1)) or before_anchor!=view.get_meta("native_world_anchor",Vector2.INF) or before_scale!=view.scale or before_tint!=view.modulate:native_decor_revision+=1
	for id in nest_views.keys():
		if not active.has(id): nest_views[id].queue_free(); nest_views.erase(id);native_decor_revision+=1

func make_hud() -> void:
	var canvas:=CanvasLayer.new(); add_child(canvas); hud_canvas=canvas
	var panel:=PanelContainer.new(); panel.position=Vector2(10,10); canvas.add_child(panel)
	var v:=VBoxContainer.new(); panel.add_child(v)
	hud=Label.new(); hud.add_theme_font_size_override("font_size",17); v.add_child(hud)
	detail=Label.new(); detail.add_theme_font_size_override("font_size",15); v.add_child(detail)
	var controls:=Label.new(); controls.text="WASD移动 · Z观察/出入口 · B邀约切磋 · R建议特训 · Shift+R换配方\nH隐藏界面" if embedded else "WASD移动 · Z观察 · B邀约切磋 · R建议特训 · Shift+R换配方 · H隐藏界面 · 空格暂停 · 1/2/3速度"; controls.add_theme_font_size_override("font_size",14); v.add_child(controls)
	inspector=Inspector.new(); canvas.add_child(inspector)
	if embedded:
		panel.hide();inspector.hide()
		inspector.add_theme_stylebox_override("panel",preload("res://runtime/ecology/ecology_player_ui.gd").skin(true))

func update_hud() -> void:
	if hud==null: return
	if embedded and not formal_inspect_open:
		inspector.hide();return
	var counts:Dictionary={"CATERPIE":0,"METAPOD":0,"BUTTERFREE":0,"PIDGEY":0,"PIDGEOTTO":0,"PIDGEOT":0,"RATTATA":0,"RATICATE":0,"egg":0}
	for a in world.animals.values():
		if a.alive:
			var key:String="egg" if a.is_egg else a.species_id
			counts[key]=int(counts.get(key,0))+1
	hud.text=("%s · 第%d日 %02d:%02d\n绿毛虫 %d  铁甲蛹 %d  巴大蝶 %d  蛋 %d\n食叶 %d · 花蜜 %d · 授粉 %d · 进化 %d")%[region_name if embedded else "林地生态实验区",world.minute/1440+1,world.minute%1440/60,world.minute%60,counts.CATERPIE,counts.METAPOD,counts.BUTTERFREE,counts.egg,world.totals.leaf_eaten,world.totals.nectar_eaten,world.totals.pollinations,world.totals.evolutions]
	if embedded: hud.text+="\n目标 ×%d | 实际 ×%.2f | 待计算 %.1fs [1/4/2/3/T]"%[int(embedded_speed),embedded_actual_speed,embedded_clock_debt]
	if counts.PIDGEY+counts.PIDGEOTTO+counts.PIDGEOT>0: hud.text+="\n波波 %d · 比比鸟 %d · 大比鸟 %d · 种子 %d"%[counts.PIDGEY,counts.PIDGEOTTO,counts.PIDGEOT,world.totals.get("seed_eaten",0)]
	if world.rodent_family_enabled: hud.text+="\n小拉达 %d · 拉达 %d · 洞穴 %d"%[counts.RATTATA,counts.RATICATE,world.caves.size()]
	var additional:Array[String]=[]
	for id in counts:
		if id!="egg" and not NAMES.has(id) and counts[id]>0: additional.append("%s %d"%[world.Profiles.name_of(id),counts[id]])
	if world.kanto_test_profile:
		var living:=0; var species_count:=0
		for id in counts:
			if id!="egg" and counts[id]>0: living+=int(counts[id]); species_count+=1
		hud.text+="\n全区活体 %d · 物种 %d · 地图 %d×%d"%[living,species_count,world.map_width,world.map_height]
	elif not additional.is_empty(): hud.text+="\n"+"  ".join(additional)

	hud.text+="\n共同玩耍 %d 次 · %d 分钟"%[world.totals.play_sessions,world.totals.play_minutes]
	hud.text+="\n切磋进行中 %d · 完成 %d"%[world.duels.size(),world.totals.get("spar_completed",0)]
	if world.minute<=notice_until and interaction_notice!="": hud.text+="\n"+interaction_notice
	if save_blocked: hud.text+="\n存档异常：已保护旧文件"
	elif save_queue!=null and save_queue.submitted!=save_queue.committed: hud.text+=" · 保存中"
	if world.animals.has(selected):
		var a:Dictionary=world.animals[selected]
		if a.is_egg:
			detail.text="观察中：精灵蛋 · 孵化剩余 %d 分钟"%maxi(0,world.Reproduction.incubation(a)-int(a.stage_age))
			inspector.hide();return
		var social_actions:Dictionary={"seek_play":"寻找玩伴","play_crawl":"同伴嬉戏","play_flight":"结伴飞舞","groom":"清洁身体","game_ready":"准备游戏","game_search":"寻找藏身伙伴","game_found":"游戏欢庆","race_run":"地面竞速","race_fly":"飞行竞速"}
		social_actions["eat_seed"]="啄食种子"; social_actions["feed_chick"]="喂养幼鸟"
		social_actions.merge({"bank_turn":"侧翼转向","preen":"梳理羽毛","dust_bath":"沙浴","beak_rub":"磨喙","chick_beg":"幼鸟索食","alarm_call":"警戒鸣叫","nest_guard":"护巢","glide":"滑翔","dive":"俯冲","pull_up":"拉升","formation_fly":"结队飞行"},true)
		var battle_names:Dictionary={"lunge":"撞击","bite":"虫咬","gust":"起风","guard":"变硬","silk_cast":"吐丝招式","knockdown":"失去战斗能力","hurt":"受击","dead":"死亡"}
		var action:String=battle_names.get(a.activity,social_actions.get(a.activity,Animator.Actions.TASK_NAMES.get(a.activity,ACTIONS.get(a.activity,a.activity))))
		if world.Defense.active(a):
			action={"hidden":"避险藏身","flee":"逃离威胁","counter":"自卫反击"}.get(a.defense.phase,action)
		if not a.alive: action="尸体（逐渐衰败）"
		elif a.hp==0: action="失去战斗能力（尚存活）"
		detail.text="观察中：%s · %s"%[world.Profiles.name_of(a.species_id),action]
		detail.text+="\nG：无差别攻击（"+("开启" if world.rampage_ids.has(a.uid) else "关闭")+"）"
		if world.environment_enabled:
			detail.text+="\n体温 %.1f°C · 环境 %.1f°C"%[float(a.get("body_temperature",Model.Entities.Thermal.optimum(a))),Model.Entities.Thermal.ambient(world,a)]
		if a.has("skill_research"):
			var research:Dictionary=a.skill_research
			detail.text+="\n%s · 实际命中 %d/%d · %s"%[Model.Realtime.Program.describe(research.recipe),mini(int(research.hits),Model.Realtime.Program.MASTERY_HITS),Model.Realtime.Program.MASTERY_HITS,"已装备" if research.equipped else "可装备" if research.hits>=Model.Realtime.Program.MASTERY_HITS else "研究中"]
			detail.text+=" · 配方%d · 实测表现格%d"%[Model.Realtime.Program.records(a).size(),Model.Realtime.Program.observed_archive(world,a).size()]
		inspector.show_actor(world,a,world.Profiles.name_of(a.species_id),action)
		if embedded and not formal_inspect_open:inspector.hide()
	elif world.resources.has(selected):
		inspector.hide()
		var r:Dictionary=world.resources[selected]; detail.text="%s · 储量 %d/%d · 栖息 %d"%[{"tree":"树木/叶片","flower":"花朵/花蜜","water":"水域","grass":"草丛","shrub":"灌木与果丛","dust":"沙浴地","leaf":"落叶","seed":"种子食源","rock":"岩石"}.get(r.kind,r.kind),r.stock,r.capacity,r.occupants.size()]
		if r.has("environment"):
			var data:Dictionary=r.environment
			detail.text+="\n健康 %.0f%% · 体型 %.2f · 树龄/株龄 %d日"%[data.health,data.size,int(data.age/1440)]
			if r.kind=="tree": detail.text+="\n%s · 高度 %.0f · 枝位 %d"%[Model.Entities.stage(r),Model.Entities.height(r),Model.Entities.tree_slots(r)]
			if r.kind=="water": detail.text+="\n水域 %d格 · 连通池塘/河流 · 浅/深水"%data.area
			if r.kind in ["tree","grass","shrub","flower"]:
				var soil:Dictionary=Model.Entities.soil_at(world,world.pos(r.cell))
				detail.text+="\n根部土壤水分 %d · 肥力 %d"%[soil.moisture,soil.fertility]
			var goods:Array=[]
			for name in data.products:
				if int(data.products[name])>0: goods.append("%s %d"%[{"branch":"树枝","wood":"木材","fruit":"果实","stone":"石料","pollen":"花粉","seed":"种子"}.get(name,name),data.products[name]])
			if not goods.is_empty(): detail.text+="\n"+", ".join(goods)
		if r.kind in ["grass","shrub"]: detail.text+="\n避险容量：%d/1 · %s"%[0 if world.Defense.occupant(world,r.id)=="" else 1,"空闲" if world.Defense.occupant(world,r.id)=="" else "有精灵藏身"]
		for n in world.Nests.entries(r): detail.text+="\n巢穴 %s：材料 %d · %s"%[str(n.get("slot",0)),n.materials,"孵化中" if n.egg!="" else "空巢"]
		if r.kind=="tree" and world.size_variation_enabled:
			var load_kg:=0.0
			for uid in r.occupants:
				if world.animals.has(uid): load_kg+=world.SpatialMotion.branch_weight(world,world.animals[uid])
			detail.text+="\n承重（含进化预留）：%.1f / %.1f kg"%[load_kg,world.SpatialMotion.tree_capacity(r)]
	else: inspector.hide(); detail.text="观察附近的宝可梦、树木、花朵或水体"

func commit() -> void:
	if save_enabled and not save_blocked and save_queue!=null:
		save_queue.enqueue({"ecology":world.snapshot(),"player":world.xy(player_cell)})

func _exit_tree() -> void:
	if save_queue!=null: save_queue.drain()

func advance() -> void:
	world.tick(); sync_actors(); commit()

func _process(delta:float) -> void:
	if not render_ready: return
	if is_instance_valid(cave_inspection): cave_inspection.sync(delta)
	if save_queue!=null:
		save_queue.poll()
		if save_queue.failed: save_blocked=true
		var pending_now:bool=save_queue.submitted!=save_queue.committed
		if pending_now!=save_status_pending: save_status_pending=pending_now; update_hud()
	var research_ready:bool=true
	if not embedded:research_ready=pump_research_action(2000)
	if simulation_enabled and not paused and research_ready:
		if world.realtime_combat_enabled:
			var flags:=world.advance_realtime(delta)
			if flags!=0: sync_actors(); commit()
		else:
			time_accum+=delta
			if time_accum>=seconds_per_tick: time_accum-=seconds_per_tick; advance()
	sync_realtime_actors()
	animation_time+=delta
	animate_actors(0.0 if paused else delta)
	move_player(delta)
	update_tree_occlusion(delta)

func embedded_visual_tick(delta:float)->void:
	var profile:=view_profile_stamp()
	if not streaming():
		refresh_actor_visibility(); sync_realtime_actors(); animate_actors(delta); update_tree_occlusion(delta); return
	visibility_elapsed+=delta; field_elapsed+=delta
	var pose_pending:=pending_region_pose
	pending_region_pose=false
	if pose_pending:
		# Admission and projection use the same new camera envelope.
		# No intermediate old-section projection or second scope pass.
		var sections_refreshed:=refresh_sections(false)
		apply_orbit_pose(true,sections_refreshed)
		last_visibility_rect=camera_cells(128.0);visibility_elapsed=0.0
		refresh_actor_visibility()
	elif visibility_elapsed>=0.12 or not last_visibility_rect.has_area():
		last_visibility_rect=camera_cells(128.0);visibility_elapsed=0.0
		refresh_sections();refresh_actor_visibility()
	elif orbit_visibility_pending:refresh_actor_visibility()
	orbit_visibility_pending=false
	profile=view_profile_stage("visual_visibility",profile)
	update_resource_scope()
	profile=view_profile_stage("visual_scope",profile)
	sync_waterfall_visibility()
	profile=view_profile_stage("visual_waterfall",profile)
	var fields_due:=field_elapsed>=1.0/30.0
	if fields_due: field_elapsed=0.0
	sync_realtime_actors(fields_due)
	profile=view_profile_stage("visual_realtime",profile)
	animate_actors(delta); update_tree_occlusion(delta)
	profile=view_profile_stage("visual_animation",profile)
	if orbit_active():sync_orbit_mesh();orbit_depth_actors()
	view_profile_stage("visual_mesh",profile)

func admit_tree_dynamic(id:String)->void:
	# The static row relinquishes its one GPU slot on this very receipt.
	# Reuse its original donor for bending/fading; the depth owner releases
	# the resident row before submitting the transparent dynamic billboard.
	if not plants.has(id) or not world.resources.has(id):return
	var node:Node2D=plants[id].get_parent()
	admit_resource(id)
	node.position=feet(world.pos(world.resources[id].cell))
	if tree_geometry.has(id):tree_geometry[id].root=node.position
	node.show();resource_admitted[id]=true;resource_gpu_dirty[id]=true

func update_tree_occlusion(delta:float,focus:Vector2=Vector2.INF) -> void:
	if focus==Vector2.INF:focus=player.position
	var area:=camera_pixel_rect()
	var ids:Dictionary={}
	for id in (resource_draw_ids() if full_region_render() else tree_geometry.keys()):ids[id]=true
	if full_region_render() and is_instance_valid(native_depth_owner) and native_depth_owner.resident_auto_scope_active():
		# Include physically nearby native trees even while their Canvas donor
		# is parked. Only the existing indexed vicinity can fade against the
		# player, and fading trees remain tracked until fully opaque again.
		for id in world.indexed_resource_ids("tree",world.player_obstacle,8):ids[id]=true
	for id in tree_fade_ids:ids[id]=true
	for id in ids:
		if not tree_geometry.has(id) or not plants.has(id) or not world.resources.has(id):tree_fade_ids.erase(id);continue
		var s:Sprite2D=plants[id];var node:Node2D=s.get_parent()
		var resident:bool=is_instance_valid(native_depth_owner) and native_depth_owner.resident_resource_ids.has(id)
		if not node.visible and not resident and not tree_fade_ids.has(id):continue
		var geo:Dictionary=tree_geometry[id]
		var root_pos:Vector2=feet(world.pos(world.resources[id].cell)) if resident else geo.root
		var relative:=focus-root_pos
		var behind:=relative.y<0 and relative.y>-float(geo.height)*0.92 and absf(relative.x)<float(geo.width)*0.45
		var on_screen:bool=area.intersects(Rect2(root_pos-Vector2(float(geo.width)*0.5,float(geo.height)),Vector2(float(geo.width),float(geo.height))))
		var next_alpha:float=move_toward(s.modulate.a,0.38 if behind and on_screen else 1.0,delta*5.0)
		if s.modulate.a==next_alpha:continue
		s.modulate.a=next_alpha;resource_gpu_dirty[id]=true
		if next_alpha<0.99999:
			tree_fade_ids[id]=true
			if resident:admit_tree_dynamic(id)
		else:tree_fade_ids.erase(id)

func animate_actors(delta:float) -> void:
	update_local_effects()
	var area:=camera_pixel_rect()
	if not is_instance_valid(influence_overlay) and selected!="" and actors.has(selected):
		influence_overlay=InfluenceOverlay.new();add_child(influence_overlay);move_child(influence_overlay,actor_layer.get_index())
	if is_instance_valid(influence_overlay):
		influence_overlay.update_selection(world,selected if actors.has(selected) and actors[selected].visible else "")
	animation_calls_last=0
	for uid in actors.keys():
		if not world.animals.has(uid): release_actor(uid); continue
		var a:Dictionary=world.animals[uid]
		var node:Node2D=actors[uid]
		if not world.visible_body(a): release_actor(uid); continue
		var projected:=node.position-Vector2(0,float(node.get_meta("physical_height",0.0)))
		if not area.intersects(VisualScope.body_rect(world,a,projected)):
			release_actor(uid);continue
		node.visible=true
		var near:=true
		animation_calls_last+=1
		var seat:=ConstructView.seat(world,node,a,field_views)
		if seat!=Vector2.ZERO:node.set_meta("construct_seat",seat)
		elif node.has_meta("construct_seat"):node.remove_meta("construct_seat")
		var visual_actor:Dictionary=a
		if Model.Entities.Heightfield.view_turn(world)!=0:
			visual_actor=a.duplicate(false);visual_actor.direction=Model.Entities.Heightfield.view_facing(world,int(a.direction))
		animator.visual_world=world
		animator.update(node,visual_actor,delta,1.0,near)
		if node.has_meta("custody_reveal"):
			var f:=clampf((float(Time.get_ticks_msec()-int(node.get_meta("custody_reveal")))-200.0)/280.0,0.0,1.0)
			var s:Sprite2D=node.get_node("Sprite")
			s.scale*=maxf(0.05,f);s.modulate.a*=f
			if f>=1.0:node.remove_meta("custody_reveal")
		if Model.Entities.Thermal.submerged(world,a):
			node.get_node("Sprite").modulate=Color(0.54,0.77,0.91,0.35)
		if not a.alive:
			var left:float=clampf(float(a.get("corpse_until",world.minute)-world.minute)/720.0,0,1)
			node.get_node("Sprite").modulate=Color(0.72,0.73,0.66,0.45+0.55*left)
		# A moving/fighting body immediately wins over visual suppression.
		if uid==capture_hidden_uid and projected.distance_to(capture_hidden_at)<48.0 and world.duel_of(uid)=="" and not a.has("rt_walk") and not a.has("rt_space"):
			node.visible=false
	for id in resource_reactions.keys():
		resource_gpu_dirty[id]=true
		var left:float=maxf(0.0,float(resource_reactions[id])-delta)
		resource_reactions[id]=left
		if plants.has(id) and world.resources.has(id):
			if world.resources[id].kind=="tree" and is_instance_valid(native_depth_owner) and native_depth_owner.resident_resource_ids.has(id):
				var tree_p:Vector2i=world.pos(world.resources[id].cell)
				if camera_pixel_rect().has_point(feet(tree_p)):admit_tree_dynamic(id)
			var p:Sprite2D=plants[id]
			if not effect_visible(p.global_position,48.0):
				var shake:Variant=p.get_meta("visual_shake") if p.has_meta("visual_shake") else null
				if shake is Tween and shake.is_running():shake.kill()
				if world.resources[id].kind=="leaf":p.position.y=-5.0
				p.rotation=0.0
				if p.material is ShaderMaterial and p.material.shader==Canopy:
					if not idle_canopy_materials.values().has(p.material):p.material.set_shader_parameter("bend",0.0)
					restore_idle_canopy(p)
				resource_reactions.erase(id);continue
			if world.resources[id].kind=="tree":
				p.rotation=0.0
				var canopy:=p.material as ShaderMaterial
				if canopy!=null:
					if idle_canopy_materials.values().has(canopy):
						canopy=canopy.duplicate() as ShaderMaterial;p.material=canopy
					canopy.set_shader_parameter("bend",sin(left*TAU*5.0)*left*0.035)
			else: p.rotation=sin(left*TAU*5.0)*left*0.11
			if world.resources[id].kind=="leaf":
				p.position.y=-5-absf(sin(left*TAU*3))*left*20.0; p.rotation=sin(left*TAU*4)*left*1.4
			if left<=0:
				if world.resources.has(id) and world.resources[id].kind=="tree":restore_idle_canopy(plants[id])
				resource_reactions.erase(id)
	animate_leaf_transfers(delta)

func move_player(delta:float) -> void:
	if walking:
		walk_elapsed+=delta
		var progress:=minf(1.0,walk_elapsed/WALK_SECONDS)
		player.position=walk_from.lerp(walk_to,progress)
		player.frame_coords=Vector2i([1,2,3,0][int(progress*3.99)],int(facing)/2-1)
		if progress<1.0: return
		player_cell=walk_cell; walking=false; world.player_obstacle=player_cell; world.player_previous=Vector2i(-1,-1); refresh_actor_visibility(); commit()
	var d:=Vector2i.ZERO
	if Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S): d=Vector2i(0,1); facing=2
	elif Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W): d=Vector2i(0,-1); facing=8
	elif Input.is_action_pressed("ui_left") or Input.is_physical_key_pressed(KEY_A): d=Vector2i(-1,0); facing=4
	elif Input.is_action_pressed("ui_right") or Input.is_physical_key_pressed(KEY_D): d=Vector2i(1,0); facing=6
	if d!=Vector2i.ZERO:
		player.frame_coords=Vector2i(0,int(facing)/2-1)
		if world.walkable(player_cell+d) and world.SpatialMotion.player_clear(world,player_cell,player_cell+d):
			world.player_previous=player_cell; world.player_obstacle=player_cell+d
			world.notice_player_step(player_cell,player_cell+d)
			walk_from=player.position; walk_cell=player_cell+d; walk_to=feet(walk_cell); walk_elapsed=0.0; walking=true
	else: player.frame_coords=Vector2i(0,int(facing)/2-1)

func _unhandled_key_input(e:InputEvent) -> void:
	if not e is InputEventKey or not e.pressed or e.echo: return
	match e.keycode:
		KEY_H: hud_canvas.visible=not hud_canvas.visible
		KEY_SPACE: paused=not paused
		KEY_1: seconds_per_tick=0.8
		KEY_2: seconds_per_tick=0.25
		KEY_3: seconds_per_tick=0.07
		KEY_ESCAPE: commit(); get_tree().quit()
		KEY_Z:
			inspect_at(player_cell)
		KEY_B:
			request_spar(player_cell)
		KEY_G:
			if not embedded: request_rampage(player_cell)
		KEY_R:
			if e.ctrl_pressed: request_research_editor(player_cell)
			else: request_research(player_cell,e.shift_pressed)

func request_rampage(at:Vector2i,mouse_selected:bool=false)->bool:
	var a:Dictionary=world.animals.get(selected,{})
	var displayed:bool=actors.has(selected) and is_instance_valid(actors[selected]) and actors[selected].is_visible_in_tree()
	if a.is_empty() or (not world.rampage_ids.has(a.uid) and (not world.visible_body(a) or (not displayed if mouse_selected else world.distance(at,world.pos(a.cell))>4))):
		interaction_notice="请左键选中画面内的宝可梦，再按 G 切换狂暴模式"
		notice_until=world.minute+20; update_hud(); return false
	var enabled:=not world.rampage_ids.has(a.uid)
	if not Model.Rampage.toggle(world,a.uid,enabled):
		interaction_notice="当前个体无法启动攻击模式"
		notice_until=world.minute+20; update_hud(); return false
	interaction_notice="%s：%s"%[world.Profiles.name_of(a.species_id),Model.Rampage.status(world,a) if enabled else "狂暴关闭（G 再开启）"]
	notice_until=world.minute+20; update_hud(); return true

func research_notice(message:String)->void:
	interaction_notice=message;notice_until=world.minute+20;update_hud()
func research_access(a:Dictionary,at:Vector2i)->String:
	if not world.realtime_combat_enabled:return "当前地图未启用技能研发"
	if a.is_empty() or not a.get("alive",false) or a.get("is_egg",false):return "请选择存活的非蛋宝可梦"
	# Owned stored partners can be inspected without forcing a release.
	if world.Trainer.owned(a,world.Trainer.PLAYER) and world.Trainer.contained(a):return ""
	if world.distance(at,world.pos(a.cell))>4 or not world.visible_body(a) or a.has("underground"):return "请靠近附近可见的宝可梦"
	return ""
func request_research_editor(at:Vector2i)->void:
	var a:Dictionary=world.animals.get(selected,{})
	var reason:=research_access(a,at)
	if reason!="":
		if is_instance_valid(skill_editor):skill_editor.hide()
		research_notice(reason);return
	if not is_instance_valid(skill_editor):
		skill_editor=SkillEditor.new(); add_child(skill_editor)
		skill_editor.recipe_submitted.connect(submit_skill_recipe)
		skill_editor.chain_submitted.connect(submit_skill_chain)
	skill_editor.open_for(world,a)

func submit_skill_recipe(recipe:Dictionary)->void:
	queue_research_action("recipe",recipe)

func submit_skill_chain(plan:Dictionary)->void:
	queue_research_action("chain",plan)

func queue_research_action(kind:String,data:Dictionary)->void:
	if not is_instance_valid(skill_editor) or skill_editor.world!=world:return
	var a:Dictionary=skill_editor.actor
	if not world.animals.has(a.get("uid","")) or not is_same(world.animals[a.uid],a):
		research_notice("原研发对象已离开");return
	if not research_pending.is_empty():
		research_notice("已有研发提交正在等待结算");return
	research_pending={"kind":kind,"data":data.duplicate(true),"uid":a.uid,"world":world.get_instance_id(),"actor":a}
	if world.biology_pending():research_notice("研发已接收，将在当前生态结算结束后提交")
	else:pump_research_action(0)

func pump_research_action(budget_usec:int)->bool:
	if research_pending.is_empty():return true
	var q:Dictionary=research_pending
	if q.world!=world.get_instance_id() or not world.animals.has(q.uid) or not is_same(world.animals[q.uid],q.actor):
		research_pending={};research_notice("研发已取消：对象已离开");return true
	if save_blocked:
		research_pending={};research_notice("存档保护中：可查看草稿，暂不提交");return true
	if world.biology_pending():
		if budget_usec<=0 or not world.advance_biology(budget_usec):return false
	research_pending={}
	if not world.animals.has(q.uid) or not is_same(world.animals[q.uid],q.actor):
		research_notice("研发已取消：对象在结算中离开");return true
	var a:Dictionary=world.animals[q.uid]
	var at:Vector2i=world.player_obstacle if embedded else player_cell
	var reason:=research_access(a,at)
	if reason=="" and world.duel_of(a.uid)!="":reason="战斗结束后才能提交研发"
	if reason=="" and a.hp<=0:reason="目标失去行动能力，请先治疗"
	if reason=="" and not world.Trainer.owned(a,world.Trainer.PLAYER) and Model.Realtime.Traits.curiosity(a)<40:reason="目标暂时不愿接受研发建议"
	if reason!="":research_notice(reason);return true
	var ok:=false
	match q.kind:
		"recipe":ok=Model.Realtime.Program.configure(world,a,q.data)
		"chain":ok=Model.Realtime.Program.configure_chain(world,a,q.data)
		"equip":ok=Model.Realtime.Program.equip(world,a,true)
	if ok:
		research_notice("接受配方研究："+Model.Realtime.Program.describe(q.data) if q.kind=="recipe" else "已设置技能链" if q.kind=="chain" else "已装备研究招式")
		commit();skill_changed.emit()
		if is_instance_valid(skill_editor) and skill_editor.visible and is_same(skill_editor.actor,a):skill_editor.refresh()
	else:research_notice("未提交：配方不合法、尚未掌握或研发档案已满")
	return true

func request_research(at:Vector2i,cycle:bool=false)->bool:
	var changed:=false
	var a:Dictionary=world.animals.get(selected,{})
	if not world.realtime_combat_enabled:
		interaction_notice="即时技能候选尚未启用。"
	elif a.is_empty() or world.distance(at,world.pos(a.cell))>4 or a.has("underground") or not world.visible_body(a) or not a.alive or a.hp<=0:
		interaction_notice="请先观察附近可行动的宝可梦。"
	elif not Model.Combat.eligible(world,a):
		interaction_notice="当前不适合研究或更换技能，先休息。"
	elif cycle:
		var options:=Model.Realtime.Program.candidates(world,a)
		if not options.is_empty():
			var next:=0
			for i in range(options.size()):
				if a.has("skill_research") and Model.Realtime.Program.same_recipe(a.skill_research.recipe,options[i]): next=(i+1)%options.size(); break
			changed=Model.Realtime.Program.configure(world,a,Model.Realtime.Program.graph_for(options[next]))
			interaction_notice="选择研究："+Model.Realtime.Program.describe(options[next]) if changed else "暂时不能切换。"
		else: interaction_notice="没有已掌握的候选技术。"
	elif a.has("skill_research"):
		var r:Dictionary=a.skill_research
		if r.hits>=Model.Realtime.Program.MASTERY_HITS:
			changed=Model.Realtime.Program.equip(world,a,not r.equipped)
			interaction_notice=("已装备："+Model.Realtime.Program.describe(r.recipe)) if r.equipped else "恢复原版撞击。"
		else: interaction_notice="仍需真实友好切磋的命中经历；重复按键不会增加熟练度。"
	else:
		var options:=Model.Realtime.Program.candidates(world,a)
		if options.is_empty(): interaction_notice="尚未学会可融合的属性技术。"
		elif Model.Realtime.Traits.curiosity(a)<40: interaction_notice="这只宝可梦暂时没有研究兴趣。"
		else:
			changed=Model.Realtime.Program.configure(world,a,Model.Realtime.Program.graph_for(options[0]))
			interaction_notice="接受研究建议："+Model.Realtime.Program.describe(options[0]) if changed else "暂未接受研究建议。"
	notice_until=world.minute+20; update_hud()
	if changed: commit()
	return changed

func request_spar(at:Vector2i)->bool:
	world.player_obstacle=at
	var accepted:bool=Model.Combat.request_near(world,at)
	interaction_notice="两只精灵接受邀请，正在集合。" if accepted else "附近没有双方愿意且适合切磋的精灵。"
	notice_until=world.minute+20
	update_hud()
	if accepted: sync_actors(); commit()
	return accepted

func inspect_at(at:Vector2i)->bool:
	if is_instance_valid(cave_inspection_panel):
		close_burrow()
		interaction_notice=""; update_hud(); return true
	# Exact selected habitat takes priority over a nearby cave entrance.
	var habitat:Dictionary=world.resources.get(world.resource_at(at),{})
	if Model.Entities.Berries.is_plant(habitat) or habitat.get("kind")=="berry":
		var berry:Dictionary=Model.Entities.Berries.rows()[Model.Entities.Berries.id_of(habitat)]
		var stock:int=int(habitat.environment.products.fruit) if Model.Entities.Berries.is_plant(habitat) else int(habitat.stock)
		if berry.get("apricorn",false):
			selected="";interaction_notice="%s | %d | 制球材料"%[berry.item.real_name,stock];notice_until=world.minute+20;update_hud();return true
		selected="";interaction_notice="%s · 果实 %d · 单果营养 %.1f · 水分 %.1f"%[berry.item.real_name,stock,berry.nutrition,berry.hydration];notice_until=world.minute+20;update_hud();return true
	if habitat.get("kind") in Model.Entities.Next.KINDS and habitat.kind!="hollow":
		selected=""; interaction_notice="%s · 存量 %d/%d · 状态 %.0f"%[Model.Entities.Next.LABEL[habitat.kind],habitat.stock,habitat.capacity,habitat.environment.health]; notice_until=world.minute+20; update_hud(); return true
	for c in world.caves.values():
		for e in c.portals:
			if world.distance(at,world.pos(e.surface))>1: continue
			var count:=0
			for a in world.animals.values():
				if a.alive and a.get("underground",{}).get("cave","")==c.id: count+=1
			selected=""; interaction_notice="%s · 通道及房间 %d格 · 洞内精灵 %d · 储粮 %d"%["天然山洞" if c.kind=="mountain" else "树洞" if c.kind=="hollow" else "地下巢穴",c.tiles.size(),count,c.cache.size()]
			if c.kind in ["burrow","hollow"]: inspect_burrow(c)
			notice_until=world.minute+20; update_hud(); return true
	var meat_info:String=MeatView.describe_at(world,"",at,1)
	if meat_info!="":
		selected=""; interaction_notice=meat_info; notice_until=world.minute+20; update_hud(); return true
	var resource:Dictionary=world.resources.get(world.resource_at(at),{})
	if resource.get("kind") in Model.Entities.Next.KINDS:
		selected=""; interaction_notice="%s · 存量 %d/%d · 状态 %.0f"%[Model.Entities.Next.LABEL[resource.kind],resource.stock,resource.capacity,resource.environment.health]; notice_until=world.minute+20; update_hud(); return true
	if resource.get("kind") in Model.Entities.More.KINDS:
		selected=""; interaction_notice="%s · 存量 %d/%d · 状态 %.0f"%[Model.Entities.More.LABEL[resource.kind],resource.stock,resource.capacity,resource.environment.health]; notice_until=world.minute+20; update_hud(); return true
	selected=""; var best:=5
	if world.environment_enabled and world.resource_at(at)=="" and world.walkable(at):
		var soil:Dictionary=Model.Entities.soil_at(world,at)
		if not soil.is_empty():
			interaction_notice="土壤 · %s · 水分%d · 肥力%d · 压实%d"%[{"loam":"壤土","clay":"黏土","sand":"沙土"}.get(soil.type,soil.type),soil.moisture,soil.fertility,soil.compaction]; notice_until=world.minute+10
	for a in world.animals.values():
		if not world.visible_body(a): continue
		if not world.Defense.detectable(world,at,a): continue
		var n:=world.distance(at,world.pos(a.cell))
		if n<best: best=n; selected=a.uid
	if selected=="":
		for r in world.resources.values():
			for p in world.available_cells(r,false):
				var n:=world.distance(at,p)
				if n<best: best=n; selected=r.id
	update_hud(); return selected!=""

func close_burrow()->void:
	if is_instance_valid(cave_inspection_panel): cave_inspection_panel.hide(); cave_inspection_panel.queue_free()
	cave_inspection_panel=null; cave_inspection=null
	for control in cave_hidden_controls:
		if is_instance_valid(control): control.show()
	cave_hidden_controls.clear()
func inspect_burrow(c:Dictionary)->void:
	if is_instance_valid(cave_inspection_panel): close_burrow()
	var view=load("res://runtime/ecology/ecology_cave_view.gd").new()
	if not view.configure(world,c.id): view.free(); return
	for child in hud_canvas.get_children():
		if child is Control and child.visible:
			cave_hidden_controls.append(child); child.hide()
	var panel:=PanelContainer.new(); hud_canvas.add_child(panel)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("242820")
	style.content_margin_left=12; style.content_margin_right=12; style.content_margin_top=10; style.content_margin_bottom=10
	panel.add_theme_stylebox_override("panel",style)
	var v:=VBoxContainer.new(); panel.add_child(v)
	var title:=Label.new(); title.text=("树洞剖面" if c.kind=="hollow" else "地下巢穴剖面")+(" · 实时观察 · E关闭" if embedded else " · 实时观察 · Z关闭")
	v.add_child(title)
	var info:=Label.new(); info.text="实际洞室与通道 %d 格 · 出入口 %d 处"%[c.tiles.size(),c.portals.size()]
	v.add_child(info)
	var viewport_size:Vector2=get_viewport_rect().size
	var scale_factor:float=minf(0.9,minf((viewport_size.x-80.0)/(float(c.size[0])*32.0),(viewport_size.y-144.0)/(float(c.size[1])*32.0)))
	scale_factor=maxf(0.2,scale_factor)
	var holder:=Control.new(); holder.custom_minimum_size=Vector2(float(c.size[0])*32.0,float(c.size[1])*32.0)*scale_factor
	v.add_child(holder); holder.add_child(view); view.scale=Vector2.ONE*scale_factor
	panel.position=(viewport_size-Vector2(holder.custom_minimum_size.x+24.0,holder.custom_minimum_size.y+64.0))*0.5
	cave_inspection=view; cave_inspection_panel=panel
	view.sync(0.0)
