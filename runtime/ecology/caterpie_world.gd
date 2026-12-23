extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const RegionalMigration=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const RegionalGeneration=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
const RegionalHistory=preload("res://runtime/ecology/ecology_regional_history.gd")
const RemoteCohorts=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
const CohortKernel=preload("res://runtime/ecology/ecology_cohort_kernel.gd")
const LiveArchive=preload("res://runtime/ecology/ecology_live_archive.gd")
const CohortClock=preload("res://runtime/ecology/ecology_cohort_clock.gd")
const HabitatOwner=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var habitat_records:Dictionary={}
var habitat_groups:Dictionary={}
var habitat_member_keys:Dictionary={}
var habitat_pending_wake:Dictionary={}
var habitat_phase:Dictionary={}
const TaskCalendar=preload("res://runtime/ecology/ecology_task_calendar.gd")
var task_calendar=TaskCalendar.new()
# Derived admission set for real hourly governance / quiet courtship events.
var habitat_hourly_groups:Dictionary={}
# Immutable habitat/sector descriptors, keyed by the authoritative group ID.
# Births, stock and individual records still belong to their original owners.
var habitat_group_rows:Dictionary={}
var habitat_deadline_visits:=0
var habitat_dispatch_enabled:=true
var habitat_dispatch_skips:=0
var habitat_dispatch_scans:=0
var habitat_focus_token:Array=[]
var habitat_admissions:=0
var habitat_wakes:=0
var habitat_group_events:=0
var habitat_record_updates:=0
var habitat_meals:=0
var habitat_drinks:=0
var habitat_births:=0
func total_population()->int:return animals.size()+habitat_records.size()
var cohort_clock_groups:Dictionary={}
var cohort_clock_through:=-1
var cohort_clock_members:Dictionary={}
var cohort_clock_focus:Array=[]
var cohort_clock_group_ticks:=0
var cohort_clock_skipped:=0
var cohort_clock_materialized:=0
func wake_cohort_actor(uid:String)->bool:
	if habitat_member_keys.has(uid):HabitatOwner.wake_group(self,habitat_member_keys[uid]);return true
	if animals.has(uid):animals[uid].get("rt_walk",{}).erase("cohort_departure")
	task_calendar.cancel("cohort_travel",uid)
	return CohortClock.wake(self,uid)
# Active and detached regions share the same policy. Only the real camera
# focus and explicit reference-test options differ.
func configure_cohort_policy(focus:Vector2i,radius:int,cave:String,habitat:bool=true,travel:bool=true)->void:
	set_meta("lod_motion_stride",6)
	set_meta("lod_motion_focus",focus)
	set_meta("lod_motion_radius",radius)
	set_meta("lod_cave_focus",cave)
	for key in ["local_cohort_policy","remote_cohort_enabled","lod_event_queue","mixed_motion_deadlines","persistent_motion_deadlines","local_rare_motion","cohort_scoped_admission","cohort_supply_routes","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled","sparse_local_route_mask"]:
		set_meta(key,true)
	set_meta("habitat_owner_enabled",habitat)
	set_meta("cohort_travel_enabled",travel)
	set_meta("live_archive_enabled",not habitat)
	set_meta("cohort_clock_enabled",not habitat)
	cohort_focus_changed()
func cohort_focus_changed()->void:
	if cohort_clock_groups.is_empty():cohort_clock_focus.clear()
	else:CohortClock.focus(self)
	if not biology_pending():HabitatOwner.focus(self)
var live_archive_state:Dictionary={}
var live_archive_records:=0
var live_archive_groups:=0
var live_archive_wakes:=0
func archived_actor(uid:String)->bool:
	return cohort_clock_members.has(uid) or live_archive_state.get("members",{}).has(uid) and animals.has(uid) and RemoteCohorts.local_far(self,animals[uid]) and not RemoteCohorts._has_unresolved_action(animals[uid])
var remote_cohort_state:Dictionary={}
var remote_cohort_actor_ticks:=0
var remote_cohort_edges:=0
var remote_cohort_meals:=0
var remote_cohort_encounters:=0
var remote_cohort_kills:=0
var remote_cohort_pairings:=0
var remote_group_basal_ticks:=0
var remote_group_rest_ticks:=0
const PopulationLimit=preload("res://runtime/ecology/ecology_population_limit.gd")
const SPATIAL_WATER_READY=true
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Meat=preload("res://runtime/ecology/ecology_meat.gd")
const Social = preload("res://runtime/ecology/caterpie_social.gd")
const Identity = preload("res://runtime/ecology/ecology_individual.gd")
const Needs = preload("res://runtime/ecology/ecology_needs.gd")
const Relations = preload("res://runtime/ecology/ecology_relationships.gd")
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
var trainers:Dictionary={}
const Profiles = preload("res://runtime/ecology/ecology_profiles.gd")
const KantoTrialMap = preload("res://runtime/ecology/ecology_kanto_trial_map.gd")
const KantoRules = preload("res://runtime/ecology/ecology_kanto_rules.gd")
const Leisure = preload("res://runtime/ecology/ecology_leisure.gd")
const Waste=preload("res://runtime/ecology/ecology_waste.gd")
const SpecialFood=preload("res://runtime/ecology/ecology_special_food.gd")
const FoodSearch=preload("res://runtime/ecology/ecology_food_search.gd")
const Courtship = preload("res://runtime/ecology/ecology_courtship.gd")
const Habitat = preload("res://runtime/ecology/ecology_environment.gd")
const Entities = preload("res://runtime/ecology/ecology_entities.gd")
const Materials = preload("res://runtime/ecology/ecology_material_transport.gd")
const SkillWork = preload("res://runtime/ecology/ecology_skill_work.gd")
var environment_enabled:=false
var soil:Dictionary={}
# Soil cells are created through Entities.soil_at. Existing cells never
# leave the live soil table; restoring a save changes its identity.
var presentation_soil_additions:Array=[]
var presentation_snow_owner:Dictionary={}
var presentation_snow_ready:=false
var presentation_snow_cells:Dictionary={}
func presentation_snow_changed(k:String,row:Dictionary)->void:
	if not presentation_snow_ready or not is_same(presentation_snow_owner,soil):return
	if int(row.get("snowpack",0))>0:presentation_snow_cells[k]=true
	else:presentation_snow_cells.erase(k)
func presentation_snow_keys()->Array:
	if not presentation_snow_ready or not is_same(presentation_snow_owner,soil):
		presentation_snow_cells.clear()
		for k in soil:
			if int(soil[k].get("snowpack",0))>0:presentation_snow_cells[k]=true
		presentation_snow_owner=soil;presentation_snow_ready=true
	return presentation_snow_cells.keys()

func presentation_soil_added(p:Vector2i,k:String)->void:
	if expanded_formal_kanto:presentation_soil_additions.append([p,k])

const AmbientTransport=preload("res://runtime/ecology/ecology_ambient_transport.gd")
var ambient_energy:Dictionary={}
var ambient_minute:=-1
const Nests = preload("res://runtime/ecology/ecology_nests.gd")
const Combat = preload("res://runtime/ecology/ecology_combat.gd")
const Realtime=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Flight = preload("res://runtime/ecology/ecology_flight_space.gd")
const Injury = preload("res://runtime/ecology/ecology_injury.gd")
const SpatialMotion = preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Tribes = preload("res://runtime/ecology/ecology_tribes.gd")
const Defense = preload("res://runtime/ecology/ecology_defense.gd")
const Experience = preload("res://runtime/ecology/ecology_experience.gd")
const Caves = preload("res://runtime/ecology/ecology_caves.gd")
const Rodents = preload("res://runtime/ecology/ecology_rodents.gd")
var caves_enabled:=false
var rodent_family_enabled:=false
var caves:Dictionary={}
var next_cave:=1
var cave_player:Dictionary={} # transient physical player reservation; main save owns location
## Candidate enabled only by isolated acceptance until soak gates close.
var spatial_motion_enabled:=false
var size_variation_enabled:=false
var realtime_combat_enabled:=false
var continuous_ground_enabled:=false
var continuous_space_enabled:=false
var rt_subtick:=0
var rt_fraction:=0.0
const CONTINUOUS_CLOCK_STEPS:=480 # isolated candidate: 8 real seconds per 5 ecological minutes
var space_segments:Dictionary={}
var motion_grid:Dictionary={}
var motion_grid_enabled:=true
## Do not release the experimental air-lane scheduler: the two-seed soak
## exposed a natural hide-and-seek regression and high contention remained.
## The isolated Flight QA calls its reservation routine explicitly.
const EXPERIMENTAL_FLIGHT_SPACE:=false
var duels:Dictionary={}
# Pending real engagement requests; canonical snapshot, no second combat ledger.
var field_requests:Array=[]
# Runtime-only GAS runners; serialized native paid fields reconstruct them.
var field_runners:Dictionary={}
var coherent_queue:Array=[]
var coherent_members:Dictionary={}
const WorldFields=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
var world_fields:Dictionary={}
# Explicit player debug intent is session-only, not a genetic trait.
const Rampage=preload("res://runtime/ecology/ecology_rampage.gd")
var rampage_ids:Dictionary={}
var world_field_permit:Dictionary={}
var next_duel:=1
var activities:Dictionary={}
var next_activity:=1
var tribes:Dictionary={}
var next_tribe:=1
var individual := Identity.new()
## One persistent ecology registry. Coordinates are global cells within this trial patch.
## Five-minute tick, bounded resource stocks, explicit route traversal and same-UID evolution.
const WIDTH := 64
const HEIGHT := 48
const KANTO_WIDTH := 192
const KANTO_HEIGHT := 144
const FORMAL_KANTO_WIDTH:=384
const FORMAL_KANTO_HEIGHT:=288
var expanded_formal_kanto:=false
var home_ranges:Dictionary={}
const HomeRanges=preload("res://runtime/ecology/ecology_home_ranges.gd")
const Competition=preload("res://runtime/ecology/ecology_competition.gd")
var kanto_test_profile := false
var geometry_shape_cache:Dictionary={}
# Runtime policy of the official scene; legacy saves retain their identities.
var formal_predation_enabled:=false
var kanto_catalog:Dictionary={}
var map_width := WIDTH
var map_height := HEIGHT
func configure_kanto_test_profile(expanded:bool=false) -> void:
	if initialized: return
	kanto_test_profile=true
	expanded_formal_kanto=expanded
	map_width=FORMAL_KANTO_WIDTH if expanded else KANTO_WIDTH
	map_height=FORMAL_KANTO_HEIGHT if expanded else KANTO_HEIGHT
const WEST_ID := 290001
const EAST_ID := 290002
const SEAM_X := 32
const DIRS: Array[Vector2i] = [Vector2i(0,1),Vector2i(-1,0),Vector2i(1,0),Vector2i(0,-1)]
const Birds=preload("res://runtime/ecology/ecology_birds.gd")
var bird_family_enabled:=false
const SPECIES = Profiles.FAMILY
const HumanNPC=preload("res://runtime/ecology/ecology_human_npc.gd")
const Reproduction=preload("res://runtime/ecology/ecology_reproduction.gd")
const RULES := {"leaf_meal":10,"larval_leaf_requirement":180,"pupal_minutes":1440,"egg_minutes":1440,"nectar_meal":4}
var minute := 0
var next_uid := 1
var resources: Dictionary = {}
var animals: Dictionary = {}
var duel_members:Dictionary={}
var duel_members_valid:=false
var regional_history:Dictionary={}
var population_retired:Dictionary={}
var water_cells: Dictionary = {}
var events: Array = []
signal ecology_receipt(entry:Dictionary)
var totals: Dictionary = {"leaf_eaten":0,"nectar_eaten":0,"water_drunk":0,"leaf_growth":0,"nectar_growth":0,"pollinations":0,"births":0,"hatches":0,"evolutions":0,"deaths":0,"steps":0,"play_minutes":0,"play_sessions":0,"solo_minutes":0,"watch_minutes":0,"leisure_modes":{}}
var initialized := false
var rng := RandomNumberGenerator.new()
var cell_index: Dictionary = {}
var crown_cell_index:Dictionary={}
var solid_region_cache:Dictionary={}
var native_ground_static_cache:Dictionary={}
var native_ground_phase_cache:Dictionary={}
var native_ground_static_epoch:=0
# Physical navigation may rebuild without changing a single render donor.
# Publish only actual identity/kind/position changes. All state here is
# transient and derived, never part of a saved ecological ledger.
var presentation_topology_revision:=0
var presentation_topology:Dictionary={}
var presentation_topology_events:Array=[]
const PRESENTATION_EVENT_LIMIT:=256
# Terrain edits are spatial geometry receipts, not a global static-art epoch.
# Stamp changed support once and its eight adjoining profile owners once;
# each renderer reads one integer per donor instead of invalidating a city.
var presentation_height_revision:=0
var presentation_height_events:Array=[]
var presentation_height_support:Dictionary={}
var presentation_height_profiles:Dictionary={}
func presentation_height_at(p:Vector2i,profile:bool=false)->int:
	return int((presentation_height_profiles if profile else presentation_height_support).get(p,0))
func presentation_height_changes_since(revision:int)->Variant:
	if revision==presentation_height_revision:return {}
	if revision<0 or revision>presentation_height_revision or presentation_height_events.is_empty() or revision<int(presentation_height_events[0][0])-1:return null
	var changed:Dictionary={}
	for receipt in presentation_height_events:
		if int(receipt[0])>revision:changed.merge(receipt[1],true)
	return changed
func presentation_commit_height(changed:Dictionary)->void:
	if changed.is_empty():return
	presentation_height_revision+=1
	var accepted:Dictionary={}
	for p in changed:
		if not p is Vector2i or not inside(p):continue
		accepted[p]=true
		presentation_height_support[p]=presentation_height_revision
		for dy in range(-1,2):
			for dx in range(-1,2):
				var q:Vector2i=p+Vector2i(dx,dy)
				if inside(q):presentation_height_profiles[q]=presentation_height_revision
	if accepted.is_empty():presentation_height_revision-=1;return
	presentation_height_events.append([presentation_height_revision,accepted])
	if presentation_height_events.size()>PRESENTATION_EVENT_LIMIT:presentation_height_events.pop_front()
func presentation_record(r:Dictionary,changed:Dictionary)->void:
	var id:String=r.id
	var prior:Array=presentation_topology.get(id,[])
	var at:=pos(r.cell)
	if prior.size()!=3 or not is_same(prior[0],r) or prior[1]!=r.kind or prior[2]!=at:
		presentation_topology[id]=[r,r.kind,at];changed[id]=true
func presentation_commit(changed:Dictionary)->void:
	if changed.is_empty():return
	presentation_topology_revision+=1
	presentation_topology_events.append([presentation_topology_revision,changed])
	if presentation_topology_events.size()>PRESENTATION_EVENT_LIMIT:presentation_topology_events.pop_front()
func presentation_changes_since(revision:int)->Variant:
	if revision==presentation_topology_revision:return {}
	if revision<0 or presentation_topology_events.is_empty() or revision<int(presentation_topology_events[0][0])-1 or revision>presentation_topology_revision:return null
	var out:Dictionary={}
	for row in presentation_topology_events:
		if int(row[0])>revision:out.merge(row[1],true)
	return out
func note_structure_visual_change(id:String)->void:
	if resources.get(id,{}).get("kind","")=="structure":presentation_commit({id:true})
func note_structure_event(kind:String,details:Dictionary)->void:
	if kind in ["building_gnawed","building_trap_triggered","player_building_damaged","human_building_damaged","building_target_practice"] or (kind in ["player_building_action","human_building_action"] and details.get("action","")=="repair"):
		note_structure_visual_change(str(details.get("id","")))
	elif kind=="skill_target_contact":note_structure_visual_change(str(details.get("target","")))

var biological_solid_mask_cache:Dictionary={}
var biological_admission_rows:Dictionary={}
var biological_admission_allowed:=false
var crown_index_enabled:=true
var resource_kind_index: Dictionary = {} # transient search index for large trial
var facility_calendar:Array=[[],[],[]]
var facility_membership:Dictionary={}
var facility_pending:Dictionary={}
# Derived region lists, path cursors and live body grid. The save still has
# exactly one authoritative world. All these structures can be rebuilt.
const SEARCH_SECTION:=16
var resource_sections:Dictionary={}
var resource_topology_cells:Dictionary={}
var exact_topology_query_enabled:=true
var exact_landing_context_enabled:=true
var exact_combat_clock_queue_enabled:=true
var exact_fat_proxy_enabled:=true
var fat_proxy_hits:=0
var fat_proxy_reinserts:=0
var topology_query_visits:=0
var bank_sections:Dictionary={}
var growth_buckets:Array=[]
var staggered_ticklist_enabled:=true
var growth_visits:=0
var clock_queue_visits:=0
var motor_queue_reuses:=0
var journey_paths:Dictionary={}
# One paid path cursor for all detailed travel intents. A path contains
# world cells, never a second body or motion executor. Only its next
# real edge is submitted to the authoritative motor.
func remember_route(a:Dictionary,points:Array,identity:Dictionary)->void:
	identity.points=points;identity.cursor=1
	journey_paths[a.uid]=identity

func advance_route(a:Dictionary,row:Dictionary,activity:String,strict_ground:bool=false)->bool:
	var cursor:int=row.get("cursor",0);var points:Array=row.get("points",[])
	var here:=pos(a.cell)
	if cursor<=0 or cursor>=points.size() or points[cursor-1]!=here:return false
	var next:Vector2i=points[cursor]
	if strict_ground and (next==player_obstacle or distance(here,next)!=1 or not walkable(next)):return false
	if not Motor.queue_ground(self,a,next,activity):return false
	row.cursor=cursor+1
	return true
var immediate_route_reuses:=0
func optional_due(a:Dictionary,period:int)->bool:
	if not expanded_formal_kanto or not staggered_ticklist_enabled: return minute%period==0
	var slots:=maxi(1,int(period/5))
	return posmod(int(a.get("personal_id",hash(a.uid))),slots)==posmod(int(minute/5),slots)
func register_growth_bucket(r:Dictionary)->void:
	if r.kind not in ["tree","flower","water","seed","grass","shrub","berry"]: return
	while growth_buckets.size()<12: growth_buckets.append({})
	var slot:=0 if r.kind=="water" else posmod(hash(str(r.id)),12)
	growth_buckets[slot][r.id]=true
func skill_clock_active(a:Dictionary)->bool:
	if not a.has("skill_clock") or not a.alive or a.is_egg:return false
	var timer:Dictionary=a.skill_clock
	return (int(timer.delay)>0 or not timer.cooldowns.is_empty()) and not Trainer.contained(a)
func active_skill_clocks()->Array:
	var out:Array=[]
	for uid in animals:
		if skill_clock_active(animals[uid]):out.append(uid)
	return out
# Private fixed-step queue. Stable compaction keeps timer order without
# constructing a second list for every substep. Zero steps only prunes.
func advance_skill_clock_span(queue:Array,steps:int)->Array:
	var kept:=0
	for index in range(queue.size()):
		var uid=queue[index]
		if not animals.has(uid):continue
		var a:Dictionary=animals[uid]
		if steps>0 and not Trainer.contained(a):Realtime.Stamina.advance_clock(a,steps)
		if skill_clock_active(a):
			if kept!=index:queue[kept]=uid
			kept+=1
	if kept!=queue.size():queue.resize(kept)
	return queue
var motion_index_cache:Dictionary={}
var persistent_path_enabled:=true
var regional_resource_enabled:=true
var incremental_motion_enabled:=true
var native_collision_enabled:=true
var native_index_enabled:=true
# Opt-in until the formal high-activity benchmark demonstrates net benefit.
var native_batch_enabled:=false
var native_batch_calls:=0
var native_batch_proposals:=0
var native_batch_accepted:=0
var native_index_queries:=0
var path_queries:=0
var path_cursor_hits:=0
var native_path_local_hits:=0
var native_path_full_retries:=0
var native_path_local_enabled:=true
var resource_query_rows:=0
func search_section(p:Vector2i)->Vector2i:
	return Vector2i(floori(float(p.x)/SEARCH_SECTION),floori(float(p.y)/SEARCH_SECTION))
func register_resource_section(r:Dictionary)->void:
	# Leaves are portable; water is a connected body, not a point source.
	if r.kind in ["leaf","water"]: return
	if not resource_sections.has(r.kind): resource_sections[r.kind]={}
	var section:=search_section(pos(r.cell))
	var sections:Dictionary=resource_sections[r.kind]
	if not sections.has(section): sections[section]={}
	sections[section][r.id]=true
func search_sections(center:Vector2i,radius:int)->Array[Vector2i]:
	var out:Array[Vector2i]=[]
	var lo:=search_section(center-Vector2i.ONE*radius);var hi:=search_section(center+Vector2i.ONE*radius)
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1): out.append(Vector2i(x,y))
	return out
func indexed_resource_ids(kind:String,center:Vector2i,limit:int)->Array:
	if not expanded_formal_kanto or not regional_resource_enabled or limit<0 or kind in ["leaf","water"]:
		return resource_kind_index.get(kind,[]) if kanto_test_profile else resources.keys()
	var sections:Dictionary=resource_sections.get(kind,{})
	var out:Array=[]
	for section in search_sections(center,limit+4):
		for id in sections.get(section,{}):
			if resources.has(id): out.append(id)
	return out
# Derived ThingGrid-style membership. Mobile leaves and water use their
# existing owners; static entities sharing a cell retain distinct IDs.
func register_topology_cell(r:Dictionary)->void:
	if r.kind in ["leaf","water"]: return
	var p:=pos(r.cell)
	if not resource_topology_cells.has(p): resource_topology_cells[p]={}
	resource_topology_cells[p][r.id]=true
func static_resource_near(center:Vector2i,radius:int,kinds:Array)->bool:
	for y in range(-radius,radius+1):
		for x in range(-radius+absi(y),radius-absi(y)+1):
			topology_query_visits+=1
			for id in resource_topology_cells.get(center+Vector2i(x,y),{}):
				if resources.has(id) and resources[id].kind in kinds: return true
	return false
func indexed_banks(center:Vector2i,limit:int)->Array:
	if not expanded_formal_kanto or not regional_resource_enabled or limit<0: return banks
	var out:Array=[]
	for section in search_sections(center,limit):
		for bank in bank_sections.get(section,[]): out.append(bank)
	out.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
	return out
var banks: Array[Vector2i] = []
var ground_path := AStarGrid2D.new()
var air_path := AStarGrid2D.new()
# One derived amphibious graph for the world, maintained by the same
# physical cell transactions as ground_path. Only actual ice deadlines
# and changed cells alter its medium weights; dynamic actors overlay
# and restore their sparse masks for each actual route request.
var surface_path:AStarGrid2D
var surface_path_revision:=0
var surface_path_builds:=0
var surface_path_cells:=0

func surface_path_reset()->void:
	surface_path=null;surface_path_revision+=1
	task_calendar.clear_phase("surface_ice")

func surface_path_cell(p:Vector2i)->void:
	if surface_path==null or not inside(p):return
	var wet:=water_cells.has(key(p))
	var supported:=wet and Entities.Buildings.water_support(self,p,resources)
	var frozen:=wet and not supported and Entities.frozen_at(self,p)
	surface_path.set_point_solid(p,frozen if wet else Entities.solid(resources.get(resource_at(p),{})))
	surface_path.set_point_weight_scale(p,3.0 if wet and not supported and not frozen else 1.0)
	surface_path.heights[p.y*map_width+p.x]=Entities.Heightfield.height(self,p)
	surface_path_cells+=1;surface_path_revision+=1

func surface_ice_changed(p:Vector2i)->void:
	if surface_path==null:return
	var at:int=Entities.Basins.at(self,p).get("environment",{}).get("frozen",{}).get(key(p),0)
	if at>minute:task_calendar.schedule("surface_ice",key(p),at)
	else:task_calendar.cancel("surface_ice",key(p))
	surface_path_cell(p)

func surface_route_graph(a:Dictionary)->AStarGrid2D:
	if surface_path==null:
		surface_path=Entities.Heightfield.GroundGrid.new()
		surface_path.region=Rect2i(0,0,map_width,map_height)
		surface_path.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;surface_path.update()
		surface_path.stride=map_width;surface_path.heights=Entities.Heightfield.grid(self).duplicate()
		task_calendar.clear_phase("surface_ice")
		RegionalMigration.Reach.populate_surface_grid(self,a,surface_path,Vector2i(-1,-1),{},surface_path.region)
		for id in resource_kind_index.get("water",[]):
			for k in resources[id].get("environment",{}).get("frozen",{}):
				var at:int=resources[id].environment.frozen[k]
				if at>minute and water_cells.has(k):task_calendar.schedule("surface_ice",k,at)
		surface_path_builds+=1;surface_path_revision+=1
	for k in task_calendar.due("surface_ice",minute):
		task_calendar.cancel("surface_ice",k)
		if water_cells.has(k):surface_path_cell(pos(water_cells[k]))
	return surface_path
# A physical player in the visible map is a transient obstacle, not a
# second serialized creature. The main world derives it from its own cell.
var player_obstacle:=Vector2i(-1,-1)
var player_previous:=Vector2i(-1,-1)
var player_perception_enabled:=false

func xy(p:Vector2i) -> Array: return [p.x,p.y]
func pos(a:Array) -> Vector2i: return Vector2i(int(a[0]),int(a[1]))
func key(p:Vector2i) -> String: return "%d,%d" % [p.x,p.y]
static func region_id(p:Vector2i)->int: return WEST_ID if p.x<SEAM_X else EAST_ID
static func region_rect(id:int)->Rect2i:
	return Rect2i(0,0,SEAM_X,HEIGHT) if id==WEST_ID else Rect2i(SEAM_X,0,WIDTH-SEAM_X,HEIGHT)
func active_region_rect(id:int)->Rect2i:
	return Rect2i(0,0,SEAM_X,map_height) if id==WEST_ID else Rect2i(SEAM_X,0,map_width-SEAM_X,map_height)
func inside(p:Vector2i) -> bool: return p.x>=0 and p.y>=0 and p.x<map_width and p.y<map_height
# Only completed player-owned receipts enter this transient mailbox.
# No signal callbacks, whole-event scans, or secondary simulation.
const LegacyWorld=preload("res://runtime/ecology/ecology_world_legacy.gd")
const FieldworkRules=preload("res://runtime/ecology/ecology_fieldwork_rules.gd")
var fieldwork_receipts:Array=[]
func queue_fieldwork_receipt(e:Dictionary)->void:
	var row:=FieldworkRules.receipt(self,e,Trainer.PLAYER,get_meta("native_player_uid",""))
	if not row.is_empty():fieldwork_receipts.append(row)
func event(kind:String,uid:String,details:Dictionary={}) -> void:
	note_structure_event(kind,details)
	if has_meta("dynamax_projected"):
		if kind in ["hit","battle_action","skill_area_contact"] and details.has("body_size"):
			Realtime.TransformSkill.SpecialBattle.stamp_geometry(self,kind,uid,details)
		if details.has("session") and (not duels.has(details.session) or kind in ["field_combat_retired","battle_action"]):Realtime.TransformSkill.SpecialBattle.refresh_all(self)
	if motion_event_tracking and animals.has(uid):motion_event_uids[uid]=true
	var indexed:bool=recent_event_index_size==events.size() and (events.is_empty() or is_same(recent_event_last,events.back()))
	var entry:Dictionary={"minute":minute,"kind":kind,"uid":uid,"data":details.duplicate(true)}
	events.append(entry)
	LegacyWorld.record(totals,entry,animals)
	HumanNPC.notify_change(self,kind,uid,details)
	if LegacyWorld.EXPOSURE_RULES.has(kind):LegacyWorld.expose(self,entry)
	if biology_pending() and kind in ["hunt_started","hunt_ended"]:note_hunt_claim(uid,details.get("prey",""),kind=="hunt_started")
	if FieldworkRules.RECEIPTS.has(kind):queue_fieldwork_receipt(entry)
	if kind in ["meat_eaten","eat_leaf","eat_seed","feed_chick","nectar","drink","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","social_contact_started","leisure_declined","game_completed","leisure_completed","courtship_completed","courtship_declined","competition_warning","competition_yielded"]:
		# A presentation replay cursor, not a second needs/reward ledger.
		totals.presentation_serial=int(totals.get("presentation_serial",0))+1
		entry.data.presentation_serial=totals.presentation_serial
	if kind in ["evolution","egg_laid","hatch","play_completed","groom_completed","death","leisure_completed","courtship_completed","courtship_declined","leisure_declined","game_completed","leisure_left","spar_started","spar_finished","spar_cancelled","spar_declined","hit","wound_received","wound_healed","bleeding_stopped","chase_round","infection_started","infection_resolved"]:
		if animals.has(uid): Relations.remember(animals[uid],entry)
		if kind in ["play_completed","courtship_completed"] and animals.has(details.get("partner","")): Relations.remember(animals[details.partner],entry)
		if kind=="egg_laid":
			for id in details.get("parents",[]):
				if animals.has(id): Relations.remember(animals[id],entry)
	if indexed:
		if not recent_event_index.has(kind):recent_event_index[kind]=[]
		recent_event_index[kind].append(entry)
	if events.size()>500:
		var removed:Dictionary=events.pop_front()
		if indexed:recent_event_index[removed.kind].pop_front()
	if indexed:
		recent_event_index_size=events.size();recent_event_last=entry
	else:recent_event_index_size=-1
	if kind.begins_with("tribe_") and animals.has(uid): Relations.remember(animals[uid],entry)
	if kind in ["eat_leaf","eat_seed","nectar","meat_eaten","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","drink"] and animals.has(uid):
		var actor:Dictionary=animals[uid]
		FoodSearch.fulfilled(actor,kind=="drink")
		FoodSearch.remember(self,actor,"water" if kind=="drink" else "food",pos(actor.cell))
		if kind=="meat_eaten" and Profiles.hunts(actor):FoodSearch.remember(self,actor,"prey",pos(actor.cell))
	ecology_receipt.emit(entry)
	if Experience.ACTIVITY.has(kind) and animals.has(uid): Experience.activity(self,animals[uid],kind,details)
	if kind in ["hit","wound_healed","skill_mastered","region_crossed"] and animals.has(uid):Experience.lived_event(self,animals[uid],kind,details)
	if kind=="battle_action" and details.has("max_conversion"):
		Realtime.TransformSkill.SpecialBattle.apply_max_effect(self,uid,details)

func notice_player_step(from:Vector2i,to:Vector2i)->void:
	if not player_perception_enabled and not animals.has(get_meta("native_player_uid","")):return
	if not inside(from) or not inside(to) or distance(from,to)!=1: return
	# This runs on actual cell changes, not render frames. Existing grid
	# supplies local candidates when the motor phase owns a live index.
	var ids:Array=animals.keys()
	if motion_grid.has("physical"):
		var p:=Vector2(to)*32.0;var span:=float((Defense.HUMAN_SIGHT+1)*32)
		ids=SpatialMotion.grid_members(motion_grid.physical,Rect2(p-Vector2.ONE*span,Vector2.ONE*span*2)).keys()
	for id in ids:
		var a:Dictionary=animals.get(id,{})
		if not a.is_empty() and distance(pos(a.cell),to)<=Defense.HUMAN_SIGHT:Defense.player_approach(self,a,from,to)

func setup(seed_value:int=20261203) -> void:
	if initialized: return
	if not individual.load_family(kanto_test_profile): push_error("Missing exact ecology individual catalog"); return
	if kanto_test_profile:
		var parsed:Variant=Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
		if not parsed is Dictionary or parsed.get("native_evolution_edges",[]) is not Array: push_error("Missing native Kanto evolution graph"); return
		kanto_catalog=parsed.duplicate(true)
	if rodent_family_enabled and (not caves_enabled or not bird_family_enabled or (not kanto_test_profile and not individual.load_rodents())): push_error("Missing exact rodent candidate catalog"); return
	initialized=true; rng.seed=seed_value
	if expanded_formal_kanto and get_meta("regional_climate",{}).get("geography",false):
		# Virgin region only. No replicated northwest pond/forest template.
		totals[Entities.Heightfield.Atlas.GEOGRAPHY]=true
		if get_meta("regional_climate",{}).get(Entities.Heightfield.Atlas.PlanGeo.VERSION,false):totals[Entities.Heightfield.Atlas.PlanGeo.VERSION]=true
		if get_meta("regional_climate",{}).get(Entities.Heightfield.Atlas.PlanGeo.COAST_REVISION,false):totals[Entities.Heightfield.Atlas.PlanGeo.COAST_REVISION]=true
		Entities.Heightfield.activate_fresh(self)
		initialized=preload("res://runtime/ecology/ecology_kanto_region_generation.gd").install_geography(self,get_meta("regional_climate"))
		return
	# A single shallow pond with persistent body identity. No drink points spawned by actors.
	for y in range(16,30):
		for x in range(36,51):
			if pow((x-43)/7.5,2)+pow((y-23)/7.0,2)<=1: water_cells[key(Vector2i(x,y))]=[x,y]
	resources["water:pond"]={"id":"water:pond","kind":"water","cell":[43,23],"stock":1200,"capacity":1200,"pollinated":0,"occupants":[]}
	for i in range(32):
		# Stable jitter prevents straight plantation rows while leaving travel corridors.
		var p:=Vector2i(5+(i%8)*7+rng.randi_range(-2,2),5+floori(i/8.0)*10+rng.randi_range(-2,2))
		if water_cells.has(key(p)) or water_cells.has(key(p+Vector2i(0,1))): continue
		add_resource("tree:%02d"%i,"tree",p,240)
	for i in range(55):
		var p:=Vector2i(3+(i%11)*5+rng.randi_range(-2,2),9+floori(i/11.0)*7+rng.randi_range(-2,2))
		if water_cells.has(key(p)) or resource_at(p)!="": continue
		add_resource("flower:%02d"%i,"flower",p,24)
	_rebuild_geometry()
	Habitat.install(self)
	_rebuild_geometry()
	Entities.install(self,true)
	totals.leaf_litter_growth=0; totals.leaf_litter_decay=0
	# Initial population seeded only once; different stages are not respawned on reload.
	for i in range(0 if kanto_test_profile else 8):
		var species:String="CATERPIE" if i<5 else "METAPOD" if i==5 else "BUTTERFREE"
		var p:=Vector2i(7+i*2,12+rng.randi_range(-4,4))
		while not walkable(p): p+=Vector2i(0,1)
		var id:=spawn(species,p,"FEMALE" if i%2==0 else "MALE",false,[],true)
		if id.is_empty(): initialized=false; return
		if species=="METAPOD":
			var a:Dictionary=animals[id]; a.hunger=0; a.reserve=100
			var tree:=nearest(a,"tree",false)
			if not tree.is_empty():
				a.cell=xy(tree.goal)
				if not attach(a,tree.id) and size_variation_enabled: initialized=false; return
			elif size_variation_enabled: initialized=false; return
	if bird_family_enabled and not kanto_test_profile: Birds.install(self)
	Habitat.install_bird_cover(self)
	_rebuild_geometry()
	if caves_enabled and not Caves.install(self): initialized=false
	if initialized and caves_enabled and environment_enabled: Entities.install_ridges(self)
	if initialized and rodent_family_enabled and not kanto_test_profile and not Rodents.install(self): initialized=false
	if initialized and environment_enabled: Entities.install_forest_patches(self)
	if initialized and environment_enabled:
		Entities.More.install(self)
		Entities.Next.install(self)
	if initialized and kanto_test_profile:
		KantoTrialMap.install(self)
		if Birds.install_seed_resources(self).size()<6: initialized=false; return
		Habitat.install(self)
		_rebuild_geometry()
		Entities.Berries.install(self)
		Caves.widen_mountain(self)

