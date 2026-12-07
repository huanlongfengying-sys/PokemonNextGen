extends Node2D
## Independent map slice, using original asset pixels. No storyline or party activation.
const Model = preload("res://runtime/ecology/caterpie_world.gd")
const Save = preload("res://runtime/realtime_save.gd")
const SaveQueue = preload("res://runtime/ecology/ecology_save_queue.gd")
const Inspector = preload("res://runtime/ecology/ecology_inspector.gd")
const Profiles = preload("res://runtime/ecology/ecology_profiles.gd")
const Animator=preload("res://runtime/ecology/ecology_animator.gd")
const Terrain=preload("res://runtime/ecology/ecology_terrain.gd")
const Canopy=preload("res://runtime/ecology/ecology_canopy.gdshader")
const CaveArt=preload("res://runtime/ecology/ecology_cave_art.gd")
const SkillEditor=preload("res://runtime/ecology/ecology_skill_editor.gd")
signal skill_changed
var skill_editor:AcceptDialog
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
var texture_cache: Dictionary = {}
var actors: Dictionary = {}
var actor_pool:Array[Node2D]=[]
var pool_created:=0
var pool_reused:=0
const RENDER_RADIUS:=1120.0
const SECTION_SIZE:=17
var loaded_sections:Dictionary={}
var section_rect:=Rect2i()
var last_visibility_rect:=Rect2i()
var visibility_elapsed:=0.0
var field_elapsed:=0.0
var local_resources:Array=[]
var local_resource_minute:=-1
var terrain_cells_written:=0
var animation_calls_last:=0
var visibility_scans:=0

# Camera sections are presentation only. The original world remains authoritative.
func streaming()->bool:
	return world.expanded_formal_kanto and embedded
func camera_pixel_rect(padding:float=0.0)->Rect2:
	var screen:=get_viewport_rect().size
	var focus:=feet(player_cell) if not is_instance_valid(player) else player.position
	var cam:=get_viewport().get_camera_2d()
	var zoom:=Vector2.ONE
	if is_instance_valid(cam): zoom=cam.zoom
	var half:=screen/Vector2(maxf(zoom.x,0.01),maxf(zoom.y,0.01))*0.5
	if is_instance_valid(cam) and render_ready:
		focus=cam.get_screen_center_position()
	else:
		var bounds:=Rect2(Vector2(render_region.position*TILE),Vector2(render_region.size*TILE))
		focus.x=clampf(focus.x,bounds.position.x+half.x,maxf(bounds.position.x+half.x,bounds.end.x-half.x))
		focus.y=clampf(focus.y,bounds.position.y+half.y,maxf(bounds.position.y+half.y,bounds.end.y-half.y))
	return Rect2(focus-half,half*2.0).grow(padding)
func camera_cells(padding:float=0.0)->Rect2i:
	var rect:=camera_pixel_rect(padding)
	var first:=Vector2i(floori(rect.position.x/TILE),floori(rect.position.y/TILE))
	var last:=Vector2i(ceili(rect.end.x/TILE),ceili(rect.end.y/TILE))
	return Rect2i(first,last-first).intersection(render_region)
func visual_region()->Rect2i:
	return section_rect if streaming() and section_rect.has_area() else render_region
func in_actor_view(a:Dictionary,buffer:float=160.0)->bool:
	if not streaming(): return render_region.has_point(world.pos(a.cell)) and feet(world.pos(a.cell)).distance_to(player.position)<=RENDER_RADIUS+128
	if not render_region.has_point(world.pos(a.cell)): return false
	var rect:=camera_pixel_rect(buffer)
	return rect.has_point(feet(world.pos(a.cell))) or rect.has_point(feet(world.pos(a.cell))-Vector2(0,float(a.get("flight_level",0))*32.0))
func effect_visible(pos:Vector2)->bool:
	return camera_pixel_rect(96).has_point(pos) if streaming() else not is_instance_valid(player) or pos.distance_to(player.position)<=RENDER_RADIUS

func stream_sections()->bool:
	if not streaming(): return false
	var layer:TileMapLayer=get_node_or_null("Terrain")
	if layer==null: return false
	var rect:=camera_cells(256.0)
	if not rect.has_area(): return false
	var begin:=Vector2i(floori(float(rect.position.x)/SECTION_SIZE),floori(float(rect.position.y)/SECTION_SIZE))
	var end:=Vector2i(floori(float(rect.end.x-1)/SECTION_SIZE),floori(float(rect.end.y-1)/SECTION_SIZE))
	var desired:Dictionary={}
	for y in range(begin.y,end.y+1):
		for x in range(begin.x,end.x+1):
			var k:=Vector2i(x,y); desired[k]=true
	if desired==loaded_sections: return false
	for k in loaded_sections:
		if desired.has(k): continue
		var area:=Rect2i(k*SECTION_SIZE,Vector2i(SECTION_SIZE,SECTION_SIZE)).intersection(render_region)
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x): layer.erase_cell(Vector2i(x,y))
	for k in desired:
		if loaded_sections.has(k): continue
		var area:=Rect2i(k*SECTION_SIZE,Vector2i(SECTION_SIZE,SECTION_SIZE)).intersection(render_region)
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x): write_ground_cell(layer,Vector2i(x,y))
	loaded_sections=desired
	section_rect=Rect2i(begin*SECTION_SIZE,(end-begin+Vector2i.ONE)*SECTION_SIZE).intersection(render_region)
	local_resource_minute=-1
	return true

func visible_resources()->Array:
	if not streaming(): return world.resources.values()
	if local_resource_minute==world.minute: return local_resources
	local_resources=[]
	var area:=visual_region().grow(2)
	for r in world.resources.values():
		if area.has_point(world.pos(r.cell)): local_resources.append(r)
	local_resource_minute=world.minute
	return local_resources

