extends RefCounted
static func search(w,origin:Vector2i,max_steps:int,blocked:Dictionary,wet:bool,actor:Dictionary)->Dictionary:
	var H=w.Entities.Heightfield
	var base:PackedByteArray=H.base_grid(w) if H.enabled(w) else PackedByteArray()
	var edits:Dictionary=w.totals.get("surface_height_edits",{})
	var prior:Dictionary={origin:origin} if wet else {}
	var depth:Dictionary={origin:0}
	var rejected:Dictionary={}
	var frontier:Array[Vector2i]=[origin]
	var cursor:=0
	var actor_water:bool=wet and not actor.is_empty()
	while cursor<frontier.size():
		var p:Vector2i=frontier[cursor]; cursor+=1
		var n:int=int(depth[p])+1
		if n>max_steps:continue
		var height:int=H.read_height(w,p,base,edits) if not base.is_empty() else 0
		for d in w.DIRS:
			var q:Vector2i=p+d
			if depth.has(q) or rejected.has(q):continue
			if (not blocked.is_empty() and blocked.has(w.key(q))) or (not wet and (q==w.player_obstacle or not w.walkable(q))) or (wet and (not w.Entities.liquid_at(w,q) or (actor_water and (q==w.player_obstacle or not w.Entities.Basins.supports(w,actor,q))))):
				rejected[q]=true;continue
			if not base.is_empty() and absi(height-H.read_height(w,q,base,edits))>H.MAX_WALK_RISE:continue
			depth[q]=n
			if wet:prior[q]=p
			frontier.append(q)
	return prior if wet else depth

