extends "res://tools/qa_formal_buildings_dec09.gd"
const NEW=["WINDOW","COLUMN","FENCE_GATE","FOUNDATION","ROAD","SHELF","STOVE","SINK","TANK","PIPE","DRAIN","WELL","SIGN"]
## Isolated fixture only: reposition the canonical actor, not the formal camera.
## Product movement and collision rules are unmodified.
func stand(g,p:Vector2i)->bool:
	var w=g.ecology
	if not w.inside(p) or not w.walkable(p):return false
	if not g.native_avatar.active():return super.stand(g,p)
	var a:Dictionary=g.native_avatar.body(g)
	if a.is_empty() or a.has("underground"):return false
	# The native body is already present in the spatial index; suppress
	# the legacy transient player proxy only during this fixture placement.
	var previous:Vector2i=w.player_obstacle
	w.player_obstacle=Vector2i(-1,-1)
	var clear:bool=w.SpatialMotion.landing_clear(w,a,p)
	w.player_obstacle=previous
	if not clear:return false
	a.cell=w.xy(p);a.erase("rt_position");a.erase("rt_walk");a.erase("rt_space")
	w.motion_grid.clear();w.motion_index_cache={}
	g.native_avatar.sync_view(g)
	return g.ecology==w and g.map_id==w.region_id(p) and g.cell==p and w.player_obstacle==p
func install(g,key:String,p:Vector2i,at:Vector2i)->Dictionary:
	var w=g.ecology
	if not stand(g,at):
		print("STAND_FAILED ",key," ",at);return {}
	g.player_survival.energy=100.0
	var item:="ECO_BUILD_"+key
	g.begin_build(item);g.queue_build(p);g.pump_build();g.cancel_build()
	if B.type_of(B.layer_at(w,p,B.layer(item)))!=item:
		print("PLACE_FAILED ",key," ",p," allowed=",B.layer_allowed(w,p,item)," safe=",B.safe_cell(w,p,item)," count=",E.counts(w).get(item,0));return {}
	return B.layer_at(w,p,B.layer(item))
