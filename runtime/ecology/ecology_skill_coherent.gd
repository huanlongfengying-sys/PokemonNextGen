extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Dynamic carrier partition. Every live component retains its original
## paid source and native sweep. Coherent trajectories share one GAS
## ability instance; divergence creates independent instances, without
## multiplying or reallocating any source energy.
const M=preload("res://runtime/ecology/ecology_motor.gd")
const D=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const VM=D.VM
const EPS:=0.002
const Collision=preload("res://runtime/ecology/ecology_skill_collision_fusion.gd")
const Cap=preload("res://runtime/ecology/ecology_skill_capabilities.gd")
static func source_recipe(p:Dictionary,bi:int,activation:Dictionary={})->Dictionary:
	return Cap.activated_leaf(p,bi,activation) if p.carrier=="compound" else p
static func source_angle(p:Dictionary,bi:int)->float:
	return float(p.split[bi].angle) if p.carrier=="compound" else D.initial_angle(p,bi)
static func cast_key(s:Dictionary,attack:Dictionary)->String:
	return s.id+":"+str(int(attack.id))
static func component_key(s:Dictionary,attack:Dictionary,bi:int)->String:
	return cast_key(s,attack)+"/"+str(bi)
static func region(s:Dictionary)->String:
	return "cave:"+str(s.cave) if s.has("cave") else "water" if s.get("water_combat",false) else "air" if s.get("airborne_combat",false) else "ground"
static func queue(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,spatial:bool)->void:
	w.coherent_queue.append({"s":s,"a":a,"b":b,"m":m,"spatial":spatial,"id":int(m.attack.id)})
static func live(w,row:Dictionary)->bool:
	return w.duels.has(row.s.id) and row.s.rt.ending=="" and row.m.phase=="dash" and not row.m.attack.is_empty() and row.m.attack.id==row.id and row.a.hp>0 and row.b.hp>0 and row.m.stun==0
static func live_component(w,row:Dictionary)->bool:
	return live(w,row) and not (int(row.m.attack.get("spent_children",0))&(1<<int(row.bi)))
static func trace_for(attack:Dictionary,bi:int,spatial:bool)->Dictionary:
	if attack.program.carrier=="compound": return attack.get("compound_traces",{}).get(str(bi),{})
	return attack.get("air_traces" if spatial else "vm_traces",{}).get(str(bi),{})
static func sample(p:Dictionary,bi:int,origin:Vector3,heading:Variant,age:int,tr:Dictionary,activation:Dictionary={},actor:Dictionary={})->Dictionary:
	var h:Variant=heading.rotated(Vector3.BACK,deg_to_rad(source_angle(p,bi))) if heading is Vector3 else heading.rotated(deg_to_rad(source_angle(p,bi)))
	var leaf:=source_recipe(p,bi,activation); var index:=0 if p.carrier=="compound" else bi
	var v:Dictionary
	if leaf.carrier=="part_contact":
		v=preload("res://runtime/ecology/ecology_skill_body.gd").program_state(actor,leaf,origin if h is Vector3 else Vector2(origin.x,origin.y),h,age,tr)
		v.shape="line"
	else: v=VM.sample3(D.code(leaf,index),leaf.carrier,origin,h,age,tr) if h is Vector3 else VM.sample(D.code(leaf,index),leaf.carrier,Vector2(origin.x,origin.y),h,age,tr)
	if not h is Vector3:
		v.point=Vector3(v.point.x,v.point.y,origin.z)
		v.heading=Vector3(v.heading.x,v.heading.y,0)
	return v
static func segment(p:Dictionary,bi:int,o:Vector3,h:Variant,age:int,tr:Dictionary,activation:Dictionary={},actor:Dictionary={})->Dictionary:
	var previous:=sample(p,bi,o,h,maxi(0,age-1),tr,activation,actor); var current:=sample(p,bi,o,h,age,tr,activation,actor)
	return {"from":previous.point,"to":current.point,"shape":current.shape,"heading":current.heading,"anchored":current.anchored}
static func fused_segment(p:Dictionary,seed:Dictionary,age:int)->Dictionary:
	var prior:=D.resume_state(seed,p.carrier,maxi(0,age-1)); var current:=D.resume_state(seed,p.carrier,maxi(0,age))
	var f:Variant=prior.point; var t:Variant=current.point; var h:Variant=current.heading
	return {"from":f if f is Vector3 else Vector3(f.x,f.y,0),"to":t if t is Vector3 else Vector3(t.x,t.y,0),"shape":current.shape,"heading":h if h is Vector3 else Vector3(h.x,h.y,0),"anchored":current.anchored}