func add_resource(id:String,kind:String,p:Vector2i,capacity:int) -> void:
	if not inside(p):
		push_warning("Rejected out-of-map resource: %s at %s"%[id,str(p)])
		return
	var prior:=Vector2i(-1,-1)
	if resources.has(id):
		prior=pos(resources[id].cell)
		if resource_topology_cells.has(prior): resource_topology_cells[prior].erase(id)
	resources[id]={"id":id,"kind":kind,"cell":xy(p),"stock":capacity,"capacity":capacity,"pollinated":0,"occupants":[]}
	register_topology_cell(resources[id])
	if expanded_formal_kanto:
		var changed:Dictionary={};presentation_record(resources[id],changed);presentation_commit(changed)
	cell_index[p]=id
	solid_region_cache.clear()
	native_ground_static_cache.clear()
	native_ground_phase_cache.clear();native_ground_static_epoch+=1
	biological_solid_mask_cache.clear()
	if kind=="tree": crown_cell_index.clear()
	if kanto_test_profile:
		if not resource_kind_index.has(kind): resource_kind_index[kind]=[]
		resource_kind_index[kind].append(id)
		if kind=="structure":facility_pending[id]=true
	if expanded_formal_kanto:
		register_resource_section(resources[id]);register_growth_bucket(resources[id])
	if environment_enabled and totals.get("environment039",false): Entities.make(self,resources[id],true)
	if surface_path!=null:
		surface_path_cell(p)
		if prior!=p and inside(prior):surface_path_cell(prior)

# Retire a non-solid, empty loose berry with its derived membership.
# No terrain/soil or AStar rebuild: the physical solid set is unchanged.
func retire_empty_berry(id:String)->bool:
	var r:Dictionary=resources.get(id,{})
	if r.get("kind")!="berry" or r.stock!=0 or not r.occupants.is_empty():return false
	var p:=pos(r.cell)
	# A layered cell is handled by its existing owner instead.
	if resource_at(p)!=id or resource_topology_cells.get(p,{}).size()!=1:return false
	resources.erase(id);cell_index.erase(p);resource_topology_cells.erase(p)
	if kanto_test_profile:resource_kind_index.get("berry",[]).erase(id)
	if expanded_formal_kanto:
		var sections:Dictionary=resource_sections.get("berry",{})
		var section:=search_section(p)
		if sections.has(section):
			sections[section].erase(id)
			if sections[section].is_empty():sections.erase(section)
		if growth_buckets.size()==12:growth_buckets[posmod(hash(id),12)].erase(id)
		presentation_topology.erase(id);presentation_commit({id:true})
	# Same canonical min-UID leaf fallback as reindex_leaf_at, but only
	# visit the existing leaf kind list rather than all static entities.
	var leaf:=""
	for lid in resource_kind_index.get("leaf",[]) if kanto_test_profile else resources:
		var row:Dictionary=resources.get(lid,{})
		if row.get("kind")=="leaf" and row.get("carrier","")=="" and pos(row.cell)==p and (leaf=="" or lid<leaf):leaf=lid
	if leaf!="":cell_index[p]=leaf
	return true
# A resource whose ID, kind and cell are unchanged only invalidates
# the physical cell and its derived motion caches, not region topology.
var resource_cell_refreshes:=0
var resource_cell_full_fallbacks:=0
var structure_geometry_transactions:=0
var structure_geometry_cells:=0
var height_geometry_cells:=0
# The ground graph owns the effective height array. An erosion or deposition
# receipt changes edge costs incident to that cell, not the topology of the
# region. Reuse the original graph and existing journey cursor.
func commit_height_geometry(cells:Dictionary)->void:
	presentation_commit_height(cells)
	if not expanded_formal_kanto or not ground_path is Entities.Heightfield.GroundGrid or ground_path.is_dirty() or ground_path.region!=Rect2i(0,0,map_width,map_height) or ground_path.heights.size()!=map_width*map_height:
		_rebuild_geometry();return
	var H=Entities.Heightfield
	for p in cells:
		ground_path.heights[p.y*map_width+p.x]=H.height(self,p)
	height_geometry_cells+=cells.size()
	# Collision admission must see new elevation; no topology rebuild and
	# no clearing unaffected route cursors. Every edge is checked on use.
	refresh_geometry_cells(cells)
func refresh_geometry_cells(cells:Dictionary)->void:
	# One physical invalidation for the transaction. Existing journeys
	# own their destination and validate the next swept edge on use.
	motion_grid.clear();native_ground_static_cache.clear();native_ground_phase_cache.clear();native_ground_static_epoch+=1
	biological_solid_mask_cache.clear();motion_index_cache={}
	for p in cells:
		surface_path_cell(p)
		var blocked:bool=not walkable(p)
		if get_meta("exact_sparse_geometry",true) and water_cells.has(key(p)):
			blocked=blocked or Entities.solid(resources.get(resource_at(p),{}))
		ground_path.set_point_solid(p,blocked)
		var shore:=not water_cells.has(key(p)) and walkable(p) and DIRS.any(func(d):return water_cells.has(key(p+d)))
		var had:=banks.has(p)
		if shore==had:continue
		var section:=search_section(p)
		if shore:
			banks.append(p);banks.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
			if not bank_sections.has(section):bank_sections[section]=[]
			bank_sections[section].append(p);bank_sections[section].sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
		else:
			banks.erase(p)
			if bank_sections.has(section):
				bank_sections[section].erase(p)
				if bank_sections[section].is_empty():bank_sections.erase(section)


# Building transactions already know every inserted, removed or moved ID.
# Do not rediscover the region or discard unrelated routes. This is the
# same cell/index owner used during full initial generation.
func commit_structure_geometry(ids:Array)->void:
	if not expanded_formal_kanto or not get_meta("local_structure_geometry",true) or ground_path.is_dirty() or ground_path.region!=Rect2i(0,0,map_width,map_height):
		_rebuild_geometry();return
	var cells:Dictionary={};var changed:Dictionary={}
	for id in ids:
		var prior:Array=presentation_topology.get(id,[])
		var r:Dictionary=resources.get(id,{})
		if (not prior.is_empty() and (prior.size()!=3 or prior[1]!="structure")) or (not r.is_empty() and r.kind!="structure") or (prior.is_empty() and r.is_empty()):
			_rebuild_geometry();return
		if not prior.is_empty():cells[prior[2]]=true
		if not r.is_empty():cells[pos(r.cell)]=true
	# Remove old memberships before adding new ones. add_resource has
	# already registered a normal placement; don't append it twice.
	for id in ids:
		var prior:Array=presentation_topology.get(id,[])
		var r:Dictionary=resources.get(id,{})
		if not prior.is_empty() and (r.is_empty() or prior[2]!=pos(r.cell)):
			var p:Vector2i=prior[2];var section:=search_section(p)
			if resource_topology_cells.has(p):
				resource_topology_cells[p].erase(id)
				if resource_topology_cells[p].is_empty():resource_topology_cells.erase(p)
			var sections:Dictionary=resource_sections.get("structure",{})
			if sections.has(section):
				sections[section].erase(id)
				if sections[section].is_empty():sections.erase(section)
			resource_kind_index.get("structure",[]).erase(id)
			presentation_topology.erase(id)
		if not r.is_empty():
			if not resource_topology_cells.get(pos(r.cell),{}).has(id):
				register_topology_cell(r);register_resource_section(r)
				if not resource_kind_index.has("structure"):resource_kind_index["structure"]=[]
				resource_kind_index.structure.append(id)
			presentation_record(r,changed)
		Entities.Buildings.facility_register(self,id,facility_pending.has(id) or (not prior.is_empty() and not r.is_empty() and prior[2]!=pos(r.cell)))
		facility_pending.erase(id)
		changed[id]=true
	if resource_kind_index.get("structure",[]).is_empty():resource_kind_index.erase("structure")
	if resource_sections.get("structure",{}).is_empty():resource_sections.erase("structure")
	for p in cells:
		cell_index.erase(p)
		for id in resource_topology_cells.get(p,{}):
			if resources.has(id):Entities.Buildings.choose_primary(self,cell_index,resources[id])
		if not cell_index.has(p):reindex_leaf_at(p)
		for y in range(-2,3):
			for x in range(-2,3):crown_cell_index.erase(p+Vector2i(x,y))
	solid_region_cache.clear()
	refresh_geometry_cells(cells);presentation_commit(changed)
	structure_geometry_transactions+=1;structure_geometry_cells+=cells.size()
func refresh_resource_geometry(r:Dictionary)->void:
	var p:=pos(r.cell)
	if not get_meta("exact_resource_cell_refresh",true) or not expanded_formal_kanto or not inside(p) or water_cells.has(key(p)) or ground_path.is_dirty() or ground_path.region!=Rect2i(0,0,map_width,map_height) or resource_at(p)!=r.id or not resource_topology_cells.get(p,{}).has(r.id) or not is_same(resources.get(r.id,{}),r):
		resource_cell_full_fallbacks+=1;_rebuild_geometry();return
	var prior:Array=presentation_topology.get(r.id,[])
	if prior.size()!=3 or not is_same(prior[0],r) or prior[1]!=r.kind or prior[2]!=p:
		resource_cell_full_fallbacks+=1;_rebuild_geometry();return
	# The guards above prove identical cell membership, kind and owner.
	# Solid candidate and crown indices contain only that topology; their
	# consumers read health, size and support from the live resource.
	refresh_geometry_cells({p:true})
	resource_cell_refreshes+=1

func _rebuild_geometry() -> void:
	surface_path_reset()
	motion_grid.clear()
	solid_region_cache.clear()
	native_ground_static_cache.clear()
	native_ground_phase_cache.clear();native_ground_static_epoch+=1
	biological_solid_mask_cache.clear()
	resource_topology_cells.clear()
	cell_index.clear(); crown_cell_index.clear(); banks.clear(); resource_kind_index.clear(); resource_sections.clear(); bank_sections.clear(); growth_buckets.clear(); journey_paths.clear(); motion_index_cache={}
	var presentation_changed:Dictionary={}
	for r in resources.values():
		if expanded_formal_kanto:presentation_record(r,presentation_changed)
		register_topology_cell(r)
		if kanto_test_profile:
			if not resource_kind_index.has(r.kind): resource_kind_index[r.kind]=[]
			resource_kind_index[r.kind].append(r.id)
		if expanded_formal_kanto:
			register_resource_section(r);register_growth_bucket(r)
		if r.kind not in ["water","leaf"]: Entities.Buildings.choose_primary(self,cell_index,r)
	Entities.Buildings.facility_rebuild(self)
	if expanded_formal_kanto:
		for id in presentation_topology.keys():
			if not resources.has(id):presentation_topology.erase(id);presentation_changed[id]=true
		presentation_commit(presentation_changed)
	var ordered:=resources.keys(); ordered.sort()
	for id in ordered:
		var r:Dictionary=resources[id]
		if r.kind=="leaf" and str(r.get("carrier",""))=="" and not cell_index.has(pos(r.cell)): cell_index[pos(r.cell)]=r.id
	if Entities.Heightfield.enabled(self):
		if not ground_path is Entities.Heightfield.GroundGrid:ground_path=Entities.Heightfield.GroundGrid.new()
		ground_path.heights=Entities.Heightfield.grid(self).duplicate()
		ground_path.stride=map_width
	elif ground_path is Entities.Heightfield.GroundGrid:ground_path=AStarGrid2D.new()
	for path in [ground_path,air_path]:
		path.region=Rect2i(0,0,map_width,map_height); path.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER; path.update()
	if get_meta("exact_sparse_geometry",true):
		ground_path.fill_solid_region(ground_path.region,false)
		# AStarGrid2D starts open after update. Water and indexed solid
		# entities are exactly the complement of walkable() on this grid.
		# Keep the authoritative cell_index collision/ordering semantics.
		for k in water_cells:
			var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
			if inside(p) and not Entities.Buildings.water_support(self,p,resources):ground_path.set_point_solid(p)
		for p in cell_index:
			if inside(p) and Entities.solid(resources[cell_index[p]]):ground_path.set_point_solid(p)
	else:
		for y in range(map_height):
			for x in range(map_width):
				var p:=Vector2i(x,y)
				if not walkable(p): ground_path.set_point_solid(p)
	var bank_seen:Dictionary={}
	for p in water_cells.values():
		for d in DIRS:
			var bank:=pos(p)+d
			if not bank_seen.has(bank) and not water_cells.has(key(bank)) and walkable(bank):
				bank_seen[bank]=true; banks.append(bank)
	# Save JSON dictionary key order differs from initial water generation.
	# Equal-distance shore selection must use the same canonical bank order.
	banks.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
	if expanded_formal_kanto:
		for bank in banks:
			var section:=search_section(bank)
			if not bank_sections.has(section): bank_sections[section]=[]
			bank_sections[section].append(bank)

func reindex_leaf_at(p:Vector2i)->void:
	var k:=p; var id:String=cell_index.get(k,"")
	if id!="" and resources[id].kind!="leaf": return
	cell_index.erase(k)
	var selected:=""
	for lid in resource_kind_index.get("leaf",[]) if kanto_test_profile else resources:
		var r:Dictionary=resources.get(lid,{})
		if r.get("kind")=="leaf" and r.get("carrier","")=="" and pos(r.cell)==p and (selected=="" or r.id<selected): selected=r.id
	if selected!="": cell_index[k]=selected

func resource_at(p:Vector2i) -> String:
	return str(cell_index.get(p,""))

func solid_candidates(rect:Rect2i)->Array:
	# Cache only immutable cell membership/kind. Health, stock, dimensions
	# and physical support are still evaluated against the live entity.
	if solid_region_cache.has(rect): return solid_region_cache[rect]
	var rows:Array=[]
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var id:=resource_at(Vector2i(x,y))
			if id=="": continue
			if resources[id].kind in ["tree","rock","bamboo","structure"] or resources[id].kind in Entities.More.SOLID: rows.append([Vector2i(x,y),id])
	if solid_region_cache.size()>=8192: solid_region_cache.clear()
	solid_region_cache[rect]=rows
	return rows

func crown_roots(p:Vector2i)->Array:
	# Only topology is cached; stock, dimensions and solid state stay live.
	if crown_index_enabled and crown_cell_index.has(p): return crown_cell_index[p]
	var roots:Array=[]
	for y in range(-2,3):
		for x in range(-2,3):
			var at:=p+Vector2i(x,y)
			if resources.get(resource_at(at),{}).get("kind","")=="tree": roots.append(at)
	if crown_index_enabled: crown_cell_index[p]=roots
	return roots

func walkable(p:Vector2i,fly:bool=false) -> bool:
	if not inside(p): return false
	if fly: return true
	if water_cells.has(key(p)): return Entities.Buildings.water_support(self,p,resources)
	var id:=resource_at(p)
	return id.is_empty() or not Entities.solid(resources[id])

func spawn(species:String,p:Vector2i,gender:String,egg:bool=false,parent_ids:Array=[],initial_placement:bool=false,legendary:bool=false) -> String:
	var rare:bool=expanded_formal_kanto and species in KantoTrialMap.RETIRED_SPECIES
	if rare and (not legendary or egg or not parent_ids.is_empty() or not LegacyWorld.legendary_admission(self,species)):return ""
	if legendary and not rare:return ""
	if Profiles.BattleForms.ROWS.has(species) or not Profiles.supports_species(species) or not individual.catalog.has_record("species",species): return ""
	if species=="HUMAN" and egg:return ""
	var human_birth:=species=="HUMAN" and not parent_ids.is_empty()
	var human_parents:Array=[]
	if human_birth:
		if parent_ids.size()!=2 or parent_ids[0]==parent_ids[1]:return ""
		var Family=load("res://runtime/ecology/ecology_human_family.gd")
		for id in parent_ids:
			var parent:Dictionary=Family.lookup(self,id)
			if parent.get("species_id","")!="HUMAN":return ""
			human_parents.append(parent)
		if not Family.birth_authorized(self,human_parents[0],human_parents[1],p):return ""
	var declaration:=Profiles.declaration(species)
	if declaration.get("body","")=="aquatic" and (not Entities.liquid_at(self,p) or not Entities.Basins.supports(self,{"species_id":species},p)): return ""
	if kanto_test_profile and not KantoRules.gender_valid(individual.catalog.get_record("species",species),gender): return ""
	if has_meta("region_id") and not RegionalMigration.Atlas.birth_available(str(get_meta("region_id")),next_uid):return ""
	var uid:="wild:caterpie:%06d"%next_uid; next_uid+=1
	var legacy:Dictionary={"uid":uid,"species":species,"level":1 if egg or human_birth else int(declaration.initial_level),"gender":gender,"personal_id":rng.randi(),"cell":xy(p),"direction":2,"hunger":30,"thirst":20,"energy":90,"health":100,"age":0,"stage_age":0,"leaf_eaten":0,"nectar_eaten":0,"reserve":0,"activity":"egg" if egg else "idle","target":"","attached":"","alive":true,"egg":egg,"parents":parent_ids.duplicate(),"last_breed":-2880,"last_flower":"","pollination_pollen":false}
	var a:=individual.migrate(legacy,true,true)
	if a.is_empty(): push_error("Individual creation failed: "+uid); return ""
	if egg:
		a.incubation_minutes=roundi(float(Reproduction.policy(a)[3])*1440.0)
		a.egg_steps=individual.remaining_egg_steps(a)
	if not egg:
		a.birth_aptitude={}
		var genes:=RandomNumberGenerator.new();genes.seed=hash(uid+":aptitude:"+str(a.personal_id))
		for k in individual.APTITUDES:a.birth_aptitude[k]=clampi(roundi(genes.randfn(50.0,18.0)),0,100)
	if egg and parent_ids.size()==2 and animals.has(parent_ids[0]) and animals.has(parent_ids[1]):
		if not individual.inherit(a,[animals[parent_ids[0]],animals[parent_ids[1]]]): push_error("Invalid egg inheritance: "+uid); return ""
		if realtime_combat_enabled:Realtime.Program.inherit_recipes(self,a,[animals[parent_ids[0]],animals[parent_ids[1]]])
	if human_birth and not individual.inherit(a,human_parents):return ""
	if size_variation_enabled and spatial_motion_enabled:
		a.size_value=Profiles.Size.inherit(a,human_parents) if human_birth else Profiles.Size.inherit(a,[animals[parent_ids[0]],animals[parent_ids[1]]]) if egg and parent_ids.size()==2 and animals.has(parent_ids[0]) and animals.has(parent_ids[1]) else Profiles.Size.initial(a)
		if not egg and not SpatialMotion.landing_clear(self,a,p):
			if not initial_placement: return ""
			var found:=false
			for radius in range(1,9):
				for dy in range(-radius,radius+1):
					for dx in range(-radius,radius+1):
						if absi(dx)+absi(dy)!=radius: continue
						var q:=p+Vector2i(dx,dy)
						if SpatialMotion.landing_clear(self,a,q): a.cell=xy(q); found=true; break
					if found: break
				if found: break
			if not found: return ""
	a.birth_cell=xy(p) if egg or human_birth else []; a.origin="ecology_lab"
	if species=="HUMAN" and not HumanNPC.initialize(self,a):return ""
	if rare:
		a.legendary_origin=str(get_meta("region_id"))
		totals[LegacyWorld.LEGENDARY_KEY]={"species":species,"uid":uid}
	animals[uid]=a
	if not biological_admission_rows.is_empty():biological_admission_rows.clear()
	Social.defaults(animals[uid])
	Needs.defaults(animals[uid])
	Leisure.defaults(animals[uid])
	Courtship.defaults(animals[uid])
	animals[uid].spin_minutes=0
	if human_birth:load("res://runtime/ecology/ecology_human_family.gd").finish_birth(self,human_parents[0],human_parents[1],animals[uid])
	return uid

func attach(a:Dictionary,id:String,preferred_slot:int=-1) -> bool:
	if a.has("rt_walk") or a.has("rt_space"): return false
	if not resources.has(id) or resources[id].kind!="tree": return false
	var r:Dictionary=resources[id]
	if spatial_motion_enabled and not a.is_egg and a.attached!=id and Courtship.tree_reserved(self,id,a.uid): return false
	if r.occupants.size()>=Entities.tree_slots(r) and a.uid not in r.occupants: return false
	if distance(pos(a.cell),pos(r.cell))!=1: return false
	if spatial_motion_enabled and a.attached==id and not SpatialMotion.branch_load_clear(self,a,r,branch_slot(a)): return false
	var landing_slot:=-1
	if spatial_motion_enabled and a.attached!=id:
		if space_segments.get(a.uid,{}).get("minute",-1)==minute: return false
		landing_slot=SpatialMotion.branch_choice(self,a,r,int(a.courtship.get("branch",-1)) if a.courtship.get("tree","")==id else preferred_slot)
		if landing_slot<0: return false
		if continuous_space_enabled and not a.is_egg and Profiles.mobile(a):
			Motor.queue_space(self,a,SpatialMotion.branch_position(self,r,landing_slot),pos(a.cell),0,false,"fly" if Profiles.flies(a) else "climb",id,landing_slot)
			return false
		if not a.is_egg:
			SpatialMotion.reserve(self,a,SpatialMotion.location(self,a,pos(a.cell),int(a.get("flight_level",0)),SpatialMotion.airborne(a)),SpatialMotion.branch_position(self,r,landing_slot))
	if a.attached!=id: detach(a)
	ensure_branch_slots(r)
	if a.uid not in r.occupants: r.occupants.append(a.uid)
	a.attached=id
	if not biological_admission_rows.is_empty():biological_admission_rows.clear()
	a.erase("rt_position")
	if landing_slot>=0: a.branch_slot=landing_slot
	if not a.has("branch_slot"):
		var used:Array=[]
		for uid in r.occupants:
			if uid!=a.uid and not SpatialMotion.resident(self,uid).is_empty(): used.append(int(SpatialMotion.resident(self,uid).get("branch_slot",-1)))
		for slot in range(Entities.tree_slots(r)):
			if slot not in used: a.branch_slot=slot; break
	if spatial_motion_enabled: a.space_airborne=false; a.flight_level=0
	if spatial_motion_enabled: SpatialMotion.release(a)
	# Actor remains on the adjacent ground cell; presentation offsets it into crown.
	return true

func detach(a:Dictionary) -> void:
	if not biological_admission_rows.is_empty():biological_admission_rows.clear()
	Nests.release_egg(self,a)
	if resources.has(a.attached):
		ensure_branch_slots(resources[a.attached])
		resources[a.attached].occupants.erase(a.uid)
	a.attached=""
	a.erase("branch_slot")

func ensure_branch_slots(r:Dictionary)->void:
	var used:Array=[]
	for uid in r.occupants:
		if SpatialMotion.resident(self,uid).has("branch_slot"): used.append(int(SpatialMotion.resident(self,uid).branch_slot))
	for uid in r.occupants:
		if not animals.has(uid) or animals[uid].has("branch_slot"): continue
		for slot in range(Entities.tree_slots(r)):
			if slot not in used: animals[uid].branch_slot=slot; used.append(slot); break

func branch_slot(a:Dictionary)->int:
	return int(a.get("branch_slot",resources[a.attached].occupants.find(a.uid))) if resources.has(a.attached) else -1

func available_cells(r:Dictionary,fly:bool) -> Array[Vector2i]:
	var out:Array[Vector2i]=[]
	if r.kind=="water":
		var liquid_banks:Array[Vector2i]=[]
		for bank in banks:
			if Entities.Basins.bank_matches(self,r,bank): liquid_banks.append(bank)
		return liquid_banks
	else:
		var at:=pos(r.cell)
		if (r.kind in ["flower","leaf","grass","shrub","seed","dust"] or r.kind in Entities.More.COVER or r.kind in Entities.Next.KINDS) and walkable(at,fly): out.append(at)
		if r.kind in ["grass","shrub","dust","reed","moss"]: return out
		for d in DIRS:
			var p:=at+d
			if walkable(p,fly): out.append(p)
	return out

# One shore-contact enumeration per decision/radius, grouped by actual
# water owner. All basin callers retain the original bank/offset order.
func offset_water_candidates(a:Dictionary,limit:int,query:Dictionary)->Dictionary:
	if not query.has("water_candidate_groups"):query.water_candidate_groups={}
	if query.water_candidate_groups.has(limit):return query.water_candidate_groups[limit]
	var groups:Dictionary={};var seen:Dictionary={}
	var center:=pos(a.cell) if limit>=0 else Vector2i.ZERO
	if expanded_formal_kanto and continuous_space_enabled:
		var mouth:=Motor.Contact.mouth_offsets(a,true)
		var margin:=Motor.Contact.shore_margin(a,mouth)
		var shores:Array=banks if limit<0 else indexed_banks(center,limit+margin)
		for bank in shores:
			if limit>=0 and distance(center,bank)>limit+margin:continue
			for p in Motor.Contact.shore_stands(a,bank,mouth):
				if seen.has(p) or not walkable(p) or (limit>=0 and distance(center,p)>limit):continue
				seen[p]=true
				var rid:String=Motor.Contact.search_water_site(self,a,p,query).get("water_id","")
				if rid=="":continue
				if not groups.has(rid):groups[rid]=[]
				groups[rid].append(p)
		query.water_candidate_groups[limit]=groups
		return groups
	var candidate_banks:Array=banks if limit<0 else indexed_banks(center,limit+4)
	for bank in candidate_banks:
		if limit>=0 and distance(center,bank)>limit+4:continue
		for x in range(-2,3):
			for y in range(-2,3):
				var p:Vector2i=bank+Vector2i(x,y)
				if seen.has(p):continue
				seen[p]=true
				if not walkable(p):continue
				var rid:String=Motor.Contact.search_water_site(self,a,p,query).get("water_id","")
				if rid=="":continue
				if not groups.has(rid):groups[rid]=[]
				groups[rid].append(p)
	query.water_candidate_groups[limit]=groups
	return groups

func resource_cells(a:Dictionary,r:Dictionary,fly:bool,limit:int=-1,contact_query:Dictionary={})->Array[Vector2i]:
	if not self.get_meta("detailed_perf",false):
		return _perf_impl_resource_cells(a, r, fly, limit, contact_query)
	var t:=Time.get_ticks_usec()
	var result:Array[Vector2i]=_perf_impl_resource_cells(a, r, fly, limit, contact_query)
	self.perf_add("detail_resource_cells",t)
	return result
func _perf_impl_resource_cells(a:Dictionary,r:Dictionary,fly:bool,limit:int=-1,contact_query:Dictionary={})->Array[Vector2i]:
	if continuous_space_enabled and r.kind in ["flower","seed"]:
		return Motor.Contact.food_cells(self,a,r,contact_query)
	if r.kind=="grass" and Profiles.capability(a,"grazes") and environment_enabled:
		var out:Array[Vector2i]=[]
		var at:=pos(r.cell)
		for d in [Vector2i.ZERO]+Array(DIRS):
			var q:Vector2i=at+d
			if walkable(q) and Entities.graze_contact(self,a,r,Vector2(q)*32.0):out.append(q)
		return out
	if expanded_formal_kanto and continuous_space_enabled and r.kind=="water":
		var context:=contact_query if not contact_query.is_empty() else {"uid":a.get("uid","")}
		var grouped:=offset_water_candidates(a,limit,context)
		var result:Array[Vector2i]=[]
		result.assign(grouped.get(r.id,[]))
		return result
	if r.kind=="water" and limit>=0 and (not continuous_space_enabled or not (Profiles.bird(a) or Profiles.rodent(a))):
		var local:Array[Vector2i]=[]
		for bank in indexed_banks(pos(a.cell),limit):
			if distance(pos(a.cell),bank)<=limit and Entities.Basins.bank_matches(self,r,bank):
				if not totals.get("regional_water_v2",false) or not continuous_space_enabled or Motor.Contact.search_water_site(self,a,bank,contact_query).get("water_id","")==r.id:local.append(bank)
		return local
	if r.kind!="water" or not continuous_space_enabled or not (Profiles.bird(a) or Profiles.rodent(a)): return available_cells(r,fly)
	if expanded_formal_kanto and get_meta("exact_bounded_supply",true) and not contact_query.is_empty():
		var grouped:=offset_water_candidates(a,limit,contact_query)
		var result:Array[Vector2i]=[]
		result.assign(grouped.get(r.id,[]))
		return result
	var out:Array[Vector2i]=[]; var seen:Dictionary={}
	# An unrestricted geometry probe need not have an actor position. The
	# indexed local path still requires the real actor's current cell.
	var candidate_banks:Array=banks if limit<0 else indexed_banks(pos(a.cell),limit+4)
	for bank in candidate_banks:
		if limit>=0 and distance(pos(a.cell),bank)>limit+4: continue
		for x in range(-2,3):
			for y in range(-2,3):
				var p:Vector2i=bank+Vector2i(x,y)
				if seen.has(p): continue
				seen[p]=true
				if walkable(p) and Motor.Contact.search_water_site(self,a,p,contact_query).get("water_id","")==r.id: out.append(p)
	return out

# Exact membership in the old unrestricted water candidate enumeration.
# A shore-offset stand is admitted only if a real indexed bank lies within
# its original 5x5 window. No replacement of contact or water ownership.
func resource_cell_contains(a:Dictionary,r:Dictionary,fly:bool,goal:Vector2i,query:Dictionary={}) -> bool:
	if not expanded_formal_kanto or not get_meta("exact_bounded_supply",true) or r.kind!="water":
		return goal in resource_cells(a,r,fly,-1,query)
	if continuous_space_enabled:
		return walkable(goal) and Motor.Contact.search_water_site(self,a,goal,query).get("water_id","")==r.id
	return goal in indexed_banks(goal,0) and Entities.Basins.bank_matches(self,r,goal)

# Local subset of unrestricted candidates. Unlike nearest_search's
# bounded water rules, this preserves the original bank_matches semantics
# for non-offset bodies, including adjacent distinct basins.
func nearby_resource_cells(a:Dictionary,r:Dictionary,fly:bool,radius:int,query:Dictionary={}) -> Array[Vector2i]:
	var here:=pos(a.cell)
	if not expanded_formal_kanto or not get_meta("exact_bounded_supply",true) or r.kind!="water":
		return resource_cells(a,r,fly,-1,query).filter(func(p):return distance(here,p)<=radius)
	var out:Array[Vector2i]=[]
	if not continuous_space_enabled:
		for bank in indexed_banks(here,radius):
			if distance(here,bank)<=radius and Entities.Basins.bank_matches(self,r,bank):out.append(bank)
		return out
	var context:=query if not query.is_empty() else {"uid":a.uid}
	var grouped:=offset_water_candidates(a,radius,context)
	for p in grouped.get(r.id,[]):
		if distance(here,p)<=radius:out.append(p)
	return out

func distance(a:Vector2i,b:Vector2i) -> int: return absi(a.x-b.x)+absi(a.y-b.y)

func ground_blockers(uid:String)->Dictionary:
	if not self.get_meta("detailed_perf",false):
		return _perf_impl_ground_blockers(uid)
	var t:=Time.get_ticks_usec()
	var result:Dictionary=_perf_impl_ground_blockers(uid)
	self.perf_add("detail_ground_blockers",t)
	return result
func _perf_impl_ground_blockers(uid:String)->Dictionary:
	var blocked:Dictionary={}
	for other in animals.values():
		if other.uid==uid or not visible_body(other) or other.attached!="" or Profiles.airborne(other): continue
		blocked[key(pos(other.cell))]=true
	return blocked

func route(start:Vector2i,goal:Vector2i,fly:bool=false,blocked:Dictionary={}) -> Array[Vector2i]:
	if not self.get_meta("detailed_perf",false):
		return _perf_impl_route(start, goal, fly, blocked)
	var t:=Time.get_ticks_usec()
	var result:Array[Vector2i]=_perf_impl_route(start, goal, fly, blocked)
	self.perf_add("detail_route",t)
	return result
