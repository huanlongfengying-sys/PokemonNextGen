extends RefCounted
## Adapted from MeshLabDev/Grid-Tactics-Foundation tactics_grid.gd get_reachable_cells (MIT, 2c5c8f667eae3ff00db6dbfb0575cf0b597256c7).
## Query-only BFS, uses actual world blockers and existing motor. No new map owner.
static func distances(w, origin: Vector2i, max_steps: int, blocked: Dictionary) -> Dictionary:
	return search(w,origin,max_steps,blocked,false,{})

## Same donor BFS, with a medium predicate and predecessor map. The queue
## cursor avoids pop_front shifts. No path or resource ownership is created.
static func water_routes(w,origin:Vector2i,blocked:Dictionary={},max_steps:int=64,actor:Dictionary={})->Dictionary:
	if not w.Entities.liquid_at(w,origin):return {}
	return search(w,origin,max_steps,blocked,true,actor)

# One synchronous query, one height reference. Rejected cells are memoized
# only for this query; a steep edge never rejects an otherwise reachable cell.
static func search(w,origin:Vector2i,max_steps:int,blocked:Dictionary,wet:bool,actor:Dictionary,goals:Variant=null,edge:Callable=Callable(),first_only:bool=false)->Dictionary:
	var H=w.Entities.Heightfield
	var base:PackedByteArray=H.base_grid(w) if H.enabled(w) else PackedByteArray()
	var edits:Dictionary=w.totals.get("surface_height_edits",{})
	var width:int=w.map_width
	var unedited:=edits.is_empty() and not base.is_empty()
	var swept:=edge.is_valid()
	var predecessors:=wet or swept
	var prior:Dictionary={origin:origin} if predecessors else {}
	var depth:Dictionary={origin:0}
	var rejected:Dictionary={}
	var frontier:Array[Vector2i]=[origin]
	var cursor:=0
	var actor_water:bool=wet and not actor.is_empty()
	var targeted:bool=goals!=null
	var remaining:Dictionary={}
	var goal_lo:=Vector2i(2147483647,2147483647);var goal_hi:=-goal_lo
	if targeted:
		for q:Vector2i in goals:
			if q==origin or not w.inside(q) or w.distance(origin,q)>max_steps or blocked_cell(w,q,blocked,wet,actor,actor_water):continue
			remaining[q]=true;goal_lo=goal_lo.min(q);goal_hi=goal_hi.max(q)
		if remaining.is_empty():return prior if predecessors else depth
	while cursor<frontier.size():
		var p:Vector2i=frontier[cursor]; cursor+=1
		var n:int=int(depth[p])+1
		if n>max_steps:continue
		var height:int=base[p.y*width+p.x] if unedited and w.inside(p) else H.read_height(w,p,base,edits) if not base.is_empty() else 0
		for d in w.DIRS:
			var q:Vector2i=p+d
			if depth.has(q) or rejected.has(q):continue
			# Even an obstacle-free continuation cannot reach any target
			# within the original search radius from this cell. All viable
			# shortest paths (including tie-break predecessors) survive.
			if targeted and n+maxi(0,maxi(goal_lo.x-q.x,q.x-goal_hi.x))+maxi(0,maxi(goal_lo.y-q.y,q.y-goal_hi.y))>max_steps:continue
			if blocked_cell(w,q,blocked,wet,actor,actor_water):
				rejected[q]=true;continue
			if not base.is_empty():
				var level:int=base[q.y*width+q.x] if unedited else H.read_height(w,q,base,edits)
				if absi(height-level)>H.MAX_WALK_RISE:continue
			# A failed swept edge does not reject the destination from other
			# directions. Keep the original BFS and its bounded frontier.
			if swept and not edge.call(p,q):continue
			depth[q]=n
			if predecessors:prior[q]=p
			frontier.append(q)
			if targeted and remaining.erase(q) and (first_only or remaining.is_empty()):return prior if predecessors else depth
	return prior if predecessors else depth