func prune_far_resources()->void:
	var area:=visual_region().grow(2)
	for id in plants.keys():
		if world.resources.has(id) and area.has_point(world.pos(world.resources[id].cell)): continue
		var node:Node2D=plants[id].get_parent()
		node.queue_free(); plants.erase(id); tree_geometry.erase(id); resource_reactions.erase(id)
	for k in soil_views.keys():
		var point:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if visual_region().has_point(point): continue
		soil_views[k].queue_free(); soil_views.erase(k)

func refresh_sections()->bool:
	if not stream_sections(): return false
	begin_refuge_render()
	prune_far_resources()
	make_resources(); make_cave_entrances(); sync_soil(); sync_water_state(); sync_nests()
	MeatView.sync(world,actor_layer,meat_views,animator,"",visual_region())
	end_refuge_render()
	return true

var plants: Dictionary = {}
var tree_geometry: Dictionary = {}
var soil_views:Dictionary={}
var track_views:Dictionary={}
var soil_layer:Node2D
var cave_entrances:Dictionary={}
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
		var im:=image_file(id)
		if im==null: return null
		texture_cache[id]=ImageTexture.create_from_image(im)
	return texture_cache[id]

func feet(p:Vector2i) -> Vector2: return Vector2(p.x*TILE+16,p.y*TILE+32)

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	# This scene is only a presentation of the formal owner or a transient
	# in-memory fixture. It must never load or create a second journal.
	save_enabled=false
	if world.kanto_test_profile and not embedded: render_region=Rect2i(0,0,world.map_width,world.map_height)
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
	make_resources()
	make_cave_entrances()
	player=Sprite2D.new(); player.texture=texture("player"); player.hframes=4; player.vframes=4; player.offset=Vector2(0,-player.texture.get_height()/8.0); player.position=feet(player_cell); actor_layer.add_child(player)
	camera=Camera2D.new(); camera.limit_left=0; camera.limit_top=0; camera.limit_right=world.map_width*TILE; camera.limit_bottom=world.map_height*TILE; camera.zoom=Vector2.ONE; player.add_child(camera); camera.enabled=true; camera.make_current()
	make_hud()
	if embedded:
		player.hide(); camera.enabled=false
		set_process(false); set_process_unhandled_key_input(false)
		hud_canvas.layer=2
	sync_actors(false); render_ready=true
	commit()

func make_ground() -> void:
	var terrain:=image_file("terrain")
	var water:=image_file("water")
	var grass:=terrain.get_region(Rect2i(32,0,32,32)) # native tile ID 385
	var grass2:=terrain.get_region(Rect2i(64,0,32,32)) # native tile ID 386
	if world.environment_enabled:
		var unified:=image_file("env3_ground")
		if unified!=null:
			grass=unified.get_region(Rect2i(0,0,32,32))
			grass2=unified.get_region(Rect2i(32,0,32,32))
		var muted_water:=image_file("env4_water")
		if muted_water!=null: water=muted_water
	# Keep the source tiles and select quarters from actual water neighbours.
	var spec:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://native_input/27501.json"))
	var patterns:Array=spec.patterns
	var ts:=Terrain.atlas(grass,grass2,water,patterns)
	var layer:=TileMapLayer.new(); layer.name="Terrain"; layer.tile_set=ts; add_child(layer)
	if streaming():
		stream_sections()
	else:
		for y in range(render_region.position.y,render_region.end.y):
			for x in range(render_region.position.x,render_region.end.x): write_ground_cell(layer,Vector2i(x,y))
	if world.environment_enabled:
		soil_layer=Node2D.new(); soil_layer.name="SoilSurface"; add_child(soil_layer)
		sync_soil()

func write_ground_cell(layer:TileMapLayer,p:Vector2i)->void:
	var x:=p.x; var y:=p.y; var tile:=0 if (x*13+y*17)%11!=0 else 1
	if world.environment_enabled:
		# Spatially correlated terrain texture rather than repeating
		# diagonal stripes. No extra resource entities or blockers.
		var patch:=sin(float(x)*0.43+sin(float(y)*0.21))+cos(float(y)*0.39)
		tile=1 if patch>1.0 or Model.Entities.hash_cell(world,p,44)%29==0 else 0
	var alt:=0
	if world.water_cells.has(world.key(p)):
		tile=Terrain.water_pattern(world,p)+2
		if world.environment_enabled:
			var depth:int=Model.Entities.water_depth(world,p)
			var atlas:=layer.tile_set.get_source(0) as TileSetAtlasSource
			if not atlas.has_alternative_tile(Vector2i(tile,0),depth):
				atlas.create_alternative_tile(Vector2i(tile,0),depth)
				atlas.get_tile_data(Vector2i(tile,0),depth).modulate=[Color.WHITE,Color(1.0,1.0,1.0),Color(0.86,0.95,1.0),Color(0.68,0.83,0.98)][depth]
			alt=depth
	layer.set_cell(p,0,Vector2i(tile,0),alt)
	terrain_cells_written+=1

func sync_water_state()->void:
	var layer:TileMapLayer=get_node_or_null("Terrain")
	if layer==null: return
	var atlas:=layer.tile_set.get_source(0) as TileSetAtlasSource
	var keys:Array=[]
	if streaming():
		var area:=visual_region()
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var k:=world.key(Vector2i(x,y))
				if world.water_cells.has(k): keys.append(k)
	else: keys=world.water_cells.keys()
	for k in keys:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if not visual_region().has_point(p): continue
		var tile:=Vector2i(Terrain.water_pattern(world,p)+2,0)
		var depth:int=Model.Entities.water_depth(world,p)
		var alt:=4 if Model.Entities.frozen_at(world,p) else 5 if Model.Entities.Basins.medium(world,p)=="fresh" and not Model.Entities.potable_at(world,p) else depth
		if not atlas.has_alternative_tile(tile,alt):
			atlas.create_alternative_tile(tile,alt)
			atlas.get_tile_data(tile,alt).modulate=Color(1.5,1.6,1.8) if alt==4 else Color(1.1,0.7,1.35) if alt==5 else Color.WHITE
		if layer.get_cell_alternative_tile(p)!=alt: layer.set_cell(p,0,tile,alt)

