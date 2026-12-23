extends RefCounted
## One gravity/head transfer rule for surface liquids. The existing
## basin/ground resource rows own every unit; no parallel world clock.
## Like SpringSoil (fluid2d_demo MIT), debit and credit are paired.
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const BUDGET:=192
const VISCOSITY={"water":4,"puddle":4,"lava":1}
const THICKNESS={"water":1.6,"puddle":1.6,"lava":0.4}
const SPILL_BUDGET:=4
static func transfer_amount(source:int,target:int,head:float,other:float,rate:int,capacity:int)->int:
	if head<=other+0.5:return 0
	return maxi(0,mini(mini(source,capacity-target),mini(rate,maxi(1,floori((head-other)/2.0)))))
static func bed(w,p:Vector2i,base:PackedByteArray=PackedByteArray(),edits:Dictionary={})->float:
	var depth:=1
	if w.DIRS.all(func(d):return w.water_cells.has(w.key(p+d))):
		depth=2
		if w.DIRS.all(func(d):return w.water_cells.has(w.key(p+d*2))):depth=3
	return float(H.height(w,p) if base.is_empty() else H.read_height(w,p,base,edits))-float(depth)*8.0
static func slot(cells:Array,k:String)->int:
	var i:=cells.bsearch(k)
	return i if i<cells.size() and cells[i]==k else -1
static func amount(w,r:Dictionary,p:Vector2i)->float:
	var cells:Array=r.get("environment",{}).get("basin_cells",[])
	var allocation:Dictionary=r.get("environment",{}).get("surface_allocation",{})
	if cells.is_empty() or r.stock<=0:return 0.0
	var values:Array=allocation.get("units",[])
	var reference:int=int(allocation.get("reference",0))
	if values.size()!=cells.size() or reference<=0:return float(r.stock)/float(cells.size())
	var i:=slot(cells,w.key(p))
	return 0.0 if i<0 else float(values[i])*float(r.stock)/float(reference)
static func head(w,r:Dictionary,p:Vector2i,base:PackedByteArray=PackedByteArray(),edits:Dictionary={},units:float=-1.0)->float:
	return bed(w,p,base,edits)+(amount(w,r,p) if units<0 else units)*THICKNESS.water
static func prepare(r:Dictionary)->Array:
	var cells:Array=r.environment.get("basin_cells",[])
	if cells.is_empty():return []
	var old:Dictionary=r.environment.get("surface_allocation",{})
	var values:Array=old.get("units",[])
	var reference:int=int(old.get("reference",0))
	var stock:int=int(r.stock)
	if values.size()==cells.size() and reference==stock:return values
	var out:Array=[];out.resize(cells.size())
	# Reapportion the authoritative aggregate after the existing drink,
	# rain, seep or evaporation transaction, with exact integer remainder.
	var prefix:=0;var assigned:=0
	for i in range(cells.size()):
		prefix+=int(values[i]) if values.size()==cells.size() and reference>0 else 1
		var total:int=reference if values.size()==cells.size() and reference>0 else cells.size()
		var upto:=floori(float(prefix)*float(stock)/float(total))
		out[i]=upto-assigned;assigned=upto
	r.environment.surface_allocation={"units":out,"reference":stock}
	return out
static func downhill(w,r:Dictionary,p:Vector2i,base:PackedByteArray=PackedByteArray(),edits:Dictionary={})->Vector2i:
	var units:=amount(w,r,p)
	if units<=0:return Vector2i.ZERO
	if base.is_empty() and H.enabled(w):
		base=H.base_grid(w);edits=w.totals.get("surface_height_edits",{})
	var best:=head(w,r,p,base,edits,units)
	var direction:=Vector2i.ZERO
	for d:Vector2i in w.DIRS:
		var q:=p+d
		if not w.water_cells.has(w.key(q)) or w.Entities.frozen_at(w,q) or w.Entities.Basins.id_at(w,q)!=r.id:continue
		var h:=head(w,r,q,base,edits)
		if h<best-0.5:best=h;direction=d
	return direction
static func basin_step(w,r:Dictionary)->int:
	var state:Dictionary={}
	while not basin_slice(w,r,state):pass
	return int(state.get("moved",0))
# Basin settlement is an atomic, ordered transaction. Height and
# ice do not change until its later erosion/overflow phase. Evaluate
# each physical cell once per transaction, not once per incoming edge.
static func basin_sample(w,p:Vector2i,samples:Dictionary)->Vector2:
	if not samples.has(p):
		samples[p]=Vector2(bed(w,p),1.0 if w.Entities.frozen_at(w,p) else 0.0)
	return samples[p]
