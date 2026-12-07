extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Social = preload("res://runtime/ecology/caterpie_social.gd")
const Identity = preload("res://runtime/ecology/ecology_individual.gd")
const Needs = preload("res://runtime/ecology/ecology_needs.gd")
const Relations = preload("res://runtime/ecology/ecology_relationships.gd")
const Profiles = preload("res://runtime/ecology/ecology_profiles.gd")
const Leisure = preload("res://runtime/ecology/ecology_leisure.gd")
const Courtship = preload("res://runtime/ecology/ecology_courtship.gd")
const Habitat = preload("res://runtime/ecology/ecology_environment.gd")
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
## Do not release the experimental air-lane scheduler: the two-seed soak
## exposed a natural hide-and-seek regression and high contention remained.
## The isolated Flight QA calls its reservation routine explicitly.
const EXPERIMENTAL_FLIGHT_SPACE:=false
var duels:Dictionary={}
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
const WEST_ID := 290001
const EAST_ID := 290002
const SEAM_X := 32
const DIRS: Array[Vector2i] = [Vector2i(0,1),Vector2i(-1,0),Vector2i(1,0),Vector2i(0,-1)]
const Birds=preload("res://tools/_motion_debug_ecology_birds.gd")
var bird_family_enabled:=false
const SPECIES := ["CATERPIE","METAPOD","BUTTERFREE","PIDGEY","PIDGEOTTO","PIDGEOT"]
const RULES := {"leaf_meal":10,"larval_leaf_requirement":180,"pupal_minutes":1440,"egg_minutes":1440,"nectar_meal":4}
var minute := 0
var next_uid := 1
var resources: Dictionary = {}
var animals: Dictionary = {}
var water_cells: Dictionary = {}
var events: Array = []
var totals: Dictionary = {"leaf_eaten":0,"nectar_eaten":0,"water_drunk":0,"leaf_growth":0,"nectar_growth":0,"pollinations":0,"births":0,"hatches":0,"evolutions":0,"deaths":0,"steps":0,"play_minutes":0,"play_sessions":0,"solo_minutes":0,"watch_minutes":0,"leisure_modes":{}}
var initialized := false
var rng := RandomNumberGenerator.new()
var cell_index: Dictionary = {}
var banks: Array[Vector2i] = []
var ground_path := AStarGrid2D.new()
var air_path := AStarGrid2D.new()
# A physical player in the visible map is a transient obstacle, not a
# second serialized creature. The main world derives it from its own cell.
var player_obstacle:=Vector2i(-1,-1)
var player_previous:=Vector2i(-1,-1)

func xy(p:Vector2i) -> Array: return [p.x,p.y]
func pos(a:Array) -> Vector2i: return Vector2i(int(a[0]),int(a[1]))
func key(p:Vector2i) -> String: return "%d,%d" % [p.x,p.y]
static func region_id(p:Vector2i)->int: return WEST_ID if p.x<SEAM_X else EAST_ID
static func region_rect(id:int)->Rect2i:
	return Rect2i(0,0,SEAM_X,HEIGHT) if id==WEST_ID else Rect2i(SEAM_X,0,WIDTH-SEAM_X,HEIGHT)
func inside(p:Vector2i) -> bool: return p.x>=0 and p.y>=0 and p.x<WIDTH and p.y<HEIGHT
func event(kind:String,uid:String,details:Dictionary={}) -> void:
	var entry:Dictionary={"minute":minute,"kind":kind,"uid":uid,"data":details.duplicate(true)}
	events.append(entry)
	if kind in ["eat_leaf","eat_seed","feed_chick","nectar","drink","social_contact_started","leisure_declined","game_completed","leisure_completed","courtship_completed","courtship_declined"]:
		# A presentation replay cursor, not a second needs/reward ledger.
		totals.presentation_serial=int(totals.get("presentation_serial",0))+1
		entry.data.presentation_serial=totals.presentation_serial
	if kind in ["evolution","egg_laid","hatch","play_completed","groom_completed","death","leisure_completed","courtship_completed","courtship_declined","leisure_declined","game_completed","leisure_left","spar_started","spar_finished","spar_cancelled","spar_declined","hit","wound_received","wound_healed","bleeding_stopped","chase_round","infection_started","infection_resolved"]:
		if animals.has(uid): Relations.remember(animals[uid],entry)
		if kind in ["play_completed","courtship_completed"] and animals.has(details.get("partner","")): Relations.remember(animals[details.partner],entry)
		if kind=="egg_laid":
			for id in details.get("parents",[]):
				if animals.has(id): Relations.remember(animals[id],entry)
	if events.size()>500: events.pop_front()
	if kind.begins_with("tribe_") and animals.has(uid): Relations.remember(animals[uid],entry)
	if Experience.ACTIVITY.has(kind) and animals.has(uid): Experience.activity(self,animals[uid],kind,details)

func notice_player_step(from:Vector2i,to:Vector2i)->void:
	if not inside(from) or not inside(to) or distance(from,to)!=1: return
	for a in animals.values():
		if (a.species_id=="CATERPIE" or Profiles.flies(a)) and Profiles.mobile(a) and not Birds.dependent(a) and duel_of(a.uid)=="" and distance(pos(a.cell),to)<=2 and distance(pos(a.cell),to)<distance(pos(a.cell),from) and Defense.detectable(self,to,a):
			Defense.alert(self,a,"player",to,"player")

func setup(seed_value:int=20261203) -> void:
	if initialized: return
	if not individual.load_family(): push_error("Missing exact ecology individual catalog"); return
	initialized=true; rng.seed=seed_value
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
	totals.leaf_litter_growth=0; totals.leaf_litter_decay=0
	# Initial population seeded only once; different stages are not respawned on reload.
	for i in range(8):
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
	if bird_family_enabled: Birds.install(self)
	Habitat.install_bird_cover(self)
	_rebuild_geometry()

func add_resource(id:String,kind:String,p:Vector2i,capacity:int) -> void:
	resources[id]={"id":id,"kind":kind,"cell":xy(p),"stock":capacity,"capacity":capacity,"pollinated":0,"occupants":[]}
	cell_index[key(p)]=id

func _rebuild_geometry() -> void:
	cell_index.clear(); banks.clear()
	for r in resources.values():
		if r.kind not in ["water","leaf"]: cell_index[key(pos(r.cell))]=r.id
	var ordered:=resources.keys(); ordered.sort()
	for id in ordered:
		var r:Dictionary=resources[id]
		if r.kind=="leaf" and str(r.get("carrier",""))=="" and not cell_index.has(key(pos(r.cell))): cell_index[key(pos(r.cell))]=r.id
	for path in [ground_path,air_path]:
		path.region=Rect2i(0,0,WIDTH,HEIGHT); path.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER; path.update()
	for y in range(HEIGHT):
		for x in range(WIDTH):
			var p:=Vector2i(x,y)
			if not walkable(p): ground_path.set_point_solid(p)
	for p in water_cells.values():
		for d in DIRS:
			var bank:=pos(p)+d
			if walkable(bank) and bank not in banks: banks.append(bank)
	# Save JSON dictionary key order differs from initial water generation.
	# Equal-distance shore selection must use the same canonical bank order.
	banks.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)

func reindex_leaf_at(p:Vector2i)->void:
	var k:=key(p); var id:String=cell_index.get(k,"")
	if id!="" and resources[id].kind!="leaf": return
	cell_index.erase(k)
	var selected:=""
	for r in resources.values():
		if r.kind=="leaf" and r.get("carrier","")=="" and pos(r.cell)==p and (selected=="" or r.id<selected): selected=r.id
	if selected!="": cell_index[k]=selected

func resource_at(p:Vector2i) -> String:
	return str(cell_index.get(key(p),""))

func walkable(p:Vector2i,fly:bool=false) -> bool:
	if not inside(p): return false
	if fly: return true
	if water_cells.has(key(p)): return false
	var id:=resource_at(p)
	return id.is_empty() or resources[id].kind!="tree"