func sync_soil()->void:
	if not is_instance_valid(soil_layer): return
	sync_tracks()
	var keys:Array=[]
	if streaming():
		var area:=visual_region()
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var k:=world.key(Vector2i(x,y))
				if world.soil.has(k): keys.append(k)
	else: keys=world.soil.keys()
	for k in keys:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if not visual_region().has_point(p): continue
		var data:Dictionary=world.soil[k]
		if int(data.disturbed)<=0:
			if soil_views.has(k): soil_views[k].queue_free(); soil_views.erase(k)
			continue
		if not soil_views.has(k):
			var s:=Sprite2D.new(); s.texture=texture("env7_dust"); s.position=feet(p)-Vector2(0,16); soil_layer.add_child(s); soil_views[k]=s
		soil_views[k].modulate=Color(0.78,0.74,0.65,clampf(float(data.disturbed)/40.0,0.25,1.0))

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
		marker.modulate=Color(0.42,0.30,0.18,0.68*(1.0-float(age)/life))
	for id in track_views.keys():
		if not seen.has(id): track_views[id].queue_free(); track_views.erase(id)

# A render transaction never advances ecology. Build the refuge owner
# projection once, retaining the same first concealed actor and rule.
var refuge_render_depth:=0
var refuge_render_owners:Dictionary={}
func begin_refuge_render()->void:
	if refuge_render_depth==0:
		refuge_render_owners.clear()
		for a in world.animals.values():
			var id:String=a.get("defense",{}).get("refuge","")
			if id!="" and not refuge_render_owners.has(id) and world.Defense.concealed(world,a):
				refuge_render_owners[id]=a.uid
	refuge_render_depth+=1
func end_refuge_render()->void:
	refuge_render_depth-=1
	if refuge_render_depth==0:refuge_render_owners.clear()
func render_refuge_occupant(id:String)->String:
	return str(refuge_render_owners.get(id,"")) if refuge_render_depth>0 else world.Defense.occupant(world,id)
func make_resources() -> void:
	begin_refuge_render()
	for r in visible_resources():
		if r.kind=="water" or plants.has(r.id): continue
		if (streaming() or r.kind!="leaf") and not visual_region().grow(2).has_point(world.pos(r.cell)): continue
		var node:=Node2D.new(); node.position=feet(world.pos(r.cell)); node.name=str(r.id).replace(":","_"); actor_layer.add_child(node)
		var n:=int(str(r.id).get_slice(":",1))
		var s:=Sprite2D.new(); s.texture=texture("mature_tree" if r.kind=="tree" else "grass_shelter" if r.kind=="grass" else "leaf_fx" if r.kind=="leaf" else "flower" if n%2==0 else "flower_alt")
		if r.kind=="flower" and world.environment_enabled:
			s.texture=texture("env3_flower" if n%2==0 else "env3_flower_alt")
		if r.has("environment") and Model.Entities.art(r)!="" and not r.environment.get("legacy_geometry",false):
			configure_entity(r,s,node)
		elif r.kind=="tree":
			# Original PA tree uses a 64x64 frame. Root stays on its single trunk
			# cell; broad canopy is visual coverage, not impassable ground.
			s.hframes=4; s.vframes=4; s.frame_coords=Vector2i(0,0)
			var scale_factor:float=[2.0,2.5,3.0][n%3]
			s.scale=Vector2.ONE*scale_factor; s.position.y=-32*scale_factor
			var canopy:=ShaderMaterial.new(); canopy.shader=Canopy
			canopy.set_shader_parameter("bend",0.0); canopy.set_shader_parameter("branch",0.5); s.material=canopy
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
		node.add_child(s); plants[r.id]=s
	end_refuge_render()

func configure_entity(r:Dictionary,s:Sprite2D,node:Node2D)->void:
	var art:String=Model.Entities.art(r)
	if art=="": return
	var tex:=texture(art)
	if tex==null: return
	s.hframes=1; s.vframes=1; s.region_enabled=false; s.texture=tex
	var height:float=32.0; var width:float=32.0
	if r.kind in Model.Entities.Next.KINDS:
		var geom:=Model.Entities.Next.geometry(r)
		width=geom.x; height=geom.y; s.visible=r.stock>0
		node.z_index=1 if r.kind in Model.Entities.Next.COVER and render_refuge_occupant(r.id)!="" else 0
	elif r.kind in Model.Entities.More.KINDS:
		var geom:=Model.Entities.More.geometry(r)
		width=geom.x; height=geom.y
		s.visible=r.stock>0
		# Only a real hiding occupant needs foliage above its body. Otherwise
		# the normal feet-based Y order keeps ground moss below tree crowns.
		node.z_index=1 if r.kind in Model.Entities.More.COVER and render_refuge_occupant(r.id)!="" else 0
	match r.kind:
		"tree":
			height=Model.Entities.height(r) if r.environment.health>0 else 18.0*Model.Entities.tree_size(r)
			width=Model.Entities.width(r) if r.environment.health>0 else 26.0*Model.Entities.tree_size(r)
			tree_geometry[r.id]={"height":height,"width":width,"scale":height/64.0,"root":node.position}
			if r.environment.health>0:
				if not s.material is ShaderMaterial:
					var canopy:=ShaderMaterial.new(); canopy.shader=Canopy
					canopy.set_shader_parameter("bend",0.0); canopy.set_shader_parameter("branch",0.5); canopy.set_shader_parameter("atlas_factor",1.0); s.material=canopy
				# A legacy four-frame canopy may already own a ShaderMaterial.
				# Its old UV factor must not survive the safe single-image upgrade.
				s.material.set_shader_parameter("atlas_factor",1.0)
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
	s.set_meta("entity_art",art)
	s.set_meta("entity_geometry",Vector2(width,height))
	s.self_modulate=Color(1.0,0.76+0.24*float(r.environment.health)/100.0,0.7+0.3*float(r.environment.health)/100.0)

