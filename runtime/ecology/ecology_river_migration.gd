extends RefCounted
## Conservative one-time reshape of an already inhabited map. Never edit the
## journal here: return a detached candidate which must pass native restore.
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
const B=preload("res://runtime/ecology/ecology_water_basins.gd")
const DIRS=[Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]
## Max current aquatic half extent is 33px at nominal size and 52.8px
## at the extreme percentile; its center needs two inland cells plus
## one approach cell. Keep the actual path from that center to the edge.
static func throat(w,d:Vector2i,fraction:float)->Array[Vector2i]:
	var mouth:=C.boundary(w,d,fraction);var result:Array[Vector2i]=[]
	for i in range(4):result.append(mouth-d*i)
	return result
static func throat_routes(w,d:Vector2i,fraction:float)->Array:
	var center:=C.boundary(w,d,fraction);var cross:=Vector2i(d.y,-d.x);var routes:Array=[]
	# Prefer the straight centered lane, then a one-cell lateral shift or
	# a bend on the inland approach. The canonical outlet remains wet and
	# the entire lane lies within the existing migration alignment tolerance.
	for tail in [-d,cross,-cross]:
		for shift in [0,-1,1]:
			var edge:=center+cross*int(shift);var lane:Array[Vector2i]=[center]
			if edge!=center:lane.append(edge)
			lane.append(edge-d);lane.append(edge-d*2);lane.append(edge-d*2+tail)
			if lane.all(func(p):return w.inside(p)):routes.append(lane)
	return routes
static func wet_throat(w,water:Dictionary,d:Vector2i,fraction:float)->Array[Vector2i]:
	for lane in throat_routes(w,d,fraction):
		if lane.all(func(p):return water.has(w.key(p))):return lane
	return []
static func throat_open(w,water:Dictionary,d:Vector2i,fraction:float)->bool:
	return not wet_throat(w,water,d,fraction).is_empty()
static func reserve(w,mask:Dictionary,p:Vector2i,radius:int=1)->void:
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var q:=p+Vector2i(x,y)
			if w.inside(q):mask[q]=true
static func reserve_segment(w,mask:Dictionary,a:Vector2,b:Vector2)->void:
	var steps:=maxi(1,ceili(a.distance_to(b)/16.0))
	for i in range(steps+1):reserve(w,mask,Vector2i((a.lerp(b,float(i)/steps)/32.0).round()),2)
static func protection(w,player:Vector2i)->Dictionary:
	var mask:Dictionary={}
	reserve(w,mask,player,2)
	for r in w.resources.values():
		reserve(w,mask,w.pos(r.cell),1 if r.kind in ["spring","reed","floating","tree","rock","hollow"] else 0)
		for field in ["frozen","contaminated"]:
			for k in r.get("environment",{}).get(field,{}):
				if w.water_cells.has(k):reserve(w,mask,w.pos(w.water_cells[k]),0)
	for cave in w.caves.values():
		for p in cave.portals:reserve(w,mask,w.pos(p.surface),3)
	for a in w.animals.values():
		reserve(w,mask,w.pos(a.cell),2)
		var walk:Dictionary=a.get("rt_walk",{})
		if walk.has("goal"):reserve_segment(w,mask,w.Motor.point(a),Vector2(w.pos(walk.goal)*32))
		var job:Dictionary=a.get("rt_space",{});var route:Array=job.get("route",[])
		for i in range(1,route.size()):reserve_segment(w,mask,Vector2(route[i-1][0],route[i-1][1]),Vector2(route[i][0],route[i][1]))
		for field in ["space_destination","region_journey"]:
			var j:Dictionary=a.get(field,{})
			if j.has("goal"):reserve(w,mask,w.pos(j.goal),2)
	for k in w.ambient_energy:
		if not "|" in k:reserve(w,mask,w.AmbientTransport.point(k),0)
	for k in w.soil:
		var soil:Dictionary=w.soil[k]
		if int(soil.get("disturbed",0))>0 or soil.has("growth_nutrient_debt") or soil.has("residue"):reserve(w,mask,w.AmbientTransport.point(k),0)
	return mask