static func row_of(w,row:Dictionary,bi:int)->Dictionary:
	var m:Dictionary=row.m; var p:Dictionary=m.attack.program
	var activation:Dictionary=m.attack.get("compound_activations",{}).get(str(bi),{})
	var inactive:bool=p.carrier=="compound" and p.split[bi].has("after") and activation.is_empty()
	var leaf:=source_recipe(p,bi,activation)
	var age:=int(m.age)-int(p.get("delay",0))-int(activation.get("start",0))
	var tr:=trace_for(m.attack,bi,row.spatial)
	var h:Variant=M.unpack3(m.air_heading) if row.spatial else M.unpack(m.heading)
	var origin:=M.unpack3(m.attack.origin)
	if not activation.is_empty():
		origin=M.unpack3(activation.origin) if row.spatial else Vector3(float(activation.origin[0]),float(activation.origin[1]),0.0)
	var result:=row.duplicate()
	var spent:=D.spent_slots(p,bi,age,m.attack.get("branch_rows",[]))
	result.merge({"bi":bi,"key":component_key(row.s,m.attack,bi),"region":region(row.s),"age":age,"trace":tr,"segment":segment(p,bi,origin,h,maxi(0,age),tr,activation,row.a),"previous":segment(p,bi,origin,h,maxi(0,age-1),tr,activation,row.a),"spent":spent,"units":units(p,bi,int(m.attack.stamina_cost),spent)})
	result.activation=activation; result.inactive=inactive
	# Attachment and relaunch already have native continuation geometry.
	# Keep those components distinct until that geometry is provided by
	# their native adapter, never infer fusion from an obsolete origin.
	var resume:=D.resume_for(w,m,bi)
	var anchor_now:=D.anchor(w,m,bi)
	result.owner=row.a.uid; result.couple=p.get("couple",false) and leaf.carrier!="part_contact"; result.initial=leaf.carrier; result.fusion_code=D.children(p)[bi].get("after_fusion",[])
	result.compound=p.carrier=="compound"; result.recipe=leaf
	if VM.inherits(result.fusion_code):
		result.registers=D.resume_state(resume,leaf.carrier,age).registers if resume.get("fusion",false) else sample(p,bi,origin,h,age,tr,activation,row.a).registers
	result.separate=inactive or leaf.carrier=="part_contact" or age<=0 or not anchor_now.is_empty() or (not resume.is_empty() and not resume.get("fusion",false))
	if not result.separate and resume.get("fusion",false):
		result.resume=resume
		result.segment=fused_segment(p,resume,age)
		result.previous=fused_segment(p,resume,age-1)
	if result.separate and age>0 and not inactive and leaf.carrier!="part_contact":
		if row.spatial:
			var st:Dictionary=w.Realtime.AirSkill.visual_state(row.a,m,bi,w)
			result.segment.to=st.point; result.segment.shape=st.shape; result.segment.heading=st.heading
		else:
			var anchor:=D.anchor(w,m,bi); var restart:=D.resume_for(w,m,bi)
			if not anchor.is_empty() and w.animals.has(anchor.target):
				var pt:=D.attached_center(anchor,M.point(w.animals[anchor.target])); result.segment.to=Vector3(pt.x,pt.y,origin.z)
			elif not restart.is_empty():
				var st:=D.resume_state(restart,leaf.carrier,age)
				result.segment.to=Vector3(st.point.x,st.point.y,origin.z); result.segment.shape=st.shape; result.segment.heading=Vector3(st.heading.x,st.heading.y,0)
	result.reaction_enabled=m.attack.get("reaction_version",0)==1
	result.materialize=leaf.get("materialize",false)
	result.structural=leaf.get("structural",false)
	result.reaction_interval=int(leaf.get("reaction_interval",0))
	result.materials=Collision.Chemistry.remaining(result,leaf.mix,result.materialize)
	return result
static func units(p:Dictionary,bi:int,cost:int,spent:int=0)->int:
	return D.paid_remaining(p,bi,cost,spent)
