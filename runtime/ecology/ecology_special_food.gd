extends RefCounted
## Shared special nutrition, not a second resource inventory.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const KINDS=["charge","gas","life_energy","root_light","fruit"]
static func supports(a:Dictionary)->bool:
	return Profiles.get_profile(a).get("diet","") in KINDS
static func ready(w,a:Dictionary)->bool:
	return w.expanded_formal_kanto and w.environment_enabled and a.alive and not a.is_egg and a.hp>0 and w.animals.has(a.uid) and is_same(w.animals[a.uid],a) and w.duel_of(a.uid)=="" and not a.has("underground") and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and a.attached=="" and not Profiles.airborne(a)
static func settle(w,a:Dictionary,kind:String,amount:int,source:Vector2i,extra:Dictionary={}) -> bool:
	if amount<=0: return false
	a.special_food_minute=w.minute
	var old:float=a.hunger
	a.hunger=maxf(0.0,old-Profiles.Size.satiation(a,amount,8.0,Profiles.get_profile(a)))
	a.activity="absorb_"+kind
	var data:Dictionary={"cell":w.xy(source),"amount":amount,"hunger_before":old,"hunger_after":a.hunger,"contact":w.Motor.pack(Vector2(source)*32+Vector2(16,16))}
	data.merge(extra,true)
	w.event(a.activity,a.uid,data)
	var element:String={"charge":"ELECTRIC","gas":"POISON","life_energy":"GHOST","root_light":"GRASS","fruit":"GRASS"}.get(kind,"")
	if element!="":w.Realtime.Program.Energy.environment(w,a,element,amount)
	return true
static func nearby(w,a:Dictionary,source:Vector2i)->bool:
	return w.distance(w.pos(a.cell),source)<=1 and w.Motor.point(a).distance_to(Vector2(source)*32)<=48.0
static func approach_source(w,a:Dictionary,source:Vector2i)->bool:
	if not Profiles.mobile(a): return false
	var here:Vector2i=w.pos(a.cell)
	var options:Array=[source]
	for d in w.DIRS: options.append(source+d)
	options.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	for q in options:
		if q==here or not w.walkable(q): continue
		if w.route(here,q,false,w.ground_blockers(a.uid)).is_empty(): continue
		w.approach(a,{"id":"","goal":q},"crawl")
		if a.has("rt_walk") or a.has("rt_space"): return true
	return false
static func ambient(w,a:Dictionary,kind:String)->bool:
	var channel:="charge" if kind=="charge" else "solute"
	var here:Vector2i=w.pos(a.cell)
	var best:=""; var distance:=999
	# Address the authoritative sparse field by nearby cells. Per feeder work
	# stays bounded even when the formal world has many distant deposits.
	for dy in range(-12,13):
		for dx in range(-12+absi(dy),13-absi(dy)):
			var d:int=absi(dx)+absi(dy)
			if d>=distance: continue
			var q:Vector2i=here+Vector2i(dx,dy)
			if not w.inside(q): continue
			var k:String=w.AmbientTransport.air_key(w,q) if kind=="gas" else w.key(q)
			if w.AmbientTransport.node_amount(w,k,channel)>=8:
				best=k; distance=d
	if best=="":
		if kind=="gas": return gas_source(w,a)
		return false
	var source:Vector2i=w.AmbientTransport.point(best)
	if not nearby(w,a,source): return approach_source(w,a,source)
	var units:int=mini(w.AmbientTransport.node_amount(w,best,channel),maxi(8,int(Profiles.get_profile(a).meal)*8))
	if units<=0: return false
	w.AmbientTransport.add_node(w,best,channel,-units)
	var key:="ambient_"+channel+"_sink"
	w.totals[key]=int(w.totals.get(key,0))+units
	if w.ambient_energy.is_empty(): w.ambient_minute=-1
	return settle(w,a,kind,maxi(1,units/8),source,{"channel":channel,"units":units,"node":best})
static func gas_source(w,a:Dictionary)->bool:
	# Capture fumes directly from decomposing waste. Finite residue is
	# consumed by conversion, never duplicated as ambient matter.
	var here:Vector2i=w.pos(a.cell)
	var best:=Vector2i(-1,-1); var distance:=999
	for y in range(maxi(0,here.y-8),mini(w.map_height,here.y+9)):
		for x in range(maxi(0,here.x-8),mini(w.map_width,here.x+9)):
			var q:=Vector2i(x,y); var d:int=w.distance(here,q)
			if d<distance and int(w.soil.get(w.key(q),{}).get("waste_units",0))>=1000:
				best=q; distance=d
	if best.x<0: return false
	if not nearby(w,a,best): return approach_source(w,a,best)
	var row:Dictionary=w.soil[w.key(best)]
	var units:int=mini(int(row.waste_units),maxi(1,int(Profiles.get_profile(a).meal))*1000)
	row.waste_units=int(row.waste_units)-units
	if row.waste_units==0: row.erase("waste_units")
	# Existing residue sink covers organic matter absorbed as fumes.
	w.totals.residue_ingested=int(w.totals.get("residue_ingested",0))+units
	return settle(w,a,"gas",maxi(1,units/1000),best,{"residue_units":units})