static func basin_slice(w,r:Dictionary,state:Dictionary)->bool:
	var cells:Array=r.environment.get("basin_cells",[])
	if cells.is_empty() or r.stock<=0 or r.environment.get("water_medium")=="marine":return true
	if state.is_empty():state.merge({"units":prepare(r),"start":posmod(int(w.minute/60)*BUDGET,cells.size()),"cursor":0,"changes":{},"moved":0})
	var indexed:bool=w.get_meta("exact_basin_samples",true)
	if indexed and not state.has("samples"):state.samples={}
	var samples:Dictionary=state.get("samples",{})
	var units:Array=state.units
	var start:int=state.start
	var changes:Dictionary=state.changes;var moved:int=state.moved
	var end:=mini(int(state.cursor)+24,mini(BUDGET,cells.size()))
	for offset in range(int(state.cursor),end):
		var i:=posmod(start+offset,cells.size())
		if int(units[i])+int(changes.get(i,0))<=0:continue
		var p:Vector2i=w.pos(w.water_cells[cells[i]])
		var sample:=basin_sample(w,p,samples) if indexed else Vector2(bed(w,p),1.0 if w.Entities.frozen_at(w,p) else 0.0)
		if sample.y>0.0:continue
		var hp:=sample.x+float(units[i])*1.6
		var j:=-1;var best:=hp
		for d:Vector2i in w.DIRS:
			var q:=p+d
			var key:String=w.key(q)
			if not w.water_cells.has(key):continue
			var index:=slot(cells,key)
			if index<0:continue
			var neighbor:=basin_sample(w,q,samples) if indexed else Vector2(bed(w,q),1.0 if w.Entities.frozen_at(w,q) else 0.0)
			if neighbor.y>0.0:continue
			var h:=neighbor.x+float(units[index])*1.6
			if h<best-0.5:best=h;j=index
		if j<0:continue
		var n:=transfer_amount(int(units[i])+int(changes.get(i,0)),int(units[j])+int(changes.get(j,0)),hp,best,VISCOSITY.water,64)
		if n<=0:continue
		changes[i]=int(changes.get(i,0))-n
		changes[j]=int(changes.get(j,0))+n
		moved+=n
		var downstream:Vector2i=w.pos(w.water_cells[cells[j]])
		if H.height(w,p)-H.height(w,downstream)>H.MAX_WALK_RISE:H.erosion_work(w,p,n)
	state.cursor=end;state.moved=moved
	if end<mini(BUDGET,cells.size()):return false
	for i in changes:units[i]=int(units[i])+int(changes[i])
	r.environment.surface_allocation={"units":units,"reference":int(r.stock)}
	w.totals.surface_water_transferred=int(w.totals.get("surface_water_transferred",0))+moved
	return true
static func parcel_head(w,r:Dictionary,p:Vector2i)->float:
	return float(H.height(w,p))+float(r.stock)*float(THICKNESS[r.kind])
static func parcel_at(w,p:Vector2i,kind:String)->Dictionary:
	var r:Dictionary=w.resources.get(w.resource_at(p),{})
	if r.get("kind")==kind:return r
	if not dry_cell(w,p) or w.resource_kind_index.get(kind,[]).size()>=w.Entities.Next.LIMITS[kind]:return {}
	return w.Entities.Next.insert(w,kind,p,"",0)
## Basin to exposed land. The aggregate and exact local allocation pay
## the same receipt, and the existing puddle row owns the receiving stock.
static func spill(w,r:Dictionary,p:Vector2i,q:Vector2i)->int:
	if r.kind!="water" or r.environment.get("water_medium")=="marine" or r.stock<=0 or w.Entities.frozen_at(w,p):return 0
	var units:=prepare(r)
	var i:=slot(r.environment.get("basin_cells",[]),w.key(p))
	if i<0 or int(units[i])<=0 or w.distance(p,q)!=1 or not w.inside(q) or w.water_cells.has(w.key(q)):return 0
	var other:Dictionary=w.resources.get(w.resource_at(q),{})
	if not other.is_empty() and other.kind!="puddle":return 0
	if w.Entities.Next.frozen_puddle(w,other):return 0
	var stock:int=int(other.get("stock",0))
	var target_head:=float(H.height(w,q))+float(stock)*THICKNESS.puddle
	var source_head:=bed(w,p)+float(units[i])*THICKNESS.water
	var n:=transfer_amount(int(units[i]),stock,source_head,target_head,VISCOSITY.water,w.Entities.Next.CAP.puddle)
	if n<=0:return 0
	var puddle:=parcel_at(w,q,"puddle")
	if puddle.is_empty():return 0
	units[i]=int(units[i])-n;r.stock-=n;r.environment.surface_allocation.reference=int(r.stock)
	puddle.stock+=n;w.Entities.Next.log_flow(w,"puddle","grown",n)
	w.totals.surface_water_spilled=int(w.totals.get("surface_water_spilled",0))+n
	w.event("surface_spill","",{"from":w.xy(p),"to":w.xy(q),"amount":n})
	if H.height(w,p)>H.height(w,q):H.erosion_work(w,p,n)
	return n
