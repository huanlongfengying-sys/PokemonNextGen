extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Bounded delivery policy. Time trigger threshold/count adapted from
## AzyrGames/GodotProjectileEngine projectile_behavior_trigger_time.gd (MIT).
## Piercing target filtering adapted from projectile_behavior_piercing.gd.
## No independent HP/SP owner.
const Topology=preload("res://runtime/ecology/ecology_skill_topology.gd")
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Chemistry=preload("res://runtime/ecology/ecology_skill_chemistry.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const LEGACY_BRANCHES:=6
# 5% is the native energy allocation granularity, not a topology limit.
const MAX_BRANCHES:=100/5
const MAX_SLOTS:=4
const MAX_SEQUENCE_SLOTS:=8
const MAX_STREAM_SLOTS:=60
const MAX_CONTACTS:=MAX_BRANCHES*MAX_STREAM_SLOTS
const Construct=preload("res://runtime/ecology/ecology_skill_construct.gd")
const FIELD_MAX_AGE:=180
const WORLD_MAX_AGE:=14400
static func integer(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and int(v)==v
static func compile(v:Variant)->Dictionary:
	if v is Dictionary and v.get("mode")=="sequence":
		if v.size()!=2 or not v.get("steps") is Array or v.steps.size()<2 or v.steps.size()>MAX_SEQUENCE_SLOTS: return {}
		var steps:Array=[]; var attached:=false; var elapsed:=0
		for i in range(v.steps.size()):
			var step:Variant=v.steps[i]
			if not step is Dictionary: return {}
			var op:Variant=step.get("op")
			if i==0:
				if op!="contact" or step.size()!=1: return {}
				steps.append({"op":"contact"})
			elif op=="pierce":
				if attached or step.size()!=1: return {}
				steps.append({"op":"pierce"})
			elif op=="relaunch":
				if not attached or not step.keys().all(func(k):return k in ["op","turn","vm","return"]) or not integer(step.get("turn")) or absf(step.turn)>180 or int(step.turn)%5!=0: return {}
				var next:Dictionary={"op":"relaunch","turn":int(step.turn)}
				if step.has("return"):
					if not step.return is bool or not step.return: return {}
					next.return=true
				if step.has("vm"):
					var code:=VM.compile(step.vm)
					if code.is_empty() or VM.Flow.operations(code).any(func(x):return x.op in ["reflect","after_bounce"]): return {}
					next.vm=code
				attached=false
				steps.append(next)
			elif op=="attach":
				if step.size()!=2 or not integer(step.get("interval")) or step.interval<2 or step.interval>=60: return {}
				attached=true; elapsed+=int(step.interval)
				if elapsed>=60: return {}
				steps.append({"op":"attach","interval":int(step.interval)})
			else: return {}
		return {"mode":"sequence","steps":steps}
	if not v is Dictionary or v.get("mode") not in VM.Operations.DELIVERY_MODES or not integer(v.get("count")) or v.count<2: return {}
	# World source contributions are percentage tokens. A pulse must
	# own at least one token; the resource budget, not legacy slot width,
	# bounds this graph. Ordinary legacy contact indices are unchanged.
	var stream:bool=v.get("stream",false)==true
	if v.has("stream") and (not v.stream is bool or not stream or v.mode!="pulse" or v.has("detach") or v.has("targets")):return {}
	if v.count>(100 if v.get("mode")=="pulse" and v.get("world",false)==true else MAX_STREAM_SLOTS if stream else MAX_SLOTS): return {}
	var out:Dictionary={"mode":v.mode,"count":int(v.count)}
	if v.mode=="pulse":
		var detached:bool=v.get("detach",false)==true
		if v.has("detach") and (not v.detach is bool or not detached): return {}
		var world:bool=v.get("world",false)==true
		if v.has("world") and (not v.world is bool or not world or not detached or v.has("targets")): return {}
		var drift:bool=v.get("drift",false)==true
		if v.has("drift") and (not v.drift is bool or not drift or not world): return {}
		var seek:Variant=v.get("seek",0)
		if v.has("seek") and (not drift or not integer(seek) or seek<1 or seek>10): return {}
		var fuse:bool=v.get("fuse",false)==true
		if v.has("fuse") and (not drift or not fuse or not v.fuse is bool): return {}
		var construct:Dictionary={}
		if v.has("construct"):
			construct=Construct.compile(v.construct)
			if construct.is_empty() or not world or not drift or not v.has("seek") or fuse:return {}
		var spread:Variant=v.get("targets",1)
		if v.has("targets") and (not integer(spread) or spread<2 or spread>3): return {}
		if v.has("targets"): out.targets=int(spread)
		if v.size()!=(5 if detached else 4)+(1 if v.has("targets") else 0)+(1 if world else 0)+(1 if drift else 0)+(1 if v.has("seek") else 0)+(1 if fuse else 0)+(1 if v.has("weights") else 0)+(1 if stream else 0)+(1 if not construct.is_empty() else 0) or not integer(v.get("start")) or not integer(v.get("interval")) or v.start<1 or v.start>60 or v.interval<(1 if stream else 2) or v.start+v.interval*(v.count-1)>(FIELD_MAX_AGE if v.has("seek") or fuse else WORLD_MAX_AGE if world else FIELD_MAX_AGE if detached else 60): return {}
		if detached: out.detach=true
		if world: out.world=true
		if drift: out.drift=true
		if v.has("seek"): out.seek=int(seek)
		if not construct.is_empty():out.construct=construct
		if fuse: out.fuse=true
		out.start=int(v.start); out.interval=int(v.interval)
		if stream:out.stream=true
		if v.has("weights"):
			if detached or v.has("targets") or not v.weights is Array or v.weights.size()!=int(v.count):return {}
			var total:=0;var weights:Array=[]
			for value in v.weights:
				if not integer(value) or value<1 or value>100:return {}
				total+=int(value);weights.append(int(value))
			if total!=100:return {}
			out.weights=weights
	elif v.mode=="attach":
		if v.size()!=3 or not integer(v.get("interval")) or v.interval<2 or v.interval*(v.count-1)>=60: return {}
		out.interval=int(v.interval)
	elif v.size()!=2: return {}
	return out
static func valid_branch_key(k:Variant,limit:int)->bool:
	return k is String and k.is_valid_int() and str(int(k))==k and int(k)>=0 and int(k)<limit
static func children(p:Dictionary)->Array:
	return p.get("split",[{"angle":0,"share":100,"after_fusion":p.after_fusion}] if p.has("after_fusion") else [{"angle":0,"share":100}])
## A timed fork shares a single inert travel stem. The child program is
## the original continuation preceded by the actual travel and deflection.
## No separate energy pool or fabricated child origin.
static func fork_age(p:Dictionary)->int:
	return int(p.get("fork_after",0))
static func initial_angle(p:Dictionary,bi:int)->float:
	return 0.0 if p.get("coalesce",false) or p.has("topology") or fork_age(p)>0 else float(children(p)[bi].angle)
static func route(p:Dictionary,bi:int)->Array:
	if fork_age(p)==0: return []
	var child:Dictionary=children(p)[bi]
	return child.get("path",[{"at":p.fork_after,"angle":child.angle}])
static func route_ready(p:Dictionary,bi:int,age_now:int)->bool:
	var path:=route(p,bi)
	return path.is_empty() or age_now>int(path.back().at)
static func merge_age(p:Dictionary)->int:
	return int(p.get("merge_after",0))
static func armed(p:Dictionary,bi:int,age_now:int,spent:int=0)->bool:
	if p.has("topology"): return p.topology[Topology.index_at(p,age_now)].contact and Topology.representative(p,bi,age_now,spent)
	return route_ready(p,bi,age_now) and (merge_age(p)==0 or bi==0 and age_now>merge_age(p))
static func weight(p:Dictionary,bi:int,age_now:int,spent:int=0)->int:
	if p.has("topology"): return Topology.weight(p,Topology.mask(p,bi,age_now)&~spent)
	return 100 if merge_age(p)>0 and age_now>merge_age(p) and bi==0 else int(children(p)[bi].share)
static func prefix_key(p:Dictionary,bi:int,age_now:int)->String:
	if route_ready(p,bi,age_now): return "leaf:"+str(bi)
	var key:=""
	for step in route(p,bi):
		if age_now<=int(step.at): break
		key+="%d:%d/"%[int(step.at),int(step.angle)]
	return "stem:"+key
static func consume(w,a:Dictionary,m:Dictionary,bi:int,age_now:int,gone:int,reason:String,stem:bool=false)->int:
	var p:Dictionary=m.attack.program
	if p.has("topology"): return Topology.consume(w,a,m,bi,age_now,gone,reason)
	return gone|(group_mask(p,bi,age_now) if stem else 1<<bi)
static func proof_weight(p:Dictionary,bi:int,c:Dictionary)->int:
	if p.has("topology"):
		return Topology.weight(p,int(c.topology_mask)) if Topology.valid_mask(p,bi,int(c.get("age",0)),c.get("topology_mask")) else -1
	return weight(p,bi,int(c.get("age",0)))
static func proof_remaining(p:Dictionary,bi:int,c:Dictionary,spent:int)->int:
	return proof_weight(p,bi,c) if p.has("topology") else remaining(p,bi,spent,int(c.get("age",0)))
static func group_mask(p:Dictionary,bi:int,age_now:int)->int:
	if p.has("topology"): return Topology.mask(p,bi,age_now)
	var key:=prefix_key(p,bi,age_now); var mask:=0
	for i in range(children(p).size()):
		if prefix_key(p,i,age_now)==key: mask|=1<<i
	return mask
static func representative(p:Dictionary,bi:int,age_now:int,spent:int)->bool:
	var mask:=group_mask(p,bi,age_now)&~spent
	return mask&(1<<bi)!=0 and mask&((1<<bi)-1)==0
static func visible_indices(p:Dictionary,age_now:int,spent:int=0)->Array:
	var out:Array=[]
	for i in range(children(p).size()):
		if representative(p,i,age_now,spent): out.append(i)
	return out
static func code(p:Dictionary,bi:int)->Array:
	var child:Dictionary=children(p)[bi]
	var body:Array=child.get("vm",p.get("vm",[]))
	if VM.has_material(body): body=VM.lower_material(body,Chemistry.motion_properties(p))
	if fork_age(p)==0: return body
	var out:Array=[]; var previous:Variant=0 if p.fork_after is int else 0.0
	for step in route(p,bi):
		out.append({"op":"wait","ticks":step.at-previous})
		if int(step.angle)!=0: out.append({"op":"turn","degrees":step.angle})
		previous=step.at
	out.append_array(body)
	return out
## Every internal prefix must have >=2 distinct outgoing choices at the
## same time. A leaf cannot also be a parent. No disconnected ghost branch.
static func valid_tree(p:Dictionary)->bool:
	var nodes:Dictionary={}
	for i in range(children(p).size()):
		var path:=route(p,i); var key:=""; var angle:=0
		for step in path:
			var old:Dictionary=nodes.get(key,{"at":int(step.at),"next":{},"terminal":false})
			if old.terminal or old.at!=int(step.at): return false
			old.next[int(step.angle)]=true; nodes[key]=old
			key+="%d:%d/"%[int(step.at),int(step.angle)]
			angle+=int(step.angle)
		if angle!=int(children(p)[i].angle) or nodes.has(key): return false
		nodes[key]={"terminal":true}
	return nodes.values().all(func(n):return n.terminal or n.next.size()>=2)
## All original paid paths must actually converge. The representative
## continues along its own declared stream; the others are consumed.
static func convergence(p:Dictionary,origin:Variant,h:Variant)->Dictionary:
	var age:=merge_age(p)
	if age<=0: return {}
	var spatial:=origin is Vector3; var positions:Array=[]
	for i in range(children(p).size()):
		var path:=code(p,i)
		var state:=VM.sample3(path,p.carrier,origin,h,age) if spatial else VM.sample(path,p.carrier,origin,h,age)
		positions.append(state.point)
	if positions.is_empty() or not positions.all(func(x):return x.distance_to(positions[0])<0.001): return {}
	return {"point":Motor.pack3(positions[0]) if spatial else Motor.pack(positions[0]),"members":children(p).size(),"share":100}
static func merge_permits(p:Dictionary)->bool:
	var age:=merge_age(p)
	if age<=0 or fork_age(p)<=0 or age>45 or active(p) or not p.get("multi",false) or not p.has("payload"): return false
	var separate:=false
	for i in range(children(p).size()):
		if not route_ready(p,i,age) or children(p)[i].has("payload") or VM.reactive(code(p,i)): return false
		if i>0:
			var early:=int(route(p,i).back().at)+1
			separate=separate or VM.sample(code(p,i),p.carrier,Vector2.ZERO,Vector2.RIGHT,early).point.distance_to(VM.sample(code(p,0),p.carrier,Vector2.ZERO,Vector2.RIGHT,early).point)>0.01
	return separate and not convergence(p,Vector2.ZERO,Vector2.RIGHT).is_empty()
static func perform_merge(w,a:Dictionary,m:Dictionary,age:int,spatial:bool)->bool:
	var p:Dictionary=m.attack.program
	if p.has("topology"): return Topology.stage(w,a,m,age,spatial)
	if merge_age(p)==0 or age<=merge_age(p): return true
	if m.attack.get("merged",false): return true
	if age!=merge_age(p)+1 or int(m.attack.get("spent_children",0))!=0 or not m.attack.branch_rows.is_empty(): return false
	var origin:=Motor.unpack3(m.attack.origin)
	var h:Variant=Motor.unpack3(m.air_heading) if spatial else Motor.unpack(m.heading)
	var point:Variant=origin if spatial else Vector2(origin.x,origin.y)
	var result:=convergence(p,point,h)
	if result.is_empty(): return false
	var id:String=w.duel_of(a.uid); var session:Dictionary=w.duels[id]
	result.merge({"session":id,"attack":int(m.attack.id),"tick":int(session.rt.ticks),"age":age,"origin":m.attack.origin.duplicate(),"heading":m.air_heading.duplicate() if spatial else m.heading.duplicate()})
	m.attack.merged=true
	m.attack.spent_children=(1<<children(p).size())-2
	w.event("skill_merged",a.uid,result)
	return true
static func valid_merge(d:Dictionary,release:Dictionary)->bool:
	var p:Dictionary=release.get("program",{})
	if merge_age(p)==0 or d.size()!=9 or not integer(d.get("age")) or d.age!=merge_age(p)+1 or not integer(d.get("tick")) or d.tick-release.tick!=int(d.age)+int(p.get("delay",0)) or d.get("attack")!=release.attack or d.get("session")!=release.session: return false
	if not Motor.valid_triple(d.get("origin"),Coordinates.MAX_COORD) or d.origin!=release.get("merge_origin") or not d.get("heading") is Array or d.heading!=release.get("merge_heading"): return false
	var spatial:bool=d.heading.size()==3
	if not (Motor.valid_triple(d.heading,1) if spatial else Motor.valid_pair(d.heading,1)): return false
	var h:Variant=Motor.unpack3(d.heading) if spatial else Motor.unpack(d.heading)
	if absf(h.length()-1.0)>0.001: return false
	var origin:=Motor.unpack3(d.origin); var pos:Variant=origin if spatial else Vector2(origin.x,origin.y)
	var expected:=convergence(p,pos,h)
	if expected.is_empty() or d.get("members")!=expected.members or d.get("share")!=100 or not (Motor.valid_triple(d.get("point"),Coordinates.MAX_COORD) if spatial else Motor.valid_pair(d.get("point"),Coordinates.MAX_COORD)): return false
	return Motor.unpack3(d.point).distance_to(Motor.unpack3(expected.point))<0.002 if spatial else Motor.unpack(d.point).distance_to(Motor.unpack(expected.point))<0.002
static func active(p:Dictionary)->bool:
	if p.has("delivery"): return true
	for c in p.get("split",[]):
		if c.has("delivery"): return true
	return false
static func policy(p:Dictionary,branch:int)->Dictionary:
	var list:=children(p)
	if branch<0 or branch>=list.size(): return {}
	return list[branch].get("delivery",p.get("delivery",{}))
static func world_field(p:Dictionary)->bool:
	return p.get("delivery",{}).get("world",false)==true
static func world_lanes(p:Dictionary)->bool:
	return p.get("carrier")=="compound" and p.get("split",[]).any(func(c):return c.get("delivery",{}).get("world",false))
static func detachable(p:Dictionary)->bool:
	var list:=children(p)
	return list.any(func(c):return c.get("delivery",p.get("delivery",{})).get("detach",false))
static func short_mask(p:Dictionary)->int:
	var mask:=0
	for i in range(children(p).size()):
		if not policy(p,i).get("detach",false): mask|=1<<i
	return mask
static func branch_limit(p:Dictionary,bi:int)->int:
	return FIELD_MAX_AGE if policy(p,bi).get("detach",false) else 60
static func detach_age(p:Dictionary)->int:
	if short_mask(p)!=0: return 60
	var n:=0
	for i in range(children(p).size()): n=maxi(n,int(policy(p,i).get("start",0)))
	return n
static func max_age(p:Dictionary)->int:
	return FIELD_MAX_AGE if detachable(p) else 60
static func count(p:Dictionary,branch:int)->int:
	var d:=policy(p,branch)
	return d.steps.size() if d.get("mode")=="sequence" else int(d.get("count",1))
static func fanout(p:Dictionary,bi:int)->int:
	return int(policy(p,bi).get("targets",1))
static func spread(p:Dictionary)->bool:
	for i in range(children(p).size()):
		if fanout(p,i)>1: return true
	return false
static func stride(p:Dictionary)->int:
	# Preserve every legacy index; wider strides are needed only by
	# newly admitted long sequences. Spread retains its original 12.
	var width:=MAX_SLOTS*3 if spread(p) else MAX_SLOTS
	for bi in range(children(p).size()): width=maxi(width,count(p,bi)*fanout(p,bi))
	return width
static func index(p:Dictionary,branch:int,slot:int=0,rank:int=0)->int:
	return branch*stride(p)+slot*fanout(p,branch)+rank if active(p) else branch
static func branch(p:Dictionary,idx:int)->int:
	return floori(float(idx)/stride(p)) if active(p) else idx
static func slot(p:Dictionary,idx:int)->int:
	return floori(float(posmod(idx,stride(p)))/fanout(p,branch(p,idx))) if active(p) else 0
static func rank(p:Dictionary,idx:int)->int:
	return posmod(posmod(idx,stride(p)),fanout(p,branch(p,idx))) if active(p) else 0
static func pulse_targets(p:Dictionary,rows:Array,bi:int,si:int)->Array:
	var out:Array=[]
	for row in rows:
		if branch(p,int(row.index))==bi and slot(p,int(row.index))==si: out.append(row.target)
	return out
static func contact_slot(c:Dictionary)->int:
	return int(c.get("life_slot",0))
static func contact_index(p:Dictionary,c:Dictionary)->int:
	return index(p,int(c.get("branch",0)),contact_slot(c),int(c.get("pulse_rank",0)))
static func share(p:Dictionary,c:Dictionary)->int:
	var total:=int(c.get("share",100))
	var bi:=int(c.get("branch",0)); var width:=fanout(p,bi)
	var n:=count(p,bi)*width; var i:=contact_slot(c)*width+int(c.get("pulse_rank",0))
	# Floor-difference allocation (existing Combo budget formula).
	return partition_prefix(p,bi,total,i+1)-partition_prefix(p,bi,total,i)
## One integer partition rule for contact, fusion and transferred fields.
static func partition_prefix(p:Dictionary,bi:int,total:int,spent:int)->int:
	var weights:Array=policy(p,bi).get("weights",[])
	if weights.is_empty():return allocated_prefix(total,count(p,bi)*fanout(p,bi),spent)
	var sum:=0
	for i in range(clampi(spent,0,weights.size())):sum+=int(weights[i])
	return floori(float(total*sum)/100.0)
static func allocated_prefix(total:int,n:int,spent:int)->int:
	return floori(float(total*clampi(spent,0,n))/maxi(1,n))
static func allocated_remaining(total:int,n:int,spent:int)->int:
	return total-allocated_prefix(total,n,spent)
static func paid_remaining(p:Dictionary,bi:int,cost:int,spent:int=0)->int:
	var prefix:=0
	for j in range(bi): prefix+=int(children(p)[j].share)
	var total:=int(children(p)[bi].share)
	var used:=total-remaining(p,bi,spent)
	return floori(float(cost)*(prefix+total)/100.0)-floori(float(cost)*(prefix+used)/100.0)
static func due(policy_row:Dictionary,age:int)->int:
	if policy_row.get("mode")!="pulse": return -1
	var delta:=age-int(policy_row.start)
	if delta<0 or delta%int(policy_row.interval)!=0: return -1
	var i:=floori(float(delta)/int(policy_row.interval))
	return i if i<int(policy_row.count) else -1
static func operation(d:Dictionary,n:int)->String:
	if d.get("mode")=="sequence":
		return str(d.steps[n].op) if n>=0 and n<d.steps.size() else ""
	return str(d.get("mode",""))
static func attach_base(d:Dictionary,n:int=-1)->int:
	if d.get("mode")=="attach": return 0
	if d.get("mode")=="sequence":
		if n<0:
			for i in range(1,d.steps.size()):
				if d.steps[i].op=="attach": return i-1
		elif n<d.steps.size() and n>0 and d.steps[n].op=="attach":
			var i:=n-1
			while i>0 and d.steps[i].op=="attach": i-=1
			return i
	return -1
static func attach_delay(d:Dictionary,n:int)->int:
	if d.get("mode")=="attach": return n*int(d.interval)
	var total:=0
	for i in range(attach_base(d,n)+1,n+1): total+=int(d.steps[i].interval)
	return total
static func relaunch_slot(d:Dictionary,n:int=MAX_SEQUENCE_SLOTS)->int:
	if d.get("mode")=="sequence":
		for i in range(mini(n,d.steps.size()-1),0,-1):
			if d.steps[i].op=="relaunch": return i
	return -1
static func relaunches(p:Dictionary)->bool:
	for i in range(children(p).size()):
		if relaunch_slot(policy(p,i))>=0: return true
	return false
static func receipt(w,m:Dictionary,b:int,slot_now:int)->Dictionary:
	var key:=index(m.attack.program,b,slot_now)
	for row in m.attack.get("branch_rows",[]):
		if int(row.index)!=key or row.effect=="miss": continue
		for e in w.events:
			if e.kind=="battle_action" and e.data.get("serial")==row.serial and e.data.get("rt",{}).get("attack")==m.attack.id and e.data.get("rt",{}).get("branch_partial",false):
				return e.data
	return {}
# A relaunch has no second SP debit. Its origin is the measured center
# of the final attached contact, and its heading is the original paid
# branch direction rotated by the explicit continuation turn.
static func resume_seed(p:Dictionary,bi:int,prior:Dictionary)->Dictionary:
	if p.get("carrier")=="compound":
		var native:=native_receipt(prior)
		if native.is_empty() or prior.rt.get("carrier",prior.rt.get("air_contact",{})).get("branch")!=bi: return {}
		return resume_seed(native.program,0,native)
	var d:=policy(p,bi)
	if prior.is_empty(): return {}
	var rt:Dictionary=prior.get("rt",{})
	var c:Dictionary=rt.get("carrier",rt.get("air_contact",{}))
	var slot_now:=contact_slot(c)+1
	if not c.has("attachment") or c.get("branch")!=bi or operation(d,slot_now)!="relaunch": return {}
	var step:Dictionary=d.steps[slot_now]
	var spatial:bool=c.from.size()==3
	var h:Variant
	# Preserve the historical ballistic direction for existing old
	# two-key relaunch steps; new continuation streams start from the
	# actual previous segment's final heading.
	if not spatial and not step.has("vm") and not step.get("return",false):
		h=Motor.unpack(c.get("resume",{}).get("heading",c.heading))
	elif c.has("resume"):
		h=resume_state(c.resume,c.get("initial_shape",c.shape),int(c.age)).heading
	elif spatial:
		h=Motor.unpack3(c.base_heading).rotated(Vector3.BACK,deg_to_rad(initial_angle(p,bi)))
		if c.has("vm"): h=VM.sample3(c.vm,c.initial_shape,Motor.unpack3(c.origin),h,int(c.age),c.get("trace",{})).heading
	else:
		h=Motor.unpack(c.heading)
		if c.has("vm"):
			var o:=Motor.unpack3(c.origin)
			h=VM.sample(c.vm,c.initial_shape,Vector2(o.x,o.y),h,int(c.age),c.get("trace",{})).heading
	h=h.rotated(Vector3.BACK,deg_to_rad(float(step.turn))) if spatial else h.rotated(deg_to_rad(float(step.turn)))
	var out:Dictionary={"serial":prior.serial,"age":age(c),"origin":c.attachment.center.duplicate(),"heading":Motor.pack3(h) if spatial else Motor.pack(h)}
	var source:Dictionary=c.get("resume",{})
	if source.has("materials"):
		out.materials=source.materials.duplicate(true)
		out.material_age=int(source.get("material_age",source.age))
	if step.has("vm"):
		var properties:=Chemistry.motion_properties(p,source,age(c)-int(out.get("material_age",0))) if p.has("reaction_interval") else Chemistry.properties(p,source)
		out.vm=VM.lower_material(step.vm,properties).duplicate(true) if VM.has_material(step.vm) else step.vm.duplicate(true)
		if VM.inherits(out.vm): out.registers=contact_registers(p,c)
	if step.get("return",false): out.return=true
	return out
static func contact_registers(p:Dictionary,c:Dictionary)->Dictionary:
	if c.has("resume"): return resume_state(c.resume,p.carrier,int(c.age)).registers
	var o:=Motor.unpack3(c.origin)
	var code:Array=c.get("vm",[])
	var tr:Dictionary=c.get("trace",{})
	var initial:String=c.get("initial_shape",c.shape)
	if c.from.size()==3:
		var h:=Motor.unpack3(c.base_heading).rotated(Vector3.BACK,deg_to_rad(initial_angle(p,int(c.get("branch",0)))))
		return VM.sample3(code,initial,o,h,int(c.age),tr).registers
	return VM.sample(code,initial,Vector2(o.x,o.y),Motor.unpack(c.heading),int(c.age),tr).registers
static func resume_for(w,m:Dictionary,bi:int)->Dictionary:
	var p:Dictionary=m.attack.program; var n:=relaunch_slot(policy(p,bi),seen_targets(p,m.attack.get("branch_rows",[]),bi).size())
	if n<1:
		var seed:Dictionary=m.attack.get("fusion_seeds",{}).get(str(bi),{}).duplicate(true)
		var cached:Dictionary=m.attack.get("fusion_traces",{}).get(str(bi),{})
		if not seed.is_empty() and cached.get("serial")==seed.serial: seed.trace=cached.trace.duplicate(true)
		return seed
	var out:=resume_seed(p,bi,receipt(w,m,bi,n-1))
	var cached:Dictionary=m.attack.get("resume_traces",{}).get(str(bi),{})
	if not out.is_empty() and cached.get("serial")==out.serial: out.trace=cached.trace.duplicate(true)
	return out
static func resume_needs_trace(v:Dictionary)->bool:
	return v.get("return",false) or VM.reactive(v.get("vm",[]))
static func resume_update(w,a:Dictionary,b:Dictionary,m:Dictionary,bi:int,age_now:int,spatial:bool)->Dictionary:
	var seed:=resume_for(w,m,bi)
	if seed.is_empty() or not resume_needs_trace(seed) or age_now<=int(seed.age): return seed
	if seed.get("fusion",false):
		if not m.attack.has("fusion_traces"): m.attack.fusion_traces={}
		var key:=str(bi)
		var cached:Dictionary=m.attack.fusion_traces.get(key,{})
		if cached.get("serial")!=seed.serial:
			cached={"serial":seed.serial,"trace":{"uid":b.uid,"targets":[]}}; m.attack.fusion_traces[key]=cached
		var tr:Dictionary=cached.trace
		var target:Dictionary=w.animals.get(tr.uid,{})
		if target.is_empty() or not target.alive or target.hp<=0 or w.duel_of(target.uid)!=w.duel_of(a.uid): return seed
		if tr.targets.size()==age_now-int(seed.age)-1:
			tr.targets.append(Motor.pack3(Motor.point3(w,target)) if spatial else Motor.pack(Motor.point(target)))
			VM.record_sensors(w,a,target,seed.get("vm",[]),tr)
		seed.trace=tr.duplicate(true)
		return seed
	var p:Dictionary=m.attack.program; var slot_now:=seen_targets(p,m.attack.branch_rows,bi).size()
	var n:=relaunch_slot(policy(p,bi),slot_now); var prior:=receipt(w,m,bi,n-1)
	if not m.attack.has("resume_traces"): m.attack.resume_traces={}
	var key:=str(bi); var cached:Dictionary=m.attack.resume_traces.get(key,{})
	if cached.get("serial")!=seed.serial:
		var uid:String=prior.target if seed.get("return",false) else ""
		if uid=="":
			var s:Dictionary=w.duels[w.duel_of(a.uid)]
			var best:=INF
			var seen:=seen_targets(p,m.attack.branch_rows,bi)
			var origin:Variant=Motor.unpack3(seed.origin) if spatial else Motor.unpack(seed.origin)
			var h:Variant=Motor.unpack3(seed.heading) if spatial else Motor.unpack(seed.heading)
			for other in s.ids:
				if other in seen or not w.Realtime.Group.opposing(s,a.uid,other) or not w.animals[other].alive or w.animals[other].hp<=0: continue
				var v:Dictionary=w.animals[other]
				var offset:Variant=(Motor.point3(w,v) if spatial else Motor.point(v))-origin
				var score:float=(1.0-h.dot(offset.normalized()))*1000.0+offset.length()
				if score<best: best=score; uid=other
		if uid=="": return seed
		cached={"serial":seed.serial,"trace":{"uid":uid,"targets":[]}}
		m.attack.resume_traces[key]=cached
	var trace:Dictionary=cached.trace
	var v:Dictionary=w.animals.get(trace.uid,{})
	if v.is_empty() or not v.alive or v.hp<=0 or w.duel_of(v.uid)!=w.duel_of(a.uid): return seed
	if trace.targets.size()==age_now-int(seed.age)-1:
		trace.targets.append(Motor.pack3(Motor.point3(w,v)) if spatial else Motor.pack(Motor.point(v)))
		VM.record_sensors(w,a,v,seed.get("vm",[]),trace)
	seed.trace=trace.duplicate(true)
	return seed
static func fusion_seed_valid(v:Variant,age_now:int,base_only:bool=false)->bool:
	if not v is Dictionary or v.size()!=8+(1 if v.has("trace") else 0)+(1 if v.has("materials") else 0)+(1 if v.has("registers") else 0) or v.get("fusion")!=true or not integer(v.get("serial")) or v.serial<=0 or not integer(v.get("age")) or v.age<=0 or v.age>age_now or not v.get("origin") is Array or v.get("form") not in VM.SHAPES or not v.get("vm") is Array: return false
	if v.has("registers")!=VM.inherits(v.vm) or (v.has("registers") and not VM.registers_valid(v.registers)): return false
	if not v.vm.is_empty() and (not VM.canonical(v.vm) or VM.Flow.operations(v.vm).any(func(x):return x.op in ["reflect","after_bounce"])): return false
	var spatial:bool=v.origin.size()==3
	if not (Motor.valid_triple(v.origin,Coordinates.MAX_COORD) and Motor.valid_triple(v.get("heading"),1) and Motor.valid_triple(v.get("velocity"),3.2) if spatial else Motor.valid_pair(v.origin,Coordinates.MAX_COORD) and Motor.valid_pair(v.get("heading"),1) and Motor.valid_pair(v.get("velocity"),3.2)): return false
	var h:Variant=Motor.unpack3(v.heading) if spatial else Motor.unpack(v.heading)
	var velocity:Variant=Motor.unpack3(v.velocity) if spatial else Motor.unpack(v.velocity)
	if absf(h.length()-1.0)>0.001 or velocity.length()>float(VM.SPEEDS[v.form])*Motor.DT+0.001 or (velocity.length()>=0.000001 and h.distance_to(velocity.normalized())>=0.002): return false
	if v.has("materials") and not preload("res://runtime/ecology/ecology_skill_chemistry.gd").valid(v.materials): return false
	if base_only: return not v.has("trace")
	if v.has("trace")!=(VM.reactive(v.vm) and age_now>v.age): return false
	if v.has("trace"):
		var tr:Variant=v.trace
		if not tr is Dictionary or tr.size()!=2+(1 if tr.has("sensors") else 0) or not tr.get("uid") is String or tr.uid.is_empty() or not tr.get("targets") is Array or tr.targets.size()!=age_now-int(v.age): return false
		if not VM.sensors_valid(v.get("vm",[]),tr,age_now-int(v.age)) or not tr.targets.all(func(x):return Motor.valid_triple(x,Coordinates.MAX_COORD) if spatial else Motor.valid_pair(x,Coordinates.MAX_COORD)): return false
	return true
static func resume_shape(v:Variant,age_now:int)->bool:
	if v is Dictionary and v.get("fusion",false): return fusion_seed_valid(v,age_now) and int(v.age)<age_now
	if not v is Dictionary or not v.keys().all(func(k):return k in ["serial","age","origin","heading","vm","return","trace","registers","materials","material_age"]) or not integer(v.get("serial")) or v.serial<=0 or not integer(v.get("age")) or v.age<=0 or v.age>=age_now or not v.get("origin") is Array or not v.get("heading") is Array: return false
	if v.has("materials")!=v.has("material_age") or (v.has("materials") and (not Chemistry.valid(v.materials) or not integer(v.material_age) or v.material_age<1 or v.material_age>v.age)): return false
	if not v.get("vm",[]) is Array or v.has("registers")!=VM.inherits(v.get("vm",[])) or (v.has("registers") and not VM.registers_valid(v.registers)): return false
	var spatial:bool=v.origin.size()==3
	if not (Motor.valid_triple(v.origin,Coordinates.MAX_COORD) and Motor.valid_triple(v.heading,1) if spatial else Motor.valid_pair(v.origin,Coordinates.MAX_COORD) and Motor.valid_pair(v.heading,1)): return false
	var h:Variant=Motor.unpack3(v.heading) if spatial else Motor.unpack(v.heading)
	if absf(h.length()-1.0)>0.001 or (v.has("return") and (not v.return is bool or not v.return)) or (v.has("vm") and (not VM.canonical(v.vm) or VM.Flow.operations(v.vm).any(func(x):return x.op in ["reflect","after_bounce"]))): return false
	if v.has("trace")!=resume_needs_trace(v): return false
	if v.has("trace"):
		var tr:Variant=v.trace
		if not tr is Dictionary or tr.size()!=2+(1 if tr.has("sensors") else 0) or not tr.get("uid") is String or tr.uid.is_empty() or not tr.get("targets") is Array or tr.targets.size()!=age_now-int(v.age): return false
		if not VM.sensors_valid(v.get("vm",[]),tr,age_now-int(v.age)) or not tr.targets.all(func(x):return Motor.valid_triple(x,Coordinates.MAX_COORD) if spatial else Motor.valid_pair(x,Coordinates.MAX_COORD)): return false
	return true
static func resume_link(p:Dictionary,bi:int,v:Dictionary,prior:Dictionary,session:String,attack:int,slot_now:int)->bool:
	if prior.is_empty() or prior.get("session")!=session or prior.get("rt",{}).get("attack")!=attack: return false
	var previous:Dictionary=prior.rt.get("carrier",prior.rt.get("air_contact",{}))
	if p.get("carrier")=="compound":
		if previous.get("branch")!=bi: return false
		var native:=native_receipt(prior)
		return not native.is_empty() and resume_link(native.program,0,v,native,session,attack,slot_now)
	if contact_slot(previous)!=relaunch_slot(policy(p,bi),slot_now)-1: return false
	var expected:=resume_seed(p,bi,prior)
	if expected.is_empty(): return false
	var seed:=v.duplicate(true); seed.erase("trace")
	if seed.keys().size()!=expected.keys().size() or expected.serial!=seed.get("serial") or expected.age!=seed.get("age") or expected.get("return",false)!=seed.get("return",false) or not VM.same_code(expected.get("vm",[]),seed.get("vm",[])): return false
	if seed.has("registers")!=expected.has("registers") or not VM.registers_equal(expected.get("registers",{}),seed.get("registers",{})): return false
	if seed.has("materials")!=expected.has("materials") or seed.get("material_age",0)!=expected.get("material_age",0) or JSON.stringify(seed.get("materials",{}),"",true)!=JSON.stringify(expected.get("materials",{}),"",true): return false
	if v.get("return",false) and v.get("trace",{}).get("uid")!=prior.target: return false
	if expected.origin.size()==3:
		return Motor.unpack3(expected.origin).distance_to(Motor.unpack3(v.origin))<0.002 and Motor.unpack3(expected.heading).distance_to(Motor.unpack3(v.heading))<0.002
	return Motor.unpack(expected.origin).distance_to(Motor.unpack(v.origin))<0.002 and Motor.unpack(expected.heading).distance_to(Motor.unpack(v.heading))<0.002
static func resume_state(v:Dictionary,initial:String,age_now:int)->Dictionary:
	var spatial:bool=v.origin.size()==3
	var elapsed:=maxi(0,age_now-int(v.age))
	if v.get("fusion",false):
		var o:Variant=Motor.unpack3(v.origin) if spatial else Motor.unpack(v.origin)
		var h:Variant=Motor.unpack3(v.heading) if spatial else Motor.unpack(v.heading)
		var velocity:Variant=Motor.unpack3(v.velocity) if spatial else Motor.unpack(v.velocity)
		return VM.sample_spatial(v.vm,v.form,o,h,elapsed,v.get("trace",{}),velocity.length()/(float(VM.SPEEDS[v.form])*Motor.DT),velocity.length()<0.000001,Callable(),"",v.get("registers",{}))
	var trace:Dictionary=v.get("trace",{})
	var code:Array=v.get("vm",[])
	return VM.sample_spatial(code,initial,Motor.unpack3(v.origin) if spatial else Motor.unpack(v.origin),Motor.unpack3(v.heading) if spatial else Motor.unpack(v.heading),elapsed,trace,1.0,false,Callable(),"",v.get("registers",{}))
static func resume_point(v:Dictionary,speed:float,age_now:int)->Vector2:
	# Legacy ballistic calls retain exactly the same arithmetic.
	return Motor.unpack(v.origin)+Motor.unpack(v.heading)*speed*Motor.DT*maxi(0,age_now-int(v.age))
static func resume_ready(v:Dictionary,initial:String,age_now:int,extent:Variant,current:Variant)->bool:
	if not v.get("return",false): return true
	if not resume_shape(v,age_now) or age_now<=int(v.age)+1: return false
	var prior:=resume_state(v,initial,age_now-1)
	var prior_target:Variant=VM.target_at(v.trace,age_now-int(v.age)-2)
	var p:Variant=prior.point
	# Require actual exit before re-entry: both previous sampled host and
	# current host must be outside the preceding point's collision volume.
	for center in [prior_target,current]:
		var delta:Variant=(p-center).abs(); var outside:=false
		for j in range(3 if p is Vector3 else 2):
			if delta[j]>extent[j]+0.001: outside=true
		if not outside: return false
	return true
static func return_step(d:Dictionary,n:int)->bool:
	return operation(d,n)=="relaunch" and d.steps[n].get("return",false)
static func group_required(p:Dictionary)->bool:
	for i in range(children(p).size()):
		var d:=policy(p,i)
		if d.get("mode")=="sequence" and d.steps.any(func(x):return x.op=="pierce" or (x.op=="relaunch" and not x.get("return",false))): return true
	return false
static func resume_lock_valid(p:Dictionary,bi:int,v:Dictionary,prior:Dictionary,rows:Array,participants:Array,owner:String,edges:Array=[])->bool:
	if not v.has("trace"): return true
	var uid:String=v.trace.uid
	if uid==owner or uid not in participants: return false
	if not edges.is_empty() and not edges.any(func(e):return owner in [e.source,e.target] and uid in [e.source,e.target]): return false
	if v.get("return",false): return uid==prior.target
	var previous:Dictionary=prior.rt.get("carrier",prior.rt.get("air_contact",{}))
	var old:=rows.filter(func(row):return branch(p,int(row.index))==bi and slot(p,int(row.index))<=contact_slot(previous))
	return uid not in old.map(func(row):return row.target)
static func valid_resume_cache(attack:Dictionary,s:Dictionary,owner:String,contacts:Dictionary)->bool:
	var p:Dictionary=attack.program; var rows:Array=attack.branch_rows
	var cache:Variant=attack.get("resume_traces",{})
	if not cache is Dictionary or cache.size()>children(p).size(): return false
	var elapsed:=int(s.rt.ticks)-int(attack.start)-int(p.get("delay",0))
	for key in cache:
		if not valid_branch_key(key,children(p).size()): return false
		var bi:=int(key); var entry:Variant=cache[key]
		if not entry is Dictionary or entry.size()!=2 or not integer(entry.get("serial")) or not entry.get("trace") is Dictionary: return false
		var prior:Dictionary=contacts.get(int(entry.serial),{})
		if prior.is_empty() or prior.get("session")!=s.id or prior.get("rt",{}).get("attack")!=attack.id or not rows.any(func(row):return row.serial==entry.serial and branch(p,int(row.index))==bi): return false
		var seed:=resume_seed(p,bi,prior)
		if seed.is_empty() or not resume_needs_trace(seed) or not entry.trace.get("targets") is Array: return false
		seed.trace=entry.trace
		var age_now:int=int(seed.age)+entry.trace.targets.size()
		var lane_elapsed:=elapsed-int(attack.get("compound_activations",{}).get(key,{}).get("start",0)) if p.get("carrier")=="compound" else elapsed
		if age_now>lane_elapsed or not resume_shape(seed,age_now) or not resume_lock_valid(p,bi,seed,prior,rows,s.ids,owner,s.get("conflict_edges",[])): return false
		# Every retained effect from this stage is an immutable prefix.
		for row in rows:
			if branch(p,int(row.index))!=bi: continue
			var old:Dictionary=contacts.get(int(row.serial),{}).get("rt",{})
			var c:Dictionary=old.get("carrier",old.get("air_contact",{}))
			c=c.get("native",c)
			var v:Dictionary=c.get("resume",{})
			if v.get("serial")!=seed.serial or not v.has("trace"): continue
			var tr:Dictionary=v.trace
			if not VM.sensor_prefix(tr,seed.trace) or tr.uid!=seed.trace.uid or tr.targets.size()>seed.trace.targets.size() or JSON.stringify(tr.targets,"",true)!=JSON.stringify(seed.trace.targets.slice(0,tr.targets.size()),"",true): return false
	for bi in range(children(p).size()):
		if int(attack.get("spent_children",0))&(1<<bi): continue
		var n:=relaunch_slot(policy(p,bi),seen_targets(p,rows,bi).size())
		if n<1: continue
		var prior:Dictionary={}
		for row in rows:
			if row.index==index(p,bi,n-1): prior=contacts.get(int(row.serial),{}); break
		var seed:=resume_seed(p,bi,prior)
		if seed.is_empty(): return false
		var lane_elapsed:=elapsed-int(attack.get("compound_activations",{}).get(str(bi),{}).get("start",0)) if p.get("carrier")=="compound" else elapsed
		if not resume_needs_trace(seed) or lane_elapsed<=int(seed.age): continue
		var entry:Dictionary=cache.get(str(bi),{})
		if entry.get("serial")!=seed.serial or entry.trace.targets.size()!=lane_elapsed-int(seed.age): return false
	return true
static func resume_codes(p:Dictionary)->Array:
	var out:Array=[]
	for i in range(children(p).size()):
		var d:=policy(p,i)
		if d.get("mode")=="sequence":
			for step in d.steps:
				if step.has("vm"): out.append(step.vm)
	return out
static func valid_contact(p:Dictionary,c:Dictionary)->bool:
	var b:Variant=c.get("branch",0); var n:Variant=c.get("life_slot",0)
	if not integer(b) or b<0 or b>=children(p).size() or not integer(n) or n<0 or n>=count(p,int(b)): return false
	if p.get("carrier")=="compound":
		if c.has("life_slot")!=active(p) or not c.get("native") is Dictionary or c.has("long_field"): return false
		var leaf:=preload("res://runtime/ecology/ecology_skill_capabilities.gd").compound_leaf(p,int(b))
		return contact_slot(c.native)==int(n) and c.has("pulse_rank")==(fanout(p,int(b))>1) and c.get("pulse_rank",0)==c.native.get("pulse_rank",0) and valid_contact(leaf,c.native)
	if c.has("life_slot")!=active(p) or merge_age(p)>0 and (int(b)!=0 or c.get("share")!=100): return false
	var width:=fanout(p,int(b))
	if c.has("pulse_rank")!=(width>1) or not integer(c.get("pulse_rank",0)) or c.get("pulse_rank",0)<0 or c.get("pulse_rank",0)>=width: return false
	if c.has("long_field")!=detachable(p) or (c.has("long_field") and c.long_field!=true): return false
	if c.get("age",0)>branch_limit(p,int(b)): return false
	if p.has("topology"):
		if not Topology.valid_mask(p,int(b),int(c.get("age",0)),c.get("topology_mask")) or not p.topology[Topology.index_at(p,int(c.age))].contact or c.get("share")!=proof_weight(p,int(b),c): return false
	elif c.has("topology_mask") or not armed(p,int(b),int(c.get("age",0))): return false
	var d:=policy(p,int(b)); var release_slot:=relaunch_slot(d,int(n))
	var fused:bool=c.get("resume",{}).get("fusion",false)
	if fused and (not p.get("couple",false) or release_slot>=0 and int(n)>=release_slot): return false
	if not fused and c.has("resume")!=(release_slot>=0 and int(n)>=release_slot): return false
	if c.has("resume") and not resume_shape(c.resume,int(c.get("age",0))): return false
	if c.has("resume") and c.resume.has("trace") and c.resume.origin.size()!=c.get("from",[]).size(): return false
	if d.get("mode")=="pulse": return not c.has("attachment") and due(d,int(c.get("age",0)))==n
	if operation(d,int(n))=="attach" and n>0:
		var a:Variant=c.get("attachment")
		return a is Dictionary and a.size()==5 and integer(a.get("serial")) and a.serial>0 and a.get("uid") is String and not a.uid.is_empty() and integer(a.get("age")) and a.age==int(c.get("age",0))+attach_delay(d,int(n)) and a.age<=60 and (Motor.valid_triple(a.get("at"),Coordinates.MAX_COORD) and Motor.valid_triple(a.get("center"),Coordinates.MAX_COORD) if c.get("from",[]).size()==3 else Motor.valid_pair(a.get("at"),Coordinates.MAX_COORD) and Motor.valid_pair(a.get("center"),Coordinates.MAX_COORD))
	return not c.has("attachment")
static func age(c:Dictionary)->int:
	return int(c.get("attachment",{}).get("age",c.get("age",0)))
static func anchor(w,m:Dictionary,b:int)->Dictionary:
	var p:Dictionary=m.attack.program
	var d:=policy(p,b); var n:=seen_targets(p,m.attack.get("branch_rows",[]),b).size()
	if n>=count(p,b) or operation(d,n)!="attach" or n==0: return {}
	var base:=attach_base(d,n)
	return receipt(w,m,b,base) if base>=0 else {}
static func attached_center(source:Dictionary,target:Vector2)->Vector2:
	return target+Motor.unpack(source.rt.carrier.to)-Motor.unpack(source.rt.target)
static func attached_center3(source:Dictionary,target:Vector3)->Vector3:
	var old:=Vector3(float(source.rt.target[0]),float(source.rt.target[1]),float(source.rt.target_z))
	return target+Motor.unpack3(source.rt.air_contact.to)-old
static func linked(c:Dictionary,d:Dictionary,prior:Dictionary)->bool:
	if d.program.get("carrier")=="compound":
		var bi:=int(c.branch)
		var first:=native_receipt(prior)
		var current:=native_receipt(d)
		if first.is_empty() or current.is_empty() or prior.rt.get("carrier",prior.rt.get("air_contact",{})).get("branch")!=bi: return false
		return linked(c.native,current,first)
	var a:Dictionary=c.attachment
	if prior.is_empty() or prior.get("serial")!=a.serial or prior.get("target")!=a.uid or prior.get("target")!=d.get("target") or prior.get("session")!=d.get("session") or prior.get("rt",{}).get("attack")!=d.rt.attack or prior.get("effect")=="miss": return false
	var pc:Dictionary=prior.rt.get("carrier",prior.rt.get("air_contact",{}))
	var at:Array=prior.rt.target.duplicate()
	if prior.rt.has("target_z"): at.append(prior.rt.target_z)
	if at!=a.at or int(d.rt.tick)-int(prior.rt.tick)!=int(a.age)-int(c.age): return false
	var bi:=int(c.get("branch",0)); var policy_row:=policy(d.program,bi)
	if int(pc.get("branch",-1))!=bi or contact_slot(pc)!=attach_base(policy_row,contact_slot(c)): return false
	var base:=c.duplicate(true); base.erase("attachment"); base.life_slot=pc.get("life_slot",0)
	return JSON.stringify(base,"",true)==JSON.stringify(pc,"",true)
static func native_receipt(d:Dictionary)->Dictionary:
	if d.is_empty(): return {}
	var r:Dictionary=d.get("rt",{})
	var field:="air_contact" if r.has("air_contact") else "carrier"
	var c:Dictionary=r.get(field,{})
	if not c.has("native"): return {}
	var out:=d.duplicate(false); out.rt=r.duplicate(false)
	out.rt[field]=c.native
	out.program=preload("res://runtime/ecology/ecology_skill_capabilities.gd").activated_leaf(d.program,int(c.branch),c.get("activation",{}))
	return out
## Remaining branch energy is the same floor-difference partition used
## by payloads. Missed scheduled pulses expire rather than minting energy.
static func spent_slots(p:Dictionary,bi:int,age_now:int,rows:Array)->int:
	var d:=policy(p,bi)
	if d.is_empty(): return 0
	if d.mode=="pulse":
		var expired:=clampi(ceili(float(age_now-int(d.start))/int(d.interval)),0,int(d.count))
		var width:=fanout(p,bi); var used:=0
		if width>1 and due(d,age_now)>=0: used=pulse_targets(p,rows,bi,due(d,age_now)).size()
		return expired*width+used
	return seen_targets(p,rows,bi).size()
static func remaining(p:Dictionary,bi:int,spent:int,age_now:int=0)->int:
	var share_now:=weight(p,bi,age_now)
	return share_now-partition_prefix(p,bi,share_now,spent)
static func seen_targets(p:Dictionary,rows:Array,b:int)->Array:
	var out:Array=[]
	for r in rows:
		if branch(p,int(r.index))==b: out.append(r.target)
	return out