func spawn(species:String,p:Vector2i,gender:String,egg:bool=false,parent_ids:Array=[],initial_placement:bool=false) -> String:
	var uid:="wild:caterpie:%06d"%next_uid; next_uid+=1
	var legacy:Dictionary={"uid":uid,"species":species,"level":1 if egg else (5 if species=="CATERPIE" else 7 if species=="METAPOD" else 10 if species=="BUTTERFREE" else int(Profiles.FAMILY[species].initial_level)),"gender":gender,"personal_id":rng.randi(),"cell":xy(p),"direction":2,"hunger":30,"thirst":20,"energy":90,"health":100,"age":0,"stage_age":0,"leaf_eaten":0,"nectar_eaten":0,"reserve":0,"activity":"egg" if egg else "idle","target":"","attached":"","alive":true,"egg":egg,"parents":parent_ids.duplicate(),"last_breed":-2880,"last_flower":"","pollination_pollen":false}
	var a:=individual.migrate(legacy,true,true)
	if a.is_empty(): push_error("Individual creation failed: "+uid); return ""
	if egg and parent_ids.size()==2 and animals.has(parent_ids[0]) and animals.has(parent_ids[1]):
		if not individual.inherit(a,[animals[parent_ids[0]],animals[parent_ids[1]]]): push_error("Invalid egg inheritance: "+uid); return ""
	if size_variation_enabled and spatial_motion_enabled:
		a.size_value=Profiles.Size.inherit(a,[animals[parent_ids[0]],animals[parent_ids[1]]]) if egg and parent_ids.size()==2 and animals.has(parent_ids[0]) and animals.has(parent_ids[1]) else Profiles.Size.initial(a)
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
	a.birth_cell=xy(p) if egg else []; a.origin="ecology_lab"
	animals[uid]=a
	Social.defaults(animals[uid])
	Needs.defaults(animals[uid])
	Leisure.defaults(animals[uid])
	Courtship.defaults(animals[uid])
	animals[uid].spin_minutes=0
	return uid

func attach(a:Dictionary,id:String,preferred_slot:int=-1) -> bool:
	if a.has("rt_walk") or a.has("rt_space"): return false
	if not resources.has(id) or resources[id].kind!="tree": return false
	var r:Dictionary=resources[id]
	if spatial_motion_enabled and not a.is_egg and a.attached!=id and Courtship.tree_reserved(self,id,a.uid): return false
	if r.occupants.size()>=3 and a.uid not in r.occupants: return false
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
	a.erase("rt_position")
	if landing_slot>=0: a.branch_slot=landing_slot
	if not a.has("branch_slot"):
		var used:Array=[]
		for uid in r.occupants:
			if uid!=a.uid and animals.has(uid): used.append(int(animals[uid].get("branch_slot",-1)))
		for slot in range(3):
			if slot not in used: a.branch_slot=slot; break
	if spatial_motion_enabled: a.space_airborne=false; a.flight_level=0
	if spatial_motion_enabled: SpatialMotion.release(a)
	# Actor remains on the adjacent ground cell; presentation offsets it into crown.
	return true

func detach(a:Dictionary) -> void:
	Nests.release_egg(self,a)
	if resources.has(a.attached):
		ensure_branch_slots(resources[a.attached])
		resources[a.attached].occupants.erase(a.uid)
	a.attached=""
	a.erase("branch_slot")

func ensure_branch_slots(r:Dictionary)->void:
	var used:Array=[]
	for uid in r.occupants:
		if animals.has(uid) and animals[uid].has("branch_slot"): used.append(int(animals[uid].branch_slot))
	for uid in r.occupants:
		if not animals.has(uid) or animals[uid].has("branch_slot"): continue
		for slot in range(3):
			if slot not in used: animals[uid].branch_slot=slot; used.append(slot); break

func branch_slot(a:Dictionary)->int:
	return int(a.get("branch_slot",resources[a.attached].occupants.find(a.uid))) if resources.has(a.attached) else -1

func available_cells(r:Dictionary,fly:bool) -> Array[Vector2i]:
	var out:Array[Vector2i]=[]
	if r.kind=="water":
		return banks
	else:
		var at:=pos(r.cell)
		if r.kind in ["flower","leaf","grass","shrub","seed","dust"] and walkable(at,fly): out.append(at)
		if r.kind in ["grass","shrub","dust"]: return out
		for d in DIRS:
			var p:=at+d
			if walkable(p,fly): out.append(p)
	return out

func resource_cells(a:Dictionary,r:Dictionary,fly:bool)->Array[Vector2i]:
	if continuous_space_enabled and r.kind in ["flower","seed"]:
		var sites:Array[Vector2i]=[]
		var center:=pos(r.cell)
		for x in range(-1,2):
			for y in range(-1,2):
				var p:=center+Vector2i(x,y)
				if walkable(p) and not Motor.Contact.food_site(self,a,r,p).is_empty(): sites.append(p)
		return sites
	if r.kind!="water" or not continuous_space_enabled or not Profiles.bird(a): return available_cells(r,fly)
	var out:Array[Vector2i]=[]; var seen:Dictionary={}
	for bank in banks:
		for x in range(-2,3):
			for y in range(-2,3):
				var p:=bank+Vector2i(x,y)
				if seen.has(p): continue
				seen[p]=true
				if walkable(p) and not Motor.Contact.water_site(self,a,p,water_cells).is_empty(): out.append(p)
	return out

func distance(a:Vector2i,b:Vector2i) -> int: return absi(a.x-b.x)+absi(a.y-b.y)

func ground_blockers(uid:String)->Dictionary:
	var blocked:Dictionary={}
	for other in animals.values():
		if other.uid==uid or not visible_body(other) or other.attached!="" or Profiles.airborne(other): continue
		blocked[key(pos(other.cell))]=true
	return blocked

func route(start:Vector2i,goal:Vector2i,fly:bool=false,blocked:Dictionary={}) -> Array[Vector2i]:
	if start==goal: return []
	if not walkable(goal,fly): return []
	var path:=air_path if fly else ground_path
	var blocks_player:=not fly and walkable(player_obstacle) and player_obstacle!=start
	if blocks_player:
		if goal==player_obstacle: return []
		path.set_point_solid(player_obstacle,true)
	var temporary:Array[Vector2i]=[]
	if not fly:
		for k in blocked:
			var c:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
			if c==start or not inside(c) or path.is_point_solid(c): continue
			path.set_point_solid(c,true); temporary.append(c)
	var result:Array[Vector2i]=[]
	if not path.is_point_solid(goal): result=path.get_id_path(start,goal)
	for c in temporary: path.set_point_solid(c,false)
	if blocks_player: path.set_point_solid(player_obstacle,false)
	if not result.is_empty(): result.pop_front()
	return result

func nearest(a:Dictionary,kind:String,needs_stock:bool=true) -> Dictionary:
	var fly:bool=Profiles.flies(a); var start:=pos(a.cell)
	var blocked:=ground_blockers(a.uid) if not fly or EXPERIMENTAL_FLIGHT_SPACE else {}
	if spatial_motion_enabled and not fly:
		blocked.merge(SpatialMotion.ground_mask(self,a),true)
	var landing_blocked:Dictionary=SpatialMotion.ground_mask(self,a) if spatial_motion_enabled and fly else {}
	var reservations:Dictionary={}
	if spatial_motion_enabled and fly:
		reservations=SpatialMotion.destination_mask(self,a)
		landing_blocked.merge(reservations,true)
	var candidates:Array=[]
	var intent:Dictionary=a.get("space_destination",{})
	if spatial_motion_enabled and fly and not intent.is_empty() and int(intent.until)>minute and resources.has(intent.resource):
		var reserved:Dictionary=resources[intent.resource]
		var goal:=pos(intent.goal)
		# A valid reservation survives a passing flyer's projection. The
		# actual landing still requires a clear swept volume. If no progress
		# occurs before expiry, the next search picks a different site.
		if reserved.kind==kind and (not needs_stock or reserved.stock>0) and goal in resource_cells(a,reserved,fly) and walkable(goal) and goal!=player_obstacle and not reservations.has(key(goal)) and (start==goal or not route(start,goal,fly,blocked).is_empty()) and (not continuous_space_enabled or kind!="water" or (not Motor.Contact.water_site(self,a,goal,water_cells).is_empty() and not (a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==goal and minute<int(a.get("space_goal_retry",0))))):
			return {"id":reserved.id,"goal":goal,"distance":distance(start,goal)}
	for id in resources:
		var r:Dictionary=resources[id]
		if r.kind!=kind or (needs_stock and int(r.stock)<=0) or (r.kind=="leaf" and str(r.get("carrier",""))!=""): continue
		if kind=="tree" and r.occupants.size()>=3 and a.uid not in r.occupants: continue
		if spatial_motion_enabled and kind=="tree" and a.attached!=id and Courtship.tree_reserved(self,id,a.uid): continue
		if spatial_motion_enabled and kind=="tree":
			if a.get("space_rejected_tree","")==id and minute<int(a.get("space_tree_retry",0)): continue
		var best:=Vector2i(-1,-1); var length:=99999
		for p in resource_cells(a,r,fly):
			if continuous_space_enabled and kind=="water":
				if Motor.Contact.water_site(self,a,p,water_cells).is_empty(): continue
				if a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==p and minute<int(a.get("space_goal_retry",0)): continue
			if p==player_obstacle or (p!=start and blocked.has(key(p))): continue
			if EXPERIMENTAL_FLIGHT_SPACE and fly and not walkable(p): continue
			if spatial_motion_enabled and fly and kind!="tree" and (not walkable(p) or landing_blocked.has(key(p))): continue
			if spatial_motion_enabled and fly and not intent.is_empty() and intent.resource==id and int(intent.until)<=minute and p==pos(intent.goal): continue
			if spatial_motion_enabled and fly and a.get("space_rejected_goal",[]).size()==2 and pos(a.space_rejected_goal)==p and minute<int(a.get("space_goal_retry",0)): continue
			var n:=distance(start,p)
			if size_variation_enabled and kind in ["tree","water"] and not fly:
				candidates.append({"id":id,"goal":p,"distance":n}); continue
			if n<length and (kind!="tree" or walkable(p,false)): length=n; best=p
		if kind=="flower" and a.last_flower==id: length+=4
		if best.x>=0: candidates.append({"id":id,"goal":best,"distance":length})
	candidates.sort_custom(func(x,y):
		if x.distance!=y.distance: return x.distance<y.distance
		if x.id!=y.id: return x.id<y.id
		if size_variation_enabled and kind=="water" and not fly: return x.goal.y<y.goal.y if x.goal.y!=y.goal.y else x.goal.x<y.goal.x
		return key(x.goal)<key(y.goal))
	for c in candidates:
		if size_variation_enabled and kind=="tree" and not fly and not SpatialMotion.branch_approach_available(self,a,resources[c.id],c.goal): continue
		if spatial_motion_enabled and kind=="tree" and not SpatialMotion.branch_available(self,a,resources[c.id]): continue
		var path:=route(start,c.goal,fly,blocked)
		if start==c.goal or not path.is_empty(): return c
	return {}

