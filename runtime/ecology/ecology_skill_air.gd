extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## 3D version of the existing finite local and carrier sweep. All positions
## are model-space positions; no projected sprite position decides a hit.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const Part=preload("res://runtime/ecology/ecology_skill_body.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const Water=preload("res://runtime/ecology/ecology_skill_water.gd")
const Guard=preload("res://runtime/ecology/ecology_skill_guard_field.gd")
static func fraction(from:Vector3,to:Vector3,target:Vector3,extent:Vector3)->float:
	var delta:=to-from; var low:=0.0; var high:=1.0
	for i in range(3):
		if absf(delta[i])<0.000001:
			if absf(from[i]-target[i])>extent[i]: return -1.0
			continue
		var l:float=(target[i]-extent[i]-from[i])/delta[i]
		var h:float=(target[i]+extent[i]-from[i])/delta[i]
		low=maxf(low,minf(l,h)); high=minf(high,maxf(l,h))
		if low>high: return -1.0
	return low
static func point(a:Dictionary,move:String,shape:String,origin:Vector3,heading:Vector3,age:int)->Vector3:
	if shape!="part_contact":
		return origin+heading*float(Carrier.spec(shape).speed)*Motor.DT*clampi(age,0,Carrier.MAX_AGE)
	var part:String=Part.part_for(a,move)
	var vol:=Body.collision_volume(a); var f:=clampf(float(age)/Part.ACTIVE,0,1)
	var d:=heading.rotated(Vector3.BACK,lerpf(-0.65,0.65,f)) if part in ["wing","tail","claw","talon"] else heading
	var edge:=1.0/maxf(absf(d.z)/maxf(vol.z,0.01),maxf(absf(d.x)/maxf(vol.x,0.01),absf(d.y)/maxf(vol.y,0.01)))
	var extension:float=(10.0 if part in ["wing","tail"] else 6.0)*Size.geometry_scale(a)
	return origin+d*(edge+extension*sin(f*PI))
static func extent(b:Dictionary,shape:String)->Vector3:
	return Body.collision_volume(b)+Vector3.ONE*float(Carrier.spec("line" if shape=="part_contact" else shape).width)
static func can_reach(w,a:Dictionary,b:Dictionary,move:String,recipe:Dictionary={})->bool:
	var origin:=Motor.point3(w,a); var target:=Motor.point3(w,b)
	var h:Vector3=(target-origin).normalized()
	if h.length_squared()<0.01 or origin.distance_to(target)>Part.reach(a,b,move)+maxf(0.0,Part.Formation.radius(recipe)-4.0)+(60-Part.Formation.release_tick(recipe))*3.0*(1.0 if Part.Formation.release_tick(recipe)>0 else 0.0): return false
	var p:=recipe if not recipe.is_empty() else {"base":move}
	var trace:Dictionary={"targets":[],"bounces":[]}
	if VM.reactive(p.get("vm",[])):
		for i in range(Part.Formation.life(p)):
			trace.targets.append(Motor.pack3(target))
			VM.record_sensors(w,a,b,p.get("vm",[]),trace)
	for age in range(1,Part.Formation.life(p)+1):
		var state:=Part.program_state(a,p,origin,h,age,trace)
		if state.get("contact_enabled",true) and fraction(state.get("sweep_from",Part.program_state(a,p,origin,h,age-1,trace).point),state.point,target,extent(b,Part.Formation.shape(p)))>=0: return true
	if not VM.live_keys(p.get("vm",[])).is_empty(): return can_reach(w,a,b,move)
	return false
