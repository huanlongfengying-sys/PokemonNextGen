extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Shared finite carrier sweep. Ground net is the first actual adapter.
const Guard=preload("res://runtime/ecology/ecology_skill_guard_field.gd")
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Reactions=preload("res://runtime/ecology/ecology_skill_material.gd")
const SPEED:=144.0
const RANGE:=144.0
const WIDTH:=12.0
const MAX_AGE:=60
const SLOW_TICKS:=120
# Same swept carrier pipeline, shape-dependent width/speed only.
const SPECS={"net":{"speed":144.0,"width":12.0},"ball":{"speed":180.0,"width":7.0},"line":{"speed":192.0,"width":4.0},"cloud":{"speed":108.0,"width":18.0}}
static func shape_of(attack:Dictionary)->String:
	return str(attack.get("program",{}).get("carrier",attack.get("initial_shape",attack.get("shape","net"))))
static func spec(shape:String)->Dictionary:
	if shape.begins_with("attached:"):
		return {"speed":0.0,"width":clampf(float(shape.trim_prefix("attached:"))/100.0,3.0,24.0)}
	return SPECS.get(shape,SPECS.net)
static func code_of(attack:Dictionary)->Array:
	if attack.has("resume"): return []
	var p:Dictionary=attack.get("program",{})
	var code:Array=p.get("vm",attack.get("vm",[]))
	return VM.lower_material(code,Delivery.Chemistry.motion_properties(p)) if p.has("mix") and VM.has_material(code) else code
static func contact_enabled(attack:Dictionary,heading:Vector2,age:int)->bool:
	if attack.has("resume"):
		if not VM.has_contact_window(attack.resume.get("vm",[])): return true
		return Delivery.resume_state(attack.resume,shape_of(attack),age).contact_enabled
	var code:=code_of(attack)
	if code.is_empty(): return true
	var origin:=Motor.unpack3(attack.origin)
	return VM.sample(code,shape_of(attack),Vector2(origin.x,origin.y),heading,age,attack.get("trace",{})).contact_enabled
static func current_shape(attack:Dictionary,age:int)->String:
	if attack.has("resume"): return str(Delivery.resume_state(attack.resume,shape_of(attack),age).shape)
	var code:=code_of(attack)
	if code.is_empty(): return shape_of(attack)
	var origin:=Motor.unpack3(attack.get("origin",[0,0,0]))
	var heading:=Motor.unpack(attack.get("vm_heading",attack.get("heading",[1,0])))
	return str(VM.sample(code,shape_of(attack),Vector2(origin.x,origin.y),heading,age,attack.get("trace",{})).shape)
static func point(attack:Dictionary,heading:Vector2,age:int)->Vector2:
	if attack.has("resume"): return Delivery.resume_state(attack.resume,shape_of(attack),age).point
	var origin:=Motor.unpack3(attack.origin)
	var code:=code_of(attack)
	if not code.is_empty(): return VM.sample(code,shape_of(attack),Vector2(origin.x,origin.y),heading,age,attack.get("trace",{})).point
	return Vector2(origin.x,origin.y)+heading*float(spec(shape_of(attack)).speed)*Motor.DT*clampi(age,0,MAX_AGE)
static func fraction(b:Dictionary,from:Vector2,to:Vector2,target:Vector2,shape:String="net")->float:
	var body:=Body.collision_volume(b)
	return swept_box(from,to,target,Vector2(body.x,body.y)+Vector2.ONE*float(spec(shape).width))
static func live_fraction(w,b:Dictionary,from:Vector2,to:Vector2,target:Vector2,shape:String="net")->float:
	# Ground carriers have a finite vertical cross-section, not infinite height.
	if Motor.Jump.active(b) and absf(Motor.point3(w,b).z)>Body.collision_volume(b).z+float(spec(shape).width): return -1.0
	return fraction(b,from,to,target,shape)
static func swept_box(from:Vector2,to:Vector2,target:Vector2,extent:Vector2)->float:
	var d:=to-from; var low:=0.0; var high:=1.0
	for axis in range(2):
		if absf(d[axis])<0.000001:
			if absf(from[axis]-target[axis])>extent[axis]: return -1.0
			continue
		var x:float=(target[axis]-extent[axis]-from[axis])/d[axis]
		var y:float=(target[axis]+extent[axis]-from[axis])/d[axis]
		low=maxf(low,minf(x,y)); high=minf(high,maxf(x,y))
		if low>high: return -1.0
	return low if low<=1.0 and high>=0.0 else -1.0