func _perf_impl_route(start:Vector2i,goal:Vector2i,fly:bool=false,blocked:Dictionary={})->Array[Vector2i]:
	if start==goal: return []
	if not walkable(goal,fly): return []
	var path:=air_path if fly else ground_path
	var blocks_player:=not fly and walkable(player_obstacle) and player_obstacle!=start
	if blocks_player:
		if goal==player_obstacle: return []
		path.set_point_solid(player_obstacle,true)
	var result:Array[Vector2i]=[]
	var local:bool=expanded_formal_kanto and native_path_local_enabled and not fly and distance(start,goal)<=48 and blocked.size()>64
	if local:
		var lo:=start.min(goal)-Vector2i(8,8);var hi:=start.max(goal)+Vector2i(8,8)
		var local_mask:Dictionary={}
		if get_meta("sparse_local_route_mask",false) and (hi.x-lo.x+1)*(hi.y-lo.y+1)>blocked.size()*2:
			# Intersect sparse occupied cells rather than visiting every empty
			# grid cell in a rectangular search. Preserve old row-major order.
			var cells:Array[Vector2i]=[]
			for k in blocked:
				var c:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
				if c.x>=lo.x and c.x<=hi.x and c.y>=lo.y and c.y<=hi.y and inside(c) and key(c)==k:cells.append(c)
			cells.sort_custom(func(x,y):return x.y<y.y if x.y!=y.y else x.x<y.x)
			for c in cells:local_mask[key(c)]=true
			set_meta("sparse_local_route_hits",int(get_meta("sparse_local_route_hits",0))+1)
		else:
			for y in range(maxi(0,lo.y),mini(map_height-1,hi.y)+1):
				for x in range(maxi(0,lo.x),mini(map_width-1,hi.x)+1):
					var k:=key(Vector2i(x,y))
					if blocked.has(k): local_mask[k]=true
		result=masked_native_path(path,start,goal,local_mask)
		var valid:=true
		for point in result:
			if point!=start and blocked.has(key(point)): valid=false;break
		if valid: native_path_local_hits+=1
		else:
			native_path_full_retries+=1
			result=masked_native_path(path,start,goal,blocked)
	else:
		result=masked_native_path(path,start,goal,{} if fly else blocked)
	if blocks_player: path.set_point_solid(player_obstacle,false)
	if not result.is_empty(): result.pop_front()
	return result
func masked_native_path(path:AStarGrid2D,start:Vector2i,goal:Vector2i,blocked:Dictionary)->Array[Vector2i]:
	var temporary:Array[Vector2i]=[]
	for k in blocked:
		var c:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if c==start or not inside(c) or path.is_point_solid(c): continue
		path.set_point_solid(c,true);temporary.append(c)
	var out:Array[Vector2i]=[]
	if not path.is_point_solid(goal):
		path_queries+=1;out=path.get_id_path(start,goal)
		if path==ground_path and not Entities.Heightfield.path_allowed(self,out):out.clear()
	for c in temporary: path.set_point_solid(c,false)
	return out

func nearest(a:Dictionary,kind:String,needs_stock:bool=true,shared_context:Variant=null) -> Dictionary:
	if not self.get_meta("detailed_perf",false):
		return _perf_impl_nearest(a, kind, needs_stock, shared_context)
	var t:=Time.get_ticks_usec()
	var result:Dictionary=_perf_impl_nearest(a, kind, needs_stock, shared_context)
	self.perf_add("detail_nearest",t)
	return result
func _perf_impl_nearest(a:Dictionary,kind:String,needs_stock:bool=true,shared_context:Variant=null)->Dictionary:
	var query_context:Dictionary=shared_context if shared_context is Dictionary else {}
	if kanto_test_profile:
		# The expanded formal map cannot run an unbounded whole-world A* fallback
		# for one hungry actor. Search progressively reachable local resources;
		# a later biology turn may retry after occupancy or stock changes.
		for radius in [16,40]:
			var local:=nearest_search(a,kind,needs_stock,radius,query_context)
			if not local.is_empty(): return local
		if expanded_formal_kanto: return {}
	return nearest_search(a,kind,needs_stock,-1,query_context)

func nearest_search(a:Dictionary,kind:String,needs_stock:bool,limit:int,query_context:Dictionary={}) -> Dictionary:
	if not self.get_meta("detailed_perf",false):
		return _perf_impl_nearest_search(a, kind, needs_stock, limit, query_context)
	var t:=Time.get_ticks_usec()
	var result:Dictionary=_perf_impl_nearest_search(a, kind, needs_stock, limit, query_context)
	self.perf_add("detail_nearest_search",t)
	return result
func _perf_impl_nearest_search(a:Dictionary,kind:String,needs_stock:bool,limit:int,query_context:Dictionary={})->Dictionary:
	var fly:bool=Profiles.flies(a); var start:=pos(a.cell)
	# Reuse derived occupancy only for one stable, read-only decision.
	# Default arguments create a fresh context per request; caller may share
	# across the resource choices in a single leisure scoring pass.
	if not expanded_formal_kanto or query_context.get("uid","")!=a.uid:
		query_context.clear()
		query_context.uid=a.uid
	var search_ids:Array=indexed_resource_ids(kind,start,limit)
	if kind=="water" and limit>=0 and totals.get("regional_water_v2",false):
		var local_owners:Dictionary={}
		for bank in indexed_banks(start,limit+maxi(4,Motor.Contact.shore_margin(a))):
			for rid in Entities.Basins.bank_owners(self,bank):local_owners[rid]=true
		# A merged river's owner anchor can be hundreds of tiles away from a
		# drinkable local bank. The bank topology, not the anchor index, is
		# authoritative for the candidate owners of a local water query.
		search_ids=local_owners.keys();search_ids.sort()
	var pending:Dictionary=a.get("space_destination",{})
	if expanded_formal_kanto and get_meta("exact_lazy_resource_mask",true) and not (spatial_motion_enabled and fly and not pending.is_empty() and int(pending.until)>minute and resources.get(pending.resource,{}).get("kind")==kind):
		var possible:=false
		for id in search_ids:
			var r:Dictionary=resources[id]
			if r.kind==kind and (not needs_stock or int(r.stock)>0) and (r.kind!="leaf" or str(r.get("carrier",""))=="") and (limit<0 or kind=="water" or distance(start,pos(r.cell))<=limit+4):
				possible=true;break
		if not possible:
			resource_query_rows+=search_ids.size()
			return {}
	if not query_context.has("blocked"):
		var admission:Dictionary={}
		if spatial_motion_enabled and not fly:
			admission=SpatialMotion.admission_view(self,a,true)
			if not admission.is_empty():query_context.admission=admission
		var mask:Dictionary=admission.blockers.duplicate() if admission.has("blockers") else ground_blockers(a.uid) if not fly or EXPERIMENTAL_FLIGHT_SPACE else {}
		if spatial_motion_enabled and not fly: mask.merge(SpatialMotion.ground_mask(self,a,true,Rect2i(),query_context),true)
		query_context.blocked=mask
		var landing:Dictionary=SpatialMotion.ground_mask(self,a,true,Rect2i(),query_context) if spatial_motion_enabled and fly else {}
		var reserved:Dictionary={}
		if spatial_motion_enabled and fly:
			reserved=SpatialMotion.destination_mask(self,a)
			landing.merge(reserved,true)
		query_context.landing=landing;query_context.reserved=reserved
	var blocked:Dictionary=query_context.blocked
	var landing_blocked:Dictionary=query_context.landing
	var reservations:Dictionary=query_context.reserved
	var candidates:Array=[]
	var intent:Dictionary=a.get("space_destination",{})
	if spatial_motion_enabled and fly and not intent.is_empty() and int(intent.until)>minute and resources.has(intent.resource):
		var reserved:Dictionary=resources[intent.resource]
		var goal:=pos(intent.goal)
		# A valid reservation survives a passing flyer's projection. The
		# actual landing still requires a clear swept volume. If no progress
		# occurs before expiry, the next search picks a different site.
		if reserved.kind==kind and (not needs_stock or reserved.stock>0) and resource_cell_contains(a,reserved,fly,goal,query_context) and walkable(goal) and goal!=player_obstacle and not reservations.has(key(goal)) and (start==goal or not route(start,goal,fly,blocked).is_empty()) and (not continuous_space_enabled or kind!="water" or (not Motor.Contact.search_water_site(self,a,goal,query_context).is_empty() and not (a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==goal and minute<int(a.get("space_goal_retry",0))))):
			return {"id":reserved.id,"goal":goal,"distance":distance(start,goal)}
	resource_query_rows+=search_ids.size()
	var rejects:=FoodSearch.rejection_index(self,a)
	for id in search_ids:
		var r:Dictionary=resources[id]
		if r.kind!=kind or (needs_stock and int(r.stock)<=0) or (r.kind=="leaf" and str(r.get("carrier",""))!=""): continue
		if kind=="grass" and needs_stock and (r.get("environment",{}).get("health",100)<15 or r.get("environment",{}).get("last_work",-1)==minute):continue
		if limit>=0 and kind!="water" and distance(start,pos(r.cell))>limit+4: continue
		if kind=="tree" and r.occupants.size()>=Entities.tree_slots(r) and a.uid not in r.occupants: continue
		if spatial_motion_enabled and kind=="tree" and a.attached!=id and Courtship.tree_reserved(self,id,a.uid,query_context): continue
		if spatial_motion_enabled and kind=="tree":
			if a.get("space_rejected_tree","")==id and minute<int(a.get("space_tree_retry",0)): continue
		var best:=Vector2i(-1,-1); var length:=99999
		for p in resource_cells(a,r,fly,limit,query_context):
			if limit>=0 and distance(start,p)>limit: continue
			if FoodSearch.indexed_rejected(rejects,id,p):continue
			if continuous_space_enabled and kind in ["water","flower","seed","grass","tree","shrub","berry"] and a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==p and minute<int(a.get("space_goal_retry",0)): continue
			if continuous_space_enabled and kind=="water":
				if Motor.Contact.search_water_site(self,a,p,query_context).get("water_id","")!=r.id: continue
				if a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==p and minute<int(a.get("space_goal_retry",0)): continue
			if p==player_obstacle or (p!=start and blocked.has(key(p))): continue
			if EXPERIMENTAL_FLIGHT_SPACE and fly and not walkable(p): continue
			if spatial_motion_enabled and fly and kind!="tree" and (not walkable(p) or landing_blocked.has(key(p))): continue
			if spatial_motion_enabled and fly and not intent.is_empty() and intent.resource==id and int(intent.until)<=minute and p==pos(intent.goal): continue
			if spatial_motion_enabled and fly and a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==p and minute<int(a.get("space_goal_retry",0)): continue
			var n:=distance(start,p)
			if size_variation_enabled and kind in ["tree","water","seed","flower","grass"] and (not fly or kind=="water" and a.thirst>=75):
				candidates.append({"id":id,"goal":p,"distance":n}); continue
			if n<length and (kind!="tree" or walkable(p,false)): length=n; best=p
		if kind=="flower" and a.last_flower==id: length+=4
		if best.x>=0: candidates.append({"id":id,"goal":best,"distance":length})
	var rank:Dictionary={};var food_values:Dictionary={}
	var value_food:bool=kind in ["seed","grass","tree","flower"] and needs_stock and a.hunger>=40
	var per:float=3.0 if kind in ["grass","tree"] else 8.0
	var intake:float=Profiles.Size.food_demand(a,Profiles.get_profile(a)) if value_food else 1.0
	if get_meta("exact_search_contact_cache",true):
		for c in candidates:
			var cost:float=float(c.distance)+Competition.avoidance_cost(self,a,c.id,c.goal)+Defense.risk_cost(self,a,c.goal)
			if value_food:
				if not food_values.has(c.id):food_values[c.id]=float(resources[c.id].stock)*per*Profiles.Size.FOOD_UNIT_FACTOR/intake
				var available:float=food_values[c.id]
				cost=cost/(1.0+minf(40.0,available)*0.08)+maxf(0.0,8.0-available)*0.4
			rank[str(c.id)+":"+key(c.goal)]=cost
	candidates.sort_custom(func(x,y):
		var dx:float=float(rank[str(x.id)+":"+key(x.goal)]) if not rank.is_empty() else int(x.distance)+Competition.avoidance_cost(self,a,x.id,x.goal)
		var dy:float=float(rank[str(y.id)+":"+key(y.goal)]) if not rank.is_empty() else int(y.distance)+Competition.avoidance_cost(self,a,y.id,y.goal)
		if dx!=dy: return dx<dy
		if x.id!=y.id: return x.id<y.id
		if size_variation_enabled and kind=="water" and not fly: return x.goal.y<y.goal.y if x.goal.y!=y.goal.y else x.goal.x<y.goal.x
		return key(x.goal)<key(y.goal))
	var path_attempts:=0
	var paths_per_resource:Dictionary={}
	for c in candidates:
		if continuous_space_enabled and not fly and kind in ["water","flower","seed"]:
			var site:Dictionary=Motor.Contact.search_water_site(self,a,c.goal,query_context) if kind=="water" else Motor.Contact.search_food_site(self,a,resources[c.id],c.goal,query_context)
			if site.is_empty(): continue
			var center:=Vector2(c.goal)*32.0
			var origin:=Motor.point(a) if start==c.goal else center
			var clear_contact:bool
			# One exact packed stationary-body view for this read-only decision.
			# Existing swept reservations always use the original conservative path.
			if get_meta("exact_search_contact_cache",true) and expanded_formal_kanto and native_index_enabled and native_collision_enabled and motion_grid.is_empty() and space_segments.is_empty() and not a.has("underground") and get_meta("exact_admission_context",true):
				if not query_context.has("admission"):query_context.admission=SpatialMotion.landing_context(self,a)
				var ctx:Dictionary=query_context.admission
				if not ctx.is_empty():
					var shape:=SpatialMotion.cached_shape(self,a)
					var f:=Vector3(origin.x,origin.y,0.0);var t:=Vector3(site.stand.x,site.stand.y,0.0)
					var allowed:Variant=ClassDB.class_call_static("NextGenMotionNative","permits_index",shape[1],shape[0],f,t,ctx.rows,ctx.slot)
					clear_contact=bool(allowed) and SpatialMotion.solid_clear(self,a,f,t,shape) if allowed is bool else Motor.clear(self,a,origin,site.stand)
				else:clear_contact=Motor.clear(self,a,origin,site.stand)
			else:clear_contact=Motor.clear(self,a,origin,site.stand)
			if not clear_contact:continue
		if size_variation_enabled and kind=="tree" and not fly and not SpatialMotion.branch_approach_available(self,a,resources[c.id],c.goal,query_context): continue
		if spatial_motion_enabled and kind=="tree":
			if get_meta("exact_branch_search_context",true):
				if not query_context.has("branch_available"):query_context.branch_available={}
				if not query_context.branch_available.has(c.id):query_context.branch_available[c.id]=SpatialMotion.branch_available(self,a,resources[c.id],query_context)
				if not query_context.branch_available[c.id]:continue
			elif not SpatialMotion.branch_available(self,a,resources[c.id]):continue
		if expanded_formal_kanto:
			var urgent:bool=(kind=="water" and a.thirst>=75) or (kind in ["tree","grass","flower","seed"] and a.hunger>=75)
			var broad_shore:bool=kind=="water" and float(SpatialMotion.volume(a).x)>12.0
			if int(paths_per_resource.get(c.id,0))>=(6 if urgent or broad_shore else 2): continue
			if path_attempts>=(24 if urgent or broad_shore else 12): break
			paths_per_resource[c.id]=int(paths_per_resource.get(c.id,0))+1
			path_attempts+=1
		var path:=route(start,c.goal,fly,blocked)
		if start==c.goal or not path.is_empty():
			if expanded_formal_kanto and get_meta("exact_immediate_route_reuse",true) and not fly and a.attached=="":
				query_context.route_plan={"uid":a.uid,"minute":minute,"start":start,"goal":c.goal,"id":c.id,"path":path,"blocked":blocked}
			return c
	return {}

func approach(a:Dictionary,target:Dictionary,activity:String,query:Dictionary={}) -> bool:
	if not self.get_meta("detailed_perf",false):
		return _perf_impl_approach(a, target, activity, query)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_approach(a, target, activity, query)
	self.perf_add("detail_approach",t)
	return result
func _perf_impl_approach(a:Dictionary,target:Dictionary,activity:String,query:Dictionary={})->bool:
	if a.has("underground") or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): return false
	journey_paths.erase(a.uid)
	var reached:=_approach_step(a,target,activity,query)
	# A living resource journey retains its destination between physical
	# edges. Biology still ticks once per five minutes; only navigation
	# continues here. No resource consumption or extra AI turns.
	if not reached and Motor.ordinary_space(self,a) and not FoodSearch.pending(a) and (a.hunger>=30 or a.thirst>=48) and a.attached=="" and not target.is_empty() and resources.has(target.get("id","")) and resources[target.id].kind in ["tree","flower","water","grass","shrub","seed","berry"]:
		FoodSearch.fail_contact(self,a,target.id,target.goal,"approach_no_motion")
	if not reached and Motor.ordinary_space(self,a) and a.leisure_id=="" and a.courtship.is_empty() and a.play_partner=="" and duel_of(a.uid)=="" and not Tribes.on_duty(self,a.uid) and not target.is_empty() and activity in ["crawl","fly"] and resources.has(target.id) and resources[target.id].kind in ["tree","flower","water","grass","shrub","seed","dust"]:
		var job:Dictionary=a.get("rt_walk",a.get("rt_space",{}))
		if not job.is_empty():
			job.journey={"resource":target.id,"goal":xy(target.goal),"action":activity}
	return reached

func continue_journey(a:Dictionary,job:Dictionary)->void:
	if not self.get_meta("detailed_perf",false):
		_perf_impl_continue_journey(a, job)
		return
	var t:=Time.get_ticks_usec()
	_perf_impl_continue_journey(a, job)
	self.perf_add("detail_continue_journey",t)
func _perf_impl_continue_journey(a:Dictionary,job:Dictionary)->void:
	if job.has("human_goal") and a.species_id=="HUMAN":
		HumanNPC.continue_move(self,a,job);return
	# A goal addressed to the current trainer is a continuous movement
	# intent, just like a resource journey. Re-evaluate at a committed
	# edge, with the same needs, danger, ownership and movement gates.
	# Do not wait an entire biological tick between individual steps.
	if a.get("custody","")=="trainer" and a.get("target","")!="" and a.target==a.get("trainer_id","") and not job.get("returning",false) and job.get("activity",job.get("action","")) in ["crawl","fly","hover","swim","land"]:
		if Experience.attention_tick(self,a) or Experience.excursion_tick(self,a):return
		if not Trainer.goal_tick(self,a):
			if a.target==a.trainer_id:a.target=""
		return
	if a.get("custody","")=="wild" and not a.get("partner_story",{}).is_empty() and Trainer.trainer_id(str(a.get("target",""))) and job.get("activity",job.get("action","")) in ["crawl","fly","hover","land"]:
		if not Experience.attention_tick(self,a):a.target=""
		return
	if expanded_formal_kanto and Profiles.aquatic_resident(a) and job.get("activity","")=="swim" and resources.get(a.target,{}).get("kind","")=="aquatic" and not Defense.active(a) and not a.has("bird_hunt") and duel_of(a.uid)=="":
		Entities.More.forage_water(self,a)
		return
	if expanded_formal_kanto and job.has("forage_goal"):
		FoodSearch.continue_search(self,a,job)
		return
	if expanded_formal_kanto and a.courtship.get("mode","")=="kanto" and a.target==a.courtship.tree and not Defense.active(a) and duel_of(a.uid)=="" and not job.get("returning",false):
		Courtship.approach_slot(self,a)
		return
	if expanded_formal_kanto and not a.has("bird_hunt") and a.hunger>=25 and a.energy>=8 and not Defense.active(a) and duel_of(a.uid)=="" and animals.get(a.target,{}).has("meat") and job.get("activity",job.get("action","")) in ["crawl","fly","land","swim"] and not job.get("returning",false):
		# Only a committed motor arrival can advance an existing carcass job.
		# Meat.forage still checks freshness, reach, ownership and real debit.
		Meat.forage(self,a)
		return
	if expanded_formal_kanto and a.has("bird_hunt") and a.target==a.bird_hunt.prey and job.get("activity","")=="chase":
		Birds.chase_edge(self,a)
		return
	if expanded_formal_kanto and a.has("bird_hunt") and a.target==a.bird_hunt.prey and Profiles.flies(a) and not a.bird_hunt.caught and job.get("action","") in ["fly","land"] and not job.get("returning",false):
		# Real flight completion is an opportunity to pursue the same target,
		# not to reroll a hunt or award a free attack.
		var prey:Dictionary=animals.get(a.bird_hunt.prey,{})
		if not prey.is_empty() and prey.alive and a.energy>=35 and a.thirst<80 and Birds.Life.seen(self,a,prey,320.0):
			Birds.hunt_tick(self,a)
		return
	var j:Dictionary=job.get("journey",{})
	if j.is_empty() or not Motor.ordinary_space(self,a) or not resources.has(j.resource) or a.target!=j.resource: return
	var r:Dictionary=resources[j.resource]
	# Resource journeys can chain several physical segments before the
	# next biological tick. Reconsider at a committed edge, never teleport.
	if expanded_formal_kanto and not Defense.active(a) and duel_of(a.uid)=="" and not Profiles.aquatic_resident(a):
		var water_first:bool=FoodSearch.water_first(self,a)
		var needs_water:bool=a.thirst>=75 and (a.hunger<75 or water_first)
		var needs_food:bool=a.hunger>=75 and (a.thirst<75 or not water_first)
		if (needs_water and r.kind!="water") or (needs_food and r.kind in ["water","dust"]):
			journey_paths.erase(a.uid);SpatialMotion.release(a)
			a.target="";return
	if r.kind in ["water","flower","seed","grass","tree"] and r.stock<=0:
		FoodSearch.fail_contact(self,a,j.resource,pos(j.goal),"depleted");return
	var grazing:bool=environment_enabled and r.kind=="grass" and Profiles.capability(a,"grazes") and a.hunger>=20 and not Defense.active(a)
	if r.kind in ["grass","shrub","reed","moss","litter"] and not grazing and (a.get("defense",{}).get("refuge","")!=r.id or Defense.claimed(self,r.id,a.uid)): return
	if environment_enabled and not Profiles.flies(a) and a.energy<8: return
	# Reuse a paid route only while its existing resource job remains valid.
	# Each edge still passes the authoritative queue_ground swept check.
	var cached:Dictionary=journey_paths.get(a.uid,{})
	if expanded_formal_kanto and persistent_path_enabled and not cached.is_empty() and not Profiles.flies(a) and not Profiles.aquatic_resident(a) and a.attached=="" and duel_of(a.uid)=="" and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and cached.resource==j.resource and cached.goal==j.goal and cached.source==r.cell and cached.action==j.action:
		if advance_route(a,cached,j.action,true):
			a.rt_walk.journey=j.duplicate(true)
			path_cursor_hits+=1
			totals.continuous_route_links=int(totals.get("continuous_route_links",0))+1
			return
	journey_paths.erase(a.uid)
	var reached:=approach(a,{"id":j.resource,"goal":pos(j.goal)},j.action)
	if reached and r.kind=="tree" and environment_enabled and Entities.Thermal.weather_risk(self,a):
		# Only the explicit refuge expedition may take over this tree trip.
		for e in recent_events("weather_escape_started"):
			if e.uid==a.uid and e.data.get("resource","")==r.id and minute-int(e.minute)<60:
				if attach(a,r.id):a.activity="rest"
				break
	if a.has("rt_walk") or a.has("rt_space"):
		totals.continuous_route_links=int(totals.get("continuous_route_links",0))+1

func valid_journey(a:Dictionary,rs:Dictionary)->bool:
	for field in ["rt_walk","rt_space"]:
		var job:Dictionary=a.get(field,{})
		if job.has("human_goal") or job.has("human_need"):
			if field!="rt_walk" or a.species_id!="HUMAN" or not FoodSearch.valid_cell(self,job.get("human_goal")) or job.get("human_need") not in ["","food","water"] or job.has("journey") or job.has("forage_goal") or job.has("point_goal") or job.get("activity") not in ["crawl","swim"]:return false
		if job.has("forage_goal"):
			var search:Dictionary=a.get("forage_search",{})
			if not FoodSearch.valid_cell(self,job.forage_goal) or not FoodSearch.valid_cell(self,search.get("goal")) or pos(search.goal)!=pos(job.forage_goal) or job.has("journey") or a.target!="" or (field=="rt_walk" and job.get("activity","") not in ["crawl","game_search","swim"]) or (field=="rt_space" and job.get("action","") not in ["fly","hover","swim","rock_climb"]):return false
		if not job.has("journey"): continue
		var j:Variant=job.journey
		if not j is Dictionary or not j.get("resource") is String or not rs.has(j.resource) or j.resource!=a.target or j.get("action") not in ["crawl","fly"] or not j.get("goal") is Array or j.goal.size()!=2: return false
		if not Combat.integral(j.goal[0]) or not Combat.integral(j.goal[1]) or not inside(pos(j.goal)): return false
		var r:Dictionary=rs[j.resource]
		var grazing:bool=environment_enabled and r.kind=="grass" and Profiles.capability(a,"grazes") and a.hunger>=20 and not Defense.active(a)
		if r.kind not in ["tree","flower","water","grass","shrub","seed","dust","reed","moss","litter"] or (r.kind in ["grass","shrub","reed","moss","litter"] and ((pos(j.goal)!=pos(r.cell) and not (grazing and distance(pos(j.goal),pos(r.cell))<=1)) or (not grazing and a.get("defense",{}).get("refuge","")!=r.id))) or (r.kind=="dust" and pos(j.goal)!=pos(r.cell)): return false
		if r.kind=="tree" and distance(pos(j.goal),pos(r.cell))!=1: return false
		if r.kind in ["flower","seed"] and distance(pos(j.goal),pos(r.cell))>1 and Motor.Contact.food_site(self,a,r,pos(j.goal)).is_empty(): return false
		if j.action!=("fly" if Profiles.flies(a) else "crawl"): return false
	return true

func _approach_step(a:Dictionary,target:Dictionary,activity:String,query:Dictionary={}) -> bool:
	if a.has("rt_walk") or a.has("rt_space"): return false
	if target.is_empty():
		if spatial_motion_enabled: SpatialMotion.release(a)
		if spatial_motion_enabled and a.attached!="" and (a.hunger>=45 or a.thirst>=60):
			# A full or inaccessible resource must not prevent leaving a
			# perch. Free the branch via a real legal departure, then replan.
			if Profiles.flies(a): SpatialMotion.step(self,a,pos(a.cell),pos(a.cell),"fly")
			else: SpatialMotion.descend_branch(self,a)
			return false
		a.target=""; a.activity="search_failed"; return false
	a.target=target.id
	var start:=pos(a.cell); var goal:Vector2i=target.goal
	# Near-ground foraging uses the actual walking motor, not takeoff for
	# every single seed. The same route resumes after each committed edge.
	if continuous_ground_enabled and Profiles.bird(a) and Defense.grounded(a) and Motor.ordinary_space(self,a) and resources.get(target.id,{}).get("kind") in ["seed","dust"] and distance(start,goal)<=3:
		var path:=route(start,goal,false,ground_blockers(a.uid))
		if not path.is_empty() and Motor.queue_ground(self,a,path[0],"crawl"): return false
	if spatial_motion_enabled and Profiles.flies(a):
		if SpatialMotion.airborne(a) and resources.has(target.id) and resources[target.id].kind in ["water","flower"] and a.leisure_id=="" and a.courtship.is_empty() and duel_of(a.uid)=="":
			var urgent:bool=(resources[target.id].kind=="water" and a.thirst>=78) or (resources[target.id].kind=="flower" and a.hunger>=75)
			if urgent and (distance(start,goal)<=6 or int(a.get("space_wait",0))>0) and SpatialMotion.landing_route(self,a,resources[target.id]): return false
		if resources.has(target.id) and resources[target.id].kind in ["flower","water"] and activity=="fly" and a.leisure_id=="" and a.courtship.is_empty() and duel_of(a.uid)=="":
			SpatialMotion.claim(self,a,target)
		else: SpatialMotion.release(a)
		if int(a.get("space_wait",0))>=4:
			a.space_rejected_goal=xy(goal); a.space_goal_retry=minute+30
			SpatialMotion.release(a); a.space_wait=0
	if start==goal:
		if a.has("rt_position"):
			if continuous_ground_enabled:
				Motor.queue_ground(self,a,goal,"crawl"); return false
			var from:=SpatialMotion.location(self,a,start,0,false); var to:=Vector3(start.x*32,start.y*32,0)
			if space_segments.get(a.uid,{}).get("minute",-1)==minute or not SpatialMotion.permits(self,a,from,to): return false
			SpatialMotion.reserve(self,a,from,to); a.erase("rt_position"); a.activity=activity; return false
		if spatial_motion_enabled and resources.has(target.id) and resources[target.id].kind=="tree": return true
		if spatial_motion_enabled and not Profiles.flies(a) and a.attached!="" and (not resources.has(target.id) or resources[target.id].kind!="tree"):
			SpatialMotion.descend_branch(self,a); return false
		return SpatialMotion.arrive(self,a,goal,bool(target.get("keep_air",false))) if spatial_motion_enabled else true
	if spatial_motion_enabled and not Profiles.flies(a) and a.attached!="":
		SpatialMotion.descend_branch(self,a); return false
	if not spatial_motion_enabled or not Profiles.flies(a): detach(a)
	var fly:bool=Profiles.flies(a);var blocked:Dictionary={};var path:Array[Vector2i]=[]
	var admission:Dictionary={}
	var local_query:Dictionary={"uid":a.uid}
	if spatial_motion_enabled and not fly and get_meta("exact_shared_admission",true):
		if query.get("uid","")==a.uid and query.has("admission") and space_segments.is_empty() and not a.has("underground"):
			admission=query.admission
		else:admission=SpatialMotion.admission_view(self,a,true)
		if not admission.is_empty():local_query.admission=admission
	# A resource decision and its immediate admission are one read-only
	# transaction. Only explicit caller-owned local contexts can be reused.
	var plan:Dictionary=query.get("route_plan",{})
	if get_meta("exact_immediate_route_reuse",true) and not fly and not plan.is_empty() and plan.uid==a.uid and plan.minute==minute and plan.start==start and plan.goal==goal and plan.id==target.id:
		blocked=plan.blocked.duplicate();path.assign(plan.path);immediate_route_reuses+=1
	else:
		blocked=admission.blockers.duplicate() if admission.has("blockers") else ground_blockers(a.uid) if not fly else {}
		if spatial_motion_enabled and not fly:blocked.merge(SpatialMotion.ground_mask(self,a,true,Rect2i(),local_query),true)
		path=route(start,goal,fly,blocked)
	if not fly and activity=="crawl" and not target.get("strict_route",false) and Motor.terrain_shortcut(self,a,goal,path,blocked): return false
	if path.is_empty(): a.activity="search_failed"; return false
	var to:=path[0]; var delta:=to-start
	if spatial_motion_enabled and fly:
		var motion:=SpatialMotion.step(self,a,goal,to,activity,bool(target.get("strict_route",false)),int(target.get("requested_band",-1)))
		if motion.is_empty() or motion.p==start: return false
		if motion.get("branch_exit",false): return false
		to=motion.p; delta=to-start
	elif spatial_motion_enabled:
		if space_segments.get(a.uid,{}).get("minute",-1)==minute: return false
		var from:Vector3=SpatialMotion.location(self,a,start,0,false)
		var dest:Vector3=SpatialMotion.location(self,a,to,0,false)
		if not SpatialMotion.permits(self,a,from,dest,admission if not admission.is_empty() else null):
			if not size_variation_enabled or bool(target.get("strict_route",false)): return false
			# A legal endpoint does not imply a legal swept edge. Remember the
			# blocked first cell briefly and take a real alternate route, instead
			# of retrying the identical edge for hours while starving/thirsty.
			a.space_ground_reject=xy(to); a.space_ground_retry=minute+30
			blocked[key(to)]=true
			var best:=Vector2i(-1,-1); var cost:=99999
			var context:Variant=admission if not admission.is_empty() else SpatialMotion.sweep_context(self,a)
			for d in DIRS:
				var p:=start+d
				if not walkable(p) or blocked.has(key(p)) or p==player_obstacle: continue
				var candidate:=SpatialMotion.location(self,a,p,0,false)
				if not SpatialMotion.permits(self,a,from,candidate,context): continue
				var avoid:=blocked.duplicate(); avoid[key(start)]=true
				var tail:=route(p,goal,false,avoid)
				if p!=goal and tail.is_empty(): continue
				if tail.size()<cost: best=p; cost=tail.size()
			if best.x<0: a.activity="search_failed"; return false
			to=best; delta=to-start; dest=SpatialMotion.location(self,a,to,0,false)
			totals.ground_sweep_detours=int(totals.get("ground_sweep_detours",0))+1
		if continuous_ground_enabled:
			if Profiles.hovers(a) and continuous_space_enabled and Motor.queue_space(self,a,dest,to,0,false,"hover"): return false
			var queued:bool=Motor.queue_ground(self,a,to,activity,admission)
			if queued and expanded_formal_kanto and persistent_path_enabled and not Profiles.aquatic_resident(a) and not Profiles.flies(a) and activity=="crawl" and resources.has(target.id) and not path.is_empty() and path[0]==to and path.size()>1:
				remember_route(a,Array(path),{"resource":target.id,"source":resources[target.id].cell.duplicate(),"goal":xy(goal),"action":activity})
			return false
		SpatialMotion.reserve(self,a,from,dest)
	if EXPERIMENTAL_FLIGHT_SPACE and fly:
		var level:=Flight.preferred(self,a,to)
		if level<0 or level>=2:
			# Try a real neighbouring route around the crowded airspace, not
			# a visual displacement from the committed world position.
			var best:=level; var alternative:=to
			var score:float=99999.0 if level<0 else float(distance(to,goal))+level*1.5
			for d in DIRS:
				var p:=start+d
				if not walkable(p,true): continue
				var candidate:=Flight.preferred(self,a,p)
				var cost:float=float(distance(p,goal))+candidate*1.5
				if candidate<0 or cost>=score or distance(p,goal)>distance(start,goal)+1: continue
				best=candidate; alternative=p; score=cost
			if best<0: a.activity="fly"; return false
			to=alternative; delta=to-start; level=best
		if level!=int(a.get("flight_level",0)): totals.flight_level_changes=int(totals.get("flight_level_changes",0))+1
		a.flight_level=level
	a.cell=xy(to); a.erase("rt_position"); a.direction=2 if delta.y>0 else 8 if delta.y<0 else 6 if delta.x>0 else 4
	a.activity="seek_play" if spatial_motion_enabled and fly and not SpatialMotion.airborne(a) else activity
	totals.steps+=1
	Entities.step(self,a)
	if region_id(start)!=region_id(to):
		totals.region_crossings=int(totals.get("region_crossings",0))+1
		event("region_crossed",a.uid,{"from":region_id(start),"to":region_id(to),"cell":xy(to)})
	return false