static func blocked(w,a:Dictionary,b:Dictionary,origin:Vector3,from:Vector3,to:Vector3,shape:String)->bool:
	if origin.z<0 or from.z<0 or to.z<0: return not obstacle(w,a,b,from,to,shape).is_empty()
	if not w.Habitat.sight_clear(w,origin,to): return true
	var width:float=float(Carrier.spec("line" if shape=="part_contact" else shape).width)
	var low:=Vector2i(floori(minf(from.x,to.x)/32.0),floori(minf(from.y,to.y)/32.0))-Vector2i(3,3)
	var high:=Vector2i(ceili(maxf(from.x,to.x)/32.0),ceili(maxf(from.y,to.y)/32.0))+Vector2i(3,3)
	if to.z<0 or to.z>244 or not w.inside(Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))): return true
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var r:Dictionary=w.resources.get(w.resource_at(Vector2i(x,y)),{})
			if not w.Entities.solid(r): continue
			var t:Vector3=w.Entities.trunk(r)
			if fraction(from,to,Vector3(x*32,y*32,t.z),t+Vector3.ONE*width)>=0: return true
	for other in w.SpatialMotion.carrier_candidates(w,from,to,Vector3.ONE*width):
		if other.uid in [a.uid,b.uid] or other.has("underground") or not w.visible_body(other): continue
		if fraction(from,to,Motor.point3(w,other),extent(other,shape))>=0: return true
	return false
static func sweep(w,a:Dictionary,b:Dictionary,m:Dictionary,only_branch:int=-1)->Dictionary:
	if m.attack.program.carrier!="part_contact" and (w.Realtime.Program.has_vm(m.attack.program) or Delivery.active(m.attack.program)): return sweep_dynamic(w,a,b,m,only_branch)
	var recipe:Dictionary=m.attack.program; var shape:String=recipe.carrier; var move:String=recipe.base
	var local:=shape=="part_contact"; var delay:int=int(recipe.get("delay",0))
	var age:int=int(m.age)-delay
	var limit:int=Part.Formation.life(recipe) if local else Carrier.MAX_AGE
	if age<=0: return {"reason":"","proof":{}}
	var origin:=Motor.unpack3(m.attack.origin); var base_heading:=Motor.unpack3(m.air_heading); var target:=Motor.point3(w,b)
	var children:Array=[{"angle":0,"share":100}] if local else Carrier.children(recipe)
	var mask:int=int(m.attack.get("spent_children",0))
	for i in range(children.size()):
		if mask&(1<<i): continue
		var child:Dictionary=children[i]; var heading:=base_heading.rotated(Vector3.BACK,deg_to_rad(float(child.angle)))
		var trace:=Part.record_trace(w,a,b,m.attack,target,age) if local and recipe.has("vm") else {}
		var from:Vector3=Part.program_state(a,recipe,origin,heading,age-1,trace).point if local else point(a,move,shape,origin,heading,age-1)
		var current:=Part.program_state(a,recipe,origin,heading,age,trace) if local else {}
		if local: from=current.get("sweep_from",from)
		if local and current.part!=Part.part_for(a,move): a.activity="bite" if current.part in ["mouth","beak"] else "slash"
		var to:Vector3=current.point if local else point(a,move,shape,origin,heading,age)
		var collision_shape:=Part.Formation.shape(recipe) if local else shape
		var first_due:bool=not Part.Formation.world(recipe) or age==int(recipe.delivery.start) and m.attack.branch_rows.is_empty()
		var t:=fraction(from,to,target,extent(b,collision_shape)) if first_due and current.get("contact_enabled",true) else -1.0; var end:=from.lerp(to,t) if t>=0 else to
		var proof:Dictionary={"origin":Motor.pack3(origin),"base_heading":Motor.pack3(base_heading),"from":Motor.pack3(from),"to":Motor.pack3(end),"age":age,"shape":shape,"branch":i,"share":int(child.share),"angle":int(child.angle),"delay":delay}
		if not trace.is_empty(): proof.trace=trace.duplicate(true)
		if Part.Formation.world(recipe):proof.merge({"life_slot":0,"long_field":true})
		if not local:
			var wall:=obstacle(w,a,b,from,end,shape)
			if Guard.intercept(w,a,m,proof,float(wall.get("fraction",-1.0)),{},i,0):
				mask|=1<<i; continue
		if blocked(w,a,b,origin,from,end,collision_shape) or (local and blocked(w,a,b,origin,origin,end,collision_shape)):
			mask|=1<<i; continue
		if t>=0 and current.get("contact_enabled",true):
			if recipe.get("multi",false) and not Part.Formation.world(recipe): m.attack.spent_children=mask|(1<<i)
			return {"reason":"contact","proof":proof}
		if age>=limit: mask|=1<<i
	if not local: m.attack.spent_children=mask
	return {"reason":"blocked" if mask==(1<<children.size())-1 and age<limit else "missed" if age>=limit else "","proof":{}}
