extends RefCounted
const FoodSearch=preload("res://runtime/ecology/ecology_food_search.gd")
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
## Dormant snapshot backend. No CaterpieWorld, geometry index, motor or
## fixed-step clock is instantiated here. Coarse resource allocation is
## by habitat; individual records are the materialization/identity ledger.
## Return an explicit boundary when a transaction requires a native owner.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Size=Profiles.Size
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Needs=preload("res://runtime/ecology/ecology_needs.gd")
const Reproduction=preload("res://runtime/ecology/ecology_reproduction.gd")
const Berries=preload("res://runtime/ecology/ecology_berries.gd")
const More=preload("res://runtime/ecology/ecology_habitats049.gd")
const Entity=preload("res://runtime/ecology/ecology_entities.gd")
const Nutrients=preload("res://runtime/ecology/ecology_plant_growth.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Identity=preload("res://runtime/ecology/ecology_individual.gd")
const Coarse=preload("res://runtime/ecology/ecology_cohort_kernel.gd")
const Social=preload("res://runtime/ecology/caterpie_social.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Courtship=preload("res://runtime/ecology/ecology_courtship.gd")
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const Habitat=preload("res://runtime/ecology/ecology_environment.gd")
const Waste=preload("res://runtime/ecology/ecology_waste.gd")
const Caves=preload("res://runtime/ecology/ecology_caves.gd")
const Nests=preload("res://runtime/ecology/ecology_nests.gd")
const Birds=preload("res://runtime/ecology/ecology_birds.gd")
const Meat=preload("res://runtime/ecology/ecology_meat.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Rules=preload("res://runtime/ecology/ecology_kanto_rules.gd")
const Generation=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const Tribes=preload("res://runtime/ecology/ecology_tribes.gd")
const Program=preload("res://runtime/ecology/ecology_skill_program.gd")
const Special=preload("res://runtime/ecology/ecology_special_food.gd")
const Migration=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const Channels=preload("res://runtime/ecology/ecology_water_channels.gd")
const HumanNPC=preload("res://runtime/ecology/ecology_human_npc.gd")
const Settlement=preload("res://runtime/ecology/ecology_human_settlement.gd")
const LegacyWorld=preload("res://runtime/ecology/ecology_world_legacy.gd")
const SECTOR:=24
const STEP_LIMIT:=8

## Ledger facade used only by existing resource/physiology owners. No
## geometry masks, pathfinding bodies, scene, native world or tick loop.
class Ledger:
	extends RefCounted
	const Climate=preload("res://runtime/ecology/ecology_climate.gd")
	const FoodSearch=preload("res://runtime/ecology/ecology_food_search.gd")
	const Entities=preload("res://runtime/ecology/ecology_entities.gd")
	const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
	const Birds=preload("res://runtime/ecology/ecology_birds.gd")
	const Caves=preload("res://runtime/ecology/ecology_caves.gd")
	const Meat=preload("res://runtime/ecology/ecology_meat.gd")
	const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
	const HumanNPC=preload("res://runtime/ecology/ecology_human_npc.gd")
	const SpecialFood=preload("res://runtime/ecology/ecology_special_food.gd")
	const Rodents=preload("res://runtime/ecology/ecology_rodents.gd")
	const Experience=preload("res://runtime/ecology/ecology_experience.gd")
	const Waste=preload("res://runtime/ecology/ecology_waste.gd")
	const Realtime=preload("res://runtime/ecology/ecology_realtime_combat.gd")
	const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
	const AmbientTransport=preload("res://runtime/ecology/ecology_ambient_transport.gd")
	const Materials=preload("res://runtime/ecology/ecology_material_transport.gd")
	const SpatialMotion=preload("res://runtime/ecology/ecology_spatial_motion.gd")
	const Motor=preload("res://runtime/ecology/ecology_motor.gd")
	const Defense=preload("res://runtime/ecology/ecology_defense.gd")
	const Habitat=preload("res://runtime/ecology/ecology_environment.gd")
	const Combat=preload("res://runtime/ecology/ecology_combat.gd")
	const Tribes=preload("res://runtime/ecology/ecology_tribes.gd")
	const Reproduction=preload("res://runtime/ecology/ecology_reproduction.gd")
	const Courtship=preload("res://runtime/ecology/ecology_courtship.gd")
	const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
	const RegionalGeneration=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
	const DIRS=[Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
	var resources:Dictionary;var soil:Dictionary;var animals:Dictionary;var water_cells:Dictionary;var caves:Dictionary;var totals:Dictionary;var events:Array
	var trainers:Dictionary={}
	var human_move:Callable
	var minute:int;var rng:=RandomNumberGenerator.new();var individual:Variant=null
	var map_width:int;var map_height:int;var environment_enabled:=true;var expanded_formal_kanto:=true;var player_obstacle:=Vector2i(-1,-1)
	var cells:Dictionary={}
	# A live transaction borrows the existing world index. Detached region
	# snapshots still build their own local index; no second live owner.
	var geometry_owner:WeakRef
	var crown_cell_index:Dictionary={}
	# Live-map reuse: native residents remain outside the dormant decision
	# registry, but their occupied bodies still constrain event placement.
	var detailed_records:Dictionary={}
	var touch_record:Callable
	var changed_record:Callable
	var spawned_ids:Array=[]
	# Derived only for this already scheduled transaction. A failed mature
	# stage may become legal after a real movement in the same boundary.
	var blocked_stages:Dictionary={}
	var resource_kind_index:Dictionary={};var geometry_shape_cache:Dictionary={};var tribes:Dictionary={};var cave_player:Dictionary={}
	var native_ground_static_epoch:=0
	var task_calendar=preload("res://runtime/ecology/ecology_task_calendar.gd").new()
	var facility_calendar:Array=[[],[],[]]
	var facility_membership:Dictionary={}
	var facility_pending:Dictionary={}
	# The live world owns the same derived route table as its near motors.
	# Detached transactions use an ordinary local table, never a save field.
	var journey_paths:Dictionary={}
	var player_previous:=Vector2i(-1,-1);var size_variation_enabled:=true;var kanto_test_profile:=true
	var realtime_combat_enabled:=true
	var spatial_motion_enabled:=true
	var motion_grid:Dictionary={};var space_segments:Dictionary={};var native_collision_enabled:=false;var native_index_enabled:=false;var continuous_space_enabled:=true
	var last_supply_minutes:=0
	var last_supply_water:=false
	var next_uid:int
	var next_tribe:int=1
	var duels:Dictionary={};var rampage_ids:Dictionary={}
	var unsupported_death:=""
	var ambient_energy:Dictionary={};var ambient_minute:=-1
	func _init(s:Dictionary,id:String,live_source=null):
		next_uid=int(s.next_uid);next_tribe=int(s.get("next_tribe",1))
		resources=s.resources;soil=s.soil;animals=s.animals;water_cells=s.water_cells;caves=s.get("caves",{});totals=s.totals;events=s.events;minute=int(s.minute)
		tribes=s.get("tribes",{});set_meta("region_id",id)
		if live_source!=null:set_meta("regional_migration_enabled",live_source.get_meta("regional_migration_enabled",false))
		trainers=s.get("trainers",{})
		set_meta("exact_shared_admission",false);set_meta("exact_branch_search_context",false)
		ambient_energy=s.get("ambient_energy",{});ambient_minute=int(s.get("ambient_minute",-1))
		rng.seed=int(s.rng_seed);rng.state=int(s.rng_state)
		var dims:=Atlas.dimensions(id);map_width=dims.x;map_height=dims.y
		# A live habitat transaction aliases the canonical resource tables.
		# Reuse only derived, immutable terrain arrays and the topology
		# index replaced atomically by Basins.rebuild. The snapshot-only
		# constructor continues to derive geometry independently.
		var same_source:bool=live_source!=null and is_same(live_source.resources,resources) and is_same(live_source.water_cells,water_cells) and live_source.get_meta("region_id",Atlas.ANCHOR)==id and live_source.map_width==map_width and live_source.map_height==map_height
		if id!=Atlas.ANCHOR:
			set_meta("regional_climate",live_source.get_meta("regional_climate",{}) if same_source else Atlas.tile(id,Atlas.SEED,totals.get(Atlas.GEOGRAPHY,false),totals.get(Atlas.PlanGeo.VERSION,false),totals.get(Atlas.PlanGeo.COAST_REVISION,false)))
		if same_source:
			journey_paths=live_source.journey_paths
			for cache_name in ["surface_height_cache","marine_column_cache","planned_road_index"]:
				if live_source.has_meta(cache_name):set_meta(cache_name,live_source.get_meta(cache_name))
			if not live_source.get_meta("water_basin_index",{}).is_empty():
				set_meta("water_basin_index",live_source.get_meta("water_basin_index"))
				geometry_owner=weakref(live_source)
				borrow_geometry(live_source)
				return
		var basins:Dictionary={}
		for r in resources.values():
			if r.kind=="water":
				for k in r.environment.get("basin_cells",[]):basins[k]=r.id
		set_meta("water_basin_index",basins)
		var roads:Dictionary={}
		for i in totals.get("kanto_transport_v1",[]):roads[Vector2i(int(i)%map_width,int(int(i)/map_width))]=true
		set_meta("planned_road_index",roads);_rebuild_geometry()
	func pos(p:Array)->Vector2i:return Vector2i(int(p[0]),int(p[1]))
	func xy(p:Vector2i)->Array:return [p.x,p.y]
	func key(p:Vector2i)->String:return "%d,%d"%[p.x,p.y]
	func inside(p:Vector2i)->bool:return p.x>=0 and p.y>=0 and p.x<map_width and p.y<map_height
	func distance(p:Vector2i,q:Vector2i)->int:return absi(p.x-q.x)+absi(p.y-q.y)
	func resource_at(p:Vector2i)->String:return str(cells.get(p,""))
	func duel_of(_uid:String)->String:return ""
	func need_factor()->float:return 0.55 if kanto_test_profile else 1.0
	func biology_pending()->bool:return false
	func region_id(p:Vector2i)->int:return 290001 if p.x<32 else 290002
	func supply_path(a:Dictionary,stands:Array,radius:int)->Array:
		var macro=load("res://runtime/ecology/ecology_snapshot_cohorts.gd")
		return macro.physical_supply_path(self,a,stands,radius,macro.movement_context(self,a))
	func coarse_human_move(a:Dictionary,p:Vector2i,radius:int)->bool:
		return human_move.is_valid() and bool(human_move.call(a,p,radius))
	func indexed_resource_ids(kind:String,p:Vector2i,radius:int)->Array:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		var out:Array=[]
		var candidates:Array=owner.indexed_resource_ids(kind,p,radius) if owner!=null else resource_kind_index.get(kind,[])
		for id in candidates:
			if resources.has(id) and (radius<0 or distance(p,pos(resources[id].cell))<=radius):out.append(id)
		return out
	func indexed_banks(center:Vector2i,limit:int)->Array:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:return owner.indexed_banks(center,limit)
		var cache:Dictionary=get_meta("human_bank_cache",{})
		if cache.get("epoch",-1)!=native_ground_static_epoch:
			var seen:Dictionary={}
			for row in water_cells.values():
				for d in DIRS:
					var q:Vector2i=pos(row)+d
					if not water_cells.has(key(q)) and walkable(q):seen[q]=true
			var banks:Array=seen.keys()
			banks.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
			cache={"epoch":native_ground_static_epoch,"banks":banks}
			set_meta("human_bank_cache",cache)
		return cache.banks.filter(func(q):return distance(center,q)<=limit) if limit>=0 else cache.banks
	func walkable(p:Vector2i)->bool:return inside(p) and (Entities.Buildings.water_support(self,p,resources) if water_cells.has(key(p)) else not Entities.solid(resources.get(resource_at(p),{})))
	func crown_roots(p:Vector2i)->Array:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:return owner.crown_roots(p)
		if crown_cell_index.has(p):return crown_cell_index[p]
		var roots:Array=[]
		for y in range(-2,3):
			for x in range(-2,3):
				var at:=p+Vector2i(x,y)
				if resources.get(resource_at(at),{}).get("kind","")=="tree":roots.append(at)
		crown_cell_index[p]=roots
		return roots
	func building_topology_owner():
		return geometry_owner.get_ref() if geometry_owner!=null else null
	func borrow_geometry(owner)->void:
		cells=owner.cell_index;resource_kind_index=owner.resource_kind_index
		task_calendar=owner.task_calendar
		facility_calendar=owner.facility_calendar;facility_membership=owner.facility_membership;facility_pending=owner.facility_pending
		journey_paths=owner.journey_paths
		crown_cell_index.clear()
		native_ground_static_epoch+=1
		if has_meta("building_rooms"):remove_meta("building_rooms")
		if has_meta("building_heat_sites"):remove_meta("building_heat_sites")
	func refresh_resource_geometry(r:Dictionary)->void:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:
			owner.refresh_resource_geometry(r);borrow_geometry(owner)
			return
		native_ground_static_epoch+=1;geometry_shape_cache.clear();crown_cell_index.clear()
		if not is_same(resources.get(r.id,{}),r) or resource_at(pos(r.cell))!=r.id:_rebuild_geometry()
	func _rebuild_geometry()->void:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:
			owner._rebuild_geometry()
			borrow_geometry(owner)
			return
		native_ground_static_epoch+=1
		cells={};resource_kind_index={};crown_cell_index.clear()
		var leaves:Array=[]
		for r in resources.values():
			if not resource_kind_index.has(r.kind):resource_kind_index[r.kind]=[]
			resource_kind_index[r.kind].append(r.id)
			if r.kind=="leaf":
				if str(r.get("carrier",""))=="":leaves.append(r)
			elif r.kind!="water":Entities.Buildings.choose_primary(self,cells,r)
		Entities.Buildings.facility_rebuild(self)
		for r in leaves:
			var p:=pos(r.cell)
			if not cells.has(p):cells[p]=r.id
	# Detached regions read sparse height edits directly. No AStar graph
	# exists there; invalidate only the existing geometry query epoch.
	func commit_height_geometry(changed:Dictionary)->void:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:
			owner.commit_height_geometry(changed);borrow_geometry(owner)
		else:
			native_ground_static_epoch+=1;geometry_shape_cache.clear()
	func commit_structure_geometry(ids:Array)->void:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:
			owner.commit_structure_geometry(ids);borrow_geometry(owner)
		else:_rebuild_geometry()
	func reindex_leaf_at(p:Vector2i)->void:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:
			owner.reindex_leaf_at(p)
			return
		_rebuild_geometry()
	func solid_candidates(rect:Rect2i)->Array:
		var out:Array=[]
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:
			# Same cell topology as the detailed motor. Preserve the ledger's
			# live-solid result (damage/stock can change within this event).
			for row in owner.solid_candidates(rect):
				if Entities.solid(resources.get(row[1],{})):out.append(row)
			return out
		for y in range(rect.position.y,rect.end.y):
			for x in range(rect.position.x,rect.end.x):
				var p:=Vector2i(x,y);var id:String=resource_at(p)
				if id!="" and Entities.solid(resources[id]):out.append([p,id])
		return out
	func movement_energy_factor()->float:return 0.5
	func visible_body(a:Dictionary)->bool:return not a.has("containment") and not a.has("underground") and not a.get("predation_consumed",false) and (a.alive or int(a.get("corpse_until",-1))>minute)
	func branch_slot(a:Dictionary)->int:return int(a.get("branch_slot",-1))
	func event(kind:String,uid:String,details:Dictionary={})->void:
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:owner.note_structure_event(kind,details)
		var e:Dictionary={"minute":minute,"kind":kind,"uid":uid,"data":details.duplicate(true)}
		events.append(e)
		preload("res://runtime/ecology/ecology_world_legacy.gd").record(totals,e,animals)
		HumanNPC.notify_change(self,kind,uid,details)
		if LegacyWorld.EXPOSURE_RULES.has(kind):LegacyWorld.expose(self,e)
		if kind in ["egg_laid","hatch","evolution","courtship_completed"] and animals.has(uid):Relations.remember(animals[uid],e)
		if kind=="wound_healed" and animals.has(uid):Experience.lived_event(self,animals[uid],kind,details)
		if kind in ["wound_received","infection_started"] and changed_record.is_valid():changed_record.call(uid)
		if kind=="egg_laid":
			for parent in details.get("parents",[]):
				if animals.has(parent):Relations.remember(animals[parent],e)
		if events.size()>500:events.pop_front()
	func load_identity()->bool:
		if individual!=null:return true
		individual=Identity.new();return individual.load_family(true)
	func die(a:Dictionary,cause:String="unknown",killer:String="")->void:
		# Preserve actual cave and branch anchors on death. Admission has
		# excluded active carried or interpersonal transactions.
		if not a.alive:return
		if not load_identity():unsupported_death=a.uid;return
		Waste.deposit(self,a,true)
		if a.has("material_carry"):Materials.lose(self,a,"remote_death")
		if a.has("cave_food"):
			var pack:Dictionary=a.cave_food
			var k:String="cave_"+str(pack.kind)+"_lost";totals[k]=int(totals.get(k,0))+int(pack.amount)
			a.erase("cave_food")
		if a.has("underground"):
			var c:Dictionary=caves[a.underground.cave];a.underground.erase("motion")
			if c.dig.get("uid","")==a.uid:c.dig={}
		if a.attached!="":Nests.release_egg(self,a)
		for field in ["bird_survey","bird_detail","bird_fledge","bird_warn","bird_avoid","region_journey","ko_danger_since","ko_recover_at","forage_search","space_route_goal"]:a.erase(field)
		a.alive=false;a.hp=0;a.hp_residual=0.0;a.status="NONE";a.status_turns=0;a.activity="dead";a.target=""
		if a.has("space_airborne"):a.space_airborne=false;a.flight_level=0
		SpatialMotion.release(a);a.death_minute=minute;a.corpse_until=minute+720
		Tribes.leave(self,a.uid,"death");totals.deaths+=1
		var detail:Dictionary={"cell":a.cell.duplicate(),"corpse_until":a.corpse_until,"species":a.species_id,"cause":cause,"killer":killer,"remote_cohort":true}
		Relations.remember(a,{"kind":"death","minute":minute,"data":detail});event("death",a.uid,detail)
		Meat.generate(self,a,cause,killer)
	func add_resource(id:String,kind:String,p:Vector2i,capacity:int)->void:
		# Native propagation is permitted only at verified existing substrate.
		var owner=geometry_owner.get_ref() if geometry_owner!=null else null
		if owner!=null:
			owner.add_resource(id,kind,p,capacity)
			if resources.has(id):Entities.make(self,resources[id],true)
			borrow_geometry(owner)
			return
		resources[id]={"id":id,"kind":kind,"cell":xy(p),"stock":capacity,"capacity":capacity,"occupants":[],"pollinated":0}
		Entities.make(self,resources[id],true);cells[p]=id
		if not resource_kind_index.has(kind):resource_kind_index[kind]=[]
		resource_kind_index[kind].append(id)
		if kind=="structure":facility_pending[id]=true
		native_ground_static_epoch+=1

# A dormant event has no continuous body path, but its endpoint uses the
# original solid geometry and rejects collisions/projection overlap. No
# actor is moved to make a birth or evolution succeed.
static func site_overlap(shape:Array,point:Vector3,bs:Array,other:Vector3)->bool:
	var span:Vector3=Vector3(shape[0])+Vector3(bs[0]);var delta:Vector3=(point-other).abs()
	if delta.x<span.x and delta.y<span.y and delta.z<span.z:return true
	return Space.projection_area(shape[1],point,bs[1],other)>minf(float(shape[1].z),float(bs[1].z))*Space.MAX_BODY_OCCLUSION

# Within a single read-only candidate search, reuse the same actual body
# locations and shapes. The scope ends before a successful paid move.
static func stage_site(w:Ledger,a:Dictionary,p:Vector2i,portal:bool=false,context:Variant=null)->bool:
	if not portal and Caves.near_portal(w,p,2):return false
	if Profiles.aquatic_resident(a) and not Entity.Basins.supports(w,a,p):return false
	var point:=Vector3(p.x*32.0,p.y*32.0,0.0)
	var shape:Array=Space.cached_shape(w,a)
	if not Space.solid_clear(w,a,point,point,shape):return false
	if context is Dictionary:
		if not context.has("bodies"):
			var bodies:Array=[]
			for table in [w.animals,w.detailed_records]:
				var detailed:=is_same(table,w.detailed_records)
				for b in table.values():
					if b.uid==a.uid or not w.visible_body(b):continue
					var at:=cell(b.cell)
					bodies.append([detailed,at,Space.location(w,b,at,int(b.get("flight_level",0)),Space.airborne(b)),Space.cached_shape(w,b)])
			context.bodies=bodies
		for row in context.bodies:
			if row[0] and w.distance(p,row[1])>8:continue
			if site_overlap(shape,point,row[3],row[2]):return false
		return true
	for table in [w.animals,w.detailed_records]:
		var detailed:=is_same(table,w.detailed_records)
		for b in table.values():
			if b.uid==a.uid or not w.visible_body(b):continue
			var at:=cell(b.cell)
			if detailed and w.distance(p,at)>8:continue
			var other:=Space.location(w,b,at,int(b.get("flight_level",0)),Space.airborne(b))
			if site_overlap(shape,point,Space.cached_shape(w,b),other):return false
	return true

## Shared stationary bodies for one bounded remote movement decision.
## Reuse the native swept collision kernel instead of checking terrain
## alone and allowing a coarse path to pass through intervening bodies.
static func movement_context(w:Ledger,a:Dictionary)->Array:
	var rows:=Space.sweep_context(w,a)
	var own:Vector3=Space.cached_shape(w,a)[0]
	for b in w.detailed_records.values():
		if b.uid==a.uid or not w.visible_body(b):continue
		var p:=Space.current_point(w,b);var shape:=Space.cached_shape(w,b)
		rows.append([p,p,p,own+Vector3(shape[0]),shape[1],false])
	return rows
static func swept_prefix(w:Ledger,a:Dictionary,path:Array,context:Array)->int:
	var from:=Space.current_point(w,a);var count:=0
	# Reuse the same exact per-edge broadphase already used by migration.
	# The rows include nearby detailed bodies and remain unchanged until
	# this query returns. Never retain the derived bounds after movement.
	var scoped:bool=w.get_meta("remote_scoped_sweeps",true) and context.size()>4
	var prepared:Array=Space.prepare_local_context(context) if scoped else []
	for step in path:
		var to:=Vector3(step.x*32.0,step.y*32.0,0.0)
		var rows:Array=Space.local_context(a,from,to,context,prepared) if scoped else context
		if not Space.permits(w,a,from,to,rows):break
		from=to;count+=1
	return count

# One elapsed movement primitive for remote resource and migration jobs.
# A route is not an arrival or an intake. Only its legal, paid prefix is
# executed; the unchanged remainder remains the actual next job.
static func route_record(w:Ledger,a:Dictionary,action:String,goal:Vector2i,path:Array,resource:String="",source:Vector2i=Vector2i(-1,-1))->Dictionary:
	var row:Dictionary={"action":action,"goal":goal,"resource":resource,"source":source,"at":cell(a.cell),"points":path,"cursor":0}
	w.journey_paths[a.uid]=row
	return row
static func current_route(w:Ledger,a:Dictionary,action:String)->Dictionary:
	var row:Dictionary=w.journey_paths.get(a.uid,{})
	if row.get("action","")!=action:return {}
	if row.get("at")!=cell(a.cell) or int(row.cursor)>=row.points.size():
		w.journey_paths.erase(a.uid);return {}
	return row
static func execute_route(w:Ledger,a:Dictionary,row:Dictionary,minutes:int,context:Variant=null)->Dictionary:
	var from:=cell(a.cell);var cursor:int=row.cursor
	var count:=mini(row.points.size()-cursor,int(minutes/2))
	if count<=0:return {}
	var unit_cost:=0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
	while count>0 and float(a.energy)<float(count)*unit_cost+8.0:count-=1
	if count<=0:return {}
	var path:Array=row.points.slice(cursor,cursor+count)
	if w.distance(from,path[0])!=1:
		w.journey_paths.erase(a.uid);return {}
	if context==null:context=movement_context(w,a)
	var n:=swept_prefix(w,a,path,context)
	while n>0 and not stage_site(w,a,path[n-1],true):n-=1
	if n<=0:
		# Actual obstruction, not a periodic expiry, invalidates the route.
		w.journey_paths.erase(a.uid);return {}
	return commit_route(w,a,row,n,count,float(n)*unit_cost)
static func commit_route(w:Ledger,a:Dictionary,row:Dictionary,n:int,limit:int,cost:float)->Dictionary:
	var from:=cell(a.cell);var cursor:int=row.cursor;var dest:Vector2i=row.points[cursor+n-1]
	Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(dest);a.erase("rt_position");a.target="";a.activity="rest"
	Entity.Next.step(w,a);w.last_supply_minutes=n*2
	row.cursor=cursor+n;row.at=dest
	if int(row.cursor)>=row.points.size() or n<limit:w.journey_paths.erase(a.uid)
	return {"from":w.xy(from),"to":a.cell,"cells":n,"energy":cost}
static func route_receipt(s:Dictionary,w:Ledger,a:Dictionary,row:Dictionary,paid:Dictionary,water:bool)->void:
	w.last_supply_water=water;inc(s,"steps",int(paid.cells))
	var data:Dictionary={"resource":row.get("receipt_resource",row.resource),"from":paid.from,"to":paid.to,"path_cells":paid.cells,"water":water,"energy":paid.energy}
	if row.get("regional_water",false):data.regional_water=true
	receipt(s,a.uid,"remote_supply_approach",data)
static func supply_route_valid(s:Dictionary,w:Ledger,a:Dictionary,row:Dictionary,water:bool)->bool:
	var source:Vector2i=row.source
	if water:
		var rid:=Entity.Basins.id_at(w,source)
		return rid!="" and row.resource.begins_with(rid+":") and w.resources.has(rid) and int(w.resources[rid].stock)>0 and Entity.potable_at(w,source) and w.distance(row.goal,source)<=1
	var r:Dictionary=w.resources.get(row.resource,{})
	if r.is_empty() or cell(r.cell)!=source:return false
	if Profiles.get_profile(a).diet=="mineral" and r.kind in ["ore","rock"]:return w.Materials.source_stock(w,r,"stone")>0
	var f:=food_row(s,a,r,true,false)
	return not f.is_empty() and int(f.stock)>0

## The same physical BFS used for live interaction approaches. It is
## invoked only on a rejected coarse path, with one scoped body view.
static func physical_supply_path(w:Ledger,a:Dictionary,goals:Array,steps:int,context:Array)->Array:
	var here:=cell(a.cell);var origin:=Space.current_point(w,a)
	var scoped:bool=w.get_meta("remote_scoped_sweeps",true) and context.size()>4
	var prepared:Array=Space.prepare_local_context(context) if scoped else []
	return Reach.physical_path(w,here,goals,steps,{},func(f:Vector2i,t:Vector2i):
		if not Entity.surface_passable(w,a,t):return false
		var from:Vector3=origin if f==here else Vector3(f.x*32.0,f.y*32.0,0)
		var to:=Vector3(t.x*32.0,t.y*32.0,0)
		var rows:Array=Space.local_context(a,from,to,context,prepared) if scoped else context
		return Space.permits(w,a,from,to,rows))

# Same vacancy decision as the detailed motor. The dormant transaction
# consumes elapsed work and energy and may only settle a clear endpoint.
static func stage_yield(s:Dictionary,w:Ledger,a:Dictionary,minutes:int)->int:
	if minutes<5:return 0
	var choice:=Space.stage_yield_goal(w,a)
	if choice.is_empty() or not stage_site(w,a,choice.goal,true):return 0
	var cost:=0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
	if a.energy<cost+8.0:return 0
	var before:Array=a.cell.duplicate()
	Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(choice.goal);a.erase("rt_position");a.target="";a.activity="rest"
	Entity.Next.step(w,a);inc(s,"steps",1)
	if w.changed_record.is_valid():w.changed_record.call(a.uid)
	receipt(s,a.uid,"nursery_space_yield",{"waiting":choice.waiting,"from":before,"to":a.cell,"energy":cost,"minutes":5,"before":choice.before,"after":choice.after})
	return 5

# A perch is a real occupied slot, not a permanent life-stage lock.
# Depart only along a swept, paid descent and release exactly that slot.
static func branch_depart(w:Ledger,a:Dictionary,minutes:int)->int:
	if a.attached=="" or not w.resources.has(a.attached) or not Profiles.mobile(a) or Birds.dependent(a):return 0
	var r:Dictionary=w.resources[a.attached];var origin:=Motor.point3(w,a);var p:=Profiles.get_profile(a)
	var sites:Array=[];var root:=cell(r.cell)
	var radius:=4 if Profiles.flies(a) else 1
	for distance in range(1,radius+1):
		for dy in range(-distance,distance+1):
			for dx in range(-distance,distance+1):
				if absi(dx)+absi(dy)==distance:sites.append(root+Vector2i(dx,dy))
	var sites_context:Dictionary={}
	for q in sites:
		if not w.walkable(q) or not stage_site(w,a,q,true,sites_context):continue
		var dest:=Vector3(q.x*32.0,q.y*32.0,0.0)
		var length:float=-1.0
		if Profiles.flies(a):length=flight_length(w,a,origin,dest)
		else:
			var route:=Motor.route3(w,a,origin,dest,r.id,"climb",w.resources)
			if route.size()<2:continue
			length=0.0
			for i in range(1,route.size()):
				var f:=Motor.unpack3(route[i-1]);var t:=Motor.unpack3(route[i])
				if not Space.permits(w,a,f,t):length=-1.0;break
				length+=f.distance_to(t)
		if length<0.0:continue
		var time:=maxi(5,ceili(length/32.0*2.0));var cost:=length/32.0*0.16*Size.inertia(a,p)*w.movement_energy_factor()
		if time>minutes or a.energy<cost+8:continue
		Size.pay_energy(a,float(a.energy)-cost);r.occupants.erase(a.uid);a.attached="";a.erase("branch_slot");a.erase("rt_position");a.cell=w.xy(q);a.space_airborne=false;a.flight_level=0;a.activity="rest";a.target=""
		if a.has("bird_home") and not Birds.dependent(a):Birds.Life.finish_fledge(w,a,"remote_paid_departure")
		w.event("remote_branch_departure",a.uid,{"tree":r.id,"cell":a.cell,"minutes":time,"energy":cost})
		return time
	return 0

static func flight_length(w:Ledger,a:Dictionary,origin:Vector3,dest:Vector3)->float:
	if origin.distance_to(dest)<0.01:return 0.0
	if not Profiles.flies(a):return -1.0
	# Direct flight or a legal climb/cruise/descent through existing airspace.
	# All legs are checked by the same native swept geometry owner.
	var height:=maxf(88.0,maxf(origin.z,dest.z)+32.0)
	for points in [[origin,dest],[origin,Vector3(origin.x,origin.y,height),Vector3(dest.x,dest.y,height),dest]]:
		if height>36.0+float(Space.BANDS-1)*Space.HEIGHT_PX and points.size()>2:continue
		var length:=0.0;var valid:=true
		for i in range(1,points.size()):
			var f:Vector3=points[i-1];var t:Vector3=points[i]
			if not Space.permits(w,a,f,t):valid=false;break
			length+=f.distance_to(t)
		if valid:return length
	return -1.0

static func perch_plan(w:Ledger,a:Dictionary,r:Dictionary,origin:Vector3,minutes:int)->Dictionary:
	if minutes<5 or a.energy<25 or not Profiles.flies(a) or r.kind!="tree" or not Entity.solid(r) or not w.load_identity():return {}
	var site:=Vector2i(-1,-1)
	for d in w.DIRS:
		var q:=cell(r.cell)+Vector2i(d)
		if w.walkable(q):site=q;break
	if site.x<0:return {}
	for slot in range(Entity.tree_slots(r)):
		if (a.attached!=r.id or w.branch_slot(a)!=slot) and not Nests.slot_free(w,r,slot):continue
		if not Space.branch_load_clear(w,a,r,slot):continue
		var dest:=Space.branch_position(w,r,slot);var length:=flight_length(w,a,origin,dest)
		if length<0:continue
		var time:=maxi(5,ceili(length/32.0*2.0));var cost:=length/32.0*0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
		if time<=minutes and a.energy>=cost+20:return {"tree":r.id,"slot":slot,"cell":w.xy(site),"minutes":time,"energy":cost,"length":length}
	return {}

static func perch_commit(w:Ledger,a:Dictionary,plan:Dictionary)->void:
	if a.attached!="" and w.resources.has(a.attached):w.resources[a.attached].occupants.erase(a.uid)
	var r:Dictionary=w.resources[plan.tree];r.occupants.append(a.uid);a.attached=r.id;a.branch_slot=plan.slot;a.cell=plan.cell.duplicate();a.erase("rt_position");a.space_airborne=false;a.flight_level=0;a.activity="rest";a.target=r.id
	Size.pay_energy(a,float(a.energy)-float(plan.energy));w.event("remote_perch_arrival",a.uid,{"tree":r.id,"slot":plan.slot,"minutes":plan.minutes,"energy":plan.energy})

# Parents can provision a dependent chick only by a complete feasible
# round trip to a real source and a free physical perch. Native feeding
# consumes the carried stock once and maintains the original family ledger.
static func bird_provision(s:Dictionary,w:Ledger,budgets:Dictionary,children:Variant=null)->int:
	var fed:=0
	for child_id in (w.animals.keys() if children==null else children):
		var child:Dictionary=w.animals.get(child_id,{})
		if child.is_empty():continue
		if not Birds.dependent(child) or child.hp<=0 or (child.hunger<40 and child.thirst<45) or not w.resources.has(child.bird_home):continue
		var tree:Dictionary=w.resources[child.bird_home];var water:bool=child.thirst>=45 and child.thirst>child.hunger
		for uid in child.parents:
			var a:Dictionary=w.animals.get(uid,{});var available:int=budgets.get(uid,0)
			if a.is_empty() or available<15 or not a.alive or a.is_egg or a.hp<=0 or a.hunger>=65 or a.thirst>=70 or a.energy<30 or not Profiles.flies(a) or a.has("underground") or a.has("bird_carry"):continue
			var here:=cell(a.cell);var rows:Array=[];var radius:=mini(16,int((available-5)/2))
			if water:
				var dist:=Reach.distances(w,here,radius,{})
				for q in dist:
					for d in w.DIRS:
						var wet:Vector2i=q+d
						if not Entity.potable_at(w,wet):continue
						var rid:=Entity.Basins.id_at(w,wet)
						if rid!="" and w.resources[rid].stock>0:rows.append({"id":rid,"stand":q,"distance":dist[q]+w.distance(q,cell(tree.cell))});break
			else:
				for rid in w.indexed_resource_ids("seed",here,radius):
					var r:Dictionary=w.resources[rid]
					if r.stock<=0:continue
					for d in [Vector2i.ZERO]+Array(w.DIRS):
						var q:=cell(r.cell)+Vector2i(d)
						if w.walkable(q):rows.append({"id":rid,"stand":q,"distance":w.distance(here,q)+w.distance(q,cell(tree.cell))})
			var supplied:=false
			for row in Coarse.nearest(rows,12):
				var q:Vector2i=row.stand
				if not stage_site(w,a,q,true):continue
				var source:=Vector3(q.x*32.0,q.y*32.0,0.0);var length:=flight_length(w,a,Motor.point3(w,a),source)
				if length<0:continue
				var travel:=maxi(5,ceili(length/32.0*2.0));var cost:=length/32.0*0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
				var perch:=perch_plan(w,a,tree,source,available-travel-5)
				if perch.is_empty() or a.energy<cost+float(perch.energy)+26 or not w.load_identity():continue
				var r:Dictionary=w.resources[row.id];var n:=mini(5,int(r.stock))
				if n<=0:continue
				r.stock-=n;Size.pay_energy(a,float(a.energy)-cost);perch_commit(w,a,perch)
				var kind:="water" if water else "seed"
				a.bird_carry={"kind":kind,"amount":n,"child":child.uid,"resource":r.id}
				w.event("chick_food_collected",uid,{"resource":r.id,"kind":kind,"amount":n,"child":child.uid})
				if Birds.feed_child(w,a,child):
					budgets[uid]=available-travel-int(perch.minutes)-5;fed+=1;supplied=true;break
			if supplied:break
	return fed

static func hatch(w:Ledger,a:Dictionary,remember:bool=true)->bool:
	if not a.is_egg or int(a.stage_age)<Reproduction.incubation(a) or not w.load_identity():return false
	var next:=a.duplicate(true);next.is_egg=false
	if a.has("underground"):
		var c:Dictionary=w.caves[a.underground.cave]
		if not Caves.floor_clear(c,next,Vector2(cell(a.underground.cell))*32) or (Profiles.aquatic_resident(next) and not Caves.RiverLife.egg_site(w,c,next,cell(a.underground.cell))):return false
		if not c.portals.any(func(e):return e.open and float(e.width)>=Caves.required_width(next) and not Caves.path(c,cell(a.underground.cell),cell(e.inside),Caves.required_width(next)).is_empty()):return false
	elif a.attached!="":
		if not Space.stage_clear(w,a,a.species_id,false):return false
	else:
		if not stage_site(w,next,cell(a.cell)):
			if remember:w.blocked_stages[a.uid]=true
			return false
	if not w.individual.hatch(a):return false
	a.stage_age=0;a.activity="hatch";a.hunger=30;w.totals.hatches+=1
	if Profiles.bird(a):Birds.hatched(w,a)
	Nests.release_egg(w,a)
	if a.has("underground") and Profiles.rodent(a):a.rodent_feeds=0;a.rodent_nursery=a.underground.cave
	w.event("hatch",a.uid,{"remote_cohort":true});return true

## Recheck only stages already due and already processed in this event
## boundary. The original hatch owner still checks actual occupancy and
## inheritance; no clock jump, relocation, deletion or collision bypass.
static func retry_stages(w:Ledger)->void:
	for uid in w.blocked_stages:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not a.alive or not a.is_egg:continue
		if hatch(w,a,false) and w.changed_record.is_valid():w.changed_record.call(uid)
	w.blocked_stages.clear()

static func evolve_adult(w:Ledger,a:Dictionary)->bool:
	var p:=Profiles.get_profile(a)
	if not Profiles.stage(a,"adult") or Profiles.bird(a) or Profiles.rodent(a) or a.age<1440 or not p.has("evolution") or int(a.level)<int(p.evolution_level) or a.has("underground") or a.has("skill_chain"):return false
	if not w.load_identity():return false
	var catalog:Dictionary=Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
	var before:String=a.species_id;var target:String=p.evolution
	if not catalog.native_evolution_edges.any(func(e):return e[0]==before and e[1]==target and e[2]=="Level" and int(a.level)>=int(e[3])):return false
	var next:=a.duplicate(true);next.species_id=target
	if not stage_site(w,next,cell(a.cell)) or not w.individual.evolve(a,target,int(a.level)):return false
	a.stage_age=0;w.totals.evolutions+=1;w.event("evolution",a.uid,{"from":before,"to":target,"level":a.level,"remote_cohort":true});return true

static func evolve_stage(w:Ledger,a:Dictionary,target:String,level:int)->bool:
	if not w.load_identity() or a.has("skill_chain"):return false
	var before:String=a.species_id;var catalog:Dictionary=Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
	if not catalog.native_evolution_edges.any(func(e):return e[0]==before and e[1]==target and e[2]=="Level" and level>=int(e[3]) and int(a.level)>=level):return false
	if not Space.stage_clear(w,a,target,false) or not w.individual.evolve(a,target,level):return false
	a.stage_age=0;w.totals.evolutions+=1;w.event("evolution",a.uid,{"from":before,"to":target,"level":level,"remote_cohort":true});return true

# Use the native climb route, swept body/branch geometry and actual tree
# occupancy. The interval must pay for both approach and silk work.
static func pupate(w:Ledger,a:Dictionary,minutes:int)->bool:
	if not Profiles.larva_ready(a) or not w.load_identity() or a.has("underground") or a.has("skill_chain"):return false
	var p:=Profiles.get_profile(a);var spin:int=p.spin_minutes;var available:=minutes
	if a.attached=="":
		var here:=cell(a.cell);var radius:=mini(12,maxi(0,int((minutes-spin-5)/2)))
		if minutes<spin+5:return false
		var dist:=Reach.distances(w,here,radius,{})
		var options:Array=[]
		for rid in w.indexed_resource_ids("tree",here,radius+1):
			var r:Dictionary=w.resources[rid]
			if not Entity.solid(r):continue
			for d in w.DIRS:
				var q:=cell(r.cell)+Vector2i(d)
				if dist.has(q):options.append({"id":rid,"distance":dist[q],"stand":q})
		var placed:=false
		for row in Coarse.nearest(options,12):
			var r:Dictionary=w.resources[row.id];var q:Vector2i=row.stand;var path:=route_to(dist,here,q,false)
			if (q!=here and path.is_empty()) or not stage_site(w,a,q,true):continue
			var point:=Motor.point(a);var from:=Vector3(point.x,point.y,0.0);var clear:=true
			for step in path:
				var to:=Vector3(step.x*32.0,step.y*32.0,0.0)
				if not Space.permits(w,a,from,to):clear=false;break
				from=to
			if not clear:continue
			for slot in range(Entity.tree_slots(r)):
				if r.occupants.any(func(uid):return uid!=a.uid and w.animals.has(uid) and w.branch_slot(w.animals[uid])==slot):continue
				if not Space.branch_load_clear(w,a,r,slot):continue
				var dest:=Space.branch_position(w,r,slot);var route:=Motor.route3(w,a,from,dest,r.id,"climb",w.resources)
				if route.size()<2:continue
				var length:=0.0;clear=true
				for i in range(1,route.size()):
					var f:=Motor.unpack3(route[i-1]);var t:=Motor.unpack3(route[i]);length+=f.distance_to(t)
					if not Space.permits(w,a,f,t):clear=false;break
				if not clear:continue
				var travel:=ceili((float(path.size())*2.0+maxf(5.0,length/32.0*2.0))/5.0)*5
				var cost:=(float(path.size())+length/32.0)*0.16*Size.inertia(a,p)*w.movement_energy_factor()
				if minutes-travel<spin or a.energy<cost+8:continue
				Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(q);a.erase("rt_position");a.attached=r.id;a.branch_slot=slot;a.space_airborne=false;a.flight_level=0;a.target=r.id;r.occupants.append(a.uid)
				w.totals.steps+=path.size();available=minutes-travel;placed=true
				w.event("remote_spin_site",a.uid,{"tree":r.id,"slot":slot,"travel_minutes":travel,"energy":cost});break
			if placed:break
		if not placed:return false
	a.activity="spin";a.spin_minutes=mini(spin,int(a.get("spin_minutes",0))+available)
	if int(a.spin_minutes)<spin:return true
	if evolve_stage(w,a,p.evolution,int(p.evolution_level)):
		a.activity="pupa";a.spin_minutes=0;return true
	a.spin_minutes=spin-5;return true

static func pupa_tick(w:Ledger,a:Dictionary,ticks:int)->void:
	var p:=Profiles.get_profile(a);var end:=w.minute;var age:int=a.stage_age;var total_age:int=a.age
	for t in range(1,ticks+1):
		w.minute=end-(ticks-t)*5;a.stage_age=age-(ticks-t)*5;a.age=total_age-(ticks-t)*5
		var before:float=a.reserve;a.reserve=maxf(0.0,before-0.15);a.activity="pupa_rest"
		if a.hp>0:
			if a.attached=="":Vitals.harm(w,a,0.08)
			if w.load_identity():w.Experience.nutrition(w,a,"pupal_reserve",before-float(a.reserve))
			if a.reserve<=0:Vitals.harm(w,a,0.5)
		if a.hp<=0:
			Vitals.ko_tick(w,a)
			if not a.alive or w.unsupported_death!="":break
			Vitals.recover(w,a)
		elif a.reserve>0 and int(a.stage_age)>=int(p.pupal_minutes) and int(a.level)>=int(p.evolution_level) and evolve_stage(w,a,p.evolution,int(p.evolution_level)):
			a.hunger=35;a.thirst=25;a.activity="emerge";a.stage_age=(ticks-t)*5;break
	if a.alive:
		a.age=total_age
		if Profiles.stage(a,"pupa"):a.stage_age=age
	w.minute=end

static func spawn_egg(s:Dictionary,w:Ledger,id:String,species:String,site:Vector2i,parents:Array,catalog:Dictionary,underground:Dictionary={},branch:Dictionary={},placement:Variant=null,live_birth:bool=false)->bool:
	if live_birth!=(species=="HUMAN"):return false
	if live_birth and not load("res://runtime/ecology/ecology_human_family.gd").birth_authorized(w,parents[0],parents[1],site):return false
	if not Atlas.birth_available(id,int(s.next_uid)) or not w.load_identity():return false
	var uid:="wild:caterpie:%06d"%int(s.next_uid)
	if s.animals.has(uid) or s.get("population_retired",{}).has(uid):return false
	var gender:=Rules.egg_gender(catalog,species,w.rng.randi())
	var personal_id:=w.rng.randi()
	# A surface portal exclusion is independent of the child's genes.
	# Consume the same two canonical random draws before rejecting it.
	if underground.is_empty() and branch.is_empty() and Caves.near_portal(w,site,2):return false
	var legacy:Dictionary={"uid":uid,"species":species,"level":1,"gender":gender,"personal_id":personal_id,"cell":w.xy(site),"direction":2,"hunger":30,"thirst":20,"energy":90,"health":100,"age":0,"stage_age":0,"leaf_eaten":0,"nectar_eaten":0,"reserve":0,"activity":"idle" if live_birth else "egg","target":"","attached":"","alive":true,"egg":not live_birth,"parents":[parents[0].uid,parents[1].uid],"last_breed":-2880,"last_flower":"","pollination_pollen":false}
	var egg:Dictionary=w.individual.migrate(legacy,true,true)
	if egg.is_empty():return false
	if not live_birth:
		egg.incubation_minutes=roundi(float(Reproduction.policy(egg)[3])*1440.0);egg.egg_steps=w.individual.remaining_egg_steps(egg)
	if not w.individual.inherit(egg,parents):return false
	if not live_birth:Program.inherit_recipes(w,egg,parents)
	egg.size_value=Size.inherit(egg,parents)
	egg.birth_cell=w.xy(site);egg.origin="ecology_lab";Social.defaults(egg);Needs.defaults(egg);Leisure.defaults(egg);Courtship.defaults(egg);egg.spin_minutes=0
	var grown:=egg.duplicate(true);grown.is_egg=false
	if not underground.is_empty():
		var c:Dictionary=w.caves[underground.cave];var q:=cell(underground.cell)
		if Caves.occupied(w,c.id,q) or not Caves.floor_clear(c,grown,Vector2(q)*32.0) or Caves.path(c,q,cell(c.portals[underground.entry].inside),Caves.required_width(grown)).is_empty():return false
		if Profiles.aquatic_resident(grown) and not Caves.RiverLife.egg_site(w,c,grown,q):return false
		egg.underground=underground.duplicate(true)
		if Profiles.rodent(grown):egg.burrow_home=c.id
	elif not branch.is_empty():
		var r:Dictionary=w.resources[branch.tree];var slot:int=branch.slot
		if not Nests.slot_free(w,r,slot) or not Space.branch_load_clear(w,egg,r,slot) or not Space.branch_load_clear(w,grown,r,slot):return false
		var dest:=Space.branch_position(w,r,slot)
		if not Space.permits(w,egg,dest,dest) or not Space.permits(w,grown,dest,dest):return false
		egg.attached=r.id;egg.branch_slot=slot;r.occupants.append(uid)
	else:
		var sites_context:Dictionary=placement if placement is Dictionary else {}
		if not stage_site(w,egg,site,true,sites_context) or not stage_site(w,grown,site,true,sites_context):return false
		if not Space.future_eggs_clear(w,grown,Vector3(site.x*32,site.y*32,0),w.detailed_records):return false
	if live_birth and not HumanNPC.initialize(w,egg):return false
	s.next_uid=int(s.next_uid)+1;w.next_uid=int(s.next_uid);w.animals[uid]=egg;w.spawned_ids.append(uid)
	if live_birth:load("res://runtime/ecology/ecology_human_family.gd").finish_birth(w,parents[0],parents[1],egg)
	else:
		Tribes.inherit(w,egg)
		w.totals.births+=1;w.event("egg_laid",uid,{"parents":egg.parents,"cell":egg.cell,"species":species,"remote_cohort":true})
	if placement is Dictionary:placement.clear()
	return true

static func cohort_pair_progress(a:Dictionary,b:Dictionary,venue:String,now:int)->int:
	var x:Dictionary=a.get("cohort_pair",{});var y:Dictionary=b.get("cohort_pair",{})
	if x.get("partner","")!=b.uid or y.get("partner","")!=a.uid or x.get("venue","")!=venue or y.get("venue","")!=venue or x.get("last",-1)!=y.get("last",-2) or x.get("progress",0)!=y.get("progress",-1) or now-int(x.get("last",-1000))>60 or now<=int(x.get("last",now)):return 0
	return int(x.progress)

static func breed(s:Dictionary,w:Ledger,id:String,idx:Dictionary,minutes:int,budgets:Dictionary={})->int:
	if minutes<5:return 0
	var catalog:Dictionary=Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
	var count:=0;var handled:Dictionary={};var eligible:Dictionary={};var by_sector:Dictionary={}
	# Index the eligible residents once. Adjacent habitat cells are a
	# spatial partition, not an artificial biological barrier.
	for g in idx.groups.values():
		if g.get("cave","")!="":continue
		for uid in g.ids:
			var a:Dictionary=w.animals.get(uid,{})
			if a.is_empty() or int(budgets.get(uid,minutes if budgets.is_empty() else 0))<5 or not Courtship.ready(w,a) or not Climate.active(w,a) or a.courtship_retry>w.minute or Profiles.rodent(a) or Profiles.bird(a) or Tribes.on_duty(w,uid):continue
			var h:=sector(cell(a.cell));var fam:String=Profiles.get_profile(a).get("tribe_family",a.species_id)
			var k:=key(h)+":"+fam
			if not by_sector.has(k):by_sector[k]=[]
			by_sector[k].append(uid);eligible[uid]=a
	for uid in eligible:
		if handled.has(uid):continue
		var a:Dictionary=eligible[uid];var at:=cell(a.cell);var h:=sector(at);var fam:String=Profiles.get_profile(a).get("tribe_family",a.species_id)
		var wet:=Profiles.aquatic_resident(a);var basin:String=idx.water.get(key(cell(a.cell)),"") if wet else ""
		var candidates:Array=[]
		var pool_keys:Array=[]
		for dy in range(-1,2):
			for dx in range(-1,2):
				var k:=key(h+Vector2i(dx,dy))
				candidates.append_array(by_sector.get(k+":"+fam,[]))
				pool_keys.append(k+":"+basin)
		# All viable venues must already be within the first parent's
		# range. Filter once per parent, not for every potential partner.
		var nearby:Array=[]
		var nearby_ready:=false
		var prev:String=a.get("cohort_pair",{}).get("partner","")
		if prev in candidates:candidates.erase(prev);candidates.push_front(prev)
		# Unsuccessful venue checks do not move this parent or change geometry.
		var a_route:Dictionary={}
		var route_ready:=false
		for bid in candidates:
			if bid==uid or handled.has(bid):continue
			var b:Dictionary=eligible[bid];var bt:=cell(b.cell)
			if Profiles.aquatic_resident(b)!=wet or (wet and idx.water.get(key(bt),"")!=basin) or w.distance(at,bt)>12:continue
			if not Rules.pair_supported(catalog,a,b) or not Courtship.Traits.willing(a,b,"courtship") or not Courtship.Traits.willing(b,a,"courtship"):continue
			var child:=Rules.offspring_supported(catalog,a,b,w.rng.randi())
			if child=="":continue
			if not nearby_ready:
				var pool:Array=[]
				for pool_key in pool_keys:pool.append_array(idx.pools.get(pool_key,[]))
				for rid in pool:
					var r:Dictionary=w.resources[rid]
					if r.kind not in ["grass","shrub","seed","tree","reed","aquatic"] or r.stock<=0 or (r.kind=="aquatic")!=wet:continue
					var p:=cell(r.cell);var d:=w.distance(at,p)
					if d<=12:nearby.append([rid,p,d])
				nearby_ready=true
			var venues:Array=[]
			var prior:String=a.get("cohort_pair",{}).get("venue","") if bid==prev else ""
			for item in nearby:
				var d:=w.distance(bt,item[1])
				if d<=12:venues.append({"id":item[0],"distance":-1 if item[0]==prior else int(item[2])+d})
			if venues.is_empty():continue
			if not route_ready:
				a_route=Reach.water_routes(w,at,{},12,a) if wet else Reach.distances(w,at,12,{})
				route_ready=true
			var b_route:Dictionary=Reach.water_routes(w,bt,{},12,b) if wet else Reach.distances(w,bt,12,{})
			var venue:Dictionary={}
			for row in Coarse.nearest(venues,venues.size(),w.get_meta("exact_full_candidate_sort",true)):
				var r:Dictionary=w.resources[row.id]
				var sites:Array=Courtship.kanto_sites(w,r)
				# Two parents need two distinct reachable stands, not two
				# stands which BOTH parents can reach. Keep exact medium,
				# route and venue constraints; inspect further legal venues.
				var left:Array=sites.filter(func(q):return a_route.has(q))
				var right:Array=sites.filter(func(q):return b_route.has(q))
				if not left.is_empty() and not right.is_empty() and (left.size()>1 or right.size()>1 or left[0]!=right[0]):
					venue=r;break
			if venue.is_empty():continue
			var progress:=cohort_pair_progress(a,b,venue.id,w.minute)
			var spend:=mini(20-progress,mini(int(budgets.get(uid,minutes)),int(budgets.get(bid,minutes))))
			spend=int(spend/5)*5
			if spend<=0:continue
			handled[uid]=true;handled[bid]=true
			budgets[uid]=maxi(0,int(budgets.get(uid,minutes))-spend);budgets[bid]=maxi(0,int(budgets.get(bid,minutes))-spend)
			for parent in [a,b]:
				var approach:float=float(w.distance(cell(parent.cell),cell(venue.cell)))*0.16*Size.inertia(parent,Profiles.get_profile(parent))*0.5 if progress==0 else 0.0
				Size.pay_energy(parent,maxf(0.0,float(parent.energy)-0.16*spend-approach))
			Relations.contact(a,bid,spend,w.minute);Relations.contact(b,uid,spend,w.minute)
			progress+=spend
			if progress<20:
				a.cohort_pair={"partner":bid,"venue":venue.id,"progress":progress,"last":w.minute}
				b.cohort_pair={"partner":uid,"venue":venue.id,"progress":progress,"last":w.minute}
				w.event("remote_courtship_progress",uid,{"partner":bid,"venue":venue.id,"minutes":spend,"progress":progress})
				break
			for parent in [a,b]:
				parent.erase("cohort_pair");parent.courtship_retry=w.minute+60
			var n:=Reproduction.begin(w,a,b,child);var born:=0;var center:=cell(venue.cell)
			var placement:Dictionary={}
			for radius in range(5):
				if born>=n:break
				for dy in range(-radius,radius+1):
					for dx in range(-radius,radius+1):
						if born>=n or absi(dx)+absi(dy)!=radius:continue
						var q:=center+Vector2i(dx,dy)
						if wet and Entity.Basins.id_at(w,q)!=basin:continue
						if spawn_egg(s,w,id,child,q,[a,b],catalog,{},{},placement):
							born+=1
			Reproduction.finish(w,a,b,born);count+=born
			if born>0:
				Relations.contact(a,bid,0,w.minute,true);Relations.contact(b,uid,0,w.minute,true)
				w.event("courtship_completed",uid,{"partner":bid,"venue":venue.id,"minutes":20,"remote_cohort":true})
			break
	return count

# Special nurseries do not use generic surface egg placement. Only pairs
# actually together at a suitable existing nursery can spend this interval.
static func breed_special(s:Dictionary,w:Ledger,id:String,idx:Dictionary,budgets:Dictionary,minutes:int)->int:
	if minutes<5:return 0
	var catalog:Dictionary=Identity.source_data("res://runtime/ecology/data/kanto_catalog.json");var count:=0;var handled:Dictionary={}
	var birds_by_sector:Dictionary={}
	for group in idx.groups.values():
		if group.get("cave","")!="":continue
		for member in group.ids:
			var actor:Dictionary=w.animals.get(member,{})
			if actor.is_empty() or not Profiles.bird(actor) or not actor.alive or actor.is_egg:continue
			var k:=key(sector(cell(actor.cell)))+":"+str(Profiles.get_profile(actor).tribe_family)
			if not birds_by_sector.has(k):birds_by_sector[k]=[]
			birds_by_sector[k].append(member)
	for g in idx.groups.values():
		for uid in g.ids:
			var a:Dictionary=w.animals[uid]
			if not a.alive or a.hp<=0 or a.is_egg or a.gender!="FEMALE" or handled.has(uid):continue
			var rodent:=Profiles.rodent(a);var bird:=Profiles.bird(a)
			if Profiles.aquatic_resident(a) and a.has("underground"):
				var river_cave:Dictionary=w.caves[a.underground.cave]
				for bid in g.ids:
					var partner:Dictionary=w.animals[bid]
					if handled.has(bid) or mini(int(budgets.get(uid,minutes)),int(budgets.get(bid,minutes)))<20 or not Caves.RiverLife.pair_ok(w,river_cave,a,partner,catalog):continue
					handled[uid]=true;handled[bid]=true
					for parent in [a,partner]:
						budgets[parent.uid]=int(budgets.get(parent.uid,minutes))-20
						Size.pay_energy(parent,maxf(0.0,float(parent.energy)-3.2))
					Relations.contact(a,bid,20,w.minute);Relations.contact(partner,uid,20,w.minute)
					count+=Caves.RiverLife.clutch(w,river_cave,a,partner,catalog,func(child,site):
						var u:Dictionary={"cave":river_cave.id,"cell":w.xy(site),"entry":a.underground.entry,"since":w.minute,"intent":"shelter"}
						return spawn_egg(s,w,id,child,cell(a.cell),[a,partner],catalog,u))
					break
				continue
			if not rodent and not bird:continue
			if rodent and (not a.has("underground") or not w.Rodents.breed_ready(w,a)):continue
			if bird and (not Climate.active(w,a) or not Profiles.flies(a) or not Courtship.ready(w,a) or Birds.dependent(a) or not w.load_identity()):continue
			var mates:Array=g.ids
			if bird:
				mates=[];var home:=sector(cell(a.cell));var family:String=Profiles.get_profile(a).tribe_family
				for dy in range(-1,2):
					for dx in range(-1,2):mates.append_array(birds_by_sector.get(key(home+Vector2i(dx,dy))+":"+family,[]))
				var prev:String=a.get("cohort_pair",{}).get("partner","")
				if prev in mates:mates.erase(prev);mates.push_front(prev)
			for bid in mates:
				var b:Dictionary=w.animals[bid]
				if bird and w.distance(cell(a.cell),cell(b.cell))>16:continue
				if b.gender!="MALE" or not b.alive or b.hp<=0 or b.is_egg or handled.has(bid) or not Rules.pair_supported(catalog,a,b) or mini(int(budgets.get(uid,minutes if budgets.is_empty() else 0)),int(budgets.get(bid,minutes if budgets.is_empty() else 0)))<(5 if bird else 20):continue
				if not Courtship.Traits.willing(a,b,"courtship") or not Courtship.Traits.willing(b,a,"courtship"):continue
				var child:=Rules.offspring_supported(catalog,a,b,w.rng.randi())
				if child=="":continue
				var c:Dictionary={};var r:Dictionary={}
				if rodent:
					if not w.Rodents.breed_ready(w,b) or b.get("underground",{}).get("cave","")!=a.underground.cave:continue
					c=w.caves[a.underground.cave]
					if c.kind not in ["burrow","hollow"] or Caves.tile(c,cell(a.underground.cell)).room!="nursery" or Caves.tile(c,cell(b.underground.cell)).room!="nursery" or w.distance(cell(a.underground.cell),cell(b.underground.cell))!=1:continue
				else:
					if not Climate.active(w,b) or not Profiles.flies(b) or not Courtship.ready(w,b) or Birds.dependent(b):continue
					if a.attached=="" or b.attached!=a.attached:
						var venues:Array=[]
						var child_a:=Birds.child_for(w,a);var child_b:=Birds.child_for(w,b)
						for rid in w.indexed_resource_ids("tree",cell(a.cell),12):
							var tree:Dictionary=w.resources[rid]
							if not child_a.is_empty() and child_a.bird_home!=rid or not child_b.is_empty() and child_b.bird_home!=rid:continue
							if not Nests.can_accept(w,tree) or Entity.tree_slots(tree)<3:continue
							if w.distance(cell(b.cell),cell(tree.cell))>16:continue
							# Prefer existing perches, but separate attachment
							# is not an artificial permanent mating barrier.
							venues.append({"id":rid,"distance":w.distance(cell(a.cell),cell(tree.cell))+w.distance(cell(b.cell),cell(tree.cell))+int(a.attached!=rid)*3+int(b.attached!=rid)*3})
						for row in Coarse.nearest(venues,venues.size(),w.get_meta("exact_full_candidate_sort",true)):
							var tree:Dictionary=w.resources[row.id]
							var ap:=perch_plan(w,a,tree,Motor.point3(w,a),int(budgets.get(uid,minutes))) if a.attached!=tree.id else {}
							if a.attached!=tree.id and ap.is_empty():continue
							if not ap.is_empty():perch_commit(w,a,ap);budgets[uid]=int(budgets.get(uid,minutes))-int(ap.minutes)
							var bp:=perch_plan(w,b,tree,Motor.point3(w,b),int(budgets.get(bid,minutes))) if b.attached!=tree.id else {}
							if b.attached!=tree.id and not bp.is_empty():perch_commit(w,b,bp);budgets[bid]=int(budgets.get(bid,minutes))-int(bp.minutes)
							# A partial real paid flight may finish next interval.
							if a.attached==tree.id or b.attached==tree.id:break
					if a.attached=="" or a.attached!=b.attached:continue
					r=w.resources[a.attached]
					if r.kind!="tree" or not Nests.can_accept(w,r):continue
					var available:=mini(int(budgets.get(uid,minutes)),int(budgets.get(bid,minutes)))
					if available<5:continue
					for t in range(0,available,5):
						if not Nests.ready_nest(w,r,Nests.required_for_pair(w,a,b)).is_empty():break
						Nests.build(w,a,b)
						budgets[uid]=maxi(0,int(budgets.get(uid,minutes))-5);budgets[bid]=maxi(0,int(budgets.get(bid,minutes))-5)
					if Nests.ready_nest(w,r,Nests.required_for_pair(w,a,b)).is_empty():continue
				var progress:=cohort_pair_progress(a,b,r.id,w.minute) if bird else 0
				var work:=mini(20-progress,mini(int(budgets.get(uid,minutes)),int(budgets.get(bid,minutes))))
				work=int(work/5)*5
				if work<=0:continue
				handled[uid]=true;handled[bid]=true
				budgets[uid]=maxi(0,int(budgets.get(uid,minutes))-work);budgets[bid]=maxi(0,int(budgets.get(bid,minutes))-work)
				for parent in [a,b]:Size.pay_energy(parent,maxf(0.0,float(parent.energy)-0.16*work))
				Relations.contact(a,bid,work,w.minute);Relations.contact(b,uid,work,w.minute)
				if progress+work<20:
					a.cohort_pair={"partner":bid,"venue":r.id,"progress":progress+work,"last":w.minute}
					b.cohort_pair={"partner":uid,"venue":r.id,"progress":progress+work,"last":w.minute}
					w.event("remote_bird_courtship_progress",uid,{"partner":bid,"venue":r.id,"minutes":work,"progress":progress+work})
					break
				for parent in [a,b]:parent.erase("cohort_pair")
				var n:=Reproduction.begin(w,a,b,child);var born:=0
				if rodent:
					for k in c.tiles:
						if born>=n:break
						if c.tiles[k].room!="nursery":continue
						var q:=Caves.point(k);var u:Dictionary={"cave":c.id,"cell":w.xy(q),"entry":a.underground.entry,"since":w.minute,"intent":"shelter"}
						if spawn_egg(s,w,id,child,cell(a.cell),[a,b],catalog,u):born+=1
				else:
					for i in range(n):
						var nest:=Nests.ready_nest(w,r,Nests.required_for_pair(w,a,b))
						if nest.is_empty():break
						var slot:=Nests.egg_slot(w,r,a,b,w.branch_slot(a),w.branch_slot(b),int(nest.get("slot",-1)))
						if slot<0:break
						var egg_uid:="wild:caterpie:%06d"%int(s.next_uid)
						if not spawn_egg(s,w,id,child,cell(a.cell),[a,b],catalog,{}, {"tree":r.id,"slot":slot}):break
						nest.egg=egg_uid;nest.slot=slot;nest.last_work=w.minute;born+=1
				Reproduction.finish(w,a,b,born);count+=born
				if born>0:w.event("remote_nursery_clutch",uid,{"partner":bid,"count":born,"cave":c.get("id",""),"tree":r.get("id","")})
				break
	return count

static func hourly(s:Dictionary,id:String,at:int)->bool:
	var w:=Ledger.new(s,id);w.minute=at
	Entity.Buildings.advance_jobs(w)
	for k in w.soil.keys():Entity.soil_hourly_one(w,k)
	Entity.SpringSoil.step(w)
	Climate.freeze_hourly(w)
	for rid in w.resources.keys():Entity.plant_hourly_one(w,w.resources[rid])
	if at%1440==0:Entity.germinate(w)
	Entity.Buildings.flow_hourly(w)
	More.hourly(w);Entity.Next.hourly(w);Habitat.hourly(w);Nests.hourly(w);Waste.hourly(w)
	if w.ambient_energy.is_empty():s.erase("ambient_energy");s.erase("ambient_minute")
	else:s.ambient_energy=w.ambient_energy;s.ambient_minute=w.ambient_minute
	# Mineral seep has the actual native water-source owner. It does not
	# simulate resident movement, geometry or combat.
	Caves.decay(w)
	return true

static func clock(s:Dictionary)->int:return int(s.minute/5)*480+int(s.rt_subtick)
static func cell(p:Array)->Vector2i:return Vector2i(int(p[0]),int(p[1]))
static func key(p:Vector2i)->String:return "%d,%d"%[p.x,p.y]
static func sector(p:Vector2i)->Vector2i:return Vector2i(p.x/SECTOR,p.y/SECTOR)
static func inc(s:Dictionary,k:String,n:int)->void:s.totals[k]=int(s.totals.get(k,0))+n
static func receipt(s:Dictionary,uid:String,kind:String,data:Dictionary)->void:
	var e:Dictionary={"minute":s.minute,"uid":uid,"kind":kind,"data":data}
	s.events.append(e);LegacyWorld.record(s.totals,e,s.animals)
	if s.events.size()>500:s.events.pop_front()

static func boundary(s:Dictionary)->String:
	if s.get("schema")!=4 or s.get("test_profile")!="kanto_large_v3" or not s.get("totals",{}).get("regional_water_v2",false):return "schema"
	if s.get("tribes",{}).values().any(func(g):return not g.get("mission",{}).is_empty() or not g.get("challenge",{}).is_empty()):return "tribe_transaction"
	if not s.get("duels",{}).is_empty() or not s.get("activities",{}).is_empty() or not s.get("field_requests",{}).is_empty() or not s.get("world_fields",{}).is_empty() or not s.get("rt_segments",{}).is_empty():return "active_transaction"
	for a in s.animals.values():
		if not a.alive:
			for lot in a.get("meat",{}).get("lots",[]):
				if lot.holder!="" or not lot.anchor:return "carcass"
			continue
		if a.get("custody","wild")!="wild" or a.has("trainer_id") or a.has("quest_id") or str(a.get("nickname",""))!="":return "protected_actor"
		if not a.get("human_job",{}).is_empty():return "human_job"
		if HumanNPC.native_goal(a,s.get("trainers",{})):return "protected_actor"
		for f in ["rt_walk","rt_space","rt_air","bird_hunt","bird_carry","meat_carry","material_job","containment","space_destination","body_shape","corpse_height","rodent_visit","burrow_pair","surface_dig","exit_dig"]:
			if a.has(f):return f
		if (a.has("material_carry") or a.has("cave_food")) and (not a.has("underground") or not Profiles.rodent(a)):return "cargo"
		if a.has("underground") and (a.underground.has("motion") or a.underground.has("local_point") or not s.get("caves",{}).has(a.underground.cave)):return "cave_motion"
		if (a.attached!="" and not (a.is_egg or Profiles.stage(a,"pupa") or Profiles.larva_ready(a) and a.activity=="spin" or Profiles.mobile(a) and (Profiles.air_support(a) or Profiles.capability(a,"climb")))) or a.get("space_airborne",false) or a.get("leisure_id","")!="" or a.get("play_partner","")!="" or not a.get("courtship",{}).is_empty() or not a.get("defense",{}).is_empty():return "interaction"
		if a.status!="NONE" or float(a.get("bleeding",0))>0 or float(a.get("infection_load",0))>0 or float(a.get("wound",0))>0:return "medical"
		if not a.is_egg and a.hp>0 and not Profiles.biological_mobile(a) and not Profiles.stage(a,"pupa") and Profiles.get_profile(a).get("diet","")!="root_light":return "life_stage"
	return ""

static func water_layout(s:Dictionary)->Dictionary:
	var water:Dictionary={};var basin_sectors:Dictionary={}
	for r in s.resources.values():
		if r.kind=="water":
			for k in r.environment.get("basin_cells",[]):
				water[k]=r.id
				var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
				var h:=key(sector(p))
				if not basin_sectors.has(h):basin_sectors[h]={}
				basin_sectors[h][r.id]=true
	return {"water":water,"basin_sectors":basin_sectors}
static func resource_pools(s:Dictionary,water:Dictionary)->Dictionary:
	var pools:Dictionary={}
	for r in s.resources.values():
		if r.kind not in ["tree","grass","shrub","flower","seed","berry","aquatic"]:continue
		var h:=key(sector(cell(r.cell)));var b:String=water.get(key(cell(r.cell)),"") if r.kind=="aquatic" else ""
		var g:=h+":"+b
		if not pools.has(g):pools[g]=[]
		pools[g].append(r.id)
	return pools

static func index(s:Dictionary,include_actors:bool=true,layout:Dictionary={},indexed_pools:Variant=null)->Dictionary:
	var topology:=water_layout(s) if layout.is_empty() else layout
	var water:Dictionary=topology.water;var basin_sectors:Dictionary=topology.basin_sectors
	var pools:Dictionary=resource_pools(s,water) if indexed_pools==null else indexed_pools
	var groups:Dictionary={}
	for uid in (s.animals.keys() if include_actors else []):
		var a:Dictionary=s.animals[uid]
		if not a.alive:continue
		var h:=key(sector(cell(a.cell)));var b:String=water.get(key(cell(a.cell)),"") if Profiles.aquatic_resident(a) else ""
		var cave:String=a.get("underground",{}).get("cave","")
		var g:=h+":"+b if cave=="" else "cave:"+cave;var k:String=g+":"+str(a.species_id)
		if not groups.has(k):groups[k]={"ids":[],"sector":h,"basin":b,"pool":g,"species":a.species_id,"cave":cave}
		groups[k].ids.append(uid)
	return {"groups":groups,"pools":pools,"water":water,"basin_sectors":basin_sectors,"water_layout":topology}

# Most events do not need a shoreline search. Build this sparse index
# only once when a local/distant water catchment actually needs it.
static func shore_index(s:Dictionary,idx:Dictionary)->Dictionary:
	if idx.has("basin_banks"):return idx.basin_banks
	var layout:Dictionary=idx.get("water_layout",{})
	if layout.has("basin_banks"):
		idx.basin_banks=layout.basin_banks
		return idx.basin_banks
	var banks:Dictionary={}
	for k in idx.water:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		var land_sectors:Dictionary={}
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var q:Vector2i=p+d
			if not idx.water.has(key(q)):land_sectors[key(sector(q))]=true
		var rid:String=idx.water[k]
		for h in land_sectors:
			if not banks.has(h):banks[h]={}
			if not banks[h].has(rid):banks[h][rid]=[]
			banks[h][rid].append(p)
	idx.basin_banks=banks
	if not layout.is_empty():layout.basin_banks=banks
	return banks

static func growth(s:Dictionary,ticks:int,id:String="7,5")->void:
	var climate:=Atlas.tile(id,Atlas.SEED,s.totals.get(Atlas.GEOGRAPHY,false),s.totals.get(Atlas.PlanGeo.VERSION,false),s.totals.get(Atlas.PlanGeo.COAST_REVISION,false)) if id!=Atlas.ANCHOR else {}
	var day_row:=Climate.day_data(climate,int(s.rng_seed),int(s.minute/1440))
	for r in s.resources.values():
		# Native formal growth is distributed over twelve hourly buckets,
		# not one full resource-growth pass every five minutes.
		var slot:int=0 if r.kind=="water" else posmod(hash(str(r.id)),12)
		var last:int=int(s.minute/5);var first:int=last-ticks
		var visits:int=int(floor(float(last-slot)/12.0)-floor(float(first-slot)/12.0))
		if visits<=0:continue
		if r.kind=="water":
			var rate:int=int(r.environment.get("water_growth_rate",0))
			var n:=mini(int(r.capacity)-int(r.stock),rate*visits)
			if n>0:r.stock+=n;inc(s,"water_growth",n)
		elif r.kind in ["tree","grass","shrub","flower"]:
			var e:Dictionary=r.get("environment",{});var soil:Dictionary=s.soil.get(key(cell(r.cell)),{})
			if e.is_empty() or soil.is_empty() or e.health<=0 or e.age<2880 or soil.fertility<=0 or soil.moisture<=0:continue
			var factor:=float(e.health)/100.0*minf(float(soil.moisture)/60.0,1.0)*Nutrients.nutrient_factor(float(soil.fertility),20.0)
			var credit:int=int(e.get("biomass_credit",0))
			for visit in range(visits):
				var at:int=(last-posmod(last-slot,12)-visit*12)*5
				var row:=day_row if int(at/1440)==int(s.minute/1440) else Climate.day_data(climate,int(s.rng_seed),int(at/1440))
				credit+=maxi(0,roundi((5.0*pow(float(e.size),1.5) if r.kind=="tree" else 2.0*float(e.size))*factor*Climate.biomass_factor(row,at)))
			var debt:int=int(soil.get("growth_nutrient_debt",0))
			var n:=mini(int(r.capacity)-int(r.stock),mini(int(credit/6),maxi(0,int(soil.fertility)*20-debt)))
			e.biomass_credit=credit%6
			if n<=0:continue
			var spent:int=int((debt+n)/20);soil.growth_nutrient_debt=(debt+n)%20;soil.fertility-=spent
			inc(s,"soil_growth_nutrient_spent",spent);r.stock+=n
			inc(s,{"tree":"leaf_growth","grass":"grass_growth","shrub":"shrub_growth","flower":"nectar_growth"}[r.kind],n)

static func water_diet(a:Dictionary)->Array:
	return More.water_diet_for_profile(Profiles.get_profile(a))

static func food_row(s:Dictionary,a:Dictionary,r:Dictionary,shore:bool=false,prefer_primary:bool=false,p:Dictionary={})->Dictionary:
	if p.is_empty():p=Profiles.get_profile(a)
	var wet:=Profiles.aquatic_resident(a,p);var kind:String=r.kind
	if wet and kind=="aquatic":
		var diet:=More.water_food_at(int(s.rng_seed),cell(r.cell),s.water_cells,s.totals.get("world_geography_v3",false))
		return {"stock":int(r.stock),"per":More.water_food_value(diet),"kind":"aquatic"} if diet in More.water_diet_for_profile(p) else {}
	if wet and (not shore or kind not in ["berry","tree","shrub"]):return {}
	# A berry-bearing tree has two finite stocks. Native leaf eaters can
	# browse its biomass independently of fruit availability.
	if prefer_primary and not wet and kind==p.get("diet","") and kind in ["tree","seed","flower"] and int(r.stock)>0 and r.get("environment",{}).get("health",100)>0:
		return {"stock":int(r.stock),"per":Special.ordinary_value(a,kind,p),"kind":kind}
	if kind=="berry":
		var bid:=Berries.id_of(r)
		return {"stock":int(r.stock),"per":float(Berries.rows()[bid].nutrition),"kind":"berry","berry":bid} if Berries.wild_food(bid) else {}
	if Berries.is_plant(r):
		var bid:=Berries.id_of(r)
		if Berries.wild_food(bid) and r.environment.health>0 and int(r.environment.products.fruit)>0:return {"stock":int(r.environment.products.fruit),"per":float(Berries.rows()[bid].nutrition),"kind":"berry_plant","berry":bid}
	if kind in ["tree","shrub"] and not Berries.is_plant(r) and r.get("environment",{}).get("health",100)>0 and int(r.get("environment",{}).get("products",{}).get("fruit",0))>0:
		return {"stock":int(r.environment.products.fruit),"per":Special.ordinary_value(a,"fruit",p),"kind":"fruit"}
	if not wet and kind=="grass" and r.get("environment",{}).get("health",100)>=15:
		var per:=Profiles.grass_nutrition(a,p)
		if per>0.0:return {"stock":int(r.stock),"per":per,"kind":kind,"fallback":p.get("diet","") not in ["tree","grass"]}
	if not wet and kind=="seed" and p.get("edible_seed",false) and int(r.stock)>0:
		return {"stock":int(r.stock),"per":Special.ordinary_value(a,kind,p),"kind":kind,"fallback":true}
	if not wet and kind==p.get("diet","") and kind in ["tree","seed","flower"] and r.get("environment",{}).get("health",100)>0:
		return {"stock":int(r.stock),"per":Special.ordinary_value(a,kind,p),"kind":kind}
	return {}

static func residue(s:Dictionary,a:Dictionary,kind:String,n:float)->void:
	var profile:=Profiles.get_profile(a);var amount:=roundi(float(n)*int(profile.metabolism.residue_per_unit.get(kind,0)))
	if amount<=0:return
	a.digestive_residue=int(a.get("digestive_residue",0))+amount;inc(s,"residue_generated",amount)

static func eat(s:Dictionary,a:Dictionary,g:Dictionary,idx:Dictionary,w:Ledger=null,selected:String="",prefer_primary:bool=false,prepared:Dictionary={})->bool:
	if w==null or not w.load_identity():return false
	var p:=Profiles.get_profile(a)
	# A group has already selected this source. No ranking, distance
	# calculation or second food classification is needed for a singleton.
	if selected!="":
		var f:=prepared if not prepared.is_empty() else food_row(s,a,s.resources[selected],true,prefer_primary,p)
		return not f.is_empty() and int(f.stock)>0 and consume_food(s,w,a,selected,f,p)
	var candidates:Array=[];var demand:=Size.food_demand(a,p)
	for id in idx.pools.get(g.pool,[]):
		var r:Dictionary=s.resources[id];var f:=food_row(s,a,r,false,prefer_primary,p)
		if f.is_empty() or f.stock<=0:continue
		var gain:=Size.food_gain(a,int(f.stock),float(f.per),p,demand)
		f.id=id;f.distance=-gain/(1.0+cell(a.cell).distance_to(cell(r.cell))*0.12)*(0.45 if f.get("fallback",false) else 1.0)
		if prefer_primary and (f.kind==p.get("diet","") or f.kind=="aquatic" or f.kind=="grass" and p.get("diet","")=="tree"):f.distance-=1000.0
		candidates.append(f)
	for f in Coarse.nearest(candidates,6):
		if consume_food(s,w,a,f.id,f,p):return true
	return false

static func consume_food(s:Dictionary,w:Ledger,a:Dictionary,id:String,f:Dictionary,p:Dictionary)->bool:
	var r:Dictionary=s.resources[id]
	var old:float=a.hunger
	# Aggregate contact represents a habitat allocation, not a simulated
	# walking receipt. The stock debit is still the original resource ID.
	var amount:=0
	if f.kind in ["berry","berry_plant"]:
		amount=mini(int(f.stock),Size.food_meal(a,float(f.per),p))
		if amount<=0 or not Berries.eligible(w,a) or int(a.get("special_food_minute",-1))==w.minute:return false
		var source:Dictionary=r if f.kind=="berry_plant" else s.resources.get(r.get("source",""),{})
		if f.kind=="berry_plant":
			r.environment.products.fruit-=amount;inc(s,"berry_harvested",amount)
			if r.environment.products.fruit==0:
				r.environment.berry_progress=2*int(Berries.rows()[f.berry].stage_hours);r.environment.berry_wet_hours=0
		else:r.stock-=amount
		if Berries.is_plant(source):source.environment.products.seed=mini(12,int(source.environment.products.seed)+amount)
		Berries.nutrition(w,a,f.berry,amount)
	else:
		amount=Special.ordinary_debit(w,a,r,f.kind)
		if amount<=0:return false
		a.activity="rest"
	receipt(s,a.uid,"remote_cohort_meal",{"resource":id,"kind":f.kind,"amount":amount,"hunger_before":old,"hunger_after":a.hunger})
	return true

# Only on a genuine local shortage: bounded connected habitat search. The
# authoritative endpoint and energy are committed together with the meal;
# no live movement task, per-frame body or fictitious walking receipt.
static func forage_neighbor(s:Dictionary,w:Ledger,a:Dictionary,idx:Dictionary,minutes:int)->bool:
	w.last_supply_minutes=0
	if not Profiles.mobile(a) or a.energy<18:return false
	if not (More.water_food_due(w,a) if Profiles.aquatic_resident(a) else a.hunger>=45):return false
	var here:=cell(a.cell);var wet:=Profiles.aquatic_resident(a);var radius:=mini(24,int((minutes-5)/2))
	if radius<1:return false
	var pool:Array=[];var h:=sector(here);var basin:String=idx.water.get(key(here),"") if wet else ""
	for y in range(-1,2):
		for x in range(-1,2):
			var prefix:=key(h+Vector2i(x,y))+":"
			pool.append_array(idx.pools.get(prefix+basin,[]))
			if wet and basin!="":pool.append_array(idx.pools.get(prefix,[]))
	var options:Array=[];var profile:=Profiles.get_profile(a);var demand:=Size.food_demand(a,profile)
	for rid in pool:
		var r:Dictionary=s.resources[rid];var q:=cell(r.cell);var d:=w.distance(here,q)
		if d>radius+1:continue
		var f:=food_row(s,a,r,true,true,profile)
		if f.is_empty() or f.stock<=0 or FoodSearch.rejected(w,a,rid,q):continue
		var gain:=Size.food_gain(a,int(f.stock),float(f.per),profile,demand)
		var cost:=float(maxi(0,d-1))*0.16*Size.inertia(a,profile)*w.movement_energy_factor()
		if gain<=cost*Size.EXERTION_HUNGER or a.energy<cost+8:continue
		options.append({"id":rid,"distance":-gain/(1.0+float(d)*0.12),"kind":f.kind})
	if options.is_empty():return false
	var open_water:bool=wet and w.water_cells.size()==w.map_width*w.map_height
	var routes:Dictionary={} if open_water else Reach.water_routes(w,here,{},radius,a) if wet else Reach.distances(w,here,radius,{})
	options=options.filter(func(row):
		var source:=cell(s.resources[row.id].cell)
		var stands:Array=[source] if row.kind=="aquatic" else [source,source+Vector2i.LEFT,source+Vector2i.RIGHT,source+Vector2i.UP,source+Vector2i.DOWN]
		return stands.any(func(q):return w.distance(here,q)<=radius if open_water else routes.has(q)))
	var shape:Array=[Space.volume(a),Space.projection_body(a),Space.core_volume(a),Size.inertia(a,profile)]
	var sites_context:Dictionary={}
	for row in Coarse.nearest(options,12):
		var r:Dictionary=s.resources[row.id];var source:=cell(r.cell)
		var stands:Array=[source] if row.kind=="aquatic" else [source,source+Vector2i.LEFT,source+Vector2i.RIGHT,source+Vector2i.UP,source+Vector2i.DOWN]
		stands=stands.filter(func(q):return w.distance(here,q)<=radius if open_water else routes.has(q))
		stands.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		for q in stands:
			if FoodSearch.rejected(w,a,row.id,q):continue
			if not stage_site(w,a,q,true,sites_context):continue
			var path:=Reach.water_path(w,here,q,a,radius) if open_water else route_to(routes,here,q,wet)
			if q!=here and path.is_empty():continue
			var cost:=float(path.size())*0.16*Size.inertia(a,profile)*w.movement_energy_factor()
			if path.size()>radius or a.energy<cost+8:continue
			var start:=Motor.point(a);var from:=Vector3(start.x,start.y,0.0);var valid:=true
			for step in path:
				var to:=Vector3(step.x*32.0,step.y*32.0,0.0)
				if not Space.solid_clear(w,a,from,to,shape):valid=false;break
				from=to
			if not valid:
				FoodSearch.reject(w,a,row.id,q,"coarse_swept_route");continue
			# Debit real food first; commit the coarse arrival only on success.
			if not eat(s,a,{},idx,w,row.id,true):continue
			Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(q);a.erase("rt_position");a.target="";FoodSearch.fulfilled(a)
			if not path.is_empty():Entity.Next.step(w,a)
			inc(s,"steps",path.size())
			w.last_supply_minutes=5+path.size()*2
			receipt(s,a.uid,"remote_habitat_arrival",{"from":w.xy(here),"to":a.cell,"resource":row.id,"path_cells":path.size(),"energy":cost})
			return true
	return false

static func drink(s:Dictionary,a:Dictionary,_g:Dictionary,idx:Dictionary,w:Ledger)->bool:
	var wet:=Profiles.aquatic_resident(a)
	var here:=cell(a.cell)
	# A catchment advertises a source, not physical access to it. Intake
	# at the present location requires a compatible body or a real bank.
	# More distant sources must use the existing paid neighbor/route work.
	var ids:Array=[]
	if wet:
		if not Entity.liquid_at(w,here) or not Entity.Basins.supports(w,a,here):return false
		var id:=Entity.Basins.id_at(w,here)
		if id!="":ids.append(id)
	else:
		for d in w.DIRS:
			var q:Vector2i=here+d
			if not Entity.potable_at(w,q):continue
			var id:=Entity.Basins.id_at(w,q)
			if id!="" and id not in ids:ids.append(id)
	ids.sort()
	for id in ids:
		if not s.resources.has(id):continue
		var r:Dictionary=s.resources[id]
		if r.stock<=0 or not Special.water_compatible(w,a,r):continue
		var old:float=a.thirst
		if not w.load_identity():return false
		var n:=Special.water_debit(w,a,r)
		if n<=0:continue
		if r.stock<=0:idx.erase("freshwater_field")
		a.activity="rest"
		receipt(s,a.uid,"remote_cohort_drink",{"resource":id,"amount":n,"thirst_before":old,"thirst_after":a.thirst})
		return true
	return false

static func drink_neighbor(s:Dictionary,w:Ledger,a:Dictionary,minutes:int,idx:Dictionary={})->bool:
	w.last_supply_minutes=0
	if not Profiles.mobile(a) or Profiles.aquatic_resident(a) or a.energy<18 or a.thirst<40 or minutes<5:return false
	var here:=cell(a.cell);var radius:=mini(24,int((minutes-5)/2));var dist:=Reach.distances(w,here,radius,{})
	var rows:Array=[];var p:=Profiles.get_profile(a)
	for q in dist:
		for d in w.DIRS:
			var wet:Vector2i=q+d
			if not Entity.potable_at(w,wet):continue
			var id:=Entity.Basins.id_at(w,wet)
			if id=="" or int(w.resources[id].stock)<=0:continue
			rows.append({"id":id+":"+key(q),"distance":dist[q],"stand":q,"source":id});break
	var sites_context:Dictionary={}
	var motion:Variant=null
	for row in Coarse.nearest(rows,12):
		var q:Vector2i=row.stand
		if not stage_site(w,a,q,true,sites_context):continue
		var path:=route_to(dist,here,q,false)
		if (q!=here and path.is_empty()) or path.size()>radius:continue
		var cost:=float(path.size())*0.16*Size.inertia(a,p)*w.movement_energy_factor()
		if a.energy<cost+8:continue
		if not path.is_empty():
			if motion==null:motion=movement_context(w,a)
			if swept_prefix(w,a,path,motion)!=path.size():
				path=physical_supply_path(w,a,[q],radius,motion)
				if path.is_empty():continue
				cost=float(path.size())*0.16*Size.inertia(a,p)*w.movement_energy_factor()
				if a.energy<cost+8:continue
		var r:Dictionary=s.resources[row.source];var old:float=a.thirst
		if not w.load_identity():return false
		var n:=Special.water_debit(w,a,r)
		if n<=0:continue
		if r.stock<=0:idx.erase("freshwater_field")
		Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(q);a.erase("rt_position");a.target="";a.erase("forage_search");a.activity="rest"
		if not path.is_empty():Entity.Next.step(w,a)
		inc(s,"steps",path.size());w.last_supply_minutes=5+path.size()*2
		receipt(s,a.uid,"remote_habitat_drink",{"resource":row.source,"amount":n,"from":w.xy(here),"to":a.cell,"path_cells":path.size(),"energy":cost,"thirst_before":old,"thirst_after":a.thirst})
		return true
	return false

## One paid surface supply transaction used by both remote schedulers.
## A route is not an intake. Only actual adjacent or swept bank contact
## can debit the source; all actions consume the same elapsed budget.
static func water_work(s:Dictionary,w:Ledger,a:Dictionary,idx:Dictionary,minutes:int,approach:bool)->Dictionary:
	var left:=minutes;var count:=0;var moved:=false
	if left>=5 and a.thirst>=40 and drink(s,a,{},idx,w):count+=1;left-=5
	if a.thirst>=45 and drink_neighbor(s,w,a,left,idx):
		count+=1;left-=w.last_supply_minutes
	if approach and a.thirst>=48 and seek_supply(s,w,a,idx,left,"water"):
		left-=w.last_supply_minutes;moved=true
		if left>=5 and drink(s,a,{},idx,w):count+=1;left-=5
	return {"minutes":minutes-maxi(0,left),"drinks":count,"route":moved}

# A single native journey record is the only persistent migration owner.
# This backend moves toward its actual border, never creates a second actor.
static func route_to(dist:Dictionary,here:Vector2i,goal:Vector2i,wet:bool)->Array:
	if not dist.has(goal):return []
	if wet:return Reach.path_from(dist,here,goal)
	var route:Array=[];var at:=goal
	while at!=here:
		route.push_front(at);var prior:=at
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			if int(dist.get(at+d,2147483647))==int(dist[at])-1:prior=at+d;break
		if prior==at:return []
		at=prior
	return route

# One shared decision and route for a dormant social actor. Individual
# ledgers only pay their own movement and check real body clearance.
static func strategic_move(s:Dictionary,w:Ledger,ids:Array,root:Dictionary,goal:Vector2i,budgets:Dictionary,shared_routes:Dictionary={})->int:
	if ids.is_empty() or not w.inside(goal):return 0
	var here:=cell(root.cell);var wet:=Profiles.aquatic_resident(root)
	if here==goal:return 0
	var routes:=shared_routes if not shared_routes.is_empty() else Reach.water_routes(w,here,{},12,root) if wet else Reach.distances(w,here,12,{})
	var path:=route_to(routes,here,goal,wet)
	if path.is_empty():return 0
	var offset:Vector2i=path[0]-here
	var paid:Dictionary={};var proposed:Dictionary={}
	for uid in ids:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not Tribes.Strategy.eligible(a) or a.hp<=0 or a.attached!="" or a.has("underground") or a.has("region_journey") or a.hunger>=45 or a.thirst>=50 or a.energy<50 or int(budgets.get(uid,0))<5 or Profiles.aquatic_resident(a)!=wet:return 0
		var from:=cell(a.cell);var to:=from+offset
		if not w.inside(to) or (not wet and not w.walkable(to)) or (wet and not Entity.Basins.supports(w,a,to)):return 0
		if proposed.has(to):return 0
		var p:=Motor.point(a);var q:=Vector3(to.x*32.0,to.y*32.0,0.0)
		var shape:Array=[Space.volume(a),Space.projection_body(a),Space.core_volume(a),Size.inertia(a,Profiles.get_profile(a))]
		var cost:=0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
		if a.energy<cost+45 or not Space.solid_clear(w,a,Vector3(p.x,p.y,0),q,shape) or not stage_site(w,a,to,true):return 0
		paid[uid]={"to":w.xy(to),"cost":cost};proposed[to]=true
	for uid in paid:
		var a:Dictionary=w.animals[uid];var row:Dictionary=paid[uid]
		var from:Array=a.cell.duplicate()
		Size.pay_energy(a,float(a.energy)-float(row.cost));a.cell=row.to;a.erase("rt_position");a.target="";a.activity="rest"
		Entity.Next.step(w,a)
		if a.has("forage_search"):
			for key in ["goal","until","patrol"]:a.forage_search.erase(key)
		budgets[uid]=int(budgets[uid])-5
		if w.changed_record.is_valid():w.changed_record.call(uid)
		inc(s,"steps",1)
		receipt(s,uid,"remote_strategy_move",{"from":from,"to":a.cell,"energy":row.cost,"group_leader":root.uid})
	return paid.size()

# One production decision per established settlement at an ecological
# deadline. Members are only payment/identity records. Use the native
# recipe, inventory, resource, building and movement owners.
static func human_paid_move(s:Dictionary,w:Ledger,a:Dictionary,goal:Vector2i,radius:int,budgets:Dictionary,urgent:bool=false,query:Dictionary={})->bool:
	var remaining:int=int(budgets.get(a.uid,0))
	var here:=cell(a.cell)
	var survival:bool=urgent and HumanNPC.available(w,a) and not a.has("region_journey") and HumanNPC.Brain.need_goal(a)!=""
	var allowed:=Settlement.eligible(w,a) or survival
	if not allowed and Profiles.HumanSpecies.child(a):
		var Family=load("res://runtime/ecology/ecology_human_family.gd")
		var parent:Dictionary=Family.caregiver(w,a)
		allowed=not parent.is_empty() and Family.settled(w,a) and a.hunger<35 and a.thirst<30 and a.energy>=50 and w.distance(goal,cell(parent.cell))<=1
	if remaining<5 or here==goal or not allowed or not w.walkable(goal) or w.distance(here,goal)>radius:return false
	# Static path search may be shared only within a synchronous decision
	# at the same origin, for the same actor and geometry revision.
	var use_query:bool=urgent or w.get_meta("human_route_query_reuse",true)
	if use_query and (query.get("origin",Vector2i(-1,-1))!=here or query.get("uid","")!=a.uid or query.get("epoch",-1)!=w.native_ground_static_epoch):
		query.clear();query.origin=here;query.uid=a.uid;query.epoch=w.native_ground_static_epoch;query.routes={}
	var dist:=Reach.routes_to(w,here,[goal],mini(radius,w.map_width+w.map_height),false,{},query.routes if use_query else null)
	var path:=route_to(dist,here,goal,false)
	if path.is_empty():return false
	var maximum:=mini(path.size(),int(remaining/2))
	if maximum<=0:return false
	path=path.slice(0,maximum)
	var motion:Array=query.get("motion",[]) if urgent and query.has("motion") else movement_context(w,a)
	if urgent:query.motion=motion
	var n:=swept_prefix(w,a,path,motion)
	if n<=0 and maximum<=12 and w.distance(here,goal)<=maximum:
		path=physical_supply_path(w,a,[goal],maximum,motion);n=path.size()
	var profile:=Profiles.get_profile(a);var unit:=0.16*Size.inertia(a,profile)*w.movement_energy_factor()
	while n>0:
		var dest:Vector2i=path[n-1]
		var cost:float=unit*n
		if a.energy>=(8.0 if survival else 50.0)+cost and stage_site(w,a,dest,true):
			var minutes:=maxi(5,n*2)
			Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(dest);a.erase("rt_position");a.target="";a.activity="rest"
			Settlement.contact_moved(w,a,here)
			Entity.Next.step(w,a)
			FoodSearch.abandon(a)
			budgets[a.uid]=remaining-minutes
			if w.changed_record.is_valid():w.changed_record.call(a.uid)
			inc(s,"steps",n)
			receipt(s,a.uid,"remote_human_commute",{"from":w.xy(here),"to":a.cell,"path_cells":n,"minutes":minutes,"energy":cost})
			query.clear()
			return true
		n-=1
	return false

# Shared human inventory / physical supply owner for archived humans.
# Only an actual physiological deadline authorizes the survival movement
# exception. Every edge and intake consumes the same elapsed budget.
static func human_survival_work(s:Dictionary,w:Ledger,a:Dictionary,minutes:int)->int:
	if minutes<5 or not HumanNPC.available(w,a) or a.has("region_journey") or HumanNPC.Brain.need_goal(a)=="" or not w.load_identity():return 0
	var budgets:Dictionary={a.uid:minutes}
	var prior:Callable=w.human_move
	var query:Dictionary={}
	w.human_move=func(actor,goal,radius):return human_paid_move(s,w,actor,goal,radius,budgets,true,query)
	while int(budgets[a.uid])>=5:
		var need:String=HumanNPC.Brain.need_goal(a)
		if need=="":break
		var before:int=budgets[a.uid]
		var carried:=Settlement.carried_supply(w,a,before)
		if carried>0:
			budgets[a.uid]=before-carried;continue
		var ok:bool=HumanNPC.seek_supply(w,a,need,false)
		if not ok:break
		if int(budgets[a.uid])==before:budgets[a.uid]=before-5
		query.clear()
		# Partial movement is paid once. Re-evaluate only after the next
		# genuine event rather than searching the same distant source again.
		if int(budgets[a.uid])<before-5:break
	w.human_move=prior
	var spent:int=minutes-int(budgets[a.uid])
	if spent>0:
		a.human_due=maxi(int(a.human_due),w.minute+5)
		Needs.normalize(a)
		if w.changed_record.is_valid():w.changed_record.call(a.uid)
	return spent

static func due_residents(w:Ledger,budgets:Dictionary)->Array:
	var ids:Array=[]
	for uid in budgets:
		if int(budgets[uid])<5:continue
		var a:Dictionary=w.animals.get(uid,{})
		if a.has("human_mind") and not a.get("player_avatar",false) and w.trainers.has(HumanNPC.owner(a)):ids.append(uid)
	ids.sort()
	return HumanNPC.work_order(w,ids)

static func human_need_work(w:Ledger,budgets:Dictionary,ids:Array)->void:
	if ids.size()<2:return
	for uid in ids:
		if int(budgets.get(uid,0))<5:continue
		var a:Dictionary=w.animals[uid]
		if w.minute<int(a.human_due) or a.has("region_journey") or w.Climate.rest_window(w,a) or not HumanNPC.available(w,a):continue
		var need:String=HumanNPC.Brain.need_goal(a)
		if need=="" or not w.load_identity():continue
		var thirst:bool=need=="water"
		var carried:String=HumanNPC.Brain.bag_food(w,Settlement.inventory(w,a),HumanNPC.E.GOODS,thirst,a)
		if Settlement.consumable_ready(w,a,carried) and Settlement.need_gain(w,a,carried,thirst):continue
		var offer:=Settlement.need_exchange(w,a,thirst,budgets)
		if offer.is_empty():continue
		HumanNPC.pay_peer(w,budgets,offer.uid)
		var eaten:bool=HumanNPC.consume(w,a,offer.item)
		HumanNPC.settle_work(w,budgets,a)
		w.event("remote_human_need_trade",uid,{"seller":offer.uid,"item":offer.item,"minutes":5,"consumed":eaten})

static func human_settlement_work(s:Dictionary,w:Ledger,budgets:Dictionary)->void:
	if budgets.is_empty():return
	w.set_meta("labor_budget",budgets)
	settle_residents(s,w,budgets)
	w.remove_meta("labor_budget")

static func settle_residents(s:Dictionary,w:Ledger,budgets:Dictionary)->void:
	var residents:=due_residents(w,budgets)
	var Family=preload("res://runtime/ecology/ecology_human_family.gd")
	var household:={"pending":[],"peers":[]}
	for uid in residents:
		var worker:Dictionary=w.animals[uid]
		if worker.get("human_mind",{}).has("employment"):HumanNPC.expire_order(w,worker)
		Family.admit(w,worker,household)
	human_need_work(w,budgets,residents)
	if not household.pending.is_empty() and w.load_identity():
		var family_query:Dictionary={}
		w.human_move=func(a,p,radius):return human_paid_move(s,w,a,p,radius,budgets,false,family_query)
		Family.tick(w,budgets,func(a,b,site):
			var uid:="wild:caterpie:%06d"%int(s.next_uid)
			return uid if spawn_egg(s,w,str(w.get_meta("region_id",Atlas.ANCHOR)),"HUMAN",site,[a,b],{}, {}, {},null,true) else "",true,household)
		w.human_move=Callable()
	if residents.is_empty():return
	var groups:Array=[]
	var assigned:Dictionary={}
	for id in w.tribes:
		var group:Dictionary=w.tribes[id]
		if group.family!="human":continue
		groups.append(id)
		var active:Dictionary=group.get("human_work",{})
		if active.has("progress"):assigned[active.worker]=active
	if groups.is_empty() or not w.load_identity():
		human_farm_work(s,w,budgets,residents,assigned)
		return
	var project_query:Dictionary={}
	w.human_move=func(a,p,radius):return human_paid_move(s,w,a,p,radius,budgets,false,project_query)
	groups.sort()
	for id in groups:
		var g:Dictionary=w.tribes[id]
		if not g.members.keys().all(func(uid):return w.animals.has(uid)):continue
		var ids:Array=[]
		for uid in g.members:
			if int(budgets.get(uid,0))>=5 and Settlement.project_ready(w,w.animals[uid]):ids.append(uid)
		if ids.is_empty():continue
		var prior:Dictionary=g.get("human_work",{})
		if prior.has("worker") and prior.worker not in ids:
			var worker:Dictionary=w.animals.get(prior.worker,{})
			if not worker.is_empty() and worker.alive and worker.hp>0 and (worker.human_due>w.minute or not worker.human_job.is_empty()):continue
		var j:=Settlement.plan(w,g,ids)
		if prior.has("worker"):assigned.erase(prior.worker)
		if j.has("worker"):assigned[j.worker]=j
		elif g.has("human_work"):assigned[g.human_work.worker]=g.human_work
		if j.is_empty() or j.worker not in ids:continue
		var a:Dictionary=w.animals[j.worker]
		if not a.human_job.is_empty():continue
		j.last=w.minute
		var before:int=budgets[a.uid]
		var effort:=Settlement.resume_paid(w,a,j,before,id)
		if effort==0 and j.has("progress"):continue
		var kind:="craft"
		if effort==0:
			var facilities:Dictionary=w.Entities.Buildings.station_catalog(w,cell(a.cell),24,false,a)
			var step:=Settlement.next_step(w,a,j.goal,Settlement.offers(w,g,a,ids),24,1,{},facilities)
			kind=step.kind
			if kind=="power_wait":
				HumanNPC.wait_for_change(w,a)
				if w.changed_record.is_valid():w.changed_record.call(a.uid)
				continue
			var donor:=Settlement.donate(w,g,a,ids,step)
			if donor!="":
				HumanNPC.pay_peer(w,budgets,donor)
				effort=5
			else:effort=HumanNPC.project_step(w,a,j.goal,step,facilities,id,budgets)
		var ok:=effort>0
		if ok:HumanNPC.settle_work(w,budgets,a,effort,before)
		elif int(budgets[a.uid])==before:
			HumanNPC.wait_for_change(w,a)
			if w.changed_record.is_valid():w.changed_record.call(a.uid)
		w.event("remote_human_project",a.uid,{"tribe":id,"goal":j.goal,"step":kind,"minutes":before-int(budgets[a.uid]),"ok":ok})
	w.human_move=Callable()
	human_farm_work(s,w,budgets,residents,assigned)

static func human_farm_work(s:Dictionary,w:Ledger,budgets:Dictionary,residents:Variant=null,assigned:Variant=null)->void:
	# Use the already granted ecological work interval. human_due and
	# the shared remaining budget prevent duplicate or unpaid actions.
	# An hourly-only gate stranded workers between actual due events.
	if budgets.is_empty():return
	if assigned==null:
		assigned={}
		for g in w.tribes.values():
			var job:Dictionary=g.get("human_work",{})
			if job.has("progress"):assigned[job.worker]=job
	var work_query:Dictionary={}
	w.human_move=func(a,p,radius):return human_paid_move(s,w,a,p,radius,budgets,false,work_query)
	var occupants:Dictionary={}
	if residents==null:residents=due_residents(w,budgets)
	for uid in residents:
		if int(budgets.get(uid,0))<5 or not w.animals.has(uid):continue
		var a:Dictionary=w.animals[uid]
		work_query.clear()
		if w.minute<int(a.human_due) or not Settlement.eligible(w,a) or not a.human_job.is_empty() or not w.load_identity():continue
		if assigned.has(uid) and assigned[uid].has("progress") and not HumanNPC.provision_blocked(w,a):continue
		w.set_meta("human_contacts",{"occupancy":occupants})
		var before:int=budgets[uid]
		a.human_mind.erase("idle_review")
		var effort:int=HumanNPC.resident_work(w,a,budgets)
		if effort<0:continue
		if effort==0:
			if Settlement.unassigned(a) and not assigned.has(uid) and int(budgets[uid])==before:
				var group:String=Tribes.group_of(w,uid)
				var shared:bool=group!="" and w.tribes[group].members.size()>=2
				effort=HumanNPC.project_work(w,a,"",Settlement.PUBLIC if shared else [],budgets)
				if effort<=0 and w.changed_record.is_valid():w.changed_record.call(uid)
			if effort<=0:continue
		HumanNPC.settle_work(w,budgets,a,effort,before)
	if w.has_meta("human_contacts"):w.remove_meta("human_contacts")
	w.human_move=Callable()

static func strategic_withdraw(s:Dictionary,w:Ledger,a:Dictionary,b:Dictionary)->bool:
	var here:=Tribes.Strategy.location(w,a);var foe:=Tribes.Strategy.location(w,b)
	var dirs:Array=Array(w.DIRS).duplicate()
	dirs.sort_custom(func(x,y):return w.distance(here+x,foe)>w.distance(here+y,foe))
	for d in dirs:
		var p:Vector2i=here+d
		if w.distance(p,foe)<=w.distance(here,foe):continue
		if a.has("underground"):
			var c:Dictionary=w.caves[a.underground.cave]
			var route:=Caves.actor_path(w,c,a,here,p)
			if route.size()!=2:continue
			if cave_partial(s,w,a,route,5,45.0)<=0:continue
		else:
			if not w.inside(p) or (not Profiles.aquatic_resident(a) and not w.walkable(p)) or (Profiles.aquatic_resident(a) and not Entity.Basins.supports(w,a,p)):continue
			var shape:Array=[Space.volume(a),Space.projection_body(a),Space.core_volume(a),Size.inertia(a,Profiles.get_profile(a))]
			var from:=Motor.point(a)
			if not Space.solid_clear(w,a,Vector3(from.x,from.y,0),Vector3(p.x*32.0,p.y*32.0,0),shape) or not stage_site(w,a,p,true):continue
			Size.pay_energy(a,float(a.energy)-0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor())
			a.cell=w.xy(p);a.erase("rt_position");a.target="";a.activity="rest";inc(s,"steps",1)
			Entity.Next.step(w,a)
		if w.changed_record.is_valid():w.changed_record.call(a.uid)
		w.event("remote_strategy_withdrawal",a.uid,{"other":b.uid,"from":w.xy(here),"to":w.xy(p),"cave":Tribes.Strategy.venue(a)})
		return true
	return false

static func strategic_work(s:Dictionary,w:Ledger,budgets:Dictionary)->void:
	if w.minute%Tribes.Strategy.INTERVAL!=0:return
	Tribes.Strategy.contests(w,budgets,true,func(a,b):return strategic_withdraw(s,w,a,b))
	# This is a tribe clock, not a wake-up of every animal's AI.
	for g in w.tribes.values():
		var d:Dictionary=g.get("strategy",{})
		if g.leader=="" or d.get("leader")!=g.leader or not w.animals.has(g.leader) or not g.get("mission",{}).is_empty() or not g.get("challenge",{}).is_empty():continue
		if w.minute-int(g.get("last_strategy_work",-1440))<180:continue
		if not g.members.keys().all(func(uid):return w.animals.has(uid)):continue
		var a:Dictionary=w.animals[g.leader];var goal:String=d.get("goal","")
		if a.hp<=0 or a.energy<55 or a.hunger>=35 or a.thirst>=40 or a.attached!="" or int(budgets.get(a.uid,0))<5 or not Climate.active(w,a):continue
		if int(a.get("spar_retry",0))==w.minute+Tribes.Strategy.INTERVAL:continue
		if goal not in ["patrol","border_watch","nursery_watch","migration"]:continue
		var target:Vector2i=Vector2i(-1,-1);var ids:Array=[a.uid]
		if a.has("underground"):
			# A cave plan stays in its own medium and uses the existing paid
			# cave route owner; never changes a surface territory by fiat.
			var c:Dictionary=w.caves.get(a.underground.cave,{})
			if c.is_empty() or goal=="migration" or a.has("cave_food") or a.has("material_carry"):continue
			var route:Array=[]
			if goal=="nursery_watch":
				for uid in g.members:
					var child:Dictionary=w.animals[uid]
					if Tribes.Strategy.eligible(child) or child.get("underground",{}).get("cave","")!=c.id:continue
					for dir in Caves.DIRS:
						var candidate:=Caves.actor_path(w,c,a,cell(a.underground.cell),cell(child.underground.cell)+dir)
						if not candidate.is_empty() and (route.is_empty() or candidate.size()<route.size()):route=candidate
			else:
				var portal:Dictionary=c.portals[int(a.underground.entry)]
				route=Caves.actor_path(w,c,a,cell(a.underground.cell),cell(portal.inside))
			if route.is_empty():continue
			if route.size()==1:
				Size.pay_energy(a,float(a.energy)-0.25);budgets[a.uid]-=5;g.last_strategy_work=w.minute
				Tribes.Strategy.feedback(a,goal,true)
				receipt(s,a.uid,"remote_tribe_strategy_completed",{"tribe":g.id,"goal":goal,"cave":c.id,"center":a.underground.cell.duplicate(),"minutes":5})
				continue
			var used:=cave_partial(s,w,a,route,int(budgets[a.uid]),45.0)
			if used<=0:continue
			budgets[a.uid]-=used;g.last_strategy_work=w.minute
			receipt(s,a.uid,"remote_tribe_strategy_work",{"tribe":g.id,"goal":goal,"cave":c.id,"minutes":used,"cell":a.underground.cell.duplicate()})
			continue
		if goal=="nursery_watch":
			for uid in g.members:
				var child:Dictionary=w.animals[uid]
				if not child.alive or Tribes.Strategy.eligible(child) or child.has("underground"):continue
				target=cell(child.cell);break
		else:
			var rid:String=d.get("target","")
			if d.get("known",{}).has(rid) and w.resources.has(rid) and w.resources[rid].stock>0:target=cell(w.resources[rid].cell)
			elif goal=="migration":
				Tribes.Strategy.feedback(a,goal,false);g.last_strategy_work=w.minute;continue
			else:
				# Unknown territory is explored, not magically revealed.
				var origin:=cell(a.cell);var offset:=posmod(int(w.minute/Tribes.Strategy.INTERVAL)+hash(g.id),4)
				for i in range(4):
					var q:Vector2i=origin+w.DIRS[(offset+i)%4]*3
					if w.inside(q) and (Entity.Basins.supports(w,a,q) if Profiles.aquatic_resident(a) else w.walkable(q)):
						target=q;break
		if not w.inside(target):continue
		if goal=="migration":
			ids=g.members.keys()
			# A tribe will not leave an immobile or unwilling member behind.
			if not ids.all(func(uid):return Tribes.Strategy.eligible(w.animals[uid]) and (uid==a.uid or Tribes.bond(w.animals[uid],a,w.minute) and Tribes.Traits.willing(w.animals[uid],a,"social"))):continue
		var here:=cell(a.cell);var wet:=Profiles.aquatic_resident(a)
		var stands:Array=[target,target+Vector2i.LEFT,target+Vector2i.RIGHT,target+Vector2i.UP,target+Vector2i.DOWN]
		stands=stands.filter(func(p):return w.inside(p) and (Entity.Basins.supports(w,a,p) if wet else w.walkable(p)))
		stands.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		if stands.is_empty():continue
		if here in stands:
			if goal=="migration" and not ids.all(func(uid):return w.distance(cell(w.animals[uid].cell),target)<=5):continue
			# Only an actual visit with time/energy paid completes an intent.
			Size.pay_energy(a,float(a.energy)-0.25);budgets[a.uid]-=5;g.last_strategy_work=w.minute
			if goal=="migration":g.territory=w.xy(target)
			Tribes.Strategy.feedback(a,goal,true)
			receipt(s,a.uid,"remote_tribe_strategy_completed",{"tribe":g.id,"goal":goal,"center":w.xy(target),"minutes":5})
			continue
		var routes:=Reach.water_routes(w,here,{},12,a) if wet else Reach.distances(w,here,12,{})
		for stand in stands:
			if not routes.has(stand):continue
			var moved:=strategic_move(s,w,ids,a,stand,budgets,routes)
			if moved<=0:continue
			g.last_strategy_work=w.minute
			receipt(s,a.uid,"remote_tribe_strategy_work",{"tribe":g.id,"goal":goal,"target":w.xy(target),"participants":moved})
			break

# Multi-source variant of the existing Reach BFS. Build a shared reverse
# distance field only on a genuine unresolved freshwater need. The field
# guides movement; the original finite contact transaction owns all intake.
static func freshwater_field(s:Dictionary,w:Ledger,idx:Dictionary)->Dictionary:
	if idx.has("freshwater_field"):return idx.freshwater_field
	var dist:Dictionary={};var sources:Dictionary={};var frontier:Array[Vector2i]=[]
	var banks:=shore_index(s,idx)
	for h in banks:
		for rid in banks[h]:
			var r:Dictionary=w.resources[rid]
			if r.stock<=0 or r.environment.get("water_medium","fresh")!="fresh":continue
			for wet in banks[h][rid]:
				if not Entity.potable_at(w,wet):continue
				for d in w.DIRS:
					var q:Vector2i=wet+d
					if dist.has(q) or not w.walkable(q) or q==w.player_obstacle:continue
					dist[q]=0;sources[q]=rid;frontier.append(q)
	var H=w.Entities.Heightfield
	var base:PackedByteArray=H.base_grid(w) if H.enabled(w) else PackedByteArray()
	var edits:Dictionary=w.totals.get("surface_height_edits",{})
	var cursor:=0
	while cursor<frontier.size():
		var q:Vector2i=frontier[cursor];cursor+=1
		var height:int=H.read_height(w,q,base,edits) if not base.is_empty() else 0
		for d in w.DIRS:
			var n:Vector2i=q+d
			if dist.has(n) or not w.walkable(n) or n==w.player_obstacle:continue
			if not base.is_empty() and absi(height-H.read_height(w,n,base,edits))>H.MAX_WALK_RISE:continue
			dist[n]=int(dist[q])+1;sources[n]=sources[q];frontier.append(n)
	var result:Dictionary={"dist":dist,"sources":sources}
	idx.freshwater_field=result
	return result

static func freshwater_approach(s:Dictionary,w:Ledger,a:Dictionary,idx:Dictionary,minutes:int)->bool:
	if minutes<2:return false
	var field:=freshwater_field(s,w,idx);var dist:Dictionary=field.dist
	var here:=cell(a.cell)
	if not dist.has(here) or int(dist[here])<=0:return false
	var p:=Profiles.get_profile(a);var motion:=movement_context(w,a)
	var start:=Motor.point(a);var from:=Vector3(start.x,start.y,0.0)
	var route:Array=[];var q:=here
	for i in range(mini(int(minutes/2),int(dist[here]))):
		var found:=false
		for d in w.DIRS:
			var next:Vector2i=q+d
			if not dist.has(next) or int(dist[next])>=int(dist[q]):continue
			if int(w.resources[field.sources[next]].stock)<=0:continue
			var to:=Vector3(next.x*32.0,next.y*32.0,0.0)
			if not Space.permits(w,a,from,to,motion):continue
			route.append(next);q=next;from=to;found=true;break
		if not found:break
	if route.is_empty():
		# A globally shorter terrain edge can be physically blocked. A
		# bounded local detour may temporarily go sideways before making
		# progress toward a real stocked bank, with identical movement cost.
		var steps:=mini(12,int(minutes/2));var goals:Array=[]
		for y in range(-steps,steps+1):
			for x in range(-steps,steps+1):
				if absi(x)+absi(y)>steps:continue
				var next:=here+Vector2i(x,y)
				if not dist.has(next) or int(dist[next])>=int(dist[here]) or int(w.resources[field.sources[next]].stock)<=0:continue
				goals.append(next)
		route=physical_supply_path(w,a,goals,steps,motion)
	while not route.is_empty():
		var dest:Vector2i=route.back()
		var cost:=float(route.size())*0.16*Size.inertia(a,p)*w.movement_energy_factor()
		if a.energy>=cost+8 and stage_site(w,a,dest,true):
			# Keep the remaining downhill distance-field route as one job.
			# Future edges are checked only when they are actually traversed.
			var full:Array=route.duplicate();var goal:=dest
			while int(dist.get(goal,0))>0:
				var next:=goal
				for d in w.DIRS:
					var p0:Vector2i=goal+d
					if int(dist.get(p0,2147483647))==int(dist[goal])-1 and int(w.resources[field.sources[p0]].stock)>0:next=p0;break
				if next==goal:break
				full.append(next);goal=next
			var source:=Vector2i(-1,-1);var basin:String=field.sources.get(goal,"")
			if int(dist.get(goal,-1))==0:
				for d in w.DIRS:
					var p0:Vector2i=goal+d
					if Entity.Basins.id_at(w,p0)==basin and Entity.potable_at(w,p0):source=p0;break
			if not w.inside(source):full=route;goal=dest
			var job:=route_record(w,a,"remote_water",goal,full,basin+":"+key(source),source)
			job.regional_water=true;job.receipt_resource=basin if w.inside(source) else field.sources[dest]
			route_receipt(s,w,a,job,commit_route(w,a,job,route.size(),route.size(),cost),true)
			return true
		route.pop_back()
	return false

# A resource beyond one interval is not unreachable. Advance a bounded
# prefix toward an existing stocked source, without awarding any intake.
# A far food approach is worthwhile only if its finite potential meal
# exceeds the already-paid travel's energy and elapsed metabolic cost.
# This is a decision estimate, not a second debit or new need rate.
static func supply_trip_gain(w:Ledger,a:Dictionary,f:Dictionary,steps:int,p:Dictionary)->float:
	if f.is_empty() or int(f.stock)<=0:return -INF
	var gain:=Size.food_gain(a,int(f.stock),float(f.per),p)
	var cost:=float(steps)*0.16*Size.inertia(a,p)*w.movement_energy_factor()
	return gain-cost*Size.EXERTION_HUNGER-float(steps)*2.0/5.0*Size.hunger_step(p)

static func seek_supply(s:Dictionary,w:Ledger,a:Dictionary,idx:Dictionary,minutes:int,need_kind:String="")->bool:
	w.last_supply_minutes=0;w.last_supply_water=false
	if minutes<4 or not Profiles.mobile(a) or a.attached!="" or a.has("underground") or a.energy<18:return false
	var here:=cell(a.cell);var wet:=Profiles.aquatic_resident(a);var water:bool=a.thirst>=48 and not wet and (need_kind=="water" or need_kind=="" and (a.hunger<55 or FoodSearch.water_first(w,a)))
	if need_kind=="water" and not water:return false
	if not water and not (More.water_food_due(w,a) if wet else a.hunger>=55):return false
	var action:="remote_water" if water else "remote_food"
	var continuing:=current_route(w,a,action)
	if not continuing.is_empty():
		if supply_route_valid(s,w,a,continuing,water):
			var paid:=execute_route(w,a,continuing,minutes)
			if not paid.is_empty():route_receipt(s,w,a,continuing,paid,water);return true
			if w.journey_paths.has(a.uid):return false
		else:w.journey_paths.erase(a.uid)
	var p:=Profiles.get_profile(a);var choices:Array=[]
	var radius:=mini(48, maxi(20,int(minutes/2)*3));var max_steps:=mini(radius,int(minutes/2))
	if water:
		var h:=sector(here);var seen:Dictionary={}
		for y in range(-2,3):
			for x in range(-2,3):
				var banks:Dictionary=shore_index(s,idx).get(key(h+Vector2i(x,y)),{})
				for rid in banks:
					var r:Dictionary=w.resources[rid]
					if r.stock<=0 or r.environment.get("water_medium","fresh")!="fresh":continue
					for q in banks[rid]:
						if seen.has(q):continue
						seen[q]=true;var d:=w.distance(here,q)
						if d<=radius and d>1 and Entity.potable_at(w,q) and not FoodSearch.rejected(w,a,r.id,q):choices.append({"id":r.id+":"+key(q),"source":q,"distance":float(d)})
	else:
		var demand:=Size.food_demand(a,p)
		var h:=sector(here);var basin:String=idx.water.get(key(here),"") if wet else ""
		for y in range(-2,3):
			for x in range(-2,3):
				var prefix:=key(h+Vector2i(x,y))+":"
				var pool:Array=idx.pools.get(prefix+basin,[]).duplicate()
				if wet and basin!="":pool.append_array(idx.pools.get(prefix,[]))
				for rid in pool:
					var r:Dictionary=w.resources[rid];var q:=cell(r.cell);var d:=w.distance(here,q)
					if d<=1 or d>radius or FoodSearch.rejected(w,a,rid,q):continue
					var f:=food_row(s,a,r,true,false,p)
					if f.is_empty() or f.stock<=0:continue
					var gain:=Size.food_gain(a,int(f.stock),float(f.per),p,demand)
					if wet:
						gain=supply_trip_gain(w,a,f,d if f.kind=="aquatic" else maxi(0,d-1),p)
						if gain<=0:continue
					choices.append({"id":rid,"source":q,"distance":-gain/(1.0+float(d)*0.12),"food":f})
		if p.diet=="mineral":
			for kind in ["ore","rock"]:
				for rid in w.indexed_resource_ids(kind,here,radius):
					var r:Dictionary=w.resources[rid];var q:=cell(r.cell);var d:=w.distance(here,q)
					if d>1 and w.Materials.source_stock(w,r,"stone")>0:choices.append({"id":rid,"source":q,"distance":-30.0/(1.0+float(d)*0.12)})
	if choices.is_empty():return water and freshwater_approach(s,w,a,idx,minutes)
	var open_water:bool=wet and w.water_cells.size()==w.map_width*w.map_height
	var dist:Dictionary={} if open_water else Reach.water_routes(w,here,{},radius,a) if wet else Reach.distances(w,here,radius,{})
	var motion:Variant=null
	# Reject inaccessible source contacts before the bounded ranking.
	choices=choices.filter(func(row):
		var q:Vector2i=row.source
		var stands:Array=[q] if row.get("food",{}).get("kind","")=="aquatic" else [q,q+Vector2i.LEFT,q+Vector2i.RIGHT,q+Vector2i.UP,q+Vector2i.DOWN]
		return stands.any(func(at):return at!=here and (w.distance(here,at)<=radius if open_water else dist.has(at))))
	for row in Coarse.nearest(choices,16):
		var source:Vector2i=row.source
		var stands:Array=[source] if row.get("food",{}).get("kind","")=="aquatic" else [source,source+Vector2i.LEFT,source+Vector2i.RIGHT,source+Vector2i.UP,source+Vector2i.DOWN]
		for q in stands:
			if q==here or not (w.distance(here,q)<=radius if open_water else dist.has(q)) or FoodSearch.rejected(w,a,row.id,q):continue
			var path:Array=Reach.water_path(w,here,q,a,radius) if open_water else route_to(dist,here,q,wet)
			if path.is_empty():continue
			if wet and supply_trip_gain(w,a,row.get("food",{}),path.size(),p)<=0:continue
			var full_path:=path
			path=path.slice(0,max_steps)
			if motion==null:motion=movement_context(w,a)
			var n:=swept_prefix(w,a,path,motion)
			if n<=0 and not wet and w.distance(here,q)<=mini(12,max_steps):
				path=physical_supply_path(w,a,[q],mini(12,max_steps),motion)
				full_path=path
				n=path.size()
			if n<=0:
				FoodSearch.reject(w,a,row.id,q,"coarse_swept_route");continue
			n=mini(n,max_steps)
			while n>0:
				var dest:Vector2i=path[n-1];var cost:=float(n)*0.16*Size.inertia(a,p)*w.movement_energy_factor()
				if a.energy>=cost+8 and stage_site(w,a,dest,true):
					var job:=route_record(w,a,action,q,full_path,row.id,source)
					# The prefix was already proven by the original choice pass.
					# Commit it once, retaining only the still-valid continuation.
					route_receipt(s,w,a,job,commit_route(w,a,job,n,n,cost),water)
					return true
				n-=1
			FoodSearch.reject(w,a,row.id,q,"coarse_contact_blocked")
	return water and freshwater_approach(s,w,a,idx,minutes)

# Sparse special-food source transaction. The selected endpoint is reached
# using the existing geometry rules; the source owner remains authoritative.
static func special_debit(s:Dictionary,w:Ledger,a:Dictionary,row:Dictionary,q:Vector2i)->Dictionary:
	var p:=Profiles.get_profile(a);var diet:String=p.diet;var source:Vector2i=row.source
	var old:float=a.hunger;var n:=0;var extra_cost:=0.0
	match row.kind:
		"mineral":
			n=Special.mineral_surface_debit(w,a,w.resources[row.id])
		"remains":
			var b:Dictionary=w.animals.get(row.id,{})
			if b.is_empty():return {}
			var mineral:="iron_ore" if b.body_remains.kind=="metal" else "basalt"
			n=mini(Meat.material_stock(b),Size.food_meal(a,float(Special.MINERALS[mineral].nutrition),p))
			if n<=0 or not Meat.material_debit(w,a,b,n):return {}
			extra_cost=1.5
		"ambient":
			n=Special.ambient_debit(w,a,row.id)
		"residue":
			n=Special.residue_debit(w,a,source)
		"ghost":
			var b:Dictionary=w.animals.get(row.id,{})
			if b.is_empty() or w.Defense.concealed(w,b) or not Habitat.sight_clear(w,Vector3(q.x*32.0,q.y*32.0,8.0),Motor.point3(w,b)+Vector3(0,0,8)):return {}
			n=Special.life_debit(w,a,b)
	if n<=0:return {}
	return {"amount":n,"old":old,"extra":extra_cost}

static func special_supply(s:Dictionary,w:Ledger,a:Dictionary,minutes:int)->bool:
	w.last_supply_minutes=0
	var p:=Profiles.get_profile(a);var diet:String=p.diet
	if minutes<5 or a.hunger<30 or diet not in ["charge","gas","life_energy","waste","mineral"] or not Special.ready(w,a) or int(a.get("special_food_minute",-1))==w.minute or not w.load_identity():return false
	var here:=cell(a.cell);var radius:=mini(20,int((minutes-5)/2));var rows:Array=[]
	if diet=="mineral":
		for kind in ["ore","rock"]:
			for rid in w.indexed_resource_ids(kind,here,radius+1):
				var r:Dictionary=w.resources[rid];var n:=w.Materials.source_stock(w,r,"stone")
				if n<=0 or r.environment.last_work==w.minute:continue
				var q:=cell(r.cell);var mineral:=Special.mineral_type(rid,"",kind)
				rows.append({"id":rid,"source":q,"kind":"mineral","distance":-minf(a.hunger,Size.food_satiation(a,n,float(Special.MINERALS[mineral].nutrition),p))*Special.mineral_preference(a,mineral)/(1.0+w.distance(here,q))})
	if diet=="mineral":
		for b in habitat_candidates(s,index(s),key(sector(here))):
			if Meat.material_stock(b)>0 and b.body_remains.kind in ["metal","stone"] and b.attached=="" and not b.has("corpse_height"):
				rows.append({"id":b.uid,"source":cell(b.cell),"kind":"remains","distance":float(w.distance(here,cell(b.cell)))})
	if diet in ["charge","gas"]:
		var channel:="charge" if diet=="charge" else "solute"
		for node in w.ambient_energy:
			if (diet=="gas" and not str(node).begins_with("air|")) or (diet=="charge" and "|" in str(node)):continue
			var q:=w.AmbientTransport.point(node);var d:=w.distance(here,q);var n:=w.AmbientTransport.node_amount(w,node,channel)
			if d<=radius+1 and n>=8:rows.append({"id":node,"source":q,"kind":"ambient","channel":channel,"distance":-minf(a.hunger,Size.food_satiation(a,float(n/8),8.0,p))/(1.0+d)})
	if diet in ["waste","gas"]:
		for k in w.soil:
			var n:int=w.soil[k].get("waste_units",0)
			if n<1000:continue
			var q:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)));var d:=w.distance(here,q)
			if d<=radius+1:rows.append({"id":k,"source":q,"kind":"residue","distance":-minf(a.hunger,Size.food_satiation(a,float(n/1000),8.0,p))/(1.0+d)})
	if diet=="life_energy":
		for b in w.animals.values():
			if w.touch_record.is_valid() and w.distance(here,cell(b.cell))<=mini(8,radius+1):w.touch_record.call(b.uid)
			if b.uid==a.uid or not b.alive or b.is_egg or b.hp<=0 or b.activity!="sleep" or b.energy<25 or b.attached!="" or not w.visible_body(b) or Profiles.get_profile(b).diet=="life_energy":continue
			var q:=cell(b.cell);var d:=w.distance(here,q)
			if d<=mini(8,radius+1):rows.append({"id":b.uid,"source":q,"kind":"ghost","distance":float(d)})
	if rows.is_empty():return false
	var dist:=Reach.distances(w,here,radius,{})
	var shape:Array=[Space.volume(a),Space.projection_body(a),Space.core_volume(a),Size.inertia(a,p)]
	for row in Coarse.nearest(rows,8):
		var source:Vector2i=row.source;var stands:Array=[source,source+Vector2i.LEFT,source+Vector2i.RIGHT,source+Vector2i.UP,source+Vector2i.DOWN]
		stands=stands.filter(func(q):return dist.has(q));stands.sort_custom(func(x,y):return dist[x]<dist[y])
		for q in stands:
			if not stage_site(w,a,q,true):continue
			var path:=route_to(dist,here,q,false)
			if q!=here and path.is_empty():continue
			var cost:=float(path.size())*0.16*Size.inertia(a,p)*w.movement_energy_factor()
			if a.energy<cost+12:continue
			var at:=Motor.point(a);var from:=Vector3(at.x,at.y,0.0);var clear:=true
			for step in path:
				var to:=Vector3(step.x*32.0,step.y*32.0,0.0)
				if not Space.solid_clear(w,a,from,to,shape):clear=false;break
				from=to
			if not clear:continue
			var paid:=special_debit(s,w,a,row,q)
			if paid.is_empty():continue
			var n:int=paid.amount;var old:float=paid.old;cost+=float(paid.extra)
			if n<=0:continue
			Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(q);a.erase("rt_position");a.target="";a.erase("forage_search");a.special_food_minute=w.minute
			if not path.is_empty():Entity.Next.step(w,a)
			inc(s,"steps",path.size());w.last_supply_minutes=5+path.size()*2
			receipt(s,a.uid,"remote_special_intake",{"diet":diet,"source":row.id,"amount":n,"hunger_before":old,"hunger_after":a.hunger,"energy":cost})
			return true
	return false

# Group-level specialist catchment. The source ledger remains identical
# to the individual owner. No per-recipient navigation or fictitious arrival.
static func specialist_pool(s:Dictionary,w:Ledger,sample:Dictionary,idx:Dictionary,g:Dictionary)->Dictionary:
	var diet:String=Profiles.get_profile(sample).diet
	if diet not in ["mineral","charge","gas","waste","life_energy"]:return {}
	var here:=cell(sample.cell)
	var rows:Array=[]
	if diet=="mineral":
		for kind in ["ore","rock"]:
			for rid in w.indexed_resource_ids(kind,here,SECTOR+13):
				var r:Dictionary=w.resources[rid]
				if w.Materials.source_stock(w,r,"stone")>0:rows.append({"id":rid,"source":cell(r.cell),"kind":"mineral"})
	if diet=="mineral":
		for body in habitat_candidates(s,idx,g.sector):
			if Meat.material_stock(body)>0 and body.body_remains.kind in ["metal","stone"] and body.attached=="" and not body.has("corpse_height"):rows.append({"id":body.uid,"source":cell(body.cell),"kind":"remains"})
	if diet in ["charge","gas"]:
		var channel:="charge" if diet=="charge" else "solute"
		for node in w.ambient_energy:
			if (diet=="gas" and not str(node).begins_with("air|")) or (diet=="charge" and "|" in str(node)):continue
			if w.AmbientTransport.node_amount(w,node,channel)>=8:rows.append({"id":node,"source":w.AmbientTransport.point(node),"kind":"ambient","channel":channel})
	if diet in ["waste","gas"]:
		# Sparse residue index is built once per due event batch, not per
		# specialist, and the original ground stock is checked at allocation.
		if not idx.has("residue_sources"):
			idx.residue_sources=[]
			for k in w.soil:
				if int(w.soil[k].get("waste_units",0))>=1000:idx.residue_sources.append({"id":k,"source":Caves.point(k),"kind":"residue"})
		rows.append_array(idx.residue_sources)
	if diet=="life_energy":
		for b in habitat_candidates(s,idx,g.sector):
			if not b.alive or b.is_egg or b.hp<=0 or b.attached!="" or not w.visible_body(b) or Profiles.get_profile(b).diet=="life_energy":continue
			if w.distance(here,cell(b.cell))<=SECTOR+8:rows.append({"id":b.uid,"source":cell(b.cell),"kind":"ghost"})
	# No candidate means no possible legal meal. Avoid a whole-area search
	# until a finite mineral, residue, ambient packet or prey exists.
	if rows.is_empty():return {}
	var reach:=Reach.distances(w,here,SECTOR+12,{})
	var sources:Array=[]
	for row in rows:
		var best:=2147483647;var stand:=Vector2i(-1,-1)
		for d in [Vector2i.ZERO]+Array(w.DIRS):
			var q:Vector2i=row.source+d
			if int(reach.get(q,2147483647))<best:best=int(reach[q]);stand=q
		if stand.x<0:continue
		var item:Dictionary=row.duplicate(false);item.stand=stand;item.distance=best
		sources.append(item)
	sources.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.id<y.id)
	return {"reach":reach,"sources":sources,"anchor":here}