static func sweep_one(w,a:Dictionary,b:Dictionary,m:Dictionary,enabled:bool=true,ignored:Array=[],bi:int=0,spent:int=0)->Dictionary:
	var heading:=Motor.unpack(m.heading)
	var age:=clampi(int(m.age),1,Delivery.max_age(m.attack.program))
	var from:=point(m.attack,heading,age-1); var to:=point(m.attack,heading,age)
	if VM.reactive(code_of(m.attack)): m.attack.vm_heading=m.heading.duplicate()
	var shape:=current_shape(m.attack,age); var target:=Motor.point(b); var t:=live_fraction(w,b,from,to,target,shape) if enabled and not w.Realtime.SpaceSkill.phased(w,b) and contact_enabled(m.attack,heading,age) else -1.0
	var end:=from.lerp(to,t) if t>=0 else to
	var proof:={"from":Motor.pack(from),"to":Motor.pack(end),"origin":m.attack.origin.duplicate(),"heading":m.heading.duplicate(),"age":age,"shape":shape}
	if m.attack.has("topology_live_mask"): proof.topology_mask=m.attack.topology_live_mask
	if Delivery.detachable(m.attack.program): proof.long_field=true
	if m.attack.has("resume"):
		proof.resume=m.attack.resume.duplicate(true)
		if m.attack.resume.has("vm"): proof.initial_shape=shape_of(m.attack)
	if not code_of(m.attack).is_empty():
		proof.vm=code_of(m.attack).duplicate(true); proof.initial_shape=shape_of(m.attack)
		if VM.reactive(code_of(m.attack)): proof.trace=m.attack.trace.duplicate(true)
	var contact:Dictionary={} if a.has("underground") else Reactions.choose(w,a,from,end,shape,m.attack.program,m.attack.get("resume",{}),age)
	var blocker:=first_blocker(w,a,b,from,end,shape,ignored)
	if Guard.intercept(w,a,m,proof,blocker,contact,bi,spent): return {"reason":"blocked","proof":proof}
	if not contact.is_empty() and (blocker<0 or from.distance_to(Motor.unpack(contact.at))<=from.distance_to(end)*blocker+0.001):
		proof.material=contact
		return {"reason":"blocked","proof":proof}
	if blocker>=0:
		if VM.reactive(code_of(m.attack)):
			var origin:=Motor.unpack3(m.attack.origin)
			var state:=VM.sample(code_of(m.attack),shape_of(m.attack),Vector2(origin.x,origin.y),heading,age,m.attack.trace)
			if state.reflect_left>0 and not state.anchored:
				var wall:=cave_terrain_hit(w,w.caves[a.underground.cave],from,end,shape) if a.has("underground") else terrain_hit(w,from,end,shape)
				if not wall.is_empty() and absf(float(wall.fraction)-blocker)<0.0001 and wall.fraction>0.00001 and from.distance_to(to)>0.001:
					var row:Dictionary={"age":age,"normal":wall.normal,"cell":wall.cell,"extent":wall.extent}
					m.attack.trace.bounces.append(row)
					w.event("skill_reflected",a.uid,{"session":w.duel_of(a.uid),"attack":m.attack.id,"age":age,"cell":wall.cell,"normal":wall.normal})
					return {"reason":"missed" if age>=MAX_AGE else "","proof":{}}
		return {"reason":"blocked","proof":proof}
	if t>=0: return {"reason":"contact","proof":proof}
	return {"reason":"missed" if age>=Delivery.max_age(m.attack.program) else "","proof":proof}
static func first_blocker(w,a:Dictionary,b:Dictionary,from:Vector2,end:Vector2,shape:String,ignored:Array=[])->float:
	if a.has("underground"):
		var id:String=a.underground.cave
		var cave:Dictionary=w.caves.get(id,{})
		if cave.is_empty() or b.get("underground",{}).get("cave")!=id: return 0.0
		var width:float=float(spec(shape).width)
		var nearest:=float(cave_terrain_hit(w,cave,from,end,shape).get("fraction",-1.0))
		if w.cave_player.get("cave","")==id:
			for field in ["cell","previous"]:
				if w.cave_player.has(field):
					var f:=swept_box(from,end,Vector2(w.Caves.pos(w.cave_player[field]))*32.0,Vector2.ONE*(16.0+width))
					if f>=0 and (nearest<0 or f<nearest): nearest=f
		for other in w.animals.values():
			if other.uid in [a.uid,b.uid] or other.uid in ignored or other.get("underground",{}).get("cave")!=id or not other.alive: continue
			var f:=fraction(other,from,end,Motor.point(other),shape)
			if f>=0 and (nearest<0 or f<nearest): nearest=f
		return nearest
	var nearest:=terrain_fraction(w,from,end,shape)
	var fast:bool=w.get_meta("exact_carrier_broadphase",true) and w.expanded_formal_kanto
	var width:float=float(spec(shape).width)
	var low:=from.min(end);var high:=from.max(end)
	# The ground compatibility point can differ from its continuous
	# spatial point by at most a cell. Include that conservative margin.
	for other in w.SpatialMotion.carrier_candidates(w,Vector3(from.x,from.y,0),Vector3(end.x,end.y,0),Vector3(width+32.0,width+32.0,1000000.0)):
		if other.uid in [a.uid,b.uid] or other.uid in ignored or not other.alive or other.has("containment") or other.is_egg or other.attached!="" or other.has("underground"):continue
		var at:=Motor.point(other)
		if fast:
			# Swept AABB broad phase, as used by the shared motion kernel.
			# Exact current body dimensions, inclusive contact boundaries.
			var body:Vector3=w.SpatialMotion.cached_shape(w,other)[0]
			var e:=Vector2(body.x,body.y)+Vector2.ONE*width
			if at.x+e.x<low.x or at.x-e.x>high.x or at.y+e.y<low.y or at.y-e.y>high.y:continue
		if (not Motor.Jump.active(other) and Motor.point3(w,other).z>16) or w.Realtime.SpaceSkill.phased(w,other):continue
		var f:=live_fraction(w,other,from,end,at,shape)
		if f>=0 and (nearest<0 or f<nearest): nearest=f
	return nearest