func approach(a:Dictionary,target:Dictionary,activity:String) -> bool:
	if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): return false
	var reached:=_approach_step(a,target,activity)
	# A living resource journey retains its destination between physical
	# edges. Biology still ticks once per five minutes; only navigation
	# continues here. No resource consumption or extra AI turns.
	if not reached and Motor.ordinary_space(self,a) and a.leisure_id=="" and a.courtship.is_empty() and a.play_partner=="" and duel_of(a.uid)=="" and not Tribes.on_duty(self,a.uid) and not target.is_empty() and activity in ["crawl","fly"] and resources.has(target.id) and resources[target.id].kind in ["tree","flower","water","grass","shrub","seed","dust"]:
		var job:Dictionary=a.get("rt_walk",a.get("rt_space",{}))
		if not job.is_empty():
			job.journey={"resource":target.id,"goal":xy(target.goal),"action":activity}
	return reached

func continue_journey(a:Dictionary,job:Dictionary)->void:
	var j:Dictionary=job.get("journey",{})
	if j.is_empty() or not Motor.ordinary_space(self,a) or not resources.has(j.resource) or a.target!=j.resource: return
	var r:Dictionary=resources[j.resource]
	if r.kind in ["water","flower","seed"] and r.stock<=0: return
	if r.kind in ["grass","shrub"] and (a.get("defense",{}).get("refuge","")!=r.id or Defense.claimed(self,r.id,a.uid)): return
	approach(a,{"id":j.resource,"goal":pos(j.goal)},j.action)
	if a.has("rt_walk") or a.has("rt_space"):
		totals.continuous_route_links=int(totals.get("continuous_route_links",0))+1

func valid_journey(a:Dictionary,rs:Dictionary)->bool:
	for field in ["rt_walk","rt_space"]:
		var job:Dictionary=a.get(field,{})
		if not job.has("journey"): continue
		var j:Variant=job.journey
		if not j is Dictionary or not j.get("resource") is String or not rs.has(j.resource) or j.resource!=a.target or j.get("action") not in ["crawl","fly"] or not j.get("goal") is Array or j.goal.size()!=2: return false
		if not Combat.integral(j.goal[0]) or not Combat.integral(j.goal[1]) or not inside(pos(j.goal)): return false
		var r:Dictionary=rs[j.resource]
		if r.kind not in ["tree","flower","water","grass","shrub","seed","dust"] or (r.kind in ["grass","shrub"] and (j.goal!=r.cell or a.get("defense",{}).get("refuge","")!=r.id)) or (r.kind=="dust" and j.goal!=r.cell): return false
		if r.kind=="tree" and distance(pos(j.goal),pos(r.cell))!=1: return false
		if r.kind in ["flower","seed"] and distance(pos(j.goal),pos(r.cell))>1 and Motor.Contact.food_site(self,a,r,pos(j.goal)).is_empty(): return false
		if j.action!=("fly" if Profiles.flies(a) else "crawl"): return false
	return true

func _approach_step(a:Dictionary,target:Dictionary,activity:String) -> bool:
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
	var fly:bool=Profiles.flies(a); var blocked:=ground_blockers(a.uid) if not fly else {}
	if spatial_motion_enabled and not fly: blocked.merge(SpatialMotion.ground_mask(self,a),true)
	var path:=route(start,goal,fly,blocked)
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
		if not SpatialMotion.permits(self,a,from,dest):
			if not size_variation_enabled or bool(target.get("strict_route",false)): return false
			# A legal endpoint does not imply a legal swept edge. Remember the
			# blocked first cell briefly and take a real alternate route, instead
			# of retrying the identical edge for hours while starving/thirsty.
			a.space_ground_reject=xy(to); a.space_ground_retry=minute+30
			blocked[key(to)]=true
			var best:=Vector2i(-1,-1); var cost:=99999
			var context:=SpatialMotion.sweep_context(self,a)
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
			Motor.queue_ground(self,a,to,activity); return false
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
	if region_id(start)!=region_id(to):
		totals.region_crossings=int(totals.get("region_crossings",0))+1
		event("region_crossed",a.uid,{"from":region_id(start),"to":region_id(to),"cell":xy(to)})
	return false

func eat(a:Dictionary,kind:String) -> void:
	var t:=nearest(a,kind)
	var site:Dictionary={}
	if continuous_space_enabled and kind in ["flower","seed"] and not t.is_empty(): site=Motor.Contact.food_site(self,a,resources[t.id],t.goal)
	var reached:bool=not site.is_empty() and not a.has("rt_space") and not a.has("rt_walk") and not a.has("rt_air") and a.attached=="" and not SpatialMotion.airborne(a) and Motor.point(a).distance_to(site.stand)<0.01 and pos(a.cell)==t.goal
	if not reached:
		if not approach(a,t,"fly" if Profiles.flies(a) else "crawl"): return
		if continuous_space_enabled and kind in ["flower","seed"]:
			if site.is_empty(): return
			if not Motor.queue_food(self,a,site):
				a.space_rejected_goal=xy(t.goal); a.space_goal_retry=minute+30; SpatialMotion.release(a)
			return
	var r:Dictionary=resources[t.id]
	var look:=pos(r.cell)-pos(a.cell)
	if reached: a.direction=int(site.direction)
	elif look!=Vector2i.ZERO: a.direction=6 if absi(look.x)>absi(look.y) and look.x>0 else 4 if absi(look.x)>absi(look.y) else 2 if look.y>0 else 8
	var profile:Dictionary=Profiles.get_profile(a)
	var amount:=mini(int(r.stock),Profiles.Size.meal(a,int(profile.meal),profile))
	if amount<=0: return
	if kind=="tree":
		if not attach(a,str(r.id)):
			if a.has("rt_space"): return
			if spatial_motion_enabled:
				a.space_rejected_tree=r.id; a.space_tree_retry=minute+30
			a.activity="search_failed"; return
		a.leaf_eaten=int(a.leaf_eaten)+amount; totals.leaf_eaten+=amount; a.reserve=minf(100,float(a.reserve)+Profiles.Size.satiation(a,amount,1.0,profile))
		a.hunger=maxf(0,float(a.hunger)-Profiles.Size.satiation(a,amount,3.0,profile)); a.activity="eat_leaf"
	elif kind=="seed":
		Birds.eat_seed(self,a,amount)
	else:
		a.nectar_eaten=int(a.nectar_eaten)+amount; totals.nectar_eaten+=amount
		a.hunger=maxf(0,float(a.hunger)-Profiles.Size.satiation(a,amount,8.0,profile)); a.activity="nectar"
		if a.pollination_pollen and a.last_flower!=r.id:
			r.pollinated+=1; totals.pollinations+=1; event("pollinate",a.uid,{"flower":r.id,"from":a.last_flower})
		a.pollination_pollen=true; a.last_flower=r.id
	r.stock=int(r.stock)-amount
	var details:Dictionary={"resource":r.id,"amount":amount}
	if reached: details.contact=Motor.pack(site.edge); details.stand=Motor.pack(site.stand)
	if kind=="tree" and continuous_space_enabled: details.branch=branch_slot(a); details.position=Motor.pack3(Motor.point3(self,a))
	event(a.activity,a.uid,details)
	if kind!="seed": Experience.nutrition(self,a,"leaf" if kind=="tree" else "nectar",float(amount)/Profiles.Size.demand(a,profile))
	if spatial_motion_enabled: SpatialMotion.release(a)