static func compatible(a:Dictionary,b:Dictionary,previous:bool=false)->bool:
	if a.region!=b.region or a.separate or b.separate or a.units<=0 or b.units<=0 or (previous and (a.age<=1 or b.age<=1)): return false
	var x:Dictionary=a.previous if previous else a.segment
	var y:Dictionary=b.previous if previous else b.segment
	return x.shape==y.shape and x.anchored==y.anchored and x.from.distance_to(y.from)<EPS and x.to.distance_to(y.to)<EPS and x.heading.distance_to(y.heading)<EPS
static func partition(rows:Array,previous:bool=false)->Array:
	var groups:Array=[]
	for row in rows:
		var found:=false
		for group in groups:
			if group.all(func(other):return compatible(other,row,previous)):
				group.append(row); found=true; break
		if not found: groups.append([row])
	return groups
static func keys(group:Array)->Array:
	return group.map(func(row):return row.key)
static func proof(w,row:Dictionary)->Dictionary:
	var paid:Dictionary={}
	for e in w.events:
		if e.kind=="rt_move_released" and e.uid==row.a.uid and e.data.session==row.s.id and int(e.data.attack)==row.id: paid=e.data; break
	if paid.is_empty(): return {}
	var out:Dictionary={"key":row.key,"owner":row.a.uid,"branch":int(row.bi),"age":int(row.age),"tick":int(row.s.rt.ticks),"paid":paid.duplicate(true),"trace":row.trace.duplicate(true),"spent":int(row.spent)}
	if row.has("resume"): out.resume=row.resume.duplicate(true)
	if not row.get("activation",{}).is_empty(): out.activation=row.activation.duplicate(true)
	return out
static func journal(w,group:Array,kind:String)->void:
	var rows:Array=[]; var budget:=0
	for row in group:
		var p:=proof(w,row)
		if p.is_empty(): return
		rows.append(p); budget+=int(row.units)
	var data:Dictionary={"frame":w.WorldFields.frame(w),"sources":rows,"units":budget}
	w.event(kind,group[0].a.uid,data)
static func transitions(w,groups:Array,previous:Array)->void:
	for group in groups:
		if group.size()>1 and not previous.any(func(old):return keys(old)==keys(group)):
			journal(w,group,"skill_carrier_coalesced")
	for old in previous:
		if old.size()>1 and partition(old).size()>1:
			journal(w,old,"skill_carrier_separated")
static func collide_groups(w,groups:Array)->Array:
	var candidates:Array=[]
	for i in range(groups.size()):
		for j in range(i+1,groups.size()):
			var a:Array=groups[i]; var b:Array=groups[j]
			if not (a+b).all(func(row):return row.age>0 and row.age<D.branch_limit(row.m.attack.program,int(row.bi))): continue
			var answer:=Collision.solution(w,a,b)
			if answer.is_empty(): continue
			if not (a+b).all(func(row):return Collision.clear_path(w,row,answer)): continue
			candidates.append({"i":i,"j":j,"answer":answer})
	candidates.sort_custom(func(a,b):return a.answer.fraction<b.answer.fraction if a.answer.fraction!=b.answer.fraction else (a.i<b.i if a.i!=b.i else a.j<b.j))
	var used:Dictionary={}; var out:Array=[]
	for candidate in candidates:
		if used.has(candidate.i) or used.has(candidate.j): continue
		var a:Array=groups[candidate.i]; var b:Array=groups[candidate.j]
		var members:Array=a+b; var sources:Array=[]; var units_now:=0
		for member in members:
			var receipt:=proof(w,member)
			if receipt.is_empty(): break
			sources.append(receipt); units_now+=int(member.units)
		if sources.size()!=members.size(): continue
		var frame:int=w.WorldFields.frame(w)
		var event:Dictionary={"frame":frame,"sources":sources,"units":units_now,"cut":a.size(),"solution":candidate.answer}
		w.event("skill_carrier_collision_fused",members[0].owner,event)
		for member in members:
			var seed:=Collision.seed(member,candidate.answer,frame)
			if not member.m.attack.has("fusion_seeds"): member.m.attack.fusion_seeds={}
			member.m.attack.fusion_seeds[str(int(member.bi))]=seed
			if member.m.attack.has("fusion_traces"): member.m.attack.fusion_traces.erase(str(int(member.bi)))
			member.resume=seed
			member.segment=fused_segment(member.m.attack.program,seed,int(member.age))
		members.sort_custom(func(x,y):return x.key<y.key)
		out.append(members); used[candidate.i]=true; used[candidate.j]=true
	for i in range(groups.size()):
		if not used.has(i): out.append(groups[i])
	out.sort_custom(func(a,b):return a[0].key<b[0].key)
	return out