static func grid_for(w,water:Dictionary,mask:Dictionary,width:int)->AStarGrid2D:
	var grid:=AStarGrid2D.new();grid.region=Rect2i(0,0,w.map_width,w.map_height);grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;grid.update()
	for p:Vector2i in mask:
		if water.has(w.key(p)):continue
		for y in range(-width,width+1):
			for x in range(-width,width+1):
				var q:=p+Vector2i(x,y)
				if w.inside(q):grid.set_point_solid(q)
	for k in water:
		var p:Vector2i=w.pos(water[k])
		if not grid.is_point_solid(p):grid.set_point_weight_scale(p,0.4)
	return grid
static func connected_neighbors(w,water:Dictionary,p:Vector2i)->bool:
	var adjacent:Array=[]
	for d in DIRS:
		if water.has(w.key(p+d)):adjacent.append(p+d)
	if adjacent.size()<2:return not adjacent.is_empty()
	var visited:Dictionary={adjacent[0]:true};var queue:Array=[adjacent[0]];var i:=0
	while i<queue.size():
		var q:Vector2i=queue[i];i+=1
		for d in DIRS:
			var n:Vector2i=q+d
			if n==p or absi(n.x-p.x)>1 or absi(n.y-p.y)>1 or visited.has(n) or not water.has(w.key(n)):continue
			visited[n]=true;queue.append(n)
	return adjacent.all(func(q):return visited.has(q))
## Build the actual connected skeleton containing all protected cells and
## the proposed channel. Re-expand only from that skeleton into old water.
## This avoids quadratic trial deletions and never removes an occupied site.
static func reshape_small(w,water:Dictionary,candidate:Dictionary,component:Array,keep:Dictionary,mask:Dictionary,additions:Dictionary)->bool:
	var members:Dictionary={};var selected:Dictionary={};var prior:Dictionary={};var queue:Array=[]
	for k in component:
		members[k]=true
		if keep.has(k):selected[k]=candidate[k];prior[k]=k;queue.append(k)
	if queue.is_empty():return false
	var cursor:=0
	while cursor<queue.size():
		var k:String=queue[cursor];cursor+=1;var p:Vector2i=w.pos(candidate[k])
		for d in DIRS:
			var q:String=w.key(p+d)
			if not members.has(q) or prior.has(q):continue
			prior[q]=k;queue.append(q)
	if prior.size()!=component.size():return false
	for k in component:
		var p:Vector2i=w.pos(candidate[k])
		if not mask.has(p) and p.x!=0 and p.y!=0 and p.x!=w.map_width-1 and p.y!=w.map_height-1:continue
		var at:String=k
		while not selected.has(at):selected[at]=candidate[at];at=prior[at]
	var old_area:int=component.size()-additions.size()
	# Keep a finite water volume: only a narrow channel may expand the
	# surface, and every cell still has at least one unit of capacity.
	if selected.size()>old_area and (selected.size()>old_area*2 or selected.size()>old_area*10):return false
	var target:=maxi(old_area,selected.size())
	queue=selected.keys();cursor=0
	while cursor<queue.size() and selected.size()<target:
		var k:String=queue[cursor];cursor+=1;var p:Vector2i=w.pos(candidate[k])
		for d in DIRS:
			var q:String=w.key(p+d)
			if not members.has(q) or selected.has(q):continue
			selected[q]=candidate[q];queue.append(q)
			if selected.size()>=target:break
	if selected.size()!=target or B.components(w,selected).size()!=1:return false
	for k in component:water.erase(k)
	water.merge(selected,true)
	for k in keep:mask[w.AmbientTransport.point(k)]=true
	return true