func drink(a:Dictionary) -> void:
	var t:=nearest(a,"water")
	var site:Dictionary={}
	if continuous_space_enabled and not t.is_empty(): site=Motor.Contact.water_site(self,a,t.goal,water_cells)
	var reached:bool=continuous_space_enabled and not site.is_empty() and not a.has("rt_space") and not a.has("rt_walk") and a.attached=="" and not SpatialMotion.airborne(a) and Motor.point(a).distance_to(site.stand)<0.01 and pos(a.cell)==t.goal
	if not reached:
		if not approach(a,t,"fly" if Profiles.flies(a) else "crawl"): return
		if continuous_space_enabled:
			if site.is_empty(): return
			if not Motor.queue_drink(self,a,site):
				a.space_rejected_goal=xy(t.goal); a.space_goal_retry=minute+30; SpatialMotion.release(a)
			return
	var profile:Dictionary=Profiles.get_profile(a)
	var r:Dictionary=resources[t.id]; var amount:=mini(Profiles.Size.meal(a,5,profile),int(r.stock))
	if amount<=0: return
	if reached: a.direction=int(site.direction)
	else:
		for d in DIRS:
			if water_cells.has(key(pos(a.cell)+d)):
				a.direction=2 if d.y>0 else 8 if d.y<0 else 6 if d.x>0 else 4
				break
	detach(a); r.stock=int(r.stock)-amount; totals.water_drunk+=amount
	a.thirst=maxf(0,float(a.thirst)-Profiles.Size.satiation(a,amount,12.0,profile)); a.activity="drink"
	var details:Dictionary={"resource":r.id,"amount":amount}
	if reached: details.contact=Motor.pack(site.edge); details.stand=Motor.pack(site.stand)
	event("drink",a.uid,details)
	Experience.nutrition(self,a,"water",float(amount)/Profiles.Size.demand(a,profile))
	if spatial_motion_enabled: SpatialMotion.release(a)

func shelter(a:Dictionary,activity:String) -> void:
	var t:=nearest(a,"tree",false)
	if not approach(a,t,"fly" if Profiles.flies(a) else "crawl"): return
	if attach(a,str(t.id)):
		a.activity=activity
		if activity=="sleep": Vitals.restore_energy(a,3.0,true)
	elif spatial_motion_enabled:
		if a.has("rt_space"): return
		if Profiles.flies(a) and SpatialMotion.branch_reposition(self,a,resources[t.id]): return
		a.space_rejected_tree=t.id; a.space_tree_retry=minute+30
		a.activity="fly" if SpatialMotion.airborne(a) else "search_failed"

func evolve(a:Dictionary,target:String,level:int) -> bool:
	if a.has("rt_walk") or a.has("rt_space"): return false
	var before:String=a.species_id
	if not individual.evolve(a,target,level): push_error("Invalid evolution: "+str(a.uid)); return false
	Defense.clear(self,a,"evolution")
	Social.cancel(self,a)
	Leisure.remove(self,a)
	Courtship.cancel(self,a)
	a.stage_age=0; totals.evolutions+=1
	event("evolution",a.uid,{"from":before,"to":target,"level":level})
	return true

func tick_animal(a:Dictionary) -> void:
	if not a.alive: return
	a.age=int(a.age)+5; a.stage_age=int(a.stage_age)+5
	if a.is_egg:
		a.egg_steps=individual.remaining_egg_steps(a)
		if a.stage_age>=RULES.egg_minutes:
			if spatial_motion_enabled and not SpatialMotion.stage_clear(self,a,a.species_id,false): return
			if individual.hatch(a):
				a.stage_age=0; a.activity="hatch"; a.hunger=30; totals.hatches+=1
				if Profiles.bird(a): Birds.hatched(self,a)
				if spatial_motion_enabled: Nests.release_egg(self,a)
				elif not Profiles.bird(a): detach(a)
				event("hatch",a.uid)
		return
	if int(a.hp)==0:
		Motor.knockout_air(self,a)
		Defense.clear(self,a,"knockout")
		Motor.cancel_walk(a)
		a.activity="rest"
		# Incapacitation is not death. Unattended hunger/thirst still progress.
		if a.species_id=="METAPOD": a.reserve=maxf(0,float(a.reserve)-0.15)
		else:
			a.hunger=minf(100,float(a.hunger)+0.35); a.thirst=minf(100,float(a.thirst)+0.22)
		Vitals.ko_tick(self,a)
		return
	if a.has("caught_by"): a.erase("caught_by")
	if duel_of(a.uid)!="":
		# Combat owns the action for this tick, not the biological needs.
		a.hunger=minf(100,float(a.hunger)+float(Profiles.get_profile(a).hunger_rate))
		a.thirst=minf(100,float(a.thirst)+0.22); a.energy=maxf(0,float(a.energy)-0.24)
		if a.hunger>=95 or a.thirst>=95: Vitals.harm(self,a,0.4)
		return
	if a.species_id=="METAPOD":
		a.activity="pupa_rest" if minute%1440<360 or minute%1440>=1200 else "pupa_sense"
		if a.attached=="": Vitals.harm(self,a,0.08)
		for other in animals.values():
			if other.uid!=a.uid and other.alive and not other.is_egg and distance(pos(a.cell),pos(other.cell))<=1 and other.activity in ["fly","crawl","climb","eat_leaf","courtship"]:
				a.activity="pupa_react"; break
		var before_reserve:float=a.reserve
		a.reserve=maxf(0,float(a.reserve)-0.15)
		Experience.nutrition(self,a,"pupal_reserve",before_reserve-float(a.reserve))
		if a.reserve<=0: Vitals.harm(self,a,0.5)
		if a.stage_age>=RULES.pupal_minutes and a.reserve>0 and a.hp>0 and a.level>=10:
			if not spatial_motion_enabled or SpatialMotion.stage_clear(self,a,"BUTTERFREE",false):
				if evolve(a,"BUTTERFREE",10):
					a.hunger=35; a.thirst=25
					if not spatial_motion_enabled: detach(a)
					a.activity="emerge"
		if a.hp==0: Vitals.ko_tick(self,a)
		return
	var profile:Dictionary=Profiles.get_profile(a)
	a.hunger=minf(100,float(a.hunger)+float(profile.hunger_rate))
	a.thirst=minf(100,float(a.thirst)+0.22); a.energy=maxf(0,float(a.energy)-0.24)
	if a.hunger>=95 or a.thirst>=95: Vitals.harm(self,a,0.4)
	if a.species_id=="BUTTERFREE" or Profiles.bird(a):
		var span:int=Profiles.adult_lifespan_minutes(a)
		var aging:float=float(a.age if Profiles.bird(a) else a.stage_age)
		if aging>span*0.85:
			Vitals.harm(self,a,0.1+0.6*clampf((aging-span*0.85)/(span*0.15),0,1))
	if a.hp==0: Motor.knockout_air(self,a); Vitals.ko_tick(self,a); return
	if a.has("rt_air"): return
	if Motor.emergency_air(self,a): return
	if Defense.tick(self,a): return
	# Biological needs continue to accrue while a physical journey is active.
	# Neither the five-minute scheduler nor another resource call may jump it.
	if a.has("rt_walk") or a.has("rt_space"): return
	if Profiles.bird(a) and Birds.tick(self,a): return
	# A distant water journey must not starve a crawler whose food need will
	# become critical first. Compare the remaining normalized time budgets.
	if a.thirst>=60 and (not size_variation_enabled or a.hunger<45 or (95.0-float(a.thirst))/0.22<=(95.0-float(a.hunger))/maxf(0.01,float(profile.hunger_rate))): drink(a); return
	if a.hunger>=45: eat(a,str(profile.diet)); return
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
	if a.species_id=="CATERPIE" and a.leaf_eaten>=ceili(RULES.larval_leaf_requirement*Profiles.Size.demand(a,profile)) and a.level>=7 and a.reserve>=60:
		shelter(a,"spin")
		if a.activity=="spin":
			a.spin_minutes=int(a.spin_minutes)+5
			if a.spin_minutes>=15:
				if (not spatial_motion_enabled or SpatialMotion.stage_clear(self,a,"METAPOD",false)) and evolve(a,"METAPOD",7): a.activity="pupa"; a.spin_minutes=0
				else: a.spin_minutes=10
		return
	if a.energy<40 or a.sleep_pressure>=75 or (a.activity=="sleep" and a.sleep_pressure>20) or (profile.nocturnal_rest and (minute%1440<360 or minute%1440>=1200)):
		shelter(a,"sleep"); return
	if Needs.groom(self,a): return
	# Idle means rest, not random movement. Butterfree proactively seeks new blooms
	# only when carrying pollen and when food is available.
	if a.species_id=="BUTTERFREE" and a.hunger>=25 and (not spatial_motion_enabled or a.courtship.is_empty() or a.hunger>=40): eat(a,"flower"); return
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