static func specialist_allocate(s:Dictionary,w:Ledger,a:Dictionary,pool:Dictionary,minutes:int)->bool:
	w.last_supply_minutes=0
	if pool.is_empty() or minutes<5 or a.hunger<30 or not w.load_identity() or not Special.ready(w,a) or int(a.get("special_food_minute",-1))==w.minute:return false
	var here:=cell(a.cell)
	if not pool.reach.has(here):return false
	var p:=Profiles.get_profile(a);var options:Array=[]
	for row in pool.sources:
		var n:=0;var nutrition:=8.0;var pref:=1.0
		match row.kind:
			"mineral":
				var r:Dictionary=w.resources[row.id]
				if r.environment.last_work==w.minute:continue
				n=w.Materials.source_stock(w,r,"stone");var mineral:=Special.mineral_type(r.id,"",r.kind);nutrition=float(Special.MINERALS[mineral].nutrition);pref=Special.mineral_preference(a,mineral)
			"remains":
				var b:Dictionary=w.animals.get(row.id,{})
				if b.is_empty() or cell(b.cell)!=row.source:continue
				n=Meat.material_stock(b);var mineral:="iron_ore" if b.body_remains.kind=="metal" else "basalt";nutrition=float(Special.MINERALS[mineral].nutrition);pref=Special.mineral_preference(a,mineral)
			"ambient":n=int(w.AmbientTransport.node_amount(w,row.id,row.channel)/8)
			"residue":n=int(w.soil[row.id].get("waste_units",0)/1000)
			"ghost":
				var b:Dictionary=w.animals.get(row.id,{})
				if b.is_empty() or not b.alive or b.hp<=0 or b.uid==a.uid or cell(b.cell)!=row.source or w.distance(here,row.source)>8:continue
				if w.touch_record.is_valid():w.touch_record.call(b.uid)
				if b.activity!="sleep" or b.energy<25:continue
				n=mini(8,floori(float(b.energy)-20))
		if n<=0:continue
		var steps:=maxi(w.distance(here,row.stand),absi(int(pool.reach[here])-int(row.distance)))
		if steps*2+5>minutes:continue
		var cost:=float(steps)*0.16*Size.inertia(a,p)*w.movement_energy_factor()
		if a.energy<cost+15:continue
		var opt:Dictionary=row.duplicate(false);opt.distance=-minf(a.hunger,Size.food_satiation(a,n,nutrition,p))*pref/(1.0+steps);opt.steps=steps;opt.cost=cost;options.append(opt)
	for row in Coarse.nearest(options,8):
		var paid:=special_debit(s,w,a,row,row.stand)
		if paid.is_empty():continue
		Size.pay_energy(a,float(a.energy)-float(row.cost)-float(paid.extra))
		a.special_food_minute=w.minute;w.last_supply_minutes=5+int(row.steps)*2
		receipt(s,a.uid,"remote_special_intake",{"diet":p.diet,"source":row.id,"amount":paid.amount,"hunger_before":paid.old,"hunger_after":a.hunger,"energy":float(row.cost)+float(paid.extra),"group_allocation":true})
		return true
	return false

