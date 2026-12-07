extends "res://tools/qa_environment039.gd"
func fixture()->W:
	var w:=world()
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.duels.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=480
	return w
func settle(w:W,a:Dictionary,limit:int=2400)->bool:
	for i in range(limit):
		if a.has("rt_space"): w.Motor.advance_space(w,a)
		elif a.has("rt_walk"): w.Motor.advance_walk(w,a)
		elif a.get("underground",{}).has("motion"): w.Caves.advance(w,a)
		else: return true
	return false
func animal(w:W,species:String,p:Vector2i,sex:String="FEMALE")->Dictionary:
	var id:=w.spawn(species,p,sex,false,[],true)
	if id=="": return {}
	var a:Dictionary=w.animals[id]
	a.size_value=0.0; a.energy=100.0; a.hunger=5.0; a.thirst=5.0; a.activity="rest"
	return a
func terrain()->void:
	var w:=fixture(); var a:Dictionary={}; var rock:Dictionary={}; var dest:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="rock" or r.environment.has("ridge_tile"): continue
		for d in w.DIRS:
			var p:Vector2i=w.pos(r.cell)+d; var q:Vector2i=w.pos(r.cell)-d
			if not w.walkable(p) or not w.walkable(q): continue
			a=animal(w,"CATERPIE",p)
			if a.is_empty(): continue
			if w.Motor.queue_terrain(w,a,q,"rock_climb",r.id):
				rock=r; dest=q; break
			w.animals.erase(a.uid); a={}
		if not rock.is_empty(): break
	check(not rock.is_empty(),"actual legal rock crossing found")
	if not rock.is_empty():
		var high:=0.0
		for i in range(90):
			if not a.has("rt_space"): break
			w.Motor.advance_space(w,a); high=maxf(high,w.Motor.point3(w,a).z)
		check(a.has("rt_space") and high>0,"climbing has real intermediate altitude")
		var c:=clone(w)
		check(c!=null,"mid-climb snapshot reload")
		var energy:float=a.energy
		check(settle(w,a) and w.pos(a.cell)==dest and a.energy<energy,"climb reaches opposite ground with paid movement")
		if c!=null:
			var b:Dictionary=c.animals[a.uid]
			check(settle(c,b) and c.pos(b.cell)==dest and is_equal_approx(float(a.energy),float(b.energy)),"climb continuation deterministic")
	w=fixture(); a={}; dest=Vector2i(-1,-1)
	for p0 in w.banks:
		var p:Vector2i=p0
		for d in w.DIRS:
			for length in [2,3,4]:
				var q:Vector2i=p+d*length
				if not w.walkable(q): continue
				var probe:Dictionary={"species_id":"RATTATA","attached":""}
				if not w.Motor.swim_valid(w,probe,Vector3(p.x*32,p.y*32,0),Vector3(q.x*32,q.y*32,0),w.water_cells): continue
				a=animal(w,"RATTATA",p)
				if a.is_empty(): continue
				if w.Motor.queue_terrain(w,a,q,"swim"):
					dest=q; break
				w.animals.erase(a.uid); a={}
			if dest.x>=0: break
		if dest.x>=0: break
	check(dest.x>=0,"actual shallow water crossing found")
	if dest.x>=0:
		var wet:=false
		for i in range(180):
			if not a.has("rt_space"): break
			w.Motor.advance_space(w,a)
			var p:=w.Motor.point3(w,a); var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
			if w.Entities.water_depth(w,cell)==1: wet=true; break
		check(wet and a.has("rt_space"),"real swimmer position passes through water")
		var c:=clone(w)
		check(c!=null,"mid-water snapshot reload")
		check(settle(w,a) and w.pos(a.cell)==dest and a.energy<100.0,"water crossing lands on opposite bank")
		if c!=null: check(settle(c,c.animals[a.uid]) and c.pos(c.animals[a.uid].cell)==dest,"swim resumes after reload")
		var probe:Dictionary=a.duplicate(true); probe.species_id="CATERPIE"
		check(not w.Motor.swim_valid(w,probe,Vector3(0,0,0),Vector3(64,0,0),w.water_cells),"non-swimmer cannot use swim motor")
		var tested:=false
		for k in w.water_cells:
			var wet_cell:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
			var current:Vector2=w.Entities.water_current(w,wet_cell)
			if current.length()<0.1: continue
			var down:float=w.Motor.swim_speed(w,a,Vector2(wet_cell)*32,current.normalized())
			var up:float=w.Motor.swim_speed(w,a,Vector2(wet_cell)*32,-current.normalized())
			check(down>up,"real river current changes upstream and downstream speed")
			tested=true; break
		check(tested,"flowing water available in actual environment")