static func valid(a:Dictionary,b:Dictionary,move:String,source:Vector3,target:Vector3,p:Variant,recipe:Dictionary={})->bool:
	if not p is Dictionary or p.get("shape") not in ["part_contact","net","ball","line","cloud"]: return false
	if not recipe.is_empty() and not Delivery.valid_contact(recipe,p): return false
	var expected_size:=10+(1 if p.has("topology_mask") else 0)+(1 if p.has("resume") else 0)+(1 if p.has("resume") and p.resume.has("vm") else 0)+(1 if p.has("long_field") else 0)+(1 if p.has("life_slot") else 0)+(1 if p.has("attachment") else 0)+(2 if p.has("vm") else 0)+(1 if p.has("trace") else 0)
	if p.size()!=expected_size: return false
	if p.has("attachment"):
		var attached:Dictionary=p.attachment
		if not Motor.valid_triple(attached.get("at"),Coordinates.MAX_COORD) or not Motor.valid_triple(attached.get("center"),Coordinates.MAX_COORD) or not Motor.valid_triple(p.get("to"),Coordinates.MAX_COORD): return false
		var center:=target+Motor.unpack3(p.to)-Motor.unpack3(attached.at)
		if center.distance_to(Motor.unpack3(attached.center))>0.003 or fraction(center,center,target,extent(b,p.shape)+Vector3.ONE*0.003)<0: return false
		target=Motor.unpack3(attached.at)
	var shape:String=p.shape; var local:=shape=="part_contact"
	if local and (not Part.PARTS.has(move) or not Part.permits(a,move)): return false
	for k in ["origin","base_heading","from","to"]:
		if not Motor.valid_triple(p.get(k),1.0 if k=="base_heading" else Coordinates.MAX_COORD): return false
	for k in ["age","branch","share","angle","delay"]:
		var n:Variant=p.get(k)
		if not (n is int or n is float) or not is_finite(float(n)) or n!=int(n): return false
	if p.age<1 or p.age>(Part.Formation.life(recipe) if local else Delivery.max_age(recipe)) or p.branch<0 or p.branch>=Delivery.MAX_BRANCHES or p.share<(5 if recipe.get("coalesce",false) else 10) or p.share>100 or absi(int(p.angle))>(180 if recipe.get("coalesce",false) else 45) or int(p.angle)%5!=0 or p.delay<0 or p.delay>20: return false
	if local and (p.branch!=0 or p.share!=100 or p.angle!=0 or p.delay!=0): return false
	if not recipe.is_empty():
		if recipe.base!=move or recipe.carrier!=p.get("initial_shape",shape) or p.delay!=recipe.get("delay",0): return false
		var children:Array=[{"angle":0,"share":100}] if local else Carrier.children(recipe)
		if p.branch>=children.size() or p.share!=Delivery.proof_weight(recipe,int(p.branch),p) or p.angle!=children[int(p.branch)].angle: return false
	var origin:=Motor.unpack3(p.origin); var heading:=Motor.unpack3(p.base_heading)
	if origin.distance_to(source)>0.002 or absf(heading.length()-1.0)>0.001: return false
	heading=heading.rotated(Vector3.BACK,deg_to_rad(Delivery.initial_angle(recipe,int(p.branch)))) if not recipe.is_empty() else heading.rotated(Vector3.BACK,deg_to_rad(float(p.angle)))
	var from:Vector3; var to:Vector3
	var code:Array=code_for(recipe,int(p.branch)) if not recipe.is_empty() and not local else []
	if local:
		if p.has("resume") or p.has("vm") or p.has("trace")!=VM.reactive(recipe.get("vm",[])): return false
		var trace:Dictionary=p.get("trace",{})
		if p.has("trace") and (not Part.valid_trace(trace,int(p.age),true,recipe.get("vm",[])) or Motor.unpack3(trace.targets.back()).distance_to(target)>0.003): return false
		var plan:=recipe if not recipe.is_empty() else {"base":move}
		if not Part.actuation_allowed(a,plan): return false
		from=Part.program_state(a,plan,origin,heading,int(p.age)-1,trace).point
		var state:=Part.program_state(a,plan,origin,heading,int(p.age),trace)
		from=state.get("sweep_from",from)
		if not state.get("contact_enabled",true): return false
		to=state.point
	elif p.has("resume"):
		var v:Dictionary=p.resume
		if v.origin.size()!=3 or not Delivery.resume_shape(v,int(p.age)) or p.has("vm") or p.has("trace") or p.has("initial_shape")!=v.has("vm"): return false
		var current:=Delivery.resume_state(v,recipe.carrier,int(p.age))
		if current.shape!=shape or not current.get("contact_enabled",true) or (v.has("trace") and Motor.unpack3(v.trace.targets.back()).distance_to(target)>0.003): return false
		from=Delivery.resume_state(v,recipe.carrier,int(p.age)-1).point
		to=current.point
		if not Delivery.resume_ready(v,recipe.carrier,int(p.age),extent(b,shape),target): return false
	elif p.has("vm")!=not code.is_empty(): return false
	elif not code.is_empty():
		if not VM.canonical(p.vm) or not VM.same_code(p.vm,code) or p.initial_shape!=recipe.carrier: return false
		var tr:Dictionary=p.get("trace",{})
		if VM.reactive(code):
			if not trace3_valid(code,recipe.carrier,origin,heading,int(p.age),tr) or Motor.unpack3(tr.targets.back()).distance_to(target)>0.003: return false
		elif p.has("trace"): return false
		from=VM.sample3(code,recipe.carrier,origin,heading,int(p.age)-1,tr).point
		var current:=VM.sample3(code,recipe.carrier,origin,heading,int(p.age),tr)
		if current.shape!=shape or not current.get("contact_enabled",true): return false
		to=current.point
	else:
		if p.has("trace"): return false
		from=point(a,move,shape,origin,heading,int(p.age)-1); to=point(a,move,shape,origin,heading,int(p.age))
	var t:=fraction(from,to,target,extent(b,Part.Formation.shape(recipe) if local else shape))
	return t>=0 and from.distance_to(Motor.unpack3(p.from))<0.003 and from.lerp(to,t).distance_to(Motor.unpack3(p.to))<0.003