static func valid_contact(b:Dictionary,p:Variant,target:Vector2)->bool:
	var age_limit:=MAX_AGE
	if p is Dictionary and p.get("long_field",false)==true:
		age_limit=Delivery.FIELD_MAX_AGE; p=p.duplicate(false); p.erase("long_field")
	if p is Dictionary and p.has("attachment"):
		var a:Variant=p.attachment
		if not a is Dictionary or not Motor.valid_pair(a.get("at"),Coordinates.MAX_COORD) or not Motor.valid_pair(a.get("center"),Coordinates.MAX_COORD) or not Motor.valid_pair(p.get("to"),Coordinates.MAX_COORD): return false
		var center:=target+Motor.unpack(p.to)-Motor.unpack(a.at)
		var vol:=Body.collision_volume(b); var extent:=Vector2(vol.x,vol.y)+Vector2.ONE*(float(spec(str(p.get("shape","net"))).width)+0.002)
		if center.distance_to(Motor.unpack(a.center))>0.002 or swept_box(center,center,target,extent)<0: return false
		target=Motor.unpack(a.at); p=p.duplicate(false); p.erase("attachment")
	if p is Dictionary and p.has("life_slot"):
		p=p.duplicate(false); p.erase("life_slot"); p.erase("pulse_rank")
	if p is Dictionary and p.has("resume") and (not Delivery.resume_shape(p.resume,int(p.get("age",0))) or p.resume.origin.size()!=2 or p.has("vm") or p.has("trace") or p.has("initial_shape")!=p.resume.has("vm")): return false
	if not p is Dictionary or p.size()-(1 if p.has("topology_mask") else 0)-(1 if p.has("resume") else 0)-(1 if p.has("resume") and p.resume.has("vm") else 0) not in [5,6,8,9,10,12,13] or p.get("shape","net") not in SPECS or not Motor.valid_pair(p.get("from"),Coordinates.MAX_COORD) or not Motor.valid_pair(p.get("to"),Coordinates.MAX_COORD) or not Motor.valid_triple(p.get("origin"),Coordinates.MAX_COORD) or not Motor.valid_pair(p.get("heading"),1) or not p.get("age") is float and not p.get("age") is int: return false
	var age:=int(p.age); var heading:=Motor.unpack(p.heading)
	if age<1 or age>age_limit or age!=p.age or absf(heading.length()-1)>0.001 or absf(float(p.origin[2]))>0.001: return false
	if p.has("vm") and (not p.get("initial_shape") in SPECS or not VM.canonical(p.vm)  ): return false
	if p.has("vm") and VM.reactive(p.vm):
		if not valid_trace(p,age,heading) or Motor.unpack(p.trace.targets[-1]).distance_to(target)>0.002: return false
	elif p.has("trace"): return false
	if current_shape(p,age)!=p.get("shape","net") or not contact_enabled(p,heading,age): return false
	var from:=point(p,heading,age-1); var to:=point(p,heading,age)
	if p.has("resume"):
		var v:Dictionary=p.resume
		if v.has("trace") and Motor.unpack(v.trace.targets.back()).distance_to(target)>0.002: return false
		var vol:=Body.collision_volume(b)
		if not Delivery.resume_ready(v,shape_of(p),age,Vector2(vol.x,vol.y)+Vector2.ONE*float(spec(p.shape).width),target): return false
	var t:=fraction(b,from,to,target,current_shape(p,age))
	return t>=0 and from.distance_to(Motor.unpack(p.from))<0.002 and from.lerp(to,t).distance_to(Motor.unpack(p.to))<0.002
## Unlike the sight ray, a carrier step includes its endpoints. Swept
## collision uses the same actual trunk extents as the existing environment.
static func terrain_clear(w,from:Vector2,to:Vector2,shape:String="net")->bool:
	return terrain_fraction(w,from,to,shape)<0
## Slab entry face for the same swept collision box. Only a genuine
## outside-to-inside entry may reflect; an expanded shape already inside
## an obstacle is blocked rather than granted a free escape.
static func box_face(from:Vector2,to:Vector2,center:Vector2,extent:Vector2)->Dictionary:
	var t:=swept_box(from,to,center,extent)
	if t<=0.00001: return {}
	var d:=to-from; var normal:=Vector2.ZERO
	for axis in range(2):
		if absf(d[axis])<0.000001: continue
		var entry:float=(center[axis]-extent[axis]-from[axis])/d[axis] if d[axis]>0.0 else (center[axis]+extent[axis]-from[axis])/d[axis]
		if absf(entry-t)<0.00001:
			normal[axis]=-signf(d[axis]); break
	return {"fraction":t,"normal":Motor.pack(normal)} if normal!=Vector2.ZERO else {}