## Visual-only noon fixture. The native clock is disabled and restored before
## any later transaction or snapshot; this is not simulated time advancement.
func capture_day(g,name:String,roof_id:String="")->float:
	if DisplayServer.get_name()=="headless":return -1.0
	var w=g.ecology;var prior:int=w.minute
	var smooth:bool=g.camera.position_smoothing_enabled
	var limits:Array=[g.camera.limit_left,g.camera.limit_top,g.camera.limit_right,g.camera.limit_bottom]
	var old_zoom:Vector2=g.camera.zoom
	if roof_id!="":
		g.camera.limit_left=-100000;g.camera.limit_top=-100000
		g.camera.limit_right=100000;g.camera.limit_bottom=100000
		g.camera.zoom=Vector2(2.0,2.0)
	w.minute=(prior/1440)*1440+720
	g.camera.position_smoothing_enabled=false;g.camera.reset_smoothing();g.camera.force_update_scroll()
	g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(3):
		await process_frame
	g.ecology_view.local_resource_minute=-1;g.ecology_view.sync_actors(false)
	g.ecology_view.refresh_roof_visibility(g.cell)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://qa_reports/"+name+".png")
	var alpha:float=-1.0
	if roof_id!="" and g.ecology_view.plants.has(roof_id):
		var shade:Polygon2D=g.ecology_view.plants[roof_id].get_parent().get_node_or_null("RoofDayShade")
		if shade!=null and shade.visible:alpha=shade.color.a
	w.minute=prior;g.climate_visual_minute=-1;g.refresh_climate_visual()
	g.ecology_view.refresh_roof_visibility(g.cell)
	g.camera.limit_left=limits[0];g.camera.limit_top=limits[1]
	g.camera.limit_right=limits[2];g.camera.limit_bottom=limits[3]
	g.camera.zoom=old_zoom
	g.camera.position_smoothing_enabled=smooth;g.camera.reset_smoothing()
	return alpha
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_STONE","ECO_RAW_METAL","ECO_QUARTZ","ECO_CORD","ECO_WOOD","ORANBERRY","PECHABERRY"]:
		bag.add(id,60)
	bag.add("ECO_CANTEEN_FULL",2);bag.add("ECO_CANTEEN",2)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for key in NEW:
		var item:String="ECO_BUILD_"+str(key)
		var recipe:String="build_"+str(key).to_lower()
		check(B.TYPES.has(item) and E.RECIPES.has(recipe),"registered "+key)
		if not B.TYPES.has(item) or not E.RECIPES.has(recipe):result();return
		check(B.texture(B.TYPES[item].art)!=null and g.PlayerUI.item_icon(item)!=null,"donor sprite "+key)
		g.player_survival.energy=100.0
		var before:Dictionary=E.counts(w).duplicate();var rr:Dictionary=E.RECIPES[recipe]
		var done:=E.complete(w,g.player_equipment,g.player_survival,recipe)
		check(done.ok and int(E.counts(w).get(item,0))==int(before.get(item,0))+1 and rr["in"].keys().all(func(id):return int(E.counts(w).get(id,0))==int(before.get(id,0))-int(rr["in"][id])),"paid craft "+key)
	var p:=site(g)
	check(p.x>=0,"clear native site")
	if p.x<0:result();return
	var window:=install(g,"WINDOW",p,p+Vector2i(0,1))
	var column:=install(g,"COLUMN",p+Vector2i(2,0),p+Vector2i(2,1))
	check(not window.is_empty() and not w.walkable(p) and B.boundary(w,p) and B.supporting_wall(w,p),"window blocks ground, forms boundary and supports roof")
	check(not column.is_empty() and B.supporting_wall(w,p+Vector2i(2,0)) and not B.boundary(w,p+Vector2i(2,0)),"column supports without wall")
	var gate:=install(g,"FENCE_GATE",p+Vector2i(3,0),p+Vector2i(3,1))
	check(not gate.is_empty() and not w.walkable(p+Vector2i(3,0)),"closed fence gate blocks native path")
	if not gate.is_empty():
		check(menu(g,gate,"resource_build_door") and gate.building.open and w.walkable(p+Vector2i(3,0)),"actual gate menu opens native path")
		check(menu(g,gate,"resource_build_door") and not gate.building.open and not w.walkable(p+Vector2i(3,0)),"actual gate menu closes native path")
	var road:=install(g,"ROAD",p+Vector2i(2,1),p+Vector2i(1,1))
	var foundation:=install(g,"FOUNDATION",p+Vector2i(0,1),p+Vector2i(1,1))
	check(not road.is_empty() and w.walkable(p+Vector2i(2,1)) and is_equal_approx(B.surface_cost(w,p+Vector2i(2,1)),0.75),"road surface discount")
	check(not foundation.is_empty() and w.walkable(p+Vector2i(0,1)),"foundation layer passable")
	var shelf:=install(g,"SHELF",p+Vector2i(0,2),p+Vector2i(0,1))
	check(not shelf.is_empty() and B.storage_capacity("ECO_BUILD_SHELF")==40,"shelf has shared capacity")
	if not shelf.is_empty():
		check(menu(g,shelf,"resource_build_storage") and is_instance_valid(g.storage_view) and g.storage_view.visible,"actual shelf storage menu")
		if is_instance_valid(g.storage_view):g.storage_view.hide()
		var before:int=E.counts(w).get("ECO_PLANK",0)
		check(B.transfer(w,shelf,g.cell,"ECO_PLANK",2,true) and E.counts(w).get("ECO_PLANK",0)==before-2 and shelf.building.storage.get("ECO_PLANK",0)==2,"shelf deposits actual items")
		check(B.transfer(w,shelf,g.cell,"ECO_PLANK",2,false) and E.counts(w).get("ECO_PLANK",0)==before,"shelf withdrawal conserves items")
	var stove:=install(g,"STOVE",p+Vector2i(1,2),p+Vector2i(1,1))
	check(not stove.is_empty(),"stove placed")
	if not stove.is_empty():
		check(E.can_work(w,g.player_equipment,g.player_survival,"cooked_fruit")!="","unlit stove cannot cook")
		var wood:int=E.counts(w).get("ECO_WOOD",0)
		check(menu(g,stove,"resource_build_fuel") and E.counts(w).get("ECO_WOOD",0)==wood-2 and B.lit(w,stove),"paid stove fuel via actual menu")
		check(E.can_work(w,g.player_equipment,g.player_survival,"cooked_fruit")=="","stove is native cooking station")
		check(menu(g,stove,"resource_build_cook") and g.craft_view.visible and g.craft_view.selected=="cooked_fruit","actual stove cooking menu")
		g.craft_view.hide()
	var tank:=install(g,"TANK",p+Vector2i(2,2),p+Vector2i(2,1))
	var pipe:=install(g,"PIPE",p+Vector2i(3,2),p+Vector2i(3,1))
	var sink:=install(g,"SINK",p+Vector2i(4,2),p+Vector2i(4,1))
	var drain:=install(g,"DRAIN",p+Vector2i(3,3),p+Vector2i(4,3))
	check(not tank.is_empty() and not pipe.is_empty() and not sink.is_empty() and not drain.is_empty(),"water network physically placed")
	if not tank.is_empty() and not pipe.is_empty() and not sink.is_empty() and not drain.is_empty():
		check(stand(g,p+Vector2i(2,1)) and B.operate(w,g.player_survival,tank,g.cell,"water_store") and tank.building.water==5,"finite tank water input")
		check(B.network_water(w,sink)==5 and B.network_water(w,drain)==5,"connected pipe routes actual inventory")
		check(stand(g,p+Vector2i(4,1)) and B.operate(w,g.player_survival,sink,g.cell,"water_fill") and tank.building.water==0 and B.network_water(w,sink)==0,"sink fills bottle without creating water")
		check(not B.operate(w,g.player_survival,sink,g.cell,"water_fill"),"empty network rejects fill")
		check(stand(g,p+Vector2i(2,1)) and B.operate(w,g.player_survival,tank,g.cell,"water_store"),"second finite input")
		check(stand(g,p+Vector2i(4,3)) and B.operate(w,g.player_survival,drain,g.cell,"water_drain") and tank.building.water==0,"drain debits actual tank")
		check(not B.operate(w,g.player_survival,drain,g.cell,"water_drain"),"empty drain cannot create water")
		check(stand(g,p+Vector2i(3,1)) and B.operate(w,g.player_survival,pipe,g.cell,"pack"),"remove empty pipe")
		check(stand(g,p+Vector2i(2,1)) and B.operate(w,g.player_survival,tank,g.cell,"water_store") and B.network_water(w,sink)==0,"disconnected sink cannot draw")
		g.player_survival.energy=100.0
		check(E.complete(w,g.player_equipment,g.player_survival,"build_barrel").ok,"crafted intermediate reservoir")
		var middle:=install(g,"BARREL",p+Vector2i(3,2),p+Vector2i(3,1))
		check(not middle.is_empty() and B.network_water(w,sink)==5 and B.network_water(w,tank)==5 and B.network_water(w,drain)==5,"reservoir links are transitive and deduplicated")
		if not middle.is_empty():
			check(stand(g,p+Vector2i(4,1)) and menu(g,sink,"resource_build_water_fill") and tank.building.water==0,"sink UI consumes connected tank after topology change")
	var sign:=install(g,"SIGN",p+Vector2i(1,-1),p+Vector2i(2,-1))
	check(not sign.is_empty() and w.walkable(p+Vector2i(1,-1)),"sign physically placed and passable")
	await capture_day(g,"building_components_noon_dec10")
	var room_site:=site(g)
	check(room_site.x>=0,"second clear site for room daylight")
	if room_site.x>=0:
		var center:=room_site+Vector2i(1,1)
		for recipe in ["build_wall","build_wall","build_wall","build_wall","build_window","build_roof"]:
			g.player_survival.energy=100.0
			check(E.complete(w,g.player_equipment,g.player_survival,recipe).ok,"paid daylight fixture "+recipe)
		var opening:=install(g,"WINDOW",center+Vector2i.UP,center+Vector2i.UP*2)
		var enclosed:=not opening.is_empty()
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
			var wall:=install(g,"WALL",center+d,center+d*2)
			enclosed=enclosed and not wall.is_empty()
		var roof:=install(g,"ROOF",center,center)
		check(enclosed and not roof.is_empty() and B.indoor(w,center),"window forms real covered room")
		var day:int=(w.minute/1440)*1440+720
		var night:int=(w.minute/1440)*1440
		var daylight:float=B.local_light(w,center,day)
		check(is_equal_approx(B.daylight_factor(w,center),0.85) and daylight>0.0 and B.local_light(w,center,night)==0.0,"window transmits daytime light but not night")
		var window_alpha:float=await capture_day(g,"building_window_noon_dec10",str(roof.get("id","")))
		if not opening.is_empty() and stand(g,center+Vector2i.UP*2):
			check(B.operate(w,g.player_survival,opening,g.cell,"pack"),"window removal invalidates room topology")
			var opaque:=install(g,"WALL",center+Vector2i.UP,center+Vector2i.UP*2)
			check(not opaque.is_empty() and B.indoor(w,center) and is_equal_approx(B.daylight_factor(w,center),0.16) and B.local_light(w,center,day)<daylight,"opaque wall reduces real daylight")
			check(stand(g,center),"sealed room stand")
			var sealed_alpha:float=await capture_day(g,"building_sealed_noon_dec10",str(roof.get("id","")))
			if DisplayServer.get_name()!="headless":
				check(window_alpha>=0.0 and sealed_alpha>window_alpha+0.05,"actual GPU roof shade responds to window")
	check(not B.layer_allowed(w,p+Vector2i(1,0),"ECO_BUILD_WELL"),"well rejects absent spring")
	var well:Dictionary={}
	var spring:Dictionary={}
	print("SPRINGS ",w.resource_kind_index.get("spring",[]).size()," map=",g.map_id)
	for id in w.resource_kind_index.get("spring",[]):
		var source:Dictionary=w.resources[id]
		print("SPRING_CANDIDATE ",id," ",source.cell," map=",w.region_id(w.pos(source.cell))," stock=",source.stock)
		if int(source.stock)<=0:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(source.cell)+d
			if not B.safe_cell(w,q,"ECO_BUILD_WELL"):continue
			for dd in w.DIRS:
				var at:Vector2i=q+dd
				if at==w.pos(source.cell) or not stand(g,at):continue
				well=install(g,"WELL",q,at)
				if not well.is_empty():spring=source;break
			if not well.is_empty():break
		if not well.is_empty():break
	check(not well.is_empty(),"well placed adjacent to real spring")
	if not well.is_empty():
		var prior:int=spring.stock
		var amount:=mini(10,prior)
		check(menu(g,well,"resource_build_water_pump") and int(spring.stock)==prior-amount and int(well.building.water)==amount,"well UI pumps finite spring stock")
		check(B.network_water(w,well)==amount,"well network reflects live pumped volume")
		await capture_day(g,"building_well_noon_dec10")
	check(clone(w)!=null,"canonical regional restore with new structures")
	root.remove_child(g);g.free();result()