static func visual_points(a:Dictionary,m:Dictionary,w=null)->Array:
	var p:Dictionary=m.attack.program; var shape:String=p.carrier; var local:=shape=="part_contact"
	var children:Array=[{"angle":0,"share":100}] if local else Carrier.children(p)
	var age:int=int(m.age)-int(p.get("delay",0))
	var out:Array=[]
	if age<0: return out
	for i in Delivery.visible_indices(p,age,int(m.attack.get("spent_children",0))):
		if int(m.attack.get("spent_children",0))&(1<<i): continue
		out.append(visual_state(a,m,i,w).point)
	return out

## 3D adapter to the shared VM and delivery slots.
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
static func code_for(p:Dictionary,bi:int)->Array:
	return Delivery.code(p,bi)
static func state3(p:Dictionary,bi:int,origin:Vector3,heading:Vector3,age:int,tr:Dictionary)->Dictionary:
	return VM.sample3(code_for(p,bi),p.carrier,origin,heading,age,tr)
static func normal3(f:Vector3,t:Vector3,center:Vector3,ext:Vector3,n:float)->Vector3:
	if n<=0.00001: return Vector3.ZERO
	var delta:=t-f
	for i in range(3):
		if absf(delta[i])<0.000001: continue
		var edge:float=(center[i]-ext[i]-f[i])/delta[i] if delta[i]>0 else (center[i]+ext[i]-f[i])/delta[i]
		if absf(edge-n)<0.00001:
			var normal:=Vector3.ZERO; normal[i]=-signf(delta[i]); return normal
	return Vector3.ZERO
