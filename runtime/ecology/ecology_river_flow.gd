extends RefCounted
## Derived drainage field, not a second water stock. Compute once per actual
## basin topology; the movement hot path reads one cell and checks live ice.
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
static func invalidate(w)->void:
	w.remove_meta("river_flow_cache")
static func outlets(w,r:Dictionary)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	if r.environment.get("water_medium","")!="fresh" or not w.has_meta("region_id"):return result
	var id:String=w.get_meta("region_id");var elevation:float=Atlas.tile(id).elevation
	for d:Vector2i in w.DIRS:
		var peer:=Atlas.neighbor(id,d)
		if peer=="" or (not Atlas.PlanGeo.downstream(id,d) if w.totals.get(Atlas.PlanGeo.VERSION,false) else float(Atlas.tile(peer).elevation)>=elevation):continue
		for k in r.environment.get("basin_cells",[]):
			var p:Vector2i=w.pos(w.water_cells[k])
			if not w.inside(p+d):result.append(p)
	return result
static func build(w,r:Dictionary)->Dictionary:
	var roots:=outlets(w,r);var next:Dictionary={};var queue:Array[Vector2i]=[]
	for p in roots:
		var direction:=Vector2i.ZERO
		for d:Vector2i in w.DIRS:
			if w.inside(p+d):continue
			var id:String=w.get_meta("region_id");var peer:=Atlas.neighbor(id,d)
			if peer!="" and (Atlas.PlanGeo.downstream(id,d) if w.totals.get(Atlas.PlanGeo.VERSION,false) else float(Atlas.tile(peer).elevation)<float(Atlas.tile(id).elevation)):direction=d;break
		if direction==Vector2i.ZERO:continue
		next[p]=direction;queue.append(p)
	var cursor:=0
	while cursor<queue.size():
		var p:=queue[cursor];cursor+=1
		for d:Vector2i in w.DIRS:
			var q:=p+d
			if next.has(q) or not w.water_cells.has(w.key(q)) or w.Entities.Basins.id_at(w,q)!=r.id:continue
			next[q]=-d;queue.append(q)
	return next
static func direction(w,r:Dictionary,p:Vector2i)->Vector2i:
	if not w.has_meta("river_flow_cache"):w.set_meta("river_flow_cache",{})
	var cache:Dictionary=w.get_meta("river_flow_cache")
	if not cache.has(r.id):cache[r.id]=build(w,r)
	return cache[r.id].get(p,Vector2i.ZERO)
static func velocity(w,p:Vector2i)->Vector2:
	if not w.Entities.liquid_at(w,p):return Vector2.ZERO
	var r:Dictionary=w.Entities.Basins.at(w,p)
	if r.is_empty() or r.stock<=0:return Vector2.ZERO
	if r.environment.get("water_medium","")=="marine":return Vector2(8,0)
	var H=w.Entities.Heightfield
	var base:PackedByteArray=H.base_grid(w) if H.enabled(w) else PackedByteArray()
	var edits:Dictionary=w.totals.get("surface_height_edits",{})
	var d:=Vector2i.ZERO
	if not base.is_empty():
		d=w.Entities.Next.SurfaceFlow.downhill(w,r,p,base,edits)
		if d==Vector2i.ZERO and r.environment.has("surface_allocation"):return Vector2.ZERO
	if d==Vector2i.ZERO:
		d=direction(w,r,p)
		if not base.is_empty() and w.inside(p+d) and H.read_height(w,p+d,base,edits)>H.read_height(w,p,base,edits):return Vector2.ZERO
	if d==Vector2i.ZERO:return Vector2.ZERO
	var downstream:=p+d
	if w.inside(downstream) and not w.Entities.liquid_at(w,downstream):return Vector2.ZERO
	# Narrow/deep reaches have faster current; shallow banks remain slower.
	var cross:=Vector2i(d.y,-d.x);var width:=1
	for sign in [-1,1]:
		for i in range(1,5):
			if not w.water_cells.has(w.key(p+cross*i*sign)):break
			width+=1
	var slope:float=1.0+maxf(0.0,float(H.read_height(w,p,base,edits)-H.read_height(w,downstream,base,edits)))/16.0 if not base.is_empty() and w.inside(downstream) else 1.0
	return Vector2(d)*clampf(24.0/float(width)*slope,2.0,24.0)*clampf(float(r.stock)/maxf(1.0,float(r.capacity)),0.0,1.0)
