extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_surface_flow.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func _initialize():call_deferred("run")
func reference_basin(w,r:Dictionary)->void:
	var cells:Array=r.environment.get("basin_cells",[])
	if cells.is_empty() or r.stock<=0 or r.environment.get("water_medium")=="marine":return
	var units:=F.prepare(r);var start:=posmod(int(w.minute/60)*F.BUDGET,cells.size())
	var changes:Dictionary={};var moved:=0
	for offset in range(mini(F.BUDGET,cells.size())):
		var i:=posmod(start+offset,cells.size())
		if int(units[i])+int(changes.get(i,0))<=0:continue
		var p:Vector2i=w.pos(w.water_cells[cells[i]])
		if w.Entities.frozen_at(w,p):continue
		var hp:=F.bed(w,p)+float(units[i])*1.6;var j:=-1;var best:=hp
		for d:Vector2i in w.DIRS:
			var q:=p+d
			if not w.water_cells.has(w.key(q)) or w.Entities.frozen_at(w,q):continue
			var index:=F.slot(cells,w.key(q))
			if index<0:continue
			var h:=F.bed(w,q)+float(units[index])*1.6
			if h<best-0.5:best=h;j=index
		if j<0:continue
		var n:=F.transfer_amount(int(units[i])+int(changes.get(i,0)),int(units[j])+int(changes.get(j,0)),hp,best,F.VISCOSITY.water,64)
		if n<=0:continue
		changes[i]=int(changes.get(i,0))-n;changes[j]=int(changes.get(j,0))+n;moved+=n
		var downstream:Vector2i=w.pos(w.water_cells[cells[j]])
		if H.height(w,p)-H.height(w,downstream)>H.MAX_WALK_RISE:H.erosion_work(w,p,n)
	for i in changes:units[i]=int(units[i])+int(changes[i])
	r.environment.surface_allocation={"units":units,"reference":int(r.stock)}
	w.totals.surface_water_transferred=int(w.totals.get("surface_water_transferred",0))+moved
func run():
	var a=S.model("0,6");var b=S.model("0,6");var seed:int=S.Atlas.tile("0,6").seed
	a.setup(seed);b.setup(seed);a.minute=60;b.minute=60
	for r in a.Entities.Basins.rows(a):reference_basin(a,r);F.overflow(a,r)
	var ids:Array=[]
	for kind in ["puddle","lava"]:ids.append_array(a.resource_kind_index.get(kind,[]))
	ids.sort()
	for id in ids:
		if a.resources.has(id):F.parcel_step(a,a.resources[id])
	var changed:=H.commit_erosion(a)
	if changed>0 and a.totals.get("natural_entities_dec10",false):
		var sources:Array=[]
		for i in range(a.events.size()-1,-1,-1):
			var e:Dictionary=a.events[i]
			if e.minute!=a.minute:break
			if e.kind=="surface_eroded":sources.append(e.data)
			if sources.size()>=changed:break
		for e in sources:a.Entities.Next.deposit_sediment(a,a.pos(e.cell),int(e.sediment))
	var state:Dictionary={};var slices:=0;var peak:=0
	while true:
		var start:=Time.get_ticks_usec();var done:=F.advance_hourly(b,state)
		peak=maxi(peak,Time.get_ticks_usec()-start);slices+=1
		if done:break
		if slices>20000:quit(2);return
	var same:bool=a.resources==b.resources and a.totals==b.totals and a.events==b.events and a.soil==b.soil and H.grid(a)==H.grid(b)
	var conserved:bool=b.Entities.Basins.conserved(b,b.resources,b.animals,b.caves,b.totals,b.water_cells)
	print("SURFACE_SLICE same=",same," conserved=",conserved," slices=",slices," peak_us=",peak)
	quit(int(not (same and conserved and slices>1)))
