extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Non-combat application of a real learned technique to the existing
## watershed and rooted soil. No new water or energy inventory.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
static func ready(w,a:Dictionary)->bool:
	return w.environment_enabled and w.realtime_combat_enabled and w.animals.has(a.uid) and is_same(w.animals[a.uid],a) and w.duel_of(a.uid)=="" and w.Profiles.mobile(a) and w.Defense.grounded(a) and a.attached=="" and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and not a.has("underground") and a.hunger<65 and a.energy>=45 and a.activity=="rest"
static func can_irrigate(w,a:Dictionary)->bool:
	return ready(w,a) and a.hunger<35 and a.thirst<40 and a.energy>=72
static func suitable(w,p:Dictionary)->bool:
	var P=w.Realtime.Program
	if not P.valid_program(p) or p.carrier not in ["line","ball","cloud","net"]: return false
	for k in ["split","delay","condition","delivery","multi","topology","coalesce","fork_after","after_fusion"]:
		if p.has(k): return false
	var code:Array=w.Realtime.Carrier.code_of({"program":p})
	return P.VM.live_keys(code).is_empty() and not P.VM.Flow.operations(code).any(func(x):return x.op in ["reflect","after_bounce"])
const MaterialRules=preload("res://runtime/ecology/ecology_skill_material.gd")
const ELEMENT={"irrigate":"WATER","thaw":"FIRE","ground_charge":"ELECTRIC","quench":"FIRE"}
static func material_ok(w,p:Dictionary,age:int,goal:String)->bool:
	var c:Dictionary=w.Realtime.Program.Delivery.Chemistry.contact_material(p,{},age-1)
	var props:Dictionary=w.Realtime.Program.Delivery.Chemistry.Properties.properties(c)
	if goal in ["ground_charge","quench"]:
		var mix:=MaterialRules.Chemistry.environment_mix(p,{},age-1)
		return props.material_toxicity==0 and int(mix.get(ELEMENT[goal],0))>=20 and (goal!="ground_charge" or int(mix.get("FIRE",0))<20)
	if goal=="irrigate":
		return int(c.get("liquid",0))>=50 and props.material_toxicity==0 and props.material_heat<=35 and not c.has("charge") and not c.has("charged_water")
	return goal=="thaw" and int(c.get("heat",0))>=20 and props.material_toxicity==0
## Replay the very same physical carrier VM against a fixed environmental
## target. This is a bounded atomic ecological action, not a simulated duel.
static func contact(w,p:Dictionary,source:Vector2,target:Vector2,goal:String,a:Dictionary={},cell:Vector2i=Vector2i(-1,-1))->Dictionary:
	if not suitable(w,p) or source.distance_to(target)>48.001: return {}
	var carrier=w.Realtime.Carrier
	var heading:=source.direction_to(target) if source.distance_to(target)>0.001 else Vector2.RIGHT
	var code:Array=carrier.code_of({"program":p})
	var tr:Dictionary={"targets":[],"bounces":[]}
	var previous:=source
	for age in range(1,61):
		tr.targets.append(Motor.pack(target))
		var s:Dictionary=w.Realtime.Program.VM.sample(code,p.carrier,source,heading,age,tr)
		var next:Vector2=s.point
		var hit:float=carrier.swept_box(previous,next,target,Vector2.ONE*(16.0 if goal in ["ground_charge","quench"] else 8.0+float(carrier.spec(s.shape).width)))
		if not a.is_empty():
			var wall:Dictionary=carrier.terrain_hit(w,previous,next,s.shape)
			if not wall.is_empty() and (hit<0 or wall.get("cell",[])!=w.xy(cell)): return {}
			for other in w.animals.values():
				if other.uid==a.uid or not other.alive or other.is_egg or other.attached!="" or other.has("underground") or Motor.point3(w,other).z>16: continue
				var f:float=carrier.fraction(other,previous,next,Motor.point(other),s.shape)
				if f>=0 and (hit<0 or f<=hit): return {}
			if w.inside(w.player_obstacle):
				var f:float=carrier.swept_box(previous,next,Vector2(w.player_obstacle*32),Vector2.ONE*16.0)
				if f>=0 and (hit<0 or f<=hit): return {}
		if not a.is_empty() and goal in ["ground_charge","quench"]:
			var impact:=MaterialRules.choose(w,a,previous,next,s.shape,p,{},age)
			if not impact.is_empty() and (impact.kind!=goal or impact.cell!=w.xy(cell) or hit<0 or not s.contact_enabled):return {}
			if hit>=0 and impact.is_empty():return {}
		if hit>=0 and s.contact_enabled:
			if not material_ok(w,p,age,goal): return {}
			return {"age":age,"shape":s.shape,"at":Motor.pack(previous.lerp(next,hit))}
		previous=next
	return {}
