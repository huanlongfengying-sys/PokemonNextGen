extends "res://tools/qa_environment045_interactions.gd"
func first(w:W,kind:String)->Dictionary:
	for r in w.resources.values():
		if r.kind==kind: return r
	return {}
func near_actor(w:W,r:Dictionary,species:String)->Dictionary:
	for d in w.DIRS:
		var p:Vector2i=w.pos(r.cell)+d
		if not w.walkable(p): continue
		var a:=animal(w,species,p)
		if not a.is_empty() and w.pos(a.cell)==p:
			a.size_value=0.5
			return a
		if not a.is_empty(): w.animals.erase(a.uid)
	return {}
func audit(w:W)->bool:
	return w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil)
func test_generation()->void:
	var w:=world()
	var counts:Dictionary={}
	var legal:=true
	for r in w.resources.values():
		if r.kind not in w.Entities.More.KINDS: continue
		counts[r.kind]=int(counts.get(r.kind,0))+1
		var p:=w.pos(r.cell)
		if w.Caves.near_portal(w,p,2) or (w.water_cells.has(w.key(p))!=(r.kind=="aquatic")):
			print("ILLEGAL_HABITAT_SITE ",r.id," portal=",w.Caves.near_portal(w,p,2)," wet=",w.water_cells.has(w.key(p)))
			legal=false
		if r.kind in w.Entities.More.SOLID and w.walkable(p):
			print("ILLEGAL_HABITAT_COLLISION ",r.id," resource_at=",w.resource_at(p))
			legal=false
	check(counts.size()==8 and counts.values().all(func(n):return n>0),"all eight real types generated")
	check(legal and audit(w),"generation respects water, cave and collision rules")
	var n:=w.resources.size()
	w.Entities.More.install(w)
	check(w.resources.size()==n,"one-time generation cannot duplicate stock")
	var copy:=clone(w)
	check(copy!=null and copy.resources.size()==n,"whole-world resource roundtrip")
	if copy!=null:
		var s:Dictionary=w.snapshot()
		var r:=first(w,"ore")
		s.resources[r.id].stock-=1
		check(not copy.restore(s),"forged resource within capacity rejected by balance")
		s=w.snapshot(); s.totals.erase("habitats049")
		check(not copy.restore(s),"missing install marker with resources rejected")
	print("HABITAT_COUNTS ",counts)
func test_food()->void:
	var w:=fixture()
	for spec in [["fungus","RATTATA"],["moss","CATERPIE"],["spring","RATTATA"]]:
		var r:=first(w,spec[0])
		var a:=near_actor(w,r,spec[1])
		check(not a.is_empty(),spec[0]+" has an actual adjacent actor")
		if a.is_empty(): continue
		a.hunger=50.0; a.thirst=50.0
		var before:int=r.stock
		var action:="drink" if r.kind=="spring" else "eat"
		check(w.Entities.More.work(w,a,r,action) and r.stock<before and (a.thirst<50.0 if action=="drink" else a.hunger<50.0),spec[0]+" physical consumption debits stock and changes real need")
		var receipt:Dictionary=w.events.back()
		check(receipt.kind==a.activity and receipt.uid==a.uid and receipt.data.get("source_kind","")==r.kind and int(receipt.data.get("amount",0))==before-r.stock and int(receipt.data.get("presentation_serial",0))>0,spec[0]+" canonical paid animation receipt matches source debit")
		var serial:int=int(w.totals.get("presentation_serial",0))
		check(not w.Entities.More.work(w,a,r,action),spec[0]+" same tick duplicate blocked")
		check(int(w.totals.get("presentation_serial",0))==serial,spec[0]+" blocked debit cannot emit a second animation receipt")
		w.minute+=5
	check(audit(w) and clone(w)!=null,"all food/drink transactions and needs restore")