static func obstacle(w,a:Dictionary,b:Dictionary,f:Vector3,t:Vector3,shape:String,ignored:Array=[])->Dictionary:
	var width:float=float(Carrier.spec(shape).width)
	if f.z<0 or t.z<0:
		if not Water.open_segment(w,f,t): return {"fraction":0.0}
		# Test the above-water portion with the same terrain/guard geometry.
		if (f.z<0)!=(t.z<0):
			var boundary:=f.lerp(t,-f.z/(t.z-f.z))
			var dry_from:=boundary if f.z<0 else f
			var dry_to:=t if f.z<0 else boundary
			var wall:=obstacle(w,a,b,dry_from,dry_to,shape,ignored)
			if not wall.is_empty(): return {"fraction":0.0}
		var nearest:=2.0
		for other in w.SpatialMotion.carrier_candidates(w,f,t,Vector3.ONE*width):
			if other.uid in [a.uid,b.uid] or other.uid in ignored or other.has("underground") or not w.visible_body(other): continue
			var at:=Motor.point3(w,other)
			var n:=fraction(f,t,at,extent(other,shape))
			if n>=0: nearest=minf(nearest,n)
		return {"fraction":nearest} if nearest<=1 else {}
	if t.z<0 or t.z>244 or not w.inside(Vector2i(roundi(t.x/32.0),roundi(t.y/32.0))): return {"fraction":0.0}
	var best:Dictionary={}; var nearest:=2.0
	var low:=Vector2i(floori(minf(f.x,t.x)/32.0),floori(minf(f.y,t.y)/32.0))-Vector2i(3,3)
	var high:=Vector2i(ceili(maxf(f.x,t.x)/32.0),ceili(maxf(f.y,t.y)/32.0))+Vector2i(3,3)
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var r:Dictionary=w.resources.get(w.resource_at(Vector2i(x,y)),{})
			if not w.Entities.solid(r): continue
			var trunk:Vector3=w.Entities.trunk(r); var ext:=trunk+Vector3.ONE*width; var center:=Vector3(x*32,y*32,trunk.z)
			var n:=fraction(f,t,center,ext)
			if n>=0 and n<nearest:
				nearest=n; best={"fraction":n,"center":Motor.pack3(center),"extent":Motor.pack3(ext),"normal":Motor.pack3(normal3(f,t,center,ext,n))}
	for other in w.SpatialMotion.carrier_candidates(w,f,t,Vector3.ONE*width):
		if other.uid in [a.uid,b.uid] or other.uid in ignored or other.has("underground") or not w.visible_body(other): continue
		var n:=fraction(f,t,Motor.point3(w,other),extent(other,shape))
		if n>=0 and n<nearest: nearest=n; best={"fraction":n}
	if best.is_empty() and not w.Habitat.sight_clear(w,f,t): return {"fraction":0.0}
	return best
static func trace3_valid(code:Array,shape:String,origin:Vector3,heading:Vector3,age:int,tr:Variant)->bool:
	if not tr is Dictionary or tr.size()!=2+(1 if tr.has("sensors") else 0) or not tr.get("targets") is Array or tr.targets.size()!=age or age<0 or age>Carrier.MAX_AGE or not tr.get("bounces") is Array or tr.bounces.size()>2: return false
	for pos in tr.targets:
		if not Motor.valid_triple(pos,Coordinates.MAX_COORD): return false
	if not VM.sensors_valid(code,tr,age): return false
	var prior:Dictionary={"targets":tr.targets,"bounces":[]}; var last:=0
	if tr.has("sensors"): prior.sensors=tr.sensors
	for row in tr.bounces:
		if not row is Dictionary or row.size()!=4 or not VM.integer(row.get("age")) or row.age<=last or row.age>age or not Motor.valid_triple(row.get("center"),Coordinates.MAX_COORD) or not Motor.valid_triple(row.get("extent"),128) or not Motor.valid_triple(row.get("normal"),1): return false
		var normal:=Motor.unpack3(row.normal); var ext:=Motor.unpack3(row.extent)
		if ext.x<=0 or ext.y<=0 or ext.z<=0 or absf(normal.x)+absf(normal.y)+absf(normal.z)!=1.0: return false
		var f:Vector3=VM.sample3(code,shape,origin,heading,int(row.age)-1,prior).point
		var sample:=VM.sample3(code,shape,origin,heading,int(row.age),prior)
		var t:Vector3=sample.point; var center:=Motor.unpack3(row.center); var n:=fraction(f,t,center,ext)
		if sample.reflect_left<=0 or sample.anchored or n<0 or normal3(f,t,center,ext,n)!=normal: return false
		prior.bounces.append(row); last=int(row.age)
	return true
