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
			dist[n] = d + 1
			frontier.push_back(n)
	return dist

## Same donor BFS, with a medium predicate and predecessor map. The queue
## cursor avoids pop_front shifts. No path or resource ownership is created.
static func water_routes(w,origin:Vector2i,blocked:Dictionary={},max_steps:int=64)->Dictionary:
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