static func attempt(w,water:Dictionary,mask:Dictionary,grid:AStarGrid2D,a:Vector2i,b:Vector2i,width:int,exact_route:Array[Vector2i]=[])->bool:
	if grid.is_point_solid(a) or grid.is_point_solid(b):return false
	var route:=grid.get_id_path(a,b) if exact_route.is_empty() else exact_route
	if route.is_empty():return false
	var additions:Dictionary={};var keep:Dictionary={}
	for p in route:
		for y in range(-width,width+1):
			for x in range(-width,width+1):
				var q:=p+Vector2i(x,y);var k:String=w.key(q)
				if not w.inside(q):continue
				keep[k]=true
				if not water.has(k):
					if mask.has(q):return false
					additions[k]=w.xy(q)
	if additions.is_empty():return true
	var candidate:=water.duplicate();candidate.merge(additions,true)
	var component:Array=[]
	for cells in B.components(w,candidate):
		if w.key(a) in cells:component=cells;break
	if width==0 and water.size()<650:return reshape_small(w,water,candidate,component,keep,mask,additions)
	# A small catchment may have little surplus shore. The actual protected
	# cell and connectivity checks below, not an arbitrary 30-cell floor,
	# decide whether an equal-area exchange is possible.
	if component.size()<=additions.size()*2:return false
	# Prune only unprotected old shoreline cells with a local alternate path.
	# No split, no drying of body/resource cells, and no stock refill.
	var removed:=0;var pending:=component.duplicate()
	while removed<additions.size():
		var progress:=false;var retry:Array=[]
		for k in pending:
			if removed>=additions.size():break
			if not candidate.has(k) or keep.has(k) or additions.has(k):continue
			var p:Vector2i=w.pos(candidate[k])
			if mask.has(p) or p.x==0 or p.y==0 or p.x==w.map_width-1 or p.y==w.map_height-1:continue
			if not DIRS.any(func(d):return not candidate.has(w.key(p+d))) or not connected_neighbors(w,candidate,p):retry.append(k);continue
			candidate.erase(k);removed+=1;progress=true
		# In a previously reshaped small lake, local 3x3 tests can reject a
		# valid removal whose alternate wet path runs farther around a bay.
		# Verify the full connected component before accepting that exchange.
		# Interior water may become a dry island only as a last resort.
		if not progress and component.size()<=1800:
			for shore_only in [true,false]:
				for k in retry:
					if not candidate.has(k):continue
					var p:Vector2i=w.pos(candidate[k])
					if shore_only and not DIRS.any(func(d):return not candidate.has(w.key(p+d))):continue
					var prior:Variant=candidate[k];candidate.erase(k)
					var groups:=B.components(w,candidate);var joined:=false
					for cells in groups:
						if w.key(a) in cells:
							joined=cells.size()==component.size()-removed-1;break
					if joined:removed+=1;progress=true;break
					candidate[k]=prior
				if progress:break
		if not progress:return false
		pending=retry
	water.clear();water.merge(candidate,true)
	for k in keep:mask[w.AmbientTransport.point(k)]=true
	return true
static func centers(w,water:Dictionary)->Array:
	var out:Array=[]
	for cells in B.components(w,water):
		if cells.is_empty():continue
		var avg:=Vector2.ZERO
		for k in cells:avg+=Vector2(w.pos(water[k]))
		avg/=float(cells.size())
		var best:Vector2i=w.pos(water[cells[0]]);var dist:=INF
		for k in cells:
			var p:Vector2i=w.pos(water[k]);var cost:=Vector2(p).distance_squared_to(avg)
			if cost<dist:best=p;dist=cost
		out.append({"p":best,"cells":cells})
	return out
static func nearest_open(w,water:Dictionary,cells:Array,goal:Vector2i,grid:AStarGrid2D)->Vector2i:
	var best:=Vector2i(-1,-1);var distance:=INF
	for k in cells:
		var p:Vector2i=w.pos(water[k])
		if grid.is_point_solid(p):continue
		var cost:float=p.distance_squared_to(goal)
		if cost<distance:best=p;distance=cost
	return best
static func link_nodes(w,water:Dictionary,mask:Dictionary,grid:AStarGrid2D,left:Dictionary,right:Dictionary,width:int)->bool:
	var a:=nearest_open(w,water,left.cells,right.p,grid)
	if a.x<0:return false
	var b:=nearest_open(w,water,right.cells,a,grid)
	if b.x<0:return false
	return attempt(w,water,mask,grid,a,b,width)
