extends RefCounted
## Adapted from MeshLabDev/Grid-Tactics-Foundation tactics_grid.gd get_reachable_cells (MIT, 2c5c8f667eae3ff00db6dbfb0575cf0b597256c7).
## Query-only BFS, uses actual world blockers and existing motor. No new map owner.
static func distances(w, origin: Vector2i, max_steps: int, blocked: Dictionary) -> Dictionary:
	var dist: Dictionary = {origin: 0}
	var frontier: Array[Vector2i] = [origin]
	var cursor:=0
	while cursor<frontier.size():
		var cell:Vector2i=frontier[cursor]; cursor+=1
		var d: int = dist[cell]
		if d >= max_steps:
			continue
		for offset:Vector2i in w.DIRS:
			var n:=cell+offset
			if dist.has(n):
				continue
			if not w.walkable(n) or n == w.player_obstacle or blocked.has(w.key(n)):
				continue
			if not w.Entities.Heightfield.edge_allowed(w,cell,n):continue
			dist[n] = d + 1
			frontier.push_back(n)
	return dist

## Same donor BFS, with a medium predicate and predecessor map. The queue
## cursor avoids pop_front shifts. No path or resource ownership is created.
static func water_routes(w,origin:Vector2i,blocked:Dictionary={},max_steps:int=64,actor:Dictionary={})->Dictionary:
	var prior:Dictionary={}
	if not w.Entities.liquid_at(w,origin): return prior
	prior[origin]=origin
	var depth:Dictionary={origin:0}
	var frontier:Array[Vector2i]=[origin]
	var cursor:=0
	while cursor<frontier.size():
		var p:Vector2i=frontier[cursor]; cursor+=1
		if int(depth[p])>=max_steps: continue
		for d in w.DIRS:
			var q:Vector2i=p+d
			if prior.has(q) or blocked.has(w.key(q)) or not w.Entities.liquid_at(w,q): continue
			if not w.Entities.Heightfield.edge_allowed(w,p,q):continue
			if not actor.is_empty() and (q==w.player_obstacle or not w.Entities.Basins.supports(w,actor,q)):continue
			prior[q]=p; depth[q]=int(depth[p])+1; frontier.append(q)
	return prior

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
static func surface_route(w,a:Dictionary,origin:Vector2i,goal:Vector2i,blocked:Dictionary,area:Rect2i)->Array[Vector2i]:
	if origin==goal or not area.has_point(origin) or not area.has_point(goal) or not w.Entities.surface_passable(w,a,goal):return []
	var grid:AStarGrid2D=w.Entities.Heightfield.GroundGrid.new()
	grid.region=area;grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;grid.update()
	grid.stride=w.map_width;grid.heights=w.Entities.Heightfield.grid(w)
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var p:=Vector2i(x,y)
			if p==origin:continue
			if blocked.has(w.key(p)) or not w.Entities.surface_passable(w,a,p):grid.set_point_solid(p)
			elif w.Entities.surface_swimming(w,a,p):grid.set_point_weight_scale(p,3.0)
	if grid.is_point_solid(goal):return []
	var route:Array[Vector2i]=grid.get_id_path(origin,goal)
	if not w.Entities.Heightfield.path_allowed(w,route):return []
	if not route.is_empty():route.pop_front()
	return route

## One distance reader for a land depth map or water predecessor map.
static func distance_at(routes:Dictionary,origin:Vector2i,goal:Vector2i)->float:
	if not routes.has(goal):return INF
	var row:Variant=routes[goal]
	return float(row) if row is int or row is float else float(path_from(routes,origin,goal).size())