static func terrain_hit(w,from:Vector2,to:Vector2,shape:String)->Dictionary:
	var low:=Vector2i(floori(minf(from.x,to.x)/32.0),floori(minf(from.y,to.y)/32.0))-Vector2i(3,3)
	var high:=Vector2i(ceili(maxf(from.x,to.x)/32.0),ceili(maxf(from.y,to.y)/32.0))+Vector2i(3,3)
	if not w.inside(Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))): return {"fraction":0.0}
	var nearest:Dictionary={}
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var cell:=Vector2i(x,y)
			var r:Dictionary=w.resources.get(w.resource_at(cell),{})
			if not w.Entities.solid(r): continue
			var trunk:Vector3=w.Entities.trunk(r); var extent:=Vector2(trunk.x,trunk.y)+Vector2.ONE*float(spec(shape).width)
			var f:=swept_box(from,to,Vector2(cell*32),extent)
			if f<0 or (not nearest.is_empty() and f>=nearest.fraction): continue
			nearest={"fraction":f,"cell":w.xy(cell),"extent":Motor.pack(extent),"normal":box_face(from,to,Vector2(cell*32),extent).get("normal",[0,0])}
	return nearest
## Same swept slab entry as surface geometry; local cave cells own walls.
static func cave_terrain_hit(w,cave:Dictionary,from:Vector2,to:Vector2,shape:String)->Dictionary:
	var extent:=Vector2.ONE*(16.0+float(spec(shape).width))
	var low:Vector2i=w.Caves.local_cell(Vector2(minf(from.x,to.x),minf(from.y,to.y))-extent)-Vector2i.ONE
	var high:Vector2i=w.Caves.local_cell(Vector2(maxf(from.x,to.x),maxf(from.y,to.y))+extent)+Vector2i.ONE
	var nearest:Dictionary={}
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var cell:=Vector2i(x,y)
			if not w.Caves.tile(cave,cell).is_empty(): continue
			var f:=swept_box(from,to,Vector2(cell*32),extent)
			if f<0 or (not nearest.is_empty() and f>=nearest.fraction): continue
			nearest={"fraction":f,"cell":w.xy(cell),"extent":Motor.pack(extent),"normal":box_face(from,to,Vector2(cell*32),extent).get("normal",[0,0])}
	return nearest
static func terrain_fraction(w,from:Vector2,to:Vector2,shape:String="net")->float:
	return float(terrain_hit(w,from,to,shape).get("fraction",-1.0))
static func valid_trace(attack:Dictionary,age:int,heading:Vector2)->bool:
	var trace:Variant=attack.get("trace")
	if not VM.trace_shape(trace,age) or not VM.sensors_valid(code_of(attack),trace,age): return false
	var o:=Motor.unpack3(attack.origin); var origin:=Vector2(o.x,o.y); var code:=code_of(attack)
	var prior:Dictionary={"targets":trace.targets,"bounces":[]}
	if trace.has("sensors"): prior.sensors=trace.sensors
	for row in trace.bounces:
		var n:=int(row.age)
		var from:Vector2=VM.sample(code,shape_of(attack),origin,heading,n-1,prior).point
		var sample:=VM.sample(code,shape_of(attack),origin,heading,n,prior)
		if sample.reflect_left<=0 or sample.anchored: return false
		var face:=box_face(from,sample.point,Motor.unpack(row.cell)*32.0,Motor.unpack(row.extent))
		if face.is_empty() or Motor.unpack(face.normal).distance_to(Motor.unpack(row.normal))>0.00001: return false
		prior.bounces.append(row)
	return true
static func children(recipe:Dictionary)->Array:
	return recipe.get("split",[{"angle":0,"share":100}])
## Each paid child may override the inherited instruction stream. Its
## share of the parent's SP is unchanged and it cannot mint more energy.
static func branch_attack(attack:Dictionary,index:int)->Dictionary:
	var list:=children(attack.program)
	if index<0 or index>=list.size(): return attack
	var child:=attack.duplicate(false); child.program=attack.program.duplicate(false)
	if attack.program.get("carrier")=="compound":
		var activation:Dictionary=attack.get("compound_activations",{}).get(str(index),{})
		child.program=preload("res://runtime/ecology/ecology_skill_capabilities.gd").activated_leaf(attack.program,index,activation)
		if not activation.is_empty(): child.origin=activation.origin+[0.0] if activation.origin.size()==2 else activation.origin.duplicate()
		child.trace=attack.get("compound_traces",{}).get(str(index),{})
		return child
	var code:=Delivery.code(attack.program,index)
	if not code.is_empty(): child.program.vm=code
	if VM.reactive(code_of(child)):
		var traces:Dictionary=attack.get("vm_traces",{})
		child.trace=traces.get(str(index),{"targets":[],"bounces":[]})
		if attack.has("vm_base_heading"): child.vm_heading=Motor.pack(Motor.unpack(attack.vm_base_heading).rotated(deg_to_rad(Delivery.initial_angle(attack.program,index))))
	return child