static func valid_pending(p:Dictionary,age:int,s:Dictionary,uid:String)->bool:
	if p.has("vm_traces") or not Carrier.valid_pending(p,age,s,uid,false): return false
	var elapsed:=maxi(0,age-int(p.program.get("delay",0)))
	if not p.has("air_traces"): return not Carrier.reactive(p.program) or elapsed==0
	if not Carrier.reactive(p.program) or not p.air_traces is Dictionary or not Motor.valid_triple(p.get("air_base_heading"),1): return false
	var list:=Carrier.children(p.program)
	for key in p.air_traces:
		if not Delivery.valid_branch_key(key,list.size()): return false
		var bi:=int(key); var code:=code_for(p.program,bi); var tr:Variant=p.air_traces[key]
		if not VM.reactive(code) or not tr is Dictionary or not tr.get("targets") is Array: return false
		var n:int=tr.targets.size(); var h:=Motor.unpack3(p.air_base_heading).rotated(Vector3.BACK,deg_to_rad(Delivery.initial_angle(p.program,bi)))
		if n>elapsed or (not int(p.get("spent_children",0))&(1<<bi) and n!=elapsed) or not trace3_valid(code,p.program.carrier,Motor.unpack3(p.origin),h,n,tr): return false
	return true
static func record_dynamic_targets(w,a:Dictionary,b:Dictionary,m:Dictionary,age:int)->void:
	var p:Dictionary=m.attack.program
	if age<=0 or age>Carrier.MAX_AGE: return
	for bi in range(Carrier.children(p).size()):
		if int(m.attack.get("spent_children",0))&(1<<bi) or not VM.reactive(code_for(p,bi)): continue
		if not m.attack.has("air_traces"): m.attack.air_traces={}
		m.attack.air_base_heading=m.air_heading.duplicate()
		var key:=str(bi)
		if not m.attack.air_traces.has(key): m.attack.air_traces[key]={"targets":[],"bounces":[]}
		var tr:Dictionary=m.attack.air_traces[key]
		if tr.targets.size()==age-1:
			tr.targets.append(Motor.pack3(Motor.point3(w,b)))
			VM.record_sensors(w,a,b,code_for(p,bi),tr)