# A living root cluster consumes only its real root-zone stocks, and
# only during actual daylight assimilation windows.
static func root_intake(s:Dictionary,w:Ledger,a:Dictionary,minutes:int)->bool:
	w.last_supply_minutes=0
	var light_ticks:=0
	for m in range(w.minute-minutes+5,w.minute+1,5):
		if m%15==0 and Climate.light(w,m)>=0.12:light_ticks+=1
	var gain:=Size.food_satiation(a,2,8.0,Profiles.get_profile(a))
	var due:=maxi(ceili(maxf(0.0,float(a.hunger)-15.0)/maxf(0.01,gain)),ceili(maxf(0.0,float(a.thirst)-20.0)/12.0))
	var windows:=mini(int(minutes/5),mini(due,light_ticks))
	if windows<=0 or not w.load_identity():return false
	var n:=Special.root_debit(w,a,windows)
	if n<=0:return false
	w.last_supply_minutes=n*5
	receipt(s,a.uid,"remote_root_intake",{"nutrient":n,"moisture":n,"minutes":w.last_supply_minutes})
	return true

static func habitat_sector_members(s:Dictionary,idx:Dictionary)->Dictionary:
	if not idx.has("members_by_sector"):
		idx.members_by_sector={}
		for a in s.animals.values():
			if a.has("underground"):continue
			var k:=key(sector(cell(a.cell)))
			if not idx.members_by_sector.has(k):idx.members_by_sector[k]=[]
			idx.members_by_sector[k].append(a.uid)
	return idx.members_by_sector