static func prepare(w,row:Dictionary)->void:
	var m:Dictionary=row.m; var age:=int(m.age)-int(m.attack.program.get("delay",0))
	if age<=0: return
	if m.attack.program.carrier!="compound":
		if row.spatial: w.Realtime.AirSkill.record_dynamic_targets(w,row.a,row.b,m,age)
		else: w.Realtime.Carrier.record_targets(w,row.a,m,row.b,age)
	for bi in range(D.children(m.attack.program).size()):
		if int(m.attack.get("spent_children",0))&(1<<bi): continue
		var p:Dictionary=m.attack.program
		if p.carrier=="compound" and p.split[bi].has("after"):
			if not m.attack.has("compound_activations"): m.attack.compound_activations={}
			if not m.attack.compound_activations.has(str(bi)):
				var activation:Dictionary=w.Realtime.Compound.activation_from(p,bi,D.receipt(w,m,int(p.split[bi].after.lane),0))
				if not activation.is_empty(): m.attack.compound_activations[str(bi)]=activation
		var local_age:=age-int(m.attack.get("compound_activations",{}).get(str(bi),{}).get("start",0))
		if m.attack.get("fusion_seeds",{}).has(str(bi)): D.resume_update(w,row.a,row.b,m,bi,local_age,row.spatial)
static func runner_key(group:Array)->String:
	return "coherent:"+str(group[0].key)
static func flush(w)->bool:
	var queued:Array=w.coherent_queue.duplicate(); w.coherent_queue.clear()
	if queued.is_empty(): return false
	var rows:Array=[]
	for row in queued:
		if not live(w,row): continue
		prepare(w,row)
		for bi in range(D.children(row.m.attack.program).size()):
			if int(row.m.attack.get("spent_children",0))&(1<<bi): continue
			rows.append(row_of(w,row,bi))
	rows.sort_custom(func(x,y):return x.key<y.key)
	var groups:=partition(rows); var previous:=partition(rows,true)
	transitions(w,groups,previous)
	groups=collide_groups(w,groups)
	var old:Dictionary=w.coherent_members.duplicate()
	var next:Dictionary={}; var used:Dictionary={}
	var changed:=false
	for group in groups:
		var k:=runner_key(group); var members:=keys(group)
		# Prefer the surviving physical runner, including a merge where
		# the former leader changes. One old runner can enter one group.
		if not w.field_runners.has(k):
			for prior in old:
				if prior in used or not w.field_runners.has(prior) or not members.any(func(member):return member in old[prior]): continue
				w.field_runners[k]=w.field_runners[prior]; w.field_runners.erase(prior); used[prior]=true; break
		used[k]=true
		var active:bool=w.Realtime.Program.Framework.step_field(w,k,func():
			var actions:Array[Callable]=[]
			for member in group:
				actions.append(func():
					if live_component(w,member):
						w.Realtime.EntityRuntime.step_native(w,member.s,member.a,member.b,member.m,member.spatial,false,int(member.bi)))
			if not w.Realtime.Program.Framework.execute_effects({"carrier":k,"sources":members},actions):
				push_error("GAS coherent carrier execution failed")
			return group.any(func(member):return live_component(w,member)))
		if active: next[k]=members
		changed=true
	# Transfer to detached/world ownership only after all components
	# have had their native collision opportunity on this tick.
	for row in queued:
		if not live(w,row): continue
		var cast:=cast_key(row.s,row.m.attack)
		if w.Realtime.Fields.detach(w,row.s,row.a,row.b,row.m):
			for k in next.keys():
				var members:Array=next[k]
				if members.all(func(x):return x.get_slice("/",0)==cast) and not w.field_runners.has(cast) and w.field_runners.has(k):
					w.field_runners[cast]=w.field_runners[k]; w.field_runners.erase(k); next.erase(k)
					break
	w.coherent_members=next
	return changed
