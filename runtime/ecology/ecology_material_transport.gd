extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## A finite physical packet on the existing individual, never an extra bag
## or a second source stock. Source/destination transfers are atomic.
const MASS={"branch":0.08,"wood":0.25,"stone":0.15}
const LIMIT:=12
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
static func capacity(w,a:Dictionary,kind:String)->int:
	if not MASS.has(kind): return 0
	return mini(3,floori(float(w.individual.stats(a).ATTACK)*pow(w.Profiles.Size.scale(a),2.0)*0.025/float(MASS[kind])))
static func free_hands(w,a:Dictionary)->bool:
	if not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or not a.alive or a.is_egg or a.hp<=0 or a.has("bird_carry") or a.has("cave_food") or a.has("meat_carry") or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty() or w.duel_of(a.uid)!="": return false
	# Only loose leaves use the resource-side carrier field. Their
	# moving cell need not match the static section where they spawned.
	for id in w.resource_kind_index.get("leaf",[]) if w.kanto_test_profile else w.resources:
		if w.resources.get(id,{}).get("carrier","")==a.uid:return false
	return true
static func source_stock(w,r:Dictionary,kind:String)->int:
	if r.get("kind")=="lava" and r.stock==0 and kind=="stone":return int(r.environment.products.stone)
	if r.get("kind") in w.Entities.Next.KINDS:
		return int(r.stock) if w.Entities.Next.material_kind(r)==kind else 0
	if r.get("kind") in w.Entities.More.KINDS:
		return int(r.stock) if w.Entities.More.material_kind(r)==kind else 0
	return int(r.get("environment",{}).get("products",{}).get(kind,0))
static func pick(w,a:Dictionary,r:Dictionary,kind:String,amount:int=1)->bool:
	if not w.environment_enabled or not w.Profiles.rodent(a) or not free_hands(w,a) or a.has("material_carry") or amount<=0 or amount>capacity(w,a,kind) or not r.has("environment") or not w.Entities.reachable(w,a,r) or a.energy<15: return false
	if w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.01: return false
	if r.kind in w.Entities.Next.KINDS:
		if not w.Entities.Next.take_material(w,a,r,kind,amount): return false
	elif r.kind in w.Entities.More.KINDS:
		if not w.Entities.More.take_material(w,a,r,kind,amount): return false
	else:
		if int(r.environment.products.get(kind,0))<amount: return false
		r.environment.products[kind]-=amount
	a.erase("material_job")
	a.material_carry={"kind":kind,"amount":amount,"source":r.id,"picked":w.minute}
	var ledger:="material_"+kind+"_picked"
	w.totals[ledger]=int(w.totals.get(ledger,0))+amount
	NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-0.5))
	a.activity="leaf_carry"
	w.event("material_picked",a.uid,a.material_carry.duplicate(true))
	return true
static func deposit(w,a:Dictionary)->bool:
	var pack:Dictionary=a.get("material_carry",{}); var u:Dictionary=a.get("underground",{})
	if pack.is_empty() or u.is_empty() or u.has("motion") or u.has("local_point") or not free_hands(w,a): return false
	var c:Dictionary=w.caves.get(u.cave,{})
	if c.is_empty() or w.Caves.tile(c,w.pos(u.cell)).get("room")!="storage": return false
	if not c.has("materials"): c.materials={}
	var old:int=int(c.materials.get(pack.kind,0))
	if old+int(pack.amount)>LIMIT: return false
	c.materials[pack.kind]=old+int(pack.amount)
	a.erase("material_carry")
	w.event("material_stored",a.uid,{"cave":c.id,"kind":pack.kind,"amount":pack.amount,"source":pack.source})
	return true
static func use_support(w,a:Dictionary,c:Dictionary)->bool:
	if not free_hands(w,a) or not w.caves.has(c.id) or not is_same(w.caves[c.id],c) or not w.Profiles.rodent(a) or a.energy<25 or a.hunger>=35 or a.thirst>=40 or c.owner!=a.uid or a.get("underground",{}).get("cave","")!=c.id or a.underground.has("motion") or a.underground.has("local_point"): return false
	var t:Dictionary=w.Caves.tile(c,w.pos(a.underground.cell))
	# Carrying a real stored support to the worksite is a separate trip.
	var pack:Dictionary=a.get("material_carry",{})
	if pack.is_empty() or pack.get("source")!=c.id or int(t.get("stability",100))>=90: return false
	if pack.kind not in ["wood","stone","branch"]: return false
	t.stability=mini(100,int(t.stability)+15)
	pack.amount-=1
	if pack.amount==0: a.erase("material_carry")
	NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-1.0)); a.activity="burrow_dig"
	var ledger:="material_"+str(pack.kind)+"_used"
	w.totals[ledger]=int(w.totals.get(ledger,0))+1
	w.event("material_support_used",a.uid,{"cave":c.id,"kind":pack.kind,"cell":a.underground.cell.duplicate(),"stability":t.stability})
	return true