static func habitat_candidates(s:Dictionary,idx:Dictionary,sector_id:String)->Array:
	var members:Dictionary=habitat_sector_members(s,idx)
	var out:Array=[]
	for uid in members.get(sector_id,[]):
		if s.animals.has(uid):
			var a:Dictionary=s.animals[uid]
			if key(sector(cell(a.cell)))==sector_id:out.append(a)
	return out

# The original 3x3-sector threat collection repeated the same nine
# habitat_candidates() scans for every species in one spatial sector.
# Preserve its exact (sector order, member order) snapshot and re-evaluate
# mutable position, life, HP and hunting species on EVERY encounter.
# No position, evolution, death, or new admission is guessed from a cache.
# The source index is already fixed at its first event read; a late move
# into a different sector remains excluded exactly as in habitat_candidates.
static func habitat_neighborhood_hunters(s:Dictionary,idx:Dictionary,anchor:Vector2i)->Array:
	if not idx.has("neighborhood_member_rows"):idx.neighborhood_member_rows={}
	var slot:String=key(anchor)
	if not idx.neighborhood_member_rows.has(slot):
		var members:Dictionary=habitat_sector_members(s,idx)
		var rows:Array=[]
		for dy in range(-1,2):
			for dx in range(-1,2):
				var sector_id:String=key(anchor+Vector2i(dx,dy))
				for uid in members.get(sector_id,[]):
					rows.append([uid,sector_id])
		idx.neighborhood_member_rows[slot]=rows
	var threats:Array=[]
	for entry in idx.neighborhood_member_rows[slot]:
		var uid:String=entry[0]
		if not s.animals.has(uid):continue
		var a:Dictionary=s.animals[uid]
		if key(sector(cell(a.cell)))!=str(entry[1]):continue
		if a.alive and a.hp>0 and not a.is_egg and Profiles.hunts(a):threats.append(a)
	return threats