static func sweep_dynamic(w,a:Dictionary,b:Dictionary,m:Dictionary,only_branch:int=-1)->Dictionary:
	var p:Dictionary=m.attack.program; var age:=int(m.age)-int(p.get("delay",0))
	if age<=0: return {"reason":"","proof":{}}
	var origin:=Motor.unpack3(m.attack.origin); var base_heading:=Motor.unpack3(m.air_heading); var target:=Motor.point3(w,b); var list:=Carrier.children(p)
	if not Delivery.perform_merge(w,a,m,age,true):
		m.attack.spent_children=(1<<list.size())-1
		return {"reason":"missed","proof":{}}
	var gone:=int(m.attack.get("spent_children",0)); var last:Dictionary={}
	for i in range(list.size()):
		if only_branch>=0 and only_branch!=i: continue
		if gone&(1<<i): continue
		if age>Delivery.branch_limit(p,i):
			gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
		var child:Dictionary=list[i]; var code:=code_for(p,i); var h:=base_heading.rotated(Vector3.BACK,deg_to_rad(Delivery.initial_angle(p,i)))
		var tr:Dictionary={}
		if VM.reactive(code):
			if not m.attack.has("air_traces"): m.attack.air_traces={}
			m.attack.air_base_heading=m.air_heading.duplicate()
			var key:=str(i)
			if not m.attack.air_traces.has(key): m.attack.air_traces[key]={"targets":[],"bounces":[]}
			tr=m.attack.air_traces[key]
			if tr.targets.size()==age-1:
				tr.targets.append(Motor.pack3(target))
				VM.record_sensors(w,a,b,code,tr)
		if not Delivery.armed(p,i,age,gone):
			if Delivery.active(p) and not m.attack.has("life_steps"): m.attack.life_steps={}
			if not Delivery.representative(p,i,age,gone): continue
			var before:=state3(p,i,origin,h,age-1,tr); var after:=state3(p,i,origin,h,age,tr)
			var f:Vector3=before.point; var t:Vector3=after.point; var shape:String=after.shape
			var n:=fraction(f,t,target,extent(b,shape)); var end:=f.lerp(t,n) if n>=0 else t
			var wall:=obstacle(w,a,b,f,end,shape)
			var stem:Dictionary={"origin":Motor.pack3(origin),"base_heading":Motor.pack3(base_heading),"from":Motor.pack3(f),"to":Motor.pack3(end),"age":age,"shape":shape,"branch":i,"share":Delivery.weight(p,i,age,gone),"angle":int(child.angle),"delay":int(p.get("delay",0)),"vm":code,"initial_shape":p.carrier}
			if p.has("topology"): stem.topology_mask=Delivery.Topology.mask(p,i,age)&~gone
			if VM.reactive(code): stem.trace=tr.duplicate(true)
			if Guard.intercept(w,a,m,stem,float(wall.get("fraction",-1.0)),{},i,0) or not wall.is_empty() or n>=0:
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked",true)
			continue
		var life:=Delivery.policy(p,i); var slot:=0; var enabled:=true; var ignored:Array=[]
		if Delivery.active(p):
			if not m.attack.has("life_steps"): m.attack.life_steps={}
			if int(m.attack.life_steps.get(str(i),0))>=age: continue
			m.attack.life_steps[str(i)]=age
			if life.get("mode")=="pulse": slot=Delivery.due(life,age); enabled=slot>=0
			elif life.get("mode") in ["pierce","sequence"]: ignored=Delivery.seen_targets(p,m.attack.branch_rows,i); slot=ignored.size(); enabled=b.uid not in ignored
		var restart:=Delivery.resume_update(w,a,b,m,i,age,true)
		if not restart.is_empty():
			if age<=int(restart.age): continue
			if not Delivery.resume_shape(restart,age):
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			if restart.has("trace") and restart.trace.uid!=b.uid:
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			if Delivery.return_step(life,slot):
				ignored=ignored.filter(func(x):return x!=b.uid)
				enabled=Delivery.resume_ready(restart,p.carrier,age,extent(b,str(Delivery.resume_state(restart,p.carrier,age).shape)),target)
		var source:=Delivery.anchor(w,m,i)
		var proof:Dictionary={}
		if not source.is_empty():
			if source.target!=b.uid or b.hp<=0: gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			slot=Delivery.seen_targets(p,m.attack.branch_rows,i).size()
			var original:Dictionary=source.rt.air_contact
			if slot>=Delivery.count(p,i): gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			if age-int(original.age)!=Delivery.attach_delay(life,slot): continue
			var center:=Delivery.attached_center3(source,target)
			if not obstacle(w,a,b,center,center,original.shape).is_empty(): gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			proof=original.duplicate(true)
			var at:Array=source.rt.target.duplicate(); at.append(source.rt.target_z)
			proof.attachment={"serial":int(source.serial),"uid":b.uid,"age":age,"at":at,"center":Motor.pack3(center)}
		else:
			var previous:=state3(p,i,origin,h,age-1,tr) if restart.is_empty() else Delivery.resume_state(restart,p.carrier,age-1)
			var current:=state3(p,i,origin,h,age,tr) if restart.is_empty() else Delivery.resume_state(restart,p.carrier,age)
			var f:Vector3=previous.point; var t:Vector3=current.point; var shape:String=current.shape
			var n:=fraction(f,t,target,extent(b,shape)) if enabled and current.get("contact_enabled",true) else -1.0
			var end:=f.lerp(t,n) if n>=0 else t
			var wall:=obstacle(w,a,b,f,end,shape,ignored)
			proof={"origin":Motor.pack3(origin),"base_heading":Motor.pack3(base_heading),"from":Motor.pack3(f),"to":Motor.pack3(end),"age":age,"shape":shape,"branch":i,"share":Delivery.weight(p,i,age,gone),"angle":int(child.angle),"delay":int(p.get("delay",0))}
			if p.has("topology"): proof.topology_mask=Delivery.Topology.mask(p,i,age)&~gone
			if not restart.is_empty():
				proof.resume=restart.duplicate(true)
				if restart.has("vm"): proof.initial_shape=p.carrier
			elif not code.is_empty():
				proof.vm=code.duplicate(true); proof.initial_shape=p.carrier
				if VM.reactive(code): proof.trace=tr.duplicate(true)
			if Delivery.detachable(p): proof.long_field=true
			var spent:=Delivery.spent_slots(p,i,age,m.attack.get("branch_rows",[]))
			if Guard.intercept(w,a,m,proof,float(wall.get("fraction",-1.0)),{},i,spent):
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			if not wall.is_empty():
				if wall.has("normal") and current.reflect_left>0 and not current.anchored and Motor.unpack3(wall.normal)!=Vector3.ZERO and f.distance_to(t)>0.001:
					tr.bounces.append({"age":age,"center":wall.center,"extent":wall.extent,"normal":wall.normal})
					w.event("skill_reflected",a.uid,{"session":w.duel_of(a.uid),"attack":m.attack.id,"age":age,"center":wall.center,"normal":wall.normal})
					continue
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			if n<0:
				if life.get("mode")=="pulse" and age>=int(life.start)+int(life.interval)*(int(life.count)-1): gone=Delivery.consume(w,a,m,i,age,gone,"blocked")
				continue
		if Delivery.active(p): proof.life_slot=slot
		if Delivery.detachable(p): proof.long_field=true
		last=proof
		if p.get("multi",false):
			if slot+1>=Delivery.count(p,i): gone=Delivery.consume(w,a,m,i,age,gone,"contact")
			m.attack.spent_children=gone
		return {"reason":"contact","proof":proof}
	if only_branch<0:
		if age>=Carrier.MAX_AGE: gone|=Delivery.short_mask(p)
		if age>=Delivery.max_age(p): gone=(1<<list.size())-1
	elif age>=Delivery.branch_limit(p,only_branch):
		gone|=1<<only_branch
	m.attack.spent_children=gone
	return {"reason":"missed" if gone==(1<<list.size())-1 else "","proof":last}