func eat(a:Dictionary,kind:String,selected:Dictionary={},allow_search:bool=true) -> void:
	if not self.get_meta("detailed_perf",false):
		_perf_impl_eat(a, kind, selected, allow_search)
		return
	var t:=Time.get_ticks_usec()
	_perf_impl_eat(a, kind, selected, allow_search)
	self.perf_add("detail_eat",t)
func _perf_impl_eat(a:Dictionary,kind:String,selected:Dictionary={},allow_search:bool=true)->void:
	if not a.has("uid") or not animals.has(a.uid) or not is_same(animals[a.uid],a) or not Profiles.mobile(a): return
	var profile:Dictionary=Profiles.get_profile(a)
	if kind=="grass":
		if Profiles.grass_nutrition(a)<=0.0: return
	elif kind not in ["tree","seed","flower"] or profile.get("diet","")!=kind: return
	if not selected.is_empty():
		if not selected.has("id") or not selected.has("goal") or not resources.has(selected.id): return
		if resources[selected.id].get("kind","")!=kind or not resource_cell_contains(a,resources[selected.id],Profiles.flies(a),selected.goal): return
	if kind=="grass":
		var query:Dictionary={}
		var grass:Dictionary=nearest(a,"grass",true,query) if selected.is_empty() else selected
		if grass.is_empty():
			if allow_search and selected.is_empty() and a.hunger>=45: FoodSearch.seek(self,a)
			return
		if Entities.reachable(self,a,resources[grass.id]) and Entities.graze_contact(self,a,resources[grass.id],Motor.point(a)):
			if Entities.work(self,a,resources[grass.id],"graze"):return
		if approach(a,grass,"crawl",query):
			if Entities.work(self,a,resources[grass.id],"graze"):return
		if not a.has("rt_walk") and not a.has("rt_space"):
			a.space_rejected_goal=xy(grass.goal);a.space_goal_retry=minute+30
			if allow_search and selected.is_empty() and a.hunger>=45:FoodSearch.seek(self,a)
		return
	var query:Dictionary={}
	var t:=nearest(a,kind,true,query) if selected.is_empty() else selected
	# Seed-eaters also forage actual ripe fruit when no nearby seed is
	# reachable. Respect explicit selected resources and physical contact.
	if kind=="seed" and selected.is_empty() and environment_enabled and a.hunger>=40 and (t.is_empty() or int(t.get("distance",999))>3) and SpecialFood.ready(self,a):
		if SpecialFood.fruit(self,a,t):return
	if t.is_empty():
		if allow_search and selected.is_empty() and a.hunger>=45: FoodSearch.seek(self,a)
		return
	var site:Dictionary={}
	if continuous_space_enabled and kind in ["flower","seed"] and not t.is_empty(): site=Motor.Contact.food_site(self,a,resources[t.id],t.goal)
	var reached:bool=not site.is_empty() and not a.has("rt_space") and not a.has("rt_walk") and not a.has("rt_air") and a.attached=="" and not SpatialMotion.airborne(a) and Motor.point(a).distance_to(site.stand)<0.01 and pos(a.cell)==t.goal
	if not reached:
		if not approach(a,t,"fly" if Profiles.flies(a) else "crawl",query): return
		if continuous_space_enabled and kind in ["flower","seed"]:
			if site.is_empty():
				FoodSearch.fail_contact(self,a,t.id,t.goal,"no_food_contact");return
			if not Motor.queue_food(self,a,site):
				a.space_rejected_goal=xy(t.goal); a.space_goal_retry=minute+30; FoodSearch.fail_contact(self,a,t.id,t.goal,"mouth_contact_blocked")
			return
	var r:Dictionary=resources[t.id]
	var look:=pos(r.cell)-pos(a.cell)
	if reached: a.direction=int(site.direction)
	elif look!=Vector2i.ZERO: a.direction=6 if absi(look.x)>absi(look.y) and look.x>0 else 4 if absi(look.x)>absi(look.y) else 2 if look.y>0 else 8
	if int(r.stock)<=0: return
	if kind=="tree":
		if not attach(a,str(r.id)):
			if a.has("rt_space"): return
			if spatial_motion_enabled:
				a.space_rejected_tree=r.id; a.space_tree_retry=minute+30
			FoodSearch.fail_contact(self,a,r.id,t.goal,"branch_contact_blocked"); return
	var amount:=SpecialFood.ordinary_debit(self,a,r,kind)
	if amount<=0:return
	var details:Dictionary={"resource":r.id,"amount":amount}
	if reached: details.contact=Motor.pack(site.edge); details.stand=Motor.pack(site.stand)
	if kind=="tree" and continuous_space_enabled: details.branch=branch_slot(a); details.position=Motor.pack3(Motor.point3(self,a))
	event(a.activity,a.uid,details)
	if spatial_motion_enabled: SpatialMotion.release(a)

func drink(a:Dictionary,selected:Dictionary={},allow_search:bool=true) -> void:
	if not self.get_meta("detailed_perf",false):
		_perf_impl_drink(a, selected, allow_search)
		return
	var t:=Time.get_ticks_usec()
	_perf_impl_drink(a, selected, allow_search)
	self.perf_add("detail_drink",t)
func _perf_impl_drink(a:Dictionary,selected:Dictionary={},allow_search:bool=true)->void:
	if not a.has("uid") or not animals.has(a.uid) or not is_same(animals[a.uid],a) or not Profiles.mobile(a): return
	if not selected.is_empty():
		if not selected.has("id") or not selected.has("goal") or not resources.has(selected.id): return
		if resources[selected.id].get("kind","")!="water" or not resource_cell_contains(a,resources[selected.id],Profiles.flies(a),selected.goal): return
	if Profiles.aquatic_resident(a):
		var wet:Vector2i=pos(a.cell)
		if not Entities.liquid_at(self,wet) or not Entities.Basins.supports(self,a,wet) or a.has("rt_walk") or a.has("rt_space"): return
		var pond:Dictionary=Entities.Basins.at(self,wet)
		if pond.is_empty():return
		var water_amount:int=SpecialFood.water_debit(self,a,pond)
		if water_amount<=0: return
		a.activity="drink"; event("drink",a.uid,{"resource":pond.id,"amount":water_amount,"contact":Motor.pack(Motor.point(a))})
		Realtime.Program.Energy.environment(self,a,"WATER",water_amount)
		return
	if selected.is_empty() and Entities.Buildings.animal_supply(self,a,true,not allow_search):return
	var query:Dictionary={}
	var t:=nearest(a,"water",true,query) if selected.is_empty() else selected
	if t.is_empty():
		if selected.is_empty() and a.thirst>=60:
			if expanded_formal_kanto and a.thirst>=75 and a.energy>=3 and Defense.grounded(a) and minute%15==0 and urgent_ground_supply(a,"water"):return
			if allow_search:FoodSearch.seek(self,a)
		return
	var site:Dictionary={}
	if continuous_space_enabled and not t.is_empty(): site=Motor.Contact.water_site(self,a,t.goal,water_cells)
	if not site.is_empty() and site.get("water_id","")!=t.id:
		a.space_rejected_goal=xy(t.goal);a.space_goal_retry=minute+30
		return
	var reached:bool=continuous_space_enabled and not site.is_empty() and not a.has("rt_space") and not a.has("rt_walk") and a.attached=="" and not SpatialMotion.airborne(a) and Motor.point(a).distance_to(site.stand)<0.01 and pos(a.cell)==t.goal
	if not reached:
		if not approach(a,t,"fly" if Profiles.flies(a) else "crawl",query): return
		if continuous_space_enabled:
			if site.is_empty(): return
			if not Motor.queue_drink(self,a,site):
				a.space_rejected_goal=xy(t.goal); a.space_goal_retry=minute+30; SpatialMotion.release(a)
			return
	var profile:Dictionary=Profiles.get_profile(a)
	var r:Dictionary=resources[t.id]
	if not reached and not DIRS.any(func(d):return Entities.potable_at(self,pos(a.cell)+d)): return
	var amount:=SpecialFood.water_debit(self,a,r)
	if amount<=0: return
	if reached: a.direction=int(site.direction)
	else:
		for d in DIRS:
			if Entities.potable_at(self,pos(a.cell)+d):
				a.direction=2 if d.y>0 else 8 if d.y<0 else 6 if d.x>0 else 4
				break
	detach(a)
	var details:Dictionary={"resource":r.id,"amount":amount}
	if reached: details.contact=Motor.pack(site.edge); details.stand=Motor.pack(site.stand)
	event("drink",a.uid,details)
	Realtime.Program.Energy.environment(self,a,"WATER",amount)
	if spatial_motion_enabled: SpatialMotion.release(a)

func shelter(a:Dictionary,activity:String) -> void:
	if not self.get_meta("detailed_perf",false):
		_perf_impl_shelter(a, activity)
		return
	var t:=Time.get_ticks_usec()
	_perf_impl_shelter(a, activity)
	self.perf_add("detail_shelter",t)
func _perf_impl_shelter(a:Dictionary,activity:String)->void:
	if activity in ["sleep","rest"] and Entities.Buildings.animal_rest(self,a,activity):return
	if activity=="sleep" and Caves.residence(a):
		if Caves.seek_home(self,a):return
		# If no reachable fitting home exists, sleep safely on the ground,
		# never try to attach a rock serpent to a tree.
		if Defense.grounded(a):a.activity="sleep";Vitals.restore_energy(a,1.5,true)
		return
	if Profiles.get_profile(a).get("shelter","tree")=="ground" and activity=="sleep":
		if not Defense.grounded(a) or a.attached!="": return
		a.activity="sleep"; Vitals.restore_energy(a,3.0,true); return
	var query:Dictionary={}
	var t:=nearest(a,"tree",false,query)
	if not approach(a,t,"fly" if Profiles.flies(a) else "crawl",query): return
	if attach(a,str(t.id)):
		a.activity=activity
		if activity=="sleep": Vitals.restore_energy(a,3.0,true)
	elif spatial_motion_enabled:
		if a.has("rt_space"): return
		if Profiles.flies(a) and SpatialMotion.branch_reposition(self,a,resources[t.id]): return
		a.space_rejected_tree=t.id; a.space_tree_retry=minute+30
		a.activity="fly" if SpatialMotion.airborne(a) else "search_failed"

func evolve(a:Dictionary,target:String,level:int,item:String="") -> bool:
	if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("body_shape"): return false
	var before:String=a.species_id
	var debit:RefCounted=null
	var owner:String=""
	if item!="":
		# Item transitions and the actual bag debit have one owner.
		owner=str(a.get("trainer_id",""))
		if not Trainer.owned(a,owner) or not a.alive or a.is_egg or a.hp<=0 or biology_pending() or duel_of(a.uid)!="" or level!=int(a.level):return false
		if Trainer.item_evolution_target(self,a,item)!=target:return false
		debit=Trainer.bag(self,owner)
		if debit==null or debit.quantity(item)<1:return false
		if individual.catalog.get_record("items",item).get("consumable",false) and not debit.remove(item):return false
	elif kanto_test_profile:
		var legal:=false
		for edge in kanto_catalog.get("native_evolution_edges",[]):
			if edge[0]==before and edge[1]==target and edge[2]=="Level" and int(a.level)>=int(edge[3]) and level>=int(edge[3]) and level<=int(a.level):
				legal=true; break
		if not legal: return false
	if not individual.evolve(a,target,level): push_error("Invalid evolution: "+str(a.uid)); return false
	if not biological_admission_rows.is_empty():biological_admission_rows.clear()
	Realtime.Program.prune_chain(self,a)
	if a.has("skill_research") and a.skill_research.equipped and not Realtime.Program.knows(self,a,a.skill_research.recipe):
		a.skill_research.equipped=false
		event("skill_equipped",a.uid,{"recipe":a.skill_research.recipe,"equipped":false})
	Defense.clear(self,a,"evolution")
	Social.cancel(self,a)
	Leisure.remove(self,a)
	Courtship.cancel(self,a)
	a.stage_age=0; totals.evolutions+=1
	var receipt:Dictionary={"from":before,"to":target,"level":level}
	if debit!=null:
		trainers[owner].bag=debit.snapshot()
		receipt.item=item
	event("evolution",a.uid,receipt)
	return true

# Exhausted grounded birds can walk to actual food/water instead of
# accumulating critical deprivation while rebuilding a flight reserve.
var urgent_path_probes:=0
func urgent_supply_rank(x:Dictionary,y:Dictionary)->bool:
	if x.distance!=y.distance:return x.distance<y.distance
	if x.id!=y.id:return x.id<y.id
	return key(x.goal)<key(y.goal)
func urgent_supply_try(a:Dictionary,kind:String,here:Vector2i,t:Dictionary)->bool:
	if t.goal==here:
		var before:float=a.thirst if kind=="water" else a.hunger
		if kind=="water":drink(a,t)
		else:eat(a,kind,t)
		return (a.thirst if kind=="water" else a.hunger)<before or a.has("rt_walk") or a.has("rt_space")
	if Motor.queue_ground(self,a,t.path[0],"crawl"):
		a.target=t.id
		return true
	return false
func urgent_ground_supply_ordered(a:Dictionary,kind:String)->bool:
	var here:=pos(a.cell);var blocked:=ground_blockers(a.uid);var query:Dictionary={"uid":a.uid}
	blocked.merge(SpatialMotion.ground_mask(self,a,true,Rect2i(),query),true)
	var verified:Array=[]
	var previous:=-1;var radius:=8;var maximum:=map_width+map_height
	# Expand exact distance rings, not a fixed cutoff. No farther stand
	# can beat a verified path of length <= radius, including tie order.
	while previous<maximum:
		radius=mini(radius,maximum)
		var pending:Array=[]
		for id in indexed_resource_ids(kind,here,radius):
			var r:Dictionary=resources[id]
			if r.kind!=kind or r.stock<=0:continue
			if kind!="water" and distance(here,pos(r.cell))>radius+4:continue
			for goal in nearby_resource_cells(a,r,false,radius,query):
				var lower:=distance(here,goal)
				if lower<=previous or lower>radius:continue
				if not walkable(goal) or goal==player_obstacle or (goal!=here and blocked.has(key(goal))):continue
				if a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==goal and minute<int(a.get("space_goal_retry",0)):continue
				pending.append({"id":id,"goal":goal,"distance":lower})
		pending.sort_custom(urgent_supply_rank)
		for row in pending:
			verified.sort_custom(urgent_supply_rank)
			while not verified.is_empty() and int(verified[0].distance)<int(row.distance):
				if urgent_supply_try(a,kind,here,verified.pop_front()):return true
			var r:Dictionary=resources[row.id];var goal:Vector2i=row.goal
			var site:Dictionary=Motor.Contact.search_water_site(self,a,goal,query) if kind=="water" else Motor.Contact.search_food_site(self,a,r,goal,query)
			if site.is_empty():continue
			var center:=Motor.point(a) if here==goal else Vector2(goal)*32.0
			if not Motor.clear(self,a,center,site.stand):continue
			urgent_path_probes+=1
			var path:=route(here,goal,false,blocked)
			if here!=goal and (path.is_empty() or not Motor.clear(self,a,Motor.point(a),Vector2(path[0])*32.0)):continue
			verified.append({"id":row.id,"goal":goal,"distance":path.size(),"path":path})
		verified.sort_custom(urgent_supply_rank)
		while not verified.is_empty() and (int(verified[0].distance)<=radius or radius==maximum):
			if urgent_supply_try(a,kind,here,verified.pop_front()):return true
		previous=radius;radius=mini(maximum,radius*2)
	return false

func urgent_ground_supply(a:Dictionary,kind:String)->bool:
	if expanded_formal_kanto and get_meta("exact_bounded_supply",true):return urgent_ground_supply_ordered(a,kind)
	var here:=pos(a.cell); var blocked:=ground_blockers(a.uid)
	blocked.merge(SpatialMotion.ground_mask(self,a),true)
	var candidates:Array=[]
	for r in resources.values():
		if r.kind!=kind or r.stock<=0: continue
		for goal in resource_cells(a,r,false):
			if not walkable(goal) or goal==player_obstacle or (goal!=here and blocked.has(key(goal))): continue
			if a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==goal and minute<int(a.get("space_goal_retry",0)): continue
			var site:Dictionary=Motor.Contact.water_site(self,a,goal,water_cells) if kind=="water" else Motor.Contact.food_site(self,a,r,goal)
			if site.is_empty(): continue
			var center:=Motor.point(a) if here==goal else Vector2(goal)*32.0
			if not Motor.clear(self,a,center,site.stand): continue
			urgent_path_probes+=1
			var path:=route(here,goal,false,blocked)
			if here!=goal and (path.is_empty() or not Motor.clear(self,a,Motor.point(a),Vector2(path[0])*32.0)): continue
			candidates.append({"id":r.id,"goal":goal,"distance":path.size(),"path":path})
	candidates.sort_custom(func(x,y):
		if x.distance!=y.distance: return x.distance<y.distance
		if x.id!=y.id: return x.id<y.id
		return key(x.goal)<key(y.goal))
	for t in candidates:
		if t.goal==here:
			if kind=="water": drink(a,t)
			else: eat(a,kind,t)
			return true
		if Motor.queue_ground(self,a,t.path[0],"crawl"):
			a.target=t.id
			return true
	return false

func need_factor()->float:
	return 0.55 if kanto_test_profile else 1.0
func movement_energy_factor()->float:
	return 0.5 if kanto_test_profile else 1.0
func basal_energy_factor(a:Dictionary)->float:
	if not kanto_test_profile: return 1.0
	return 0.20 if a.activity in ["rest","sleep","pupa_rest"] else 0.45

func tick_animal(a:Dictionary) -> void:
	if not a.alive or Trainer.contained(a): return
	# A journey deadline is lifecycle maintenance, not an elective
	# movement choice. Rest, threat, transit and KO may skip choices.
	if a.has("region_journey"):RegionalMigration.expire(self,a)
	a.age=int(a.age)+5; a.stage_age=int(a.stage_age)+5
	if Profiles.rodent(a) and caves_enabled: Rodents.mark_scent(self,a)
	if a.has("underground"):
		Caves.tick_actor(self,a); return
	if a.is_egg:
		a.egg_steps=individual.remaining_egg_steps(a)
		if a.stage_age>=Reproduction.incubation(a):
			if spatial_motion_enabled and not SpatialMotion.stage_clear(self,a,a.species_id,false): return
			if individual.hatch(a):
				a.stage_age=0; a.activity="hatch"; a.hunger=30; totals.hatches+=1
				if Profiles.bird(a): Birds.hatched(self,a)
				Nests.release_egg(self,a)
				if not spatial_motion_enabled and not Profiles.bird(a): detach(a)
				event("hatch",a.uid)
		return
	if int(a.hp)==0:
		if Entities.surface_swimming(self,a,pos(a.cell)):
			die(a,"drowning");return
		Motor.knockout_air(self,a)
		if not a.alive: return
		Defense.clear(self,a,"knockout")
		Motor.cancel_walk(a)
		a.activity="rest"
		# Incapacitation is not death. Unattended hunger/thirst still progress.
		if Profiles.stage(a,"pupa"): a.reserve=maxf(0,float(a.reserve)-0.15)
		else:
			var rate:=CohortKernel.profile_rates(Profiles.get_profile(a),need_factor())
			rate.thirst=0.22*need_factor()
			CohortKernel.basal(a,rate,0.0)
		Vitals.ko_tick(self,a)
		return
	if a.has("caught_by"): a.erase("caught_by")
	if Profiles.aquatic_resident(a) and not Entities.liquid_at(self,pos(a.cell)):
		Vitals.harm(self,a,5.0); a.activity="stranded"; return
	if duel_of(a.uid)!="":
		# Combat owns the action for this tick, not the biological needs.
		CohortKernel.basal(a,CohortKernel.profile_rates(Profiles.get_profile(a),need_factor()),basal_energy_factor(a))
		if a.hunger>=95 or a.thirst>=95: Vitals.harm(self,a,0.4)
		return
	if Profiles.stage(a,"pupa"):
		a.activity="pupa_rest" if not Climate.daylight(self) else "pupa_sense"
		if a.attached=="": Vitals.harm(self,a,0.08)
		for other in animals.values():
			if other.uid!=a.uid and other.alive and not other.is_egg and distance(pos(a.cell),pos(other.cell))<=1 and other.activity in ["fly","crawl","climb","eat_leaf","courtship"]:
				a.activity="pupa_react"; break
		var before_reserve:float=a.reserve
		a.reserve=maxf(0,float(a.reserve)-0.15)
		Experience.nutrition(self,a,"pupal_reserve",before_reserve-float(a.reserve))
		if a.reserve<=0: Vitals.harm(self,a,0.5)
		var pupal:Dictionary=Profiles.get_profile(a)
		if (optional_due(a,15) or (minute%15==0 and Injury.needs_rest(a))) and Realtime.Recovery.selfcare(self,a): return
		if a.stage_age>=pupal.pupal_minutes and a.reserve>0 and a.hp>0 and a.level>=pupal.evolution_level:
			if not spatial_motion_enabled or SpatialMotion.stage_clear(self,a,pupal.evolution,false):
				if evolve(a,pupal.evolution,int(pupal.evolution_level)):
					a.hunger=35; a.thirst=25
					if not spatial_motion_enabled: detach(a)
					a.activity="emerge"
		if a.hp==0: Vitals.ko_tick(self,a)
		return
	var profile:Dictionary=Profiles.get_profile(a)
	if not RemoteCohorts.grouped_basal(self,a):
		CohortKernel.basal(a,CohortKernel.profile_rates(profile,need_factor()),basal_energy_factor(a))
	if a.hunger>=95 or a.thirst>=95: Vitals.harm(self,a,0.4)
	if Profiles.stage(a,"adult"):
		var span:int=Profiles.adult_lifespan_minutes(a)
		var aging:float=float(a[profile.get("age_field","age")])
		if aging>span*0.85:
			Vitals.harm(self,a,0.1+0.6*clampf((aging-span*0.85)/(span*0.15),0,1))
	if kanto_test_profile and profile.has("evolution") and Profiles.stage(a,"adult") and not Profiles.bird(a) and not Profiles.rodent(a) and a.age>=1440 and int(a.level)>=int(profile.evolution_level) and a.attached=="" and a.courtship.is_empty():
		if not spatial_motion_enabled or SpatialMotion.stage_clear(self,a,str(profile.evolution),false):
			if evolve(a,str(profile.evolution),int(a.level)): return
	if a.hp==0:
		Motor.knockout_air(self,a)
		if a.alive: Vitals.ko_tick(self,a)
		return
	if a.has("rt_air"): return
	if Motor.emergency_air(self,a): return
	if Entities.surface_swimming(self,a,pos(a.cell)):
		# Surface swimmers must keep treading; a sleep command cannot refill
		# stamina while unsupported in open water.
		a.activity="swim"
		Profiles.Size.pay_energy(a,maxf(0.0,float(a.energy)-0.8*need_factor()))
		if a.energy<8.0:Vitals.harm(self,a,2.0)
		if a.hp<=0:die(a,"drowning")
		return
	if environment_enabled and not Profiles.flies(a) and not a.has("rt_space") and (a.energy<8.0 or (a.activity=="sleep" and a.energy<20.0)):
		Motor.cancel_walk(a); SpatialMotion.release(a)
		Social.cancel(self,a); Leisure.remove(self,a,"exhaustion"); Courtship.cancel(self,a)
		Defense.clear(self,a,"exhaustion")
		a.activity="sleep"; Vitals.restore_energy(a,1.5,true); return
	if Rampage.tick_actor(self,a): return
	# Exhausted forced attackers must get a real rest opportunity before re-entry.
	if rampage_ids.get(a.uid,{}).get("recovering",false) and (a.energy< Rampage.RESUME_ENERGY or a.sleep_pressure>=65) and a.hunger<45 and a.thirst<60 and not a.has("rt_walk") and not a.has("rt_space") and Defense.grounded(a):
		a.activity="sleep"; Vitals.restore_energy(a,1.5,true); return
	# Only the currently engaged nearby opponent reserves the local
	# decision slot. Physiology, exhaustion and native motors above still
	# run. Ordinary forage/social/migration may not steal its combat action.
	if get_meta("human_hostile_uid","")==a.uid:return
	if Realtime.Command.directly_controlled(self,a):
		if a.activity in ["rest","sleep"] and a.hunger<90 and a.thirst<90:
			if a.has("human_equipment"):HumanNPC.rest_here(self,a,a.activity=="sleep")
			else:Vitals.restore_energy(a,1.5 if a.activity=="sleep" else 0.8,a.activity=="sleep")
		return
	var decision_stamp:=Time.get_ticks_usec() if perf_collect else 0
	var defended:=Defense.tick(self,a)
	perf_add("decision_defense",decision_stamp)
	if defended: return
	if environment_enabled and not FoodSearch.pending(a) and (Entities.Thermal.fire_escape(self,a) or Entities.Thermal.weather_escape(self,a)):return
	if not Defense.relocation_due(self,a) and not Climate.rest_window(self,a) and RemoteCohorts.quiet_rest(self,a):return
	# A native human with a pending needs deadline has one owner. Generic
	# animal foraging during that cooldown previously sent the actor away
	# from its own supply route and left stale search goals.
	if a.species_id=="HUMAN" and HumanNPC.available(self,a) and not FoodSearch.pending(a) and HumanNPC.Brain.need_goal(a)!="":
		if HumanNPC.wants_work(self,a):
			FoodSearch.abandon(a);human_ready_ids[a.uid]=true;a.activity="observe";a.target=""
		elif a.energy<22.0:HumanNPC.rest_here(self,a,true)
		return
	if FoodSearch.watch_progress(self,a):return
	# Biological needs continue to accrue while a physical journey is active.
	# Neither the five-minute scheduler nor another resource call may jump it.
	if a.has("rt_walk") or a.has("rt_space"):
		Entities.Next.float_tick(self,a)
		return
	# An on-site challenge holds an available human at the ordinary
	# scheduler boundary. Defense and actual urgent needs still win above.
	if a.species_id=="HUMAN" and HumanNPC.Adventure.committed(self,a):
		if HumanNPC.wants_work(self,a):
			human_ready_ids[a.uid]=true;a.activity="observe";a.target=""
		else:a.activity="rest"
		return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	# Waiting team members keep their ordinary biological clock. When
	# healthy, rest instead of starting unrelated optional excursions.
	if a.get("custody","")=="trainer" and HumanNPC.Adventure.waiting_in_venue(self,a) and a.hunger<30 and a.thirst<38 and a.courtship.is_empty() and a.leisure_id=="" and a.play_partner=="" and not Injury.needs_rest(a) and a.attached=="" and not a.has("material_job") and not a.has("material_carry") and not a.has("meat_carry") and not a.has("bird_hunt"):
		a.activity="rest";a.target=""
		Vitals.restore_energy(a,0.8,false)
		return
	var detail_migration=RegionalMigration.tick(self,a)
	perf_add("decision_migration",decision_stamp)
	if detail_migration:return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	if a.get("custody","")=="trainer" and (Experience.rescue_tick(self,a) or Experience.attention_tick(self,a) or Experience.excursion_tick(self,a)):return
	if a.get("custody","")=="wild" and not a.get("partner_story",{}).is_empty() and Experience.attention_tick(self,a):return
	var detail_trainer=Trainer.goal_tick(self,a)
	perf_add("decision_trainer",decision_stamp)
	if detail_trainer:return
	# Keep the original paid hygiene action reachable before ordinary
	# human work; the human scheduler must not starve it indefinitely.
	if a.species_id=="HUMAN" and HumanNPC.available(self,a) and a.human_job.is_empty() and HumanNPC.Brain.need_goal(a)=="" and (a.cleanliness<=55 or int(a.groom_minutes)>0) and Needs.groom(self,a):
		a.human_due=maxi(int(a.human_due),minute+5);return
	if HumanNPC.wants_work(self,a):
		human_ready_ids[a.uid]=true;a.activity="observe";a.target="";return
	# Human ordinary cooldowns belong to their existing work scheduler.
	# Do not let generic animal forage/wander replace a paid supply route
	# or pull a resident away from a workstation between two work actions.
	if a.species_id=="HUMAN" and HumanNPC.available(self,a):
		if Climate.sleep_due(self,a):HumanNPC.rest_here(self,a,true)
		elif a.energy<80.0 and a.hunger<35.0 and a.thirst<30.0:HumanNPC.rest_here(self,a,false)
		else:a.activity="observe";a.target=""
		return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var yielded:=Caves.yield_surface_mouth(self,a)
	perf_add("decision_caves",decision_stamp)
	if yielded: return
	# Yield to an actual due hatch only at the ordinary decision boundary.
	# The regular motor still owns collision, interruption and expenditure.
	if expanded_formal_kanto and spatial_motion_enabled:
		var vacancy:=SpatialMotion.stage_yield_goal(self,a)
		if not vacancy.is_empty() and Motor.queue_ground(self,a,vacancy.goal,"crawl"):
			event("nursery_space_yield",a.uid,{"waiting":vacancy.waiting,"goal":xy(vacancy.goal),"before":vacancy.before,"after":vacancy.after});return
	if Caves.residence(a) and Caves.day_roost(a) and Caves.daylight(self) and a.hunger<65 and a.thirst<70:
		if a.has("bird_hunt"):Birds.end_hunt(self,a,"interrupted")
		if Caves.seek_home(self,a):return
	if Caves.residence(a) and profile.diet=="mineral" and a.hunger<65 and a.thirst<40 and a.energy>=24:
		if Caves.seek_home(self,a):return
	if get_meta("remote_cohort_enabled",false) and cohort_decision(a):return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var nutrition_handled:=FoodSearch.nutrition_job(self,a)
	perf_add("decision_nutrition",decision_stamp)
	if nutrition_handled:return
	if Caves.residence(a) and (a.sleep_pressure>=35 or a.energy<65 or (not Climate.active(self,a))):
		if Caves.seek_home(self,a):return
	# Dehydration is a biological emergency, not optional exploration.
	# Root/light feeders and aquatic bodies retain their own intake owner.
	if expanded_formal_kanto and not Profiles.aquatic_resident(a) and a.thirst>=75 and (a.hunger<45 or FoodSearch.water_first(self,a)):
		Social.cancel(self,a);Leisure.remove(self,a,"urgent_water");Courtship.cancel(self,a,"urgent_water")
		if a.has("bird_hunt"):Birds.end_hunt(self,a,"urgent_water")
		var thirst_before:float=a.thirst
		drink(a)
		if a.thirst<thirst_before or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"):return
		if a.energy<12 and Defense.grounded(a):
			a.activity="sleep";Vitals.restore_energy(a,1.5,true);return
	if kanto_test_profile and Competition.hold_standoff(self,a): return
	if expanded_formal_kanto and SpecialFood.supports(a):
		if profile.diet=="root_light":
			if a.hunger>=15 or a.thirst>=20:
				if SpecialFood.forage(self,a): return
			if not Profiles.mobile(a):a.activity="rest";Vitals.restore_energy(a,0.45);return
		if a.hunger>=25 and a.thirst<65 and a.energy>=12:
			if SpecialFood.forage(self,a): return
	if Climate.rest_window(self,a) and a.courtship.is_empty() and a.leisure_id=="" and a.play_partner=="" and not a.has("bird_carry") and not a.has("cave_food") and not a.has("region_journey") and not Tribes.on_duty(self,a.uid) and not Birds.dependent(a) and (not Profiles.bird(a) or Birds.child_for(self,a).is_empty()):
		if not a.has("bird_hunt"):
			shelter(a,"sleep");return
	if Profiles.aquatic_resident(a):
		if Caves.RiverLife.native_enter(self,a):return
		if a.thirst>=60 and (a.hunger<45 or FoodSearch.water_first(self,a)):
			var before_water:float=a.thirst
			drink(a)
			if a.thirst<before_water:return
		if a.hunger>=45 or Entities.More.water_food_due(self,a):
			if a.has("bird_hunt") and Birds.hunt_tick(self,a):return
			if Meat.forage(self,a):return
			if Entities.More.forage_water(self,a):return
			if a.energy<(42.0 if a.hunger>=70 else 61.0) and not a.has("rt_walk") and not a.has("rt_space"):
				a.activity="sleep";Vitals.restore_energy(a,1.5,true);return
			if profile.get("meat_diet","") in ["carnivore","omnivore","scavenger"]:
				if Profiles.hunts(a) and Birds.hunt_tick(self,a): return
			if FoodSearch.seek(self,a): return
			a.activity="search_failed"; return
		a.activity="rest"
		if (optional_due(a,15) or (minute%15==0 and Injury.needs_rest(a))) and Realtime.Recovery.selfcare(self,a): return
		if FoodSearch.patrol(self,a):return
		if environment_enabled and Profiles.dive_depth(a)>0.0 and minute%60==0 and a.entertainment<35 and a.energy>=75 and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty():
			if Motor.queue_dive(self,a,pos(a.cell)): return
		Vitals.restore_energy(a,0.45); return
	if environment_enabled and Profiles.dive_depth(a)>0.0 and minute%60==0 and a.entertainment<35 and a.energy>=75 and not Defense.active(a) and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty():
		for d in DIRS:
			if Motor.queue_dive(self,a,pos(a.cell)+d*2): return
	# Emergency landing is not a completed recovery. Rest on the actual
	# support point until there is a safe departure reserve; no free refill.
	if continuous_space_enabled and Profiles.flies(a) and a.attached=="" and Defense.grounded(a) and (a.energy<20.0 or (a.activity=="sleep" and a.energy<35.0)):
		SpatialMotion.release(a)
		if Profiles.bird(a) and not Birds.dependent(a) and a.energy>=3.0 and (a.thirst>=78.0 or a.hunger>=78.0):
			var water_first:bool=a.thirst>=78.0 and (a.hunger<78.0 or FoodSearch.water_first(self,a))
			if urgent_ground_supply(a,"water" if water_first else "seed"): return
		a.activity="sleep"; Vitals.restore_energy(a,1.5,true); return
	# Prefer real nearby food over optional idle activities.
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var meat_found:bool=kanto_test_profile and a.hunger>=25 and not Birds.dependent(a) and not a.has("bird_hunt") and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and Meat.forage(self,a)
	perf_add("decision_meat",decision_stamp)
	if meat_found: return
	# A starving hunter cannot repeatedly spend its last reserve exploring
	# while the actual hunt gate requires more energy. Rest to a payable
	# threshold before another expedition; nearby carrion still takes priority.
	if expanded_formal_kanto and Profiles.hunts(a) and a.hunger>=35 and a.thirst<75 and not Birds.dependent(a) and not a.has("bird_hunt") and Defense.grounded(a) and (a.energy<42.0 or a.activity=="sleep" and a.energy<62.0):
		Social.cancel(self,a);Leisure.remove(self,a,"forage_recovery");Courtship.cancel(self,a)
		a.activity="sleep";Vitals.restore_energy(a,1.5,true);return
	if optional_due(a,60) and SkillWork.irrigate(self,a): return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var detail_thaw=SkillWork.thaw(self,a)
	perf_add("decision_thaw",decision_stamp)
	if detail_thaw:return
	if (optional_due(a,15) or (minute%15==0 and Injury.needs_rest(a))) and Realtime.Recovery.selfcare(self,a): return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var opportunistic:=Entities.opportunistic(self,a)
	perf_add("decision_entities",decision_stamp)
	if opportunistic: return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var rodent:=Profiles.digs(a) and Rodents.surface_tick(self,a)
	perf_add("decision_rodents",decision_stamp)
	if rodent: return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var bird:=Profiles.bird(a) and Birds.tick(self,a)
	perf_add("decision_birds",decision_stamp)
	if bird: return
	# A distant water journey must not starve a crawler whose food need will
	# become critical first. Compare the remaining normalized time budgets.
	if a.thirst>=60 and (a.hunger<45 or FoodSearch.water_first(self,a)): drink(a); return
	if a.hunger>=45:
		if expanded_formal_kanto and a.energy<18 and Defense.grounded(a) and a.thirst<80:
			a.activity="sleep";Vitals.restore_energy(a,1.5,true);return
		if SpecialFood.supports(a):
			if SpecialFood.forage(self,a): return
			if FoodSearch.seek(self,a): return
			a.activity="search_failed"; return
		if profile.get("diet","")=="waste":
			if Waste.forage(self,a): return
			if FoodSearch.seek(self,a): return
			a.activity="search_failed"; return
		var meat_diet:String=profile.get("meat_diet","")
		if meat_diet in ["carnivore","omnivore","scavenger"] or Profiles.hunts(a):
			if Meat.forage(self,a): return
			if meat_diet!="scavenger" and Birds.hunt_tick(self,a): return
			# Mixed diets fall through to their declared edible plants when
			# no prey or carrion is available; no new food or free meal.
			if meat_diet=="carnivore" or str(profile.get("diet",""))=="":
				if FoodSearch.seek(self,a): return
				a.activity="search_failed"; return
		if environment_enabled and Profiles.capability(a,"grazes") and a.attached=="":
			var query:Dictionary={}
			var grass:=nearest(a,"grass",true,query)
			if not grass.is_empty() and (int(grass.distance)<=3 or a.hunger>=75):
				eat(a,"grass",grass)
				return
		eat(a,str(profile.diet)); return
	if Injury.needs_rest(a):
		# Dirty wounds require self-care before rest; avoid a permanent
		# infection/immobility loop. This still uses the existing groom action.
		if spatial_motion_enabled and SpatialMotion.airborne(a):
			if not SpatialMotion.arrive(self,a,pos(a.cell)): return
		if a.energy<45 or a.sleep_pressure>=70 or (a.activity=="sleep" and a.sleep_pressure>20):
			# Wounded animals can sleep on their actual current ground or branch
			# instead of exhausting themselves by repeatedly seeking a new tree.
			a.activity="sleep"; Vitals.restore_energy(a,1.5,true); return
		if (a.cleanliness<55 or int(a.groom_minutes)>0) and Needs.groom(self,a): return
		a.activity="rest"; Vitals.restore_energy(a,0.45); return
	if Profiles.larva_ready(a):
		shelter(a,"spin")
		if a.activity=="spin":
			a.spin_minutes=int(a.spin_minutes)+5
			if a.spin_minutes>=int(profile.spin_minutes):
				if (not spatial_motion_enabled or SpatialMotion.stage_clear(self,a,profile.evolution,false)) and evolve(a,profile.evolution,int(profile.evolution_level)): a.activity="pupa"; a.spin_minutes=0
				else: a.spin_minutes=int(profile.spin_minutes)-5
		return
	if a.energy<40 or a.sleep_pressure>=75 or (a.activity=="sleep" and a.sleep_pressure>20) or Climate.sleep_due(self,a):
		shelter(a,"sleep"); return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var detail_groom=Needs.groom(self,a)
	perf_add("decision_groom",decision_stamp)
	if detail_groom:return
	if FoodSearch.patrol(self,a):return
	decision_stamp=Time.get_ticks_usec() if perf_collect else 0
	var detail_home=kanto_test_profile and HomeRanges.tick_actor(self,a)
	perf_add("decision_home",decision_stamp)
	if detail_home:return
	# Idle means rest, not random movement. Butterfree proactively seeks new blooms
	# only when carrying pollen and when food is available.
	if profile.has("early_feed") and a.hunger>=profile.early_feed and (not spatial_motion_enabled or a.courtship.is_empty() or a.hunger>=40): eat(a,str(profile.diet)); return
	if Tribes.on_duty(self,a.uid):
		a.activity="rest"; return
	if spatial_motion_enabled and SpatialMotion.airborne(a) and (a.leisure_id!="" or not a.courtship.is_empty()):
		a.activity="rest"; return
	if spatial_motion_enabled and SpatialMotion.airborne(a):
		if not SpatialMotion.arrive(self,a,pos(a.cell)):
			if int(a.get("space_wait",0))>=2:
				for d in DIRS:
					var p:=pos(a.cell)+d
					if SpatialMotion.landing_clear(self,a,p): approach(a,{"id":"","goal":p},"fly"); break
			return
	a.activity="rest"; Vitals.restore_energy(a,0.45)