## An inland resident cannot prove an entire border route in one habitat
## interval. After local supply fails, pay for a bounded connected prefix
## toward an adjacent region. Only the existing border owner may authorize
## a region_journey or complete the actual transfer.
static func risk_retreat(s:Dictionary,w:Ledger,a:Dictionary,threat:Vector2i,minutes:int,hazard:String="",source:String="")->bool:
	var here:=cell(a.cell)
	if a.energy<12 or a.attached!="" or minutes<2:return false
	var wet:=Profiles.aquatic_resident(a)
	var shape:Array=Space.cached_shape(w,a)
	var sites_context:Dictionary={}
	var context:Variant=null
	for row in w.Defense.retreat_candidates(w,a,threat,{},mini(5,int(minutes/2))).slice(0,8):
		if hazard=="fire" and w.AmbientTransport.amount(w,row.goal,"heat")>=w.AmbientTransport.amount(w,here,"heat"):continue
		var route:=route_to(row.routes,here,row.goal,wet)
		if route.is_empty() or not stage_site(w,a,row.goal,true,sites_context):continue
		if context==null:context=movement_context(w,a)
		var clear:=swept_prefix(w,a,route,context)==route.size()
		var cost:=float(route.size())*0.32*float(shape[3])*w.movement_energy_factor()
		if not clear or a.energy<cost+5.0:continue
		Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(row.goal);a.erase("rt_position");a.target="";FoodSearch.abandon(a);a.activity="rest"
		Entity.Next.step(w,a);inc(s,"steps",route.size());w.last_supply_minutes=route.size()*2
		w.event("fire_escape_started" if hazard=="fire" else "predator_retreat",a.uid,{"from":w.xy(here),"to":a.cell,"threat":w.xy(threat),"energy":cost})
		# Only leave immediate contact range through real paid motion.
		if hazard=="" and source!="" and w.animals.has(source) and w.Defense.natural_enemy(a,w.animals[source]) and Vector2(row.goal-threat).length()*32.0>192.0 and w.distance(here,row.goal)>=2:
			w.Experience.overcome(w,a,source,"escape")
		return true
	return false