static func solution(w,a:Dictionary,target:Vector2,cell:Vector2i,goal:String)->Dictionary:
	var P=w.Realtime.Program
	var choices:Array=[]
	for slot in a.moves:
		var p:Dictionary=P.native_recipe(w,slot.id)
		if not p.is_empty():
			choices.append(p)
			if goal in ["ground_charge","quench"] and p.carrier in ["line","ball","cloud","net"] and not p.mix.has(ELEMENT[goal]):
				var variant:Dictionary=P.compile({"base":slot.id,"carrier":p.carrier,"mix":{ELEMENT[goal]:100}})
				if not variant.is_empty():choices.append(variant)
	choices.append_array(P.Capability.candidates(a))
	for row in P.records(a).values():
		if row.equipped and row.hits>=P.MASTERY_HITS: choices.append(row.recipe)
	choices.sort_custom(func(x,y):return Stamina.cost(x.base)<Stamina.cost(y.base))
	for raw in choices:
		var p:Dictionary=P.compile(raw)
		if p.is_empty() or not suitable(w,p) or not P.knows(w,a,p) or not Stamina.available(a,p.base): continue
		if int(p.mix.get(ELEMENT[goal],0))<20 or P.Energy.blocked(w,a,ELEMENT[goal]): continue
		var proof:=contact(w,p,Motor.point(a),target,goal,a,cell)
		if not proof.is_empty(): return {"program":p,"contact":proof}
	return {}
static func deposit(w,a:Dictionary,cell:Vector2i,goal:String)->bool:
	if goal not in ["ground_charge","quench"] or not ready(w,a) or not w.Entities.liquid_at(w,cell):return false
	var target:=Vector2(cell*32)
	var chosen:=solution(w,a,target,cell,goal)
	if chosen.is_empty():return false
	var p:Dictionary=chosen.program
	var mix:=MaterialRules.Chemistry.environment_mix(p,{},int(chosen.contact.age)-1)
	var units:=floori(float(Stamina.cost(p.base))*int(mix[ELEMENT[goal]])/100.0)
	if units<=0:return false
	var paid:=Stamina.spend(a,p.base)
	if paid.is_empty():return false
	var data:=MaterialRules.apply_effect(w,{"kind":goal,"cell":w.xy(cell),"energy":units})
	data.merge(paid)
	data.merge({"program":p,"move":p.base,"source":Motor.pack(Motor.point(a)),"target":Motor.pack(target),"contact":chosen.contact})
	a.activity="gust"
	w.event("skill_deposit",a.uid,data)
	return true

static func shoreline(w,a:Dictionary)->bool:
	var cell:Vector2i=w.pos(a.cell)
	if not w.continuous_space_enabled: return w.DIRS.any(func(d):return w.Entities.potable_at(w,cell+d))
	var site:Dictionary=Motor.Contact.water_site(w,a,cell,w.water_cells)
	return not site.is_empty() and Motor.point(a).distance_to(site.stand)<=4.0
static func candidate(w,a:Dictionary,requested:String="")->Dictionary:
	if not can_irrigate(w,a) or not shoreline(w,a): return {}
	var water_id:String=shore_source(w,a)
	var pond:Dictionary=w.resources.get(water_id,{})
	if pond.is_empty() or pond.stock<1: return {}
	var cell:Vector2i=w.pos(a.cell); var best:Dictionary={}; var dryness:=30
	for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var p:Vector2i=cell+d
		var r:Dictionary=w.resources.get(w.resource_at(p),{})
		if requested!="" and r.get("id")!=requested:continue
		if r.get("kind") not in w.Entities.PLANTS or not r.has("environment") or r.environment.health<=0: continue
		var soil:Dictionary=w.soil.get(w.key(p),{})
		if soil.is_empty() or int(soil.moisture)>=dryness: continue
		var source:=Motor.point(a); var target:=Vector2(p*32)
		if source.distance_to(target)>48.0 or not w.Habitat.sight_clear(w,Vector3(source.x,source.y,8),Vector3(target.x,target.y,8)): continue
		dryness=int(soil.moisture); best={"resource":r.id,"cell":w.xy(p),"point":Motor.pack(target)}
	return best
static func irrigate(w,a:Dictionary,requested:String="")->bool:
	var target:=candidate(w,a,requested)
	if target.is_empty(): return false
	var pond:Dictionary=w.resources.get(shore_source(w,a),{})
	if pond.get("stock",0)<1:return false
	var soil:Dictionary=w.soil[w.key(w.pos(target.cell))]
	var chosen:=solution(w,a,Motor.unpack(target.point),w.pos(target.cell),"irrigate")
	if chosen.is_empty(): return false
	var payment:=Stamina.spend(a,chosen.program.base)
	if payment.is_empty(): return false
	var before:int=pond.stock; var moisture:int=soil.moisture
	pond.stock-=1; soil.moisture=mini(100,moisture+4)
	w.totals.soil_water_draw=int(w.totals.get("soil_water_draw",0))+1
	w.totals.soil_water_absorbed=int(w.totals.get("soil_water_absorbed",0))+int(soil.moisture)-moisture
	a.activity="gust"; a.direction=2 if w.pos(target.cell).y>w.pos(a.cell).y else 8 if w.pos(target.cell).y<w.pos(a.cell).y else 6 if w.pos(target.cell).x>w.pos(a.cell).x else 4
	var receipt:Dictionary={"move":chosen.program.base,"program":chosen.program,"contact":chosen.contact,"target_resource":target.resource,"water_source":pond.id,"water_before":before,"water_after":pond.stock,"moisture_before":moisture,"moisture_after":soil.moisture,"cell":target.cell,"source":Motor.pack(Motor.point(a)),"target":target.point}
	receipt.merge(payment); receipt.water_source=pond.id; receipt.target_resource=target.resource
	w.event("skill_irrigation",a.uid,receipt)
	return true