func test_decay()->void:
	var w:=fixture()
	var r:=first(w,"fungus"); var log:Dictionary=w.resources[r.host]
	var a:=near_actor(w,r,"RATTATA")
	if a.is_empty(): check(false,"fungal fixture"); return
	a.hunger=50.0
	w.Entities.More.work(w,a,r,"eat")
	var before:int=r.stock; var wood:int=log.stock
	var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell)); soil.moisture=90
	w.minute=720; w.Entities.More.hourly(w)
	check(r.stock==before+1 and log.stock==wood-1,"fungal growth actually consumes host wood")
	var old:int=log.stock; var root:Dictionary=w.Entities.soil_at(w,w.pos(log.cell)); root.fertility=30
	w.minute=1440; w.Entities.More.hourly(w)
	check(log.stock<old and root.fertility>=32,"dead wood decays into actual substrate fertility")
	var ore:=first(w,"ore"); var mineral:int=ore.stock
	for hour in range(1,73):
		w.minute=1440+hour*60
		w.Entities.More.hourly(w)
	check(ore.stock==mineral,"mineral vein never regenerates")
	var spawned:=false
	for e in w.events:
		if e.kind=="habitat_propagated": spawned=true; break
	check(spawned,"actual plant propagation creates paid new resource")
	check(audit(w) and clone(w)!=null,"decomposition and propagation stock ledger restores")
func test_materials()->void:
	for kind in ["log","ore","vine","reed"]:
		var w:=fixture(); var r:=first(w,kind)
		var a:=near_actor(w,r,"RATICATE")
		check(not a.is_empty(),kind+" reachable from real ground")
		if a.is_empty(): continue
		var initial:int=r.stock; var material:String=w.Entities.More.material_kind(r)
		check(w.Materials.pick(w,a,r,material) and r.stock==initial-1 and a.material_carry.source==r.id and a.material_carry.kind==material,kind+" uses original material packet owner")
		check(not w.Materials.pick(w,a,r,material) and not w.Materials.deposit(w,a),kind+" no duplicate pickup or remote deposit")
		check(audit(w) and clone(w)!=null,kind+" carried packet and source balance restore")
func test_climb()->void:
	var w:=fixture()
	var found:=false
	for r in w.resources.values():
		if r.kind!="vine": continue
		for d in w.DIRS:
			var p:Vector2i=w.pos(r.cell)+d; var q:Vector2i=w.pos(r.cell)-d
			if not w.walkable(p) or not w.walkable(q): continue
			var a:=animal(w,"CATERPIE",p)
			if a.is_empty(): continue
			if w.Motor.queue_terrain(w,a,q,"rock_climb",r.id):
				found=true
				var height:=0.0
				for i in range(240):
					if not a.has("rt_space"): break
					w.Motor.advance_space(w,a); height=maxf(height,w.Motor.point3(w,a).z)
					if height>0.1: break
				check(height>0 and clone(w)!=null,"vine climbs in true 3D and saves during movement")
				check(settle(w,a) and w.pos(a.cell)==q and a.energy<100.0,"vine climb crosses actual obstacle at paid cost")
				break
			w.animals.erase(a.uid)
		if found: break
	check(found,"legal vine climbing route exists")
func test_water()->void:
	var w:=fixture(); var found:=false
	for r in w.resources.values():
		if r.kind!="aquatic": continue
		var p:=w.pos(r.cell)
		for d in w.DIRS:
			var shore:=p+d
			if not w.walkable(shore): continue
			for length in range(2,9):
				var end:Vector2i=shore-d*length
				if not w.walkable(end): continue
				var a:=animal(w,"RATICATE",shore)
				if a.is_empty(): continue
				a.hunger=32.0
				if not w.Motor.queue_terrain(w,a,end,"swim"):
					w.animals.erase(a.uid); continue
				found=true; var prior:int=r.stock
				check(not w.Entities.More.water_contact(w,a,Vector3(p.x*32,p.y*32,0)),"remote aquatic pickup rejected")
				check(settle(w,a,4800) and w.pos(a.cell)==end and r.stock<prior,"actual swimmer takes aquatic food along route")
				check(audit(w) and clone(w)!=null,"aquatic consumption restores")
				break
			if found: break
		if found: break
	check(found,"aquatic resource is reachable by actual water route")
	w=fixture()
	var pond:Dictionary=w.resources["water:pond"]
	pond.stock-=20
	var old:int=pond.stock
	var flow:=int(w.totals.get("water_growth",0))
	w.minute=540; w.Entities.More.hourly(w)
	check(pond.stock>old and pond.stock-old==int(w.totals.water_growth)-flow,"spring transfers finite stock into original water body")
	check(audit(w),"spring water ledger exact")
func _initialize()->void:
	test_generation(); test_food(); test_decay(); test_materials(); test_climb(); test_water()
	print("ENV049 ",checks," failed=",failed)
	quit(1 if failed else 0)