static func overflow(w,r:Dictionary)->int:
	var cells:Array=r.environment.get("basin_cells",[])
	if cells.is_empty() or r.stock<=0 or r.environment.get("water_medium")=="marine":return 0
	var moved:=0;var edges:=0
	var start:int=posmod(int(w.minute/60)*BUDGET,cells.size())
	for offset in range(mini(BUDGET,cells.size())):
		if edges>=SPILL_BUDGET:break
		var p:Vector2i=w.pos(w.water_cells[cells[posmod(start+offset,cells.size())]])
		for d:Vector2i in w.DIRS:
			if w.water_cells.has(w.key(p+d)):continue
			var n:=spill(w,r,p,p+d)
			if n>0:moved+=n;edges+=1;break
	return moved
static func return_water(w,r:Dictionary,basin:Dictionary,p:Vector2i,q:Vector2i)->int:
	if basin.is_empty() or basin.environment.get("water_medium")=="marine" or w.Entities.frozen_at(w,q):return 0
	var units:=prepare(basin);var i:=slot(basin.environment.get("basin_cells",[]),w.key(q))
	if i<0:return 0
	var capacity:=mini(64,int(units[i])+int(basin.capacity)-int(basin.stock))
	var n:=transfer_amount(int(r.stock),int(units[i]),parcel_head(w,r,p),bed(w,q)+float(units[i])*THICKNESS.water,VISCOSITY.water,capacity)
	if n<=0:return 0
	r.stock-=n;units[i]=int(units[i])+n;basin.stock+=n;basin.environment.surface_allocation.reference=int(basin.stock)
	w.Entities.Next.log_flow(w,"puddle","used",n)
	w.totals.surface_water_returned=int(w.totals.get("surface_water_returned",0))+n
	return n
static func valid_allocation(w,r:Dictionary)->bool:
	var raw:Variant=r.get("environment",{}).get("surface_allocation",null)
	if raw==null:return true
	if r.kind!="water" or not raw is Dictionary:return false
	var cells:Array=r.environment.get("basin_cells",[])
	var units:Variant=raw.get("units")
	var reference:Variant=raw.get("reference")
	if not units is Array or units.size()!=cells.size() or not w.Combat.integral(reference) or reference<0 or reference>r.capacity:return false
	var total:=0
	for n in units:
		if not w.Combat.integral(n) or n<0:return false
		total+=int(n)
	return total==int(reference)
static func dry_cell(w,p:Vector2i)->bool:
	return w.inside(p) and not w.water_cells.has(w.key(p)) and w.walkable(p) and w.resource_at(p)=="" and not w.Caves.near_portal(w,p,2)
static func react(w,lava:Dictionary,water:Dictionary,p:Vector2i)->int:
	var n:=mini(4,mini(int(lava.stock),int(water.stock)))
	var units:Array=[]
	var i:=-1
	if water.kind=="water":
		units=prepare(water)
		i=slot(water.environment.get("basin_cells",[]),w.key(p))
		if i<0:return 0
		n=mini(n,int(units[i]))
	if n<=0:return 0
	lava.stock-=n;water.stock-=n
	w.Entities.Next.log_flow(w,"lava","converted",n)
	if water.kind=="water":
		units[i]=int(units[i])-n
		water.environment.surface_allocation.reference=int(water.stock)
		w.totals.water_evaporated_by_heat=int(w.totals.get("water_evaporated_by_heat",0))+n
	else:
		w.Entities.Next.log_flow(w,"puddle","used",n)
		w.totals.puddle_evaporated=int(w.totals.get("puddle_evaporated",0))+n
	lava.environment.products.stone+=n
	if lava.stock==0:lava.environment.health=0.0
	var heat:=n*8
	w.AmbientTransport.advance(w)
	w.AmbientTransport.add_node(w,w.AmbientTransport.air_key(w,p),"heat",heat)
	w.totals.ambient_heat_input=int(w.totals.get("ambient_heat_input",0))+heat
	w.ambient_minute=w.minute
	w.event("surface_phase_change","",{"cell":w.xy(p),"material":"steam","amount":n,"stone":n})
	return n