static func interior_approach(s:Dictionary,w:Ledger,a:Dictionary,minutes:int,seasonal:bool,preferred:String,directed:bool=false)->bool:
	var here:=cell(a.cell);var from:String=w.get_meta("region_id")
	var wet:=Profiles.aquatic_resident(a)
	if wet and Entity.Basins.medium(w,here)!="marine":return false
	var steps:=mini(12,int(minutes/2))
	if steps<=0:return false
	var p:=Profiles.get_profile(a)
	var directions:Array=[]
	for d in w.DIRS:
		var to:=Atlas.neighbor(from,d)
		if directed and to!=preferred:continue
		if to=="" or Migration.reverse_edge(w,a,to):continue
		var spec:=Atlas.tile(to,Atlas.SEED,w.totals.get(Atlas.GEOGRAPHY,false),w.totals.get(Atlas.PlanGeo.VERSION,false))
		if wet and spec.biome not in ["coast","ocean"]:continue
		var warmth:=Migration.climate_advantage(w,a,to) if seasonal else 0.0
		if seasonal and a.hunger<70 and a.thirst<75 and warmth<1.0:continue
		var edge:=Migration.edge_cell(w,a,d,here.y if d.x!=0 else here.x)
		var bonus:=warmth*3.0-Migration.return_penalty(w,a,to)+(3.0 if preferred==to else 0.0)
		if w.Defense.relocation_due(w,a):bonus-=w.Defense.departure_risk(w,a,here,d)
		bonus+=Migration.water_preference(w,a,spec)
		if p.diet=="tree":bonus+=float(spec.trees)*0.12
		elif p.diet=="grass":bonus+=float(spec.grass)*0.08
		elif p.diet in ["seed","flower"]:bonus+=float(spec.flowers)*0.08
		directions.append({"d":d,"to":to,"distance":float(w.distance(here,edge))-bonus})
	if directions.is_empty():return false
	var routes:=Reach.water_routes(w,here,{},steps,a) if wet else Reach.distances(w,here,steps,{})
	var shape:Array=[Space.volume(a),Space.projection_body(a),Space.core_volume(a),Size.inertia(a,p)]
	var sites_context:Dictionary={}
	var sweep:Variant=null;var broadphase:Array=[]
	var inertia:float=shape[3];var energy_factor:=w.movement_energy_factor()
	for row in Coarse.nearest(directions.map(func(x):return {"id":x.to,"distance":x.distance,"d":x.d,"to":x.to}),4):
		var d:Vector2i=row.d;var choices:Array=[]
		for q in routes:
			var progress:float=Vector2(q-here).dot(Vector2(d))
			if progress<=0 or FoodSearch.rejected(w,a,"",q):continue
			choices.append({"id":key(q),"goal":q,"distance":-progress+0.1*float(w.distance(here,q) if wet else routes[q])})
		for option in Coarse.nearest(choices,12):
			var path:=route_to(routes,here,option.goal,wet)
			if path.is_empty() or not stage_site(w,a,option.goal,true,sites_context):continue
			var cost:=float(path.size())*0.16*inertia*energy_factor
			if a.energy<cost+8:continue
			var start:=Motor.point(a);var point:=Vector3(start.x,start.y,0.0);var clear:=true
			for step in path:
				var dest:=Vector3(step.x*32.0,step.y*32.0,0.0)
				if sweep==null:
					sweep=Space.sweep_context(w,a);broadphase=Space.prepare_local_context(sweep)
				if not Space.permits(w,a,point,dest,Space.local_context(a,point,dest,sweep,broadphase)):clear=false;break
				point=dest
			if not clear:continue
			Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(option.goal);a.erase("rt_position");a.target="";FoodSearch.abandon(a);a.activity="rest"
			if not path.is_empty():Entity.Next.step(w,a)
			inc(s,"steps",path.size());w.last_supply_minutes=path.size()*2
			w.event("remote_migration_approach",a.uid,{"from":w.xy(here),"to":a.cell,"target":row.to,"cells":path.size(),"energy":cost})
			return true
	return false

static func departure_due(w:Ledger,a:Dictionary)->bool:
	return a.has("region_journey") or a.hunger>=70 or a.thirst>=75 or Migration.seasonal_due(w,a) or w.Defense.relocation_due(w,a) or a.species_id=="HUMAN" and Migration.market_due(w,a,true,true,true)

static func migrate(s:Dictionary,w:Ledger,a:Dictionary,minutes:int,preferred:String="")->bool:
	var starting:bool=a.species_id=="HUMAN" and not a.has("region_journey")
	var previous:String=a.human_mind.aim if starting else ""
	var moved:=migration_step(s,w,a,minutes,preferred)
	if starting and not a.has("region_journey"):a.human_mind.aim=previous
	return moved