static func withdraw(w,a:Dictionary,c:Dictionary,kind:String)->bool:
	if not free_hands(w,a) or not w.caves.has(c.id) or not is_same(w.caves[c.id],c) or a.has("material_carry") or not MASS.has(kind) or capacity(w,a,kind)<1 or a.get("underground",{}).get("cave","")!=c.id or a.underground.has("motion") or a.underground.has("local_point") or w.Caves.tile(c,w.pos(a.underground.cell)).get("room")!="storage" or int(c.get("materials",{}).get(kind,0))<1: return false
	c.materials[kind]-=1
	a.material_carry={"kind":kind,"amount":1,"source":c.id,"picked":w.minute}
	w.event("material_withdrawn",a.uid,a.material_carry.duplicate(true))
	return true
static func lose(w,a:Dictionary,reason:String)->void:
	var pack:Dictionary=a.get("material_carry",{})
	if pack.is_empty(): return
	var key:="material_"+str(pack.kind)+"_lost"
	w.totals[key]=int(w.totals.get(key,0))+int(pack.amount)
	a.erase("material_carry")
	w.event("material_lost",a.uid,{"kind":pack.kind,"amount":pack.amount,"reason":reason})
## Adapted from Survival Core Lite Inventory.add, MIT c4dc0238ef80bfe2efc68b9e992bb00da57ddc0b.
## Add as many as fit; the existing physical packet and cave store are the only owners.
static func pickup_for_home(w,a:Dictionary,r:Dictionary,kind:String,c:Dictionary)->bool:
	if not w.caves.has(c.id) or not is_same(w.caves[c.id],c) or c.owner!=a.uid: return false
	var have:int=int(c.get("materials",{}).get(kind,0))
	var room:int=mini(capacity(w,a,kind),maxi(0,3-have))
	var added:int=mini(source_stock(w,r,kind),room)
	return added>0 and pick(w,a,r,kind,added)
static func surface_tick(w,a:Dictionary,home:String)->bool:
	if not w.environment_enabled or not w.caves.has(home): return false
	if a.has("material_carry"):
		return w.Rodents.approach_home(w,a,home)
	if a.has("material_job"):
		var job:Dictionary=a.material_job
		var r:Dictionary=w.resources.get(job.id,{})
		if w.minute>int(job.until) or a.energy<45 or a.hunger>=35 or a.thirst>=40 or not free_hands(w,a) or r.is_empty() or source_stock(w,r,job.kind)<1:
			a.erase("material_job"); return false
		var p:Vector2i=w.pos(job.goal)
		if w.pos(a.cell)==p:
			a.erase("material_job")
			return pickup_for_home(w,a,r,job.kind,w.caves[home])
		w.approach(a,{"id":"","goal":p},"crawl")
		return true
	if w.minute%60!=0 or a.energy<70 or a.hunger>=25 or a.thirst>=30 or a.sleep_pressure>=50 or not free_hands(w,a) or not w.Rodents.child_for(w,a).is_empty(): return false
	var c:Dictionary=w.caves[home]
	if not c.tiles.values().any(func(t):return t.room=="storage") or c.owner!=a.uid: return false
	var best:Dictionary={}; var cost:=7
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if w.spatial_motion_enabled: blocked.merge(w.SpatialMotion.ground_mask(w,a),true)
	var distances:=Reach.distances(w,w.pos(a.cell),6,blocked)
	for r in w.resources.values():
		if not r.has("environment"): continue
		for kind in MASS:
			if int(c.get("materials",{}).get(kind,0))>=3 or source_stock(w,r,kind)<1 or capacity(w,a,kind)<1: continue
			for p in w.available_cells(r,false):
				if not distances.has(p) or p==w.player_obstacle: continue
				var n:int=distances[p]
				if n>=cost: continue
				best={"id":r.id,"goal":p,"kind":kind}; cost=n
	if best.is_empty(): return false
	a.material_job={"id":best.id,"goal":w.xy(best.goal),"kind":best.kind,"until":w.minute+60}
	if w.approach(a,{"id":"","goal":best.goal},"crawl"):
		a.erase("material_job")
		return pickup_for_home(w,a,w.resources[best.id],best.kind,c)
	return true