static func ghost(w,a:Dictionary)->bool:
	var here:Vector2i=w.pos(a.cell)
	var best:Dictionary={}; var distance:=999
	for prey in w.animals.values():
		if prey.uid==a.uid or not prey.alive or prey.is_egg or prey.hp<=0 or not w.visible_body(prey) or prey.activity!="sleep" or prey.energy<25 or prey.attached!="" or prey.has("rt_air") or prey.has("rt_space") or prey.has("rt_walk") or w.duel_of(prey.uid)!="" or Profiles.get_profile(prey).get("diet","")=="life_energy": continue
		var d:int=w.distance(here,w.pos(prey.cell))
		if d<=8 and d<distance and not w.Defense.concealed(w,prey) and w.Habitat.sight_clear(w,w.Motor.point3(w,a)+Vector3(0,0,8),w.Motor.point3(w,prey)+Vector3(0,0,8)): best=prey; distance=d
	if best.is_empty(): return false
	var source:Vector2i=w.pos(best.cell)
	if not nearby(w,a,source): return approach_source(w,a,source)
	# Transfer an actual finite physiological energy reserve from sleeping prey.
	# It is nonlethal and wakes the victim; no imaginary battle damage.
	var n:int=mini(8,floori(float(best.energy)-20))
	if n<1: return false
	best.energy=float(best.energy)-n
	best.activity="wake"
	w.event("life_energy_drained",best.uid,{"source":a.uid,"units":n,"cell":best.cell.duplicate()})
	return settle(w,a,"life_energy",n,source,{"prey":best.uid,"units":n})
static func root_light(w,a:Dictionary)->bool:
	# Stationary seed cluster: daylight supplies energy; existing finite
	# root-zone moisture and mineral fertility pay for assimilation.
	var t:int=w.minute%1440
	if t<360 or t>=1140 or w.minute%15!=0: return false
	var here:Vector2i=w.pos(a.cell)
	var soil:Dictionary=w.Entities.soil_at(w,here)
	if int(soil.get("fertility",0))<1 or int(soil.get("moisture",0))<1: return false
	var resource:Dictionary=w.resources.get(w.resource_at(here),{})
	if resource.get("kind","")=="tree": return false
	soil.fertility-=1; soil.moisture-=1
	w.totals.root_nutrients=int(w.totals.get("root_nutrients",0))+1
	w.totals.root_moisture=int(w.totals.get("root_moisture",0))+1
	a.thirst=maxf(0.0,float(a.thirst)-12.0)
	return settle(w,a,"root_light",2,here,{"nutrient":1,"moisture":1})
static func fruit(w,a:Dictionary)->bool:
	var here:Vector2i=w.pos(a.cell); var best:Dictionary={}; var distance:=999
	# Bounded cell lookup reuses actual fruit-bearing tree/shrub entities.
	for y in range(maxi(0,here.y-12),mini(w.map_height,here.y+13)):
		for x in range(maxi(0,here.x-12),mini(w.map_width,here.x+13)):
			var q:=Vector2i(x,y); var d:int=w.distance(here,q)
			if d>=distance: continue
			var r:Dictionary=w.resources.get(w.resource_at(q),{})
			if r.get("kind","") not in ["tree","shrub"] or int(r.get("environment",{}).get("products",{}).get("fruit",0))<=0 or r.environment.last_work==w.minute: continue
			best=r; distance=d
	if best.is_empty(): return false
	var source:Vector2i=w.pos(best.cell)
	if not nearby(w,a,source): return approach_source(w,a,source)
	var e:Dictionary=best.environment
	if e.health<=0: return false
	e.products.fruit-=1; e.last_work=w.minute
	w.totals.fruit_eaten=int(w.totals.get("fruit_eaten",0))+1
	w.Waste.intake(w,a,"seed",1.0)
	return settle(w,a,"fruit",2,source,{"resource":best.id,"fruit":1,"variant":int(e.get("variant",0))})
static func forage(w,a:Dictionary)->bool:
	if not ready(w,a) or not supports(a) or int(a.get("special_food_minute",-1))>=w.minute or (a.hunger<15 and (Profiles.get_profile(a).diet!="root_light" or a.thirst<20)): return false
	match str(Profiles.get_profile(a).diet):
		"charge": return ambient(w,a,"charge")
		"gas": return ambient(w,a,"gas")
		"life_energy": return ghost(w,a)
		"root_light": return root_light(w,a)
		"fruit": return fruit(w,a)
	return false