func make_cave_entrances()->void:
	var active:Dictionary={}
	if not world.caves_enabled:
		for s in cave_entrances.values(): s.queue_free()
		cave_entrances.clear(); return
	for c in world.caves.values():
		for i in range(c.portals.size()):
			if c.kind=="hollow" and i==0: continue
			var e:Dictionary=c.portals[i]; var p:Vector2i=world.pos(e.surface); var id:String=c.id+":"+str(i)
			if not visual_region().has_point(p): continue
			active[id]=true
			var s:Sprite2D=cave_entrances.get(id)
			if not is_instance_valid(s):
				s=Sprite2D.new()
				s.texture=texture("env4_mountain_mouth" if c.kind=="mountain" else "env7_burrow") if world.environment_enabled else CaveArt.portal(c.kind)
				if s.texture==null: s.free(); continue
				if c.kind=="burrow": s.scale=Vector2.ONE*(1.0 if world.environment_enabled else 0.75)
				elif world.environment_enabled: s.scale=Vector2.ONE*(32.0/float(s.texture.get_width()))
				actor_layer.add_child(s); cave_entrances[id]=s
				if c.kind=="mountain":
					var marker:=Label.new(); marker.name="PortalLabel"
					marker.scale=Vector2.ONE/s.scale
					marker.position=Vector2(-47.0/s.scale.x,-float(s.texture.get_height())/2.0-19.0/s.scale.y)
					marker.add_theme_font_size_override("font_size",14); marker.add_theme_constant_override("outline_size",4); marker.add_theme_color_override("font_outline_color",Color("29261f")); s.add_child(marker)
			s.position=feet(p)+Vector2(0,-float(s.texture.get_height())*s.scale.y/2.0)
			s.modulate=Color.WHITE if e.open else Color(0.45,0.45,0.45)
			var label:=s.get_node_or_null("PortalLabel") as Label
			if label!=null: label.text=("山洞入口 · E" if embedded else "山洞入口 · Z") if e.open else "山洞封闭"
	for id in cave_entrances.keys():
		if not active.has(id): cave_entrances[id].queue_free(); cave_entrances.erase(id)

func make_actor(a:Dictionary) -> Node2D:
	var node:Node2D
	if actor_pool.is_empty():
		node=animator.make(a); actor_layer.add_child(node); pool_created+=1
	else:
		node=actor_pool.pop_back(); animator.reset(node,a); pool_reused+=1
	node.show(); return node

func release_actor(uid:String)->void:
	if not actors.has(uid): return
	var node:Node2D=actors[uid]; actors.erase(uid)
	var old:Variant=node.get_meta("motion") if node.has_meta("motion") else null
	if old is Tween and old.is_running(): old.kill()
	node.get_node("ActionParticles").emitting=false; node.get_node("MaterialHit").emitting=false; node.get_node("ActionSound").stop()
	node.get_node("ImpactSound").stop()
	node.hide()
	node.name="pool_%d"%node.get_instance_id()
	if actor_pool.size()<32: actor_pool.append(node)
	else: node.queue_free()

func refresh_actor_visibility()->void:
	visibility_scans+=1
	for uid in actors.keys():
		if not world.animals.has(uid) or not world.visible_body(world.animals[uid]) or not in_actor_view(world.animals[uid]): release_actor(uid)
	for a in world.animals.values():
		if world.visible_body(a) and not actors.has(a.uid) and in_actor_view(a,96.0):
			sync_actors(false,true); break

