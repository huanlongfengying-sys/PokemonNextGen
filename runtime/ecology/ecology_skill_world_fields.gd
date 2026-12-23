extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Native world-owned paid field descriptor. GAS owns the repeating
## lifecycle, native geometry/HP owns every contact. No synthetic duel.
const D=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const M=preload("res://runtime/ecology/ecology_motor.gd")
const S=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const MaterialRules=preload("res://runtime/ecology/ecology_skill_material.gd")
const Collision=preload("res://runtime/ecology/ecology_skill_collision_fusion.gd")
const Construct=preload("res://runtime/ecology/ecology_skill_construct.gd")
const MAX_FIELDS:=32
const Part=preload("res://runtime/ecology/ecology_skill_body.gd")
static func frame(w)->int:
	return floori(float(w.minute)/5.0)*w.realtime_clock_steps()+w.rt_subtick
static func id_for(r:Dictionary)->String:
	return str(r.session)+":"+str(int(r.attack))
static func state(r:Dictionary,at_age:int=-1,motion:Array=[],formation_trace:Dictionary={})->Dictionary:
	var st:=raw_state(r,at_age,motion,formation_trace)
	if Construct.tether(r.program):
		var physical:=Construct.mechanical_state(M.unpack3(r.field_origin),st.point,Construct.policy(r.program))
		st.point=physical.tip;st.tension=physical.tension;st.extension=physical.extension;st.broken=physical.broken
	return st
static func raw_state(r:Dictionary,at_age:int=-1,motion:Array=[],formation_trace:Dictionary={})->Dictionary:
	var p:Dictionary=r.program; var age:int=int(p.delivery.start) if at_age<0 else at_age
	var o:=M.unpack3(r.field_origin)
	var v:Dictionary
	if Part.Formation.world(p):
		var spatial:bool=r.has("field_air_heading")
		var trace:=formation_trace.duplicate(true)
		if not trace.is_empty():
			for sample in motion.slice(0,maxi(0,age-int(p.delivery.start))):
				var at:Array=sample.get("at",[])
				trace.targets.append(at if spatial else at.slice(0,2))
				if trace.has("sensors"):trace.sensors.append(sample.sensors)
				if trace.has("locks"):trace.locks.append(sample.get("uid",""))
		v=Part.program_state(r.formation_body,p,o if spatial else Vector2(o.x,o.y),M.unpack3(r.field_air_heading) if spatial else M.unpack(r.field_heading),age,trace)
		v.shape="ball";v.bounces=v.get("bounces",0)
		if not spatial:v.point=Vector3(v.point.x,v.point.y,o.z)
		return v
	var seed:=fusion_seed(r,age,motion)
	if not seed.is_empty():
		var spatial:=r.has("field_air_heading")
		var center:=M.unpack3(seed.center); var velocity:=M.unpack3(seed.velocity)
		var h:=velocity.normalized() if velocity.length_squared()>0.000001 else (Vector3.RIGHT if p.get("structural",false) or seed.get("materials",{}).keys().any(func(k):return str(k).begins_with("~")) else (M.unpack3(r.field_air_heading) if spatial else Vector3(float(r.field_heading[0]),float(r.field_heading[1]),0)))
		var elapsed:=age-int(seed.age); var trace:Dictionary={"targets":[],"seek_start":0}
		for i in range(int(seed.age)-int(p.delivery.start),mini(age-int(p.delivery.start),motion.size())):
			var at:Array=motion[i].get("at",[])
			trace.targets.append(at if spatial else at.slice(0,2))
		v=D.VM.sample_spatial([],seed.shape,center if spatial else Vector2(center.x,center.y),h if spatial else Vector2(h.x,h.y),elapsed,trace,velocity.length()/(float(D.VM.SPEEDS[seed.shape])*M.DT),velocity.length_squared()<0.000001,Callable(),"",{},int(p.delivery.get("seek",0)))
		if not p.delivery.has("seek"): v=D.VM.coast(v,maxi(0,elapsed-D.VM.MAX_TICKS))
		if not spatial: v.point=Vector3(v.point.x,v.point.y,center.z)
		return v
	if p.delivery.has("seek") and age>int(p.delivery.start):
		var trace:Dictionary={"targets":[],"seek_start":int(p.delivery.start)}
		for i in range(int(p.delivery.start)): trace.targets.append([])
		for i in range(motion.size()):
			var at:Array=Construct.steering_goal(o,motion[i].get("at",[]),Construct.policy(p),i)
			trace.targets.append(at if r.has("field_air_heading") else at.slice(0,2))
		var spatial:=r.has("field_air_heading")
		v=D.VM.sample_spatial(D.code(p,0),p.carrier,o if spatial else Vector2(o.x,o.y),M.unpack3(r.field_air_heading) if spatial else M.unpack(r.field_heading),age,trace,1.0,false,Callable(),"",{},int(p.delivery.seek))
		if not spatial: v.point=Vector3(v.point.x,v.point.y,o.z)
		return v
	if r.has("field_air_heading"):
		v=D.VM.sample3(D.code(p,0),p.carrier,o,M.unpack3(r.field_air_heading),age)
		return D.VM.coast(v,maxi(0,age-D.VM.MAX_TICKS)) if p.delivery.get("drift",false) else v
	v=D.VM.sample(D.code(p,0),p.carrier,Vector2(o.x,o.y),M.unpack(r.field_heading),age)
	if p.delivery.get("drift",false): v=D.VM.coast(v,maxi(0,age-D.VM.MAX_TICKS))
	v.point=Vector3(v.point.x,v.point.y,o.z)
	return v
static func drifting(f:Dictionary)->bool:
	return f.paid.program.delivery.get("drift",false)
static func seeking(f:Dictionary)->bool:
	return f.paid.program.delivery.has("seek") or f.has("formation_trace")
static func fusing(f:Dictionary)->bool:
	return f.paid.program.delivery.get("fuse",false)
static func tracked(f:Dictionary)->bool:
	return seeking(f) or fusing(f)
static func fusion_seed(r:Dictionary,age:int,motion:Array)->Dictionary:
	if not r.program.delivery.get("fuse",false): return {}
	for i in range(mini(age-int(r.program.delivery.start),motion.size())-1,-1,-1):
		if motion[i].has("fusion"): return motion[i].fusion
	return {}
static func current_seed(f:Dictionary,when:int,motion:Array)->Dictionary:
	return fusion_seed(f.paid,int(f.paid.program.delivery.start)+when-int(f.start),motion)
static func state_at(f:Dictionary,when:int,motion:Array=[])->Dictionary:
	return state(f.paid,int(f.paid.program.delivery.start)+maxi(0,when-int(f.start)),motion,f.get("formation_trace",{})) if drifting(f) else state(f.paid)
static func center_at(f:Dictionary,when:int,motion:Array=[])->Vector3:
	return state_at(f,when,motion).point if drifting(f) else M.unpack3(f.center)
static func visible_state(row:Dictionary)->Dictionary:
	var f:Dictionary=row.field
	if f.has("training_target"):
		var carrier=load("res://runtime/ecology/ecology_skill_carrier.gd")
		var heading:=M.unpack(f.heading)
		var attack:Dictionary={"origin":f.center,"program":f.paid.program,"heading":f.heading}
		var age:int=row.next-1
		var at:Vector2=carrier.point(attack,heading,age)
		var prior:Vector2=carrier.point(attack,heading,maxi(0,age-1))
		if at.distance_squared_to(prior)>0.000001:heading=prior.direction_to(at)
		return {"point":Vector3(at.x,at.y,0),"shape":carrier.current_shape(attack,age),"heading":Vector3(heading.x,heading.y,0),"contact_enabled":carrier.contact_enabled(attack,M.unpack(f.heading),age)}
	var st:=state_at(f,int(row.get("last_frame",f.start)),row.get("motion",[]))
	if Construct.tether(f.paid.program):st.construct_points=Construct.points(M.unpack3(f.paid.field_origin),st.point,Construct.policy(f.paid.program))
	return st