static func reactive(recipe:Dictionary)->bool:
	for i in range(children(recipe).size()):
		if VM.reactive(Delivery.code(recipe,i)): return true
	return false
## Each reactive group branch has its own target lock. An intervening
## unrelated body is still a physical blocker, not a fabricated target.
static func lock_candidate(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,bi:int,tr:Dictionary,age:int)->Dictionary:
	var p:Dictionary=m.attack.program
	var ignored:Array=[]
	if Delivery.policy(p,bi).get("mode") in ["pierce","sequence"]:
		ignored=Delivery.seen_targets(p,m.attack.get("branch_rows",[]),bi)
	var source:=Delivery.anchor(w,m,bi)
	if not source.is_empty(): return w.animals[source.target]
	var previous:String=tr.get("locks",[""]).back() if not tr.get("locks",[]).is_empty() else ""
	if previous!="" and previous not in ignored and previous in s.ids and w.Realtime.Group.opposing(s,a.uid,previous) and w.animals[previous].alive and w.animals[previous].hp>0: return w.animals[previous]
	var heading:=Motor.unpack(m.heading).rotated(deg_to_rad(Delivery.initial_angle(p,bi)))
	var start:=point(branch_attack(m.attack,bi),heading,age-1)
	var direction:=heading
	if age>1:
		var prev:=point(branch_attack(m.attack,bi),heading,age-2)
		if start.distance_to(prev)>0.001: direction=(start-prev).normalized()
	var ids:Array=s.ids.duplicate(); ids.sort()
	var chosen:=b; var best:=INF
	for uid in ids:
		if uid in ignored or not w.Realtime.Group.opposing(s,a.uid,uid): continue
		var candidate:Dictionary=w.animals[uid]
		if not candidate.alive or candidate.hp<=0: continue
		var offset:=Motor.point(candidate)-start
		var score:=absf(direction.angle_to(offset))*1000.0+offset.length()
		if score<best: best=score; chosen=candidate
	return chosen
static func record_targets(w,a:Dictionary,m:Dictionary,b:Dictionary,age:int)->void:
	if age<=0 or age>MAX_AGE or not reactive(m.attack.program): return
	if not m.attack.has("vm_traces"): m.attack.vm_traces={}
	m.attack.vm_base_heading=m.heading.duplicate()
	var list:=children(m.attack.program)
	for i in range(list.size()):
		if int(m.attack.get("spent_children",0))&(1<<i) or not VM.reactive(Delivery.code(m.attack.program,i)): continue
		var key:=str(i)
		if not m.attack.vm_traces.has(key): m.attack.vm_traces[key]={"targets":[],"bounces":[]}
		var tr:Dictionary=m.attack.vm_traces[key]
		if tr.targets.size()==age-1:
			var s:Dictionary=w.duels[w.duel_of(a.uid)]
			if s.get("group",false):
				if not tr.has("locks"): tr.locks=[]
				var target:=lock_candidate(w,s,a,b,m,i,tr,age)
				tr.locks.append(target.uid); tr.targets.append(Motor.pack(Motor.point(target)))
				VM.record_sensors(w,a,target,Delivery.code(m.attack.program,i),tr)
			else:
				tr.targets.append(Motor.pack(Motor.point(b)))
				VM.record_sensors(w,a,b,Delivery.code(m.attack.program,i),tr)
## Reuses donor ProjectileBehaviorPiercing overlap filtering and the
## native group-opponent rule, with deterministic swept-contact order.
static func group_contact(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,ignored:Array=[])->Dictionary:
	if not s.get("group",false): return b
	var heading:=Motor.unpack(m.heading); var age:=int(m.age)
	var f:=point(m.attack,heading,age-1); var t:=point(m.attack,heading,age)
	var shape:=current_shape(m.attack,age); var best:=INF; var chosen:=b
	var ids:Array=s.ids.duplicate(); ids.sort()
	for uid in ids:
		if uid in ignored or not w.Realtime.Group.opposing(s,a.uid,uid): continue
		var candidate:Dictionary=w.animals[uid]
		if not candidate.alive or candidate.hp<=0: continue
		var n:=live_fraction(w,candidate,f,t,Motor.point(candidate),shape)
		if n>=0 and n<best:
			best=n; chosen=candidate
	return chosen