func die(a:Dictionary) -> void:
	if not a.alive: return
	Defense.clear(self,a,"death")
	Birds.lose_carry(self,a)
	Birds.end_hunt(self,a,"death")
	for field in ["bird_survey","bird_detail","bird_fledge","bird_warn","bird_avoid"]: a.erase(field)
	Motor.cancel_walk(a)
	var transit:Dictionary=a.get("rt_space",{})
	var actual:Vector3=Motor.unpack3(transit.point) if not transit.is_empty() else Vector3.ZERO
	a.erase("rt_space")
	var airborne_height:=0.0
	if a.has("rt_air"):
		var air:=Motor.unpack3(a.rt_air)
		a.rt_position=Motor.pack(Vector2(air.x,air.y)); airborne_height=air.z; a.erase("rt_air")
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
	totals.deaths+=1; event("death",a.uid,{"cell":a.cell.duplicate(),"corpse_until":a.corpse_until})

func duel_of(uid:String)->String:
	for id in duels:
		if uid in duels[id].ids: return id
	return ""

func visible_body(a:Dictionary)->bool:
	return not a.get("predation_consumed",false) and (a.alive or int(a.get("corpse_until",-1))>minute)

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

func hit(attacker:Dictionary,target:Dictionary,amount:int,lethal:bool=false,context:Dictionary={})->bool:
	# Same authoritative damage path for formal sparring and isolated fixtures.
	# No renderer is allowed to invoke this function.
	if attacker.uid==target.uid or not attacker.alive or attacker.is_egg or attacker.hp<=0 or not target.alive or target.is_egg: return false
	if not animals.has(attacker.uid) or not animals.has(target.uid): return false
	if not is_same(animals[attacker.uid],attacker) or not is_same(animals[target.uid],target): return false
	if context.has("session") and (lethal or duel_of(attacker.uid)!=context.session or duel_of(target.uid)!=context.session): return false
	if context.has("session"):
		var duel:Dictionary=duels[context.session]
		if duel.phase=="realtime":
			if not realtime_combat_enabled or not Realtime.hit_authorized(self,duel,attacker,target,context): return false
		else:
			if duel.phase!="fight" or not Combat.integral(context.get("turn")) or int(context.turn)!=int(duel.turn) or int(duel.get("last_action",-1))>=minute or int(duel.get("hit_turn",-1))>=int(duel.turn): return false
			if int(context.get("hp_before",-1))!=int(target.hp) or context.get("move","") not in Combat.moves(self,attacker): return false
			if (int(duel.turn)%2==0 and attacker.uid!=duel.first) or (int(duel.turn)%2==1 and attacker.uid==duel.first): return false
	var physical:bool=bool(duels.get(context.get("session",""),{}).get("physical_spacing",false))
	if not context.has("rt") and not Combat.legal_spacing(attacker,target,pos(target.cell)-pos(attacker.cell),physical): return false
	if context.has("rt") and (not context.has("session") or duels[context.session].phase!="realtime"): return false
	var old:int=target.hp
	if not individual.damage(target,amount): return false
	if context.has("session"): duels[context.session].hit_turn=int(context.turn)
	target.last_hit_minute=minute
	Injury.receive(self,target,old-int(target.hp),context)
	for p in [attacker,target]:
		Motor.cancel_walk(p)
		Social.cancel(self,p); Leisure.remove(self,p,"hit"); Courtship.cancel(self,p)
		var duel:=duel_of(p.uid)
		if duel!="" and duel!=context.get("session",""): Combat.finish(self,duel,"external_damage")
	var fatal:bool=lethal and target.hp==0
	if fatal: die(target)
	else:
		target.activity="hurt" if target.hp>0 else "knockdown"
		target.stress=minf(100,float(target.stress)+2.0+float(old-int(target.hp))*0.5)
		if target.hp==0: target.ko_recover_at=minute+30
		if target.hp==0:
			Motor.knockout_air(self,target)
			if target.has("space_airborne"): target.space_airborne=false; target.flight_level=0
	var serial:int=int(totals.get("hit_serial",0))+1; totals.hit_serial=serial
	var receipt:Dictionary={"attacker":attacker.uid,"amount":old-int(target.hp),"fatal":fatal,"serial":serial,"from":attacker.cell.duplicate(),"to":target.cell.duplicate(),"hp_before":old,"hp_after":target.hp,"move":context.get("move",""),"session":context.get("session",""),"turn":context.get("turn",-1),"wound":target.get("wound",0.0),"bleeding":target.get("bleeding",0.0),"physical_spacing":physical}
	if not context.has("session") and context.get("hostile",false)==true: receipt.hostile=true
	receipt.merge(Combat.size_receipt(attacker,target,physical))
	if context.has("rt"): receipt.rt=context.rt.duplicate(true)
	event("hit",target.uid,receipt)
	if receipt.get("hostile",false) and target.alive and target.hp>0:
		Defense.alert(self,target,attacker.uid,pos(attacker.cell),"hit")
		target.activity="hurt"
	elif target.hp==0: Defense.clear(self,target,"knockout")
	return true

func lay_egg(a:Dictionary,b:Dictionary)->bool:
	if not Profiles.same_family(a,b) or not Courtship.ready(self,a) or not Courtship.ready(self,b) or a.gender!="FEMALE" or b.gender!="MALE" or Courtship.related(a,b) or a.attached=="" or a.attached!=b.attached: return false
	# Only the accepted, arrived and completed rendezvous may lay an egg.
	# A full nursery alone is never permission to bypass courtship.
	if a.courtship.get("partner","")!=b.uid or b.courtship.get("partner","")!=a.uid or a.courtship.get("tree","")!=a.attached or b.courtship.get("tree","")!=a.attached: return false
	if int(a.courtship.get("minutes",0))!=20 or int(b.courtship.get("minutes",0))!=20 or not Courtship.Traits.willing(a,b,"courtship") or not Courtship.Traits.willing(b,a,"courtship"): return false
	var living:=0
	for p in animals.values():
		if p.alive: living+=1
	if living>=40: return false
	var tree:Dictionary=resources[a.attached]
	if Birds.nursery_occupied(self,tree): return false
	if tree.occupants.size()>=3 or a.uid not in tree.occupants or b.uid not in tree.occupants: return false
	if not Nests.usable(tree,Nests.required_for_pair(self,a,b)): return false
	var uid:=spawn(Profiles.offspring(a),pos(a.cell),"FEMALE" if rng.randi_range(0,1)==0 else "MALE",true,[a.uid,b.uid])
	if uid.is_empty(): return false
	if not attach(animals[uid],str(tree.id)): animals.erase(uid); return false
	tree.nest.egg=uid; tree.nest.last_work=minute
	Tribes.inherit(self,animals[uid])
	a.last_breed=minute; b.last_breed=minute; a.hunger+=15; b.hunger+=15; totals.births+=1; event("egg_laid",uid,{"parents":[a.uid,b.uid],"tree":tree.id}); return true

func breed() -> void:
	# Kept for old callers; the one real courtship scheduler owns reproduction.
	Courtship.tick(self)