static func remap_water_ids(value:Variant,aliases:Dictionary)->Variant:
	if value is String:return aliases.get(value,value)
	if value is Dictionary:
		for k in value.keys():value[k]=remap_water_ids(value[k],aliases)
	elif value is Array:
		for i in range(value.size()):value[i]=remap_water_ids(value[i],aliases)
	return value
static func repartition(w,s:Dictionary,water:Dictionary)->bool:
	var old:=B.rows(w);var aliases:Dictionary={};var rs:Dictionary=s.resources
	var groups:=B.components(w,water)
	for r in old:rs.erase(r.id)
	for cells in groups:
		var owners:Array=[]
		for r in old:
			if w.key(w.pos(r.cell)) in cells:owners.append(r)
		if owners.is_empty():return false
		var base:Dictionary=owners[0]
		for r in owners:
			if r.id=="water:pond":base=r;break
		var rid:String="water:pond" if base.id=="water:pond" else "water:basin:"+str(cells[0])
		var row:Dictionary=base.duplicate(true);row.id=rid;row.environment.basin_cells=cells;row.environment.area=cells.size();row.capacity=0;row.stock=0;row.interactions=0;row.pollinated=0;row.environment.pollen_seen=0
		row.environment.erase("water_volume")
		row.environment.erase("water_growth_rate")
		# The old allocation indexes the old footprint. A topology rewrite
		# repartitions the unchanged canonical stock, never copies that index.
		row.environment.erase("surface_allocation")
		var growth:=0
		for k in row.environment.products:row.environment.products[k]=0
		for f in ["frozen","contaminated"]:row.environment.erase(f)
		for r in owners:
			if r.environment.water_medium!=base.environment.water_medium or not r.occupants.is_empty():return false
			aliases[r.id]=rid;row.capacity+=int(r.capacity);row.stock+=int(r.stock);row.interactions+=int(r.get("interactions",0));row.pollinated+=int(r.pollinated);row.environment.pollen_seen+=int(r.environment.pollen_seen)
			growth+=w.Entities.growth_rate(w,r)
			row.environment.last_work=maxi(int(row.environment.last_work),int(r.environment.last_work))
			for k in row.environment.products:row.environment.products[k]+=int(r.environment.products[k])
			for f in ["frozen","contaminated"]:
				if r.environment.has(f):
					if not row.environment.has(f):row.environment[f]={}
					row.environment[f].merge(r.environment[f],true)
		if row.stock>row.capacity or row.capacity<cells.size() or row.capacity>cells.size()*10:return false
		if row.capacity<cells.size()*10:
			if row.environment.water_medium!="fresh":return false
			row.environment.water_volume=row.capacity
		if growth!=w.Entities.growth_rate(w,row):
			if row.environment.water_medium!="fresh":return false
			row.environment.water_growth_rate=growth
		rs[rid]=row
	for r in rs.values():
		if r.kind!="water":remap_water_ids(r,aliases)
	for k in ["animals","population_retired","activities","caves","duels","tribes","home_ranges","trainers","world_fields","field_requests"]:
		if s.has(k):remap_water_ids(s[k],aliases)
	var total:int=old.reduce(func(sum,r):return sum+int(r.capacity),0)
	if total<water.size()*10:s.totals.water_volume_budget=total
	else:s.totals.erase("water_volume_budget")
	return B.valid(w,rs,water,true)