static func sweep(w,a:Dictionary,b:Dictionary,m:Dictionary,only_branch:int=-1)->Dictionary:
	var p:Dictionary=m.attack.program
	var delay:=int(p.get("delay",0))
	record_targets(w,a,m,b,int(m.age)-delay)
	if not p.has("split") and delay==0 and not reactive(p) and not Delivery.active(p) and not p.get("couple",false):
		var single:=sweep_one(w,a,b,m)
		if single.proof.has("material"): single.proof.material=Reactions.apply(w,w.duels[w.duel_of(a.uid)],a,m,single.proof,0)
		return single
	var age:=int(m.age)-delay
	if age<=0: return {"reason":"","proof":{}}
	if not Delivery.perform_merge(w,a,m,age,false):
		m.attack.spent_children=(1<<children(p).size())-1
		return {"reason":"missed","proof":{}}
	var gone:int=int(m.attack.get("spent_children",0))
	var list:=children(p)
	var base_heading:=Motor.unpack(m.heading)
	var last:Dictionary={}
	# Shared prefix groups are swept once. A collision before a leaf
	# arms consumes every descendant of that stem, not the other groups.
	for i in range(list.size()):
		if only_branch>=0 and only_branch!=i: continue
		if gone&(1<<i): continue
		if age>Delivery.branch_limit(p,i):
			gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
		var child:Dictionary=list[i]
		var branch:Dictionary={"heading":Motor.pack(base_heading.rotated(deg_to_rad(Delivery.initial_angle(p,i)))),"age":age,"attack":branch_attack(m.attack,i)}
		if p.has("topology"): branch.attack.topology_live_mask=Delivery.Topology.mask(p,i,age)&~gone
		if not Delivery.armed(p,i,age,gone):
			if Delivery.active(p) and not m.attack.has("life_steps"): m.attack.life_steps={}
			if not Delivery.representative(p,i,age,gone): continue
			var stem_target:=group_contact(w,w.duels[w.duel_of(a.uid)],a,b,branch)
			var stem_hit:=sweep_one(w,a,stem_target,branch, true,[],i,0)
			if stem_hit.proof.has("material"):
				Reactions.apply(w,w.duels[w.duel_of(a.uid)],a,m,stem_hit.proof,i,{"target":stem_target.uid})
			if stem_hit.reason!="": gone=Delivery.consume(w,a,m,i,age,gone,"blocked",true)
			continue
		var life:=Delivery.policy(p,i); var slot:=0; var enabled:=true; var ignored:Array=[]; var rank:=0; var width:=Delivery.fanout(p,i)
		if Delivery.active(p):
			if not m.attack.has("life_steps"): m.attack.life_steps={}
			if int(m.attack.life_steps.get(str(i),0))>=age: continue
			if life.get("mode")=="pulse":
				slot=Delivery.due(life,age)
				enabled=slot>=0
				if width>1 and enabled:
					ignored=Delivery.pulse_targets(p,m.attack.branch_rows,i,slot); rank=ignored.size()
					if rank>=width:
						m.attack.life_steps[str(i)]=age; continue
				else: m.attack.life_steps[str(i)]=age
			else: m.attack.life_steps[str(i)]=age
			if life.get("mode")=="pulse": pass
			elif life.get("mode") in ["pierce","sequence"]:
				ignored=Delivery.seen_targets(p,m.attack.branch_rows,i); slot=ignored.size()
			elif life.get("mode")=="attach": slot=Delivery.seen_targets(p,m.attack.branch_rows,i).size()
		var restart:=Delivery.resume_update(w,a,b,m,i,age,false)
		if not restart.is_empty():
			if age<=int(restart.age): continue
			if not Delivery.resume_shape(restart,age):
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			branch.attack.resume=restart
		var target:=group_contact(w,w.duels[w.duel_of(a.uid)],a,b,branch,ignored) if p.get("multi",false) else b
		if restart.has("trace"):
			target=w.animals[restart.trace.uid]
			if Delivery.return_step(life,slot):
				ignored=ignored.filter(func(x):return x!=target.uid)
				var vol:=Body.collision_volume(target)
				enabled=Delivery.resume_ready(restart,p.carrier,age,Vector2(vol.x,vol.y)+Vector2.ONE*float(spec(current_shape(branch.attack,age)).width),Motor.point(target))
		if restart.is_empty() and branch.attack.get("trace",{}).has("locks"): target=w.animals[branch.attack.trace.locks.back()]
		# Stationary overlapping recipients do not block one another;
		# terrain and unrelated bodies still intercept.
		if width>1 and age>=int(life.start):
			var session:Dictionary=w.duels[w.duel_of(a.uid)]
			for uid in session.ids:
				if uid!=target.uid and w.Realtime.Group.opposing(session,a.uid,uid) and uid not in ignored: ignored.append(uid)
		var hit:Dictionary={}
		var anchor_slot:=Delivery.attach_base(life,slot)
		if slot>0 and Delivery.operation(life,slot)=="attach" and anchor_slot>=0 and m.attack.branch_rows.any(func(x):return x.index==Delivery.index(p,i,anchor_slot)):
			var source:=Delivery.anchor(w,m,i)
			if source.is_empty() or not w.animals.has(source.target):
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			target=w.animals[source.target]
			if not target.alive or target.hp<=0 or w.duel_of(target.uid)!=w.duel_of(a.uid):
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			if w.Realtime.SpaceSkill.phased(w,target):
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			var original:Dictionary=source.rt.carrier
			var elapsed:=age-int(original.age)
			slot=Delivery.seen_targets(p,m.attack.branch_rows,i).size()
			if slot>=Delivery.count(p,i): gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			if elapsed!=Delivery.attach_delay(life,slot): continue
			var center:=Delivery.attached_center(source,Motor.point(target))
			var shape:String=original.shape
			if first_blocker(w,a,target,center,center,shape)>=0 or not valid_contact(target,original,Motor.unpack(source.rt.target)):
				gone=Delivery.consume(w,a,m,i,age,gone,"blocked"); continue
			var attached:=original.duplicate(true)
			attached.attachment={"serial":int(source.serial),"uid":target.uid,"age":age,"at":source.rt.target.duplicate(),"center":Motor.pack(center)}
			hit={"reason":"contact","proof":attached}
		else:
			var spent:=Delivery.spent_slots(p,i,age,m.attack.get("branch_rows",[]))
			hit=sweep_one(w,a,target,branch,enabled and target.uid not in ignored,ignored,i,spent)
		last=hit.proof
		if hit.proof.has("material"):
			hit.proof.material=Reactions.apply(w,w.duels[w.duel_of(a.uid)],a,m,hit.proof,i,{"target":target.uid,"enabled":enabled,"ignored":ignored})
		if hit.reason=="contact":
			hit.proof.branch=i; hit.proof.share=Delivery.weight(p,i,age,gone); hit.proof.base_heading=m.heading.duplicate(); hit.proof.delay=delay
			# Per-child consumed mask: donor piercing target-dedup concept.
			if p.get("multi",false):
				if Delivery.active(p): hit.proof.life_slot=slot
				if width>1:
					hit.proof.pulse_rank=rank
					if rank+1>=width: m.attack.life_steps[str(i)]=age
				if slot+1>=Delivery.count(p,i) and rank+1>=width: gone=Delivery.consume(w,a,m,i,age,gone,"contact")
				m.attack.spent_children=gone; hit.target=target.uid
			return hit
		if width>1 and enabled: m.attack.life_steps[str(i)]=age
		if hit.reason!="" or (life.get("mode")=="pulse" and age>=int(life.start)+int(life.interval)*(int(life.count)-1)): gone=Delivery.consume(w,a,m,i,age,gone,"blocked")
	if only_branch<0:
		if age>=MAX_AGE: gone|=Delivery.short_mask(p)
		if age>=Delivery.max_age(p): gone=(1<<list.size())-1
	elif age>=Delivery.branch_limit(p,only_branch):
		gone|=1<<only_branch
	m.attack.spent_children=gone
	if gone==(1<<list.size())-1 or (only_branch<0 and age>=Delivery.max_age(p) and not Delivery.active(p)): return {"reason":"missed","proof":last}
	return {"reason":"","proof":{}}