func die(a:Dictionary,cause:String="unknown",killer:String="") -> void:
	if not a.alive: return
	if a.has("projection"):Realtime.Morph.dissolve(self,a);return
	wake_cohort_actor(a.uid)
	# Death may settle another participant; discard phase-local derived rows.
	motion_grid.clear(); motion_index_cache={}; journey_paths.erase(a.uid)
	Waste.deposit(self,a,true)
	a.erase("material_job")
	Materials.lose(self,a,"death")
	if a.has("underground"): a.underground.erase("motion")
	if a.has("cave_food"):
		var ledger:String="cave_"+str(a.cave_food.kind)+"_lost"
		totals[ledger]=int(totals.get(ledger,0))+int(a.cave_food.amount); a.erase("cave_food")
	Defense.clear(self,a,"death")
	Birds.lose_carry(self,a)
	if a.has("meat_carry"): Meat.release(self,a.meat_carry)
	Birds.end_hunt(self,a,"death")
	for field in ["bird_survey","bird_detail","bird_fledge","bird_warn","bird_avoid"]: a.erase(field)
	Motor.cancel_walk(a)
	var transit:Dictionary=a.get("rt_space",{})
	var actual:Vector3=Motor.unpack3(transit.point) if not transit.is_empty() else Vector3.ZERO
	a.erase("rt_space")
	var airborne_height:=0.0
	if a.has("rt_air"):
		var air:=Motor.unpack3(a.rt_air)
		a.rt_position=Motor.pack(Vector2(air.x,air.y)); airborne_height=air.z; a.erase("rt_air"); a.erase("rt_jump")
	if airborne_height<=0.0 and size_variation_enabled and spatial_motion_enabled and SpatialMotion.airborne(a): airborne_height=SpatialMotion.location(self,a,pos(a.cell),int(a.get("flight_level",0)),true).z
	if not transit.is_empty():
		detach(a); a.cell=xy(Vector2i(roundi(actual.x/32),roundi(actual.y/32)))
		a.rt_position=Motor.pack(Vector2(actual.x,actual.y)); airborne_height=actual.z
	var duel:=duel_of(a.uid)
	if duel!="": Combat.finish(self,duel,"death")
	Social.cancel(self,a)
	Leisure.remove(self,a)
	Courtship.cancel(self,a)
	a.alive=false; a.hp=0; a.hp_residual=0.0; a.erase("ko_danger_since"); a.status="NONE"; a.status_turns=0; a.activity="dead"
	# A hanging corpse occupies the same physical branch until decay. Never
	# replace its actual perch/flight position with the unrelated approach cell.
	if size_variation_enabled and a.attached!="": Nests.release_egg(self,a)
	else: detach(a)
	if a.has("space_airborne"): a.space_airborne=false; a.flight_level=0
	if airborne_height>0.0: a.corpse_height=airborne_height
	SpatialMotion.release(a)
	a.death_minute=minute; a.corpse_until=minute+720
	Tribes.leave(self,a.uid,"death")
	totals.deaths+=1; event("death",a.uid,{"cell":a.cell.duplicate(),"corpse_until":a.corpse_until,"species":a.species_id,"cause":cause,"killer":killer})
	Meat.generate(self,a,cause,killer)
	if killer!="" and animals.has(killer):Defense.remember_kin_loss(self,a,animals[killer])

func duel_of(uid:String)->String:
	if not get_meta("duel_member_index",true):
		for id in duels:
			if uid in duels[id].ids:return id
		return ""
	if not duel_members_valid:
		duel_members.clear()
		for id in duels:
			for member in duels[id].ids:
				if not duel_members.has(member):duel_members[member]=id
		duel_members_valid=true
	return duel_members.get(uid,"")

func visible_body(a:Dictionary)->bool:
	return not a.has("containment") and not a.has("underground") and not a.get("predation_consumed",false) and (a.alive or int(a.get("corpse_until",-1))>minute)

func apply_battle_hit(session_id:String,turn_index:int,attacker_uid:String,target_uid:String,move_id:String,expected_hp:int,amount:int)->bool:
	# Adapter for the existing authoritative duel owner. A future trainer
	# engine must bind its own committed turn here through an explicit
	# authority contract; arbitrary external damage is not accepted.
	if not duels.has(session_id) or not animals.has(attacker_uid) or not animals.has(target_uid): return false
	var duel:Dictionary=duels[session_id]
	if duel.phase!="fight" or int(duel.turn)!=turn_index or int(duel.get("last_action",-1))>=minute or int(duel.get("hit_turn",-1))>=turn_index: return false
	if attacker_uid not in duel.ids or target_uid not in duel.ids or attacker_uid==target_uid: return false
	var attacker:Dictionary=animals[attacker_uid]; var target:Dictionary=animals[target_uid]
	if int(target.hp)!=expected_hp or move_id not in Combat.moves(self,attacker): return false
	if (turn_index%2==0 and attacker_uid!=duel.first) or (turn_index%2==1 and attacker_uid==duel.first): return false
	return hit(attacker,target,amount,false,{"session":session_id,"turn":turn_index,"move":move_id,"hp_before":expected_hp})

## Shared consequences for any authoritative physical hit, including the
## current player projection. Admission and contact proofs remain separate.
func combat_damage_target(target:Dictionary,amount:int,context:Dictionary)->bool:
	if amount<=0 or target.hp<=0 or not individual.damage(target,amount):return false
	motion_grid.clear()
	target.last_hit_minute=minute
	Injury.receive(self,target,amount,context)
	return true
func combat_hurt_target(target:Dictionary,amount:int)->void:
	target.activity="hurt" if target.hp>0 else "knockdown"
	target.stress=minf(100,float(target.stress)+2.0+float(amount)*0.5)
	if target.hp==0:
		target.ko_recover_at=minute+30
		Motor.knockout_air(self,target)
		if target.has("space_airborne"):target.space_airborne=false;target.flight_level=0
func player_combat_hit(target:Dictionary,cast:Dictionary,amount:int,at:Vector2)->int:
	if biology_pending() or not target.get("alive",false) or target.get("is_egg",true) or target.hp<=0 or amount<=0:return 0
	if not animals.has(target.uid) or not is_same(animals[target.uid],target) or get_meta("human_hostile_uid","")!=target.uid or duel_of(target.uid)!="" or target.has("underground") or Realtime.SpaceSkill.phased(self,target):return 0
	var admitted:Dictionary=get_meta("human_paid_cast",{})
	if admitted.is_empty() or not is_same(admitted,cast) or cast.get("contact_used",false):return 0
	var p:Dictionary=cast.get("program",{})
	if not Realtime.Program.valid_program(p) or not Realtime.Stamina.valid_cost(cast.get("payment",{}),p.base) or cast.payment.get("program")!=p:return 0
	if cast.get("contact_point",Vector2.INF)!=at or not at.is_finite():return 0
	var src:Vector2i=Vector2i(roundi(cast.origin.x/32.0),roundi(cast.origin.y/32.0))
	if not inside(src):return 0
	cast.contact_used=true
	var old:int=target.hp
	var n:int=mini(old,amount)
	var sash:bool=Realtime.Items.sash(target,n,self)
	if sash:n=old-1
	if not combat_damage_target(target,n,{"move":p.base}):return 0
	if sash:target.held_item=""
	Motor.cancel_walk(target);Social.cancel(self,target);Leisure.remove(self,target,"hit");Courtship.cancel(self,target)
	var actual:int=old-int(target.hp)
	combat_hurt_target(target,actual)
	if target.hp==0:Defense.clear(self,target,"knockout")
	var serial:int=int(totals.get("hit_serial",0))+1;totals.hit_serial=serial
	event("hit",target.uid,{"attacker":"human:player","amount":actual,"fatal":false,"serial":serial,"from":xy(src),"to":target.cell.duplicate(),"hp_before":old,"hp_after":target.hp,"move":p.base,"session":"","turn":-1,"wound":target.get("wound",0.0),"bleeding":target.get("bleeding",0.0),"physical_spacing":true,"program":p.duplicate(true),"player_contact":{"point":Motor.pack(at),"payment":cast.payment.duplicate(true),"age":cast.age}})
	return actual

func hit(attacker:Dictionary,target:Dictionary,amount:int,lethal:bool=false,context:Dictionary={})->bool:
	# Same authoritative damage path for formal sparring and isolated fixtures.
	# No renderer is allowed to invoke this function.
	if attacker.uid==target.uid or not attacker.alive or attacker.is_egg or attacker.hp<=0 or not target.alive or target.is_egg: return false
	if Realtime.SpaceSkill.phased(self,target): return false
	if attacker.has("underground") or target.has("underground"):
		if not attacker.has("underground") or not target.has("underground") or not context.has("rt") or not context.has("session") or duels.get(context.session,{}).get("cave","")!=attacker.underground.cave or target.underground.cave!=attacker.underground.cave: return false
	if not animals.has(attacker.uid) or not animals.has(target.uid): return false
	if not is_same(animals[attacker.uid],attacker) or not is_same(animals[target.uid],target): return false
	if context.has("session") and (lethal or duel_of(attacker.uid)!=context.session or duel_of(target.uid)!=context.session): return false
	var field:bool=context.has("world_field")
	if field and (lethal or not WorldFields.authorized(self,attacker,target,amount,context)): return false
	if context.has("session") and not field:
		var duel:Dictionary=duels[context.session]
		if duel.phase=="realtime":
			if not realtime_combat_enabled or not Realtime.hit_authorized(self,duel,attacker,target,context): return false
		else:
			if duel.phase!="fight" or not Combat.integral(context.get("turn")) or int(context.turn)!=int(duel.turn) or int(duel.get("last_action",-1))>=minute or int(duel.get("hit_turn",-1))>=int(duel.turn): return false
			if int(context.get("hp_before",-1))!=int(target.hp) or context.get("move","") not in Combat.moves(self,attacker): return false
			if (int(duel.turn)%2==0 and attacker.uid!=duel.first) or (int(duel.turn)%2==1 and attacker.uid==duel.first): return false
	var bridge:bool=not context.has("session") and context.get("hostile",false)==true and Realtime.Group.bridge_possible(self,attacker,target)
	var physical:bool=field or bool(duels.get(context.get("session",""),{}).get("physical_spacing",false))
	if not field and not context.has("rt") and not Combat.legal_spacing(attacker,target,pos(target.cell)-pos(attacker.cell),physical): return false
	if context.has("rt") and (not context.has("session") or duels[context.session].phase!="realtime"): return false

	if target.has("dynamax_scale"):amount=Realtime.TransformSkill.SpecialBattle.normalized_damage(self,target,amount)
	if (context.get("rt",{}).get("water_combat",false) or (context.get("rt",{}).get("spatial_bout",false) and Realtime.AirSkill.Water.submerged(target))) and amount>=int(target.hp):
		duels[context.session].rt.ending="interrupted"; return false
	var old:int=target.hp
	if amount>0 and target.has("human_equipment"):
		amount=roundi(Realtime.BodySkill.Equipment.defend(self,target.human_equipment,float(amount),HumanNPC.owner(target)))
	var endure:Dictionary={}
	if context.has("rt") and amount>=old and old>1:
		var session:Dictionary=duels[context.session]
		endure=Realtime.Program.EnvironmentSkill.active(session,Realtime.Program.EnvironmentSkill.key("self","endure",target.uid))
		if not endure.is_empty():context.rt.endure=endure.duplicate(true);amount=old-1
	elif context.has("rt") and old==1 and amount>=1:
		var session:Dictionary=duels[context.session]
		if not Realtime.Program.EnvironmentSkill.active(session,Realtime.Program.EnvironmentSkill.key("self","endure",target.uid)).is_empty():return false
	var sturdy:bool=(context.has("rt") or field) and Realtime.Program.AbilityEffects.sturdy(self,attacker,target,amount)
	if sturdy:amount=old-1
	var sash:bool=(context.has("rt") or field) and Realtime.Items.sash(target,amount,self)
	if sash: amount=old-1
	var injury_context:Dictionary=context
	if context.has("rt") and not field:
		var attack_program:Dictionary=duels[context.session].rt.motors[attacker.uid].attack.get("program",{})
		if not attack_program.is_empty():
			injury_context=context.duplicate(false)
			injury_context.program=attack_program
	if not combat_damage_target(target,mini(old,amount),injury_context): return false
	# A paid hit can cancel multi-actor activities or settle another duel.
	if sash: Realtime.Items.write_held(self,target,"")
	if not field and context.has("session") and not context.get("rt",{}).has("combo_strike") and not context.get("rt",{}).get("area_strike",false) and not context.get("rt",{}).get("branch_partial",false): duels[context.session].hit_turn=int(context.turn)
	for p in [attacker,target]:
		Motor.cancel_walk(p)
		Social.cancel(self,p); Leisure.remove(self,p,"hit"); Courtship.cancel(self,p)
		var duel:=duel_of(p.uid)
		if duel!="" and duel!=context.get("session","") and not bridge: Combat.finish(self,duel,"external_damage")
	var fatal:bool=lethal and target.hp==0
	if fatal: die(target,"battle",attacker.uid)
	else:combat_hurt_target(target,old-int(target.hp))
	var serial:int=int(totals.get("hit_serial",0))+1; totals.hit_serial=serial
	var receipt:Dictionary={"attacker":attacker.uid,"amount":old-int(target.hp),"fatal":fatal,"serial":serial,"from":attacker.cell.duplicate(),"to":target.cell.duplicate(),"hp_before":old,"hp_after":target.hp,"move":context.get("move",""),"session":context.get("session",""),"turn":context.get("turn",-1),"wound":target.get("wound",0.0),"bleeding":target.get("bleeding",0.0),"physical_spacing":physical}
	if not context.has("session") and context.get("hostile",false)==true: receipt.hostile=true
	if attacker.has("underground"): receipt.from=attacker.underground.cell.duplicate(); receipt.to=target.underground.cell.duplicate()
	receipt.merge(Combat.size_receipt(attacker,target,physical))
	if field:
		receipt.world_field=context.world_field.duplicate(true)
		var row:Dictionary=world_fields[context.world_field.id]
		var c:=WorldFields.center_at(row.field,int(context.world_field.frame),row.get("motion",[]))
		receipt.from=xy(Vector2i(roundi(c.x/32.0),roundi(c.y/32.0)))
		var at:=Motor.unpack3(context.world_field.target); receipt.to=xy(Vector2i(roundi(at.x/32.0),roundi(at.y/32.0)))
	if context.has("rt"):
		receipt.rt=context.rt.duplicate(true)
		if context.rt.get("water_combat",false) or context.rt.get("spatial_bout",false):
			receipt.from=xy(Vector2i(roundi(float(context.rt.source[0])/32),roundi(float(context.rt.source[1])/32))); receipt.to=xy(Vector2i(roundi(float(context.rt.target[0])/32),roundi(float(context.rt.target[1])/32)))
		if context.rt.get("detached",false): receipt.from=xy(Vector2i(roundi(float(context.rt.source[0])/32.0),roundi(float(context.rt.source[1])/32.0)))
		var paid:Dictionary=duels[context.session].rt.motors[attacker.uid].attack.get("program",{})
		if not paid.is_empty() and (Realtime.Program.Capability.internal(paid.base) or paid.carrier!=Realtime.Program.FORMS[paid.base] or Realtime.Program.has_vm(paid) or Realtime.Program.has_payload(paid)): receipt.program=paid.duplicate(true)
	event("hit",target.uid,receipt)
	if sturdy:event("ability_sturdy",target.uid,{"source":attacker.uid,"hit":serial,"before":old,"after":target.hp,"cap":Vitals.maximum(target)})
	if receipt.get("hostile",false) or duels.get(receipt.get("session",""),{}).get("hostile",false):Defense.remember_hostile_injury(self,target,attacker,int(receipt.get("amount",0)))
	if context.has("rt") and context.rt.has("item_damage"):
		var paid:Dictionary=duels[context.session].rt.motors[attacker.uid].attack
		Realtime.Items.commit_damage_charge(self,attacker,target,paid,context.rt.item_damage,context.session,serial)
	if bridge and target.hp>0: Realtime.Group.request(self,attacker,target,{"source":attacker.uid,"target":target.uid,"hit":serial})
	if sash:
		event("skill_item_sash",target.uid,{"owner":target.uid,"item":"FOCUSSASH","reason":"survive","hit":serial,"session":context.get("session",""),"before":old,"after":target.hp,"cap":Vitals.maximum(target)})
	if receipt.get("hostile",false) and target.alive and target.hp>0:
		Defense.alert(self,target,attacker.uid,pos(attacker.cell),"hit")
		target.activity="hurt"
	elif target.hp==0: Defense.clear(self,target,"knockout")
	return true

func lay_egg(a:Dictionary,b:Dictionary)->bool:
	if kanto_test_profile and (not KantoRules.pair_supported(kanto_catalog,a,b) or KantoRules.offspring_supported(kanto_catalog,a,b)==""):
		event("egg_lay_blocked",a.uid,{"reason":"native_breeding_route_unsupported","species":a.species_id}); return false
	if not Profiles.same_family(a,b) or not Courtship.ready(self,a) or not Courtship.ready(self,b) or a.gender!="FEMALE" or b.gender!="MALE" or a.attached=="" or a.attached!=b.attached:
		event("egg_lay_blocked",a.uid,{"reason":"parent_eligibility","species":a.species_id}); return false
	# Only the accepted, arrived and completed rendezvous may lay an egg.
	# A full nursery alone is never permission to bypass courtship.
	if a.courtship.get("partner","")!=b.uid or b.courtship.get("partner","")!=a.uid or a.courtship.get("tree","")!=a.attached or b.courtship.get("tree","")!=a.attached: return false
	if int(a.courtship.get("minutes",0))!=20 or int(b.courtship.get("minutes",0))!=20 or not Courtship.Traits.willing(a,b,"courtship") or not Courtship.Traits.willing(b,a,"courtship"): return false
	var tree:Dictionary=resources[a.attached]
	if tree.occupants.size()>=Entities.tree_slots(tree) or a.uid not in tree.occupants or b.uid not in tree.occupants: return false
	var nest:=Nests.ready_nest(self,tree,Nests.required_for_pair(self,a,b))
	if nest.is_empty(): return false
	var slot:=-1
	if spatial_motion_enabled:
		slot=Nests.egg_slot(self,tree,a,b,branch_slot(a),branch_slot(b),int(nest.get("slot",-1)))
		if slot<0:
			event("egg_lay_blocked",a.uid,{"reason":"no_legal_perch","tree":tree.id,"species":a.species_id}); return false
	var child_species:String=KantoRules.offspring_supported(kanto_catalog,a,b,rng.randi()) if kanto_test_profile else Profiles.offspring(a)
	var target_count:int=Reproduction.begin(self,a,b,child_species) if kanto_test_profile else 1
	if target_count<=0:return false
	var child_gender:String=KantoRules.egg_gender(kanto_catalog,child_species,rng.randi()) if kanto_test_profile else ("FEMALE" if rng.randi_range(0,1)==0 else "MALE")
	var uid:=spawn(child_species,pos(a.cell),child_gender,true,[a.uid,b.uid])
	if uid.is_empty(): return false
	if not attach(animals[uid],str(tree.id),slot):
		event("egg_lay_blocked",a.uid,{"reason":"egg_space","tree":tree.id,"slot":nest.get("slot",-1),"species":a.species_id}); animals.erase(uid); return false
	nest.egg=uid; nest.last_work=minute
	if tree.has("environment"): nest.slot=branch_slot(animals[uid])
	Tribes.inherit(self,animals[uid])
	totals.births+=1;event("egg_laid",uid,{"parents":[a.uid,b.uid],"tree":tree.id})
	var born:=1
	# Additional eggs require separate constructed, free nursery slots.
	for i in range(1,target_count):
		var extra:=Nests.ready_nest(self,tree,Nests.required_for_pair(self,a,b))
		if extra.is_empty():break
		var extra_slot:int=Nests.egg_slot(self,tree,a,b,branch_slot(a),branch_slot(b),int(extra.get("slot",-1))) if spatial_motion_enabled else -1
		if spatial_motion_enabled and extra_slot<0:break
		var gender:String=KantoRules.egg_gender(kanto_catalog,child_species,rng.randi())
		var id:=spawn(child_species,pos(a.cell),gender,true,[a.uid,b.uid])
		if id=="":break
		if not attach(animals[id],tree.id,extra_slot):animals.erase(id);break
		extra.egg=id;extra.last_work=minute
		if tree.has("environment"):extra.slot=branch_slot(animals[id])
		Tribes.inherit(self,animals[id]);totals.births+=1;born+=1
		event("egg_laid",id,{"parents":[a.uid,b.uid],"tree":tree.id})
	Reproduction.finish(self,a,b,born);return true

func lay_kanto_egg(a:Dictionary,b:Dictionary)->bool:
	if not kanto_test_profile or not KantoRules.pair_supported(kanto_catalog,a,b) or not Courtship.ready(self,a) or not Courtship.ready(self,b): return false
	var c:Dictionary=a.courtship; var other:Dictionary=b.courtship
	if c.get("mode","")!="kanto" or other.get("mode","")!="kanto" or c.get("partner","")!=b.uid or other.get("partner","")!=a.uid or c.get("tree","")!=other.get("tree","") or not resources.has(c.get("tree","")): return false
	if int(c.get("minutes",0))!=20 or int(other.get("minutes",0))!=20 or pos(a.cell)!=pos(c.slot) or pos(b.cell)!=pos(other.slot) or not Courtship.Traits.willing(a,b,"courtship") or not Courtship.Traits.willing(b,a,"courtship"): return false
	var venue:Dictionary=resources[c.tree]
	if int(venue.stock)<=0 or venue.kind not in ["grass","shrub","seed","tree","rock","reed","moss","aquatic"]: return false
	var child_species:String=KantoRules.offspring_supported(kanto_catalog,a,b,rng.randi())
	if child_species.is_empty(): return false
	var target_count:int=Reproduction.begin(self,a,b,child_species)
	if target_count<=0:return false
	var born:=0
	var center:=pos(venue.cell)
	var sites:Array[Vector2i]=[]
	for radius in range(0,5):
		for dy in range(-radius,radius+1):
			for dx in range(-radius,radius+1):
				if absi(dx)+absi(dy)==radius:sites.append(center+Vector2i(dx,dy))
	for site in sites:
		if born>=target_count:break
		if site==player_obstacle or not (Entities.liquid_at(self,site) if venue.kind=="aquatic" else walkable(site)):continue
		if venue.kind=="aquatic" and Entities.Basins.id_at(self,site)!=Entities.Basins.id_at(self,center):continue
		var occupied:=false
		for actor in animals.values():
			if visible_body(actor) and actor.attached=="" and pos(actor.cell)==site:occupied=true;break
		if occupied:continue
		var gender:String=KantoRules.egg_gender(kanto_catalog,child_species,rng.randi())
		var uid:=spawn(child_species,site,gender,true,[a.uid,b.uid])
		if uid=="":continue
		if spatial_motion_enabled:
			var newborn:Dictionary=animals[uid]
			var future:Dictionary=newborn.duplicate(false);future.is_egg=false
			var point:=SpatialMotion.location(self,newborn,site,0,false)
			if not SpatialMotion.stage_clear(self,newborn,child_species,true) or not SpatialMotion.stage_clear(self,newborn,child_species,false) or not SpatialMotion.future_eggs_clear(self,future,point):
				animals.erase(uid);continue
		Tribes.inherit(self,animals[uid]);totals.births+=1;born+=1
		event("egg_laid",uid,{"parents":[a.uid,b.uid],"venue":venue.id,"cell":xy(site),"species":child_species})
	Reproduction.finish(self,a,b,born)
	return born>0

func breed() -> void:
	# Kept for old callers; the one real courtship scheduler owns reproduction.
	Courtship.tick(self)

# Biological work queue. One logical five-minute tick, same operation
# order, no skipped need updates or paid physical steps. Only the live
# wall-clock driver slices the work; QA and synchronous callers drain it.
var bio_stage:=-1
var bio_cursor:=0
var bio_resource_ids:Array=[]
var bio_actor_ids:Array=[]
var human_ready_ids:Dictionary={}
var human_pending_ids:Dictionary={}
var bio_human_state:Dictionary={}
var bio_leisure_state:Dictionary={}
var bio_competition_state:Dictionary={}
var bio_courtship_state:Dictionary={}
var bio_hourly_state:Dictionary={}
var bio_slice_count:=0
var bio_last_slice_usec:=0
func biology_pending()->bool: return bio_stage>=0
# Derived from the canonical actor records during the existing biological
# census. Updated only by the native claim transition receipts.
var bio_hunt_claims:Dictionary={}
func note_hunt_claim(uid:String,prey:String,adding:bool)->void:
	if prey=="":return
	if adding:
		if not bio_hunt_claims.has(prey):bio_hunt_claims[prey]={}
		bio_hunt_claims[prey][uid]=true
	elif bio_hunt_claims.has(prey):
		bio_hunt_claims[prey].erase(uid)
		if bio_hunt_claims[prey].is_empty():bio_hunt_claims.erase(prey)
func hunt_claim_index()->Dictionary:
	if biology_pending() and get_meta("exact_hunt_claim_index",true):return bio_hunt_claims
	var out:Dictionary={}
	for uid in animals:
		var prey:String=animals[uid].get("bird_hunt",{}).get("prey","")
		if prey=="":continue
		if not out.has(prey):out[prey]={}
		out[prey][uid]=true
	return out
func begin_biology()->void:
	if not initialized or biology_pending(): return
	if not persistent_parked.is_empty():mixed_flush(mixed_tick(),persistent_parked)
	minute+=5
	biological_solid_mask_cache.clear()
	biological_admission_rows.clear()
	biological_admission_allowed=false
	bio_stage=0; bio_cursor=0
	bio_resource_ids=[]; bio_actor_ids=[];bio_leisure_state.clear();bio_competition_state.clear();bio_courtship_state.clear();bio_hourly_state.clear()
	human_ready_ids.clear();human_pending_ids.clear();bio_human_state.clear()
	cohort_travel_ids=task_calendar.due("cohort_travel",int(minute/5)*realtime_clock_steps()).keys();cohort_travel_cursor=0
	bio_hunt_claims.clear()
	for a in animals.values():
		if a.has("bird_hunt"):note_hunt_claim(a.uid,a.bird_hunt.prey,true)
	cohort_travel_ids.sort()
func bio_grow(r:Dictionary)->void:
	if r.kind not in ["tree","flower","water","seed"] and not (environment_enabled and r.kind in ["grass","shrub"]): return
	var rate:int=Entities.growth_rate(self,r,true)
	var grow:=mini(int(r.capacity)-int(r.stock),rate)
	if r.kind in ["tree","flower","grass","shrub"] and r.has("environment"):
		var credit:int=int(r.environment.get("biomass_credit",0))+rate
		grow=mini(int(r.capacity)-int(r.stock),credit/6)
		r.environment.biomass_credit=credit%6
	if environment_enabled and r.kind in ["tree","flower","seed","grass","shrub"] and grow>0:
		var substrate:Dictionary=Entities.soil_at(self,pos(r.cell))
		if substrate.is_empty(): return
		# Twenty biomass units draw one existing fertility unit. Fractional
		# draw stays on the same soil cell across ticks and save/reload.
		var debt:int=int(substrate.get("growth_nutrient_debt",0))
		grow=mini(grow,maxi(0,int(substrate.fertility)*20-debt))
		var spent:int=(debt+grow)/20
		substrate.growth_nutrient_debt=(debt+grow)%20
		substrate.fertility=int(substrate.fertility)-spent
		totals.soil_growth_nutrient_spent=int(totals.get("soil_growth_nutrient_spent",0))+spent
	r.stock=int(r.stock)+grow
	if r.kind=="tree": totals.leaf_growth+=grow
	elif r.kind=="flower": totals.nectar_growth+=grow
	elif r.kind=="seed": totals.seed_growth=int(totals.get("seed_growth",0))+grow
	elif r.kind=="water": totals.water_growth=int(totals.get("water_growth",0))+grow
	elif r.kind=="grass": totals.grass_growth=int(totals.get("grass_growth",0))+grow
	elif r.kind=="shrub": totals.shrub_growth=int(totals.get("shrub_growth",0))+grow