func sync_actors(animate:bool=true,fresh_only:bool=false) -> void:
	begin_refuge_render()
	if streaming():
		refresh_sections()
		if not fresh_only:
			local_resource_minute=-1; prune_far_resources()
	if not (streaming() and fresh_only):
		make_cave_entrances()
		MeatView.sync(world,actor_layer,meat_views,animator,"",visual_region())
		if world.environment_enabled: make_resources(); sync_soil(); sync_water_state()
		sync_nests()
	for uid in actors.keys():
		if not world.animals.has(uid): release_actor(uid)
	for r in ([] if streaming() and fresh_only else visible_resources()):
		if not plants.has(r.id): continue
		var s:Sprite2D=plants[r.id]
		if r.has("environment") and Model.Entities.art(r)!="" and not r.environment.get("legacy_geometry",false):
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
				if animate and s.visible and r.get("last_move",{}).get("minute",-1)==world.minute:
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
	var carried_by:Dictionary={}
	var physical_duration:=clampf(seconds_per_tick*0.9,0.05,0.65)
	var physical_hold:=0.0
	if world.size_variation_enabled:
		for receipt in world.events:
			if receipt.minute==world.minute and receipt.kind=="battle_action" and receipt.data.get("knockback",{}).get("result","")=="displaced":
				physical_hold=minf(0.30,physical_duration*0.45); break
	for r in visible_resources():
		if r.kind=="leaf" and r.get("carrier","")!="": carried_by[r.carrier]=true
	for a in world.animals.values():
		if not world.visible_body(a):
			if actors.has(a.uid): release_actor(a.uid)
			continue
		if not in_actor_view(a):
			release_actor(a.uid); continue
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
		if not live_motor.is_empty(): node.set_meta("rt_stun",int(live_motor.stun))
		var tribe:Dictionary=world.tribes.get(world.Tribes.group_of(world,a.uid),{})
		node.set_meta("tribe_leader",tribe.get("leader","")==a.uid)
		node.set_meta("tribe_mission",tribe.get("mission",{}).get("kind","") if tribe.get("mission",{}).get("slots",{}).has(a.uid) else "")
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
		var segment:Dictionary={}
		if a.attached!="" and world.resources.has(a.attached):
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
			var loc:Vector3=world.SpatialMotion.location(world,a,world.pos(a.cell),int(a.get("flight_level",0)),world.SpatialMotion.airborne(a))
			p=Vector2(loc.x+16.0,loc.y+32.0); physical_height=loc.z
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
	sync_damage_receipts(physical_hold)
	for receipt in world.events:
		if receipt.kind!="battle_action" or int(receipt.data.get("serial",0))<=rendered_battle_serial: continue
		rendered_battle_serial=int(receipt.data.serial)
		if receipt.data.has("rt"): continue
		if actors.has(receipt.uid) and Model.Combat.SUPPORTED.has(receipt.data.move):
			var target:Vector2=feet(world.pos(receipt.data.to))+Vector2(0,-12)
			if actors.has(receipt.data.target):
				var other:Node2D=actors[receipt.data.target]; var sprite:Sprite2D=other.get_node("Sprite")
				target=other.to_global(animator.body.anchor(sprite,world.animals[receipt.data.target],"hit"))
			animator.cue_attack(actors[receipt.uid],Model.Combat.SUPPORTED[receipt.data.move],target,str(receipt.data.move),str(receipt.data.effect))
			if receipt.data.effect=="miss" and actors.has(receipt.data.target): animator.cue_reaction(actors[receipt.data.target],"flinch",0.30)
	for receipt in world.events:
		if receipt.kind!="leaf_passed" or int(receipt.data.get("serial",0))<=rendered_leaf_serial: continue
		rendered_leaf_serial=int(receipt.data.serial)
		if actors.has(receipt.uid) and actors.has(receipt.data.to) and plants.has(receipt.data.resource):
			start_leaf_transfer(receipt)
	for receipt in world.events:
		var serial:int=int(receipt.data.get("presentation_serial",0))
		if serial<=0: continue
		var paid:bool=receipt.kind in ["meat_eaten","eat_leaf","eat_seed","feed_chick","nectar","drink","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit"]
		var new_event:bool=serial>rendered_presentation_serial
		rendered_presentation_serial=maxi(rendered_presentation_serial,serial)
		if not actors.has(receipt.uid) or receipt.minute!=world.minute: continue
		var node:Node2D=actors[receipt.uid]; var a:Dictionary=world.animals[receipt.uid]
		if paid:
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
			elif plants.has(receipt.data.get("resource","")): node.set_meta("food_anchor",plants[receipt.data.resource].global_position)
		elif new_event and receipt.kind=="social_contact_started" and actors.has(receipt.data.partner): animator.cue_reaction(node,"greet")
		elif new_event and receipt.kind=="competition_warning":
			animator.cue_reaction(node,"startle")
			if actors.has(receipt.data.other): animator.cue_reaction(actors[receipt.data.other],"flinch",0.15)
		elif new_event and receipt.kind=="competition_yielded": animator.cue_reaction(node,"flinch")
		elif new_event and receipt.kind in ["leisure_completed","game_completed","courtship_completed"] and Model.Needs.mood(a)>=60: animator.cue_reaction(node,"happy",0.40)
		elif new_event and receipt.kind in ["leisure_declined","courtship_declined"] and Model.Needs.mood(a)<55: animator.cue_reaction(node,"sad")
	end_refuge_render()
	update_hud()

func set_physical_sample(node:Node2D,point:Vector3)->void:
	node.position=Vector2(point.x+16.0,point.y+32.0)
	node.set_meta("physical_height",point.z)

func realtime_motor(uid:String)->Dictionary:
	if not world.realtime_combat_enabled: return {}
	var id:=world.duel_of(uid)
	if id=="" or world.duels[id].phase!="realtime": return {}
	return world.duels[id].rt.motors.get(uid,{})
func sync_damage_receipts(physical_hold:float=0.30)->void:
	if rendered_hit_serial>=int(world.totals.get("hit_serial",0)): return
	for receipt in world.events:
		if receipt.kind!="hit" or int(receipt.data.get("serial",0))<=rendered_hit_serial: continue
		rendered_hit_serial=int(receipt.data.serial)
		if receipt.data.get("rt",{}).has("cave"): continue
		if actors.has(receipt.uid):
			var from:Vector2=feet(world.pos(receipt.data.from)) if receipt.data.has("from") else actors[receipt.data.attacker].global_position if actors.has(receipt.data.attacker) else actors[receipt.uid].global_position
			if receipt.data.has("rt"):
				var at:Vector2=world.Motor.unpack(receipt.data.rt.source)+Vector2(16,32)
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