static func valid_pending(p:Dictionary,age:int,s:Dictionary={},uid:String="",check_trace:bool=true)->bool:
	if not Delivery.Topology.valid_pending(p,age-int(p.get("program",{}).get("delay",0))): return false
	var list:=children(p.program)
	var elapsed:=maxi(0,age-int(p.program.get("delay",0)))
	if p.has("life_steps"):
		if not Delivery.active(p.program) or not p.life_steps is Dictionary or p.life_steps.size()>list.size(): return false
		for k in p.life_steps:
			if not Delivery.valid_branch_key(k,list.size()) or not VM.integer(p.life_steps[k]) or p.life_steps[k]<1 or p.life_steps[k]>elapsed: return false
	elif Delivery.active(p.program) and elapsed>0: return false
	if check_trace and p.has("vm_traces"):
		if not reactive(p.program) or not p.vm_traces is Dictionary or p.vm_traces.size()>list.size() or not Motor.valid_pair(p.get("vm_base_heading"),1): return false
		for key in p.vm_traces:
			if not Delivery.valid_branch_key(key,list.size()): return false
			var idx:=int(key); var child:=branch_attack(p,idx)
			if not VM.reactive(code_of(child)) or not child.trace.get("targets") is Array: return false
			var count:int=child.trace.targets.size()
			if child.trace.has("locks")!=s.get("group",false): return false
			if child.trace.has("locks"):
				if not child.trace.locks is Array or not child.trace.locks.all(func(x):return x in s.ids and x!=uid): return false
				if s.get("hostile",false):
					for target in child.trace.locks:
						if not s.conflict_edges.any(func(e):return uid in [e.source,e.target] and target in [e.source,e.target]): return false
			if count>elapsed or (not int(p.get("spent_children",0))&(1<<idx) and count!=elapsed) or not valid_trace(child,count,Motor.unpack(child.vm_heading)): return false
	elif check_trace and reactive(p.program) and elapsed>0: return false
	var mask:Variant=p.get("spent_children",0)
	if p.get("detached",false) and int(mask)&Delivery.short_mask(p.program)!=Delivery.short_mask(p.program): return false
	if p.has("merged") and (p.merged!=true or not p.merged is bool or Delivery.merge_age(p.program)==0 or elapsed<=Delivery.merge_age(p.program) or int(mask)!=(1<<list.size())-2): return false
	if Delivery.merge_age(p.program)>0 and elapsed>Delivery.merge_age(p.program) and not p.get("merged",false): return false
	var material:Variant=p.get("material_mask",0)
	if not (material is int or material is float) or not is_finite(float(material)) or material!=int(material) or material<0 or material>=(1<<list.size()): return false
	if not (mask is int or mask is float) or not is_finite(float(mask)) or int(mask)!=mask or int(material)&~int(mask): return false
	return (mask is int or mask is float) and is_finite(float(mask)) and int(mask)==mask and mask>=0 and mask<(1<<list.size()) and age<=Delivery.max_age(p.program)+int(p.program.get("delay",0)) and (age>int(p.program.get("delay",0)) or mask==0)