func bio_sort_actors()->void:
	var ids:=animals.keys()
	if not cohort_clock_members.is_empty():ids=ids.filter(func(uid):return not cohort_clock_members.has(uid))
	if not live_archive_state.is_empty():ids=ids.filter(func(uid):return not live_archive_state.members.has(uid))
	if spatial_motion_enabled:
		# Urgent needs receive the first legitimate path reservation. Ties
		# remain stable by UID. Entertainment/courtship still run afterwards.
		ids.sort_custom(func(x,y):
			var a:Dictionary=animals[x]; var b:Dictionary=animals[y]
			var ax:float=maxf(float(a.hunger)/45.0,float(a.thirst)/60.0)
			var bx:float=maxf(float(b.hunger)/45.0,float(b.thirst)/60.0)
			return ax>bx if ax!=bx else x<y)
	else:ids.sort()
	bio_actor_ids=ids
func bio_actor(id:String)->void:
	var a:Dictionary=animals[id]
	if a.has("projection"):return
	if not a.get("human_job",{}).is_empty():human_pending_ids[id]=true
	if Trainer.contained(a):
		if Trainer.incubating(a):Trainer.incubate(self,a)
		return
	if size_variation_enabled and not a.alive:
		if visible_body(a):
			if not continuous_space_enabled: SpatialMotion.settle_corpse(self,a)
		else:
			if a.attached!="": detach(a)
			a.erase("corpse_height")
		return
	bio_prelude(a)
	var stamp:=Time.get_ticks_usec() if perf_collect else 0
	tick_animal(a)
	if get_meta("detailed_perf",false) and Time.get_ticks_usec()-stamp>50000:
		print("SLOW_BIO_ACTOR uid=",id," species=",a.species_id," activity=",a.activity," duration_us=",Time.get_ticks_usec()-stamp," minute=",minute)
	perf_add("actor_decision",stamp)
	bio_settle(id,a)
func bio_prelude(a:Dictionary)->void:
	Waste.deposit(self,a)
	var stamp:=Time.get_ticks_usec() if perf_collect else 0
	Injury.tick(self,a)
	Realtime.StatusSkill.tick(self,a)
	Realtime.Items.tick(self,a)
	Needs.before_action(a,need_factor())
	if a.has("human_equipment"):HumanNPC.camp_tick(self,a)
	Entities.Thermal.tick(self,a)
	Social.decay(a,need_factor())
	Leisure.decay(a)
	perf_add("actor_needs",stamp)
func bio_settle(id:String,a:Dictionary)->void:
	var stamp:=Time.get_ticks_usec() if perf_collect else 0
	if kanto_test_profile: HomeRanges.settle_individual(self,a)
	if a.activity!="spin": a.spin_minutes=0
	if duel_of(id)=="" and not a.has("rt_air") and not a.has("rt_space") and not a.has("rt_walk") and minute>=int(a.get("ko_recover_at",0)):
		individual.rest_recovery(self,a)
		if a.hp>0 and a.has("caught_by"): a.erase("caught_by")
		# Real rest replenishes one spent PP per hour, not a battle reset.
		if a.alive and not a.is_egg and a.activity in ["rest","sleep"] and minute%60==0 and a.hunger<60 and a.thirst<60 and Vitals.percent(a)>=65:
			for m in a.moves:
				if int(m.pp)<individual.unit(a).max_pp(m.id,int(m.pp_ups)):
					m.pp=int(m.pp)+1; break
	perf_add("actor_settle",stamp)
func bio_archive_next()->bool:
	if live_archive_state.is_empty():return false
	var s:=live_archive_state
	while int(s.cursor)<s.order.size():
		var row:Dictionary=s.groups[s.order[int(s.cursor)]]
		if int(s.member_cursor)>=row.ids.size():
			s.cursor+=1;s.member_cursor=0;live_archive_groups+=1;continue
		if int(s.member_cursor)==0:LiveArchive.plan_supply(self,row)
		var uid:String=row.ids[int(s.member_cursor)];s.member_cursor+=1
		if not animals.has(uid):s.members.erase(uid);return true
		var a:Dictionary=animals[uid]
		if not LiveArchive.can_archive(self,a):
			s.members.erase(uid);s.wakes+=1;bio_actor(uid);bio_normalize(uid);return true
		bio_prelude(a)
		var stamp:=Time.get_ticks_usec() if perf_collect else 0
		LiveArchive.settle(self,a,row)
		perf_add("archive_decision",stamp)
		bio_settle(uid,a);bio_normalize(uid)
		s.settled+=1;live_archive_records+=1
		return true
	return false
func bio_normalize(id:String)->void:
	var a:Dictionary=animals[id]
	Needs.normalize(a)
	for c in Leisure.CATEGORIES: a.activity_saturation[c]=snappedf(float(a.activity_saturation[c]),0.001)
func advance_biology(budget_usec:int=0)->bool:
	if not biology_pending(): return true
	var started:=Time.get_ticks_usec()
	var processed:=0
	var travel_grid:Dictionary={}
	while biology_pending():
		if budget_usec>0 and processed>0 and Time.get_ticks_usec()-started>=budget_usec: break
		processed+=1
		var stamp:=Time.get_ticks_usec() if perf_collect else 0
		match bio_stage:
			0:
				if cohort_travel_cursor<cohort_travel_ids.size():
					var uid:String=cohort_travel_ids[cohort_travel_cursor];cohort_travel_cursor+=1
					if animals.has(uid) and animals[uid].get("rt_walk",{}).has("cohort_departure"):
						if motion_grid_enabled and travel_grid.is_empty():
							travel_grid=SpatialMotion.grid_refresh(self,motion_index_cache);motion_index_cache=travel_grid
						motion_grid=travel_grid
						cohort_travel_arrivals+=Motor.cohort_travel(self,animals[uid],int(minute/5)*realtime_clock_steps())
						motion_grid={}
					cohort_travel_update(uid)
					perf_add("cohort_travel",stamp);continue
				Realtime.Morph.tick(self)
			1: Entities.thaw(self); AmbientTransport.storm(self)
			2: space_segments.clear()
			3: Meat.decay(self)
			4:
				if caves_enabled: Caves.decay(self)
			5:
				if expanded_formal_kanto and staggered_ticklist_enabled and growth_buckets.size()==12:
					bio_resource_ids=growth_buckets[posmod(int(minute/5),12)].keys()
				elif minute%60==0: bio_resource_ids=resources.keys()
				bio_cursor=0
			6:
				if bio_cursor<bio_resource_ids.size():
					var id:String=bio_resource_ids[bio_cursor]; bio_cursor+=1
					if resources.has(id):
						growth_visits+=1;bio_grow(resources[id])
					perf_add("bio_6",stamp)
					continue
				bio_resource_ids=[]
			7:
				Entities.Buildings.advance_jobs(self)
				if minute%60==0 and not Entities.advance_hourly(self,bio_hourly_state):
					perf_add("bio_7",stamp)
					continue
			8:
				if minute%60==0:
					if not bio_hourly_state.has("more"):bio_hourly_state.more={}
					if not Entities.More.advance_hourly(self,bio_hourly_state.more):
						perf_add("bio_8",stamp);continue
			9:
				if minute%60==0 and not Entities.Next.advance_hourly(self,bio_hourly_state):
					perf_add("bio_9",stamp);continue
			10:
				if minute%60==0: Habitat.hourly(self)
			11:
				if minute%60==0: Nests.hourly(self)
			12:
				if minute%60==0: Waste.hourly(self)
			13:
				if not HabitatOwner.advance(self):
					perf_add("habitat_event",stamp);continue
				if not cohort_clock_groups.is_empty():CohortClock.advance(self)
				remote_cohort_state=RemoteCohorts.prepare(self) if get_meta("remote_cohort_enabled",false) else {}
				live_archive_state=LiveArchive.prepare(self,remote_cohort_state) if get_meta("live_archive_enabled",false) and get_meta("local_cohort_policy",false) else {}
				bio_sort_actors(); bio_cursor=0
				# Only build rows on the first admission request of this phase.
				biological_admission_allowed=get_meta("biology_packed_admission",expanded_formal_kanto and animals.size()>=32)
			14:
				if bio_cursor<bio_actor_ids.size():
					var id:String=bio_actor_ids[bio_cursor]; bio_cursor+=1
					if animals.has(id):
						if not biological_admission_allowed:bio_actor(id)
						else:
							var prior_target:String=str(animals[id].get("target",""))
							var prior_events:int=events.size()
							bio_actor(id)
							if not biological_admission_rows.is_empty():
								if events.size()!=prior_events:biological_admission_rows.clear()
								else:
									SpatialMotion.biology_publish(self,biological_admission_rows,id)
									SpatialMotion.biology_publish(self,biological_admission_rows,prior_target)
									var new_target:String=str(animals[id].get("target",""))
									if new_target!=prior_target:SpatialMotion.biology_publish(self,biological_admission_rows,new_target)
					perf_add("bio_14",stamp)
					continue
				if not live_archive_state.is_empty():
					biological_admission_rows.clear();biological_admission_allowed=false
					if bio_archive_next():
						perf_add("bio_archive",stamp)
						continue
			15:
				if not Competition.advance_tick(self,bio_competition_state):
					perf_add("bio_15",stamp)
					continue
				set_meta("autonomous_combat_boundary",true)
				Combat.research_opportunity(self)
				remove_meta("autonomous_combat_boundary")
			16: Social.tick(self,false)
			17:
				if bio_courtship_state.is_empty() and get_meta("remote_cohort_enabled",false):RemoteCohorts.reproduction(self,remote_cohort_state)
				if kanto_test_profile and not Courtship.advance_kanto(self,bio_courtship_state):
					perf_add("bio_17",stamp)
					continue
				Courtship.tick(self,kanto_test_profile)
			18: tick_autonomous_combat()
			19: Tribes.tick(self)
			20:
				if expanded_formal_kanto and minute%60==0: HomeRanges.hourly(self)
			21:
				if expanded_formal_kanto:
					if not Leisure.advance_tick(self,bio_leisure_state):
						perf_add("bio_21",stamp)
						continue
				else: Leisure.tick(self)
			22:
				if EXPERIMENTAL_FLIGHT_SPACE: Flight.settle(self)
				bio_cursor=0
			23:
				if bio_cursor<bio_actor_ids.size():
					var id:String=bio_actor_ids[bio_cursor]; bio_cursor+=1
					if animals.has(id): bio_normalize(id)
					perf_add("bio_23",stamp)
					continue
				if get_meta("cohort_clock_enabled",false):CohortClock.enrol(self,live_archive_state)
				live_archive_wakes+=int(live_archive_state.get("wakes",0));live_archive_state.clear()
				var tail_stamp:=Time.get_ticks_usec() if perf_collect else 0
				HabitatOwner.publish_pending(self);HabitatOwner.admit(self)
				perf_add("bio_tail_habitat",tail_stamp)
				bio_actor_ids=[]; remote_cohort_state.clear();bio_cursor=0;biological_solid_mask_cache.clear();biological_admission_rows.clear();biological_admission_allowed=false
			24:
				# Only a synchronous resident transaction sees the released
				# mutation guard, just as before. Between units the world
				# remains unpublished/pending; no input, time or save can
				# interleave with the rest of the biological transaction.
				bio_stage=-1
				var done:bool=HumanNPC.advance_step(self,human_ready_ids,human_pending_ids,bio_human_state)
				perf_add("bio_tail_humans",stamp)
				if not done:
					bio_stage=24;continue
				human_ready_ids.clear();human_pending_ids.clear();bio_human_state.clear()
				if expanded_formal_kanto:
					LegacyWorld.legendary_daily(self)
					if totals.has(LegacyWorld.LEGENDARY_KEY) and not totals.has(LegacyWorld.LEGENDARY_SIGHT_KEY):
						LegacyWorld.legendary_sighting(self,Entities.Buildings.owner_body(self,Trainer.PLAYER))
				break
		if perf_collect: perf_add("bio_%d"%bio_stage,stamp)
		bio_stage+=1
	bio_slice_count+=1
	bio_last_slice_usec=Time.get_ticks_usec()-started
	return not biology_pending()
func tick() -> void:
	if not initialized: return
	begin_biology()
	advance_biology()

func realtime_clock_steps()->int:
	return CONTINUOUS_CLOCK_STEPS if continuous_space_enabled else 48

# TickList-style exact fast path: no moving bodies, active cooldown,
# field or hostile task means these fixed ticks are provably empty.
# Always stop at the next actual biological transaction.
var exact_idle_batch_enabled:=true
var exact_grid_reuse_enabled:=true
var idle_steps_batched:=0
var exact_inactive_cave_skip_enabled:=true
var exact_combat_grid_enabled:=true
var exact_general_grid_enabled:=true
var combat_grid_refreshes:=0
var combat_grid_reuses:=0
var perf_collect:=false
var perf_times:Dictionary={}
var exact_activity_queue_enabled:=true
var exact_timer_batch_enabled:=true
var activity_queue_scans:=0
var activity_queue_battle_merges:=0
var timer_steps_batched:=0
var native_ground_span_enabled:=false
var lod_motion_waits:=0
var lod_motion_updates:=0
var lod_event_spans:=0
var lod_event_ticks:=0
var lod_event_actor_waits:=0
var native_ground_span_calls:=0
var native_ground_span_steps:=0
var native_ground_span_actor_steps:=0
var motion_event_tracking:=false
var event_motor_queue_enabled:=true
var event_motor_queue_reuses:=0
var event_motor_queue_scans:=0
func note_motion_change(uid:String)->void:
	if motion_event_tracking:motion_event_uids[uid]=true
func event_motor_queue_safe()->bool:
	if not expanded_formal_kanto or not event_motor_queue_enabled or not exact_activity_queue_enabled or not incremental_motion_enabled or motion_barrier():return false
	for session in duels.values():
		if not session.get("rt",{}).get("fields",{}).is_empty():return false
	return true
var motion_event_uids:Dictionary={}
var recent_event_index:Dictionary={}
var recent_event_index_size:=-1
var recent_event_last:Variant=null
func recent_events(kind:String)->Array:
	# A derived view of the authoritative bounded receipt ring, never an
	# additional ledger. Restore validation still reads the original rows.
	if not get_meta("exact_receipt_index",true):return events.filter(func(e):return e.kind==kind)
	if recent_event_index_size!=events.size() or (not events.is_empty() and not is_same(recent_event_last,events.back())):
		recent_event_index.clear()
		for entry in events:
			if not recent_event_index.has(entry.kind):recent_event_index[entry.kind]=[]
			recent_event_index[entry.kind].append(entry)
		recent_event_index_size=events.size();recent_event_last=events.back() if not events.is_empty() else null
	return recent_event_index.get(kind,[])
func perf_add(label:String,start:int)->void:
	if perf_collect: perf_times[label]=int(perf_times.get(label,0))+Time.get_ticks_usec()-start
func cave_motion_active(a:Dictionary)->bool:
	var cave:Dictionary=a.get("underground",{})
	return not cave.is_empty() and (cave.has("motion") or cave.has("point_goal") or (cave.has("local_point") and not (a.get("player_avatar",false) and get_meta("direct_control_uid","")==a.uid)))
# Admission limits apply to new jobs only. Existing authoritative jobs
# drain normally (including saves made before the limit was introduced).
# No new persistent queue or clock; blocked intentions are retried by
# the existing biological and player schedulers.
const WORK_MOTION_LIMIT:=64
const WORK_SPACE_LIMIT:=32
const WORK_COMBAT_LIMIT:=16
const WORK_CARRIER_LIMIT:=24
var work_motion_deferred:=0
var work_combat_deferred:=0
var work_carrier_deferred:=0
func tick_autonomous_combat()->void:
	set_meta("autonomous_combat_boundary",true)
	Combat.tick(self)
	remove_meta("autonomous_combat_boundary")
func work_limits_enabled()->bool:
	return expanded_formal_kanto and get_meta("work_limits_enabled",true)
func work_priority(a:Dictionary)->bool:
	return a.get("trainer_id","")!="" or Defense.active(a) or rampage_ids.has(a.uid) or float(a.hunger)>=75.0 or float(a.thirst)>=78.0 or a.has("rt_air") or SpatialMotion.airborne(a)
func work_near(a:Dictionary)->bool:
	return player_obstacle.x>=0 and distance(pos(a.cell),player_obstacle)<=12
func work_motion_counts(stop:Vector2i=Vector2i(2147483647,2147483647))->Vector2i:
	var count:=Vector2i.ZERO
	for a in animals.values():
		if a.has("rt_space"):count.x+=1;count.y+=1
		elif a.has("rt_walk") and not a.rt_walk.has("cohort_departure"):count.x+=1
		# Admission only needs the exact threshold proof. The diagnostic
		# caller still obtains the full counts with the default bounds.
		if count.x>=stop.x or count.y>=stop.y:break
	return count
func admit_motion(a:Dictionary,spatial:bool)->bool:
	if not work_limits_enabled() or work_priority(a):note_motion_change(a.uid);return true
	var reserve:=0 if work_near(a) else 8
	var stop:=Vector2i(WORK_MOTION_LIMIT-reserve,WORK_SPACE_LIMIT-reserve if spatial else 2147483647)
	var n:=work_motion_counts(stop)
	if n.x>=stop.x or n.y>=stop.y:
		work_motion_deferred+=1
		return false
	note_motion_change(a.uid);return true
func work_combat_count()->int:
	var count:=0
	for s in duels.values():count+=s.ids.size()
	return count
func admit_combat(ids:Array,urgent:bool=false)->bool:
	if get_meta("human_hostile_uid","") in ids:return false
	for uid in ids:wake_cohort_actor(uid)
	if not work_limits_enabled():return true
	var existing:Dictionary={}
	for s in duels.values():
		for uid in s.ids:existing[uid]=true
	var priority:=urgent
	for uid in ids:
		if animals.has(uid) and work_priority(animals[uid]):priority=true
		existing[uid]=true
	if existing.size()>WORK_COMBAT_LIMIT-(0 if priority else 4):
		work_combat_deferred+=1
		return false
	return true
func work_carrier_cost(p:Dictionary)->int:
	if p.is_empty() or not (Realtime.Program.has_vm(p) or Realtime.Program.has_payload(p) or p.has("formation") or p.has("split")):return 0
	return maxi(1,Realtime.Program.Delivery.children(p).size())
func work_carrier_count()->int:
	var n:=world_fields.size()
	for s in duels.values():
		for m in s.get("rt",{}).get("motors",{}).values():n+=work_carrier_cost(m.get("attack",{}).get("program",{}))
		for f in s.get("rt",{}).get("fields",{}).values():n+=work_carrier_cost(f.get("attack",{}).get("program",{}))
	return n
func admit_carrier(a:Dictionary,p:Dictionary)->bool:
	if not work_limits_enabled():return true
	var cost:=work_carrier_cost(p)
	if cost==0:return true
	if work_carrier_count()+cost>WORK_CARRIER_LIMIT-(0 if work_priority(a) else 6):
		work_carrier_deferred+=1
		return false
	return true
var cohort_travel_ids:Array=[]
var cohort_travel_cursor:=0
var cohort_travel_arrivals:=0
var cohort_travel_reconcile_token:Array=[]
# Derived membership of canonical deferred walks, not an arrival prediction.
# The biology boundary still settles elapsed motion through the native motor.
func cohort_travel_update(uid:String)->void:
	var job:Dictionary=animals.get(uid,{}).get("rt_walk",{})
	if job.has("cohort_departure"):task_calendar.schedule("cohort_travel",uid,int(job.cohort_departure))
	else:task_calendar.cancel("cohort_travel",uid)
func cohort_travel_reconcile()->void:
	var token:Array=[minute,get_meta("cohort_travel_enabled",false),get_meta("lod_motion_focus",Vector2i(-1,-1)),get_meta("lod_motion_radius",32),player_obstacle,world_fields.size(),field_runners.size(),rampage_ids.size(),duels.size()]
	if token==cohort_travel_reconcile_token:return
	cohort_travel_reconcile_token=token
	for uid in task_calendar.lane("cohort_travel").members.keys():
		var a:Dictionary=animals.get(uid,{})
		if a.get("rt_walk",{}).has("cohort_departure") and not Motor.cohort_travel_eligible(self,a,a.rt_walk):a.rt_walk.erase("cohort_departure")
		cohort_travel_update(uid)
func motor_active(a:Dictionary)->bool:
	return (a.has("underground") and (not exact_inactive_cave_skip_enabled or cave_motion_active(a))) or (a.has("rt_walk") and not a.rt_walk.has("cohort_departure")) or (continuous_space_enabled and (a.has("rt_air") or a.has("rt_space") or a.has("corpse_height")))
# The same sorted native motor selection for each span and fixed-step fallback.
func active_motor_ids(excluded:Dictionary={},candidates:Variant=null)->Array:
	var ids:Array=[]
	for uid in (animals if candidates==null else candidates):
		if not excluded.has(uid) and (candidates==null or animals.has(uid)) and motor_active(animals[uid]):ids.append(uid)
	ids.sort()
	return ids
func motion_barrier()->bool:
	return not world_fields.is_empty() or not field_runners.is_empty() or not rampage_ids.is_empty() or not field_requests.is_empty() or not coherent_queue.is_empty()
func isolated_motion_queue()->bool:
	if not expanded_formal_kanto or not exact_activity_queue_enabled or not incremental_motion_enabled or not exact_grid_reuse_enabled or motion_barrier():return false
	for s in duels.values():
		if s.get("group",false) or not s.get("rt",{}).get("fields",{}).is_empty():return false
	return true
func add_combat_motion_candidates(out:Dictionary)->void:
	for s in duels.values():
		for uid in s.ids:out[uid]=true
# Discover the actual active work once on a committed ownership boundary.
# The fixed-step executor consumes these same sorted motors and timers;
# no per-idle-body work is admitted between boundaries.
func fixed_work_set(excluded:Dictionary={})->Dictionary:
	var motors:Array=[];var clocks:Array=[];var idle:=true
	for uid in animals:
		var a:Dictionary=animals[uid]
		if motor_active(a):
			idle=false
			if not excluded.has(uid):motors.append(uid)
		if skill_clock_active(a):clocks.append(uid)
		if not exact_timer_batch_enabled:
			var clock:Dictionary=a.get("skill_clock",{})
			if int(clock.get("delay",0))>0 or not clock.get("cooldowns",{}).is_empty():idle=false
	motors.sort()
	return {"motors":motors,"clocks":clocks,"idle":idle and expanded_formal_kanto and exact_idle_batch_enabled and duels.is_empty() and not motion_barrier()}

# Advance directly to the next actual coarse job deadline. This is an
# exact scheduling optimization of the 10Hz policy, not a second model.
# Any live combat, field, cave movement, close/owned actor or unknown job
# is an ordering barrier and retains the original fixed-step path.
func cohort_decision(a:Dictionary)->bool:
	# A hungry ordinary cohort actor may attempt several adjacent swept
	# edges in one decision. Reuse one exact stationary-body admission
	# view rather than packing every other body for every edge. The scope
	# excludes hunting and special transactions which can alter peers.
	if not get_meta("cohort_scoped_admission",false) or biological_admission_allowed or bio_stage!=14 or not space_segments.is_empty() or not motion_grid.is_empty() or not remote_cohort_state.get("members",{}).has(a.uid) or a.hunger<30 or a.thirst>=60 or Profiles.air_support(a) or Profiles.hunts(a) or Profiles.aquatic_resident(a) or Profiles.get_profile(a).get("diet","") not in ["tree","grass","seed","flower"]:
		return RemoteCohorts.act(self,a,remote_cohort_state)
	biological_admission_allowed=true
	biological_admission_rows.clear()
	var handled:=RemoteCohorts.act(self,a,remote_cohort_state)
	biological_admission_rows.clear();biological_admission_allowed=false
	return handled

## Mixed realtime/deadline queues. Park ordinary autonomous jobs until
## their actual cadence expires; active combat keeps its own fixed queue.
## The ephemeral buckets never become a second saved state. Materialize
## accrued waits at every public call and biological transaction boundary.
var mixed_motion_parked:=0
var mixed_motion_skipped:=0
var mixed_motion_woken:=0
var persistent_parked:Dictionary={}
var persistent_deadline_spans:=0
var persistent_deadline_ticks:=0
func mixed_tick()->int:return int(minute/5)*realtime_clock_steps()+rt_subtick

# Ground, air and reserved cave edges are all the same deadline owner.
# The only medium-specific operation is reading the canonical job and
# computing its already-defined cadence.
func motion_job(a:Dictionary,medium:String)->Dictionary:
	if medium=="cave":return a.get("underground",{}).get("motion",{})
	return a.get(medium,{})

func motion_medium(a:Dictionary)->String:
	return "cave" if a.has("underground") else "rt_walk" if a.has("rt_walk") else "rt_space"

func motion_cadence(a:Dictionary,job:Dictionary,medium:String)->int:
	if job.is_empty():return 0
	if medium=="cave":return 6 if Caves.lod_eligible(self,a) else 0
	return Motor.job_cadence(self,a,job,medium=="rt_space")

func motion_still_eligible(a:Dictionary,job:Dictionary,medium:String)->bool:
	if medium=="cave":return Caves.lod_eligible(self,a)
	return Motor.lod_eligible(self,a,job,medium=="rt_space") or medium=="rt_walk" and Motor.arrival_eligible(self,a,job)

func mixed_reconcile(through:int)->void:
	# External commands can replace a job or bring it into the camera tier
	# between process calls. A stale queue entry cannot move that body.
	var isolated:=persistent_parked.is_empty() or isolated_motion_queue()
	for uid in persistent_parked.keys():
		var row:Dictionary=persistent_parked[uid];var a:Dictionary=animals.get(uid,{})
		var job:Dictionary=motion_job(a,row.medium)
		if a.is_empty() or not is_same(job,row.job):
			persistent_parked.erase(uid);task_calendar.cancel("motion",uid);continue
		if not isolated or not motion_still_eligible(a,job,row.medium) or int(row.due)<=through:
			mixed_release(uid,through,persistent_parked)

func mixed_project_snapshot(records:Dictionary)->void:
	var through:=mixed_tick()
	for uid in persistent_parked:
		var row:Dictionary=persistent_parked[uid];var a:Dictionary=animals.get(uid,{})
		if a.is_empty() or not records.has(uid):continue
		if not is_same(motion_job(a,row.medium),row.job):continue
		var target:Dictionary=motion_job(records[uid],row.medium)
		if target.is_empty():continue
		var elapsed:=maxi(0,through-int(row.since))
		if elapsed>0:target.lod_wait=int(row.wait)+elapsed

func mixed_empty_span(parked:Dictionary,limit:int)->int:
	if limit<1 or parked.is_empty() or not duels.is_empty() or not isolated_motion_queue():return 0
	var now:=mixed_tick();var due:int=task_calendar.next_due("motion")
	return limit if due<0 else clampi(due-now-1,0,limit)
func mixed_park(a:Dictionary,at:int,parked:Dictionary)->bool:
	if a.has("rt_air") or a.has("corpse_height") or a.has("trainer_id") or a.has("quest_id") or str(a.get("nickname",""))!="":return false
	var medium:=motion_medium(a)
	var job:Dictionary=motion_job(a,medium)
	var cadence:=motion_cadence(a,job,medium)
	if cadence==0:return false
	var waited:int=job.get("lod_wait",0)
	if waited+1>=cadence:return false
	var due:=at+cadence-waited-1
	parked[a.uid]={"job":job,"medium":medium,"since":at-1,"wait":waited,"due":due}
	task_calendar.schedule("motion",a.uid,due);mixed_motion_parked+=1
	return true

func mixed_release(uid:String,through:int,parked:Dictionary)->void:
	if not parked.has(uid):return
	var row:Dictionary=parked[uid];parked.erase(uid)
	task_calendar.cancel("motion",uid)
	var a:Dictionary=animals.get(uid,{})
	if a.is_empty():return
	var job:Dictionary=motion_job(a,row.medium)
	if not is_same(job,row.job):return
	var elapsed:=maxi(0,through-int(row.since))
	if elapsed>0:
		job.lod_wait=int(row.wait)+elapsed;lod_motion_waits+=elapsed;mixed_motion_skipped+=elapsed
	mixed_motion_woken+=1

func mixed_flush(through:int,parked:Dictionary)->void:
	for uid in parked.keys():mixed_release(uid,through,parked)
	task_calendar.clear_phase("motion")

## Same motion dispatcher for fixed ticks and elapsed event deadlines.
## A deadline changes when a job runs, never who owns its motion.
func advance_actor_motion(a:Dictionary)->bool:
	if a.has("underground"):Caves.advance(self,a)
	elif continuous_space_enabled and not a.alive and a.has("corpse_height") and visible_body(a):Motor.advance_corpse(self,a)
	elif continuous_space_enabled and a.has("rt_air") and duel_of(a.uid)=="":Motor.recover_air(self,a)
	elif a.has("rt_walk"):
		var steps:int=Motor.lod_steps(self,a,a.rt_walk,false)
		if steps==0:return false
		Motor.advance_walk(self,a,steps)
	elif continuous_space_enabled and a.has("rt_space"):
		var bout:Dictionary=duels.get(duel_of(a.uid),{})
		if a.rt_space.get("action")=="skill_medium" and not bout.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{}).is_empty():return true
		if bout.get("water_combat",false) or (bout.get("spatial_bout",false) and a.rt_space.get("action")=="water_dive"):Motor.respiration_step(self,a,a.rt_space)
		else:
			var steps:int=Motor.lod_steps(self,a,a.rt_space,true)
			if steps==0:return false
			Motor.advance_space(self,a,steps)
	return true
