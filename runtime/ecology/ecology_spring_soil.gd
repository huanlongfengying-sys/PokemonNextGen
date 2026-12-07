extends RefCounted
## Adapted from Marc Gilleron, fluid2d_demo water.gd tick(), MIT,
## c3deb1de7855d4a12ff4c3165a7b543d2073580a. See third_party/FLUID2D_LICENSE.txt.
## Deferred paired actions and lowest-neighbour selection, adapted to
## top-down capillary soil moisture (not a second liquid grid).
const DIRS=[Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
const RADIUS:=3
const RESERVE:=8
static func spread(levels:Dictionary)->Dictionary:
	var actions:Dictionary={}
	var cells:Array=levels.keys(); cells.sort()
	for p in cells:
		var cell:int=levels[p]
		var target:Vector2i=p
		var lowest:int=cell
		for d in DIRS:
			var q:Vector2i=p+d
			var ncell:int=levels.get(q,-1)
			if ncell>=0 and ncell<lowest:
				target=q; lowest=ncell
		if target==p or cell-lowest<8: continue
		# Cap deferred inbound/outbound reservations; one unit per source.
		if cell+int(actions.get(p,0))<=0 or lowest+int(actions.get(target,0))>=100: continue
		actions[p]=int(actions.get(p,0))-1
		actions[target]=int(actions.get(target,0))+1
	return actions
static func step(w)->void:
	if not w.environment_enabled or not w.totals.get("habitats049",false): return
	var local:Dictionary={}
	var ids:Array=w.resources.keys(); ids.sort()
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind!="spring" or int(r.stock)<=RESERVE: continue
		var root:Vector2i=w.pos(r.cell)
		var best:=Vector2i(-1,-1)
		var lowest:=35
		# Only existing land soil; never create hidden water or change topology.
		# The source wets its own bed or an immediately adjacent dry bank.
		for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var p:Vector2i=root+d
			var s:Dictionary=w.soil.get(w.key(p),{})
			if s.is_empty() or w.water_cells.has(w.key(p)) or int(s.moisture)>=lowest: continue
			best=p; lowest=int(s.moisture)
		if best.x<0: continue
		r.stock-=1
		w.Entities.More.log_flow(w,"spring","used",1)
		w.soil[w.key(best)].moisture+=4
		w.totals.spring_soil_draw=int(w.totals.get("spring_soil_draw",0))+1
		w.totals.spring_soil_absorbed=int(w.totals.get("spring_soil_absorbed",0))+4
		# Mark only soil physically connected to the wetting cell. Solid
		# terrain, absent soil and water are barriers to this local transfer.
		var queue:Array[Vector2i]=[best]; var seen:Dictionary={best:true}
		while not queue.is_empty():
			var p:Vector2i=queue.pop_front()
			local[p]=true
			for d in DIRS:
				var q:Vector2i=p+d
				if seen.has(q) or w.distance(root,q)>RADIUS or not w.walkable(q) or not w.soil.has(w.key(q)): continue
				seen[q]=true; queue.append(q)
	var levels:Dictionary={}
	for p in local: levels[p]=int(w.soil[w.key(p)].moisture)
	var changes:=spread(levels)
	for p in changes: w.soil[w.key(p)].moisture+=int(changes[p])