static func promote(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	var p:Dictionary=m.attack.program
	if not D.world_field(p) or w.world_fields.size()>=MAX_FIELDS or s.has("cave") or (not Construct.policy(p).is_empty() and not Construct.permits(p)) or (Construct.tether(p) and s.get("airborne_combat",false)): return false
	var id:String=s.id+":"+str(int(m.attack.id))
	var paid:Dictionary={}
	for e in w.events:
		if e.kind=="rt_move_released" and e.uid==a.uid and e.data.session==s.id and e.data.attack==m.attack.id: paid=e.data; break
	if paid.is_empty() or w.world_fields.has(id): return false
	if Part.Formation.world(p) and paid.get("formation_body",{})!=Part.body_descriptor(a):return false
	var trace:Dictionary={}
	if Part.Formation.world(p) and Part.VM.reactive(p.get("vm",[])):
		trace=m.attack.get("body_trace",{}).duplicate(true)
		if not Part.valid_trace(trace,int(p.delivery.start),paid.has("field_air_heading"),p.get("vm",[])):return false
	var st:=state(paid,-1,[],trace)
	if not st.anchored and not p.delivery.get("drift",false): return false
	var targets:Array=paid.world_targets.duplicate()
	var f:Dictionary={"id":id,"owner":a.uid,"targets":targets,"hostile":paid.world_hostile,"paid":paid.duplicate(true),"start":frame(w),"center":M.pack3(st.point),"shape":st.shape}
	if not trace.is_empty():f.formation_trace=trace
	w.world_fields[id]={"field":f,"next":1}
	if drifting(f): w.world_fields[id].last_frame=int(f.start)
	if tracked(f): w.world_fields[id].motion=[]
	w.event("world_field_promoted",a.uid,f)
	w.Realtime.Program.Branch.finish(w,s,a,b,m,"detached_world")
	return true
## A projection of a parent debit, never a new debit. Shares are always
## measured against the original cast (not renormalized to 100).
static func lane_paid(parent:Dictionary,i:int,activation:Dictionary)->Dictionary:
	var p:Dictionary=parent.program
	var leaf:=preload("res://runtime/ecology/ecology_skill_capabilities.gd").activated_leaf(p,i,activation)
	var r:=parent.duplicate(true)
	r.program=leaf
	var o:Array=activation.get("origin",parent.field_origin)
	r.field_origin=o if o.size()==3 else o+[0.0]
	var angle:=deg_to_rad(float(p.split[i].angle))
	r.field_heading=M.pack(M.unpack(parent.field_heading).rotated(angle))
	if parent.has("field_air_heading"): r.field_air_heading=M.pack3(M.unpack3(parent.field_air_heading).rotated(Vector3.BACK,angle))
	r.world_frame=int(parent.world_frame)+int(activation.get("start",0))
	return r
static func promote_lane(w,s:Dictionary,a:Dictionary,m:Dictionary,i:int,activation:Dictionary)->bool:
	if w.world_fields.size()>=MAX_FIELDS or s.has("cave"): return false
	var parent:Dictionary={}
	for e in w.events:
		if e.kind=="rt_move_released" and e.uid==a.uid and e.data.session==s.id and e.data.attack==m.attack.id:
			parent=e.data; break
	if parent.is_empty() or not parent.has("world_frame"): return false
	var id:=id_for(parent)+"/"+str(i)
	if w.world_fields.has(id): return false
	var r:=lane_paid(parent,i,activation)
	if not Construct.permits(r.program) or (Construct.tether(r.program) and r.has("field_air_heading")):return false
	var st:=state(r)
	if not st.anchored and not r.program.delivery.get("drift",false): return false
	var f:Dictionary={"id":id,"owner":a.uid,"targets":parent.world_targets.duplicate(),"hostile":parent.world_hostile,"paid":r,"start":frame(w),"center":M.pack3(st.point),"shape":st.shape,"parent":parent.duplicate(true),"lane":i}
	if not activation.is_empty():
		var prior:=D.receipt(w,m,int(parent.program.split[i].after.lane),0)
		if not w.Realtime.Compound.activation_link(parent.program,i,activation,prior): return false
		f.activation=activation.duplicate(true); f.prior=prior.duplicate(true)
	w.world_fields[id]={"field":f,"next":1}
	if drifting(f): w.world_fields[id].last_frame=int(f.start)
	if tracked(f): w.world_fields[id].motion=[]
	w.event("world_field_promoted",a.uid,f)
	return true
static func allocation(f:Dictionary)->int:
	return int(f.parent.program.split[int(f.lane)].share) if f.has("lane") else 100
static func authorized_target(w,f:Dictionary,a:Dictionary,b:Dictionary)->bool:
	if a.has("containment") or b.has("containment") or w.Realtime.SpaceSkill.phased(w,b): return false
	if b.uid not in f.targets or not a.alive or a.hp<=0 or not b.alive or b.hp<=0 or b.is_egg or a.has("underground") or b.has("underground"): return false
	var aid:String=w.duel_of(a.uid); var bid:String=w.duel_of(b.uid)
	if aid=="" and bid=="": return f.hostile
	if aid=="" or aid!=bid: return false
	var s:Dictionary=w.duels.get(aid,{})
	return s.get("phase")=="realtime" and s.rt.ending=="" and w.Realtime.Group.opposing(s,a.uid,b.uid) and (not w.Realtime.Program.dangerous(s) or f.hostile or w.Realtime.Program.composite_intent(w,s,a,f.get("parent",f.paid).program))
static func overlaps(w,f:Dictionary,b:Dictionary,target:Vector3,when:int=-1,motion:Array=[])->bool:
	var at:=int(f.start) if when<0 else when
	var st:=state_at(f,at,motion)
	if not st.contact_enabled: return false
	var c:=center_at(f,at,motion)
	var previous:=center_at(f,at-1,motion) if drifting(f) else c
	var shape:String=Part.Formation.shape(f.paid.program) if Part.Formation.world(f.paid.program) else Construct.width_shape(f.paid.program,st.shape)
	if Construct.tether(f.paid.program):return Construct.contact(w,b,target,Construct.points(M.unpack3(f.paid.field_origin),c,Construct.policy(f.paid.program)),shape)
	if f.paid.has("field_air_heading"):
		return w.Realtime.AirSkill.fraction(previous,c,target,w.Realtime.AirSkill.extent(b,shape))>=0
	if absf(target.z-c.z)>(w.Realtime.AirSkill.extent(b,shape).z if M.Jump.active(b) else 16.0): return false
	var xy:=Vector2(c.x,c.y)
	return w.Realtime.Carrier.fraction(b,Vector2(previous.x,previous.y),xy,Vector2(target.x,target.y),shape)>=0
static func allowed_at(w,f:Dictionary,a:Dictionary,b:Dictionary)->bool:
	var now:=frame(w)
	var motion:Array=w.world_fields.get(f.id,{}).get("motion",[])
	if not authorized_target(w,f,a,b) or not overlaps(w,f,b,M.point3(w,b),now,motion): return false
	var c:=center_at(f,now,motion); var shape:String=Part.Formation.shape(f.paid.program) if Part.Formation.world(f.paid.program) else Construct.width_shape(f.paid.program,state_at(f,now,motion).shape)
	if Construct.tether(f.paid.program):return Construct.clear(w,Construct.points(M.unpack3(f.paid.field_origin),c,Construct.policy(f.paid.program)),shape)
	if f.paid.has("field_air_heading"): return w.Realtime.AirSkill.obstacle(w,a,b,c,c,shape).is_empty()
	return w.Realtime.Carrier.terrain_fraction(w,Vector2(c.x,c.y),Vector2(c.x,c.y),shape)<0
static func share(f:Dictionary,slot:int)->int:
	return D.share(f.paid.program,{"share":allocation(f),"branch":0,"life_slot":slot})
static func due_frame(f:Dictionary,slot:int)->int:
	return int(f.start)+slot*int(f.paid.program.delivery.interval)
## The spatial entity is reconstructed from immutable paid source
## descriptors. Different casts can co-own one physical carrier, but
## their source budgets, due frames and permission edges stay separate.
static func compatible(a:Dictionary,b:Dictionary)->bool:
	# Independently moving sources must not be merged by their historical
	# promotion centers. Stationary legacy co-ownership is unchanged.
	if drifting(a) or drifting(b): return false
	if a.shape!=b.shape or a.paid.has("field_air_heading")!=b.paid.has("field_air_heading") or M.unpack3(a.center).distance_to(M.unpack3(b.center))>0.001: return false
	if a.shape=="line":
		if a.paid.has("field_air_heading"): return absf(M.unpack3(a.paid.field_air_heading).dot(M.unpack3(b.paid.field_air_heading)))>0.99999
		return absf(M.unpack(a.paid.field_heading).dot(M.unpack(b.paid.field_heading)))>0.99999
	return true
static func entity_groups(w)->Array:
	var ids:Array=w.world_fields.keys(); ids.sort()
	var groups:Array=[]
	for id in ids:
		var f:Dictionary=w.world_fields[id].field
		if f.has("training_target"):continue
		var found:=false
		for group in groups:
			if group.all(func(k):return compatible_rows(w.world_fields[k],w.world_fields[id])):
				group.append(id); found=true; break
		if not found: groups.append([id])
	return groups
static func compatible_rows(a:Dictionary,b:Dictionary)->bool:
	if compatible(a.field,b.field): return true
	if not fusing(a.field) or not fusing(b.field) or a.last_frame!=b.last_frame: return false
	var x:=current_seed(a.field,int(a.last_frame),a.motion); var y:=current_seed(b.field,int(b.last_frame),b.motion)
	if x.is_empty() or y.is_empty() or x.frame!=y.frame or x.center!=y.center or x.velocity!=y.velocity: return false
	var u:=visible_state(a); var v:=visible_state(b)
	return u.shape==v.shape and u.point.distance_to(v.point)<0.002 and u.heading.distance_to(v.heading)<0.002
static func source_budget(row:Dictionary)->int:
	var f:Dictionary=row.field
	return D.paid_remaining(f.get("parent",f.paid).program,int(f.get("lane",0)),int(f.paid.stamina_cost),int(row.next))
static func entity_budget(w,group:Array)->int:
	var n:=0
	for id in group:
		if w.world_fields.has(id): n+=source_budget(w.world_fields[id])
	return n
## The same paid-source collision solver used by duel carriers. World
## fields retain their own timers and permissions when they share geometry.
static func collision_row(f:Dictionary,motion:Array,slot:int,now:int)->Dictionary:
	var previous:=state_at(f,now-1,motion); var current:=state_at(f,now,motion)
	var p:Dictionary=f.paid.program
	var age:=int(p.delivery.start)+now-int(f.start)
	var units:=source_budget({"field":f,"next":slot})
	var seed:=current_seed(f,now-1,motion)
	return {"key":f.id,"owner":f.owner,"region":"air" if f.paid.has("field_air_heading") else "ground","age":age,"segment":{"from":previous.point,"to":current.point,"shape":current.shape},"units":units,"couple":true,"separate":false,"compound":true,"reaction_enabled":true,"structural":p.get("structural",false),"materialize":p.get("materialize",false) or seed.has("materials"),"materials":Collision.Chemistry.allocate(Collision.Chemistry.contact_material(p,seed,maxi(0,age-1)),units)}
static func collision_answer(w,a:Dictionary,b:Dictionary)->Dictionary:
	if a.region!=b.region: return {}
	var delta:Vector3=(a.segment.from-b.segment.from).abs()
	var extent:float=float(w.Realtime.Carrier.spec(a.segment.shape).width)+float(w.Realtime.Carrier.spec(b.segment.shape).width)
	if maxf(delta.x,maxf(delta.y,delta.z))<=extent+0.002: return {}
	return Collision.solution(w,[a],[b])
static func group_answer(w,left:Array,right:Array)->Dictionary:
	if left.is_empty() or right.is_empty():return {}
	var a:Dictionary=left[0];var b:Dictionary=right[0]
	if a.region!=b.region:return {}
	var delta:Vector3=(a.segment.from-b.segment.from).abs()
	var extent:float=float(w.Realtime.Carrier.spec(a.segment.shape).width)+float(w.Realtime.Carrier.spec(b.segment.shape).width)
	if maxf(delta.x,maxf(delta.y,delta.z))<=extent+0.002:return {}
	return Collision.solution(w,left,right)
static func same_sweep(rows:Array)->bool:
	if rows.size()<=1:return true
	var a:Dictionary=rows[0]
	return rows.all(func(b):return a.region==b.region and a.segment.shape==b.segment.shape and a.segment.from.distance_to(b.segment.from)<0.002 and a.segment.to.distance_to(b.segment.to)<0.002)
## Construct interference uses existing paid field geometry and remaining
## shares. A destructive collision dissipates both sources; no new HP pool
## or reusable energy is created. Ordinary non-construct fields keep their
## original coupling semantics.
static func clash_path(f:Dictionary,motion:Array,now:int)->Array:
	var p:Dictionary=f.paid.program
	var at:=center_at(f,now,motion)
	if Construct.tether(p):
		return Construct.points(M.unpack3(f.paid.field_origin),at,Construct.policy(p))
	return [center_at(f,now-1,motion),at]
static func clash_contact(w,a:Dictionary,b:Dictionary,now:int)->bool:
	var x:Dictionary=a.field;var y:Dictionary=b.field
	if x.owner==y.owner or x.owner not in y.targets or y.owner not in x.targets or x.start>=now or y.start>=now:return false
	if not drifting(x) or not drifting(y) or fusing(x) or fusing(y) or x.paid.has("field_air_heading") or y.paid.has("field_air_heading"):return false
	if Construct.policy(x.paid.program).is_empty() and Construct.policy(y.paid.program).is_empty():return false
	if source_budget(a)<=0 or source_budget(b)<=0:return false
	var sx:=state_at(x,now,a.get("motion",[]));var sy:=state_at(y,now,b.get("motion",[]))
	if not sx.contact_enabled or not sy.contact_enabled:return false
	var width:float=float(w.Realtime.Carrier.spec(Construct.width_shape(x.paid.program,sx.shape)).width)+float(w.Realtime.Carrier.spec(Construct.width_shape(y.paid.program,sy.shape)).width)
	if absf(sx.point.z-sy.point.z)>width:return false
	var tether_x:=Construct.tether(x.paid.program);var tether_y:=Construct.tether(y.paid.program)
	if not tether_x and not tether_y:
		var prior:=center_at(x,now-1,a.get("motion",[]))-center_at(y,now-1,b.get("motion",[]))
		var current:Vector3=sx.point-sy.point
		return w.Realtime.AirSkill.fraction(prior,current,Vector3.ZERO,Vector3.ONE*width)>=0
	var px:=clash_path(x,a.get("motion",[]),now);var py:=clash_path(y,b.get("motion",[]),now)
	for i in range(1,px.size()):
		for j in range(1,py.size()):
			var closest:=Geometry2D.get_closest_points_between_segments(Construct.xy(px[i-1]),Construct.xy(px[i]),Construct.xy(py[j-1]),Construct.xy(py[j]))
			if closest[0].distance_to(closest[1])<=width:return true
	return false
static func clash_fields(w,now:int)->void:
	var ids:Array=w.world_fields.keys();ids.sort()
	for i in range(ids.size()):
		if not w.world_fields.has(ids[i]):continue
		var a:Dictionary=w.world_fields[ids[i]]
		if int(a.get("last_frame",-1))!=now:continue
		for j in range(i+1,ids.size()):
			if not w.world_fields.has(ids[j]):continue
			var b:Dictionary=w.world_fields[ids[j]]
			if int(b.get("last_frame",-1))!=now or not clash_contact(w,a,b,now):continue
			var sources:Array=[]
			for row in [a,b]:
				sources.append({"field":row.field.duplicate(true),"slot":int(row.next),"motion":row.get("motion",[]).duplicate(true)})
			w.event("world_field_clash",a.field.owner,{"frame":now,"sources":sources,"dissipated":[source_budget(a),source_budget(b)]})
			for id in [ids[i],ids[j]]:
				w.world_fields.erase(id)
				if w.field_runners.has(id):w.field_runners[id].close();w.field_runners.erase(id)
			break
static func world_seed(row:Dictionary,answer:Dictionary,now:int)->Dictionary:
	return {"frame":now,"age":row.age,"center":answer.center.duplicate(),"velocity":answer.velocity.duplicate(),"shape":answer.shape,"materials":answer.get("chemistry",{}).get("sources",{}).get(row.key,row.materials).duplicate(true)}
static func clear_fusion(w,f:Dictionary,row:Dictionary,answer:Dictionary)->bool:
	var at:Vector3=row.segment.from.lerp(row.segment.to,float(answer.fraction))
	var center:=M.unpack3(answer.center)
	if f.paid.has("field_air_heading"):
		return w.Realtime.AirSkill.obstacle(w,w.animals[f.owner],w.animals[f.targets[0]],at,center,answer.shape,w.animals.keys()).is_empty()
	return w.Realtime.Carrier.terrain_fraction(w,Vector2(at.x,at.y),Vector2(center.x,center.y),answer.shape)<0
static func fuse_fields(w,now:int)->void:
	var groups:Array=[]
	for group in entity_groups(w):
		var ids:Array=[];var rows:Array=[]
		for id in group:
			var a:Dictionary=w.world_fields[id]
			if not fusing(a.field) or int(a.last_frame)!=now or int(a.field.start)>=now:continue
			ids.append(id);rows.append(collision_row(a.field,a.motion,int(a.next),now))
		if not rows.is_empty() and same_sweep(rows):groups.append({"ids":ids,"rows":rows})
	var candidates:Array=[]
	for i in range(groups.size()):
		var a:Dictionary=groups[i]
		for j in range(i+1,groups.size()):
			var b:Dictionary=groups[j]
			var answer:=group_answer(w,a.rows,b.rows)
			if answer.is_empty():continue
			var ids:Array=a.ids+b.ids;var rows:Array=a.rows+b.rows
			var clear:=true
			for k in range(ids.size()):
				if not clear_fusion(w,w.world_fields[ids[k]].field,rows[k],answer):clear=false;break
			if clear:candidates.append({"ids":ids,"rows":rows,"left":a.ids.size(),"answer":answer})
	candidates.sort_custom(func(a,b):return a.answer.fraction<b.answer.fraction if a.answer.fraction!=b.answer.fraction else (a.ids[0]<b.ids[0] if a.ids[0]!=b.ids[0] else a.ids[a.left]<b.ids[b.left]))
	var used:Dictionary={}
	for c in candidates:
		if c.ids.any(func(id):return used.has(id)):continue
		var sources:Array=[]
		for id in c.ids:
			var a:Dictionary=w.world_fields[id]
			sources.append({"field":a.field.duplicate(true),"slot":int(a.next),"motion":a.motion.duplicate(true)})
		var event:Dictionary={"frame":now,"sources":sources,"solution":c.answer.duplicate(true)}
		if sources.size()>2:event.left_count=c.left
		w.event("world_field_fused",sources[0].field.owner,event)
		for k in range(c.ids.size()):
			w.world_fields[c.ids[k]].motion[-1].fusion=world_seed(c.rows[k],c.answer,now)
			used[c.ids[k]]=true
static func step_group(w,group:Array)->bool:
	var now:=frame(w); var steps:Array[Callable]=[]
	for id in group:
		var row:Dictionary=w.world_fields.get(id,{})
		if not row.is_empty() and now>=due_frame(row.field,int(row.next)):
			steps.append(func():step_one(w,id))
	# The upstream ability sequence executes the currently due source
	# components once. No static max number of component nodes here.
	if not steps.is_empty() and not w.Realtime.Program.Framework.execute_effects({"carrier":group[0],"frame":now},steps):
		push_error("GAS source component execution failed")
	return group.any(func(id):return w.world_fields.has(id))
static func step(w)->void:
	if w.has_meta("construct_support"):w.remove_meta("construct_support")
	if w.world_fields.is_empty(): return
	var now:=frame(w)
	for id in w.world_fields.keys():
		var row:Dictionary=w.world_fields[id]
		if row.field.has("training_target"):
			w.Realtime.Program.Framework.step_field(w,id,func():return w.Realtime.Program.step_target_field(w,id))
			continue
		if drifting(row.field): advance_drift(w,id,row,now)
	clash_fields(w,now)
	fuse_fields(w,now)
	for group in entity_groups(w):
		var leader:String=group[0]
		# The lexicographically first surviving source owns the runtime
		# instance. On convergence, retire redundant instances, never
		# their paid source descriptors. On expiry, transfer the runner.
		for id in group:
			if id!=leader and w.field_runners.has(id):
				if not w.field_runners.has(leader): w.field_runners[leader]=w.field_runners[id]
				else: w.field_runners[id].close()
				w.field_runners.erase(id)
		var active:bool=w.Realtime.Program.Framework.step_field(w,leader,func():return step_group(w,group))
		if active and not w.world_fields.has(leader):
			var survivors:Array=group.filter(func(id):return w.world_fields.has(id))
			if not survivors.is_empty():
				w.field_runners[survivors[0]]=w.field_runners[leader]; w.field_runners.erase(leader)
static func advance_drift(w,id:String,row:Dictionary,now:int)->void:
	var last:=int(row.last_frame); var f:Dictionary=row.field
	if now<=last: return
	var previous:=state_at(f,last,row.get("motion",[]))
	if tracked(f) and now==last+1: row.motion.append(observe(w,f,previous.point) if seeking(f) else {})
	var current:=state_at(f,now if now==last+1 else last,row.get("motion",[]))
	var from:Vector3=previous.point; var to:Vector3=current.point
	var shape:String=Part.Formation.shape(f.paid.program) if Part.Formation.world(f.paid.program) else Construct.width_shape(f.paid.program,current.shape)
	var reason:=""
	var reaction:Dictionary={}
	if now!=last+1: reason="clock_gap"
	elif current.get("broken",false):reason="tension"
	elif f.paid.has("field_air_heading"):
		var a:Dictionary=w.animals.get(f.owner,{}); var b:Dictionary=w.animals.get(f.targets[0],{})
		var physical:=Part.Formation.world(f.paid.program) or not Construct.policy(f.paid.program).is_empty()
		if not w.Realtime.AirSkill.obstacle(w,a,b,from,to,shape,f.targets if physical else w.animals.keys()).is_empty(): reason="obstacle"
	else:
		var start:=Vector2(from.x,from.y); var end:=Vector2(to.x,to.y)
		var obstacle:float=w.Realtime.Carrier.terrain_fraction(w,start,end,shape)
		if Construct.tether(f.paid.program) and not Construct.clear(w,Construct.points(M.unpack3(f.paid.field_origin),to,Construct.policy(f.paid.program)),shape):obstacle=0.0
		if Part.Formation.world(f.paid.program) or not Construct.policy(f.paid.program).is_empty():
			obstacle=w.Realtime.Carrier.first_blocker(w,w.animals[f.owner],w.animals[f.targets[0]],start,end,shape,f.targets)
			if Construct.tether(f.paid.program):
				var points:=Construct.points(M.unpack3(f.paid.field_origin),to,Construct.policy(f.paid.program))
				for i in range(1,points.size()):
					if w.Realtime.Carrier.first_blocker(w,w.animals[f.owner],w.animals[f.targets[0]],Construct.xy(points[i-1]),Construct.xy(points[i]),shape,f.targets)>=0:
						obstacle=0.0;break
		if obstacle>=0: reason="obstacle"
		var p:Dictionary=f.paid.program
		if p.get("materialize",false) or not current_seed(f,last,row.get("motion",[])).is_empty():
			var age:=int(p.delivery.start)+now-int(f.start)
			var seed:=current_seed(f,last,row.get("motion",[]))
			var contact:=MaterialRules.choose(w,w.animals[f.owner],start,end,current.shape,p,seed,age)
			if not contact.is_empty() and (obstacle<0 or start.distance_to(M.unpack(contact.at))<=start.distance_to(end)*obstacle+0.001):
				var element:=material_element(contact.kind)
				var remaining:=D.allocated_remaining(allocation(f),int(p.delivery.count),int(row.next))
				var energy:=floori(float(f.paid.stamina_cost)*remaining*int(MaterialRules.Chemistry.environment_mix(p,seed,age-1).get(element,0))/10000.0)
				if energy>0:
					contact.merge({"element":element,"share":remaining,"energy":energy})
					reaction=MaterialRules.apply_effect(w,contact)
					if not reaction.is_empty(): reason="material"
	if reason!="":
		var receipt:Dictionary={"id":id,"frame":now,"reason":reason,"last_frame":last,"from":M.pack3(from),"to":M.pack3(to)}
		if not reaction.is_empty(): receipt.material=reaction
		if tracked(f): receipt.motion=row.motion.duplicate(true)
		w.event("world_field_ended",f.owner,receipt)
		w.world_fields.erase(id)
	else:
		row.last_frame=now
		if Construct.load_capacity(f.paid.program)>0 and Construct.carry_contact(w,f.paid.program,w.animals.get(f.owner,{}),from,to):
			var visible_support:Dictionary=w.get_meta("construct_support",{})
			visible_support[f.owner]=id;w.set_meta("construct_support",visible_support)
static func observe(w,f:Dictionary,center:Vector3)->Dictionary:
	var a:Dictionary=w.animals.get(f.owner,{})
	if a.is_empty(): return {}
	var best:=Construct.sense(f.paid.program); var result:Dictionary={}
	for uid in f.targets:
		var b:Dictionary=w.animals.get(uid,{})
		if b.is_empty() or not authorized_target(w,f,a,b) or w.Defense.concealed(w,b): continue
		var physical:Dictionary=w.Entities.physical(w,uid)
		if physical.is_empty():continue
		var at:Vector3=physical.point
		var distance:=center.distance_to(at)
		if distance>=best or (not f.paid.has("field_air_heading") and absf(center.z-at.z)>16.0) or not w.Habitat.sight_clear(w,center+Vector3(0,0,8),at+Vector3(0,0,8)): continue
		best=distance; result={"uid":uid,"at":M.pack3(at)}
	if f.has("formation_trace"):
		var keys:=Part.VM.live_keys(f.paid.program.get("vm",[]))
		if not keys.is_empty():
			var sensor:Dictionary={}
			var b:Dictionary=w.animals.get(result.get("uid",""),a)
			sensor=Part.VM.Operations.live_sample(w,a,b,keys)
			if result.is_empty():
				for k in keys:
					if k.begins_with("target_") or k=="visible":sensor[k]=0
			elif "visible" in keys:sensor.visible=1
			if "source_height" in keys:sensor.source_height=snappedf(absf(center.z),0.01)
			result.sensors=sensor
	return result
static func valid_motion(f:Dictionary,v:Variant,when:int,prior:Array=[])->bool:
	if not tracked(f): return v is Array and v.is_empty()
	if not v is Array or v.size()!=when-int(f.start) or v.size()>D.FIELD_MAX_AGE or v.size()<prior.size() or JSON.stringify(JSON.parse_string(JSON.stringify(v.slice(0,prior.size()))),"",true)!=JSON.stringify(JSON.parse_string(JSON.stringify(prior)),"",true): return false
	for i in range(v.size()):
		var sample:Variant=v[i]
		if not sample is Dictionary: return false
		if sample.has("fusion") and (not fusing(f) or i>=prior.size()): return false
		if not sample.keys().all(func(k):return k in ["uid","at","fusion","sensors"]): return false
		var keys:=Part.VM.live_keys(f.paid.program.get("vm",[])) if f.has("formation_trace") else []
		if sample.has("sensors")!=not keys.is_empty() or (not keys.is_empty() and not Part.VM.Operations.valid_sample(sample.sensors,keys)):return false
		if not sample.has("uid") and sample.has("sensors"):
			for k in keys:
				if (k.begins_with("target_") or k=="visible") and sample.sensors[k]!=0:return false
		if not sample.has("uid") and not sample.has("at"): continue
		if not seeking(f) or sample.get("uid") not in f.targets or not M.valid_triple(sample.get("at"),Coordinates.MAX_COORD): return false
		var center:=center_at(f,int(f.start)+i,v)
		if center.distance_to(M.unpack3(sample.at))>Construct.sense(f.paid.program)+0.002: return false
	return true
static func material_element(kind:String)->String:
	return "POISON" if kind=="contaminate_water" else "ICE" if kind=="freeze_water" else "ELECTRIC" if kind=="ground_charge" else "FIRE"
static func valid_material_end(w,f:Dictionary,d:Dictionary,slot:int,minute:int,actors:Dictionary,water:Dictionary)->bool:
	var m:Variant=d.get("material"); var p:Dictionary=f.paid.program
	if (not p.get("materialize",false) and current_seed(f,int(d.last_frame),d.get("motion",[])).is_empty()) or f.paid.has("field_air_heading") or not m is Dictionary or m.get("kind") not in ["scorch","scorch_meat","freeze_water","melt_ice","contaminate_water","quench","ground_charge"]: return false
	if not m.get("resource") is String or not m.get("cell") is Array or m.cell.size()!=2 or not m.cell.all(func(x):return D.integer(x)) or not w.inside(w.pos(m.cell)) or not M.valid_pair(m.get("at"),Coordinates.MAX_COORD): return false
	if not D.integer(m.get("share")) or m.share!=D.allocated_remaining(allocation(f),int(p.delivery.count),slot) or m.element!=material_element(m.kind): return false
	var age:=int(p.delivery.start)+int(d.frame)-int(f.start)
	var energy:=floori(float(f.paid.stamina_cost)*int(m.share)*int(MaterialRules.Chemistry.environment_mix(p,current_seed(f,int(d.last_frame),d.get("motion",[])),age-1).get(m.element,0))/10000.0)
	if not D.integer(m.get("energy")) or energy<=0 or m.energy!=energy: return false
	var from:=Vector2(float(d.from[0]),float(d.from[1])); var to:=Vector2(float(d.to[0]),float(d.to[1])); var at:=M.unpack(m.at)
	if from.distance_to(at)+at.distance_to(to)>from.distance_to(to)+0.005: return false
	# Water reactions use the original cell box, independent of later thaw.
	if m.kind in ["freeze_water","melt_ice","contaminate_water","quench","ground_charge"]:
		var cell:Vector2i=w.pos(m.cell)
		if not water.has(w.key(cell)): return false
		var fraction:float=w.Realtime.Carrier.swept_box(from,to,Vector2(cell*32),Vector2.ONE*16.0)
		if fraction<0 or from.lerp(to,fraction).distance_to(at)>0.005: return false
	return MaterialRules.valid_effect(m,minute,actors)
static func step_one(w,id:String)->bool:
	var row:Dictionary=w.world_fields[id]; var f:Dictionary=row.field
	var slot:=int(row.next); var now:=frame(w)
	if now<due_frame(f,slot): return true
	# Missed time does not create delayed extra hits.
	var target:Dictionary={}; var serial:=0; var potential:=0; var actual:=0; var session:=""; var effects:Dictionary={}
	var a:Dictionary=w.animals.get(f.owner,{})
	if now==due_frame(f,slot) and not a.is_empty():
		for uid in f.targets:
			var b:Dictionary=w.animals.get(uid,{})
			if not b.is_empty() and allowed_at(w,f,a,b): target=b; break
	if not target.is_empty():
		var result:Dictionary=w.Realtime.Program.Framework.contact({"field":id,"slot":slot},func():return apply_contact(w,row,a,target,slot))
		serial=int(result.get("serial",0)); potential=int(result.get("potential",0)); actual=int(result.get("damage",0)); session=str(result.get("session","")); effects=result.get("effects",{})
	var receipt:Dictionary={"id":id,"slot":slot,"frame":now,"share":share(f,slot),"target":target.get("uid",""),"hit":serial,"potential":potential,"damage":actual,"session":session,"field":f.duplicate(true)}
	if tracked(f): receipt.motion=row.motion.duplicate(true)
	if not effects.is_empty(): receipt.effects=effects
	w.event("world_field_pulse",f.owner,receipt)
	row.next=slot+1
	if row.next>=int(f.paid.program.delivery.count):
		w.event("world_field_ended",f.owner,{"id":id,"frame":now})
		w.world_fields.erase(id); return false
	return true
static func active_rows(f:Dictionary,slot:int,at:Vector3,sensors:Dictionary={},motion:Array=[])->Array:
	var p:Dictionary=f.paid.program; var when:=due_frame(f,slot); var st:=state_at(f,when,motion); var center:=center_at(f,when,motion)
	var c:Dictionary={"age":int(p.delivery.start)+slot*int(p.delivery.interval),"travel":float(st.travel),"target_distance":center.distance_to(at),"bounces":int(st.bounces),"speed":float(st.speed)*100.0,"height":center.z,"anchored":int(st.anchored)}
	c.merge(st.get("registers",{}))
	c.body_part=0; c.extension=0.0
	c.merge(MaterialRules.Chemistry.properties(p,current_seed(f,when,motion),maxi(0,int(c.age)-1)),true)
	c.merge(sensors,true)
	return p.payload.filter(func(row):return not row.has("when") or D.VM.Flow.matches(row.when,c))
static func w_material_properties(p:Dictionary,age:int=0)->Dictionary:
	return preload("res://runtime/ecology/ecology_skill_chemistry.gd").properties(p,{},age)
static func apply_contact(w,row:Dictionary,a:Dictionary,b:Dictionary,slot:int)->Dictionary:
	var f:Dictionary=row.field; var p:Dictionary=f.paid.program; var at:=M.point3(w,b)
	var sensor_proof:Dictionary={}
	w.Realtime.Program.Payload.observe(w,a,b,p.payload,sensor_proof)
	var rows:=active_rows(f,slot,at,sensor_proof.get("payload_sensors",{}),row.get("motion",[])); var contact_share:=share(f,slot)
	var session:String=w.duel_of(a.uid)
	var proof:Dictionary={"payload_budget":{"branch":0,"share":contact_share,"rows":rows.duplicate(true)},"target":M.pack3(at),"body":w.Combat.size_receipt(a,b,true),"target_types":w.Realtime.TransformSkill.types(w,b),"hp_before":int(b.hp)}
	proof.merge(sensor_proof,true)
	var result:Dictionary={"serial":0,"potential":0,"damage":0,"session":session}
	var fn:Callable=func(amount:int,potential:int,damage_share:int):
		var hit_proof:Dictionary={"id":f.id,"slot":slot,"frame":frame(w),"share":contact_share,"potential":potential,"target":M.pack3(at),"damage_share":damage_share}
		var context:Dictionary={"move":f.paid.move,"world_field":hit_proof}
		if session!="": context.session=session
		elif f.hostile: context.hostile=true
		amount=mini(int(b.hp),amount)
		w.world_field_permit={"owner":a.uid,"target":b.uid,"amount":amount,"context":context.duplicate(true)}
		var applied:bool=w.hit(a,b,amount,false,context)
		w.world_field_permit={}
		if applied: result.serial=int(w.totals.hit_serial)
		return applied
	var live_bout:Dictionary=w.duels.get(session,{}) if session==f.paid.session else {}
	if rows.any(func(r):return r.kind=="bind") and live_bout.get("phase")=="realtime":proof.tick=int(live_bout.rt.ticks)
	var x:Dictionary={"w":w,"s":live_bout if proof.has("tick") else {},"a":a,"b":b,"m":{"attack":f.paid.merged({"id":f.paid.attack})},"p":p,"proof":proof,"share":contact_share,"old":int(b.hp),"amount":0,"effect":"immune","damage_transaction":fn,"carrier":{"age":int(p.delivery.start)+slot*int(p.delivery.interval),"resume":current_seed(f,due_frame(f,slot),row.get("motion",[]))}}
	w.Realtime.Program.Payload.execute_rows(x,rows,{"field":f.id,"slot":slot,"source_uid":a.uid,"target_uid":b.uid})
	if Construct.force(p)!=0 and not rows.is_empty() and b.hp>0 and absf(at.z)<0.001:
		var wanted:=Construct.force_destination(w,p,b,M.unpack3(f.paid.field_origin),at,contact_share)
		var moved:=false
		if not b.has("rt_walk") and not b.has("rt_space") and not M.Jump.active(b) and wanted.distance_to(M.point(b))>0.001 and M.clear(w,b,M.point(b),wanted):
			# An externally moved caster cannot retain a stationary cast origin.
			# Settle the existing paid attack before the native motor moves it.
			var bout:Dictionary=w.duels.get(session,{})
			if bout.get("phase")=="realtime":
				var motor:Dictionary=bout.rt.motors.get(b.uid,{})
				if not motor.get("attack",{}).is_empty():
					var opponent:String=w.Realtime.Group.opponent(bout,b.uid)
					if w.animals.has(opponent):w.Realtime.resolve(w,bout,b,w.animals[opponent],motor,"interrupted")
			moved=M.move(w,b,wanted,true,false)
		proof.force={"to":M.pack(M.point(b)),"applied":moved}
	proof.hp_after=int(b.hp)
	result.potential=proof.payload_budget.get("potential",0); result.damage=x.amount; result.effects=proof
	return result
static func valid_effects(w,f:Dictionary,d:Dictionary,actors:Dictionary)->bool:
	var p:Dictionary=f.paid.program
	if not d.has("effects"):
		# Historical damage-only receipts predate the component bridge.
		return d.target=="" or p.payload==[{"kind":"damage","share":100}]
	var x:Variant=d.effects
	if d.target=="" or d.frame!=due_frame(f,int(d.slot)) or not f.hostile and d.session=="" or not actors.has(d.target) or not x is Dictionary or not x.keys().all(func(k):return k in ["payload_budget","target","body","target_types","hp_before","hp_after","payload_status","payload_status_attempts","payload_heal","payload_heal_parts","payload_sensors","force","tick","payload_bind","payload_bind_parts"]) or not M.valid_triple(x.get("target"),Coordinates.MAX_COORD) or not x.get("body") is Dictionary or not x.get("target_types") is Array or not D.integer(x.get("hp_before")) or not D.integer(x.get("hp_after")) or x.hp_before<=0 or x.hp_after<0 or x.hp_before-x.hp_after!=d.damage: return false
	var body:Dictionary=x.body
	if not body.get("body_size") is Array or body.body_size.size()!=2 or not body.get("body_species") is String: return false
	var b:Dictionary={"species_id":body.get("target_body_species",body.body_species),"size_value":body.body_size[1],"is_egg":false}
	if not w.individual.catalog.has_record("species",b.species_id): return false
	var types:Array=w.individual.catalog.get_record("species",b.species_id).types
	if types!=x.target_types: return false
	if not w.Realtime.Morph.neutral(body.get("body_form",[100,100])[1]): b.body_shape=w.Realtime.Morph.descriptor(body.body_form[1])
	if not overlaps(w,f,b,M.unpack3(x.target),int(d.frame),d.get("motion",[])): return false
	if not w.Realtime.Program.Payload.observations_valid(p.payload,x): return false
	var rows:=active_rows(f,int(d.slot),M.unpack3(x.target),x.get("payload_sensors",{}),d.get("motion",[])); var budget:Variant=x.get("payload_budget")
	if not budget is Dictionary or budget.get("branch")!=0 or budget.get("share")!=d.share or JSON.stringify(budget.get("rows"),"",true)!=JSON.stringify(rows,"",true): return false
	var damage:Dictionary=w.Realtime.Program.Payload.aggregate_row(rows,"damage")
	if damage.is_empty():
		if budget.size()!=3 or d.potential!=0 or d.damage!=0: return false
	elif budget.size()!=4 or not D.integer(budget.get("potential")) or budget.potential!=d.potential or d.damage>floori(float(d.potential)*d.share*int(damage.share)/10000.0): return false
	if not w.Realtime.Program.Payload.valid_status_group(w,x,w.Realtime.Program.Payload.Chemistry.damage_recipe(p,{"age":int(p.delivery.start)+int(d.slot)*int(p.delivery.interval),"resume":current_seed(f,int(d.frame),d.get("motion",[]))}),rows,int(d.share),types,x.hp_after>0): return false
	if not w.Realtime.Program.Payload.valid_heal_group(x,p,rows,int(d.share)): return false
	var binding:bool=rows.any(func(r):return r.kind=="bind") and d.session==f.paid.session
	if x.has("tick")!=binding:return false
	if binding:
		if not D.integer(x.tick) or absi(int(x.tick)-int(f.paid.tick)-int(d.frame)+int(f.paid.world_frame))>1:return false
		if not w.Realtime.Program.Payload.valid_bind_group(x,p,{"age":int(p.delivery.start)+int(d.slot)*int(p.delivery.interval)},rows,int(d.share),x.hp_after>0):return false
	elif x.has("payload_bind") or x.has("payload_bind_parts"):return false
	var at:=M.unpack3(x.target)
	var has_force:bool=Construct.force(p)!=0 and not rows.is_empty() and x.hp_after>0 and absf(at.z)<0.001
	if x.has("force")!=has_force:return false
	if has_force:
		var force_proof:Variant=x.force
		if not force_proof is Dictionary or force_proof.size()!=2 or not force_proof.get("applied") is bool or not M.valid_pair(force_proof.get("to"),Coordinates.MAX_COORD):return false
		var expected:=Construct.force_destination(w,p,b,M.unpack3(f.paid.field_origin),at,int(d.share)) if force_proof.applied else Vector2(at.x,at.y)
		if expected.distance_to(M.unpack(force_proof.to))>0.002:return false
	return true
static func authorized(w,a:Dictionary,b:Dictionary,amount:int,context:Dictionary)->bool:
	var permit:Dictionary=w.world_field_permit
	if permit.is_empty() or permit.owner!=a.uid or permit.target!=b.uid or permit.amount!=amount or permit.context!=context: return false
	var proof:Dictionary=context.world_field; var row:Dictionary=w.world_fields.get(proof.id,{})
	return not row.is_empty() and row.next==proof.slot and proof.frame==frame(w) and proof.frame==due_frame(row.field,int(proof.slot)) and allowed_at(w,row.field,a,b)
static func valid_field(w,f:Variant,actors:Dictionary)->bool:
	if not f is Dictionary or f.size()!=8+(2 if f.has("lane") else 0)+(2 if f.has("activation") else 0)+(1 if f.has("formation_trace") else 0) or not f.get("id") is String or not actors.has(f.get("owner")) or not f.get("targets") is Array or f.targets.is_empty() or f.targets.size()>3 or not f.get("hostile") is bool or not D.integer(f.get("start")) or f.start<0 or not M.valid_triple(f.get("center"),maxf(w.map_width,w.map_height)*32.0+96.0): return false
	var r:Variant=f.get("paid")
	if not r is Dictionary or not r.get("session") is String or not r.session.begins_with("spar:") or not D.integer(r.get("attack")) or r.attack<1 or r.attack>w.Realtime.MAX_RECORD_ATTACKS or not D.integer(r.get("tick")) or not r.get("program") is Dictionary or not w.Realtime.Program.valid_program(r.program) or not D.world_field(r.program) or r.get("move")!=r.program.base or not S.valid_cost(r,r.move): return false
	if f.has("lane"):
		var parent:Variant=f.get("parent")
		if not parent is Dictionary or not parent.get("program") is Dictionary or not w.Realtime.Program.valid_program(parent.program) or not D.world_lanes(parent.program) or not D.integer(f.lane) or f.lane<0 or f.lane>=parent.program.split.size() or not D.policy(parent.program,int(f.lane)).get("world",false) or not S.valid_cost(parent,parent.get("move","")): return false
		if not M.valid_triple(parent.get("field_origin"),Coordinates.MAX_COORD) or not M.valid_pair(parent.get("field_heading"),1) or not D.integer(parent.get("world_frame")): return false
		if parent.has("field_air_heading") and not w.Realtime.Fields.valid_air_heading(parent.field_air_heading): return false
		if f.has("activation")!=parent.program.split[int(f.lane)].has("after"): return false
		if f.has("activation"):
			if not f.get("prior") is Dictionary or f.prior.get("session")!=parent.session or f.prior.get("rt",{}).get("attack")!=parent.attack or not w.Realtime.Compound.activation_link(parent.program,int(f.lane),f.activation,f.prior): return false
		if not w.Realtime.EntityRuntime.Dynamic.same_seed(lane_paid(parent,int(f.lane),f.get("activation",{})),r) or f.id!=id_for(parent)+"/"+str(int(f.lane)): return false
	elif f.has("activation") or f.id!=id_for(r): return false
	if not r.get("world_targets") is Array or r.world_targets!=f.targets or not r.get("world_hostile") is bool or r.world_hostile!=f.hostile or not D.integer(r.get("world_frame")) or int(r.world_frame)+int(r.program.delivery.start)+int(r.program.get("delay",0))!=int(f.start): return false
	if f.hostile:
		if not r.get("branch_edges") is Array or not r.get("branch_group") is Array: return false
		var expected:Array=r.branch_group.filter(func(uid):return uid!=f.owner and r.branch_edges.any(func(e):return e is Dictionary and f.owner in [e.get("source"),e.get("target")] and uid in [e.get("source"),e.get("target")]))
		expected.sort()
		if expected!=f.targets: return false
	elif r.has("branch_edges"): return false
	if not M.valid_triple(r.get("field_origin"),Coordinates.MAX_COORD) or not M.valid_pair(r.get("field_heading"),1) or (r.has("field_air_heading") and not w.Realtime.Fields.valid_air_heading(r.field_air_heading)): return false
	var seen:Dictionary={}
	for uid in f.targets:
		if not uid is String or uid==f.owner or not actors.has(uid) or seen.has(uid): return false
		seen[uid]=true
	if r.has("formation_body")!=Part.Formation.world(r.program) or (r.has("formation_body") and not Part.valid_descriptor(r.formation_body,r.move)):return false
	var reactive:=Part.Formation.world(r.program) and Part.VM.reactive(r.program.get("vm",[]))
	if f.has("formation_trace")!=reactive or (reactive and not Part.valid_trace(f.formation_trace,int(r.program.delivery.start),r.has("field_air_heading"),r.program.get("vm",[]))):return false
	if reactive and f.formation_trace.has("locks") and not f.formation_trace.locks.all(func(uid):return uid in f.targets):return false
	if not Construct.policy(r.program).is_empty() and (not Construct.permits(r.program) or Construct.tether(r.program) and r.has("field_air_heading")):return false
	var st:=state(r,-1,[],f.get("formation_trace",{}))
	return (st.anchored or drifting(f)) and st.shape==f.shape and st.point.distance_to(M.unpack3(f.center))<0.002
static func valid_history(w,snapshot:Dictionary,actors:Dictionary)->bool:
	var pending:Variant=snapshot.get("world_fields",{})
	if not pending is Dictionary or pending.size()>MAX_FIELDS or (not pending.is_empty() and not snapshot.get("realtime_combat_enabled",false)): return false
	var now:int=floori(float(snapshot.minute)/5.0)*(w.CONTINUOUS_CLOCK_STEPS if snapshot.get("continuous_space_enabled",false) else 48)+int(snapshot.get("rt_subtick",0))
	pending=pending.duplicate(false)
	if not w.Realtime.Program.valid_target_fields(snapshot,actors,now,pending):return false
	var paid:Dictionary={}; var promoted:Dictionary={}; var next:Dictionary={}; var hits:Dictionary={}; var sessions:Dictionary={}; var closed:Dictionary={}
	var prefixes:Dictionary={};var formation_contacts:Dictionary={}
	var fusion_frames:Dictionary={}; var transferred:Dictionary={}; var prior_contacts:Dictionary={}; var native_slots:Dictionary={}
	var events:Array=snapshot.events
	for e in events:
		var d:Dictionary=e.data
		if e.kind in ["spar_started","group_spar_started","group_conflict_started","bird_air_battle_started"]: sessions[str(d.get("session",""))]={"kind":e.kind,"uid":e.uid,"data":d}
		if e.kind=="group_member_joined":
			if not d.get("session") is String or not d.get("edges") is Array:return false
			if not sessions.has(d.session):continue
			var venue:Dictionary=sessions[d.session]
			var updated:Dictionary=venue.data.duplicate(false)
			updated.participants=updated.participants+[e.uid];updated.edges=updated.edges+d.edges
			venue.data=updated
		if e.kind=="rt_move_released" and (D.world_field(d.get("program",{})) or D.world_lanes(d.get("program",{}))): paid[id_for(d)]={"owner":e.uid,"data":d}
		if e.kind=="battle_action" and d.get("rt",{}).get("branch_partial",false):
			var c:Dictionary=d.rt.get("carrier",d.rt.get("air_contact",d.rt.get("body",{})))
			var lane_id:=id_for({"session":d.session,"attack":d.rt.attack})+"/"+str(int(c.get("branch",0)))
			if transferred.has(lane_id): return false
			if Part.Formation.world(d.get("program",{})):
				var key:=id_for({"session":d.session,"attack":d.rt.attack})
				if promoted.has(key) or native_slots.has(lane_id) or int(c.get("life_slot",-1))!=0:return false
				formation_contacts[key]=c.get("trace",{})
			native_slots[lane_id]=maxi(int(native_slots.get(lane_id,-1)),int(c.get("life_slot",c.get("native",{}).get("life_slot",0))))
			prior_contacts[int(d.serial)]={"owner":e.uid,"data":d}
		if e.kind=="world_field_promoted":
			if not valid_field(w,d,actors) or d.owner!=e.uid or promoted.has(d.id) or d.start>now: return false
			var original:Dictionary=d.get("parent",d.paid)
			var r:Dictionary=paid.get(id_for(original),{})
			if not r.is_empty() and (r.owner!=d.owner or JSON.stringify(r.data,"",true)!=JSON.stringify(original,"",true)): return false
			if r.is_empty() and events.size()<500: return false
			if Part.Formation.world(d.paid.program):
				if int(native_slots.get(d.id+"/0",-1))>0:return false
				if formation_contacts.has(d.id) and not w.Realtime.EntityRuntime.Dynamic.same_seed(formation_contacts[d.id],d.get("formation_trace",{})):return false
			if d.has("lane"):
				if int(native_slots.get(d.id,-1))>0: return false
				if d.has("activation"):
					var prior:Dictionary=prior_contacts.get(int(d.activation.serial),{})
					if prior.is_empty() and events.size()<500: return false
					if not prior.is_empty() and (prior.owner!=d.owner or not w.Realtime.EntityRuntime.Dynamic.same_seed(prior.data,d.prior)): return false
				transferred[d.id]=true
			var venue:Dictionary=sessions.get(d.paid.session,{})
			if not venue.is_empty():
				var v:Dictionary=venue.data
				if (venue.kind=="group_conflict_started")!=d.hostile or (venue.kind=="bird_air_battle_started" and v.get("kind")!="spar"): return false
				var ids:Array=v.get("participants",[venue.uid,v.get("partner","")])
				if d.owner not in ids or not d.targets.all(func(uid):return uid in ids): return false
				if not d.hostile and d.targets.size()!=ids.size()-1: return false
				if d.hostile and v.get("edges",[])!=d.paid.branch_edges: return false
			elif events.size()<500: return false
			promoted[d.id]=d; next[d.id]=1
		if e.kind=="world_field_clash":
			if d.size()!=3 or not D.integer(d.get("frame")) or d.frame>now or not d.get("sources") is Array or d.sources.size()!=2 or not d.get("dissipated") is Array or d.dissipated.size()!=2:return false
			var clash_rows:Array=[];var clash_ids:Array=[]
			for i in range(2):
				var source:Variant=d.sources[i]
				if not source is Dictionary or source.size()!=3 or not valid_field(w,source.get("field"),actors):return false
				var f:Dictionary=source.field
				if closed.has(f.id) or f.id in clash_ids or not D.integer(source.get("slot")) or source.slot<1 or source.slot>=f.paid.program.delivery.count or d.frame>due_frame(f,int(source.slot)):return false
				if promoted.has(f.id):
					if JSON.stringify(promoted[f.id],"",true)!=JSON.stringify(f,"",true) or next.get(f.id)!=source.slot:return false
				elif events.size()<500:return false
				if not valid_motion(f,source.get("motion"),int(d.frame),prefixes.get(f.id,[])):return false
				var row:Dictionary={"field":f,"next":int(source.slot),"motion":source.motion}
				if not D.integer(d.dissipated[i]) or d.dissipated[i]!=source_budget(row):return false
				clash_rows.append(row);clash_ids.append(f.id)
			if clash_ids[0]>=clash_ids[1] or e.uid!=clash_rows[0].field.owner or not clash_contact(w,clash_rows[0],clash_rows[1],int(d.frame)):return false
			for id in clash_ids:closed[id]=true
		if e.kind=="world_field_fused":
			if d.size()!=(4 if d.has("left_count") else 3) or not D.integer(d.get("frame")) or d.frame>now or not d.get("sources") is Array or d.sources.size()<2 or d.sources.size()>MAX_FIELDS or not d.get("solution") is Dictionary: return false
			var left:int=int(d.get("left_count",1))
			if d.sources.size()>2:
				if not D.integer(d.get("left_count")) or left<1 or left>=d.sources.size():return false
			elif d.has("left_count"):return false
			var rows:Array=[]; var ids:Array=[]
			for source in d.sources:
				if not source is Dictionary or source.size()!=3 or not valid_field(w,source.get("field"),actors): return false
				var f:Dictionary=source.field
				if f.id in ids or not fusing(f) or closed.has(f.id) or fusion_frames.get(f.id,-1)>=d.frame or f.start>=d.frame or not D.integer(source.get("slot")) or source.slot<1 or source.slot>=f.paid.program.delivery.count or d.frame>due_frame(f,int(source.slot)): return false
				if promoted.has(f.id):
					if JSON.stringify(promoted[f.id],"",true)!=JSON.stringify(f,"",true) or next.get(f.id)!=source.slot: return false
				elif events.size()<500: return false
				if not valid_motion(f,source.get("motion"),int(d.frame),prefixes.get(f.id,[])): return false
				ids.append(f.id); rows.append(collision_row(f,source.motion,int(source.slot),int(d.frame)))
			if ids[0]>=ids[left] or d.sources[0].field.owner!=e.uid:return false
			var x:Array=ids.slice(0,left);var y:Array=ids.slice(left)
			var sx:=x.duplicate();sx.sort();var sy:=y.duplicate();sy.sort()
			if x!=sx or y!=sy or not same_sweep(rows.slice(0,left)) or not same_sweep(rows.slice(left)):return false
			# A multi-source side must share the actual preceding fusion
			# seed; mere simultaneous nearby trajectories do not suffice.
			for side in [d.sources.slice(0,left),d.sources.slice(left)]:
				if side.size()<=1:continue
				var seed:=current_seed(side[0].field,int(d.frame)-1,side[0].motion)
				if seed.is_empty():return false
				for item in side:
					var other:=current_seed(item.field,int(d.frame)-1,item.motion)
					if other.is_empty() or other.frame!=seed.frame or other.center!=seed.center or other.velocity!=seed.velocity or other.shape!=seed.shape:return false
				# Do not omit a live paid sibling of the prior fused entity.
				for sibling in promoted:
					if sibling in ids or closed.has(sibling) or not prefixes.has(sibling):continue
					var other_field:Dictionary=promoted[sibling]
					var other_slot:int=int(next.get(sibling,1))
					if other_slot>=int(other_field.paid.program.delivery.count) or int(d.frame)>due_frame(other_field,other_slot):continue
					var other_seed:=current_seed(other_field,int(d.frame)-1,prefixes[sibling])
					if not other_seed.is_empty() and other_seed.frame==seed.frame and other_seed.center==seed.center and other_seed.velocity==seed.velocity and other_seed.shape==seed.shape:return false
			var answer:=group_answer(w,rows.slice(0,left),rows.slice(left))
			if answer.is_empty() or not w.Realtime.EntityRuntime.Dynamic.same_seed(answer,d.solution): return false
			for i in range(rows.size()):
				var source:Dictionary=d.sources[i]; var f:Dictionary=source.field
				var trace:Array=source.motion.duplicate(true)
				trace[-1].fusion=world_seed(rows[i],answer,int(d.frame))
				prefixes[f.id]=trace; fusion_frames[f.id]=int(d.frame)
		if e.kind=="hit" and d.has("world_field"):
			var proof:Variant=d.world_field
			if not proof is Dictionary or proof.size()!=(7 if proof.has("damage_share") else 6) or not D.integer(proof.get("damage_share",100)) or proof.get("damage_share",100)<5 or proof.get("damage_share",100)>100 or not proof.get("id") is String or not D.integer(proof.get("slot")) or not D.integer(proof.get("frame")) or not D.integer(proof.get("share")) or not D.integer(proof.get("potential")) or proof.potential<0 or not M.valid_triple(proof.get("target"),Coordinates.MAX_COORD) or d.amount>floori(float(proof.potential)*float(proof.share)*int(proof.get("damage_share",100))/10000.0): return false
			var key:String=proof.id+":"+str(int(proof.slot))
			if hits.has(key): return false
			hits[key]={"event":e,"proof":proof}
		if e.kind=="world_field_pulse":
			if not d.get("id") is String or not D.integer(d.get("slot")) or not D.integer(d.get("frame")) or not D.integer(d.get("share")) or not D.integer(d.get("hit")) or not D.integer(d.get("damage")) or not D.integer(d.get("potential")) or not d.get("target") is String or not d.get("session") is String: return false
			if closed.has(d.id) or d.slot<1 or d.share<1 or d.share>100 or d.frame>now or d.damage<0 or d.potential<0 or (d.hit>0)!=(d.damage>0): return false
			if not valid_field(w,d.get("field"),actors) or d.field.id!=d.id: return false
			var f:Dictionary=promoted.get(d.id,pending.get(d.id,{}).get("field",d.field))
			if JSON.stringify(f,"",true)!=JSON.stringify(d.field,"",true): return false
			if d.has("motion")!=tracked(f) or not valid_motion(f,d.get("motion",[]),int(d.frame),prefixes.get(d.id,[])): return false
			if tracked(f): prefixes[d.id]=d.motion
			if f.is_empty():
				if events.size()<500: return false
			else:
				if f.owner!=e.uid or d.slot>=int(f.paid.program.delivery.count) or d.frame<due_frame(f,int(d.slot)) or d.share!=share(f,int(d.slot)) or (d.target!="" and d.target not in f.targets): return false
				if next.has(d.id) and next[d.id]!=d.slot: return false
			if d.target!="" and d.session!="":
				var venue:Dictionary=sessions.get(d.session,{})
				if venue.is_empty():
					if events.size()<500: return false
				else:
					var members:Array=venue.data.get("participants",[venue.uid,venue.data.get("partner","")])
					if f.owner not in members or d.target not in members: return false
					if venue.kind=="group_conflict_started" and not venue.data.edges.any(func(x):return f.owner in [x.source,x.target] and d.target in [x.source,x.target]): return false
			if not valid_effects(w,f,d,actors): return false
			var key:String=d.id+":"+str(int(d.slot))
			if d.hit>0:
				if not hits.has(key):
					if events.size()<500: return false
				else:
					var h:Dictionary=hits[key]; var hd:Dictionary=h.event.data; var pr:Dictionary=h.proof
					if hd.serial!=d.hit or hd.amount!=d.damage or hd.attacker!=e.uid or h.event.uid!=d.target or hd.session!=d.session or pr.frame!=d.frame or pr.share!=d.share or pr.potential!=d.potential: return false
					if d.has("effects"):
						var damage:Dictionary=w.Realtime.Program.Payload.aggregate_row(d.effects.payload_budget.rows,"damage")
						if damage.is_empty() or pr.get("damage_share",100)!=damage.share or d.effects.target!=pr.target or d.effects.hp_before!=hd.hp_before or d.effects.hp_after!=hd.hp_after: return false
					if not f.is_empty():
						var b:Dictionary={"species_id":hd.get("target_body_species",hd.body_species),"size_value":hd.body_size[1],"is_egg":false}
						if not w.Realtime.Morph.neutral(hd.get("body_form",[100,100])[1]): b.body_shape=w.Realtime.Morph.descriptor(hd.body_form[1])
						if not overlaps(w,f,b,M.unpack3(pr.target),int(d.frame),d.get("motion",[])) or hd.move!=f.paid.move or (d.session=="" and not f.hostile): return false
						var c:=center_at(f,int(d.frame),d.get("motion",[])); var at:=M.unpack3(pr.target)
						if w.pos(hd.from)!=Vector2i(roundi(c.x/32.0),roundi(c.y/32.0)) or w.pos(hd.to)!=Vector2i(roundi(at.x/32.0),roundi(at.y/32.0)): return false
						var v:Dictionary=sessions.get(d.session,{})
						if d.session!="" and not v.is_empty():
							var ids:Array=v.data.get("participants",[v.uid,v.data.get("partner","")])
							if f.owner not in ids or d.target not in ids or (v.kind=="group_conflict_started" and not v.data.edges.any(func(x):return f.owner in [x.source,x.target] and d.target in [x.source,x.target])): return false
					hits.erase(key)
			next[d.id]=int(d.slot)+1
		if e.kind=="world_field_ended":
			if not d.get("id") is String or closed.has(d.id) or not D.integer(d.get("frame")): return false
			var f:Dictionary=promoted.get(d.id,{})
			if not f.is_empty():
				if f.owner!=e.uid: return false
				if d.has("reason"):
					if not drifting(f) or d.reason not in ["obstacle","clock_gap","material","tension"] or not D.integer(d.get("last_frame")) or d.last_frame<f.start or d.frame<=d.last_frame or d.frame>now or (d.reason!="clock_gap")!=(int(d.frame)==int(d.last_frame)+1): return false
					var end_frame:=int(d.frame) if d.reason!="clock_gap" else int(d.last_frame)
					if d.has("motion")!=tracked(f) or not valid_motion(f,d.get("motion",[]),end_frame,prefixes.get(d.id,[])): return false
					if not M.valid_triple(d.get("from"),Coordinates.MAX_COORD) or not M.valid_triple(d.get("to"),Coordinates.MAX_COORD) or M.unpack3(d.from).distance_to(center_at(f,int(d.last_frame),d.get("motion",[])))>0.002 or M.unpack3(d.to).distance_to(center_at(f,end_frame,d.get("motion",[])))>0.002: return false
					if d.reason=="tension" and (not Construct.tether(f.paid.program) or not state_at(f,end_frame,d.get("motion",[])).get("broken",false)):return false
					if d.reason=="material":
						if not valid_material_end(w,f,d,int(next.get(d.id,1)),int(e.minute),actors,snapshot.water_cells): return false
					elif d.has("material"): return false
					if next.get(d.id,0)>=f.paid.program.delivery.count: return false
				elif next.get(d.id,0)!=f.paid.program.delivery.count: return false
			closed[d.id]=true
	if not hits.is_empty(): return false
	for id in pending:
		var row:Variant=pending[id]
		if not row is Dictionary or not valid_field(w,row.get("field"),actors) or row.field.id!=id or closed.has(id) or not D.integer(row.get("next")): return false
		var f:Dictionary=row.field
		if row.size()!=2+(1 if drifting(f) else 0)+(1 if tracked(f) else 0): return false
		if drifting(f) and (not D.integer(row.get("last_frame")) or row.last_frame!=now-1 or row.last_frame<f.start): return false
		if row.has("motion")!=tracked(f) or not valid_motion(f,row.get("motion",[]),int(row.get("last_frame",f.start)),prefixes.get(id,[])): return false
		if Construct.tether(f.paid.program) and state_at(f,int(row.get("last_frame",f.start)),row.get("motion",[])).get("broken",false):return false
		if f.start>=now or row.next<1 or row.next>=int(f.paid.program.delivery.count) or now>due_frame(f,int(row.next)): return false
		if promoted.has(id):
			if JSON.stringify(promoted[id],"",true)!=JSON.stringify(f,"",true) or next[id]!=row.next: return false
		elif events.size()<500: return false
		if row.next>1 and now<=due_frame(f,int(row.next)-1): return false
	for id in promoted:
		if not closed.has(id) and not pending.has(id): return false
	# A handed-off branch may never remain spendable in its original motor,
	# even if the world field has already finished.
	for f in promoted.values():
		if not f.has("lane") and not Part.Formation.world(f.paid.program): continue
		var s:Dictionary=snapshot.get("duels",{}).get(f.paid.session,{})
		var attack:Dictionary=s.get("rt",{}).get("motors",{}).get(f.owner,{}).get("attack",{})
		if int(attack.get("id",-1))==int(f.paid.attack) and (not f.has("lane") or not int(attack.get("spent_children",0))&(1<<int(f.lane))): return false
	for row in pending.values():
		var f:Dictionary=row.field
		if not f.has("lane") and not Part.Formation.world(f.paid.program): continue
		var s:Dictionary=snapshot.get("duels",{}).get(f.paid.session,{})
		var attack:Dictionary=s.get("rt",{}).get("motors",{}).get(f.owner,{}).get("attack",{})
		if int(attack.get("id",-1))==int(f.paid.attack) and (not f.has("lane") or not int(attack.get("spent_children",0))&(1<<int(f.lane))): return false
	return true