static func underground_tick(w,a:Dictionary,c:Dictionary)->bool:
	var pack:Dictionary=a.get("material_carry",{})
	if pack.is_empty():
		if c.owner!=a.uid or a.energy<65 or a.hunger>=25 or a.thirst>=30 or c.get("materials",{}).values().all(func(n):return n<=0): return false
		var weak:=false
		for t in c.tiles.values():
			if int(t.stability)<85: weak=true; break
		if not weak: return false
		for kind in MASS:
			if withdraw(w,a,c,kind): return true
		return w.Rodents.go_room(w,a,c,"storage")
	if use_support(w,a,c): return true
	if pack.source==c.id:
		var here:Vector2i=w.pos(a.underground.cell)
		var best:Array=[]
		for k in c.tiles:
			if int(c.tiles[k].stability)>=85: continue
			var route:Array=w.Caves.path(c,here,w.Caves.point(k),w.Caves.required_width(a),w.Caves.blocked(w,c.id,a.uid))
			if not route.is_empty() and (best.is_empty() or route.size()<best.size()): best=route
		if best.size()>1 and a.energy>=25 and a.hunger<35 and a.thirst<40:
			w.Caves.request_move(w,a,w.pos(best.back()))
			return true
	if deposit(w,a): return true
	if int(c.get("materials",{}).get(pack.kind,0))+int(pack.amount)>LIMIT: return false
	return w.Rodents.go_room(w,a,c,"storage")
static func valid(w,a:Dictionary,rs:Dictionary,cs:Dictionary,now:int)->bool:
	if a.has("material_job"):
		var j:Variant=a.material_job
		if not w.environment_enabled or not w.Profiles.rodent(a) or not a.alive or a.has("material_carry") or not j is Dictionary or not rs.has(j.get("id")) or not MASS.has(j.get("kind")) or not w.Caves.coord(j.get("goal")) or not w.inside(w.pos(j.goal)) or w.distance(w.pos(j.goal),w.pos(rs[j.id].cell))>1 or not w.Combat.integral(j.get("until")) or j.until<0 or j.until>now+60: return false
	if not a.has("material_carry"): return true
	var p:Variant=a.material_carry
	return w.environment_enabled and w.Profiles.rodent(a) and a.alive and not a.is_egg and not a.has("cave_food") and not a.has("bird_carry") and not a.has("meat_carry") and p is Dictionary and MASS.has(p.get("kind")) and w.Combat.integral(p.get("amount")) and p.amount>=1 and p.amount<=capacity(w,a,p.kind) and p.get("source") is String and (rs.has(p.source) or cs.has(p.source)) and w.Combat.integral(p.get("picked")) and p.picked>=0 and p.picked<=now
static func valid_store(w,c:Dictionary)->bool:
	var m:Variant=c.get("materials",{})
	if not m is Dictionary or m.size()>MASS.size(): return false
	if not w.environment_enabled and not m.is_empty(): return false
	if not m.is_empty() and not c.tiles.values().any(func(t):return t.room=="storage"): return false
	for k in m:
		if not MASS.has(k) or not w.Combat.integral(m[k]) or m[k]<0 or m[k]>LIMIT: return false
	return true
static func valid_balance(w,actors:Dictionary,caves:Dictionary,totals:Dictionary)->bool:
	for kind in MASS:
		var n:=0
		for a in actors.values():
			var p:Dictionary=a.get("material_carry",{})
			if p.get("kind")==kind: n+=int(p.amount)
		for c in caves.values(): n+=int(c.get("materials",{}).get(kind,0))
		var prefix:String="material_"+str(kind)
		for suffix in ["_picked","_used","_lost"]:
			var count:Variant=totals.get(prefix+suffix,0)
			if not w.Combat.integral(count) or count<0: return false
		if n!=int(totals.get(prefix+"_picked",0))-int(totals.get(prefix+"_used",0))-int(totals.get(prefix+"_lost",0)): return false
	return true
