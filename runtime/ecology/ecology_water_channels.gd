extends RefCounted
## Fresh terrain only. Reallocate the already budgeted pond cells into
## connected lake/channel systems; never touch a saved world or increase
## total water area. The canonical basin owner is built after this pass.
const Basins=preload("res://runtime/ecology/ecology_water_basins.gd")
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
static func center(w,cells:Array)->Vector2i:
	var sum:=Vector2.ZERO
	for k in cells:sum+=Vector2(w.pos(w.water_cells[k]))
	return Vector2i((sum/float(cells.size())).round())
static func usable(w,p:Vector2i)->bool:
	return channel_site(w,p) and not w.Entities.Heightfield.rocky(w,p)
static func channel_site(w,p:Vector2i)->bool:
	return p.x>=3 and p.y>=3 and p.x<w.map_width-3 and p.y<w.map_height-3 and not (p.x<64 and p.y<48) and w.resource_at(p)=="" and not w.Caves.near_portal(w,p,2)
## Virgin wet uplands: reshape one already budgeted small inland basin
## around a natural escarpment. No added water, carved fake heights, or
## re-seeding of occupied terrain. The lower pool receives the headwater.
static func headwater(w)->bool:
	var H=w.Entities.Heightfield
	if not H.enabled(w) or float(w.get_meta("regional_climate",{}).get("moisture",0.65))<0.40:return false
	var donors:Array=[]
	var anchor:String=w.key(w.pos(w.resources["water:pond"].cell))
	for group in Basins.components(w,w.water_cells):
		if group.size()<24 or group.size()>180 or anchor in group:continue
		if group.any(func(k):return not usable(w,w.pos(w.water_cells[k]))):continue
		donors.append(group)
	if donors.is_empty():return false
	donors.sort_custom(func(a,b):return a.size()<b.size())
	var donor:Array=donors[0];var budget:int=donor.size()
	var grid:PackedByteArray=H.grid(w)
	for y in range(6,w.map_height-6):
		for x in range(6,w.map_width-6):
			var top:=Vector2i(x,y);var high:int=grid[y*w.map_width+x]
			if high<32:continue
			var low:=top+Vector2i.DOWN
			var bottom:int=grid[low.y*w.map_width+low.x]
			if high-bottom<=H.MAX_WALK_RISE:continue
			if not channel_site(w,top) or not channel_site(w,low) or w.water_cells.has(w.key(top)) or w.water_cells.has(w.key(low)):continue
			var upstream:=top+Vector2i.UP
			if H.height(w,upstream)<high or not channel_site(w,upstream) or w.water_cells.has(w.key(upstream)):continue
			var selected:Dictionary={w.key(top):w.xy(top),w.key(upstream):w.xy(upstream),w.key(low):w.xy(low)}
			var seen:Dictionary={top:true,upstream:true,low:true};var queue:Array[Vector2i]=[low];var cursor:=0
			while cursor<queue.size() and selected.size()<budget:
				var p:Vector2i=queue[cursor];cursor+=1
				for d:Vector2i in w.DIRS:
					var q:=p+d;var k:String=w.key(q)
					if seen.has(q):continue
					seen[q]=true
					if not channel_site(w,q) or w.water_cells.has(k) or H.height(w,q)>bottom+H.STEP:continue
					selected[k]=w.xy(q);queue.append(q)
					if selected.size()>=budget:break
			if selected.size()!=budget:continue
			for k in donor:w.water_cells.erase(k)
			w.water_cells.merge(selected,true)
			w.set_meta("fresh_headwater",{"source":w.xy(upstream),"fall":w.xy(top),"pool":w.xy(low),"cells":budget})
			return true
	return false
static func line(w,a:Vector2i,b:Vector2i,allowed:Dictionary,edge:bool=false)->Dictionary:
	var out:Dictionary={};var at:=a
	while true:
		# Three-tile channel, including at turns, supports swept swimming.
		for dy in range(-1,2):
			for dx in range(-1,2):
				var p:=at+Vector2i(dx,dy);var key:String=w.key(p)
				if edge and not w.inside(p):continue
				var open:bool=usable(w,p) or (edge and w.inside(p) and not (p.x<64 and p.y<48) and w.resource_at(p)=="" and not w.Caves.near_portal(w,p,2) and not w.Entities.Heightfield.rocky(w,p))
				if not open or (w.water_cells.has(key) and not allowed.has(key)):return {}
				out[key]=w.xy(p)
		if at==b:break
		var delta:=b-at
		if w.totals.get("natural_landforms_v2",false) and delta.x!=0 and delta.y!=0:
			var horizontal:=at+Vector2i(signi(delta.x),0);var vertical:=at+Vector2i(0,signi(delta.y))
			var h:float=w.Entities.Heightfield.height(w,horizontal)+absf(float(delta.y))*0.08
			var v:float=w.Entities.Heightfield.height(w,vertical)+absf(float(delta.x))*0.08
			at=horizontal if h<=v else vertical
		elif absi(delta.x)>=absi(delta.y) and delta.x!=0:at.x+=signi(delta.x)
		else:at.y+=signi(delta.y)
	return out