func sync_realtime_actors(update_fields:bool=true)->void:
	sync_damage_receipts()
	if update_fields: sync_field_views()
	if not world.realtime_combat_enabled: return
	for uid in actors.keys():
		if not world.animals.has(uid): continue
		var node:Node2D=actors[uid]; var m:=realtime_motor(uid); var previous:bool=node.get_meta("rt_phase","")!=""
		var a:Dictionary=world.animals[uid]
		var walking:bool=a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("corpse_height"); var was_walking:bool=node.get_meta("rt_life_walk",false)
		if m.is_empty() and not previous and not walking and not was_walking: continue
		node.set_meta("rt_life_walk",walking)
		var old:Variant=node.get_meta("motion") if node.has_meta("motion") else null
		if old is Tween and old.is_running(): old.kill()
		var at:Vector3=world.SpatialMotion.location(world,a,world.pos(a.cell),int(a.get("flight_level",0)),world.SpatialMotion.airborne(a)); var previous_position:=node.position
		set_physical_sample(node,at)
		# Offscreen buffered bodies retain only their actual position. Do not
		# evaluate projectile graphics, shader state or bone/skill rendering.
		if streaming() and not camera_pixel_rect(96.0).has_point(node.position-Vector2(0,at.z)):
			continue
		node.z_index=1 if at.z>0 and not world.Defense.concealed(world,a) else 0
		node.set_meta("target_position",node.position); node.set_meta("target_height",at.z)
		node.set_meta("rt_phase",m.get("phase","")); node.set_meta("rt_stun",int(m.get("stun",0)))
		node.set_meta("rt_phased",world.Realtime.SpaceSkill.phased_motor(m))
		node.set_meta("rt_program",m.get("attack",{}).get("program",{}))
		sync_body_skill_visual(node,a,m)
		var session:Dictionary=world.duels.get(world.duel_of(uid),{})
		var charge:Dictionary={}
		if m.get("phase")=="windup":
			charge=Model.Realtime.Program.selected(world,session,a)
			if charge.is_empty(): charge=Model.Realtime.Program.native_recipe(world,"TACKLE")
		node.set_meta("rt_charge_program",charge)
		node.set_meta("rt_heading",Model.Realtime.Motor.unpack(m.get("heading",[1.0,0.0])))
		node.set_meta("rt_net_bound",int(m.get("net_until",0))>int(session.get("rt",{}).get("ticks",0)))
		node.set_meta("rt_guard_radius",int(m.get("guard_field",{}).get("radius",0)) if Model.Realtime.Program.Payload.Guard.active(m.get("guard_field",{}),int(session.get("rt",{}).get("ticks",0))) else 0)
		if m.get("phase")=="dash" and not m.get("attack",{}).get("program",{}).get("coalesce",false) and Model.Realtime.Program.ranged(str(m.get("attack",{}).get("program",{}).get("base","TACKLE"))):
			var offsets:Array=[]
			if m.attack.program.carrier=="compound":
				var spatial:bool=session.get("airborne_combat",false)
				var shapes:Array=[]; var headings:Array=[]; var recipes:Array=[]
				for st in Model.Realtime.Compound.visuals(a,m,spatial,world):
					var d:Variant=st.point-(world.Motor.point3(world,a) if spatial else world.Motor.point(a))
					offsets.append(Vector2(d.x,d.y-(d.z if spatial else 0.0)))
					shapes.append(st.shape); headings.append(Vector2(st.heading.x,st.heading.y-(st.heading.z if spatial else 0.0)).normalized()); recipes.append(animator.BattleVFX.Semantics.live_program(st.recipe,st.get("resume",{}),int(st.get("visual_age",m.age)),st.shape))
				node.set_meta("rt_carrier_shapes",shapes); node.set_meta("rt_carrier_headings",headings); node.set_meta("rt_carrier_recipes",recipes)
			elif session.get("airborne_combat",false):
				for carrier in Model.Realtime.AirSkill.visual_points(a,m,world):
					var d:Vector3=carrier-world.Motor.point3(world,a)
					offsets.append(Vector2(d.x,d.y-d.z))
			else:
				for carrier in Model.Realtime.Carrier.visual_points(m,world): offsets.append(carrier-world.Motor.point(a))
			node.set_meta("rt_carrier_offsets",offsets)
			if m.attack.program.carrier!="compound":
				var recipes:Array=[]
				var age:=maxi(0,int(m.age)-int(m.attack.program.get("delay",0)))
				for i in Model.Realtime.Program.Delivery.visible_indices(m.attack.program,age,int(m.attack.get("spent_children",0))):
					if int(m.attack.get("spent_children",0))&(1<<i): continue
					var seed:=Model.Realtime.Program.Delivery.resume_for(world,m,i)
					recipes.append(animator.BattleVFX.Semantics.live_program(m.attack.program,seed,age,""))
				node.set_meta("rt_carrier_recipes",recipes)
				node.set_meta("rt_carrier_headings",Model.Realtime.AirSkill.visual_headings(a,m,world) if session.get("airborne_combat",false) else Model.Realtime.Carrier.visual_headings(m,world))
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
					var pos:=Model.Realtime.Carrier.point(branch,heading,age)+Vector2(16,22)
					var shape:=Model.Realtime.Carrier.current_shape(branch,age)
					var fusion:Dictionary=attack.get("fusion_seeds",{}).get(str(i),{})
					if not fusion.is_empty():
						var st:=Model.Realtime.Program.Delivery.resume_state(fusion,p.carrier,age)
						var at:Variant=st.point; shape=st.shape
						pos=Vector2(at.x+16,at.y-(at.z if at is Vector3 else 0.0)+22)
						var dir:Variant=st.heading
						heading=Vector2(dir.x,dir.y-(dir.z if dir is Vector3 else 0.0)).normalized()
					elif field.has("air_heading"):
						var h:=Model.Realtime.Motor.unpack3(field.air_heading).rotated(Vector3.BACK,deg_to_rad(Model.Realtime.Program.Delivery.initial_angle(p,i)))
						var state:=Model.Realtime.AirSkill.state3(branch.program if p.carrier=="compound" else p,0 if p.carrier=="compound" else i,Model.Realtime.Motor.unpack3(attack.origin),h,age,{})
						var at:Vector3=state.point; pos=Vector2(at.x+16,at.y-at.z+22); shape=state.shape
					if not effect_visible(pos): continue
					wanted[key]=true
					if not field_views.has(key):
						var sprite:=Sprite2D.new(); sprite.z_index=2; actor_layer.add_child(sprite); field_views[key]=sprite
					var sprite:Sprite2D=field_views[key]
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
			if not effect_visible(Vector2(at.x+16,at.y-at.z+22)): continue
			CoherentView.sync_group(world,actor_layer,field_views,wanted,animator,group)
		for group in world.WorldFields.entity_groups(world):
			var id:String=group[0]
			var f:Dictionary=world.world_fields[id].field; var p:Dictionary=f.paid.program
			var live_state:=world.WorldFields.visible_state(world.world_fields[id]); var at:Vector3=live_state.point; var shape:String=live_state.shape; var pos:=Vector2(at.x+16,at.y-at.z+22)
			if not effect_visible(pos): continue
			var key:String="world:"+id; wanted[key]=true
			if not field_views.has(key):
				var node:=Sprite2D.new(); node.z_index=2; actor_layer.add_child(node); field_views[key]=node
			var sprite:Sprite2D=field_views[key]; var age:int=world.WorldFields.frame(world)-int(f.start)+int(p.delivery.start)
			var active_phase:=posmod(age-int(p.delivery.start),int(p.delivery.interval))<8
			var span:float=42.0 if shape=="net" else 36.0 if shape=="ball" else 46.0 if shape=="cloud" else 40.0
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
				var visual:Dictionary=animator.BattleVFX.Semantics.describe(visual_program,shape,"field"); var heading:Vector2=Vector2(live_state.heading.x,live_state.heading.y)
				animator.skill_atlas.apply_sprite(sprite,"VFX_RING" if p.has("formation") else visual.art,age,pos,span*scale,Vector2(1.5,0.65) if shape=="line" else Vector2.ONE,Model.Realtime.Program.Formation.phase(p,age) if p.has("formation") else heading.angle() if shape=="line" else 0.0,0.95 if active_phase else 0.65)
			animator.sync_formation_core(sprite,p,age)
			animator.BattleVFX.sync(sprite,animator,visual_program,shape,"field",Vector2.ZERO,span*scale,Vector2(live_state.heading.x,live_state.heading.y),age,1.2)
	for key in field_views.keys():
		if wanted.has(key): continue
		field_views[key].queue_free(); field_views.erase(key)