## A bounded movement query for any physical goal set. The caller supplies
## the existing edge admission and receives the first reachable route.
static func physical_path(w,origin:Vector2i,goals:Array,max_steps:int,blocked:Dictionary,edge:Callable)->Array:
	if not edge.is_valid() or goals.is_empty():return []
	var prior:=search(w,origin,max_steps,blocked,false,{},goals,edge,true)
	for q in goals:
		if q!=origin and prior.has(q):return path_from(prior,origin,q)
	return []

static func blocked_cell(w,q:Vector2i,blocked:Dictionary,wet:bool,actor:Dictionary,actor_water:bool)->bool:
	return (not blocked.is_empty() and blocked.has(w.key(q))) or (not wet and (q==w.player_obstacle or not w.walkable(q))) or (wet and (not w.Entities.liquid_at(w,q) or (actor_water and (q==w.player_obstacle or not w.Entities.Basins.supports(w,actor,q)))))

# A committed path and a finite set of border targets do not require an
# entire reachable map. All shortest-path predecessor layers are complete
# when the last target is discovered, preserving land tie-breaking.
static func routes_to(w,origin:Vector2i,goals:Array,max_steps:int,wet:bool,actor:Dictionary={},query:Variant=null)->Dictionary:
	if wet and not w.Entities.liquid_at(w,origin):return {}
	var H=w.Entities.Heightfield
	var base:PackedByteArray=H.base_grid(w) if H.enabled(w) else PackedByteArray()
	var edits:Dictionary=w.totals.get("surface_height_edits",{})
	var actor_water:bool=wet and not actor.is_empty()
	var direct:Dictionary={origin:origin if wet else 0}
	for goal:Vector2i in goals:
		if goal==origin or not w.inside(goal) or w.distance(origin,goal)>max_steps or blocked_cell(w,goal,{},wet,actor,actor_water):continue
		# Prove the lexicographically first Manhattan path. Ground path
		# extraction selects LEFT, RIGHT, UP, DOWN from the destination;
		# aquatic BFS selects the world's direction order from the origin.
		var p:=origin if wet else goal;var end:=goal if wet else origin
		var order:Array=w.DIRS if wet else [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
		var path:Array=[p]
		while p!=end:
			var next:=p
			if not wet:
				next.x+=signi(end.x-p.x)
				if next==p:next.y+=signi(end.y-p.y)
			else:
				for d:Vector2i in order:
					if (end-p).x*d.x+(end-p).y*d.y>0:next=p+d;break
			if next==p:break
			var enter:=next if wet else p
			if blocked_cell(w,enter,{},wet,actor,actor_water) or (not base.is_empty() and absi(H.read_height(w,p,base,edits)-H.read_height(w,next,base,edits))>H.MAX_WALK_RISE):break
			path.append(next);p=next
		if p!=end:
			if query is Dictionary and not wet:
				# One immutable synchronous decision. Reuse the full land
				# predecessor depths after a failed Manhattan proof.
				var key:=[origin,max_steps]
				if not query.has(key):query[key]=distances(w,origin,max_steps,{})
				return query[key]
			return search(w,origin,max_steps,{},wet,actor,goals)
		if not wet:path.reverse()
		for i in range(1,path.size()):direct[path[i]]=path[i-1] if wet else i
	return direct


static func path_from(prior:Dictionary,origin:Vector2i,goal:Vector2i)->Array:
	var path:Array=[]
	if not prior.has(goal): return path
	var p:=goal
	while p!=origin:
		path.append(p); p=prior[p]
	path.reverse()
	return path

## Fast candidate for open, connected surfaces. Every step still checks
## the same medium, height and body admission predicates; caller retains
## swept collision. Use the ordinary BFS when both shortest orders fail.
static func water_path(w,origin:Vector2i,goal:Vector2i,actor:Dictionary,max_steps:int)->Array:
	if origin==goal or w.distance(origin,goal)>max_steps or not w.Entities.liquid_at(w,origin):return []
	for vertical_first in [false,true]:
		var p:=origin;var path:Array=[]
		while p!=goal:
			var delta:=goal-p
			var d:=Vector2i(0,signi(delta.y)) if delta.y!=0 and (vertical_first or delta.x==0) else Vector2i(signi(delta.x),0)
			var q:=p+d
			if not w.Entities.liquid_at(w,q) or not w.Entities.Heightfield.edge_allowed(w,p,q):break
			if not actor.is_empty() and (not w.Entities.Basins.supports(w,actor,q) or q==w.player_obstacle):break
			path.append(q);p=q
		if p==goal:return path
	return path_from(water_routes(w,origin,{},max_steps,actor),origin,goal)

## Query-only AStar over the existing support/height columns. Dry routes
## continue to use the shared native ground grid; only amphibious fallback
## constructs this transient mask on an actual movement request.
static func populate_surface_grid(w,a:Dictionary,grid:AStarGrid2D,origin:Vector2i,blocked:Dictionary,area:Rect2i)->void:
	# The ordinary live map starts with open cells. Only indexed solid
	# resources, water, and explicit blockers can change that default.
	# Derive the exact same mask without scanning every empty soil cell or
	# rebuilding the actor profile for each cell. Other model types use
	# the exhaustive predicate, including fully aquatic actors.
	if w.has_method("advance_realtime") and w.expanded_formal_kanto and w.get_meta("exact_sparse_surface_route",true) and not w.Profiles.aquatic_resident(a) and w.Profiles.capability(a,"surface_swim") and Rect2i(0,0,w.map_width,w.map_height).encloses(area):
		# Ordinary water is the default amphibious surface. Only the sparse
		# structures and active freeze records can change its weight or mask.
		# Keep the original owner predicates for those exceptional cells.
		var sparse_water:bool=w.get_meta("exact_surface_water_exceptions",true)
		var supported:Dictionary={};var frozen:Dictionary={}
		if sparse_water:
			for id in w.resource_kind_index.get("structure",[]):
				var r:Dictionary=w.resources.get(id,{})
				if r.is_empty():continue
				var p:Vector2i=w.pos(r.cell)
				if area.has_point(p) and w.water_cells.has(w.key(p)) and w.Entities.Buildings.water_support(w,p,w.resources):supported[p]=true
			for id in w.resource_kind_index.get("water",[]):
				var r:Dictionary=w.resources.get(id,{})
				var ice:Dictionary=r.get("environment",{}).get("frozen",{})
				for k in ice:
					if int(ice[k])<=w.minute or not w.water_cells.has(k):continue
					var p:Vector2i=w.pos(w.water_cells[k])
					if area.has_point(p) and w.Entities.frozen_at(w,p):frozen[p]=true
		for p:Vector2i in w.cell_index:
			if p!=origin and area.has_point(p) and not w.water_cells.has(w.key(p)) and w.Entities.solid(w.resources[w.cell_index[p]]):grid.set_point_solid(p)
		for k in w.water_cells:
			var p:Vector2i=w.pos(w.water_cells[k])
			if p==origin or not area.has_point(p):continue
			if supported.has(p) if sparse_water else w.Entities.Buildings.water_support(w,p,w.resources):continue
			if frozen.has(p) if sparse_water else w.Entities.frozen_at(w,p):grid.set_point_solid(p)
			else:grid.set_point_weight_scale(p,3.0)
		for k in blocked:
			var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
			if p!=origin and area.has_point(p) and w.key(p)==k:
				# Exhaustive path never weights a blocked cell.
				grid.set_point_weight_scale(p,1.0);grid.set_point_solid(p)
		return
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var p:=Vector2i(x,y)
			if p==origin:continue
			if blocked.has(w.key(p)) or not w.Entities.surface_passable(w,a,p):grid.set_point_solid(p)
			elif w.Entities.surface_swimming(w,a,p):grid.set_point_weight_scale(p,3.0)

static func surface_route(w,a:Dictionary,origin:Vector2i,goal:Vector2i,blocked:Dictionary,area:Rect2i,query:Dictionary={})->Array[Vector2i]:
	if origin==goal or not area.has_point(origin) or not area.has_point(goal) or not w.Entities.surface_passable(w,a,goal):return []
	if w.has_method("surface_route_graph") and w.expanded_formal_kanto and not w.Profiles.aquatic_resident(a) and w.Profiles.capability(a,"surface_swim") and area==Rect2i(0,0,w.map_width,w.map_height):
		return shared_surface_route(w,a,origin,goal,blocked,query)
	var grid:AStarGrid2D
	# Non-native and constrained-area callers retain the bounded query.
	# The shared context belongs to a synchronous decision. Reject stale
	# geometry even if an unsuccessful work attempt altered the terrain.
	var revision:=[w.get_instance_id(),w.native_ground_static_epoch,w.minute,a.get("uid","")]
	if query.get("surface_revision",[]) == revision and query.get("surface_origin") == origin and query.get("surface_area") == area and query.get("surface_blocked",{}) == blocked and query.has("surface_grid"):
		grid=query.surface_grid
	else:
		grid=w.Entities.Heightfield.GroundGrid.new()
		grid.region=area;grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;grid.update()
		grid.stride=w.map_width;grid.heights=w.Entities.Heightfield.grid(w)
		populate_surface_grid(w,a,grid,origin,blocked,area)
		query.surface_revision=revision;query.surface_origin=origin;query.surface_area=area;query.surface_blocked=blocked.duplicate();query.surface_grid=grid
		query.surface_paths={}
	var reuse:bool=w.get_meta("human_food_mask_scope",false) and w.get_meta("exact_query_ground_route",true)
	if reuse and query.get("surface_paths",{}).has(goal):
		var prior:Array[Vector2i]=[];prior.assign(query.surface_paths[goal]);return prior
	if grid.is_point_solid(goal):return []
	var route:Array[Vector2i]=grid.get_id_path(origin,goal)
	if not w.Entities.Heightfield.path_allowed(w,route):route.clear()
	if not route.is_empty():route.pop_front()
	if reuse and query.surface_paths.size()<128:query.surface_paths[goal]=route.duplicate()
	return route

# The region graph is not a per-actor graph. The temporary changes are
# restored before returning, including weighted water and the origin.
static func shared_surface_route(w,a:Dictionary,origin:Vector2i,goal:Vector2i,blocked:Dictionary,query:Dictionary)->Array[Vector2i]:
	var grid:AStarGrid2D=w.surface_route_graph(a)
	var revision:=[w.get_instance_id(),w.surface_path_revision,origin]
	if query.get("shared_surface_revision",[])!=revision or query.get("shared_surface_blocked",{})!=blocked:
		query.shared_surface_revision=revision;query.shared_surface_blocked=blocked.duplicate();query.shared_surface_paths={}
	if query.shared_surface_paths.has(goal):
		var remembered:Array[Vector2i]=[];remembered.assign(query.shared_surface_paths[goal]);return remembered
	var overlay:Dictionary={origin:[grid.is_point_solid(origin),grid.get_point_weight_scale(origin)]}
	grid.set_point_solid(origin,false);grid.set_point_weight_scale(origin,1.0)
	for k in blocked:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if p==origin or not grid.region.has_point(p) or w.key(p)!=k:continue
		overlay[p]=[grid.is_point_solid(p),grid.get_point_weight_scale(p)]
		grid.set_point_solid(p);grid.set_point_weight_scale(p,1.0)
	var route:Array[Vector2i]=[]
	if not grid.is_point_solid(goal):route=grid.get_id_path(origin,goal)
	for p in overlay:
		grid.set_point_solid(p,overlay[p][0]);grid.set_point_weight_scale(p,overlay[p][1])
	if not w.Entities.Heightfield.path_allowed(w,route):route.clear()
	if not route.is_empty():route.pop_front()
	if query.shared_surface_paths.size()<128:query.shared_surface_paths[goal]=route.duplicate()
	return route

## One distance reader for a land depth map or water predecessor map.
static func distance_at(routes:Dictionary,origin:Vector2i,goal:Vector2i)->float:
	if not routes.has(goal):return INF
	var row:Variant=routes[goal]
	return float(row) if row is int or row is float else float(path_from(routes,origin,goal).size())

## Shared route admission for an actual native body. Fast grid route first,
## repair only a rejected first edge with the existing spatial mask/BFS.
# One query owner for every branch of a resident supply decision. It
# owns observations, not resources or movement. Live stock is still
# checked at each debit. A new position/physical receipt replaces it.
static func supply_scope(w,a:Dictionary,query:Dictionary)->void:
	if not query.get("resident_supply",false):return
	var revision:=[w.get_instance_id(),w.native_ground_static_epoch,w.presentation_topology_revision,w.minute,a.uid,w.pos(a.cell),a.get("rt_position",[]),w.player_obstacle,a.get("space_ground_reject",[]),a.get("space_ground_retry",0),w.space_segments.size()]
	if query.get("supply_revision",[])==revision:return
	query.clear();query.resident_supply=true;query.supply_revision=revision
	query.uid=a.uid;query.minute=w.minute;query.start=w.pos(a.cell)
	query.raw_blocked=w.ground_blockers(a.uid)
	query.ground_routes=[]

static func supply_mask(w,a:Dictionary,query:Dictionary)->Dictionary:
	supply_scope(w,a,query)
	if not query.has("blocked"):
		query.admission=w.SpatialMotion.admission_view(w,a,true)
		query.blocked=query.raw_blocked.duplicate()
		query.blocked.merge(w.SpatialMotion.ground_mask(w,a,true,Rect2i(),query),true)
	return query.blocked

# A failed AStar query is not enough to reject another destination.
# Once the same actual blocker set has failed twice, exhaust its local
# connected component. Only a complete proof may reject an unseen goal;
# abandon expensive/large searches, preserving native route selection.
static func exhausted_component(w,origin:Vector2i,blocked:Dictionary)->Dictionary:
	var grid:AStarGrid2D=w.ground_path
	if not w.Entities.Heightfield.enabled(w) or grid.is_dirty() or grid.region!=Rect2i(0,0,w.map_width,w.map_height) or not grid.region.has_point(origin):return {}
	var width:int=w.map_width;var size:int=width*w.map_height
	var height:PackedByteArray=w.Entities.Heightfield.grid(w)
	if height.size()!=size:return {}
	var mask:=PackedByteArray();mask.resize(size)
	for k in blocked:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if p!=origin and grid.region.has_point(p) and w.key(p)==k:mask[p.y*width+p.x]=1
	if grid.region.has_point(w.player_obstacle) and w.player_obstacle!=origin and w.walkable(w.player_obstacle):mask[w.player_obstacle.y*width+w.player_obstacle.x]=1
	var seen:=PackedByteArray();seen.resize(size)
	var start:=origin.y*width+origin.x;seen[start]=1
	var frontier:=PackedInt32Array([start]);var cursor:=0
	while cursor<frontier.size():
		if frontier.size()>2048:return {}
		var at:int=frontier[cursor];cursor+=1
		var x:int=at%width
		for next in [at-1 if x>0 else -1,at+1 if x+1<width else -1,at-width,at+width]:
			if next<0 or next>=size or seen[next]!=0 or mask[next]!=0 or absi(int(height[at])-int(height[next]))>w.Entities.Heightfield.MAX_WALK_RISE:continue
			if grid.is_point_solid(Vector2i(next%width,int(next/width))):continue
			seen[next]=1;frontier.append(next)
	return {"reachable":seen,"count":frontier.size()}

static func query_ground_route(w,a:Dictionary,here:Vector2i,goal:Vector2i,blocked:Dictionary,query:Dictionary)->Array[Vector2i]:
	# Raw grid results are observations of one actual blocker set. The
	# motor retains its swept-edge and real payment admission.
	if not query.get("resident_supply",false) and (blocked.size()>64 or not w.get_meta("human_food_mask_scope",false) or not w.get_meta("exact_query_ground_route",true)):return w.route(here,goal,false,blocked)
	var revision:=[w.get_instance_id(),w.native_ground_static_epoch,w.minute,a.uid,here,w.player_obstacle,w.native_path_local_enabled,w.get_meta("sparse_local_route_mask",false)]
	var groups:Array=query.get("ground_routes",[])
	var row:Dictionary={}
	for candidate in groups:
		if candidate.revision==revision and candidate.blocked==blocked:
			row=candidate;break
	if row.is_empty():
		row={"revision":revision,"blocked":blocked.duplicate(),"paths":{}}
		groups.append(row)
		if groups.size()>4:groups.pop_front()
		query.ground_routes=groups
	if row.paths.has(goal):
		var prior:Array[Vector2i]=[];prior.assign(row.paths[goal]);return prior
	if row.has("exhausted") and not row.exhausted.is_empty() and w.inside(goal) and row.exhausted.reachable[goal.y*w.map_width+goal.x]==0:
		w.set_meta("resident_unreachable_proofs",int(w.get_meta("resident_unreachable_proofs",0))+1)
		return []
	var result:Array[Vector2i]=w.route(here,goal,false,blocked)
	if query.get("resident_supply",false) and result.is_empty() and not row.has("exhausted"):
		row.failures=int(row.get("failures",0))+1
		if row.failures>=2:row.exhausted=exhausted_component(w,here,blocked)
	if row.paths.size()<128:row.paths[goal]=result.duplicate()
	return result

static func actor_route(w,a:Dictionary,goal:Vector2i,blocked:Dictionary,area:Rect2i=Rect2i(),query:Dictionary={})->Array[Vector2i]:
	var here:Vector2i=w.pos(a.cell)
	if here==goal:return []
	if not area.has_area():area=Rect2i(0,0,w.map_width,w.map_height)
	if not area.has_point(goal):return []
	var route:Array[Vector2i]=query_ground_route(w,a,here,goal,blocked,query)
	if route.is_empty() and w.Profiles.capability(a,"surface_swim"):
		route=surface_route(w,a,here,goal,blocked,area,query)
	if route.is_empty():return []
	var origin:Vector2=w.Motor.point(a)
	var edge:=func(f:Vector2i,t:Vector2i):
		return area.has_point(t) and w.Entities.surface_passable(w,a,t) and w.Entities.Heightfield.edge_allowed(w,f,t) and w.Motor.clear(w,a,origin if f==here else Vector2(f*32),Vector2(t*32))
	if edge.call(here,route[0]):return route
	var mask:Dictionary=blocked.duplicate()
	if query.get("resident_supply",false) and area==Rect2i(0,0,w.map_width,w.map_height):
		mask.merge(supply_mask(w,a,query),true)
	else:mask.merge(w.SpatialMotion.ground_mask(w,a,true,area),true)
	mask.erase(w.key(here))
	var repaired:Array[Vector2i]=query_ground_route(w,a,here,goal,mask,query)
	if not repaired.is_empty() and edge.call(here,repaired[0]):return repaired
	# Rejoin the original route beyond the obstacle, not just the same
	# rejected immediate tile. All repair edges are physically admitted.
	var targets:Array=[]
	for i in range(mini(12,route.size())-1,-1,-1):
		if i>=2 or route.size()<=2:targets.append(route[i])
	var patch:Array=physical_path(w,here,targets,16,blocked,edge)
	if patch.is_empty():return []
	var index:int=route.find(patch.back())
	if index<0:return []
	var result:Array[Vector2i]=[]
	result.assign(patch)
	result.append_array(route.slice(index+1))
	return result