static func candidate(w,player:Vector2i)->Dictionary:
	if not w.expanded_formal_kanto or not w.has_meta("region_id") or not w.totals.get("regional_water_v2",false):return {}
	# Fresh natural terrain already owns its watershed layout. A legacy
	# all-lakes-to-one-river migration would cut through intact mountains
	# and redraw the map on every load. Preserve its actual separate basins.
	if w.totals.get("natural_landforms_v2",false):return {}
	var id:String=w.get_meta("region_id")
	# Freshwater channels must not annex a marine basin. Keep both its
	# existing area and one dry cardinal bank protected during routing.
	var original:Dictionary=w.water_cells;var water:Dictionary=original.duplicate();var sea:Dictionary={}
	for r in B.rows(w):
		if r.environment.water_medium!="marine":continue
		for k in r.environment.basin_cells:sea[k]=original[k];water.erase(k)
	if water.is_empty():return {}
	var need:=B.components(w,water).size()>1
	for d in DIRS:
		var f:=C.border_fraction(id,d)
		if f>=0 and not throat_open(w,water,d,f):need=true
	if not need:return {}
	var mask:=protection(w,player)
	for k in sea:
		var p:Vector2i=w.pos(sea[k]);mask[p]=true
		for d in DIRS:mask[p+d]=true
	for d in DIRS:
		var f:=C.border_fraction(id,d)
		if f>=0 and throat_open(w,water,d,f):
			for p in wet_throat(w,water,d,f):mask[p]=true
	var grid:=grid_for(w,water,mask,1);var narrow:=grid_for(w,water,mask,0)
	var before:=B.components(w,water).size();var joins:=0;var mouths:=0
	# First connect each planned border to the nearest actual existing lake.
	for d in DIRS:
		var fraction:=C.border_fraction(id,d)
		if fraction<0:continue
		var goal:=C.boundary(w,d,fraction)
		if water.has(w.key(goal)):mouths+=1;continue
		var nodes:=centers(w,water)
		nodes.sort_custom(func(a,b):return a.p.distance_squared_to(goal)<b.p.distance_squared_to(goal))
		var done:=false
		for width in ([0,1] if water.size()<650 else [1,0]):
			var active_grid:AStarGrid2D=grid if width==1 else narrow
			for node in nodes.slice(0,12):
				var start:=nearest_open(w,water,node.cells,goal,active_grid)
				if start.x>=0 and attempt(w,water,mask,active_grid,start,goal,width):mouths+=1;done=true;break
			if done:break
	# A wet boundary tile alone is not a usable mouth for a large swimmer.
	# Preserve an actual four-cell inward lane, not a remote wet landing.
	for d in DIRS:
		var f:=C.border_fraction(id,d)
		if f<0:continue
		var edge:=C.boundary(w,d,f)
		if not water.has(w.key(edge)):continue
		if not throat_open(w,water,d,f):
			var lane_grid:=grid_for(w,water,mask,0)
			for lane in throat_routes(w,d,f):
				if attempt(w,water,mask,lane_grid,lane[0],lane[-1],0,lane):break
		if throat_open(w,water,d,f):
			for p in wet_throat(w,water,d,f):mask[p]=true
	# Repeatedly connect adjacent lake components with a shortest safe channel.
	var attempts:Dictionary={}
	for pass_index in range(50):
		var nodes:=centers(w,water);var pairs:Array=[]
		for i in range(nodes.size()):
			for j in range(i+1,nodes.size()):
				var a:Vector2i=nodes[i].p;var b:Vector2i=nodes[j].p;var key:=str(a)+":"+str(b)
				if attempts.has(key):continue
				pairs.append({"a":nodes[i],"b":nodes[j],"key":key,"cost":a.distance_squared_to(b)})
		pairs.sort_custom(func(a,b):return a.cost<b.cost)
		var connected:=false
		for pair in pairs.slice(0,24):
			attempts[pair.key]=true
			var linked:=false
			for width in ([0,1] if water.size()<650 else [1,0]):
				var active_grid:AStarGrid2D=grid if width==1 else narrow
				if link_nodes(w,water,mask,active_grid,pair.a,pair.b,width):linked=true;break
			if linked:joins+=1;connected=true;break
		if not connected:break
	var complete:=B.components(w,water).size()==1
	for d in DIRS:
		var f:=C.border_fraction(id,d)
		if f>=0 and not throat_open(w,water,d,f):complete=false
	water.merge(sea,true)
	if water.size()<original.size() or water==original:return {}
	var s:Dictionary=w.snapshot()
	if not repartition(w,s,water):return {}
	s.water_cells=water
	if complete:s.totals.river_legacy_v1=true
	else:s.totals.erase("river_legacy_v1")
	print("RIVER_MIGRATION_CANDIDATE before=",before," after=",B.components(w,water).size()," joins=",joins," mouths=",mouths," area=",water.size())
	return s