## No effect is a new simulation action. Only freshly committed original
## receipts trigger one-shot bursts. Reloading a scene starts at its tail.
func sync_vfx_events()->void:
	if world.events.is_empty(): return
	if is_same(vfx_event_cursor,world.events.back()): return
	var start:=world.events.size()-1
	while start>=0 and not is_same(world.events[start],vfx_event_cursor): start-=1
	# If the bounded history rolled over, only the recent window may be
	# shown. Old effects must never be replayed after a scene restore.
	if start<0: start=maxi(-1,world.events.size()-32)
	vfx_event_cursor=world.events.back()
	if not animator.particles_enabled: return
	for i in range(start+1,world.events.size()):
		var e:Dictionary=world.events[i]; var d:Dictionary=e.data
		if e.minute!=world.minute: continue
		var mix:Dictionary={}; var material:Dictionary={}; var actual_form:="ball"; var at:=Vector2.ZERO; var stage:=""; var power:=1.0
		if e.kind=="battle_action" and d.get("effect")=="space" and d.get("rt",{}).has("space"):
			for end in ["from","to"]:
				var position:=Model.Motor.unpack(d.rt.space[end])+Vector2(16,22)
				if not effect_visible(position): continue
				var portal:=Node2D.new(); portal.name="ReceiptVFX"; portal.set_meta("receipt_vfx",true); actor_layer.add_child(portal); portal.position=position
				animator.BattleVFX.sync(portal,animator,d.program,"self_space","space",Vector2.ZERO,48.0,Vector2.RIGHT,0,1.3,str(i)+end)
				if not portal.has_node("BattleVFX"): portal.queue_free()
			continue
		elif e.kind in ["world_field_fused","skill_carrier_collision_fused"]:
			var center:=Model.Motor.unpack3(d.solution.center)
			at=Vector2(center.x+16,center.y-center.z+22); stage="fusion"; power=1.65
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
			at=Vector2(center.x+16,center.y-center.z+22); stage="release"; power=0.9
			mix=d.field.paid.program.mix
			actual_form=str(d.field.paid.program.get("carrier","ball"))
		elif e.kind=="skill_material_contact" or (e.kind=="world_field_ended" and d.has("material")):
			var r:Dictionary=d if e.kind=="skill_material_contact" else d.material
			at=Model.Motor.unpack(r.at)+Vector2(16,22); stage="impact"; mix={r.element:100}; power=1.15
		if stage=="" or not effect_visible(at): continue
		var anchor:=Node2D.new(); anchor.name="ReceiptVFX"; anchor.set_meta("receipt_vfx",true); actor_layer.add_child(anchor); anchor.position=at
		animator.BattleVFX.sync(anchor,animator,{"mix":mix,"visual_materials":material,"visual_form":actual_form},actual_form,stage,Vector2.ZERO,48.0,Vector2.RIGHT,0,power,str(i))
		if not anchor.has_node("BattleVFX"): anchor.queue_free()

func sync_body_skill_visual(node:Node2D,a:Dictionary,m:Dictionary)->void:
	var p:Dictionary=m.get("attack",{}).get("program",{})
	if m.get("phase")=="dash" and Model.Realtime.Program.melee(str(p.get("base",""))):
		var origin:=world.Motor.point(a)
		var age:int=int(m.age)
		if Model.Realtime.Combo.count(p.base)>0: age=mini(Model.Realtime.BodySkill.ACTIVE,Model.Realtime.Combo.local_age(age))
		var state:=Model.Realtime.BodySkill.program_state(a,p,origin,world.Motor.unpack(m.heading),age,m.attack.get("body_trace",{}))
		var offset:=Vector2(state.point)-origin
		node.set_meta("rt_visual_part",str(state.get("part","")))
		if m.has("air_heading"):
			var at:=world.Motor.point3(world,a)
			var air_state:=Model.Realtime.BodySkill.program_state(a,p,at,world.Motor.unpack3(m.air_heading),age,m.attack.get("body_trace",{}))
			var d:=Vector3(air_state.point)-at
			node.set_meta("rt_visual_part",str(air_state.get("part","")))
			offset=Vector2(d.x,d.y-d.z)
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
		if not actors.has(f.target) or not actors.has(f.source) or not world.resources.has(id): finish_leaf_transfer(id); continue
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
	for id in tree_geometry:
		var r:Dictionary=world.resources[id]
		for n in world.Nests.entries(r):
			var key:String=n.id
			active[key]=true
			if not nest_views.has(key):
				var s:=Sprite2D.new(); s.texture=texture("grass_shelter"); s.hframes=4; s.vframes=4; s.frame=0
				s.z_index=1; actor_layer.add_child(s); nest_views[key]=s
			var view:Sprite2D=nest_views[key]; var factor:float=tree_geometry[id].scale
			view.position=feet(world.pos(r.cell))+Vector2(0,-31.0*factor+9)
			if r.has("environment") and not r.environment.get("legacy_geometry",false):
				var slot:int=clampi(int(n.get("slot",0)),0,maxi(0,Model.Entities.tree_slots(r)-1))
				if world.animals.has(n.egg): slot=world.branch_slot(world.animals[n.egg])
				var anchor:=Model.Entities.branch_anchor(r,slot)
				view.position=feet(world.pos(r.cell))+Vector2(anchor.x,-anchor.y+7.0)
			view.scale=Vector2.ONE*(0.55+0.30*sqrt(float(n.materials)/4.0))
			view.modulate=Color(1,1,1,minf(1.0,0.60+0.40*float(n.materials)/4.0))
	for id in nest_views.keys():
		if not active.has(id): nest_views[id].queue_free(); nest_views.erase(id)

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
	if simulation_enabled and not paused:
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
	if not streaming():
		refresh_actor_visibility(); sync_realtime_actors(); animate_actors(delta); update_tree_occlusion(delta); return
	visibility_elapsed+=delta; field_elapsed+=delta
	var current:=camera_cells(128.0)
	if visibility_elapsed>=0.12 or not last_visibility_rect.has_area():
		last_visibility_rect=current; visibility_elapsed=0.0
		refresh_sections(); refresh_actor_visibility()
	var fields_due:=field_elapsed>=1.0/30.0
	if fields_due: field_elapsed=0.0
	sync_realtime_actors(fields_due)
	animate_actors(delta); update_tree_occlusion(delta)