static func visual_state(a:Dictionary,m:Dictionary,bi:int,w=null)->Dictionary:
	var p:Dictionary=m.attack.program; var h:=Motor.unpack3(m.air_heading).rotated(Vector3.BACK,deg_to_rad(Delivery.initial_angle(p,bi)))
	var age:=int(m.age)-int(p.get("delay",0)); var origin:=Motor.unpack3(m.attack.origin)
	if p.carrier=="part_contact": return {"point":Part.program_state(a,p,origin,h,age,m.attack.get("body_trace",{})).point,"shape":p.carrier,"heading":h}
	var source:=Delivery.anchor(w,m,bi) if w!=null else {}
	if not source.is_empty() and w.animals.has(source.target):
		return {"point":Delivery.attached_center3(source,Motor.point3(w,w.animals[source.target])),"shape":source.rt.air_contact.shape,"heading":h}
	var restart:=Delivery.resume_for(w,m,bi) if w!=null else {}
	if not restart.is_empty(): return Delivery.resume_state(restart,p.carrier,age)
	return state3(p,bi,origin,h,age,m.attack.get("air_traces",{}).get(str(bi),{}))
static func visual_shapes(a:Dictionary,m:Dictionary,w=null)->Array:
	var out:Array=[]
	if int(m.age)<int(m.attack.program.get("delay",0)): return out
	for i in Delivery.visible_indices(m.attack.program,int(m.age)-int(m.attack.program.get("delay",0)),int(m.attack.get("spent_children",0))):
		if not int(m.attack.get("spent_children",0))&(1<<i): out.append(visual_state(a,m,i,w).shape)
	return out
static func visual_headings(a:Dictionary,m:Dictionary,w=null)->Array:
	var out:Array=[]
	if int(m.age)<int(m.attack.program.get("delay",0)): return out
	for i in Delivery.visible_indices(m.attack.program,int(m.age)-int(m.attack.program.get("delay",0)),int(m.attack.get("spent_children",0))):
		if not int(m.attack.get("spent_children",0))&(1<<i):
			var h:Vector3=visual_state(a,m,i,w).heading; out.append(Vector2(h.x,h.y-h.z).normalized())
	return out