func tick() -> void:
	if not initialized: return
	minute+=5
	space_segments.clear()
	# All regeneration is explicit source flow; each consumer debits the same stock.
	if minute%60==0:
		for r in resources.values():
			if r.kind not in ["tree","flower","water","seed"]: continue
			var grow:=mini(int(r.capacity)-int(r.stock),5 if r.kind=="tree" else 2 if r.kind in ["flower","seed"] else 8)
			r.stock=int(r.stock)+grow
			if r.kind=="tree": totals.leaf_growth+=grow
			elif r.kind=="flower": totals.nectar_growth+=grow
			elif r.kind=="seed": totals.seed_growth=int(totals.get("seed_growth",0))+grow
			elif r.kind=="water": totals.water_growth=int(totals.get("water_growth",0))+grow
		Habitat.hourly(self)
		Nests.hourly(self)
	var ids:=animals.keys(); ids.sort()
	if spatial_motion_enabled:
		# Urgent needs receive the first legitimate path reservation. Ties
		# remain stable by UID. Entertainment/courtship still run afterwards.
		ids.sort_custom(func(x,y):
			var a:Dictionary=animals[x]; var b:Dictionary=animals[y]
			var ax:float=maxf(float(a.hunger)/45.0,float(a.thirst)/60.0)
			var bx:float=maxf(float(b.hunger)/45.0,float(b.thirst)/60.0)
			return ax>bx if ax!=bx else x<y)
	for id in ids:
		var a:Dictionary=animals[id]
		if size_variation_enabled and not a.alive:
			if visible_body(a):
				if not continuous_space_enabled: SpatialMotion.settle_corpse(self,a)
			else:
				if a.attached!="": detach(a)
				a.erase("corpse_height")
			continue
		Injury.tick(self,a)
		Needs.before_action(a)
		Social.decay(a)
		Leisure.decay(a)
		tick_animal(a)
		if a.activity!="spin": a.spin_minutes=0
		if duel_of(id)=="" and not a.has("rt_air") and not a.has("rt_space") and not a.has("rt_walk") and minute>=int(a.get("ko_recover_at",0)):
			individual.rest_recovery(self,a)
			if a.hp>0 and a.has("caught_by"): a.erase("caught_by")
			# Real rest replenishes one spent PP per hour, not a battle reset.
			if a.alive and not a.is_egg and a.activity in ["rest","sleep"] and minute%60==0 and a.hunger<60 and a.thirst<60 and Vitals.percent(a)>=65:
				for m in a.moves:
					if int(m.pp)<individual.unit(a).max_pp(m.id,int(m.pp_ups)):
						m.pp=int(m.pp)+1; break
	Social.tick(self,false)
	Courtship.tick(self)
	Combat.tick(self)
	Tribes.tick(self)
	Leisure.tick(self)
	if EXPERIMENTAL_FLIGHT_SPACE: Flight.settle(self)
	for id in ids:
		var a:Dictionary=animals[id]
		Needs.normalize(a)
		for c in Leisure.CATEGORIES: a.activity_saturation[c]=snappedf(float(a.activity_saturation[c]),0.001)
	# Births now occur only after actual rendezvous and courtship, not an hourly scan.

func realtime_clock_steps()->int:
	return CONTINUOUS_CLOCK_STEPS if continuous_space_enabled else 48

func advance_realtime(seconds:float)->int:
	if not realtime_combat_enabled or not initialized or not is_finite(seconds) or seconds<=0.0: return 0
	rt_fraction+=seconds; var flags:=0
	# Carry excess time instead of silently losing physics steps on a slow frame.
	var count:=mini(240,floori((rt_fraction+0.00000001)*Motor.HZ))
	for i in range(count):
		rt_fraction=maxf(0.0,rt_fraction-Motor.DT)
		if Realtime.fixed_step(self): flags|=2
		if continuous_ground_enabled:
			var moving:=animals.keys(); moving.sort()
			for uid in moving:
				if continuous_space_enabled and not animals[uid].alive and animals[uid].has("corpse_height") and visible_body(animals[uid]): Motor.advance_corpse(self,animals[uid])
				elif continuous_space_enabled and animals[uid].has("rt_air") and duel_of(uid)=="": Motor.recover_air(self,animals[uid])
				elif animals[uid].has("rt_walk"): Motor.advance_walk(self,animals[uid])
				elif continuous_space_enabled and animals[uid].has("rt_space"): Motor.advance_space(self,animals[uid])
		rt_subtick+=1
		if rt_subtick>=realtime_clock_steps():
			rt_subtick=0; tick(); flags|=1
	return flags

func snapshot() -> Dictionary:
	var result:Dictionary={"schema":4,"minute":minute,"next_uid":next_uid,"resources":resources.duplicate(true),"animals":animals.duplicate(true),"water_cells":water_cells.duplicate(true),"events":events.duplicate(true),"totals":totals.duplicate(true),"rng_seed":str(rng.seed),"rng_state":str(rng.state),"activities":activities.duplicate(true),"next_activity":next_activity,"duels":duels.duplicate(true),"next_duel":next_duel,"tribes":tribes.duplicate(true),"next_tribe":next_tribe,"size_variation_enabled":size_variation_enabled}
	if realtime_combat_enabled:
		result.realtime_combat_enabled=true; result.rt_subtick=rt_subtick; result.rt_segments={}
		if continuous_ground_enabled: result.continuous_ground_enabled=true
		if continuous_space_enabled: result.continuous_space_enabled=true
		for uid in space_segments:
			var seg:Dictionary=space_segments[uid]
			if int(seg.minute)==minute:
				result.rt_segments[uid]={"minute":minute,"from":[seg.from.x,seg.from.y,seg.from.z],"to":[seg.to.x,seg.to.y,seg.to.z]}
	return result