func advance_realtime(seconds:float,budget_usec:int=0,max_steps:int=240)->int:
	if not realtime_combat_enabled or not initialized or not is_finite(seconds) or seconds<0.0 or (seconds==0.0 and rt_fraction<Motor.DT and not biology_pending()): return 0
	# Deferred habitat travel has no fixed-step motor. External changes
	# (camera, custody, danger, fields) restore detailed ownership first.
	cohort_travel_reconcile()
	# Resident inputs may span presentation calls. Each candidate is checked
	# against live job state and the static geometry epoch before reuse.
	rt_fraction+=seconds; var flags:=0
	var started:=Time.get_ticks_usec()
	# Finish the earlier biological transaction before accepting any new
	# physical step. Wall-time admission remains bounded in the scene.
	if biology_pending():
		if not advance_biology(budget_usec): return flags
		flags|=1
		if budget_usec>0 and Time.get_ticks_usec()-started>=budget_usec: return flags
	# Carry excess time instead of silently losing physics steps on a slow frame.
	var count:=mini(clampi(max_steps,0,240),floori((rt_fraction+0.00000001)*Motor.HZ))
	var i:=0
	var quiet_grid:Dictionary={}
	var phase_grid:Dictionary={}
	var active_motors:Array=[]
	var active_motors_valid:=false
	var clock_queue:Array=[]
	var clock_queue_valid:=false
	var can_batch:=false
	var next_span_attempt:=0
	# The historic lod_event_queue option now selects the same calendar,
	# not an alternate all-movers planning/execution path.
	var mixed:bool=(get_meta("mixed_motion_deadlines",false) and get_meta("local_cohort_policy",false) or get_meta("lod_event_queue",false)) and int(get_meta("lod_motion_stride",1))==6
	var persistent:bool=mixed and get_meta("persistent_motion_deadlines",false)
	# Select the execution policy once, before the fixed-step loop. The
	# formal model uses the deadline queue; explicitly enabled historical
	# experiments must not compete with it on every empty step.
	var fixed_native:bool=int(get_meta("lod_motion_stride",1))==1
	var native_run:bool=(fixed_native or get_meta("native_mixed_ground_run",false)) and get_meta("native_ground_run",false) and native_index_enabled and native_collision_enabled
	var native_batch:bool=fixed_native and native_batch_enabled and native_index_enabled and native_collision_enabled
	var native_span:bool=fixed_native and native_ground_span_enabled
	if not persistent and not persistent_parked.is_empty():mixed_flush(mixed_tick(),persistent_parked)
	var parked:Dictionary=persistent_parked if persistent else {}
	if persistent:mixed_reconcile(mixed_tick())
	if count==0:return flags
	var active:=fixed_work_set(parked)
	active_motors=active.motors;clock_queue=active.clocks
	clock_queue_valid=expanded_formal_kanto and staggered_ticklist_enabled
	active_motors_valid=isolated_motion_queue() or event_motor_queue_safe()
	can_batch=active.idle
	while i<count:
		if budget_usec>0 and i>0 and Time.get_ticks_usec()-started>=budget_usec: break
		if mixed and active_motors_valid and active_motors.is_empty():
			var span:=mixed_empty_span(parked,mini(count-i,realtime_clock_steps()-rt_subtick-1))
			if span>0:
				if not clock_queue_valid:clock_queue=active_skill_clocks();clock_queue_valid=true
				clock_queue=advance_skill_clock_span(clock_queue,span)
				rt_fraction=maxf(0.0,rt_fraction-Motor.DT*span);i+=span;rt_subtick+=span
				persistent_deadline_spans+=1;persistent_deadline_ticks+=span
				lod_event_spans+=1;lod_event_ticks+=span
				continue
		if can_batch:
			var span:=mini(count-i,realtime_clock_steps()-rt_subtick)
			if exact_timer_batch_enabled:
				if not clock_queue_valid:clock_queue=active_skill_clocks();clock_queue_valid=true
				if not clock_queue.is_empty():
					clock_queue=advance_skill_clock_span(clock_queue,span)
					timer_steps_batched+=span
			rt_fraction=maxf(0.0,rt_fraction-Motor.DT*span)
			i+=span; rt_subtick+=span; idle_steps_batched+=span
			if rt_subtick>=realtime_clock_steps():
				rt_subtick=0
				if expanded_formal_kanto and budget_usec>0:
					begin_biology()
					if not advance_biology(maxi(1,budget_usec-int(Time.get_ticks_usec()-started))): break
				else: tick()
				flags|=1
				if i<count:
					active=fixed_work_set(parked);active_motors=active.motors;clock_queue=active.clocks;can_batch=active.idle
					clock_queue_valid=expanded_formal_kanto and staggered_ticklist_enabled;active_motors_valid=isolated_motion_queue() or event_motor_queue_safe()
			continue
		if native_span and i>=next_span_attempt and continuous_ground_enabled and duels.is_empty() and isolated_motion_queue():
			var span_ids:Array=[]
			if active_motors_valid:span_ids=active_motors
			else:span_ids=active_motor_ids()
			var maximum:=mini(16,mini(count-i,realtime_clock_steps()-rt_subtick-1))
			var processed:=Motor.advance_ground_span(self,span_ids,maximum)
			if processed>0:
				if not clock_queue_valid:clock_queue=active_skill_clocks();clock_queue_valid=true
				clock_queue=advance_skill_clock_span(clock_queue,processed)
				for j in range(processed):rt_fraction=maxf(0.0,rt_fraction-Motor.DT)
				i+=processed;rt_subtick+=processed
				active_motors=span_ids;active_motors_valid=true
				phase_grid={};quiet_grid={};motion_grid={}
				next_span_attempt=i+1
				continue
			next_span_attempt=i+8
		i+=1
		var combat_candidates:Dictionary={}
		var isolated_queue:=isolated_motion_queue()
		var event_queue:=not isolated_queue and event_motor_queue_safe()
		if isolated_queue or event_queue:
			add_combat_motion_candidates(combat_candidates)
			motion_event_uids.clear();motion_event_tracking=true
		rt_fraction=maxf(0.0,rt_fraction-Motor.DT)
		var stamp:=Time.get_ticks_usec() if perf_collect else 0
		if not rampage_ids.is_empty() or not world_fields.is_empty():
			phase_grid.clear(); quiet_grid={}
		if not rampage_ids.is_empty() and rt_subtick%12==0: Rampage.step(self)
		# Scoped ThingGrid: no cross-biology or cross-frame stale state.
		var scoped_grid:bool=expanded_formal_kanto and motion_grid_enabled and exact_combat_grid_enabled and rampage_ids.is_empty() and world_fields.is_empty()
		if scoped_grid and not duels.is_empty():
			if phase_grid.is_empty():
				phase_grid=SpatialMotion.grid_refresh(self,motion_index_cache)
				motion_index_cache=phase_grid; combat_grid_refreshes+=1
			else: combat_grid_reuses+=1
			motion_grid=phase_grid
		var quiet_clock:bool=expanded_formal_kanto and staggered_ticklist_enabled and (duels.is_empty() or exact_combat_clock_queue_enabled) and world_fields.is_empty() and field_runners.is_empty() and rampage_ids.is_empty()
		if quiet_clock:
			if not clock_queue_valid: clock_queue=active_skill_clocks()
			# All duel members may pay a new skill cost this step. Retain
			# them even if the duel settles before the next fixed step.
			if not duels.is_empty():
				for session in duels.values():
					for uid in session.ids:
						if uid not in clock_queue:clock_queue.append(uid)
			clock_queue_visits+=clock_queue.size()
			# Empty combat dispatch has no authority over ordinary movement.
			# Cooldowns are elapsed timers; run their existing owner directly.
			if duels.is_empty() and field_requests.is_empty() and coherent_queue.is_empty() and not has_meta("trainer_pending_recalls"):
				if not clock_queue.is_empty():advance_skill_clock_span(clock_queue,1)
			else:
				if Realtime.fixed_step(self,clock_queue): flags|=2
				if not clock_queue.is_empty():advance_skill_clock_span(clock_queue,0)
			clock_queue_valid=world_fields.is_empty() and field_runners.is_empty() and rampage_ids.is_empty()
		else:
			if Realtime.fixed_step(self): flags|=2
			clock_queue_valid=false
		if has_meta("dynamax_projected"):Realtime.TransformSkill.SpecialBattle.refresh_all(self)
		perf_add("realtime_combat",stamp)
		stamp=Time.get_ticks_usec() if perf_collect else 0
		if not world_fields.is_empty():
			phase_grid.clear(); motion_grid={}
		if not world_fields.is_empty() or has_meta("construct_support"):WorldFields.step(self)
		if not field_runners.is_empty():Realtime.EntityRuntime.prune(self)
		isolated_queue=isolated_queue and isolated_motion_queue()
		event_queue=event_queue and event_motor_queue_safe()
		motion_event_tracking=event_queue or isolated_queue
		if isolated_queue or event_queue:
			add_combat_motion_candidates(combat_candidates)
			combat_candidates.merge(motion_event_uids,true)
		if not motion_grid.is_empty(): phase_grid=motion_grid
		motion_grid={}
		perf_add("world_fields",stamp)
		stamp=Time.get_ticks_usec() if perf_collect else 0
		if continuous_ground_enabled:
			# Wake affected combat actors before processing the ordinary
			# sorted motor queue. A field or other nonlocal owner is a barrier.
			var due_ids:Dictionary={}
			var step_at:=mixed_tick()+1
			if mixed:
				if not isolated_queue:
					for uid in parked.keys():due_ids[uid]=true
					mixed_flush(step_at-1,parked)
				else:
					for uid in task_calendar.due("motion",step_at):
						if parked.has(uid) and int(parked[uid].due)<=step_at:due_ids[uid]=true
						else:task_calendar.cancel("motion",uid)
					for uid in combat_candidates:
						if parked.has(uid):due_ids[uid]=true
					for uid in due_ids:mixed_release(uid,step_at-1,parked)
			var moving:Array=[]
			if active_motors_valid and (event_queue or isolated_queue or (duels.is_empty() and world_fields.is_empty() and field_runners.is_empty() and rampage_ids.is_empty())):
				moving=active_motors; motor_queue_reuses+=1
				if event_queue:event_motor_queue_reuses+=1
				if (isolated_queue or event_queue) and not combat_candidates.is_empty():
					var members:Dictionary={}
					for uid in moving:members[uid]=true
					members.merge(combat_candidates,true)
					if mixed:
						moving=members.keys();moving.sort()
					else:moving=active_motor_ids({},members)
					activity_queue_battle_merges+=1
			else:
				activity_queue_scans+=1
				if event_queue:event_motor_queue_scans+=1
				moving=active_motor_ids()
			if mixed:
				# The native queue is already unique and sorted. Merge only
				# when a deadline/interaction actually adds a candidate.
				if not due_ids.is_empty():
					var selected:Dictionary={}
					for uid in moving:selected[uid]=true
					selected.merge(due_ids,true);moving=selected.keys();moving.sort()
				var admitted:Array=[]
				for uid in moving:
					if parked.has(uid) or not animals.has(uid) or not motor_active(animals[uid]):continue
					if isolated_queue and not due_ids.has(uid) and mixed_park(animals[uid],step_at,parked):continue
					admitted.append(uid)
				moving=admitted
			active_motors_valid=false
			var reuse:bool=expanded_formal_kanto and exact_grid_reuse_enabled and duels.is_empty() and world_fields.is_empty() and field_runners.is_empty() and rampage_ids.is_empty()
			if reuse:
				for uid in moving:
					var candidate:Dictionary=animals[uid]
					var dry_space:bool=candidate.has("rt_space") and candidate.alive and int(candidate.hp)>0 and candidate.attached=="" and candidate.rt_space.get("tree","")=="" and candidate.rt_space.get("action","") in ["fly","hop","roll","food_approach","drink_approach"]
					if (not candidate.has("rt_walk") and not dry_space) or candidate.has("underground") or candidate.has("rt_air") or candidate.has("corpse_height"):
						reuse=false; break
			if not reuse: quiet_grid={}
			var general_grid:bool=expanded_formal_kanto and motion_grid_enabled and exact_general_grid_enabled and rampage_ids.is_empty() and world_fields.is_empty() and (duels.is_empty() or scoped_grid)
			if expanded_formal_kanto and motion_grid_enabled and (moving.size()>=4 or ((reuse or general_grid) and not moving.is_empty())):
				if general_grid and not phase_grid.is_empty():
					motion_grid=phase_grid
				elif reuse and not quiet_grid.is_empty():
					motion_grid=quiet_grid
				elif incremental_motion_enabled:
					motion_index_cache=SpatialMotion.grid_refresh(self,motion_index_cache)
					motion_grid=motion_index_cache
				else: motion_grid=SpatialMotion.grid_build(self)
			var retain_queue:bool=expanded_formal_kanto and incremental_motion_enabled and (reuse or isolated_queue or event_queue)
			var next_motors:Array=[]
			perf_add("motor_index",stamp)
			stamp=Time.get_ticks_usec() if perf_collect else 0
			var motor_cursor:=0
			while motor_cursor<moving.size():
				if native_run and (isolated_queue or scoped_grid) and space_segments.is_empty() and not motion_grid.is_empty():
					var run_count:int=Motor.advance_ground_run(self,moving,motor_cursor)
					if run_count!=0:
						var consumed:=absi(run_count)
						for k in range(motor_cursor,motor_cursor+consumed):
							var moved:Dictionary=animals[moving[k]]
							if moved.has("rt_walk"):next_motors.append(moved.uid)
						motor_cursor+=consumed
						# A negative count is an accepted prefix ending at an
						# event barrier. Execute that exact actor through fallback
						# instead of repacking the same suffix again.
						if run_count>0 or motor_cursor>=moving.size():continue
				if native_batch and retain_queue and duels.is_empty() and world_fields.is_empty() and field_runners.is_empty() and rampage_ids.is_empty() and space_segments.is_empty():
					var count_batched:int=Motor.advance_walk_batch(self,moving,motor_cursor)
					if count_batched>0:
						for k in range(motor_cursor,motor_cursor+count_batched):
							var moved:Dictionary=animals[moving[k]]
							if moved.has("rt_walk"): next_motors.append(moved.uid)
						motor_cursor+=count_batched
						continue
				var uid:String=moving[motor_cursor]
				motor_cursor+=1
				# A fallback owns this actor's job. Keep unrelated packed runs:
				# their membership and live input checks run before each use.
				if not native_ground_phase_cache.is_empty():
					for group in native_ground_phase_cache.keys():
						if uid in native_ground_phase_cache[group].uids:native_ground_phase_cache.erase(group)
				var a:Dictionary=animals[uid]
				var walk_before:Dictionary=a.get("rt_walk",{})
				# In a quiet isolated world the same motor owns every medium.
				# New jobs are reported by admission/receipts, not by a global
				# rescan after each ordinary cave/space step.
				var tracked:bool=isolated_queue and duels.is_empty()
				if not tracked:
					if a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty() or a.attached!="" or a.has("underground"):retain_queue=false
					if (isolated_queue or event_queue) and not reuse and (a.has("rt_space") or a.has("corpse_height") or a.has("rt_air") and duel_of(uid)==""):retain_queue=false
				if not advance_actor_motion(a):next_motors.append(uid);continue
				# A continuing ground job publishes its accepted coordinate inside
				# Motor.move. Completion/cancellation and other media still refresh.
				if not motion_grid.is_empty() and (walk_before.is_empty() or not is_same(walk_before,a.get("rt_walk",{}))): SpatialMotion.grid_update(self,motion_grid,a)
				if motor_active(a): next_motors.append(uid)
			if (event_queue or isolated_queue) and retain_queue and event_motor_queue_safe() and not motion_event_uids.is_empty():
				var changed:Dictionary={}
				for uid in next_motors:changed[uid]=true
				changed.merge(motion_event_uids,true)
				for uid in parked:changed.erase(uid)
				next_motors=active_motor_ids({},changed)
			elif (event_queue or isolated_queue) and not event_motor_queue_safe():retain_queue=false
			active_motors=next_motors; active_motors_valid=retain_queue
			if general_grid and not motion_grid.is_empty(): phase_grid=motion_grid
			quiet_grid=motion_grid if reuse else {}
			motion_grid={}
			perf_add("motor_execution",stamp)
			if active_motors_valid and active_motors.is_empty() and parked.is_empty():
				can_batch=expanded_formal_kanto and exact_idle_batch_enabled and duels.is_empty() and not motion_barrier() and (exact_timer_batch_enabled or clock_queue_valid and clock_queue.is_empty())
		motion_event_tracking=false
		rt_subtick+=1
		if rt_subtick>=realtime_clock_steps():
			if mixed:mixed_flush(mixed_tick(),parked)
			rt_subtick=0; quiet_grid={}; phase_grid={}; active_motors_valid=false;clock_queue_valid=false
			if expanded_formal_kanto and budget_usec>0:
				begin_biology()
				if not advance_biology(maxi(1,budget_usec-int(Time.get_ticks_usec()-started))): break
			else: tick()
			flags|=1
			if i<count:
				active=fixed_work_set(parked);active_motors=active.motors;clock_queue=active.clocks;can_batch=active.idle
				clock_queue_valid=expanded_formal_kanto and staggered_ticklist_enabled;active_motors_valid=isolated_motion_queue() or event_motor_queue_safe()
	if mixed and not persistent:mixed_flush(mixed_tick(),parked)
	return flags

func snapshot_static_table(key:String,source:Dictionary,prior:Dictionary)->Dictionary:
	if prior.has(key) and prior[key]==source:return prior[key]
	return source.duplicate(true)
func snapshot(transfer_static:Dictionary={}) -> Dictionary:
	if has_meta("dynamax_projected"):Realtime.TransformSkill.SpecialBattle.refresh_all(self)
	var result:Dictionary={"schema":4,"minute":minute,"next_uid":next_uid,"resources":snapshot_static_table("resources",resources,transfer_static),"animals":animals.duplicate(true),"water_cells":snapshot_static_table("water_cells",water_cells,transfer_static),"events":events.duplicate(true),"totals":totals.duplicate(true),"rng_seed":str(rng.seed),"rng_state":str(rng.state),"activities":activities.duplicate(true),"next_activity":next_activity,"duels":duels.duplicate(true),"next_duel":next_duel,"tribes":tribes.duplicate(true),"next_tribe":next_tribe,"size_variation_enabled":size_variation_enabled}
	if not cohort_clock_members.is_empty():CohortClock.project_snapshot(self,result.animals)
	if not habitat_records.is_empty():HabitatOwner.snapshot_records(self,result.animals)
	if not persistent_parked.is_empty():mixed_project_snapshot(result.animals)
	if not trainers.is_empty(): result.trainers=trainers.duplicate(true)
	if not regional_history.is_empty():result.regional_history=regional_history.duplicate(true)
	if not population_retired.is_empty():result.population_retired=population_retired.duplicate(true)
	if not field_requests.is_empty(): result.field_requests=field_requests.duplicate(true)
	if not world_fields.is_empty(): result.world_fields=world_fields.duplicate(true)
	if kanto_test_profile: result.test_profile="kanto_large_v3" if expanded_formal_kanto else "kanto_large_v2"
	if expanded_formal_kanto: result.home_ranges=home_ranges.duplicate(true)
	if environment_enabled: result.soil=snapshot_static_table("soil",soil,transfer_static)
	if not ambient_energy.is_empty():
		result.ambient_energy=ambient_energy.duplicate(true); result.ambient_minute=ambient_minute
	if caves_enabled:
		result.caves=snapshot_static_table("caves",caves,transfer_static); result.next_cave=next_cave
	if realtime_combat_enabled:
		result.realtime_combat_enabled=true; result.rt_subtick=rt_subtick; result.rt_segments={}
		if continuous_ground_enabled: result.continuous_ground_enabled=true
		if continuous_space_enabled: result.continuous_space_enabled=true
		for uid in space_segments:
			var seg:Dictionary=space_segments[uid]
			if int(seg.minute)==minute:
				result.rt_segments[uid]={"minute":minute,"from":[seg.from.x,seg.from.y,seg.from.z],"to":[seg.to.x,seg.to.y,seg.to.z]}
	return result

func _restore_failure(reason:String)->bool:
	if "--restore-diagnostics" in OS.get_cmdline_user_args():print("WORLD_RESTORE_REJECT ",get_meta("region_id","local")," ",reason)
	return false