func update_tree_occlusion(delta:float,focus:Vector2=Vector2.INF) -> void:
	if focus==Vector2.INF: focus=player.position
	for id in tree_geometry:
		var geo:Dictionary=tree_geometry[id]; var root_pos:Vector2=geo.root
		var relative:=focus-root_pos
		var behind:=relative.y<0 and relative.y>-float(geo.height)*0.92 and absf(relative.x)<float(geo.width)*0.45
		var s:Sprite2D=plants[id]
		s.modulate.a=move_toward(s.modulate.a,0.38 if behind else 1.0,delta*5.0)

func animate_actors(delta:float) -> void:
	animation_calls_last=0
	for uid in actors.keys():
		if not world.animals.has(uid): release_actor(uid); continue
		var a:Dictionary=world.animals[uid]
		var node:Node2D=actors[uid]
		if not world.visible_body(a): release_actor(uid); continue
		var distance:float=node.position.distance_to(player.position)
		var near:bool=distance<660
		if streaming():
			var projected:=node.position-Vector2(0,float(node.get_meta("physical_height",0.0)))
			node.visible=camera_pixel_rect(96.0).has_point(projected)
			if not node.visible:
				node.get_node("ActionParticles").emitting=false
				node.get_node("MaterialHit").emitting=false
				node.get_node("ActionSound").stop()
				node.get_node("ImpactSound").stop()
				continue
		else:
			node.visible=distance<950
			if not node.visible and not world.spatial_motion_enabled: continue
		animation_calls_last+=1
		animator.update(node,a,delta,1.0,near)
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
	for id in resource_reactions.keys():
		var left:float=maxf(0.0,float(resource_reactions[id])-delta)
		resource_reactions[id]=left
		if plants.has(id):
			var p:Sprite2D=plants[id]
			if world.resources[id].kind=="tree":
				p.rotation=0.0
				var canopy:=p.material as ShaderMaterial
				if canopy!=null: canopy.set_shader_parameter("bend",sin(left*TAU*5.0)*left*0.035)
			else: p.rotation=sin(left*TAU*5.0)*left*0.11
			if world.resources[id].kind=="leaf":
				p.position.y=-5-absf(sin(left*TAU*3))*left*20.0; p.rotation=sin(left*TAU*4)*left*1.4
		if left<=0: resource_reactions.erase(id)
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

func request_research_editor(at:Vector2i)->void:
	var a:Dictionary=world.animals.get(selected,{})
	if not world.realtime_combat_enabled or a.is_empty() or world.distance(at,world.pos(a.cell))>4 or not world.visible_body(a) or a.has("underground") or not Model.Combat.eligible(world,a): return
	if not is_instance_valid(skill_editor):
		skill_editor=SkillEditor.new(); add_child(skill_editor)
		skill_editor.recipe_submitted.connect(submit_skill_recipe)
		skill_editor.chain_submitted.connect(submit_skill_chain)
	skill_editor.open_for(world,a)

func submit_skill_recipe(recipe:Dictionary)->void:
	var a:Dictionary=world.animals.get(selected,{})
	var at:Vector2i=world.player_obstacle if embedded else player_cell
	if a.is_empty() or not is_same(a,skill_editor.actor) or world.distance(at,world.pos(a.cell))>4 or not world.visible_body(a) or a.has("underground") or not Model.Combat.eligible(world,a) or Model.Realtime.Traits.curiosity(a)<40: return
	if Model.Realtime.Program.configure(world,a,recipe):
		interaction_notice="接受配方研究："+Model.Realtime.Program.describe(recipe); notice_until=world.minute+20; update_hud(); commit(); skill_changed.emit()

func submit_skill_chain(plan:Dictionary)->void:
	var a:Dictionary=world.animals.get(selected,{})
	var at:Vector2i=world.player_obstacle if embedded else player_cell
	if a.is_empty() or not is_same(a,skill_editor.actor) or world.distance(at,world.pos(a.cell))>4 or not world.visible_body(a) or a.has("underground") or not Model.Combat.eligible(world,a): return
	if Model.Realtime.Program.configure_chain(world,a,plan):
		interaction_notice="已设置技能链"; notice_until=world.minute+20; update_hud(); commit(); skill_changed.emit()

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