func materials()->void:
	var w:=fixture(); var c:Dictionary=w.caves["burrow:0001"]; var a:Dictionary={}; var source:Dictionary={}
	var portal:Vector2i=w.pos(c.portals[0].surface)
	for r in w.resources.values():
		if r.kind!="rock" or int(r.environment.products.stone)<1: continue
		for p in w.available_cells(r,false):
			if w.route(p,portal,false).is_empty() and p!=portal: continue
			a=animal(w,"RATTATA",p)
			if not a.is_empty(): a.size_value=0.5
			if not a.is_empty() and w.Materials.capacity(w,a,"stone")>=1:
				source=r; break
			if not a.is_empty(): w.animals.erase(a.uid)
			a={}
		if not source.is_empty(): break
	check(not a.is_empty(),"actual material source and carrier available")
	if a.is_empty(): return
	var original:int=source.environment.products.stone
	check(w.Materials.pick(w,a,source,"stone") and source.environment.products.stone==original-1,"pickup debits existing stone")
	check(not w.Materials.pick(w,a,source,"stone") and not w.Materials.deposit(w,a),"no repeated pickup or remote deposit")
	check(clone(w)!=null,"carried material state reload")
	for i in range(100):
		if w.pos(a.cell)==portal: break
		w.approach(a,{"id":"","goal":portal},"crawl")
		if not settle(w,a): break
	check(w.pos(a.cell)==portal and w.Caves.enter(w,a,c.id,0),"real walk then actual underground entrance")
	if not a.has("underground"): return
	c.owner=a.uid
	var target:=w.Rodents.room_goal(w,a,c,"storage")
	w.Caves.request_move(w,a,target)
	check(settle(w,a) and w.pos(a.underground.cell)==target,"actual underground path to storage")
	check(w.Materials.deposit(w,a) and int(c.get("materials",{}).get("stone",0))==1 and not a.has("material_carry"),"finite material transferred into same cave")
	check(w.Materials.withdraw(w,a,c,"stone") and c.materials.stone==0,"withdraw debits stored material")
	var tile:Dictionary=w.Caves.tile(c,target); tile.stability=70
	check(w.Materials.use_support(w,a,c) and tile.stability==85 and not a.has("material_carry") and w.totals.get("material_stone_used",0)==1,"actual material consumption repairs physical cave tile")
	check(source.environment.products.stone+int(c.materials.stone)+int(w.totals.material_stone_used)==original,"source storage and use conserved")
	var copy:=clone(w)
	check(copy!=null,"material storage and repair restore")
	if copy!=null:
		var state:Dictionary=w.snapshot(); state.caves[c.id].materials.stone=10000
		check(not copy.restore(state),"forged cave material capacity rejected")
		state=w.snapshot(); state.caves[c.id].materials.stone=1
		check(not copy.restore(state),"forged material within capacity rejected by conservation")
func nest_pair(w:W,r:Dictionary)->Array:
	var p:Vector2i=w.pos(r.cell)
	var a:=animal(w,"PIDGEY",p+Vector2i.LEFT,"FEMALE")
	var b:=animal(w,"PIDGEY",p+Vector2i.RIGHT,"MALE")
	if a.is_empty() or b.is_empty(): return []
	for v in [a,b]:
		v.age=3000; v.stage_age=3000; v.seed_eaten=30; v.social=5.0; v.stress=0.0; v.cleanliness=100.0
		for k in v.contest: v.contest[k]=200
		if not w.attach(v,r.id,0 if v.uid==a.uid else 1): settle(w,v)
	if a.attached!=r.id or b.attached!=r.id: return []
	return [a,b]
func nests()->void:
	var w:=fixture(); var r:Dictionary={}
	for t in w.resources.values():
		if t.kind!="tree" or not w.walkable(w.pos(t.cell)+Vector2i.LEFT) or not w.walkable(w.pos(t.cell)+Vector2i.RIGHT): continue
		t.environment.size=2.0; t.environment.variant=0; t.environment.age=1440*100; t.environment.geometry_age=t.environment.age; t.capacity=E.capacity(t); t.stock=t.capacity
		r=t; break
	check(not r.is_empty(),"large tree can support multiple independent nests")
	if r.is_empty(): return
	var pair:=nest_pair(w,r)
	check(pair.size()==2,"two adults physically reach outer branches")
	if pair.size()!=2: return
	var a:Dictionary=pair[0]; var b:Dictionary=pair[1]
	var planned:bool=w.Courtship.plan(w,a,b)
	check(planned and a.courtship.get("tree")==r.id,"real courtship reserves same tree")
	if not planned: return
	var prior:=int(w.totals.births)
	for i in range(16):
		w.minute+=5; w.Courtship.tick(w)
		if int(w.totals.births)>prior: break
	check(int(w.totals.births)==prior+1 and r.get("nest",{}).get("egg","")!="","first real nest construction and egg")
	if r.get("nest",{}).get("egg","")=="": return
	var first:String=r.nest.egg
	var first_slot:int=r.nest.slot
	# Independent initial condition for another pair. The first parents
	# leave the branch through normal detachment; no egg/material is injected.
	for v in [a,b]:
		w.detach(v)
		for p in [Vector2i(3,35),Vector2i(5,35),Vector2i(3,37),Vector2i(5,37)]:
			if w.SpatialMotion.landing_clear(w,v,p): v.cell=w.xy(p); break
	pair=nest_pair(w,r)
	check(pair.size()==2,"second unrelated pair reaches same tree while first egg remains")
	if pair.size()!=2: return
	a=pair[0]; b=pair[1]
	planned=w.Courtship.plan(w,a,b)
	check(planned and a.courtship.get("tree")==r.id,"second courtship selects tree with remaining real branch slots")
	if not planned: return
	for i in range(20):
		w.minute+=5; w.Courtship.tick(w)
		if int(w.totals.births)>prior+1: break
	var entries:Array=w.Nests.entries(r)
	check(entries.size()==2 and entries[0].egg==first and entries[1].egg!="" and entries[1].egg!=first and int(entries[1].slot)!=first_slot,"two distinct eggs and independent nest material records")
	check(clone(w)!=null,"two nest state restores")
	if entries.size()==2:
		var copy:=clone(w)
		var forged:Dictionary=w.snapshot()
		for n in forged.resources[r.id].extra_nests.values(): n.egg=first
		check(copy!=null and not copy.restore(forged),"duplicated egg across nests rejected")
		var total:int=int(w.totals.get("nest_leaf_used",0))+int(w.totals.get("nest_branch_used",0))
		check(int(entries[0].materials)+int(entries[1].materials)==total,"all nest materials paid by shared source")
	print("NESTS ",JSON.stringify(entries))
func _initialize()->void:
	terrain(); materials(); nests()
	print("ENV045_INTERACTIONS ",checks," failed=",failed)
	quit(1 if failed else 0)