static func join(w,left:Array,right:Array,a:Vector2i,b:Vector2i,edge:bool=false)->bool:
	var old:Dictionary={}
	for k in left+right:old[k]=w.water_cells[k]
	var budget:=old.size()
	var channel:=line(w,a,b,old,edge)
	if channel.is_empty() or channel.size()>budget*0.75:return false
	# Expand the connected channel back into the original lake shapes. The
	# remaining budget stays as broad pools, not arbitrary dry holes.
	var selected:=channel.duplicate();var queue:Array=channel.values();var cursor:=0
	while cursor<queue.size() and selected.size()<budget:
		var p:Vector2i=w.pos(queue[cursor]);cursor+=1
		for d in w.DIRS:
			var q:Vector2i=p+d;var key:String=w.key(q)
			if selected.has(key) or not old.has(key):continue
			selected[key]=old[key];queue.append(old[key])
			if selected.size()>=budget:break
	if selected.size()!=budget:return false
	for k in old:w.water_cells.erase(k)
	w.water_cells.merge(selected,true)
	return true
## Symmetric atlas drainage links. Dry regions and marine coastlines do not
## receive artificial freshwater links. Positions are normalized because
## the formal anchor is larger than other regional tiles.
static func border_fraction(id:String,d:Vector2i,planned:bool=false)->float:
	if planned:return Atlas.PlanGeo.border_fraction(id,d)
	var peer:=Atlas.neighbor(id,d)
	if peer=="":return -1.0
	var a:=Atlas.tile(id);var b:=Atlas.tile(peer)
	if a.biome in ["coast","ocean"] or b.biome in ["coast","ocean"] or minf(float(a.moisture),float(b.moisture))<0.40:return -1.0
	var low:=Atlas.point(id) if d.x+d.y>0 else Atlas.point(peer)
	# A sparse, branching drainage network, not a canal at every boundary.
	if d.x!=0 and posmod(low.x+low.y,2)!=0:return -1.0
	if d.y!=0 and (posmod(low.x+low.y,3)!=0 or maxf(float(a.moisture),float(b.moisture))<0.48):return -1.0
	return 0.34+float(posmod(hash(Atlas.key(low)+str(d.x==0)+":fresh-outlet"),33))/100.0
static func boundary(w,d:Vector2i,fraction:float)->Vector2i:
	return Vector2i(0 if d.x<0 else w.map_width-1,roundi(fraction*float(w.map_height-1))) if d.x!=0 else Vector2i(roundi(fraction*float(w.map_width-1)),0 if d.y<0 else w.map_height-1)
## If a generated pond cannot reach its planned border with a channel,
## reshape one otherwise unoccupied fresh basin into a river-mouth pool.
## This is still initial terrain generation and has exactly its old budget.
static func outlet_pool(w,cells:Array,goal:Vector2i,d:Vector2i)->bool:
	var old:Dictionary={}
	for k in cells:old[k]=w.water_cells[k]
	var budget:=old.size();var inner:=goal-d*clampi(budget/12,3 if budget<80 else 5,14)
	var selected:=line(w,goal,inner,old,true)
	if selected.is_empty() or selected.size()>budget*(0.85 if budget<80 else 0.65):return false
	var queue:Array[Vector2i]=[inner];var visited:Dictionary={inner:true};var cursor:=0
	while cursor<queue.size() and selected.size()<budget:
		var p:=queue[cursor];cursor+=1
		for offset in w.DIRS:
			var q:Vector2i=p+offset;var k:String=w.key(q)
			if visited.has(q) or not usable(w,q) or (w.water_cells.has(k) and not old.has(k)):continue
			visited[q]=true;queue.append(q);selected[k]=w.xy(q)
			if selected.size()>=budget:break
	if selected.size()!=budget:return false
	for k in old:w.water_cells.erase(k)
	w.water_cells.merge(selected,true)
	return true