static func migration_step(s:Dictionary,w:Ledger,a:Dictionary,minutes:int,preferred:String)->bool:
	var committed:Dictionary=a.get("region_journey",{});var from:String=w.get_meta("region_id")
	var seasonal:=Migration.seasonal_due(w,a)
	var merchant:bool=a.get("species_id","")=="HUMAN" and (not committed.is_empty() and a.get("human_mind",{}).get("aim")=="market_travel" or committed.is_empty() and Migration.market_start(w,a,true))
	if merchant and (a.hunger>=45 or a.thirst>=45 or a.energy<25 or Climate.rest_window(w,a)):return false
	var danger:=w.Defense.relocation_due(w,a)
	var pursuit:=Migration.pursuit_memory(a)
	if Migration.pursuit_abort(w,a,pursuit):
		a.erase("region_journey");FoodSearch.abandon(a);a.last_region_move=w.minute
		w.event("reunion_abandoned" if pursuit.kind=="reunion_departure" else "revenge_abandoned",a.uid,{"to":pursuit.data.to});return false
	if Migration.expire(w,a):return false
	if not Migration.portable(w,a):return false
	if not committed.is_empty() and Migration.ready(w,a):return true
	if committed.is_empty() and not merchant and (a.energy<25 or (a.hunger<70 and a.thirst<75 and not seasonal and not danger) or int(a.get("last_region_move",-1440))+360>w.minute):return false
	if not committed.is_empty() and not merchant and pursuit.is_empty() and a.hunger<55 and a.thirst<60 and not danger and Migration.climate_advantage(w,a,committed.to)<1.0:
		a.erase("region_journey");w.event("regional_migration_reconsidered",a.uid,{"to":committed.to,"supply":"cohort_intake"});return false
	if minutes<2 or a.energy<18:return false
	var here:=cell(a.cell);var wet:=Profiles.aquatic_resident(a);var p:=Profiles.get_profile(a)
	if not committed.is_empty() and here==cell(committed.goal):return true
	# Inland scarcity may require several real habitat intervals before an
	# edge is within the native proof radius. Do not trap residents inland.
	if committed.is_empty() and merchant and Migration.market_distance(w,a)>48:
		var destination:String=Migration.travel_exit(w,a)
		if destination=="":destination=Migration.inland_exit(w,a)
		a.human_mind.aim=""
		if destination=="" or not HumanNPC.Brain.travel_ready(w,a,Migration.travel_stock(w,a),mini(12,int(minutes/2))+10):return false
		return interior_approach(s,w,a,minutes,false,destination,true)
	if committed.is_empty() and mini(mini(here.x,here.y),mini(w.map_width-1-here.x,w.map_height-1-here.y))>49:
		return interior_approach(s,w,a,minutes,seasonal,preferred)
	var medium:=Entity.Basins.medium(w,here) if wet else "";var options:Array=[]
	var routes:Dictionary={}
	var sites_context:Dictionary={}
	if committed.is_empty():
		var edges:Array=[]
		var goals:Array=[]
		var stock:Dictionary=Migration.travel_stock(w,a) if merchant else {}
		var destination:String=Migration.travel_exit(w,a) if merchant else ""
		for d in w.DIRS:
			var to:=Atlas.neighbor(from,d)
			if destination!="" and to!=destination:continue
			if to=="" or Migration.reverse_edge(w,a,to):continue
			var along:int=here.y if d.x!=0 else here.x
			# The nearest body-safe edge center bounds every lateral candidate.
			var closest:=Migration.edge_cell(w,a,d,along)
			if w.distance(here,closest)>48:continue
			var spec:=Atlas.tile(to,Atlas.SEED,w.totals.get(Atlas.GEOGRAPHY,false),w.totals.get(Atlas.PlanGeo.VERSION,false))
			var warmth:=Migration.climate_advantage(w,a,to) if seasonal else 0.0
			if seasonal and a.hunger<70 and a.thirst<75 and warmth<1.0:continue
			var bonus:float=warmth*3.0+(Migration.market_preference(w,a,to) if merchant else 0.0)
			if wet and medium=="fresh":
				var fraction:=Channels.border_fraction(from,d,w.totals.get(Atlas.PlanGeo.VERSION,false))
				if fraction<0:continue
				var edge:=Channels.boundary(w,d,fraction);along=edge.y if d.x!=0 else edge.x
			elif wet and spec.biome not in ["coast","ocean"] and float(spec.get("marine_fraction",0.0))<=0.0:continue
			for offset in ([0,-1,1] if wet and medium=="fresh" else [0,-2,2,-5,5,-9,9]):
				var q:=Vector2i(closest.x,along+int(offset)) if d.x!=0 else Vector2i(along+int(offset),closest.y)
				if not w.inside(q) or w.distance(here,q)>48 or (wet and not Migration.wet_edge(w,a,q,d,medium)):continue
				edges.append({"q":q,"d":d,"to":to,"spec":spec,"bonus":bonus});goals.append(q)
		# The emergency return uses the same geometric search, only if it
		# is actually an eligible fallback. No duplicate full-radius scan.
		if Migration.needs_arrival_survey(w,a) and (a.hunger>=95 or a.thirst>=95):
			var old:String=a.regional_arrival.from;var d:=Migration.delta(from,old)
			goals.append(Migration.edge_cell(w,a,d,here.y if d.x!=0 else here.x))
		routes=Reach.routes_to(w,here,goals,48,wet,a)
		for edge in edges:
			var q:Vector2i=edge.q;var d:Vector2i=edge.d;var to:String=edge.to;var spec:Dictionary=edge.spec
			if not routes.has(q) or not stage_site(w,a,q,true,sites_context):continue
			var path:=route_to(routes,here,q,wet)
			if path.is_empty() and q!=here:continue
			if merchant and not HumanNPC.Brain.travel_ready(w,a,stock,path.size()+10):continue
			var score:=float(path.size())-float(edge.bonus)+Migration.return_penalty(w,a,to)-(3.0 if preferred==to else 0.0)
			if danger:score+=w.Defense.departure_risk(w,a,here,d)+w.Defense.risk_cost(w,a,q)
			score-=Migration.water_preference(w,a,spec)
			if p.diet=="tree":score-=float(spec.trees)*0.12
			elif p.diet=="grass":score-=float(spec.grass)*0.08
			elif p.diet in ["seed","flower"]:score-=float(spec.flowers)*0.08
			options.append({"id":to+":"+key(q),"distance":score,"to":to,"goal":q,"route":path})
		# No fresh regional option: make one real, bounded inland survey at
		# this rare shortage event. It uses the same paid path and endpoint
		# clearance owner as all other dormant relocation.
		if options.is_empty() and Migration.needs_arrival_survey(w,a):
			var shape:Array=[Space.volume(a),Space.projection_body(a),Space.core_volume(a),Size.inertia(a,p)]
			var survey_routes:Dictionary=Reach.water_routes(w,here,{},Migration.ARRIVAL_SURVEY_RADIUS,a) if wet else Reach.distances(w,here,Migration.ARRIVAL_SURVEY_RADIUS,{})
			for row in Migration.survey_candidates(w,a,survey_routes).slice(0,8):
				var q:Vector2i=row.goal
				if FoodSearch.rejected(w,a,"",q):continue
				var route:=route_to(survey_routes,here,q,wet)
				if route.is_empty():continue
				var point:=Motor.point(a);var from_point:=Vector3(point.x,point.y,0.0);var clear:=true
				for step in route:
					var dest_point:=Vector3(step.x*32.0,step.y*32.0,0.0)
					if not Space.solid_clear(w,a,from_point,dest_point,shape):clear=false;break
					from_point=dest_point
				if not clear:FoodSearch.reject(w,a,"",q,"arrival_survey_blocked");continue
				var paid_steps:=mini(route.size(),int(minutes/2))
				while paid_steps>0:
					var dest:Vector2i=route[paid_steps-1];var cost:=float(paid_steps)*0.16*Size.inertia(a,p)*w.movement_energy_factor()
					if a.energy>=cost+8 and stage_site(w,a,dest,true):
						Size.pay_energy(a,float(a.energy)-cost);a.cell=w.xy(dest);a.erase("rt_position");a.target="";a.activity="rest"
						Entity.Next.step(w,a)
						w.last_supply_minutes=paid_steps*2;inc(s,"steps",paid_steps)
						w.event("remote_arrival_survey",a.uid,{"from":w.xy(here),"to":a.cell,"previous":a.regional_arrival.from,"cells":paid_steps,"energy":cost})
						return true
					paid_steps-=1
			# If the geometry prevents all local surveying, preserve a real
			# emergency escape to the previous region rather than a hard ban.
			if a.hunger>=95 or a.thirst>=95:
				var old:String=a.regional_arrival.from;var d:=Migration.delta(from,old)
				var q:=Migration.edge_cell(w,a,d,here.y if d.x!=0 else here.x)
				if routes.has(q) and stage_site(w,a,q,true) and (not wet or Migration.wet_edge(w,a,q,d,medium)):
					var path:=route_to(routes,here,q,wet)
					if q==here or not path.is_empty():options.append({"id":old+":"+key(q),"distance":0.0,"to":old,"goal":q,"route":path})
	else:
		var goal:=cell(committed.goal)
		var continuation:=current_route(w,a,"remote_migration")
		if not continuation.is_empty():
			if continuation.goal==goal and continuation.resource==committed.to:
				var paid:=execute_route(w,a,continuation,minutes)
				if not paid.is_empty():
					a.erase("forage_search");inc(s,"steps",int(paid.cells))
					w.event("remote_migration_progress",a.uid,{"from":paid.from,"to":paid.to,"target":committed.to,"cells":paid.cells,"energy":paid.energy})
					return true
				if w.journey_paths.has(a.uid):return false
			else:w.journey_paths.erase(a.uid)
		routes=Reach.routes_to(w,here,[goal],48,wet,a)
		var path:=route_to(routes,here,goal,wet)
		if path.is_empty():return false
		options.append({"id":committed.to,"distance":0.0,"to":committed.to,"goal":goal,"route":path})
	var sweep:Variant=null;var broadphase:Array=[]
	var inertia:=Size.inertia(a,p);var energy_factor:=w.movement_energy_factor()
	for row in Coarse.nearest(options,8):
		var route:Array=row.route;var count:=mini(route.size(),int(minutes/2));var start:=Motor.point(a);var point:=Vector3(start.x,start.y,0.0);var walked:=0
		for i in range(count):
			var q:Vector2i=route[i];var next:=Vector3(q.x*32.0,q.y*32.0,0.0)
			var cost:=float(i+1)*0.16*inertia*energy_factor
			if a.energy<cost+8:break
			if sweep==null:
				sweep=Space.sweep_context(w,a);broadphase=Space.prepare_local_context(sweep)
			if not Space.permits(w,a,point,next,Space.local_context(a,point,next,sweep,broadphase)):break
			point=next;walked+=1
		if walked<=0 and not route.is_empty():continue
		if committed.is_empty():
			a.region_journey={"from":from,"to":row.to,"goal":w.xy(row.goal),"started":w.minute,"until":w.minute+360}
			w.event("regional_migration_started",a.uid,a.region_journey)
			if danger:w.Defense.remember_relocation(w,a,a.region_journey)
		if walked>0:
			var job:=route_record(w,a,"remote_migration",row.goal,route,row.to)
			var cost:=float(walked)*0.16*inertia*energy_factor
			a.erase("forage_search");commit_route(w,a,job,walked,walked,cost)
			inc(s,"steps",walked);w.last_supply_minutes=walked*2
			w.event("remote_migration_progress",a.uid,{"from":w.xy(here),"to":a.cell,"target":row.to,"cells":walked,"energy":cost})
		return true
	return false

static func settle_vitality(w:Ledger,a:Dictionary,rate:Dictionary,ticks:int,old_minute:int,old_hunger:float,old_thirst:float)->int:
	var end:=w.minute;var final_age:int=a.age;var final_stage:int=a.stage_age
	var injured:=0
	# Walk only the (at most eight) five-minute due events of endangered
	# individuals, not the world's real-time physics clock.
	for t in range(1,ticks+1):
		w.minute=old_minute+t*5;a.age=final_age-(ticks-t)*5;a.stage_age=final_stage-(ticks-t)*5
		a.hunger=minf(100.0,old_hunger+float(rate.hunger)*t);a.thirst=minf(100.0,old_thirst+float(rate.thirst)*t)
		if a.hp>0 and (a.hunger>=95 or a.thirst>=95):Vitals.harm(w,a,0.4);injured+=1
		if a.hp>0 and Profiles.stage(a,"adult"):
			var profile:=Profiles.get_profile(a);var span:=Profiles.adult_lifespan_minutes(a);var age:float=a[profile.get("age_field","age")]
			if age>span*0.85:Vitals.harm(w,a,0.1+0.6*clampf((age-span*0.85)/(span*0.15),0.0,1.0))
		if a.hp<=0:
			a.erase("region_journey");a.activity="rest";Vitals.ko_tick(w,a)
			if not a.alive or w.unsupported_death!="":break
			Vitals.recover(w,a)
			if a.hp<=0:a.activity="knockdown"
	if a.alive:a.age=final_age;a.stage_age=final_stage
	w.minute=end
	return injured

static func feed_meat(s:Dictionary,w:Ledger,a:Dictionary,b:Dictionary)->bool:
	if not b.has("meat") or b.attached!="" or b.has("corpse_height") or a.get("underground",{}).get("cave","")!=b.get("underground",{}).get("cave","") or not Meat.edible(a,b):return false
	var m:Dictionary=b.meat;var freshness:=Meat.freshness(w,m)
	if freshness<0.35:return false
	var eaten:=0;var wanted:=Meat.portion(w,a,b)
	for lot in m.lots:
		if lot.holder!="" or not lot.anchor:continue
		var n:=mini(int(lot.g),wanted-eaten)
		if n<=0:break
		lot.g-=n;eaten+=n
	if eaten<=0:return false
	Meat.prune(m);m.eaten_g+=eaten;inc(s,"meat_eaten_g",eaten)
	residue(s,a,"meat",float(eaten)/100.0)
	a.hunger=maxf(0.0,float(a.hunger)-float(eaten)*float(m.nutrition_per_kg)*freshness/1000.0/Size.food_demand(a,Profiles.get_profile(a)))
	receipt(s,a.uid,"remote_cohort_meat",{"source":b.uid,"amount_g":eaten,"freshness":freshness})
	return true

static func hunt(s:Dictionary,w:Ledger,a:Dictionary,g:Dictionary,idx:Dictionary)->bool:
	if not a.alive or a.is_egg or a.hp<=0 or a.has("underground") or a.hunger<45 or a.thirst>=70 or a.energy<35 or not Profiles.hunts(a) or not Climate.hunt_allowed(w,a) or w.minute<int(a.get("bird_hunt_retry",0)):return false
	var best:Dictionary={};var utility:Dictionary={}
	# Only a shared habitat, not a global all-pairs pursuit or a teleport.
	var current_sector:=key(sector(cell(a.cell)));var basin:String=idx.water.get(key(cell(a.cell)),"") if Profiles.aquatic_resident(a) else ""
	var center:=sector(cell(a.cell));var candidates:Array=[];var here:=cell(a.cell);var radius:=24
	for dy in range(-1,2):
		for dx in range(-1,2):
			candidates.append_array(habitat_candidates(s,idx,key(center+Vector2i(dx,dy))))
	var reachable:Dictionary={};var searched:=false
	var egg_choice:Dictionary={};var egg_score:=0.0;var egg_cost:=0.0
	for b in candidates:
		if b.uid==a.uid or b.has("underground") or w.distance(here,cell(b.cell))>radius or Profiles.aquatic_resident(a)!=Profiles.aquatic_resident(b):continue
		if basin!="" and idx.water.get(key(cell(b.cell)),"")!=basin:continue
		if w.touch_record.is_valid() and b.alive and Profiles.prey_for(a,b):w.touch_record.call(b.uid)
		if not b.alive:
			# Existing nearby carcass access is retained; no free long-range meal.
			if w.distance(here,cell(b.cell))<=12 and feed_meat(s,w,a,b):return true
			continue
		# Parenthood, adoption and tribe membership do not confer immunity.
		# The same food compatibility, geometry, pursuit and combat risk apply.
		if not Profiles.prey_for(a,b):continue
		if not w.load_identity():return false
		if not searched:
			if not Profiles.flies(a):reachable=Reach.water_routes(w,here,{},radius,a) if Profiles.aquatic_resident(a) else Reach.distances(w,here,radius,{})
			searched=true
		if b.is_egg:
			var origin:=Motor.point3(w,a);var target:=Motor.point3(w,b)
			var length:=INF
			var reach:=maxf(32.0,float(Space.volume(a).x)+float(Space.volume(b).x)+12.0)
			for d in w.DIRS:
				var dest:=target+Vector3(d.x*reach*0.85,d.y*reach*0.85,0)
				if Profiles.flies(a):
					if not Space.permits(w,a,dest,dest):continue
					var flown:=flight_length(w,a,origin,dest)
					if flown>=0:length=minf(length,flown)
				elif b.attached=="":
					var q:=cell(b.cell)+Vector2i(d)
					if not reachable.has(q) or not stage_site(w,a,q,true):continue
					length=minf(length,Reach.distance_at(reachable,here,q)*32.0)
			if is_inf(length):continue
			var cost:=length/32.0*0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
			if a.energy<cost+8 or length/32.0>radius:continue
			var score:float=minf(float(a.hunger),Meat.egg_gain(w,a,b))-cost*Size.EXERTION_HUNGER-0.5
			if score>egg_score:egg_choice=b;egg_score=score;egg_cost=cost
			continue
		if b.hp<=0:continue
		var steps:=Birds.hunt_steps(w,a,b,reachable) if b.attached=="" else -1.0
		if b.attached!="" and Profiles.flies(a):
			var origin:=Motor.point3(w,a);var perch:=Motor.point3(w,b)
			for d in w.DIRS:
				var spacing:float=float(w.Combat.spacing(a,b,Vector2i(d)))*32.0
				var dest:=perch+Vector3(d.x*spacing,d.y*spacing,0.0)
				var length:=flight_length(w,a,origin,dest)
				if length>=0.0 and (steps<0 or length/32.0<steps):steps=length/32.0
		if steps<0 or steps>radius:continue
		var v:=Birds.hunt_value(w,a,b,steps)
		if v.get("viable",false) and (utility.is_empty() or v.score>utility.score):best=b;utility=v
	if not egg_choice.is_empty() and (utility.is_empty() or egg_score>float(utility.score)):
		Size.pay_energy(a,float(a.energy)-egg_cost)
		if Meat.consume_egg(w,a,egg_choice):
			a.bird_hunt_retry=w.minute+5
			if w.changed_record.is_valid():w.changed_record.call(egg_choice.uid)
			return true
	if best.is_empty():return false
	var exchange=w.Combat.CohortConflict
	var move:Dictionary=exchange.choice(w,a,best)
	if move.is_empty():return false
	var aa:Dictionary=w.individual.stats(a);var bb:Dictionary=w.individual.stats(best)
	var pursuit_speed:float=float(aa.SPEED)*(1.5 if Profiles.flies(a) else 1.0)*clampf(float(a.energy)/100.0,0.2,1.0)
	var escape_speed:float=float(bb.SPEED)*(2.5 if Profiles.flies(best) else 1.2)*clampf(float(best.energy)/100.0,0.2,1.0)
	var ranged:bool=move.carrier in ["line","ball","net","cloud","area"]
	var access:float=1.0 if not Profiles.flies(best) or Profiles.flies(a) or ranged else 0.35
	var contact:=clampf(pursuit_speed/maxf(1.0,pursuit_speed+escape_speed*w.Combat.Traits.danger_readiness(best))*access,0.05,0.95)
	var travel:float=minf(float(utility.energy),float(utility.steps)*0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()+3.0)
	Size.pay_energy(a,maxf(0.0,float(a.energy)-travel));a.bird_hunt_retry=w.minute+30
	var escaped:=w.rng.randf()>=contact
	var damage:=0;var counter:=0
	var event_id:String="hunt:"+a.uid+":"+str(w.minute)
	var la:int=a.level;var lb:int=best.level
	var ca:int=w.Vitals.maximum(a);var cb:int=w.Vitals.maximum(best)
	if not escaped:
		damage=maxi(0,exchange.attack(w,a,best,move,event_id,true))
		if best.hp>0:
			var reply:Dictionary=exchange.choice(w,best,a)
			if not reply.is_empty() and (not Profiles.flies(a) or Profiles.flies(best) or reply.carrier in ["line","ball","net","cloud","area"]):
				counter=maxi(0,exchange.attack(w,best,a,reply,event_id,true))
	if best.hp>0:
		Size.pay_energy(best,maxf(0.0,float(best.energy)-minf(5.0,float(best.energy))))
		# Alerted prey may escape to another actually reachable, unoccupied
		# nearby stand. No arbitrary immunity or population-based protection.
		var home:=cell(best.cell);var options:Array=[]
		for d in w.DIRS:
			for n in [2,3,1]:
				var q:Vector2i=home+Vector2i(d)*int(n)
				if w.distance(q,here)<=w.distance(home,here) or not w.walkable(q) or not stage_site(w,best,q,true):continue
				options.append(q)
		if best.attached=="" and not Profiles.aquatic_resident(best):
			for q in options:
				var start:=Motor.point3(w,best);var dest:=Vector3(q.x*32.0,q.y*32.0,0.0)
				var length:float=flight_length(w,best,start,dest) if Profiles.flies(best) else start.distance_to(dest) if Space.permits(w,best,start,dest) else -1.0
				if length<0:continue
				var cost:=length/32.0*0.16*Size.inertia(best,Profiles.get_profile(best))*w.movement_energy_factor()
				if best.energy<cost:continue
				Size.pay_energy(best,float(best.energy)-cost);best.cell=w.xy(q);best.erase("rt_position");best.target=""
				# Only a completed physical retreat counts; a statistical miss alone does not.
				if w.distance(home,q)>=2:w.Experience.overcome(w,best,a.uid,"escape")
				break
	# Settle the exact paid exchange once, before the death/meal transaction.
	# Both pre-exchange levels are retained; misses and scavenging earn no
	# combat XP. Same canonical hostile settlement as the detailed cohort.
	exchange.credit_hostile(w,a,best,damage,lb,la,cb,event_id,best.hp==0 and damage>0)
	exchange.credit_hostile(w,best,a,counter,la,lb,ca,event_id,a.hp==0 and counter>0)
	if w.changed_record.is_valid():w.changed_record.call(best.uid)
	var success:bool=best.hp<=0 and damage>0
	receipt(s,a.uid,"remote_cohort_hunt",{"prey":best.uid,"success":success,"probability":contact,"escaped":escaped,"damage":damage,"counter":counter,"move":move.base,"energy":travel})
	if not success:return false
	w.die(best,"predation",a.uid)
	return feed_meat(s,w,a,best)

# A committed cargo transfer is one habitat event with a legal endpoint.
# No new packet is created and the original native store owns the debit.
static func cave_route_to_room(w:Ledger,c:Dictionary,a:Dictionary,room:String)->Array:
	var here:=cell(a.underground.cell);var best:Array=[]
	for k in c.tiles:
		if c.tiles[k].room!=room:continue
		var route:=Caves.actor_path(w,c,a,here,Caves.point(k))
		if not route.is_empty() and (best.is_empty() or route.size()<best.size()):best=route
	return best

static func cave_paid_move(s:Dictionary,w:Ledger,a:Dictionary,route:Array,minutes:int,reserve:float=8.0)->int:
	if route.is_empty():return -1
	var steps:int=route.size()-1
	var time:=ceili(float(steps)*2.0/5.0)*5
	var cost:=float(steps)*0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
	if time+5>minutes or a.energy<cost+reserve:return -1
	Size.pay_energy(a,float(a.energy)-cost)
	a.underground.cell=route.back().duplicate();inc(s,"steps",steps)
	return time

# Advance a paid prefix when a legitimate cave route exceeds one cohort
# deadline. The original packet remains reserved; no movement motor.
static func cave_partial(s:Dictionary,w:Ledger,a:Dictionary,route:Array,minutes:int,reserve:float=8.0)->int:
	if route.size()<2 or minutes<5:return 0
	var count:=mini(route.size()-1,int(minutes/2))
	if count<=0:return 0
	var per:=0.16*Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
	count=mini(count,floori(maxf(0.0,float(a.energy)-reserve)/maxf(0.001,per)))
	if count<=0:return 0
	var spent:=ceili(float(count)*2.0/5.0)*5
	if spent>minutes:return 0
	Size.pay_energy(a,float(a.energy)-per*count);a.underground.cell=route[count].duplicate();inc(s,"steps",count)
	return spent

static func cave_transaction(s:Dictionary,w:Ledger,a:Dictionary,minutes:int)->int:
	if minutes<5 or not a.alive or a.hp<=0 or not a.has("underground"):return 0
	var c:Dictionary=w.caves[a.underground.cave];var here:=cell(a.underground.cell)
	if a.has("cave_food"):
		var pack:Dictionary=a.cave_food
		if int(pack.expires)<=w.minute:
			inc(s,"cave_"+str(pack.kind)+"_lost",int(pack.amount));a.erase("cave_food")
			return 0
		if pack.has("child"):
			var child:Dictionary=w.animals.get(pack.child,{})
			if child.is_empty() or not w.Rodents.dependent(child):
				Caves.consume_supply(w,a,pack);a.erase("cave_food");return 5
			if child.get("underground",{}).get("cave","")!=c.id:return 0
			var best:Array=[]
			for d in Caves.DIRS:
				var route:=Caves.actor_path(w,c,a,here,cell(child.underground.cell)+d)
				if not route.is_empty() and (best.is_empty() or route.size()<best.size()):best=route
			var travel:=cave_paid_move(s,w,a,best,minutes,9.0)
			if travel>=0 and w.Rodents.deliver(w,a,child,c):return travel+5
			return cave_partial(s,w,a,best,minutes,9.0) if travel<0 else maxi(0,travel)
		if pack.kind=="seed" and c.cache.size()<20:
			var route:=cave_route_to_room(w,c,a,"storage")
			var travel:=cave_paid_move(s,w,a,route,minutes)
			if travel>=0 and Caves.deposit(w,a):return travel+5
			return cave_partial(s,w,a,route,minutes) if travel<0 else maxi(0,travel)
		if a.hunger>=30:
			Caves.consume_supply(w,a,pack);a.erase("cave_food");return 5
		return 0
	if not a.has("material_carry"):return 0
	var pack:Dictionary=a.material_carry
	if pack.source==c.id and c.owner==a.uid and a.energy>=25 and a.hunger<35 and a.thirst<40:
		var best:Array=[]
		for k in c.tiles:
			if int(c.tiles[k].stability)>=85:continue
			var route:=Caves.actor_path(w,c,a,here,Caves.point(k))
			if not route.is_empty() and (best.is_empty() or route.size()<best.size()):best=route
		var travel:=cave_paid_move(s,w,a,best,minutes,26.0)
		if travel>=0 and w.Materials.use_support(w,a,c):return travel+5
		if travel>0:return travel
		if travel<0 and not best.is_empty():return cave_partial(s,w,a,best,minutes,26.0)
	if int(c.get("materials",{}).get(pack.kind,0))+int(pack.amount)>w.Materials.LIMIT:return 0
	var route:=cave_route_to_room(w,c,a,"storage")
	var travel:=cave_paid_move(s,w,a,route,minutes)
	if travel>=0 and w.Materials.deposit(w,a):return travel+5
	return cave_partial(s,w,a,route,minutes) if travel<0 else maxi(0,travel)

# Select one eligible construction owner, not one building AI per resident.
# Uses the original ordered burrow plan and paid excavation ledger.
static func cave_group_work(s:Dictionary,w:Ledger,g:Dictionary,budgets:Dictionary)->int:
	var c:Dictionary=w.caves.get(g.get("cave",""),{})
	if c.is_empty() or c.kind!="burrow" or not w.load_identity():return 0
	var uid:String=c.owner;var a:Dictionary=w.animals.get(uid,{})
	var minutes:int=budgets.get(uid,0)
	if a.is_empty() or not a.alive or a.is_egg or a.hp<=0 or a.get("underground",{}).get("cave","")!=c.id or minutes<5 or a.energy<40 or a.hunger>=30 or a.thirst>=35 or a.has("material_carry") or a.has("cave_food") or int(a.get("breed_attempt_until",0))==w.minute+360:return 0
	var target:=Vector2i(-1,-1)
	if not c.dig.is_empty():
		if c.dig.uid!=uid:return 0
		target=cell(c.dig.cell)
	else:
		for q in w.Rodents.BURROW_GOALS:
			if Caves.inside(c,q) and not c.tiles.has(Caves.key(q)):target=q;break
	if target.x<0:return 0
	var here:=cell(a.underground.cell);var best:Array=[]
	for d in Caves.DIRS:
		var route:=Caves.actor_path(w,c,a,here,target+d)
		if not route.is_empty() and (best.is_empty() or route.size()<best.size()):best=route
	var travel:=cave_paid_move(s,w,a,best,minutes,30.0)
	if travel<0:
		var progress:=cave_partial(s,w,a,best,minutes,30.0);budgets[uid]=maxi(0,minutes-progress);return progress
	var end:=w.minute;var spent:=travel;var prior:int=c.excavated
	for at in range(end-minutes+travel+5,end+1,5):
		if not c.dig.is_empty() and int(c.dig.last)>=at:continue
		w.minute=at
		if not Caves.excavate(w,a,c.id,target):break
		spent+=5
		if int(c.excavated)>prior:break
	w.minute=end;budgets[uid]=maxi(0,minutes-spent)
	if spent>travel:receipt(s,uid,"remote_cave_group_work",{"cave":c.id,"target":w.xy(target),"minutes":spent,"completed":int(c.excavated)>prior})
	return spent