func restore(s:Variant) -> bool:
	if not s is Dictionary or not Combat.integral(s.get("schema")) or int(s.schema) not in [1,2,3,4]: print("RESTORE_REJECT_LINE 963"); return false
	if not individual.load_family(): print("RESTORE_REJECT_LINE 964"); return false
	var size_mode:Variant=s.get("size_variation_enabled",false)
	if not size_mode is bool or (size_mode and not spatial_motion_enabled): print("RESTORE_REJECT_LINE 966"); return false
	var rt_mode:Variant=s.get("realtime_combat_enabled",false)
	if not rt_mode is bool or (rt_mode and (not size_mode or not realtime_combat_enabled or not Combat.integral(s.get("rt_subtick")) or s.rt_subtick<0)): print("RESTORE_REJECT_LINE 968"); return false
	var ground_mode:Variant=s.get("continuous_ground_enabled",false)
	if not ground_mode is bool or (ground_mode and (not rt_mode or not continuous_ground_enabled)): print("RESTORE_REJECT_LINE 970"); return false
	var space_mode:Variant=s.get("continuous_space_enabled",false)
	if not space_mode is bool or (space_mode and (not ground_mode or not continuous_space_enabled)): print("RESTORE_REJECT_LINE 972"); return false
	if rt_mode and s.rt_subtick>=(CONTINUOUS_CLOCK_STEPS if space_mode else 48): print("RESTORE_REJECT_LINE 973"); return false
	var restored_segments:Dictionary={}
	if rt_mode:
		if not s.get("rt_segments") is Dictionary or not Combat.integral(s.get("minute")): print("RESTORE_REJECT_LINE 976"); return false
		for uid in s.rt_segments:
			var seg:Variant=s.rt_segments[uid]
			if not s.get("animals",{}) is Dictionary or not s.animals.has(uid) or not seg is Dictionary or seg.get("minute")!=s.minute: print("RESTORE_REJECT_LINE 979"); return false
			for field in ["from","to"]:
				if not seg.get(field) is Array or seg[field].size()!=3: print("RESTORE_REJECT_LINE 981"); return false
				for n in seg[field]:
					if not (n is float or n is int) or not is_finite(float(n)) or n< -96.0 or n>maxf(WIDTH,HEIGHT)*32.0+96.0: print("RESTORE_REJECT_LINE 983"); return false
			var f:=Vector3(seg.from[0],seg.from[1],seg.from[2]); var t:=Vector3(seg.to[0],seg.to[1],seg.to[2])
			if f.distance_to(t)>256.0 or f.z<0.0 or t.z<0.0: print("RESTORE_REJECT_LINE 985"); return false
			restored_segments[uid]={"minute":int(s.minute),"from":f,"to":t}
	var legacy:bool=int(s.schema)==1
	var old_vitals:bool=int(s.schema)<4
	for k in ["resources","animals","water_cells","totals"]:
		if not s.get(k) is Dictionary: print("RESTORE_REJECT_LINE 990"); return false
	if not s.get("events") is Array or not s.get("rng_seed") is String or not s.get("rng_state") is String: print("RESTORE_REJECT_LINE 991"); return false
	if not s.rng_seed.is_valid_int() or not s.rng_state.is_valid_int() or int(s.get("minute",-1))<0 or int(s.get("next_uid",0))<1: print("RESTORE_REJECT_LINE 992"); return false
	var occupied:Dictionary={}
	for id in s.resources:
		var r:Dictionary=s.resources[id]
		if r.get("id")!=id or r.get("kind") not in ["tree","flower","water","grass","shrub","dust","leaf","seed"] or not r.get("cell") is Array or r.cell.size()!=2 or not inside(pos(r.cell)) or int(r.stock)<0 or int(r.stock)>int(r.capacity) or not r.get("occupants") is Array: print("RESTORE_REJECT_LINE 996"); return false
		if r.kind in ["grass","shrub","dust","leaf"] and (not s.resources.has(r.get("source")) or s.resources[r.source].kind!="tree" or r.capacity!=1 or not r.occupants.is_empty()): print("RESTORE_REJECT_LINE 997"); return false
		if r.occupants.size()>3: print("RESTORE_REJECT_LINE 998"); return false
		if not Nests.valid(r,s.animals,int(s.minute)): print("RESTORE_REJECT_LINE 999"); return false
		for uid in r.occupants:
			if occupied.has(uid) or not s.animals.has(uid) or s.animals[uid].get("attached")!=id: print("RESTORE_REJECT_LINE 1001"); return false
			occupied[uid]=id
	var migrated:Dictionary={}
	var max_uid:=0
	for id in s.animals:
		var a:Dictionary=s.animals[id]
		if not id is String or not id.begins_with("wild:caterpie:") or not id.get_slice(":",2).is_valid_int(): print("RESTORE_REJECT_LINE 1007"); return false
		var numeric_id:=int(id.get_slice(":",2))
		if numeric_id<1 or id!="wild:caterpie:%06d"%numeric_id: print("RESTORE_REJECT_LINE 1009"); return false
		max_uid=maxi(max_uid,numeric_id)
		if a.get("uid")!=id or a.get("species" if legacy else "species_id") not in SPECIES or not a.get("cell") is Array or a.cell.size()!=2 or not inside(pos(a.cell)): print("RESTORE_REJECT_LINE 1011"); return false
		if not str(a.get("attached","")).is_empty() and not occupied.has(id): print("RESTORE_REJECT_LINE 1012"); return false
		if not a.get("alive") is bool or not a.get("egg" if legacy else "is_egg") is bool: print("RESTORE_REJECT_LINE 1013"); return false
		for k in ["hunger","thirst","energy","reserve"]:
			if not Vitals.bounded(a.get(k),0,100): print("RESTORE_REJECT_LINE 1015"); return false
		if old_vitals and not Vitals.bounded(a.get("health"),0,100): print("RESTORE_REJECT_LINE 1016"); return false
		if not old_vitals and (a.has("health") or a.has("battle_stamina") or a.has("enjoyment")): print("RESTORE_REJECT_LINE 1017"); return false
		for k in ["entertainment","social"]:
			if a.has(k) and (not (a[k] is int or a[k] is float) or not is_finite(float(a[k])) or float(a[k])<0 or float(a[k])>100): print("RESTORE_REJECT_LINE 1019"); return false
		if a.has("friends"):
			if not legacy: print("RESTORE_REJECT_LINE 1021"); return false
			if not a.friends is Dictionary: print("RESTORE_REJECT_LINE 1022"); return false
			for friend in a.friends:
				if friend==id or not s.animals.has(friend) or not (a.friends[friend] is int or a.friends[friend] is float) or a.friends[friend]<0 or a.friends[friend]>100: print("RESTORE_REJECT_LINE 1024"); return false
		if a.has("play_partner"):
			if not a.play_partner is String: print("RESTORE_REJECT_LINE 1026"); return false
			if a.play_partner!="" and (a.play_partner==id or not s.animals.has(a.play_partner) or s.animals[a.play_partner].get("play_partner")!=id): print("RESTORE_REJECT_LINE 1027"); return false
		if a.has("play_minutes") and (not (a.play_minutes is int or a.play_minutes is float) or a.play_minutes!=floor(float(a.play_minutes)) or int(a.play_minutes) not in [0,5,10,15]): print("RESTORE_REJECT_LINE 1028"); return false
		var converted:=individual.migrate(a,legacy)
		if converted.is_empty(): print("RESTORE_REJECT_LINE 1030"); return false
		if old_vitals:
			if a.has("battle_stamina") and not rt_mode: print("RESTORE_REJECT_LINE 1032"); return false
			if not Realtime.Stamina.migrate(converted): print("RESTORE_REJECT_LINE 1033"); return false
		if not Vitals.valid(converted,int(s.minute)): print("RESTORE_REJECT_LINE 1034"); return false
		if converted.has("size_value") and not size_mode: print("RESTORE_REJECT_LINE 1035"); return false
		if legacy:
			converted.origin="ecology_lab"; converted.birth_cell=[]
			Needs.defaults(converted)
			Social.defaults(converted)
		else:
			for k in ["entertainment","social","play_partner","play_minutes","relationships","memories","origin","birth_cell"]:
				if not converted.has(k): print("RESTORE_REJECT_LINE 1042"); return false
		if not Birds.valid(self,converted,s.animals,s.resources,int(s.minute)): print("RESTORE_REJECT_LINE 1043"); return false
		if not Experience.valid(self,converted,int(s.minute)): print("RESTORE_REJECT_LINE 1044"); return false
		if not Needs.validate(converted): print("RESTORE_REJECT_LINE 1045"); return false
		if not Injury.valid(converted): print("RESTORE_REJECT_LINE 1046"); return false
		if not Defense.valid(self,converted,s.animals,s.resources,int(s.minute)): print("RESTORE_REJECT_LINE 1047"); return false
		if not SpatialMotion.valid(converted): print("RESTORE_REJECT_LINE 1048"); return false
		if converted.has("rt_position") and (not rt_mode or not Motor.valid_position(self,converted)): print("RESTORE_REJECT_LINE 1049"); return false
		if converted.has("rt_air") and (not space_mode or not Motor.valid_air(self,converted)): print("RESTORE_REJECT_LINE 1050"); return false
		if converted.has("rt_walk") and (not ground_mode or not Motor.valid_walk(self,converted)): print("RESTORE_REJECT_LINE 1051"); return false
		if converted.has("rt_space") and (not space_mode or not Motor.valid_space(self,converted,s.resources,s.water_cells)): print("RESTORE_REJECT_LINE 1052"); return false
		if not valid_journey(converted,s.resources): print("RESTORE_REJECT_LINE 1053"); return false
		if converted.species_id=="CATERPIE" and converted.has("corpse_height") and not space_mode: print("RESTORE_REJECT_LINE 1054"); return false
		if converted.has("skill_clock") and (not rt_mode or not Realtime.Stamina.valid(converted)): print("RESTORE_REJECT_LINE 1055"); return false
		if converted.has("space_destination"):
			var reservation:Dictionary=converted.space_destination
			if not s.resources.has(reservation.resource) or s.resources[reservation.resource].kind not in ["flower","water"] or not inside(pos(reservation.goal)): print("RESTORE_REJECT_LINE 1058"); return false
		for field in ["space_route_goal","space_rejected_goal"]:
			if converted.has(field):
				var point:Variant=converted[field]
				if not point is Array or point.size()!=2 or not inside(pos(point)): print("RESTORE_REJECT_LINE 1062"); return false
		if converted.has("branch_slot"):
			var slot:Variant=converted.branch_slot
			if converted.attached=="" or not (slot is int or slot is float) or slot!=floor(float(slot)) or int(slot) not in range(3): print("RESTORE_REJECT_LINE 1065"); return false
		if old_vitals:
			if int(s.schema)>=3:
				for k in ["leisure_id","boredom","interest","curiosity","discoveries","spin_minutes"]:
					if not converted.has(k): print("RESTORE_REJECT_LINE 1069"); return false
			if not Leisure.migrate_preferences(converted,int(s.minute)): print("RESTORE_REJECT_LINE 1070"); return false
			if int(s.schema)<3: converted.spin_minutes=0
		else:
			for k in ["leisure_id","activity_saturation","last_discovery_age","discoveries","spin_minutes"]:
				if not converted.has(k): print("RESTORE_REJECT_LINE 1074"); return false
		Leisure.Traits.defaults(converted)
		if not Leisure.valid_actor(converted): print("RESTORE_REJECT_LINE 1076"); return false
		Courtship.defaults(converted)
		if int(converted.spin_minutes) not in [0,5,10]: print("RESTORE_REJECT_LINE 1078"); return false
		if not Relations.validate(converted,s.animals,int(s.minute)): print("RESTORE_REJECT_LINE 1079"); return false
		if not converted.alive and converted.hp!=0: print("RESTORE_REJECT_LINE 1080"); return false
		for field in ["spar_retry","ko_recover_at","death_minute","corpse_until","battle_action_minute","last_hit_minute","last_injury_tick"]:
			if not converted.has(field): continue
			var n:Variant=converted[field]
			if not (n is int or n is float) or not is_finite(float(n)) or n!=floor(float(n)) or n<0: print("RESTORE_REJECT_LINE 1084"); return false
		if converted.has("death_minute") or converted.has("corpse_until"):
			if converted.alive or not converted.has("death_minute") or not converted.has("corpse_until") or converted.death_minute>s.minute or converted.corpse_until!=converted.death_minute+720: print("RESTORE_REJECT_LINE 1086"); return false
		if converted.get("battle_action_minute",0)>s.minute: print("RESTORE_REJECT_LINE 1087"); return false
		if converted.get("last_hit_minute",0)>s.minute: print("RESTORE_REJECT_LINE 1088"); return false
		if converted.get("last_injury_tick",0)>s.minute: print("RESTORE_REJECT_LINE 1089"); return false
		if converted.has("flight_level"):
			var height:Variant=converted.flight_level
			if not (height is int or height is float) or not is_finite(float(height)) or height!=floor(float(height)) or height<0 or height>=Flight.LEVELS: print("RESTORE_REJECT_LINE 1092"); return false
		if converted.is_egg and int(converted.egg_steps)!=individual.remaining_egg_steps(converted): print("RESTORE_REJECT_LINE 1093"); return false
		migrated[id]=converted
	if int(s.next_uid)<=max_uid or not Birds.valid_food_ledger(self,migrated,s.totals): print("RESTORE_REJECT_LINE 1095"); return false
	var refuges:Dictionary={}
	for a in migrated.values():
		var refuge:String=a.get("defense",{}).get("refuge","")
		if refuge=="": continue
		if refuges.has(refuge): print("RESTORE_REJECT_LINE 1100"); return false
		refuges[refuge]=a.uid
	for r in s.resources.values():
		var slots:Array=[]; var total_mass:=0.0
		for uid in r.occupants:
			if not migrated[uid].has("branch_slot"):
				if size_mode: print("RESTORE_REJECT_LINE 1106"); return false
				continue
			var slot:int=int(migrated[uid].branch_slot)
			if slot in slots: print("RESTORE_REJECT_LINE 1109"); return false
			slots.append(slot)
			if size_mode:
				var a:Dictionary=migrated[uid]
				var kg:=SpatialMotion.branch_weight(self,a) if a.species_id=="METAPOD" and not a.is_egg and a.alive else Profiles.Size.mass_kg(self,a)
				if kg>SpatialMotion.branch_capacity(r,slot): print("RESTORE_REJECT_LINE 1114"); return false
				total_mass+=kg
		if space_mode and r.kind=="tree":
			for a in migrated.values():
				var j:Dictionary=a.get("rt_space",{})
				if j.get("tree","")!=r.id: continue
				if int(j.slot) in slots or a.uid in r.occupants: print("RESTORE_REJECT_LINE 1120"); return false
				slots.append(int(j.slot))
				var kg:=SpatialMotion.branch_weight(self,a)
				if kg>SpatialMotion.branch_capacity(r,int(j.slot)): print("RESTORE_REJECT_LINE 1123"); return false
				total_mass+=kg
		if size_mode and r.kind=="tree" and total_mass>SpatialMotion.tree_capacity(r): print("RESTORE_REJECT_LINE 1125"); return false
	for a in migrated.values():
		if not Courtship.valid(self,a,migrated,s.resources,int(s.minute)): print("RESTORE_REJECT_LINE 1127"); return false
	var sessions:Dictionary={}; var activity_counter:=1
	if int(s.schema)>=3:
		if not s.get("activities") is Dictionary or not (s.get("next_activity") is int or s.get("next_activity") is float): print("RESTORE_REJECT_LINE 1130"); return false
		sessions=s.activities.duplicate(true); activity_counter=int(s.next_activity)
		if not Leisure.valid_sessions(self,sessions,migrated,s.resources,int(s.minute),activity_counter): print("RESTORE_REJECT_LINE 1132"); return false
	for a in migrated.values():
		if not Motor.exercise_job(a) or a.rt_space.returning: continue
		var job:Dictionary=a.rt_space; var session:Dictionary=sessions.get(job.session,{})
		if session.get("mode","")!=job.action or not session.get("members",{}).has(a.uid) or session.members[a.uid].role!="performer" or session.members[a.uid].has("exercise_done"): print("RESTORE_REJECT_LINE 1136"); return false
	for session in sessions.values():
		for uid in session.members:
			if not session.members[uid].has("exercise_done"): continue
			if not space_mode or Motor.exercise_job(migrated[uid]): print("RESTORE_REJECT_LINE 1140"); return false
			var receipt:=false
			for e in s.events:
				if e.kind=="exercise_completed" and e.uid==uid and e.data.get("session","")==session.id and e.data.get("mode","")==session.mode and int(e.minute)>=int(s.minute)-5: receipt=true
			if not receipt: print("RESTORE_REJECT_LINE 1144"); return false
	var carriers:Dictionary={}
	for r in s.resources.values():
		if r.kind!="leaf": continue
		if r.has("home_cell") and (not r.home_cell is Array or r.home_cell.size()!=2 or not inside(pos(r.home_cell))): print("RESTORE_REJECT_LINE 1148"); return false
		var carrier:Variant=r.get("carrier","")
		if not carrier is String: print("RESTORE_REJECT_LINE 1150"); return false
		if carrier=="" : continue
		if not migrated.has(carrier) or carriers.has(carrier) or int(r.stock)!=1: print("RESTORE_REJECT_LINE 1152"); return false
		var actor:Dictionary=migrated[carrier]
		var session:Dictionary=sessions.get(actor.leisure_id,{})
		if not actor.alive or actor.cell!=r.cell or session.get("task",{}).get("token","")!=r.id: print("RESTORE_REJECT_LINE 1155"); return false
		carriers[carrier]=true
	var restored_duels:Variant=s.get("duels",{})
	var duel_counter:Variant=s.get("next_duel",1)
	if not restored_duels is Dictionary or not (duel_counter is int or duel_counter is float) or duel_counter!=floor(float(duel_counter)) or not Combat.valid(self,restored_duels,migrated,int(s.minute),int(duel_counter)): print("RESTORE_REJECT_LINE 1159"); return false
	for d in restored_duels.values():
		if d.phase=="realtime" and not rt_mode: print("RESTORE_REJECT_LINE 1161"); return false
	if not rt_mode:
		for e in s.events:
			if e is Dictionary and e.get("data",{}) is Dictionary and (e.data.has("rt") or e.get("kind")=="rt_move_released"): print("RESTORE_REJECT_LINE 1164"); return false
	if not Combat.valid_receipts(self,s.events,migrated,s.totals,int(s.minute)): print("RESTORE_REJECT_LINE 1165"); return false
	var restored_tribes:Variant=s.get("tribes",{}); var tribe_counter:Variant=s.get("next_tribe",1)
	if not Tribes.valid(restored_tribes,migrated,int(s.minute),tribe_counter): print("RESTORE_REJECT_LINE 1167"); return false
	for g in restored_tribes.values():
		var mission:Dictionary=g.get("mission",{})
		if not mission.is_empty() and not s.resources.has(mission.resource): print("RESTORE_REJECT_LINE 1170"); return false
		var challenge:Dictionary=g.get("challenge",{})
		if not challenge.is_empty():
			if not restored_duels.has(challenge.session): print("RESTORE_REJECT_LINE 1173"); return false
			var pair:Array=restored_duels[challenge.session].ids
			if pair.size()!=2 or challenge.challenger not in pair or challenge.incumbent not in pair: print("RESTORE_REJECT_LINE 1175"); return false
	size_variation_enabled=size_mode
	realtime_combat_enabled=rt_mode; rt_subtick=int(s.get("rt_subtick",0)); rt_fraction=0.0
	continuous_ground_enabled=ground_mode
	continuous_space_enabled=space_mode
	tribes=restored_tribes.duplicate(true); next_tribe=int(tribe_counter)
	for g in tribes.values():
		for key in ["created","nominated_at","leader_since","last_invite"]: g[key]=int(g[key])
		for key in ["last_mission","last_challenge","retired_until","split_since"]:
			if g.has(key): g[key]=int(g[key])
		if g.has("territory"): g.territory=xy(pos(g.territory))
		var mission:Dictionary=g.get("mission",{})
		if not mission.is_empty():
			mission.center=xy(pos(mission.center)); mission.started=int(mission.started); mission.watch=int(mission.watch)
			for uid in mission.slots: mission.slots[uid]=xy(pos(mission.slots[uid]))
		for uid in g.members: g.members[uid]=int(g.members[uid])
	duels=restored_duels.duplicate(true); next_duel=int(duel_counter)
	activities=sessions; next_activity=activity_counter
	minute=int(s.minute); next_uid=int(s.next_uid); resources=s.resources.duplicate(true); animals=migrated; water_cells=s.water_cells.duplicate(true); events=s.events.duplicate(true); totals=s.totals.duplicate(true); rng.seed=int(s.rng_seed); rng.state=int(s.rng_state); initialized=true
	space_segments=restored_segments
	for a in animals.values(): Social.defaults(a)
	for k in ["play_minutes","play_sessions"]:
		if not totals.has(k): totals[k]=0
	for k in ["solo_minutes","watch_minutes"]:
		if not totals.has(k): totals[k]=0
	if not totals.has("leisure_modes"): totals.leisure_modes={}
	for k in ["leaf_litter_growth","leaf_litter_decay"]:
		if not totals.has(k): totals[k]=0
	_rebuild_geometry()
	Habitat.install(self)
	Habitat.install_bird_cover(self)
	Nests.migrate(self)
	_rebuild_geometry()
	return true