static func branch_matches(p:Dictionary,recipe:Dictionary)->bool:
	if not VM.integer(p.get("branch",0)) or not Delivery.valid_contact(recipe,p): return false
	var index:=int(p.get("branch",0))
	var list:=children(recipe)
	if index<0 or index>=list.size(): return false
	var expected:=[] if p.has("resume") else Delivery.code(recipe,index)
	if p.has("resume") and (p.get("initial_shape",p.shape)!=recipe.carrier or Delivery.resume_state(p.resume,recipe.carrier,int(p.age)).shape!=p.shape): return false
	if p.has("vm")!= (not expected.is_empty()): return false
	if not expected.is_empty() and (not VM.canonical(p.vm) or not VM.same_code(p.vm,expected) or p.get("initial_shape")!=recipe.carrier or current_shape(p,int(p.age))!=p.shape): return false
	if not recipe.has("split") and not recipe.has("delay") and not reactive(recipe) and not Delivery.active(recipe) and not recipe.get("couple",false): return not p.has("branch")
	if not p.has("branch") or not p.has("share") or not p.has("delay") or not Motor.valid_pair(p.get("base_heading"),1): return false
	if not (p.branch is int or p.branch is float) or p.branch!=int(p.branch) or p.branch<0 or p.branch>=list.size(): return false
	var child:Dictionary=list[int(p.branch)]
	var heading:=Motor.unpack(p.base_heading)
	return p.share==Delivery.proof_weight(recipe,index,p) and p.delay==recipe.get("delay",0) and absf(heading.length()-1)<0.001 and heading.rotated(deg_to_rad(Delivery.initial_angle(recipe,index))).distance_to(Motor.unpack(p.heading))<0.001
static func visual_points(m:Dictionary,w=null)->Array:
	var out:Array=[]
	if not m.has("attack") or not m.attack.has("program"): return out
	var p:Dictionary=m.attack.program; var age:=int(m.age)-int(p.get("delay",0))
	if age<0: return out
	var list:=children(p)
	for i in Delivery.visible_indices(p,age,int(m.attack.get("spent_children",0))):
		if int(m.attack.get("spent_children",0))&(1<<i): continue
		var source:=Delivery.anchor(w,m,i) if w!=null else {}
		if not source.is_empty() and w.animals.has(source.target): out.append(Delivery.attached_center(source,Motor.point(w.animals[source.target])))
		else:
			var branch:=branch_attack(m.attack,i); var restart:=Delivery.resume_for(w,m,i) if w!=null else {}
			if not restart.is_empty(): branch.resume=restart
			out.append(point(branch,Motor.unpack(m.heading).rotated(deg_to_rad(Delivery.initial_angle(p,i))),age))
	return out

static func visual_headings(m:Dictionary,w=null)->Array:
	var out:Array=[]
	if not m.get("attack",{}).has("program"): return out
	var p:Dictionary=m.attack.program; var age:=int(m.age)-int(p.get("delay",0))
	if age<0: return out
	var list:=children(p)
	for i in Delivery.visible_indices(p,age,int(m.attack.get("spent_children",0))):
		if int(m.attack.get("spent_children",0))&(1<<i): continue
		var h:=Motor.unpack(m.heading).rotated(deg_to_rad(Delivery.initial_angle(p,i)))
		var code:=code_of(branch_attack(m.attack,i))
		var source:=Delivery.anchor(w,m,i) if w!=null else {}
		if not source.is_empty():
			out.append(Motor.unpack(source.rt.carrier.get("resume",{}).get("heading",source.rt.carrier.heading))); continue
		var restart:=Delivery.resume_for(w,m,i) if w!=null else {}
		if not restart.is_empty(): out.append(Delivery.resume_state(restart,p.carrier,age).heading); continue
		out.append(h if code.is_empty() else VM.sample(code,p.carrier,Vector2(Motor.unpack3(m.attack.origin).x,Motor.unpack3(m.attack.origin).y),h,age,branch_attack(m.attack,i).get("trace",{})).heading)
	return out

static func visual_shapes(m:Dictionary,w=null)->Array:
	var out:Array=[]
	if not m.get("attack",{}).has("program"): return out
	var p:Dictionary=m.attack.program; var age:=int(m.age)-int(p.get("delay",0))
	if age<0: return out
	var list:=children(p)
	for i in Delivery.visible_indices(p,age,int(m.attack.get("spent_children",0))):
		if int(m.attack.get("spent_children",0))&(1<<i): continue
		var source:=Delivery.anchor(w,m,i) if w!=null else {}
		var restart:=Delivery.resume_for(w,m,i) if w!=null else {}
		out.append(source.rt.carrier.shape if not source.is_empty() else Delivery.resume_state(restart,p.carrier,age).shape if not restart.is_empty() else current_shape(branch_attack(m.attack,i),age))
	return out