# Remote nursery logistics belongs to the cave population. Static tunnel
# connectivity and width still constrain supply; individual temporary
# occupancy does not turn the remote simulation into a traffic solver.
# Work is paid by available caregivers, stock is committed once at completion,
# and no body is teleported or fictitious per-cell movement emitted.
static func cave_nursery_provision(s:Dictionary,w:Ledger,g:Dictionary,budgets:Dictionary)->int:
	var c:Dictionary=w.caves.get(g.get("cave",""),{})
	if c.is_empty():return 0
	var reserved:Dictionary={};var demands:Array=[]
	for uid in g.ids:
		var a:Dictionary=w.animals.get(uid,{})
		var pack:Dictionary=a.get("cave_food",{})
		if pack.has("child") and int(pack.expires)>w.minute:reserved[pack.child]=true
	for uid in g.ids:
		var child:Dictionary=w.animals.get(uid,{})
		if child.is_empty() or reserved.has(uid) or not w.Rodents.dependent(child) or child.hp<=0 or (child.hunger<32 and child.thirst<34):continue
		demands.append({"uid":uid,"pressure":maxf(float(child.hunger)-32.0,float(child.thirst)-34.0)})
	demands.sort_custom(func(x,y):return x.pressure>y.pressure if x.pressure!=y.pressure else x.uid<y.uid)
	if demands.is_empty():c.erase("cohort_care");return 0
	var pending:Dictionary=c.get("cohort_care",{})
	# A paid unfinished job keeps its original child until it is completed,
	# no longer needed, or its actual source/route is no longer available.
	if not pending.is_empty():
		var i:=demands.find_custom(func(d):return d.uid==pending.get("child",""))
		if i>=0:var first:Dictionary=demands.pop_at(i);demands.push_front(first)
		else:c.erase("cohort_care");pending={}
	var fed:=0
	for demand in demands:
		var child:Dictionary=w.animals[demand.uid];var caregivers:Array=[]
		var width:=INF
		for pid in child.parents:
			var a:Dictionary=w.animals.get(pid,{})
			if a.is_empty() or not a.alive or a.hp<=0 or a.is_egg or a.get("underground",{}).get("cave","")!=c.id or a.energy<30 or a.hunger>=65 or a.thirst>=70 or a.has("cave_food") or a.has("material_carry") or int(a.get("breed_attempt_until",0))==w.minute+360:continue
			if int(budgets.get(pid,0))<5:continue
			caregivers.append(a);width=minf(width,Caves.required_width(a))
		if caregivers.is_empty():continue
		var water:bool=child.thirst>=34 and child.thirst>child.hunger
		var kind:="water" if water else "seed";var source:Dictionary={};var path:Array=[];var pack_index:=-1
		if water and int(c.get("seep_stock",0))>0:
			source={"kind":"water","amount":mini(3,int(c.seep_stock))}
			path=Caves.path(c,cell(c.portals[0].inside),cell(child.underground.cell),width)
		elif not water:
			for i in range(c.cache.size()):
				if c.cache[i].kind=="seed" and int(c.cache[i].expires)>w.minute:pack_index=i;break
			if pack_index>=0:
				source=c.cache[pack_index]
				for k in c.tiles:
					if c.tiles[k].room!="storage":continue
					var candidate:=Caves.path(c,Caves.point(k),cell(child.underground.cell),width)
					if not candidate.is_empty() and (path.is_empty() or candidate.size()<path.size()):path=candidate
		if source.is_empty() or path.is_empty():continue
		var required:=maxi(10,ceili(float(path.size()-1)*2.0/5.0)*5+5)
		var anchor:String=Caves.key(cell(path[0]));var work:=0
		if pending.get("child","")==child.uid and pending.get("kind","")==kind and pending.get("source","")==anchor and int(pending.get("required",0))==required:work=int(pending.work)
		elif not pending.is_empty():c.erase("cohort_care");pending={}
		var paid:Dictionary={}
		for a in caregivers:
			var per:=0.08*Size.inertia(a,Profiles.get_profile(a))
			var available:=mini(int(budgets[a.uid]),floori(maxf(0.0,float(a.energy)-25.0)/maxf(0.001,per)))
			var amount:=mini(required-work,int(available/5)*5)
			if amount<=0:continue
			Size.pay_energy(a,float(a.energy)-float(amount)*per);budgets[a.uid]=int(budgets[a.uid])-amount
			work+=amount;paid[a.uid]=amount
			if work>=required:break
		if work<required:
			if work>0:
				c.cohort_care={"child":child.uid,"kind":kind,"source":anchor,"required":required,"work":work};pending=c.cohort_care
				receipt(s,child.uid,"remote_nursery_work",{"cave":c.id,"work":work,"required":required,"workers":paid})
				break
			continue
		if water:c.seep_stock-=int(source.amount)
		else:c.cache.remove_at(pack_index)
		Caves.consume_supply(w,child,source);child.rodent_feeds=int(child.get("rodent_feeds",0))+1
		c.erase("cohort_care");pending={};fed+=1
		receipt(s,child.uid,"remote_cave_nursery_feed",{"cave":c.id,"kind":kind,"amount":source.amount,"minutes":required,"workers":paid,"path_cells":path.size()})
		# Existing care and material work budget is shared across the whole
		# cave. More demand is resolved at the next actual deadline.
		break
	return fed

static func cave_supply(s:Dictionary,w:Ledger,a:Dictionary,minutes:int)->Dictionary:
	if minutes<5:return {"meals":0,"drinks":0}
	var c:Dictionary=w.caves[a.underground.cave];var here:=cell(a.underground.cell);var p:=Profiles.get_profile(a)
	var meals:=0;var drinks:=0
	if Profiles.aquatic_resident(a):
		if Caves.river_depth(c,here)<=0:Vitals.harm(w,a,5.0*float(minutes)/5.0)
		if a.alive and a.hp>0 and a.thirst>=35 and Caves.river_take(w,a,c):drinks+=1;minutes-=5
		if minutes>=5 and a.alive and a.hp>0 and Caves.RiverLife.eat(w,c,a):meals+=1;minutes-=5
		if minutes>=5 and a.alive and a.hp>0 and (a.hunger>=55 or Caves.river_depth(c,here)<=0):
			for row in Caves.RiverLife.exit_rows(w,c,a):
				var e:Dictionary=c.portals[row.index];var dest:=cell(e.surface)
				var probe:=a.duplicate(true);probe.erase("underground");probe.cell=e.surface.duplicate()
				if not stage_site(w,probe,dest,true):continue
				var paid:=cave_paid_move(s,w,a,row.route,minutes)
				if paid<0:cave_partial(s,w,a,row.route,minutes);break
				a.cell=e.surface.duplicate();a.erase("underground");a.activity="swim"
				w.event("cave_exited",a.uid,{"cave":c.id,"portal":row.index,"aquatic":true,"remote_cohort":true});break
		return {"meals":meals,"drinks":drinks}
	# Existing connected tunnel and width restrictions. Only consume from an
	# actual reachable deposit, and pay the estimated approach energy.
	if minutes>=5 and a.thirst>=35 and int(c.get("river",{}).get("stock",0))>0 and Caves.river_bank(c,a):
		if Caves.river_take(w,a,c):drinks+=1;minutes-=5
	if minutes>=5 and drinks==0 and a.thirst>=35 and int(c.get("seep_stock",0))>0:
		var at:=cell(c.portals[0].inside);var path:=Caves.actor_path(w,c,a,here,at) if here!=at else [w.xy(here)]
		var paid:=cave_paid_move(s,w,a,path,minutes)
		if paid>=0:
			var n:=Caves.seep_take(w,a,c)
			if n>0:
				drinks+=1;minutes-=paid+5
				receipt(s,a.uid,"remote_cave_drink",{"cave":c.id,"amount":n,"path_cells":path.size()})
		elif not path.is_empty():minutes-=cave_partial(s,w,a,path,minutes)
		here=cell(a.underground.cell)
	if minutes>=5 and drinks==0 and a.thirst>=35 and int(c.get("river",{}).get("stock",0))>0:
		var choices:Array=c.river.banks.duplicate()
		choices.sort_custom(func(x,y):return Caves.point(x).distance_squared_to(here)<Caves.point(y).distance_squared_to(here))
		if Caves.river_bank(c,a):
			if Caves.river_take(w,a,c):drinks+=1;minutes-=5
		else:
			for k in choices.slice(0,6):
				var route:=Caves.actor_path(w,c,a,here,Caves.point(k))
				if route.is_empty():continue
				var paid:=cave_paid_move(s,w,a,route,minutes,8.0)
				if paid>=0:
					if Caves.river_take(w,a,c):drinks+=1;minutes-=paid+5
				else:minutes-=cave_partial(s,w,a,route,minutes,8.0)
				break
		here=cell(a.underground.cell)
	if minutes>=5 and a.hunger>=30 and p.diet=="mineral":
		for b in Caves.cave_records(w,c.id):
			if b.get("underground",{}).get("cave","")!=c.id or Meat.material_stock(b)<=0 or b.body_remains.kind not in ["metal","stone"]:continue
			if w.distance(here,cell(b.underground.cell))>1:continue
			var mineral:="iron_ore" if b.body_remains.kind=="metal" else "basalt"
			var n:=mini(Meat.material_stock(b),Size.food_meal(a,float(Special.MINERALS[mineral].nutrition),p))
			if Meat.material_debit(w,a,b,n):Size.pay_energy(a,maxf(0.0,float(a.energy)-1.5));return {"meals":1,"drinks":drinks}
		var choices:Array=[]
		for k in c.tiles:
			if int(c.tiles[k].get("mineral",0))<=0:continue
			var q:=Caves.point(k);var d:=w.distance(here,q)
			if d<=minutes/2:choices.append({"id":k,"distance":d})
		for row in Coarse.nearest(choices,6):
			var q:=Caves.point(row.id);var path:=Caves.actor_path(w,c,a,here,q) if here!=q else [w.xy(here)]
			var paid:=cave_paid_move(s,w,a,path,minutes)
			if paid<0:continue
			minutes-=paid+5
			if Special.mineral_cave_debit(w,a,c,row.id)>0:meals+=1;break
		if meals==0 and c.kind=="mountain" and Caves.can_dig(a) and a.thirst<48 and a.energy>=18:
			if cave_mine(s,w,a,c,minutes):meals+=1
	if minutes>=5 and a.hunger>=30 and p.diet=="seed":
		var route:=cave_route_to_room(w,c,a,"storage") if c.cache.any(func(pack):return pack.kind=="seed" and int(pack.expires)>w.minute) else []
		if not route.is_empty():
			var paid:=cave_paid_move(s,w,a,route,minutes)
			if paid>=0:
				if Caves.eat_cache(w,a):meals+=1;minutes-=paid+5
			else:minutes-=cave_partial(s,w,a,route,minutes)
	c.last_used=w.minute
	if minutes>=5 and meals==0 and not a.has("cave_food") and not a.has("material_carry") and Caves.needs_exit(w,a) and (p.diet!="mineral" or a.thirst>=48):
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i];var dest:=cell(e.surface)
			if e.get("aquatic",false) or not e.open or float(e.width)<Caves.required_width(a):continue
			var path:=Caves.actor_path(w,c,a,cell(a.underground.cell),cell(e.inside))
			if path.is_empty():continue
			var probe:=a.duplicate(true);probe.erase("underground");probe.cell=e.surface.duplicate()
			if not stage_site(w,probe,dest,true):continue
			if cave_paid_move(s,w,a,path,minutes)<0:
				cave_partial(s,w,a,path,minutes);break
			a.cell=e.surface.duplicate();a.erase("underground");a.activity="rest";e.scent_at=w.minute
			if Profiles.digs(a):a.burrow_retry=w.minute+30
			w.event("cave_exited",a.uid,{"cave":c.id,"portal":i,"cell":a.cell,"remote_cohort":true});break
	return {"meals":meals,"drinks":drinks}

static func cave_mine(s:Dictionary,w:Ledger,a:Dictionary,c:Dictionary,minutes:int)->bool:
	var here:=cell(a.underground.cell);var choices:Array=[]
	# A bounded, nearest wall search. A pre-existing excavation job keeps
	# its owner and target; no new mineral stock without actual paid work.
	if not c.dig.is_empty() and c.dig.uid!=a.uid:return false
	for k in c.tiles:
		var stand:=Caves.point(k);var dist:=w.distance(here,stand)
		if dist>8 or not Caves.floor_clear(c,a,Vector2(stand)*32):continue
		if not c.dig.is_empty():
			var target:=cell(c.dig.cell)
			if Caves.wall_contact(c,a,stand,target):choices.append({"id":k,"distance":dist,"stand":stand,"target":target})
		else:
			for d in Caves.DIRS:
				for n in range(1,5):
					var target:Vector2i=stand+d*n
					if not Caves.tile(c,target).is_empty():continue
					if Caves.wall_contact(c,a,stand,target):choices.append({"id":k+":"+Caves.key(target),"distance":dist,"stand":stand,"target":target})
					break
	for row in Coarse.nearest(choices,8):
		var route:=Caves.actor_path(w,c,a,here,row.stand) if here!=row.stand else [w.xy(here)]
		if route.is_empty():continue
		var travel:=cave_paid_move(s,w,a,route,minutes,12.0)
		if travel<0:continue
		var end:=w.minute;var old_generated:int=c.mineral_generated
		for at in range(end-minutes+travel+5,end+1,5):
			if not c.dig.is_empty() and int(c.dig.last)>=at:continue
			w.minute=at
			if not Caves.excavate(w,a,c.id,row.target):break
			if int(c.mineral_generated)>old_generated:break
		w.minute=end
		if int(c.mineral_generated)>old_generated:
			return Special.mineral_cave_debit(w,a,c,Caves.key(row.target))>0
		return false
	return false

static func advance(s:Dictionary,goal:int,id:String="7,5")->Dictionary:
	var base:=clock(s)
	if goal<=base or int(s.rt_subtick)!=0:return {"ok":false,"reason":"clock"}
	var why:=boundary(s)
	if why!="":return {"ok":false,"reason":why}
	# Preserve daily structural events in the native owner until a valid
	# snapshot placement policy is available; ordinary hours are independent.
	var ticks:=mini(STEP_LIMIT,int((goal-base)/480))
	if ticks<=0:return {"ok":false,"reason":"hourly_or_partial"}
	var out:=s.duplicate(true);var idx:=index(out);var minutes:=ticks*5
	# All ordinary cohort physiology uses one elapsed interval. Actual
	# critical, hatch, evolution or reproduction events hand back ownership.
	for g in idx.groups.values():
		var profile:Dictionary=Profiles.declaration(g.species);var rate:=Coarse.rates(g.species,0.55)
		for uid in g.ids:
			var a:Dictionary=out.animals[uid]
			if a.is_egg:continue
			if Profiles.stage(a,"pupa"):continue
			# Critical deprivation is settled below with the native vitality
			# formula at the actual five-minute boundaries. Only a real KO
			# hands off the transaction to the full owner.
			# Special nutrition is resolved against finite sources below.
	var old_minute:int=out.minute
	out.minute=int(out.minute)+minutes;out.rt_subtick=0;out.rt_segments={}
	growth(out,ticks,id)
	for at in range((int(old_minute/60)+1)*60,int(out.minute)+1,60):
		if not hourly(out,id,at):return {"ok":false,"reason":"structure_due"}
	idx=index(out)
	var ledger:=Ledger.new(out,id)
	Entity.Buildings.advance_jobs(ledger)
	# Reuse the sparse, finite weather/energy owner at actual due times.
	for at in range(old_minute+5,int(out.minute)+1,5):
		ledger.minute=at;Entity.thaw(ledger);ledger.AmbientTransport.advance(ledger);ledger.AmbientTransport.storm(ledger)
	ledger.minute=out.minute
	if ledger.ambient_energy.is_empty():out.erase("ambient_energy");out.erase("ambient_minute")
	else:out.ambient_energy=ledger.ambient_energy;out.ambient_minute=ledger.ambient_minute
	var meals:=0;var drinks:=0;var actors:=0;var budgets:Dictionary={}
	for g in idx.groups.values():
		var rate:=Coarse.rates(g.species,0.55)
		var river_links:=Caves.RiverLife.group_links(ledger,g.basin) if g.cave=="" and g.basin!="" else []
		for uid in g.ids:
			var a:Dictionary=out.animals[uid];actors+=1
			if a.has("region_journey"):Migration.expire(ledger,a)
			a.age=int(a.age)+minutes;a.stage_age=int(a.stage_age)+minutes
			if a.is_egg:
				if not ledger.load_identity():return {"ok":false,"reason":"catalog"}
				a.egg_steps=ledger.individual.remaining_egg_steps(a);hatch(ledger,a);continue
			if Profiles.stage(a,"pupa"):
				pupa_tick(ledger,a,ticks)
				if ledger.unsupported_death!="":return {"ok":false,"reason":"complex_death","uid":uid}
				if a.alive:Needs.normalize(a)
				continue
			Stamina.advance_clock(a,ticks*480)
			var old_hunger:float=a.hunger;var old_thirst:float=a.thirst
			var individual_rate:=Coarse.actor_rates(a,rate)
			a.hunger=minf(100.0,float(a.hunger)+float(individual_rate.hunger)*ticks)
			a.thirst=minf(100.0,float(a.thirst)+float(individual_rate.thirst)*ticks)
			if a.hp<=0 or a.hunger>=95 or a.thirst>=95 or (Profiles.stage(a,"adult") and int(a[Profiles.get_profile(a).get("age_field","age")])>Profiles.adult_lifespan_minutes(a)*0.85):
				if not ledger.load_identity():return {"ok":false,"reason":"catalog"}
				var injured:=settle_vitality(ledger,a,individual_rate,ticks,old_minute,old_hunger,old_thirst)
				if ledger.unsupported_death!="":return {"ok":false,"reason":"complex_death","uid":uid,"species":a.species_id}
				if not a.alive:continue
				if injured>0:receipt(out,uid,"remote_deprivation_damage",{"ticks":injured,"hunger":a.hunger,"thirst":a.thirst,"hp":a.hp})
				if a.hp<=0:Needs.normalize(a);continue
			a.energy=clampf(float(a.energy)-float(rate.energy)*0.20*ticks,0.0,100.0)
			var sleep:bool=Climate.sleep_due(ledger,a)
			a.activity="sleep" if sleep else "rest"
			a.sleep_pressure=clampf(float(a.sleep_pressure)+(-1.6 if sleep else 0.088)*ticks,0.0,100.0)
			a.cleanliness=maxf(0.0,float(a.cleanliness)-0.033*ticks)
			a.stress=maxf(0.0,float(a.stress)-0.25*ticks)
			Vitals.restore_energy(a,(1.5 if sleep else 0.45)*ticks,sleep)
			var thermal_damage:=Climate.coarse_thermal(ledger,a,ticks)
			if thermal_damage>0.0:Vitals.harm(ledger,a,thermal_damage)
			if a.hp<=0:Needs.normalize(a);continue
			var remaining:=minutes
			if not ledger.ambient_energy.is_empty() and a.attached=="" and not a.has("underground") and a.custody=="wild" and Profiles.mobile(a) and not Birds.dependent(a) and not ledger.Rodents.dependent(a):
				var hot:=cell(a.cell)
				if ledger.AmbientTransport.amount(ledger,hot,"heat")>=ledger.AmbientTransport.IGNITION_HEAT:
					ledger.Defense.remember_hazard(ledger,a,hot,"fire")
					if risk_retreat(out,ledger,a,hot,remaining,"fire"):
						remaining=maxi(0,remaining-ledger.last_supply_minutes)
			if Climate.rest_window(ledger,a) and not a.has("region_journey") and not a.has("bird_carry") and not a.has("underground") and (not Profiles.bird(a) or a.attached==""):
				Needs.normalize(a);budgets[uid]=0;continue
			if g.species=="HUMAN" and ledger.load_identity():
				remaining-=human_survival_work(out,ledger,a,remaining)
				if remaining<5:Needs.normalize(a);budgets[uid]=0;continue
			if a.attached!="" and Birds.dependent(a):Needs.normalize(a);budgets[uid]=0;continue
			if a.hunger<70 and a.thirst<75 and Profiles.larva_ready(a) and pupate(ledger,a,minutes):Needs.normalize(a);continue
			if a.attached!="":
				if Profiles.bird(a) and a.hunger<30 and a.thirst<40:Needs.normalize(a);budgets[uid]=minutes;continue
				var descent:=branch_depart(ledger,a,remaining)
				if descent<=0:Needs.normalize(a);budgets[uid]=0;continue
				remaining-=descent
			if a.has("underground"):
				if (a.has("material_carry") or a.has("cave_food")) and cave_transaction(out,ledger,a,minutes)>0:Needs.normalize(a);budgets[uid]=0;continue
				if ledger.Rodents.dependent(a):Needs.normalize(a);budgets[uid]=0;continue
				var paid:=cave_supply(out,ledger,a,minutes);meals+=int(paid.meals);drinks+=int(paid.drinks);budgets[uid]=minutes if int(paid.meals)+int(paid.drinks)==0 and not a.has("region_journey") and a.hunger<30 and a.thirst<40 else 0;Needs.normalize(a);continue
			if Profiles.get_profile(a).get("diet","")=="root_light":
				if root_intake(out,ledger,a,remaining):meals+=1;remaining-=ledger.last_supply_minutes
				if not Profiles.mobile(a):budgets[uid]=0;Needs.normalize(a);continue
			if Profiles.aquatic_resident(a) and Caves.RiverLife.coarse_enter(ledger,a,remaining,river_links,func(actor,goal):return stage_site(ledger,actor,goal,true)):budgets[uid]=0;continue
			# Both demands compete for the same elapsed interval. Try intake,
			# then a paid local contact, then a bounded approach, in urgency
			# order. A failed preferred action leaves budget for the other.
			for demand in FoodSearch.supply_order(ledger,a):
				if remaining<4:break
				if demand=="water":
					var work:=water_work(out,ledger,a,idx,remaining,a.thirst>=75 and (not a.has("region_journey") or not Migration.ready(ledger,a)))
					drinks+=int(work.drinks);remaining-=int(work.minutes)
					if work.route and a.has("region_journey"):
						ledger.event("regional_migration_reconsidered",a.uid,{"to":a.region_journey.to,"supply":"freshwater_route"});a.erase("region_journey")
					continue
				else:
					if a.hunger>=30 and special_supply(out,ledger,a,remaining):meals+=1;remaining-=ledger.last_supply_minutes
					var food_group:Dictionary=g.duplicate(false);food_group.pool=key(sector(cell(a.cell)))+":"+str(g.basin)
					if a.hunger>=30 and remaining>=5 and eat(out,a,food_group,idx,ledger,"",true):meals+=1;remaining-=5
					while a.hunger>=45 and remaining>=5:
						if not eat(out,a,food_group,idx,ledger,"",true):break
						meals+=1;remaining-=5
					for attempt in range(3):
						if remaining<5 or a.hunger<45 or not forage_neighbor(out,ledger,a,idx,remaining):break
						meals+=1;remaining-=ledger.last_supply_minutes
				var urgent:bool=a.thirst>=75 if demand=="water" else a.hunger>=75
				if urgent and (not a.has("region_journey") or not Migration.ready(ledger,a)) and seek_supply(out,ledger,a,idx,remaining,demand):
					remaining=maxi(0,remaining-ledger.last_supply_minutes)
					if ledger.last_supply_water and a.has("region_journey"):
						ledger.event("regional_migration_reconsidered",a.uid,{"to":a.region_journey.to,"supply":"freshwater_route"});a.erase("region_journey")
			budgets[uid]=remaining
			if ledger.load_identity():Waste.deposit(ledger,a)
			Needs.normalize(a)
	Meat.decay(ledger)
	for g in idx.groups.values():
		for uid in g.ids:
			var a:Dictionary=out.animals[uid]
			if not a.alive or a.hp<=0 or a.is_egg or Profiles.stage(a,"pupa") or a.attached!="":continue
			var available:int=budgets.get(uid,0);var retry:int=a.get("bird_hunt_retry",0)
			if available>=15 and hunt(out,ledger,a,g,idx):meals+=1
			if int(a.get("bird_hunt_retry",0))!=retry:available-=15
			var water_route:=false
			if (not a.has("region_journey") or (a.thirst>=75 and not Migration.ready(ledger,a))) and seek_supply(out,ledger,a,idx,available):
				available=maxi(0,available-ledger.last_supply_minutes);water_route=ledger.last_supply_water
				if water_route and a.has("region_journey"):
					ledger.event("regional_migration_reconsidered",a.uid,{"to":a.region_journey.to,"supply":"freshwater_route"});a.erase("region_journey")
			if not water_route:available=maxi(0,available-stage_yield(out,ledger,a,available))
			if not water_route and departure_due(ledger,a):
				if migrate(out,ledger,a,available):available=0
			budgets[uid]=available
			if a.hunger>=60 or a.thirst>=65:
				receipt(out,uid,"remote_unmet_need",{"hunger":a.hunger,"thirst":a.thirst,"cell":a.cell})
			evolve_adult(ledger,a)
			Needs.normalize(a)
	retry_stages(ledger)
	meals+=bird_provision(out,ledger,budgets)
	var cave_nurseries:Dictionary={}
	for g in idx.groups.values():
		if g.cave=="":continue
		if not cave_nurseries.has(g.cave):cave_nurseries[g.cave]={"ids":[],"cave":g.cave}
		cave_nurseries[g.cave].ids.append_array(g.ids)
	for nursery in cave_nurseries.values():
		meals+=cave_nursery_provision(out,ledger,nursery,budgets)
		cave_group_work(out,ledger,nursery,budgets)
	var births:=breed(out,ledger,id,index(out),minutes,budgets)+breed_special(out,ledger,id,index(out),budgets,minutes)
	if int(old_minute/60)!=int(out.minute/60):
		Tribes.cohort_tick(ledger,budgets);out.next_tribe=ledger.next_tribe
		strategic_work(out,ledger,budgets)
	ledger.set_meta("work_interval",{"minutes":minutes,"used":{}})
	human_settlement_work(out,ledger,budgets)
	ledger.remove_meta("work_interval")
	if ledger.ambient_energy.is_empty():out.erase("ambient_energy");out.erase("ambient_minute")
	else:out.ambient_energy=ledger.ambient_energy;out.ambient_minute=ledger.ambient_minute
	out.rng_state=str(ledger.rng.state)
	return {"ok":true,"snapshot":out,"clock":clock(out),"groups":idx.groups.size(),"actors":actors,"minutes":minutes,"meals":meals,"drinks":drinks,"births":births}