## Scarce-water fallback on virgin terrain only. Peel unoccupied shore
## cells from one component without splitting it or disturbing existing
## water resources, cave mouths or previously installed outlets.
static func shore_donation(w,cells:Array,amount:int)->Array:
	if amount<=0 or cells.size()<amount+80:return []
	var remaining:Dictionary={}
	for k in cells:remaining[k]=w.water_cells[k]
	var result:Array=[]
	for i in range(amount):
		var removed:=false
		for k in cells:
			if not remaining.has(k):continue
			var p:Vector2i=w.pos(remaining[k])
			if p.x<3 or p.y<3 or p.x>=w.map_width-3 or p.y>=w.map_height-3 or w.Caves.near_portal(w,p,2):continue
			if not w.DIRS.any(func(d):return not remaining.has(w.key(p+d))):continue
			var protected:=false
			for y in range(-1,2):
				for x in range(-1,2):
					if w.resource_at(p+Vector2i(x,y))!="":protected=true;break
				if protected:break
			if protected:continue
			var value:Variant=remaining[k];remaining.erase(k)
			if Basins.components(w,remaining).size()!=1:remaining[k]=value;continue
			result.append(k);removed=true;break
		if not removed:return []
	return result
static func scarce_outlet(w,goal:Vector2i,d:Vector2i)->bool:
	var groups:=Basins.components(w,w.water_cells)
	var micro:Array=[]
	for cells in groups:
		if cells.size()<18 and cells.all(func(k):return usable(w,w.pos(w.water_cells[k]))):micro.append_array(cells)
	if micro.size()>=18 and outlet_pool(w,micro,goal,d):return true
	for cells in groups:
		var take:=shore_donation(w,cells,maxi(18,24-micro.size()))
		if take.is_empty():continue
		if outlet_pool(w,micro+take,goal,d):return true
	return false
static func install_outlets(w)->int:
	if not w.has_meta("region_id"):return 0
	var id:String=w.get_meta("region_id");var created:=0
	for d in w.DIRS:
		var fraction:=border_fraction(id,d)
		if fraction<0:continue
		var goal:=boundary(w,d,fraction);var choices:Array=[];var donors:Array=[]
		for cells in Basins.components(w,w.water_cells):
			if cells.size()<18 or cells.size()>1500:continue
			if cells.any(func(k):return not usable(w,w.pos(w.water_cells[k]))):continue
			var nearest:=Vector2i(-1,-1);var distance:=999999
			for k in cells:
				var p:Vector2i=w.pos(w.water_cells[k]);var cost:int=w.distance(p,goal)
				if cost<distance:nearest=p;distance=cost
			var row:Dictionary={"cells":cells,"p":nearest,"distance":distance}
			donors.append(row)
			if cells.size()>=80 and distance<=70 and distance*3+12<=cells.size()*0.75:choices.append(row)
		choices.sort_custom(func(a,b):return a.distance<b.distance)
		var connected:=false
		for c in choices:
			if join(w,c.cells,[],c.p,goal,true):created+=1;connected=true;break
		if not connected:
			donors.sort_custom(func(a,b):
				if (a.cells.size()>=80)!=(b.cells.size()>=80):return a.cells.size()>=80
				return a.cells.size()<b.cells.size() if a.cells.size()!=b.cells.size() else a.distance<b.distance)
			for c in donors:
				if outlet_pool(w,c.cells,goal,d):created+=1;connected=true;break
		if not connected and scarce_outlet(w,goal,d):created+=1
	return created
static func install(w)->int:
	if not w.expanded_formal_kanto or not w.animals.is_empty() or w.minute!=0:return 0
	var groups:=Basins.components(w,w.water_cells);var nodes:Array=[]
	for cells in groups:
		if cells.size()<60 or cells.size()>900:continue
		if cells.any(func(k):return not usable(w,w.pos(w.water_cells[k]))):continue
		nodes.append({"cells":cells,"center":center(w,cells)})
	var options:Array=[]
	for i in range(nodes.size()):
		for j in range(i+1,nodes.size()):
			var distance:int=w.distance(nodes[i].center,nodes[j].center)
			if distance>90:continue
			options.append({"i":i,"j":j,"distance":distance})
	options.sort_custom(func(a,b):return a.distance<b.distance if a.distance!=b.distance else a.i<b.i if a.i!=b.i else a.j<b.j)
	var used:Dictionary={};var joins:=0;var before:int=w.water_cells.size()
	for row in options:
		if used.has(row.i) or used.has(row.j):continue
		var a:Dictionary=nodes[row.i];var b:Dictionary=nodes[row.j]
		if join(w,a.cells,b.cells,a.center,b.center):used[row.i]=true;used[row.j]=true;joins+=1
	w.set_meta("fresh_water_outlets",install_outlets(w))
	headwater(w)
	assert(w.water_cells.size()==before)
	w.set_meta("fresh_water_channel_joins",joins)
	return joins