func restore(s:Variant,materialize:bool=true,unchanged_transfer_static:bool=false) -> bool:
	if not s is Dictionary or not Combat.integral(s.get("schema")) or int(s.schema) not in [1,2,3,4]: return _restore_failure("3346: if not s is Dictionary or not Combat.integral(s.get(\"schema\")) or int(s.schema) not in [1,2,3,4]:")
	if str(s.get("test_profile",""))!=(("kanto_large_v3" if expanded_formal_kanto else "kanto_large_v2") if kanto_test_profile else ""): return _restore_failure("3347: if str(s.get(\"test_profile\",\"\"))!=((\"kanto_large_v3\" if expanded_formal_kanto else \"kanto_large_v2\") if kanto_test_profile else \"\"):")
	if expanded_formal_kanto and not HomeRanges.valid(self,s.get("home_ranges",{}),int(s.get("minute",0))): return _restore_failure("3348: if expanded_formal_kanto and not HomeRanges.valid(self,s.get(\"home_ranges\",{}),int(s.get(\"minute\",0))):")
	if not individual.load_family(kanto_test_profile): return _restore_failure("3349: if not individual.load_family(kanto_test_profile):")
	if kanto_test_profile and kanto_catalog.is_empty():
		var parsed:Variant=Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
		if not parsed is Dictionary or not parsed.get("native_evolution_edges") is Array: return _restore_failure("3352: if not parsed is Dictionary or not parsed.get(\"native_evolution_edges\") is Array:")
		kanto_catalog=parsed.duplicate(true)
	if rodent_family_enabled and (not caves_enabled or (not kanto_test_profile and not individual.load_rodents())): return _restore_failure("3354: if rodent_family_enabled and (not caves_enabled or (not kanto_test_profile and not individual.load_rodents())):")
	var size_mode:Variant=s.get("size_variation_enabled",false)
	if not size_mode is bool or (size_mode and not spatial_motion_enabled): return _restore_failure("3356: if not size_mode is bool or (size_mode and not spatial_motion_enabled):")
	var rt_mode:Variant=s.get("realtime_combat_enabled",false)
	if not rt_mode is bool or (rt_mode and (not size_mode or not realtime_combat_enabled or not Combat.integral(s.get("rt_subtick")) or s.rt_subtick<0)): return _restore_failure("3358: if not rt_mode is bool or (rt_mode and (not size_mode or not realtime_combat_enabled or not Combat.integral(s.get(\"rt_subtick\")) or s.rt_subtick<0)):")
	var ground_mode:Variant=s.get("continuous_ground_enabled",false)
	if not ground_mode is bool or (ground_mode and (not rt_mode or not continuous_ground_enabled)): return _restore_failure("3360: if not ground_mode is bool or (ground_mode and (not rt_mode or not continuous_ground_enabled)):")
	var space_mode:Variant=s.get("continuous_space_enabled",false)
	if not space_mode is bool or (space_mode and (not ground_mode or not continuous_space_enabled)): return _restore_failure("3362: if not space_mode is bool or (space_mode and (not ground_mode or not continuous_space_enabled)):")
	if rt_mode and s.rt_subtick>=(CONTINUOUS_CLOCK_STEPS if space_mode else 48): return _restore_failure("3363: if rt_mode and s.rt_subtick>=(CONTINUOUS_CLOCK_STEPS if space_mode else 48):")
	var restored_segments:Dictionary={}
	if rt_mode:
		if not s.get("rt_segments") is Dictionary or not Combat.integral(s.get("minute")): return _restore_failure("3366: if not s.get(\"rt_segments\") is Dictionary or not Combat.integral(s.get(\"minute\")):")
		for uid in s.rt_segments:
			var seg:Variant=s.rt_segments[uid]
			if not s.get("animals",{}) is Dictionary or not s.animals.has(uid) or not seg is Dictionary or seg.get("minute")!=s.minute: return _restore_failure("3369: if not s.get(\"animals\",{}) is Dictionary or not s.animals.has(uid) or not seg is Dictionary or seg.get(\"minute\")!=s.minute:")
			for field in ["from","to"]:
				if not seg.get(field) is Array or seg[field].size()!=3: return _restore_failure("3371: if not seg.get(field) is Array or seg[field].size()!=3:")
				for n in seg[field]:
					if not (n is float or n is int) or not is_finite(float(n)) or n< -96.0 or n>maxf(map_width,map_height)*32.0+96.0: return _restore_failure("3373: if not (n is float or n is int) or not is_finite(float(n)) or n< -96.0 or n>maxf(map_width,map_height)*32.0+96.0:")
			var f:=Vector3(seg.from[0],seg.from[1],seg.from[2]); var t:=Vector3(seg.to[0],seg.to[1],seg.to[2])
			if f.distance_to(t)>256.0 or f.z<0.0 or t.z<0.0: return _restore_failure("3375: if f.distance_to(t)>256.0 or f.z<0.0 or t.z<0.0:")
			restored_segments[uid]={"minute":int(s.minute),"from":f,"to":t}
	var legacy:bool=int(s.schema)==1
	var old_vitals:bool=int(s.schema)<4
	for k in ["resources","animals","water_cells","totals"]:
		if not s.get(k) is Dictionary: return _restore_failure("3380: if not s.get(k) is Dictionary:")
	var canonical_totals:=LegacyWorld.canonical_archive(s.totals)
	if not is_same(canonical_totals,s.totals):
		s=s.duplicate(false);s.totals=canonical_totals
	if not LegacyWorld.valid(s.totals,int(s.minute)):return _restore_failure("3381: if not LegacyWorld.valid(s.totals,int(s.minute)):")
	if not Entities.Heightfield.valid_edits(self,s.totals):return _restore_failure("3382: if not Entities.Heightfield.valid_edits(self,s.totals):")
	if not s.get("events") is Array or not s.get("rng_seed") is String or not s.get("rng_state") is String: return _restore_failure("3383: if not s.get(\"events\") is Array or not s.get(\"rng_seed\") is String or not s.get(\"rng_state\") is String:")
	if not s.rng_seed.is_valid_int() or not s.rng_state.is_valid_int() or int(s.get("minute",-1))<0 or int(s.get("next_uid",0))<1: return _restore_failure("3384: if not s.rng_seed.is_valid_int() or not s.rng_state.is_valid_int() or int(s.get(\"minute\",-1))<0 or int(s.get(\"next_uid\",0))<1:")
	if not LegacyWorld.Accounts.valid(s.totals,s.events):return _restore_failure("enterprise_accounts")
	var occupied:Dictionary={}
	# Detached, restore-local ThingGrid: identical solid predicate, never live terrain.
	var saved_solids:Variant=null
	if get_meta("exact_restore_solid_index",true):
		for candidate in s.animals.values():
			if candidate is Dictionary and (candidate.has("rt_walk") or candidate.has("rt_air") or candidate.has("rt_space")):
				saved_solids={};break
	for id in s.resources:
		var r:Dictionary=s.resources[id]
		if r.get("id")!=id or (r.get("kind") not in ["tree","flower","water","grass","shrub","dust","leaf","seed","rock","berry","structure"] and r.get("kind") not in Entities.More.KINDS and r.get("kind") not in Entities.Next.KINDS) or not r.get("cell") is Array or r.cell.size()!=2 or not inside(pos(r.cell)) or int(r.stock)<0 or int(r.stock)>int(r.capacity) or not r.get("occupants") is Array: return _restore_failure("3394: if r.get(\"id\")!=id or (r.get(\"kind\") not in [\"tree\",\"flower\",\"water\",\"grass\",\"shrub\",\"dust\",\"leaf\",\"seed\",\"rock\",\"berry\",\"structure\"] and r.get(\"kind\") not in Entities.More.KINDS and r.get(\"kind\") not")
		if r.kind in ["grass","shrub","dust","leaf"]:
			var independent:bool=s.totals.get(Entities.Heightfield.Atlas.GEOGRAPHY,false) and r.kind in ["grass","shrub"] and r.get("source","")==""
			if (not independent and (not s.resources.has(r.get("source")) or s.resources[r.source].kind!="tree")) or (r.capacity!=1 and not (environment_enabled and r.has("environment") and r.kind in ["grass","shrub"])) or not r.occupants.is_empty():return _restore_failure("3397: if (not independent and (not s.resources.has(r.get(\"source\")) or s.resources[r.source].kind!=\"tree\")) or (r.capacity!=1 and not (environment_enabled and r.has(\"environment\") and r.kind in [\"grass\",\"sh")
		if r.occupants.size()>Entities.tree_slots(r) or (r.kind=="rock" and not environment_enabled): return _restore_failure("3398: if r.occupants.size()>Entities.tree_slots(r) or (r.kind==\"rock\" and not environment_enabled):")
		if saved_solids is Dictionary and r.kind not in ["water","leaf"] and Entities.solid(r):saved_solids[pos(r.cell)]=true
		if not Nests.valid(r,s.animals,int(s.minute)): return _restore_failure("3400: if not Nests.valid(r,s.animals,int(s.minute)):")
		for uid in r.occupants:
			if occupied.has(uid) or not s.animals.has(uid) or s.animals[uid].get("attached")!=id: return _restore_failure("3402: if occupied.has(uid) or not s.animals.has(uid) or s.animals[uid].get(\"attached\")!=id:")
			occupied[uid]=id
	if not unchanged_transfer_static and not Entities.valid(self,s.resources,s.get("soil",{}),environment_enabled,int(s.minute),bool(s.totals.get("environment039",false)),s.water_cells): return _restore_failure("3404: if not unchanged_transfer_static and not Entities.valid(self,s.resources,s.get(\"soil\",{}),environment_enabled,int(s.minute),bool(s.totals.get(\"environment039\",false)),s.water_cells):")
	if not unchanged_transfer_static and not Entities.snow_valid(self,s.get("soil",{}),s.totals):return _restore_failure("3405: if not unchanged_transfer_static and not Entities.snow_valid(self,s.get(\"soil\",{}),s.totals):")
	if not unchanged_transfer_static and not Entities.Basins.valid(self,s.resources,s.water_cells,bool(s.totals.get("regional_water_v2",false))):return _restore_failure("3406: if not unchanged_transfer_static and not Entities.Basins.valid(self,s.resources,s.water_cells,bool(s.totals.get(\"regional_water_v2\",false))):")
	if not Entities.Basins.conserved(self,s.resources,s.animals,s.get("caves",{}),s.totals,s.water_cells):return _restore_failure("3407: if not Entities.Basins.conserved(self,s.resources,s.animals,s.get(\"caves\",{}),s.totals,s.water_cells):")
	if not AmbientTransport.valid(self,s.get("ambient_energy",{}),s.totals,s.get("soil",{}),s.water_cells,environment_enabled,s.get("ambient_minute",-1),int(s.minute),s.events,s.resources,s.get("caves",{})): return _restore_failure("3408: if not AmbientTransport.valid(self,s.get(\"ambient_energy\",{}),s.totals,s.get(\"soil\",{}),s.water_cells,environment_enabled,s.get(\"ambient_minute\",-1),int(s.minute),s.events,s.resources,s.get(\"caves\",{}")
	if not unchanged_transfer_static and not Entities.More.valid(self,s.resources,s.water_cells,s.totals,environment_enabled,s.get("soil",{})): return _restore_failure("3409: if not unchanged_transfer_static and not Entities.More.valid(self,s.resources,s.water_cells,s.totals,environment_enabled,s.get(\"soil\",{})):")
	if not unchanged_transfer_static and not Entities.Next.valid(self,s.resources,s.water_cells,s.totals,environment_enabled,s.get("soil",{}),s.get("caves",{})): return _restore_failure("3410: if not unchanged_transfer_static and not Entities.Next.valid(self,s.resources,s.water_cells,s.totals,environment_enabled,s.get(\"soil\",{}),s.get(\"caves\",{})):")
	if expanded_formal_kanto and not LegacyWorld.legendary_records_valid(s,str(get_meta("region_id",""))):return _restore_failure("legendary provenance")
	var migrated:Dictionary={}
	var relationship_ids:Dictionary=s.animals.duplicate()
	if not s.get("population_retired",{}) is Dictionary:return _restore_failure("3413: if not s.get(\"population_retired\",{}) is Dictionary:")
	relationship_ids.merge(s.get("population_retired",{}),false)
	if has_meta("region_id"):relationship_ids.merge(get_meta("regional_known_ids",{}),false)
	var max_uid:=0
	for id in s.animals:
		var a:Dictionary=s.animals[id]
		if not id is String or not id.begins_with("wild:caterpie:") or not id.get_slice(":",2).is_valid_int(): return _restore_failure("3419: if not id is String or not id.begins_with(\"wild:caterpie:\") or not id.get_slice(\":\",2).is_valid_int():")
		var numeric_id:=int(id.get_slice(":",2))
		if numeric_id<1 or id!="wild:caterpie:%06d"%numeric_id: return _restore_failure("3421: if numeric_id<1 or id!=\"wild:caterpie:%06d\"%numeric_id:")
		if not has_meta("region_id") or RegionalMigration.Atlas.uid_origin(id)==str(get_meta("region_id")):max_uid=maxi(max_uid,numeric_id)
		if a.get("uid")!=id or not Profiles.supports_species(a.get("species" if legacy else "species_id","")) or not a.get("cell") is Array or a.cell.size()!=2 or not inside(pos(a.cell)): return _restore_failure("3423: if a.get(\"uid\")!=id or not Profiles.supports_species(a.get(\"species\" if legacy else \"species_id\",\"\")) or not a.get(\"cell\") is Array or a.cell.size()!=2 or not inside(pos(a.cell)):")
		if Profiles.rodent({"species_id":a.get("species" if legacy else "species_id")}) and not rodent_family_enabled: return _restore_failure("3425: if Profiles.rodent({\"species_id\":a.get(\"species\" if legacy else \"species_id\")}) and not rodent_family_enabled:")
		if not str(a.get("attached","")).is_empty() and not occupied.has(id): return _restore_failure("3426: if not str(a.get(\"attached\",\"\")).is_empty() and not occupied.has(id):")
		if not a.get("alive") is bool or not a.get("egg" if legacy else "is_egg") is bool: return _restore_failure("3427: if not a.get(\"alive\") is bool or not a.get(\"egg\" if legacy else \"is_egg\") is bool:")
		for k in ["hunger","thirst","energy","reserve"]:
			if not Vitals.bounded(a.get(k),0,100): return _restore_failure("3429: if not Vitals.bounded(a.get(k),0,100):")
		if old_vitals and not Vitals.bounded(a.get("health"),0,100): return _restore_failure("3430: if old_vitals and not Vitals.bounded(a.get(\"health\"),0,100):")
		if not old_vitals and (a.has("health") or a.has("battle_stamina") or a.has("enjoyment")): return _restore_failure("3431: if not old_vitals and (a.has(\"health\") or a.has(\"battle_stamina\") or a.has(\"enjoyment\")):")
		for k in ["entertainment","social"]:
			if a.has(k) and (not (a[k] is int or a[k] is float) or not is_finite(float(a[k])) or float(a[k])<0 or float(a[k])>100): return _restore_failure("3433: if a.has(k) and (not (a[k] is int or a[k] is float) or not is_finite(float(a[k])) or float(a[k])<0 or float(a[k])>100):")
		if a.has("friends"):
			if not legacy: return _restore_failure("3435: if not legacy:")
			if not a.friends is Dictionary: return _restore_failure("3436: if not a.friends is Dictionary:")
			for friend in a.friends:
				if friend==id or not s.animals.has(friend) or not (a.friends[friend] is int or a.friends[friend] is float) or a.friends[friend]<0 or a.friends[friend]>100: return _restore_failure("3438: if friend==id or not s.animals.has(friend) or not (a.friends[friend] is int or a.friends[friend] is float) or a.friends[friend]<0 or a.friends[friend]>100:")
		if a.has("play_partner"):
			if not a.play_partner is String: return _restore_failure("3440: if not a.play_partner is String:")
			if a.play_partner!="" and (a.play_partner==id or not s.animals.has(a.play_partner) or s.animals[a.play_partner].get("play_partner")!=id): return _restore_failure("3441: if a.play_partner!=\"\" and (a.play_partner==id or not s.animals.has(a.play_partner) or s.animals[a.play_partner].get(\"play_partner\")!=id):")
		if a.has("play_minutes") and (not (a.play_minutes is int or a.play_minutes is float) or a.play_minutes!=floor(float(a.play_minutes)) or int(a.play_minutes) not in [0,5,10,15]): return _restore_failure("3442: if a.has(\"play_minutes\") and (not (a.play_minutes is int or a.play_minutes is float) or a.play_minutes!=floor(float(a.play_minutes)) or int(a.play_minutes) not in [0,5,10,15]):")
		var converted:=individual.migrate(a,legacy)
		if converted.is_empty(): return _restore_failure("3444: if converted.is_empty():")
		if not s.get("trainers",{}) is Dictionary or not HumanNPC.valid(self,converted,s.get("trainers",{}),int(s.minute)):return _restore_failure("3445: if not s.get(\"trainers\",{}) is Dictionary or not HumanNPC.valid(self,converted,s.get(\"trainers\",{}),int(s.minute)):")
		if old_vitals:
			if a.has("battle_stamina") and not rt_mode: return _restore_failure("3447: if a.has(\"battle_stamina\") and not rt_mode:")
			if not Realtime.Stamina.migrate(converted): return _restore_failure("3448: if not Realtime.Stamina.migrate(converted):")
		if not Vitals.valid(converted,int(s.minute)): return _restore_failure("3449: if not Vitals.valid(converted,int(s.minute)):")
		if converted.has("size_value") and not size_mode: return _restore_failure("3450: if converted.has(\"size_value\") and not size_mode:")
		if legacy:
			converted.origin="ecology_lab"; converted.birth_cell=[]
			Needs.defaults(converted)
			Social.defaults(converted)
		else:
			for k in ["entertainment","social","play_partner","play_minutes","relationships","memories","origin","birth_cell"]:
				if not converted.has(k): return _restore_failure("3457: if not converted.has(k):")
		if not s.get("regional_history",{}) is Dictionary:return _restore_failure("3458: if not s.get(\"regional_history\",{}) is Dictionary:")
		if not Birds.valid(self,converted,s.animals,s.resources,int(s.minute),s.get("regional_history",{})): return _restore_failure("3459: if not Birds.valid(self,converted,s.animals,s.resources,int(s.minute),s.get(\"regional_history\",{})):")
		if not Materials.valid(self,converted,s.resources,s.get("caves",{}),int(s.minute)): return _restore_failure("3460: if not Materials.valid(self,converted,s.resources,s.get(\"caves\",{}),int(s.minute)):")
		if not Experience.valid(self,converted,int(s.minute)): return _restore_failure("3461: if not Experience.valid(self,converted,int(s.minute)):")
		if not Realtime.Program.valid_actor(converted,int(s.totals.get("battle_serial",0)),int(s.minute)): return _restore_failure("3462: if not Realtime.Program.valid_actor(converted,int(s.totals.get(\"battle_serial\",0)),int(s.minute)):")
		if converted.has("skill_chain") and not Realtime.Program.plan_allowed(self,converted,converted.skill_chain): return _restore_failure("3463: if converted.has(\"skill_chain\") and not Realtime.Program.plan_allowed(self,converted,converted.skill_chain):")
		for row in converted.get("move_memory",{}).values():
			if int(row.last_serial)>int(s.totals.get("battle_serial",0)): return _restore_failure("3465: if int(row.last_serial)>int(s.totals.get(\"battle_serial\",0)):")
		if not Needs.validate(converted): return _restore_failure("3466: if not Needs.validate(converted):")
		if converted.has("special_food_minute") and (not Combat.integral(converted.special_food_minute) or int(converted.special_food_minute)<0 or int(converted.special_food_minute)>int(s.minute)): return _restore_failure("3467: if converted.has(\"special_food_minute\") and (not Combat.integral(converted.special_food_minute) or int(converted.special_food_minute)<0 or int(converted.special_food_minute)>int(s.minute)):")
		if not Entities.Thermal.valid(converted): return _restore_failure("3468: if not Entities.Thermal.valid(converted):")
		if not Injury.valid(converted): return _restore_failure("3469: if not Injury.valid(converted):")
		if not Defense.valid(self,converted,s.animals,s.resources,int(s.minute)): return _restore_failure("3470: if not Defense.valid(self,converted,s.animals,s.resources,int(s.minute)):")
		if not SpatialMotion.valid(converted): return _restore_failure("3471: if not SpatialMotion.valid(converted):")
		if Profiles.aquatic_resident(converted) and converted.alive and not converted.is_egg and not Trainer.contained(converted) and (not s.water_cells.has(key(pos(converted.cell))) or not Entities.Basins.supports(self,converted,pos(converted.cell),s.resources)): return _restore_failure("3472: if Profiles.aquatic_resident(converted) and converted.alive and not converted.is_egg and not Trainer.contained(converted) and (not s.water_cells.has(key(pos(converted.cell))) or not Entities.Basins.su")
		if converted.has("rt_position") and (not rt_mode or not Motor.valid_position(self,converted)): return _restore_failure("3473: if converted.has(\"rt_position\") and (not rt_mode or not Motor.valid_position(self,converted)):")
		if converted.has("rt_jump") and not converted.has("rt_air"): return _restore_failure("3474: if converted.has(\"rt_jump\") and not converted.has(\"rt_air\"):")
		if converted.has("rt_air") and (not space_mode or not Motor.valid_air(self,converted)): return _restore_failure("3475: if converted.has(\"rt_air\") and (not space_mode or not Motor.valid_air(self,converted)):")
		if converted.has("rt_air") and converted.hp>0 and Profiles.hovers(converted) and not Profiles.flies(converted) and not Motor.saved_walkable(self,converted,pos(converted.cell),s.water_cells,s.resources,int(s.minute),saved_solids): return _restore_failure("3476: if converted.has(\"rt_air\") and converted.hp>0 and Profiles.hovers(converted) and not Profiles.flies(converted) and not Motor.saved_walkable(self,converted,pos(converted.cell),s.water_cells,s.resources")
		if converted.has("rt_walk") and (not ground_mode or not Motor.valid_walk(self,converted,s.water_cells,s.resources,int(s.minute),saved_solids)): return _restore_failure("3477: if converted.has(\"rt_walk\") and (not ground_mode or not Motor.valid_walk(self,converted,s.water_cells,s.resources,int(s.minute),saved_solids)):")
		if converted.has("rt_space") and (not space_mode or not Motor.valid_space(self,converted,s.resources,s.water_cells,int(s.minute),saved_solids,s.totals)): return _restore_failure("3478: if converted.has(\"rt_space\") and (not space_mode or not Motor.valid_space(self,converted,s.resources,s.water_cells,int(s.minute),saved_solids,s.totals)):")
		if not valid_journey(converted,s.resources): return _restore_failure("3479: if not valid_journey(converted,s.resources):")
		if not Profiles.flies(converted) and converted.has("corpse_height") and not space_mode: return _restore_failure("3480: if not Profiles.flies(converted) and converted.has(\"corpse_height\") and not space_mode:")
		if converted.has("skill_clock") and (not rt_mode or not Realtime.Stamina.valid(converted)): return _restore_failure("3481: if converted.has(\"skill_clock\") and (not rt_mode or not Realtime.Stamina.valid(converted)):")
		if converted.has("space_destination"):
			var reservation:Dictionary=converted.space_destination
			if not s.resources.has(reservation.resource) or s.resources[reservation.resource].kind not in ["flower","water"] or not inside(pos(reservation.goal)): return _restore_failure("3484: if not s.resources.has(reservation.resource) or s.resources[reservation.resource].kind not in [\"flower\",\"water\"] or not inside(pos(reservation.goal)):")
		for field in ["space_route_goal","space_rejected_goal"]:
			if converted.has(field):
				var point:Variant=converted[field]
				if not point is Array or point.size()!=2 or not inside(pos(point)): return _restore_failure("3488: if not point is Array or point.size()!=2 or not inside(pos(point)):")
		if converted.has("branch_slot"):
			var slot:Variant=converted.branch_slot
			if converted.attached=="" or not (slot is int or slot is float) or slot!=floor(float(slot)) or int(slot) not in range(Entities.tree_slots(s.resources[converted.attached])): return _restore_failure("3491: if converted.attached==\"\" or not (slot is int or slot is float) or slot!=floor(float(slot)) or int(slot) not in range(Entities.tree_slots(s.resources[converted.attached])):")
			if Entities.Buildings.elevated(s.resources[converted.attached]) and (pos(converted.cell)!=pos(s.resources[converted.attached].cell) or converted.is_egg or converted.has("rt_position") or converted.has("underground") or converted.get("space_airborne",false)):return _restore_failure("3492: if Entities.Buildings.elevated(s.resources[converted.attached]) and (pos(converted.cell)!=pos(s.resources[converted.attached].cell) or converted.is_egg or converted.has(\"rt_position\") or converted.has")
		if old_vitals:
			if int(s.schema)>=3:
				for k in ["leisure_id","boredom","interest","curiosity","discoveries","spin_minutes"]:
					if not converted.has(k): return _restore_failure("3496: if not converted.has(k):")
			if not Leisure.migrate_preferences(converted,int(s.minute)): return _restore_failure("3497: if not Leisure.migrate_preferences(converted,int(s.minute)):")
			if int(s.schema)<3: converted.spin_minutes=0
		else:
			for k in ["leisure_id","activity_saturation","last_discovery_age","discoveries","spin_minutes"]:
				if not converted.has(k): return _restore_failure("3501: if not converted.has(k):")
		Leisure.Traits.defaults(converted)
		if not Leisure.valid_actor(converted): return _restore_failure("3503: if not Leisure.valid_actor(converted):")
		Courtship.defaults(converted)
		if int(converted.spin_minutes) not in [0,5,10]: return _restore_failure("3505: if int(converted.spin_minutes) not in [0,5,10]:")
		if not s.get("trainers",{}) is Dictionary or not Relations.validate(converted,relationship_ids,int(s.minute),s.get("trainers",{})): return _restore_failure("3506: if not s.get(\"trainers\",{}) is Dictionary or not Relations.validate(converted,relationship_ids,int(s.minute),s.get(\"trainers\",{})):")
		if not Competition.valid_memories(self,converted,relationship_ids): return _restore_failure("3507: if not Competition.valid_memories(self,converted,relationship_ids):")
		if not Tribes.Strategy.valid_actor(converted,int(s.minute)):return _restore_failure("3508: if not Tribes.Strategy.valid_actor(converted,int(s.minute)):")
		if not PopulationLimit.valid_guardian(self,converted,relationship_ids):return _restore_failure("3509: if not PopulationLimit.valid_guardian(self,converted,relationship_ids):")
		if not FoodSearch.valid(self,converted,int(s.minute)): return _restore_failure("3510: if not FoodSearch.valid(self,converted,int(s.minute)):")
		if not RegionalMigration.valid(self,converted,int(s.minute)) or not RegionalHistory.arrival_valid(self,converted,s):return _restore_failure("3511: if not RegionalMigration.valid(self,converted,int(s.minute)) or not RegionalHistory.arrival_valid(self,converted,s):")
		if converted.has("ecology_home"):
			var home:Variant=converted.ecology_home
			if not home is Array or home.size()!=2 or not Combat.integral(home[0]) or not Combat.integral(home[1]) or not inside(pos(home)): return _restore_failure("3514: if not home is Array or home.size()!=2 or not Combat.integral(home[0]) or not Combat.integral(home[1]) or not inside(pos(home)):")
		if not converted.alive and converted.hp!=0: return _restore_failure("3515: if not converted.alive and converted.hp!=0:")
		for field in ["spar_retry","ko_recover_at","death_minute","corpse_until","battle_action_minute","last_hit_minute","last_injury_tick"]:
			if not converted.has(field): continue
			var n:Variant=converted[field]
			if not (n is int or n is float) or not is_finite(float(n)) or n!=floor(float(n)) or n<0: return _restore_failure("3519: if not (n is int or n is float) or not is_finite(float(n)) or n!=floor(float(n)) or n<0:")
		if converted.has("death_minute") or converted.has("corpse_until"):
			if converted.alive or not converted.has("death_minute") or not converted.has("corpse_until") or converted.death_minute>s.minute or converted.corpse_until!=converted.death_minute+720: return _restore_failure("3521: if converted.alive or not converted.has(\"death_minute\") or not converted.has(\"corpse_until\") or converted.death_minute>s.minute or converted.corpse_until!=converted.death_minute+720:")
		if converted.get("battle_action_minute",0)>s.minute: return _restore_failure("3522: if converted.get(\"battle_action_minute\",0)>s.minute:")
		if converted.get("last_hit_minute",0)>s.minute: return _restore_failure("3523: if converted.get(\"last_hit_minute\",0)>s.minute:")
		if converted.get("last_injury_tick",0)>s.minute: return _restore_failure("3524: if converted.get(\"last_injury_tick\",0)>s.minute:")
		if converted.has("flight_level"):
			var height:Variant=converted.flight_level
			if not (height is int or height is float) or not is_finite(float(height)) or height!=floor(float(height)) or height<0 or height>=Flight.LEVELS: return _restore_failure("3527: if not (height is int or height is float) or not is_finite(float(height)) or height!=floor(float(height)) or height<0 or height>=Flight.LEVELS:")
		if converted.is_egg and int(converted.egg_steps)!=individual.remaining_egg_steps(converted): return _restore_failure("3528: if converted.is_egg and int(converted.egg_steps)!=individual.remaining_egg_steps(converted):")
		migrated[id]=converted
	if not Trainer.valid(self,s.get("trainers",{}),migrated): return _restore_failure("3530: if not Trainer.valid(self,s.get(\"trainers\",{}),migrated):")
	var history_projection:=RegionalHistory.projection(self,s,migrated)
	if not history_projection.get("ok",false) or not RegionalHistory.active_fields_local(s,migrated):return _restore_failure("3532: if not history_projection.get(\"ok\",false) or not RegionalHistory.active_fields_local(s,migrated):")
	var history_actors:Dictionary=history_projection.actors
	if not Trainer.valid_money(self,s.get("trainers",{}),history_actors,s.get("events",[])):return _restore_failure("3534: if not Trainer.valid_money(self,s.get(\"trainers\",{}),history_actors,s.get(\"events\",[])):")
	if int(s.next_uid)<=max_uid or not Birds.valid_food_ledger(self,migrated,s.totals): return _restore_failure("3535: if int(s.next_uid)<=max_uid or not Birds.valid_food_ledger(self,migrated,s.totals):")
	var residue_owners:=migrated.duplicate();residue_owners.merge(s.get("population_retired",{}),false)
	if not Waste.valid(residue_owners,s.get("soil",{}),s.totals,environment_enabled): return _restore_failure("3537: if not Waste.valid(residue_owners,s.get(\"soil\",{}),s.totals,environment_enabled):")
	if not Meat.valid(self,migrated,s.totals,s.get("caves",{}),int(s.minute),history_actors): return _restore_failure("3538: if not Meat.valid(self,migrated,s.totals,s.get(\"caves\",{}),int(s.minute),history_actors):")
	if s.has("caves") and not caves_enabled: return _restore_failure("3539: if s.has(\"caves\") and not caves_enabled:")
	if not s.get("duels",{}) is Dictionary or not s.get("tribes",{}) is Dictionary: return _restore_failure("3540: if not s.get(\"duels\",{}) is Dictionary or not s.get(\"tribes\",{}) is Dictionary:")
	if not Combat.integral(s.get("next_cave",1)) or not Caves.valid_world(self,s.get("caves",{}),migrated,s.resources,s.water_cells,int(s.minute),int(s.get("next_cave",1)),s.totals): return _restore_failure("3541: if not Combat.integral(s.get(\"next_cave\",1)) or not Caves.valid_world(self,s.get(\"caves\",{}),migrated,s.resources,s.water_cells,int(s.minute),int(s.get(\"next_cave\",1)),s.totals):")
	if not Materials.valid_balance(self,migrated,s.get("caves",{}),s.totals): return _restore_failure("3542: if not Materials.valid_balance(self,migrated,s.get(\"caves\",{}),s.totals):")
	for uid in migrated:
		if not migrated[uid].has("underground"): continue
		for duel in s.get("duels",{}).values():
			if uid in duel.ids and duel.get("cave","")!=migrated[uid].underground.cave: return _restore_failure("3546: if uid in duel.ids and duel.get(\"cave\",\"\")!=migrated[uid].underground.cave:")
		for group in s.get("tribes",{}).values():
			if group.get("mission",{}).get("slots",{}).has(uid): return _restore_failure("3548: if group.get(\"mission\",{}).get(\"slots\",{}).has(uid):")
	var refuges:Dictionary={}
	for a in migrated.values():
		var refuge:String=a.get("defense",{}).get("refuge","")
		if refuge=="": continue
		if refuges.has(refuge): return _restore_failure("3553: if refuges.has(refuge):")
		refuges[refuge]=a.uid
	var pending_tree_slots:Dictionary={}
	if space_mode:
		for a in migrated.values():
			var tree_id:String=a.get("rt_space",{}).get("tree","")
			if tree_id=="":continue
			if not pending_tree_slots.has(tree_id):pending_tree_slots[tree_id]=[]
			pending_tree_slots[tree_id].append(a)
	for r in s.resources.values():
		var slots:Array=[]; var total_mass:=0.0
		for uid in r.occupants:
			if not migrated[uid].has("branch_slot"):
				if size_mode: return _restore_failure("3566: if size_mode:")
				continue
			var slot:int=int(migrated[uid].branch_slot)
			if slot in slots: return _restore_failure("3569: if slot in slots:")
			slots.append(slot)
			if size_mode:
				var a:Dictionary=migrated[uid]
				var kg:=SpatialMotion.branch_weight(self,a) if Profiles.stage(a,"pupa") and not a.is_egg and a.alive else Profiles.Size.mass_kg(self,a)
				if kg>SpatialMotion.branch_capacity(r,slot): return _restore_failure("3574: if kg>SpatialMotion.branch_capacity(r,slot):")
				total_mass+=kg
		if space_mode and (r.kind=="tree" or Entities.Buildings.elevated(r)):
			for a in pending_tree_slots.get(r.id,[]):
				var j:Dictionary=a.get("rt_space",{})
				if j.get("tree","")!=r.id: continue
				if int(j.slot) in slots or a.uid in r.occupants: return _restore_failure("3580: if int(j.slot) in slots or a.uid in r.occupants:")
				slots.append(int(j.slot))
				var kg:=SpatialMotion.branch_weight(self,a)
				if kg>SpatialMotion.branch_capacity(r,int(j.slot)): return _restore_failure("3583: if kg>SpatialMotion.branch_capacity(r,int(j.slot)):")
				total_mass+=kg
		if size_mode and (r.kind=="tree" or Entities.Buildings.elevated(r)) and total_mass>SpatialMotion.tree_capacity(r): return _restore_failure("3585: if size_mode and (r.kind==\"tree\" or Entities.Buildings.elevated(r)) and total_mass>SpatialMotion.tree_capacity(r):")
	for a in migrated.values():
		if not Courtship.valid(self,a,migrated,s.resources,int(s.minute)): return _restore_failure("3587: if not Courtship.valid(self,a,migrated,s.resources,int(s.minute)):")
		if a.has("cohort_pair") and int(a.cohort_pair.last)>int(s.minute):return _restore_failure("3588: if a.has(\"cohort_pair\") and int(a.cohort_pair.last)>int(s.minute):")
	var sessions:Dictionary={}; var activity_counter:=1
	if int(s.schema)>=3:
		if not s.get("activities") is Dictionary or not (s.get("next_activity") is int or s.get("next_activity") is float): return _restore_failure("3591: if not s.get(\"activities\") is Dictionary or not (s.get(\"next_activity\") is int or s.get(\"next_activity\") is float):")
		sessions=s.activities.duplicate(true); activity_counter=int(s.next_activity)
		if not Leisure.valid_sessions(self,sessions,migrated,s.resources,int(s.minute),activity_counter): return _restore_failure("3593: if not Leisure.valid_sessions(self,sessions,migrated,s.resources,int(s.minute),activity_counter):")
	for a in migrated.values():
		if not Motor.exercise_job(a) or a.rt_space.returning: continue
		var job:Dictionary=a.rt_space; var session:Dictionary=sessions.get(job.session,{})
		if session.get("mode","")!=job.action or not session.get("members",{}).has(a.uid) or session.members[a.uid].role!="performer" or session.members[a.uid].has("exercise_done"): return _restore_failure("3597: if session.get(\"mode\",\"\")!=job.action or not session.get(\"members\",{}).has(a.uid) or session.members[a.uid].role!=\"performer\" or session.members[a.uid].has(\"exercise_done\"):")
	for session in sessions.values():
		for uid in session.members:
			if not session.members[uid].has("exercise_done"): continue
			if not space_mode or Motor.exercise_job(migrated[uid]): return _restore_failure("3601: if not space_mode or Motor.exercise_job(migrated[uid]):")
			var receipt:=false
			for e in s.events:
				if e.kind=="exercise_completed" and e.uid==uid and e.data.get("session","")==session.id and e.data.get("mode","")==session.mode and int(e.minute)>=int(s.minute)-5: receipt=true
			if not receipt: return _restore_failure("3605: if not receipt:")
	var carriers:Dictionary={}
	for r in s.resources.values():
		if r.kind!="leaf": continue
		if r.has("home_cell") and (not r.home_cell is Array or r.home_cell.size()!=2 or not inside(pos(r.home_cell))): return _restore_failure("3609: if r.has(\"home_cell\") and (not r.home_cell is Array or r.home_cell.size()!=2 or not inside(pos(r.home_cell))):")
		var carrier:Variant=r.get("carrier","")
		if not carrier is String: return _restore_failure("3611: if not carrier is String:")
		if carrier=="" : continue
		if not migrated.has(carrier) or carriers.has(carrier) or int(r.stock)!=1: return _restore_failure("3613: if not migrated.has(carrier) or carriers.has(carrier) or int(r.stock)!=1:")
		var actor:Dictionary=migrated[carrier]
		var session:Dictionary=sessions.get(actor.leisure_id,{})
		if not actor.alive or actor.cell!=r.cell or session.get("task",{}).get("token","")!=r.id: return _restore_failure("3616: if not actor.alive or actor.cell!=r.cell or session.get(\"task\",{}).get(\"token\",\"\")!=r.id:")
		carriers[carrier]=true
	var restored_duels:Variant=s.get("duels",{})
	var duel_counter:Variant=s.get("next_duel",1)
	if not restored_duels is Dictionary or not (duel_counter is int or duel_counter is float) or duel_counter!=floor(float(duel_counter)) or not Combat.valid(self,restored_duels,migrated,int(s.minute),int(duel_counter)): return _restore_failure("3620: if not restored_duels is Dictionary or not (duel_counter is int or duel_counter is float) or duel_counter!=floor(float(duel_counter)) or not Combat.valid(self,restored_duels,migrated,int(s.minute),int")
	for session in restored_duels.values():
		if session.has("competition"):
			if not Competition.valid_claim(self,session.competition,s.resources): return _restore_failure("3623: if not Competition.valid_claim(self,session.competition,s.resources):")
			if not s.events.any(func(e):return e.kind=="competition_started" and e.uid==session.ids[0] and e.data.get("session","")==session.id and e.data.get("other","")==session.ids[1] and e.data.get("claim",{})==session.competition): return false
	for d in restored_duels.values():
		if d.phase=="realtime" and not rt_mode: return _restore_failure("3626: if d.phase==\"realtime\" and not rt_mode:")
	if not rt_mode:
		for e in s.events:
			if e is Dictionary and e.get("data",{}) is Dictionary and (e.data.has("rt") or e.get("kind")=="rt_move_released"): return _restore_failure("3629: if e is Dictionary and e.get(\"data\",{}) is Dictionary and (e.data.has(\"rt\") or e.get(\"kind\")==\"rt_move_released\"):")
	for e in s.events:
		if e.get("data",{}).get("rt",{}).has("cave"):
			var id:Variant=e.data.rt.cave
			if not id is String or not s.get("caves",{}).has(id): return _restore_failure("3633: if not id is String or not s.get(\"caves\",{}).has(id):")
	if not Combat.valid_receipts(self,s.events,history_actors,s.totals,int(s.minute)): return _restore_failure("3634: if not Combat.valid_receipts(self,s.events,history_actors,s.totals,int(s.minute)):")
	if not Realtime.Program.Energy.valid_history(self,history_actors,s.events) or not Realtime.Program.Wisdom.valid_history(self,history_actors,s.events): return _restore_failure("3635: if not Realtime.Program.Energy.valid_history(self,history_actors,s.events) or not Realtime.Program.Wisdom.valid_history(self,history_actors,s.events):")
	if not WorldFields.valid_history(self,s,history_actors) or not Realtime.AirSkill.Water.history(self,s) or not Realtime.EntityRuntime.Dynamic.valid_history(self,s.events,restored_duels,s.get("world_fields",{})): return _restore_failure("3636: if not WorldFields.valid_history(self,s,history_actors) or not Realtime.AirSkill.Water.history(self,s) or not Realtime.EntityRuntime.Dynamic.valid_history(self,s.events,restored_duels,s.get(\"world_fie")
	if not Realtime.Program.Branch.valid_history(restored_duels,s.events): return _restore_failure("3637: if not Realtime.Program.Branch.valid_history(restored_duels,s.events):")
	if not Realtime.Fields.valid_history(restored_duels,s.events) or not Realtime.Program.Delivery.Topology.valid_history(restored_duels,s.events): return _restore_failure("3638: if not Realtime.Fields.valid_history(restored_duels,s.events) or not Realtime.Program.Delivery.Topology.valid_history(restored_duels,s.events):")
	if not Realtime.Program.Payload.Guard.valid_history(self,restored_duels,s.events,history_actors): return _restore_failure("3639: if not Realtime.Program.Payload.Guard.valid_history(self,restored_duels,s.events,history_actors):")
	if not Realtime.Boost.valid_active(restored_duels,s.events) or not Realtime.Grip.valid_active(restored_duels,s.events) or not Realtime.Counter.valid_history(self,restored_duels,s.events) or not Realtime.Combo.valid_history(restored_duels,s.events) or not Realtime.Sound.valid_active(restored_duels,s.events): return _restore_failure("3640: if not Realtime.Boost.valid_active(restored_duels,s.events) or not Realtime.Grip.valid_active(restored_duels,s.events) or not Realtime.Counter.valid_history(self,restored_duels,s.events) or not Realti")
	if not Realtime.Morph.valid_history(history_actors,s.events,int(s.minute)): return _restore_failure("3641: if not Realtime.Morph.valid_history(history_actors,s.events,int(s.minute)):")
	if not Realtime.SpaceSkill.valid_history(restored_duels,s.events): return _restore_failure("3642: if not Realtime.SpaceSkill.valid_history(restored_duels,s.events):")
	if not Realtime.Secondary.valid_active(restored_duels,s.events): return _restore_failure("3643: if not Realtime.Secondary.valid_active(restored_duels,s.events):")
	if not Realtime.Program.EnvironmentSkill.valid_magnets(migrated,s.events):return _restore_failure("3644: if not Realtime.Program.EnvironmentSkill.valid_magnets(migrated,s.events):")
	if not Birds.Life.Perception.valid_history(self,history_actors,s.events,int(s.minute)):return _restore_failure("3645: if not Birds.Life.Perception.valid_history(self,history_actors,s.events,int(s.minute)):")
	if not Realtime.StatusSkill.valid_history(self,history_actors,s.events,int(s.minute)): return _restore_failure("3646: if not Realtime.StatusSkill.valid_history(self,history_actors,s.events,int(s.minute)):")
	if not Realtime.StatusSkill.valid_new_history(self,history_actors,s.events,int(s.minute)): return _restore_failure("3647: if not Realtime.StatusSkill.valid_new_history(self,history_actors,s.events,int(s.minute)):")
	if not Realtime.Items.valid_history(self,history_actors,s.events) or not Realtime.Items.valid_active(self,restored_duels,s.events): return _restore_failure("3648: if not Realtime.Items.valid_history(self,history_actors,s.events) or not Realtime.Items.valid_active(self,restored_duels,s.events):")
	if not Realtime.Group.valid_history(restored_duels,s.events) or not Realtime.Group.valid_requests(s.get("field_requests",[]),migrated,s.events,int(s.minute),s.get("trainers",{})): return _restore_failure("3649: if not Realtime.Group.valid_history(restored_duels,s.events) or not Realtime.Group.valid_requests(s.get(\"field_requests\",[]),migrated,s.events,int(s.minute),s.get(\"trainers\",{})):")
	if not Realtime.CopySkill.valid_history(self,restored_duels,s.events,history_actors): return _restore_failure("3650: if not Realtime.CopySkill.valid_history(self,restored_duels,s.events,history_actors):")
	if not Realtime.TransformSkill.valid_history(self,restored_duels,history_actors,s.events): return _restore_failure("3651: if not Realtime.TransformSkill.valid_history(self,restored_duels,history_actors,s.events):")
	if not Realtime.Program.valid_research_receipts(history_actors,s.events) or not Realtime.Program.valid_chain_history(history_actors,s.events): return _restore_failure("3652: if not Realtime.Program.valid_research_receipts(history_actors,s.events) or not Realtime.Program.valid_chain_history(history_actors,s.events):")
	var restored_tribes:Variant=s.get("tribes",{}); var tribe_counter:Variant=s.get("next_tribe",1)
	if not Tribes.valid(restored_tribes,migrated,int(s.minute),tribe_counter,Vector2i(map_width,map_height)): return _restore_failure("3654: if not Tribes.valid(restored_tribes,migrated,int(s.minute),tribe_counter,Vector2i(map_width,map_height)):")
	for g in restored_tribes.values():
		var mission:Dictionary=g.get("mission",{})
		if not mission.is_empty() and not s.resources.has(mission.resource): return _restore_failure("3657: if not mission.is_empty() and not s.resources.has(mission.resource):")
		var challenge:Dictionary=g.get("challenge",{})
		if not challenge.is_empty():
			if not restored_duels.has(challenge.session): return _restore_failure("3660: if not restored_duels.has(challenge.session):")
			var pair:Array=restored_duels[challenge.session].ids
			if pair.size()!=2 or challenge.challenger not in pair or challenge.incumbent not in pair: return _restore_failure("3662: if pair.size()!=2 or challenge.challenger not in pair or challenge.incumbent not in pair:")
	# Modern dormant regions have already passed the same validators as an
	# active region. No simulation object, geometry or duplicate mutable
	# state is needed just to validate the journal. Legacy migrations must
	# still execute the complete materializing path below.
	if not materialize and int(s.schema)==4 and expanded_formal_kanto and environment_enabled and caves_enabled and s.totals.get("environment039",false) and s.totals.get("aquatic_basins_v1",false) and s.totals.get("regional_water_v2",false) and not s.get("caves",{}).is_empty():
		return Entities.Basins.conserved(self,s.resources,migrated,s.caves,s.totals,s.water_cells)
	size_variation_enabled=size_mode
	realtime_combat_enabled=rt_mode; rt_subtick=int(s.get("rt_subtick",0)); rt_fraction=0.0
	continuous_ground_enabled=ground_mode
	continuous_space_enabled=space_mode
	tribes=restored_tribes.duplicate(true); next_tribe=int(tribe_counter)
	for g in tribes.values():
		for key in ["created","nominated_at","leader_since","last_invite"]: g[key]=int(g[key])
		for key in ["last_mission","last_challenge","retired_until","split_since","last_strategy_work"]:
			if g.has(key): g[key]=int(g[key])
		if g.has("territory"): g.territory=xy(pos(g.territory))
		Tribes.Strategy.normalize_group(g)
		var mission:Dictionary=g.get("mission",{})
		if not mission.is_empty():
			mission.center=xy(pos(mission.center)); mission.started=int(mission.started); mission.watch=int(mission.watch)
			for uid in mission.slots: mission.slots[uid]=xy(pos(mission.slots[uid]))
		for uid in g.members: g.members[uid]=int(g.members[uid])
	Realtime.Program.Framework.reset_fields(self)
	coherent_queue.clear(); coherent_members.clear()
	world_fields=s.get("world_fields",{}).duplicate(true); world_field_permit={}; rampage_ids.clear()
	duels=restored_duels.duplicate(true); duel_members_valid=false; next_duel=int(duel_counter); field_requests=s.get("field_requests",[]).duplicate(true)
	activities=sessions; next_activity=activity_counter
	cohort_clock_members.clear();cohort_clock_groups.clear();cohort_clock_focus.clear();cohort_clock_through=-1;task_calendar.clear_phase("quiet_physiology")
	habitat_records.clear();habitat_groups.clear();habitat_member_keys.clear();habitat_focus_token.clear();habitat_pending_wake.clear();habitat_phase.clear();task_calendar.clear_phase("habitat");habitat_hourly_groups.clear();habitat_group_rows.clear()
	cohort_travel_reconcile_token.clear();cohort_travel_ids.clear();cohort_travel_cursor=0;task_calendar.clear_phase("cohort_travel")
	persistent_parked.clear();task_calendar.clear_phase("motion")
	surface_path_reset()
	minute=int(s.minute); next_uid=int(s.next_uid); resources=s.resources.duplicate(true); animals=migrated; water_cells=s.water_cells.duplicate(true); Entities.Basins.rebuild(self); events=s.events.duplicate(true); fieldwork_receipts.clear(); totals=s.totals.duplicate(true); rng.seed=int(s.rng_seed); rng.state=int(s.rng_state); initialized=true
	trainers=s.get("trainers",{}).duplicate(true)
	task_calendar.clear_phase("human_work");task_calendar.clear_phase("human_series");task_calendar.clear_phase("human_contract")
	for a in animals.values():
		if not a.get("human_job",{}).is_empty():task_calendar.schedule("human_work",a.uid,int(a.human_job.due))
		if a.get("human_mind",{}).has("challenge"):task_calendar.schedule("human_series",a.uid,minute)
		if a.get("human_mind",{}).has("employment"):HumanNPC.schedule_order(self,a)
		cohort_travel_update(a.uid)
	Realtime.TransformSkill.SpecialBattle.rebuild_projection_index(self)
	# Trainer.valid has already checked every bag. Publish the canonical
	# integer item counts instead of retaining JSON floating point values.
	for id in trainers:
		var restored_bag=Trainer.bag(self,id)
		trainers[id].bag=restored_bag.snapshot()
	regional_history=s.get("regional_history",{}).duplicate(true)
	population_retired=s.get("population_retired",{}).duplicate(true)
	soil=s.get("soil",{}).duplicate(true); presentation_soil_additions.clear(); presentation_snow_owner={}; presentation_snow_ready=false; presentation_snow_cells.clear(); caves=s.get("caves",{}).duplicate(true); next_cave=int(s.get("next_cave",1)); cave_player={}
	ambient_energy=s.get("ambient_energy",{}).duplicate(true)
	ambient_minute=int(s.get("ambient_minute",-1))
	space_segments=restored_segments
	if expanded_formal_kanto: home_ranges=s.home_ranges.duplicate(true)
	for a in animals.values(): Social.defaults(a)
	for k in ["play_minutes","play_sessions"]:
		if not totals.has(k): totals[k]=0
	for k in ["solo_minutes","watch_minutes"]:
		if not totals.has(k): totals[k]=0
	if not totals.has("leisure_modes"): totals.leisure_modes={}
	for k in ["leaf_litter_growth","leaf_litter_decay"]:
		if not totals.has(k): totals[k]=0
	_rebuild_geometry()
	var before_habitat:=resources.size()
	Habitat.install(self)
	# A v3 journal owns its exact resource inventory. The older bird-cover
	# installer would add thousands of new patch IDs during every first reload.
	if not expanded_formal_kanto: Habitat.install_bird_cover(self)
	Nests.migrate(self)
	# Both habitat installers only add resources; nest migration changes
	# nest metadata, not terrain. No second rebuild if topology is unchanged.
	if not get_meta("exact_sparse_geometry",true) or not expanded_formal_kanto or resources.size()!=before_habitat:_rebuild_geometry()
	Entities.install(self,false)
	if caves_enabled and not totals.get(Entities.Heightfield.Atlas.GEOGRAPHY,false) and not Caves.install(self): return _restore_failure("3728: if caves_enabled and not totals.get(Entities.Heightfield.Atlas.GEOGRAPHY,false) and not Caves.install(self):")
	if rodent_family_enabled and not kanto_test_profile and not Rodents.install(self): return _restore_failure("3729: if rodent_family_enabled and not kanto_test_profile and not Rodents.install(self):")
	# Old expanded maps gain empty producer roots once, never free food.
	# Subsequent growth debits the existing shore nutrient ledger.
	if expanded_formal_kanto and totals.get("kanto_large_map",false) and not totals.get("aquatic_basins_v1",false):
		Entities.More.install_water_producers(self,false)
		_rebuild_geometry()
	if not Entities.Basins.upgrade_anchor(self):return _restore_failure("3735: if not Entities.Basins.upgrade_anchor(self):")
	if not Entities.Basins.conserved(self,resources,animals,caves,totals,water_cells):return _restore_failure("3736: if not Entities.Basins.conserved(self,resources,animals,caves,totals,water_cells):")
	Entities.Berries.install(self)
	Caves.widen_mountain(self)
	return true