static func thaw(w,a:Dictionary)->bool:
	if not ready(w,a) or a.thirst<60: return false
	var here:Vector2i=w.pos(a.cell)
	if w.DIRS.any(func(d):return w.Entities.potable_at(w,here+d)): return false
	for d in w.DIRS:
		var cell:Vector2i=here+d
		var pond:Dictionary=w.Entities.Basins.at(w,cell)
		if pond.get("stock",0)<1:continue
		if not w.water_cells.has(w.key(cell)) or not w.Entities.frozen_at(w,cell): continue
		if int(pond.environment.get("contaminated",{}).get(w.key(cell),0))>w.minute: continue
		var chosen:=solution(w,a,Vector2(cell*32),cell,"thaw")
		if chosen.is_empty(): continue
		var payment:=Stamina.spend(a,chosen.program.base)
		if payment.is_empty(): continue
		var before:int=pond.environment.frozen[w.key(cell)]
		pond.environment.frozen.erase(w.key(cell))
		if pond.environment.frozen.is_empty(): pond.environment.erase("frozen")
		if w.has_method("surface_ice_changed"):w.surface_ice_changed(cell)
		var receipt:Dictionary={"move":chosen.program.base,"program":chosen.program,"contact":chosen.contact,"source":Motor.pack(Motor.point(a)),"target":Motor.pack(Vector2(cell*32)),"cell":w.xy(cell),"before":before,"after":0}
		receipt.merge(payment)
		a.activity="gust"
		w.event("skill_thaw",a.uid,receipt)
		return true
	return false
static func valid_receipt(w,e:Dictionary,actors:Dictionary)->bool:
	var d:Dictionary=e.data
	if not actors.has(e.uid) or not Stamina.valid_cost(d,str(d.get("move",""))) or not Motor.valid_pair(d.get("source"),Coordinates.MAX_COORD) or not Motor.valid_pair(d.get("target"),Coordinates.MAX_COORD): return false
	if d.has("program"):
		if not d.program is Dictionary or d.program.get("base")!=d.move or not d.get("contact") is Dictionary: return false
		var goal:String=d.get("kind","") if e.kind=="skill_deposit" else "thaw" if e.kind=="skill_thaw" else "irrigate"
		if not ELEMENT.has(goal):return false
		var proof:=contact(w,d.program,Motor.unpack(d.source),Motor.unpack(d.target),goal)
		if proof.is_empty() or not Stamina.integer(d.contact.get("age")) or int(d.contact.age)!=proof.age or d.contact.get("shape")!=proof.shape or not Motor.valid_pair(d.contact.get("at"),Coordinates.MAX_COORD) or Motor.unpack(proof.at).distance_to(Motor.unpack(d.contact.at))>0.001: return false
	elif d.move!="WATERGUN" or e.kind!="skill_irrigation": return false
	if e.kind=="skill_deposit":
		if d.kind not in ["ground_charge","quench"] or not d.get("cell") is Array or d.cell.size()!=2 or not w.inside(w.pos(d.cell)) or d.target!=Motor.pack(Vector2(w.pos(d.cell)*32)):return false
		var mix:=MaterialRules.Chemistry.environment_mix(d.program,{},int(d.contact.age)-1)
		var energy:=floori(float(d.stamina_cost)*int(mix.get(ELEMENT[d.kind],0))/100.0)
		return energy>0 and d.get("energy")==energy and d.get("ambient_units")==energy and d.get("before")==energy and d.get("after")==0
	if e.kind=="skill_thaw":
		return d.get("cell") is Array and d.cell.size()==2 and w.inside(w.pos(d.cell)) and d.target==Motor.pack(Vector2(w.pos(d.cell)*32)) and Stamina.integer(d.get("before")) and d.before>e.minute and d.get("after")==0
	if not d.get("water_source") is String or not d.water_source.begins_with("water:") or not d.get("target_resource") is String: return false
	for k in ["water_before","water_after","moisture_before","moisture_after"]:
		if not Stamina.integer(d.get(k)) or d[k]<0: return false
	return d.water_before-d.water_after==1 and d.moisture_before<30 and d.moisture_after==d.moisture_before+4 and Motor.unpack(d.source).distance_to(Motor.unpack(d.target))<=48.001

static func shore_source(w,a:Dictionary)->String:
	var cell:Vector2i=w.pos(a.cell)
	if not w.continuous_space_enabled:return w.Entities.Basins.shore_id(w,cell)
	return str(Motor.Contact.water_site(w,a,cell,w.water_cells).get("water_id",""))