static func current_groups(w)->Array:
	var rows:Array=[]
	for s in w.duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]
			if m.phase!="dash" or not m.attack.get("program",{}).get("coalesce",false) or int(m.age)<int(m.attack.program.get("delay",0)): continue
			var a:Dictionary=w.animals[uid]; var b:Dictionary=w.animals[w.Realtime.Group.opponent(s,uid)]
			var row:Dictionary={"s":s,"a":a,"b":b,"m":m,"spatial":s.get("airborne_combat",false),"id":int(m.attack.id)}
			for bi in range(D.children(m.attack.program).size()):
				if not int(m.attack.get("spent_children",0))&(1<<bi):
					var component:=row_of(w,row,bi)
					if not component.inactive and component.age>=0: rows.append(component)
	rows.sort_custom(func(x,y):return x.key<y.key)
	return partition(rows)
static func validate_source(w,x:Variant,paid:Dictionary,closed:Dictionary,events:Array,frame:int,contacts:Dictionary,seeds:Dictionary,blocked:Dictionary)->Dictionary:
	if not x is Dictionary or x.size()!=8+(1 if x.has("resume") else 0)+(1 if x.has("activation") else 0) or not VM.integer(x.get("spent")) or not x.get("key") is String or not x.get("owner") is String or not VM.integer(x.get("branch")) or not VM.integer(x.get("age")) or not VM.integer(x.get("tick")) or not x.get("paid") is Dictionary or not x.get("trace") is Dictionary: return {}
	var r:Dictionary=x.paid; var p:Dictionary=r.get("program",{})
	if not p.get("coalesce",false) or not w.Realtime.Program.valid_program(p) or not r.get("session") is String or not VM.integer(r.get("attack")) or not VM.integer(r.get("tick")) or not w.Realtime.Stamina.valid_cost(r,p.base) or r.get("move")!=p.base: return {}
	var key:String=r.session+":"+str(int(r.attack))
	var bi:int=int(x.branch); var age:int=int(x.age)
	if bi<0 or bi>=D.children(p).size() or age<1 or age>D.branch_limit(p,bi) or x.key!=key+"/"+str(bi) or closed.has(key) or blocked.has(x.key) or not VM.integer(r.get("coherent_frame")) or frame!=int(r.coherent_frame)+int(x.tick)-int(r.tick): return {}
	var activation:Dictionary=x.get("activation",{})
	if x.has("activation")!=(p.carrier=="compound" and p.split[bi].has("after")) or x.tick-r.tick!=age+int(p.get("delay",0))+int(activation.get("start",0)): return {}
	if x.has("activation"):
		var prior:Dictionary={}
		for row in contacts.get(key,[]):
			if row.get("receipt",{}).get("serial")==activation.get("serial"): prior=row.receipt; break
		if not w.Realtime.Compound.activation_link(p,bi,activation,prior): return {}
	if x.spent<0 or x.spent>=D.count(p,bi)*D.fanout(p,bi): return {}
	if paid.has(key):
		var rows:Array=contacts.get(key,[])
		if not D.active(p) and rows.any(func(row):return D.branch(p,int(row.index))==bi): return {}
		if x.spent!=D.spent_slots(p,bi,age,rows): return {}
	if paid.has(key):
		if paid[key].uid!=x.owner or JSON.stringify(paid[key].data,"",true)!=JSON.stringify(r,"",true): return {}
	elif events.size()<500: return {}
	if not M.valid_triple(r.get("coherent_origin"),Coordinates.MAX_COORD) or not r.get("coherent_heading") is Array or not r.get("coherent_region") is String: return {}
	var spatial:bool=r.coherent_heading.size()==3
	if not (M.valid_triple(r.coherent_heading,1) if spatial else M.valid_pair(r.coherent_heading,1)): return {}
	if spatial!=(r.coherent_region in ["air","water"]): return {}
	var o:=M.unpack3(r.coherent_origin)
	var h:Variant=M.unpack3(r.coherent_heading) if spatial else M.unpack(r.coherent_heading)
	if absf(h.length()-1.0)>0.001: return {}
	if not activation.is_empty():
		o=M.unpack3(activation.origin) if spatial else Vector3(float(activation.origin[0]),float(activation.origin[1]),0.0)
	var leaf:=source_recipe(p,bi,activation)
	if leaf.carrier=="part_contact": return {}
	var code:=D.code(leaf,0 if p.carrier=="compound" else bi); var tr:Dictionary=x.trace
	if VM.reactive(code):
		var heading:Variant=h.rotated(Vector3.BACK,deg_to_rad(D.initial_angle(p,bi))) if spatial else h.rotated(deg_to_rad(D.initial_angle(p,bi)))
		if spatial:
			if not w.Realtime.AirSkill.trace3_valid(code,p.carrier,o,heading,age,tr): return {}
		elif not w.Realtime.Carrier.valid_trace({"origin":r.coherent_origin,"program":{"carrier":p.carrier,"vm":code},"trace":tr},age,heading): return {}
	elif not tr.is_empty(): return {}
	var result:Dictionary={"key":x.key,"owner":x.owner,"region":r.coherent_region,"age":age,"segment":segment(p,bi,o,h,age,tr,activation),"previous":segment(p,bi,o,h,age-1,tr,activation),"units":units(p,bi,int(r.stamina_cost),int(x.spent)),"separate":false,"initial":leaf.carrier,"couple":p.get("couple",false),"spatial":spatial,"fusion_code":D.children(p)[bi].get("after_fusion",[]),"compound":p.carrier=="compound"}
	if x.has("resume"):
		if not p.get("couple",false) or not Collision.valid_seed(x.resume,age) or (not seeds.has(x.key) and (paid.has(key) or events.size()<500)) or (seeds.has(x.key) and not same_seed(seeds[x.key],base_seed(x.resume))): return {}
		result.resume=x.resume
		result.segment=fused_segment(p,x.resume,age); result.previous=fused_segment(p,x.resume,age-1)
	elif seeds.has(x.key): return {}
	if VM.inherits(result.fusion_code):
		result.registers=D.resume_state(x.resume,leaf.carrier,age).registers if x.has("resume") else sample(p,bi,o,h,age,tr,activation).registers
	result.reaction_enabled=r.get("reaction_version",0)==1
	result.materialize=leaf.get("materialize",false)
	result.structural=leaf.get("structural",false)
	result.reaction_interval=int(leaf.get("reaction_interval",0))
	result.materials=Collision.Chemistry.remaining(result,leaf.mix,result.materialize)
	return result
