extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Local material reaction rules adapted from Sandspiel's neighbor-driven
## fire/water and wood/fire transitions. Only paid actual swept contact
## enters here. Existing entity health and source-owned meat grams remain
## authoritative. No ambient combustion, no new mass, no per-pixel simulation.
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const Chemistry=preload("res://runtime/ecology/ecology_skill_chemistry.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const MAX_HEALTH_LOSS:=8.0
static func choose(w,a:Dictionary,from:Vector2,to:Vector2,shape:String,recipe:Dictionary,resume:Dictionary={},age:int=1)->Dictionary:
	if not w.environment_enabled: return {}
	var mix:=Chemistry.environment_mix(recipe,resume,maxi(0,age-1))
	var fire:=int(mix.get("FIRE",0)); var ice:=int(mix.get("ICE",0)); var electric:=int(mix.get("ELECTRIC",0)); var poison:=int(mix.get("POISON",0))
	if maxi(poison,maxi(fire,maxi(ice,electric)))<20: return {}
	var best:Dictionary={}; var nearest:=2.0
	var low:=Vector2i(floori(minf(from.x,to.x)/32.0),floori(minf(from.y,to.y)/32.0))-Vector2i(2,2)
	var high:=Vector2i(ceili(maxf(from.x,to.x)/32.0),ceili(maxf(from.y,to.y)/32.0))+Vector2i(2,2)
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var cell:=Vector2i(x,y)
			if not w.inside(cell): continue
			var r:Dictionary=w.resources.get(w.resource_at(cell),{})
			var center:=Vector2(cell*32)
			var t:float=-1.0; var kind:=""
			if w.water_cells.has(w.key(cell)):
				r=w.Entities.Basins.at(w,cell)
				if r.is_empty():continue
				t=w.Realtime.Carrier.swept_box(from,to,center,Vector2.ONE*16.0)
				kind="melt_ice" if fire>=20 and w.Entities.frozen_at(w,cell) else "quench" if fire>=20 else "ground_charge" if electric>=20 else "freeze_water" if ice>=20 else "contaminate_water"
			elif r.get("kind") in ["tree","shrub","grass"] and r.has("environment") and r.environment.health>1 and fire>=20:
				var extent:=Vector2.ONE*10.0
				if r.kind=="tree":
					var trunk:Vector3=w.Entities.trunk(r)
					extent=Vector2(trunk.x,trunk.y)
				t=w.Realtime.Carrier.swept_box(from,to,center,extent+Vector2.ONE*float(w.Realtime.Carrier.spec(shape).width))
				kind="scorch"
			if t>=0 and t<nearest:
				nearest=t; best={"kind":kind,"cell":w.xy(cell),"resource":r.get("id",""),"at":Motor.pack(from.lerp(to,t))}
	if fire>=20:
		for source in w.animals.values():
			if not source.has("meat") or source.has("underground"): continue
			for index in range(source.meat.lots.size()):
				var lot:Dictionary=source.meat.lots[index]
				if lot.holder!="" or lot.g<=0 or (lot.anchor and (source.attached!="" or source.has("corpse_height"))): continue
				var loc:Dictionary=w.Meat.lot_location(source,lot)
				if loc.cave!="": continue
				var t:float=w.Realtime.Carrier.swept_box(from,to,Motor.unpack(loc.point),Vector2.ONE*(4.0+float(w.Realtime.Carrier.spec(shape).width)))
				if t>=0 and t<nearest:
					nearest=t; best={"kind":"scorch_meat","cell":loc.cell.duplicate(),"resource":source.uid,"lot":index,"at":Motor.pack(from.lerp(to,t))}
	return best
static func apply(w,s:Dictionary,a:Dictionary,m:Dictionary,proof:Dictionary,index:int,context:Dictionary={})->Dictionary:
	var contact:Dictionary=proof.get("material",{})
	if not w.duels.has(s.id) or not is_same(w.duels[s.id],s) or not s.rt.motors.has(a.uid) or not is_same(s.rt.motors[a.uid],m) or not m.attack.has("program"): return {}
	var list:Array=w.Realtime.Carrier.children(m.attack.program)
	if index<0 or index>=list.size() or int(m.attack.get("material_mask",0))&(1<<index): return {}
	var child:Dictionary=list[index]; var share:int=child.share
	var age:int=int(m.age)-int(m.attack.program.get("delay",0))
	if m.attack.program.get("carrier")=="compound": age-=int(m.attack.get("compound_activations",{}).get(str(index),{}).get("start",0))
	if age<1 or age>Delivery.max_age(m.attack.program): return {}
	share=Delivery.proof_weight(m.attack.program,index,proof)
	var policy:=Delivery.policy(m.attack.program,index); var spent:=0
	if not policy.is_empty():
		spent=Delivery.spent_slots(m.attack.program,index,age,m.attack.get("branch_rows",[]))
		share=Delivery.remaining(m.attack.program,index,spent)
		if share<=0: return {}
	var heading:=Motor.unpack(m.heading).rotated(deg_to_rad(Delivery.initial_angle(m.attack.program,index)))
	var branch:Dictionary=w.Realtime.Carrier.branch_attack(m.attack,index)
	var restart:=Delivery.resume_for(w,m,index)
	if not restart.is_empty(): branch.resume=restart
	var from:Vector2=w.Realtime.Carrier.point(branch,heading,age-1)
	var to:Vector2=w.Realtime.Carrier.point(branch,heading,age)
	var foe:String=context.get("target",w.Realtime.Group.opponent(s,a.uid))
	var target:Dictionary=w.animals[foe]
	var shape:String=w.Realtime.Carrier.current_shape(branch,age)
	var ignored:Array=context.get("ignored",[])
	var t:float=w.Realtime.Carrier.live_fraction(w,target,from,to,Motor.point(target),shape) if context.get("enabled",true) and target.uid not in ignored and w.Realtime.Carrier.contact_enabled(branch,heading,age) else -1.0
	if t>=0: to=from.lerp(to,t)
	if choose(w,a,from,to,shape,branch.program,restart,age)!=contact: return {}
	if not contact.is_empty():
		var blocker:float=w.Realtime.Carrier.first_blocker(w,a,target,from,to,shape,ignored)
		if blocker>=0 and from.distance_to(Motor.unpack(contact.at))>from.distance_to(to)*blocker+0.001: return {}
	if contact.is_empty() or not w.duels.has(s.id) or not is_same(w.duels[s.id],s) or not is_same(s.rt.motors[a.uid].attack,m.attack) or not Stamina.valid_cost(m.attack,str(m.attack.program.base)): return {}
	var p:Dictionary=branch.program if m.attack.program.get("carrier")=="compound" else m.attack.program
	var element:String="POISON" if contact.kind=="contaminate_water" else "ICE" if contact.kind=="freeze_water" else "ELECTRIC" if contact.kind=="ground_charge" else "FIRE"
	var energy:=floori(float(m.attack.stamina_cost)*float(share)*float(Chemistry.environment_mix(p,restart,maxi(0,age-1)).get(element,0))/10000.0)
	if energy<=0: return {}
	var result:Dictionary=contact.duplicate(true)
	result.session=s.id; result.attack=m.attack.id; result.tick=s.rt.ticks; result.share=share; result.energy=energy; result.branch=index; result.element=element; result.sweep=proof.duplicate(true); result.sweep.erase("material")
	if not policy.is_empty(): result.spent_slots=spent
	result=apply_effect(w,result)
	if result.is_empty(): return {}
	m.attack.material_mask=int(m.attack.get("material_mask",0))|(1<<index)
	w.event("skill_material_contact",a.uid,result)
	return result
## Shared environment effect transaction, after a paid source is verified.
static func apply_effect(w,contact:Dictionary)->Dictionary:
	var result:=contact.duplicate(true); var energy:=int(contact.energy)
	match contact.kind:
		"scorch":
			var r:Dictionary=w.resources.get(contact.resource,{})
			if r.is_empty() or not r.has("environment") or r.environment.health<=1: return {}
			var before:float=r.environment.health
			# Keep occupied branches stable; do not invalidate the original nest/occupant.
			var minimum:=maxf(1.0,before-1.0) if r.kind=="tree" and not w.Entities.free_tree(w,r) else 1.0
			var loss:=minf(before-minimum,minf(MAX_HEALTH_LOSS,float(energy)/150.0))
			if loss<=0: return {}
			r.environment.health=snappedf(before-loss,0.001)
			result.before=before; result.after=r.environment.health
			w.AmbientTransport.ignite(w,w.pos(contact.cell),energy)
		"scorch_meat":
			var source:Dictionary=w.animals.get(contact.resource,{})
			if not source.has("meat") or contact.lot>=source.meat.lots.size(): return {}
			var lot:Dictionary=source.meat.lots[contact.lot]
			if lot.holder!="": return {}
			var grams:=mini(int(lot.g),floori(float(energy)/6.0))
			if grams<=0: return {}
			result.before=int(lot.g); lot.g-=grams; result.after=int(lot.g)
			source.meat.spoiled_g+=grams
			w.totals.meat_spoiled_g=int(w.totals.get("meat_spoiled_g",0))+grams
			w.Meat.prune(source.meat)
		"freeze_water","melt_ice":
			var pond:Dictionary=w.Entities.Basins.at(w,w.pos(contact.cell))
			if not pond.has("environment") or not w.water_cells.has(w.key(w.pos(contact.cell))): return {}
			# Do not solidify a cell occupied/reserved by a physical water
			# transit. The material contact is rejected, not silently frozen.
			if contact.kind=="freeze_water" and w.Motor.water_reserved(w,w.pos(contact.cell)): return {}
			var k:String=w.key(w.pos(contact.cell))
			var frozen:Dictionary=pond.environment.get("frozen",{})
			var before:int=frozen.get(k,0)
			if contact.kind=="melt_ice": frozen.erase(k)
			else: frozen[k]=maxi(before,w.minute+clampi(ceili(float(energy)/60.0)*5,5,120))
			result.before=before; result.after=int(frozen.get(k,0))
			if frozen.is_empty(): pond.environment.erase("frozen")
			else: pond.environment.frozen=frozen
			if w.has_method("surface_ice_changed"):w.surface_ice_changed(w.pos(contact.cell))
		"contaminate_water":
			var pond:Dictionary=w.Entities.Basins.at(w,w.pos(contact.cell))
			if not pond.has("environment") or not w.water_cells.has(w.key(w.pos(contact.cell))): return {}
			var k:String=w.key(w.pos(contact.cell)); var patches:Dictionary=pond.environment.get("contaminated",{})
			result.before=int(patches.get(k,0))
			patches[k]=maxi(int(result.before),w.minute+clampi(ceili(float(energy)/60.0)*5,5,120))
			result.after=patches[k]; pond.environment.contaminated=patches
		"quench","ground_charge":
			# Water absorbs/dissipates this finite carrier. No fabricated
			# water units or hidden downstream chain damage.
			result.before=energy; result.after=0
		_: return {}
	var residual:int=w.AmbientTransport.absorb(w,result)
	if residual>0: result.ambient_units=residual
	return result
## Retained receipts must match actual original paid release (when still
## in the existing 500-event window) and cannot double-spend a child.
static func valid_event(w,e:Dictionary,actors:Dictionary,releases:Dictionary,used:Dictionary,partial:Dictionary={})->bool:
	var d:Dictionary=e.data
	if not actors.has(e.get("uid")) or not d.get("session") is String or not d.session.begins_with("spar:") or not d.get("resource") is String: return false
	for k in ["attack","tick","branch","share","energy"]:
		if not Stamina.integer(d.get(k)) or d[k]<0: return false
	if d.attack<1 or d.attack>w.Realtime.MAX_RECORD_ATTACKS or d.tick<1 or d.tick>w.Realtime.MAX_RECORD_TICKS or d.branch>=Delivery.MAX_BRANCHES or d.share<(1 if d.has("spent_slots") else 5) or d.share>100 or d.energy<1 or d.energy>1800: return false
	if d.has("spent_slots") and (not Delivery.integer(d.spent_slots) or d.spent_slots<0 or d.spent_slots>11): return false
	if d.get("element") not in ["FIRE","ICE","ELECTRIC","POISON"] or d.get("kind") not in ["quench","melt_ice","freeze_water","ground_charge","scorch","scorch_meat","contaminate_water"]: return false
	if not d.get("cell") is Array or d.cell.size()!=2 or not d.cell.all(func(x):return Stamina.integer(x)) or not w.inside(w.pos(d.cell)) or not Motor.valid_pair(d.get("at"),Coordinates.MAX_COORD): return false
	var sweep:Variant=d.get("sweep")
	if not sweep is Dictionary or not Motor.valid_pair(sweep.get("from"),Coordinates.MAX_COORD) or not Motor.valid_pair(sweep.get("to"),Coordinates.MAX_COORD) or not Motor.valid_pair(sweep.get("heading"),1) or not Motor.valid_triple(sweep.get("origin"),Coordinates.MAX_COORD) or not Stamina.integer(sweep.get("age")) or sweep.age<1 or sweep.age>(Delivery.FIELD_MAX_AGE if sweep.get("long_field",false) else 60) or sweep.get("shape") not in w.Realtime.Carrier.SPECS: return false
	var from:=Motor.unpack(sweep.from); var to:=Motor.unpack(sweep.to); var at:=Motor.unpack(d.at)
	if from.distance_to(at)+at.distance_to(to)>from.distance_to(to)+0.005 or from.distance_to(to)>float(w.Realtime.Carrier.spec(sweep.shape).speed)*Motor.DT+0.001: return false
	var id:String=d.session+":"+str(int(d.attack)); var key:=id+":"+str(int(d.branch))
	if used.has(key): return false
	used[key]=true
	if releases.has(id):
		var release:Dictionary=releases[id]
		if release.uid!=e.uid or release.data.tick>d.tick or not release.data.has("program"): return false
		var p:Dictionary=release.data.program
		var list:Array=w.Realtime.Carrier.children(p)
		if d.branch>=list.size(): return false
		var policy:=Delivery.policy(p,int(d.branch))
		if policy.is_empty():
			if d.has("spent_slots") or d.share!=Delivery.proof_weight(p,int(d.branch),sweep): return false
		else:
			var spent:=Delivery.spent_slots(p,int(d.branch),int(sweep.age),partial.get(id,[]))
			if not Delivery.integer(d.get("spent_slots")) or d.spent_slots!=spent or d.share!=Delivery.remaining(p,int(d.branch),spent): return false
		var lane:Dictionary=w.Realtime.Program.Capability.activated_leaf(p,int(d.branch),sweep.get("activation",{})) if p.get("carrier")=="compound" else p
		if p.get("carrier")=="compound" and int(d.tick)-int(release.data.tick)!=int(sweep.age)+int(sweep.get("activation",{}).get("start",0)): return false
		if d.energy!=floori(float(release.data.stamina_cost)*float(d.share)*float(Chemistry.environment_mix(lane,sweep.get("resume",{}),Chemistry.contact_tick(sweep)).get(d.element,0))/10000.0): return false
		var expected:=[] if sweep.has("resume") else Delivery.code(lane,0 if p.get("carrier")=="compound" else int(d.branch))
		if sweep.has("resume") and not Delivery.resume_shape(sweep.resume,int(sweep.age)): return false
		if sweep.has("vm")!=(not expected.is_empty()): return false
		if not expected.is_empty() and (sweep.get("vm")!=expected or sweep.get("initial_shape")!=lane.carrier): return false
		if not sweep.has("vm") and lane.carrier!=sweep.get("initial_shape",sweep.shape): return false
		if sweep.has("vm") or sweep.has("resume"):
			var heading:=Motor.unpack(sweep.heading)
			if sweep.has("vm") and w.Realtime.Carrier.VM.reactive(sweep.vm) and not w.Realtime.Carrier.valid_trace(sweep,int(sweep.age),heading): return false
			if w.Realtime.Carrier.current_shape(sweep,int(sweep.age))!=sweep.shape: return false
			var start:Vector2=w.Realtime.Carrier.point(sweep,heading,int(sweep.age)-1)
			var end:Vector2=w.Realtime.Carrier.point(sweep,heading,int(sweep.age))
			if start.distance_to(from)>0.002 or from.distance_to(to)+to.distance_to(end)>from.distance_to(end)+0.002: return false
	return valid_effect(d,int(e.minute),actors)
static func valid_effect(d:Dictionary,minute:int,actors:Dictionary)->bool:
	for field in ["before","after"]:
		if not (d.get(field) is int or d.get(field) is float) or not is_finite(float(d[field])) or d[field]<0: return false
	match d.kind:
		"contaminate_water": return d.element=="POISON" and d.after>=d.before and d.after>minute and d.after<=minute+120
		"quench","ground_charge": return d.after==0 and d.before==d.energy
		"freeze_water": return d.element=="ICE" and d.after>=d.before and d.after>minute and d.after<=minute+120
		"melt_ice": return d.element=="FIRE" and d.before>minute and d.after==0
		"scorch": return d.element=="FIRE" and d.before<=100 and d.after>=1 and d.before>d.after and d.before-d.after<=minf(MAX_HEALTH_LOSS,float(d.energy)/150.0)+0.001
		"scorch_meat": return d.element=="FIRE" and actors.has(d.resource) and Stamina.integer(d.before) and Stamina.integer(d.after) and d.before>d.after and d.before-d.after<=floori(float(d.energy)/6.0)
	return false