static func parcel_step(w,r:Dictionary)->bool:
	if r.stock<=0:return false
	if w.Entities.Next.frozen_puddle(w,r):return false
	var p:Vector2i=w.pos(r.cell)
	var h:=parcel_head(w,r,p)
	var best:=h;var dest:=p;var target:Dictionary={}
	for d:Vector2i in w.DIRS:
		var q:=p+d
		if not w.inside(q):continue
		var water:Dictionary=w.Entities.Basins.at(w,q) if w.water_cells.has(w.key(q)) and w.Entities.liquid_at(w,q) else {}
		var other:Dictionary=w.resources.get(w.resource_at(q),{})
		if r.kind=="puddle" and not water.is_empty() and return_water(w,r,water,p,q)>0:return true
		if r.kind=="lava" and not water.is_empty() and water.stock>0 and float(H.height(w,q))<=h:
			if react(w,r,water,q)>0:return false
		if r.kind=="lava" and other.get("kind")=="puddle" and other.stock>0 and float(H.height(w,q))<=h:
			react(w,r,other,q);return false
		if r.kind=="puddle" and other.get("kind")=="lava" and other.stock>0 and float(H.height(w,q))<=h:
			react(w,other,r,q);return false
		if other.get("kind")==r.kind and int(other.stock)<int(other.capacity) and not w.Entities.Next.frozen_puddle(w,other):
			var next:=parcel_head(w,other,q)
			if next<best-0.5:dest=q;best=next;target=other
		elif dry_cell(w,q) and float(H.height(w,q))<best-0.5:
			dest=q;best=float(H.height(w,q));target={}
	if dest==p:return false
	if target.is_empty():
		if H.height(w,dest)>H.height(w,p):return false
		target=parcel_at(w,dest,r.kind)
	if target.is_empty():return false
	var n:=transfer_amount(int(r.stock),int(target.stock),h,best,VISCOSITY[r.kind],int(target.capacity))
	if n<=0:return false
	r.stock-=n;target.stock+=n
	if r.kind=="lava":
		if r.stock==0:r.environment.health=0.0
		if target.stock>0:target.environment.health=100.0
	if H.height(w,p)>H.height(w,dest):H.erosion_work(w,p,n)
	w.event("surface_transfer","",{"from":w.xy(p),"to":w.xy(dest),"material":r.kind,"amount":n})
	return true
static func hourly(w)->void:
	var state:Dictionary={}
	while not advance_hourly(w,state):pass
static func advance_hourly(w,state:Dictionary)->bool:
	if not H.enabled(w):return true
	if state.is_empty():state.merge({"phase":0,"rows":w.Entities.Basins.rows(w),"cursor":0,"basin":{}})
	if state.phase==0:
		if int(state.cursor)<state.rows.size():
			var r:Dictionary=state.rows[int(state.cursor)]
			if not basin_slice(w,r,state.basin):return false
			state.phase=1;return false
		var ids:Array=[]
		for kind in ["puddle","lava"]:ids.append_array(w.resource_kind_index.get(kind,[]))
		ids.sort();state.rows=ids;state.cursor=0;state.phase=2
		return false
	if state.phase==1:
		overflow(w,state.rows[int(state.cursor)])
		state.cursor+=1;state.basin={};state.phase=0;return false
	if state.phase==2:
		if int(state.cursor)<state.rows.size():
			var id:String=state.rows[int(state.cursor)];state.cursor+=1
			if w.resources.has(id):parcel_step(w,w.resources[id])
			return false
		state.phase=3
	if state.phase==4:return true
	var changed:=H.commit_erosion(w)
	if changed>0 and w.totals.get("natural_entities_dec10",false):
		# Take only the newly committed erosion receipts. Never duplicate
		# sediment or generate mineral mass simply because water is present.
		var sources:Array=[]
		for i in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[i]
			if e.minute!=w.minute:break
			if e.kind=="surface_eroded":sources.append(e.data)
			if sources.size()>=changed:break
		for e in sources:w.Entities.Next.deposit_sediment(w,w.pos(e.cell),int(e.sediment))
	state.phase=4;return true