static func base_seed(v:Dictionary)->Dictionary:
	var out:=v.duplicate(true); out.erase("trace"); return out
static func same_seed(a:Dictionary,b:Dictionary)->bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(b)),"",true)
static func valid_history(w,events:Array,duels:Dictionary={},fields:Dictionary={})->bool:
	var paid:Dictionary={}; var closed:Dictionary={}; var contacts:Dictionary={}; var seeds:Dictionary={}; var blocked:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="rt_move_released" and d.get("program",{}).get("coalesce",false):
			paid[d.session+":"+str(int(d.attack))]=e
		elif e.kind in ["skill_material_contact","skill_guard_intercepted"]:
			var key:String=d.session+":"+str(int(d.attack))+"/"+str(int(d.branch))
			var v:Dictionary=d.get("sweep",{}).get("resume",{})
			if v.get("fusion",false) and (not seeds.has(key) or not same_seed(seeds[key],base_seed(v))): return false
			blocked[key]=true
		elif e.kind=="battle_action" and d.get("program",{}).get("coalesce",false):
			var key:String=d.session+":"+str(int(d.rt.attack))
			var c:Dictionary=d.rt.get("carrier",d.rt.get("air_contact",{}))
			if d.rt.get("reason","")=="contact" and not c.is_empty():
				var component:String=key+"/"+str(int(c.get("branch",0)))
				var v:Dictionary=c.get("native",c).get("resume",{})
				if v.get("fusion",false) and (not seeds.has(component) or not same_seed(seeds[component],base_seed(v)) or not D.fusion_seed_valid(v,int(c.get("native",c).age)) or v.has("trace") and v.trace.uid!=d.target): return false
				if seeds.has(component) and v.is_empty(): return false
			if d.get("rt",{}).get("branch_partial",false):
				if not contacts.has(key): contacts[key]=[]
				contacts[key].append({"index":D.contact_index(d.program,c),"target":d.target,"receipt":d})
			else: closed[key]=true
		elif e.kind in ["skill_carrier_coalesced","skill_carrier_separated","skill_carrier_collision_fused"]:
			var fused:bool=e.kind=="skill_carrier_collision_fused"
			if d.size()!=(5 if fused else 3) or not VM.integer(d.get("frame")) or d.frame<0 or not d.get("sources") is Array or d.sources.size()<2 or not VM.integer(d.get("units")): return false
			var rows:Array=[]; var n:=0; var seen:Dictionary={}
			for x in d.sources:
				var row:=validate_source(w,x,paid,closed,events,int(d.frame),contacts,seeds,blocked)
				if row.is_empty() or seen.has(row.key): return false
				seen[row.key]=true; rows.append(row); n+=int(row.units)
			if n!=d.units or d.sources[0].owner!=e.uid: return false
			if e.kind=="skill_carrier_coalesced" and partition(rows).size()!=1: return false
			if e.kind=="skill_carrier_separated" and (partition(rows,true).size()!=1 or partition(rows).size()==1): return false
			if fused:
				if not VM.integer(d.get("cut")) or d.cut<1 or d.cut>=rows.size() or not d.get("solution") is Dictionary: return false
				var a:Array=rows.slice(0,int(d.cut)); var b:Array=rows.slice(int(d.cut))
				if partition(a).size()!=1 or partition(b).size()!=1: return false
				var answer:=Collision.solution(w,a,b)
				if answer.is_empty() or not same_seed(answer,d.solution): return false
				for row in rows: seeds[row.key]=Collision.seed(row,answer,int(d.frame))
	for session in duels.values():
		if session.phase!="realtime": continue
		var pending:Array=[]
		for uid in session.ids:
			pending.append({"attack":session.rt.motors[uid].attack,"owner":uid})
		pending.append_array(session.rt.get("fields",{}).values())
		for entry in pending:
			var attack:Dictionary=entry.attack
			if attack.is_empty(): continue
			if not attack.has("program"):
				if attack.has("fusion_seeds") or attack.has("fusion_traces"): return false
				continue
			var key:=cast_key(session,attack)
			if attack.program.get("coalesce",false) and paid.has(key):
				var release:Dictionary=paid[key].data
				if attack.origin!=release.get("coherent_origin") or region(session)!=release.get("coherent_region") or attack.get("reaction_version",0)!=release.get("reaction_version",0): return false
			var actual:Variant=attack.get("fusion_seeds",{})
			if not actual is Dictionary: return false
			var traces:Variant=attack.get("fusion_traces",{})
			if not traces is Dictionary: return false
			var elapsed:int=int(session.rt.ticks)-int(attack.start)-int(attack.program.get("delay",0))
			for index in traces:
				if not actual.has(index) or not traces[index] is Dictionary or traces[index].get("serial")!=actual[index].serial or not traces[index].get("trace") is Dictionary: return false
				var v:Dictionary=actual[index].duplicate(true); v.trace=traces[index].trace
				if v.trace.uid==entry.owner or v.trace.uid not in session.ids or not D.fusion_seed_valid(v,int(v.age)+v.trace.get("targets",[]).size()): return false
				var continued:=D.relaunch_slot(D.policy(attack.program,int(index)),D.seen_targets(attack.program,attack.get("branch_rows",[]),int(index)).size())>=1
				var local_elapsed:=elapsed-int(attack.get("compound_activations",{}).get(index,{}).get("start",0))
				if int(v.age)+v.trace.targets.size()>local_elapsed or not continued and not int(attack.get("spent_children",0))&(1<<int(index)) and int(v.age)+v.trace.targets.size()!=local_elapsed: return false
				if session.get("hostile",false) and not session.conflict_edges.any(func(e):return entry.owner in [e.source,e.target] and v.trace.uid in [e.source,e.target]): return false
			for index in actual:
				var local_elapsed:=elapsed-int(attack.get("compound_activations",{}).get(index,{}).get("start",0))
				if not D.valid_branch_key(index,D.children(attack.program).size()) or not attack.program.get("couple",false) or not seeds.has(key+"/"+index) or not same_seed(seeds[key+"/"+index],actual[index]) or not D.fusion_seed_valid(actual[index],local_elapsed,true): return false
				if VM.reactive(actual[index].vm) and local_elapsed>int(actual[index].age) and not int(attack.get("spent_children",0))&(1<<int(index)) and not traces.has(index): return false
			for k in seeds:
				if k.get_slice("/",0)==key and not actual.has(k.get_slice("/",1)): return false
	# Promoted world fields have a separate owner and stationary recipe.
	# A fusion seed cannot silently become a different stationary source.
	for field in fields.values():
		if field.get("field",{}).get("paid",{}).get("fusion_seeds",{}).size()>0: return false
	return true
