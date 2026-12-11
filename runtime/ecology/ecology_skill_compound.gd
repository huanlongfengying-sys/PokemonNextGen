extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## One paid cast, independent native actuator lanes. Geometry is supplied
## by the existing BodySkill / Carrier / AirSkill and shared VM.
const Cap=preload("res://runtime/ecology/ecology_skill_capabilities.gd")
const D=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const M=preload("res://runtime/ecology/ecology_motor.gd")
const V=preload("res://runtime/ecology/ecology_skill_vm.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const A=preload("res://runtime/ecology/ecology_skill_air.gd")
const B=preload("res://runtime/ecology/ecology_skill_body.gd")

static func heading(h:Variant,angle:float)->Variant:
	return h.rotated(Vector3.BACK,deg_to_rad(angle)) if h is Vector3 else h.rotated(deg_to_rad(angle))
static func pack(v:Variant)->Array:
	return M.pack3(v) if v is Vector3 else M.pack(v)
static func unpack(v:Array)->Variant:
	return M.unpack3(v) if v.size()==3 else M.unpack(v)
static func state(a:Dictionary,leaf:Dictionary,o:Variant,h:Variant,age:int,tr:Dictionary)->Dictionary:
	if leaf.carrier=="part_contact": 
		var st:=B.program_state(a,leaf,o,h,age,tr); st.shape="part_contact"; return st
	return V.sample_spatial(D.code(leaf,0),leaf.carrier,o,h,age,tr)
static func native_proof(c:Dictionary)->Dictionary:
	return c.get("native",{})
static func activation_from(p:Dictionary,i:int,prior:Dictionary)->Dictionary:
	if prior.is_empty() or not p.split[i].has("after"): return {}
	var dep:Dictionary=p.split[i].after
	var r:Dictionary=prior.get("rt",{})
	var c:Dictionary=r.get("carrier",r.get("air_contact",{}))
	if r.get("reason")!="contact" or c.get("branch")!=dep.lane or D.contact_slot(c)!=0 or not c.get("native") is Dictionary or prior.get("effect")=="miss": return {}
	var n:Dictionary=c.native; var spatial:bool=r.has("source_z")
	var source:Array=r.source.duplicate()
	if spatial: source.append(r.source_z)
	var original:Variant=unpack(n.get("origin",source).slice(0,3 if spatial else 2))
	var body:Dictionary={"species_id":prior.body_species,"size_value":prior.body_size[0],"is_egg":false}
	if prior.has("body_form") and not preload("res://runtime/ecology/ecology_skill_morph.gd").neutral(prior.body_form[0]): body.body_shape=preload("res://runtime/ecology/ecology_skill_morph.gd").descriptor(prior.body_form[0])
	var leaf:=Cap.activated_leaf(p,int(dep.lane),c.get("activation",{}))
	var h:Variant=unpack(n.get("base_heading" if spatial else "heading"))
	var registers:Dictionary=state(body,leaf,original,h,int(n.age),n.get("trace",{})).registers if dep.inherit else {}
	return {"serial":int(prior.serial),"start":int(c.age)+int(dep.delay),"origin":n.to.duplicate() if dep.origin=="contact" else source,"registers":registers}
static func activation_valid(v:Variant,spatial:bool)->bool:
	return v is Dictionary and v.size()==4 and D.integer(v.get("serial")) and v.serial>0 and D.integer(v.get("start")) and v.start>=1 and v.start<=80 and (M.valid_triple(v.get("origin"),Coordinates.MAX_COORD) if spatial else M.valid_pair(v.get("origin"),Coordinates.MAX_COORD)) and V.registers_valid(v.get("registers"))
static func same_activation(a:Dictionary,b:Dictionary)->bool:
	return not a.is_empty() and not b.is_empty() and a.serial==b.serial and a.start==b.start and unpack(a.origin).distance_to(unpack(b.origin))<0.002 and V.registers_equal(a.registers,b.registers)
static func activation_link(p:Dictionary,i:int,v:Dictionary,prior:Dictionary)->bool:
	return activation_valid(v,v.get("origin",[]).size()==3) and same_activation(activation_from(p,i,prior),v)
static func valid_contact(a:Dictionary,b:Dictionary,p:Dictionary,c:Variant,source:Variant,target:Variant)->bool:
	if not c is Dictionary or c.size()!=6+(1 if c.has("activation") else 0)+(1 if c.has("life_slot") else 0)+(1 if c.has("pulse_rank") else 0) or not c.get("native") is Dictionary or not D.integer(c.get("branch")) or not D.integer(c.get("age")): return false
	var i:=int(c.branch)
	if i<0 or i>=p.split.size() or c.get("share")!=p.split[i].share or c.age<1 or c.age>D.branch_limit(p,i): return false
	var n:Dictionary=c.native; var spatial:=source is Vector3
	if c.has("activation")!=p.split[i].has("after") or (c.has("activation") and not activation_valid(c.activation,spatial)): return false
	var activation:Dictionary=c.get("activation",{})
	if not activation.is_empty():
		if p.split[i].after.origin=="caster" and unpack(activation.origin).distance_to(source)>0.002: return false
		source=unpack(activation.origin)
	if c.age!=D.age(n)+int(activation.get("start",0)) or c.get("shape")!=n.get("shape","part_contact") or not c.get("heading") is Array: return false
	if not D.valid_contact(p,c): return false
	if not (M.valid_triple(c.heading,1) if spatial else M.valid_pair(c.heading,1)): return false
	var base:Variant=unpack(c.heading)
	if absf(base.length()-1.0)>0.001: return false
	var h:Variant=heading(base,p.split[i].angle)
	var leaf:=Cap.activated_leaf(p,i,activation)
	if leaf.has("formation"):leaf.formation_share=p.split[i].share
	var nhead:Variant=n.get("base_heading" if spatial else "heading",[])
	if not nhead is Array or not (M.valid_triple(nhead,1) if spatial else M.valid_pair(nhead,1)) or unpack(nhead).distance_to(h)>0.002: return false
	if spatial: return A.valid(a,b,leaf.base,source,target,n,leaf)
	if leaf.carrier=="part_contact": return B.valid_contact(a,b,leaf.base,source,target,n,leaf)
	if not C.valid_contact(b,n,target) or not C.branch_matches(n,leaf): return false
	return source.distance_to(Vector2(n.origin[0],n.origin[1]))<0.002

static func sweep(w,s:Dictionary,a:Dictionary,opponent:Dictionary,m:Dictionary,spatial:bool,only_branch:int=-1)->Dictionary:
	var p:Dictionary=m.attack.program; var global_age:=int(m.age)
	var o3:=M.unpack3(m.attack.origin)
	var caster:Variant=o3 if spatial else Vector2(o3.x,o3.y)
	var base:Variant=M.unpack3(m.air_heading) if spatial else M.unpack(m.heading)
	var gone:=int(m.attack.get("spent_children",0))
	if not m.attack.has("compound_traces"): m.attack.compound_traces={}
	if not m.attack.has("compound_activations"): m.attack.compound_activations={}
	if D.active(p) and not m.attack.has("life_steps"): m.attack.life_steps={}
	var traces:Dictionary=m.attack.compound_traces
	for i in range(p.split.size()):
		if only_branch>=0 and i!=only_branch: continue
		if gone&(1<<i): continue
		var activation:Dictionary={}
		if p.split[i].has("after"):
			activation=m.attack.compound_activations.get(str(i),{})
			if activation.is_empty():
				var prior:=D.receipt(w,m,int(p.split[i].after.lane),0)
				activation=activation_from(p,i,prior)
				if activation.is_empty():
					if gone&(1<<int(p.split[i].after.lane)) or global_age>=C.MAX_AGE: gone|=1<<i
					continue
				m.attack.compound_activations[str(i)]=activation
		var age:=global_age-int(activation.get("start",0))
		if age<=0:
			if global_age>=C.MAX_AGE: gone|=1<<i
			continue
		var o:Variant=unpack(activation.origin) if not activation.is_empty() else caster
		var leaf:=Cap.activated_leaf(p,i,activation); var local:bool=leaf.carrier=="part_contact"
		if leaf.has("formation"):leaf.formation_share=p.split[i].share
		var limit:=B.Formation.life(leaf) if local else D.branch_limit(p,i)
		if age>limit: gone|=1<<i; continue
		var h:Variant=heading(base,p.split[i].angle)
		var code:=D.code(leaf,0); var tr:Dictionary={}
		var b:Dictionary=opponent
		var life:=D.policy(p,i); var slot:=0; var enabled:=true
		if life.get("world",false) and age==int(life.start) and int(m.attack.get("life_steps",{}).get(str(i),0))>=age:
			if w.WorldFields.promote_lane(w,s,a,m,i,activation):
				gone|=1<<i; continue
		var width:=D.fanout(p,i); var rank:=0
		var ignored:Array=D.seen_targets(p,m.attack.branch_rows,i) if life.get("mode") in ["pierce","sequence"] else []
		if s.get("group",false) and not spatial and not local:
			b=C.lock_candidate(w,s,a,b,m,i,traces.get(str(i),{}),age)
		var target:Variant=M.point3(w,b) if spatial else M.point(b)
		if V.reactive(code):
			if not traces.has(str(i)): traces[str(i)]={"targets":[],"bounces":[]}
			tr=traces[str(i)]
			if tr.targets.size()==age-1:
				if s.get("group",false) and not spatial and not local:
					if not tr.has("locks"): tr.locks=[]
					tr.locks.append(b.uid)
				tr.targets.append(pack(target)); V.record_sensors(w,a,b,code,tr)
			if not tr.bounces.is_empty() and int(tr.bounces.back().age)==age: continue
		if not life.is_empty():
			if int(m.attack.life_steps.get(str(i),0))>=age: continue
			if life.mode=="pulse":
				slot=D.due(life,age); enabled=slot>=0
				if width>1 and enabled:
					ignored=D.pulse_targets(p,m.attack.branch_rows,i,slot); rank=ignored.size()
					if rank>=width:
						m.attack.life_steps[str(i)]=age; continue
				else: m.attack.life_steps[str(i)]=age
			else:
				m.attack.life_steps[str(i)]=age
				slot=D.seen_targets(p,m.attack.branch_rows,i).size()
		if D.operation(life,slot)=="attach" and slot>0:
			var first:=D.native_receipt(D.receipt(w,m,i,D.attach_base(life,slot)))
			if first.is_empty() or not w.animals.has(first.target) or slot>=D.count(p,i): gone|=1<<i; continue
			b=w.animals[first.target]; target=M.point3(w,b) if spatial else M.point(b)
			if not b.alive or b.hp<=0 or w.duel_of(b.uid)!=s.id: gone|=1<<i; continue
			if w.Realtime.SpaceSkill.phased(w,b): gone|=1<<i; continue
			var n0:Dictionary=first.rt.get("air_contact" if spatial else "carrier",{})
			if age-D.age(n0)!=D.attach_delay(life,slot):
				if global_age>=C.MAX_AGE: gone|=1<<i
				continue
			var center:Variant=D.attached_center3(first,target) if spatial else D.attached_center(first,target)
			if (not A.obstacle(w,a,b,center,center,n0.shape).is_empty() if spatial else C.first_blocker(w,a,b,center,center,n0.shape)>=0):
				gone|=1<<i; continue
			var proof:=n0.duplicate(true)
			var at:Array=first.rt.target.duplicate()
			if spatial: at.append(first.rt.target_z)
			proof.attachment={"serial":int(first.serial),"uid":b.uid,"age":age,"at":at,"center":pack(center)}
			proof.life_slot=slot
			if slot+1>=D.count(p,i): gone|=1<<i
			m.attack.spent_children=gone
			var contact:Dictionary={"branch":i,"share":int(p.split[i].share),"age":global_age,"shape":proof.shape,"heading":pack(base),"native":proof,"life_slot":slot}
			if not activation.is_empty(): contact.activation=activation.duplicate(true)
			return {"reason":"contact","proof":contact,"target":b.uid}
		var restart:=D.resume_update(w,a,b,m,i,age,spatial) if D.relaunch_slot(life,slot)>=1 or m.attack.get("fusion_seeds",{}).has(str(i)) else {}
		if not restart.is_empty() and age<=int(restart.age): continue
		var prev:=state(a,leaf,o,h,age-1,tr) if restart.is_empty() else D.resume_state(restart,leaf.carrier,age-1)
		var cur:=state(a,leaf,o,h,age,tr) if restart.is_empty() else D.resume_state(restart,leaf.carrier,age)
		var f:Variant=cur.get("sweep_from",prev.point) if local else prev.point
		var t:Variant=cur.point; var shape:String=cur.shape
		var collision_shape:String=B.Formation.shape(leaf) if local else shape
		if restart.has("trace"):
			b=w.animals[restart.trace.uid]; target=M.point3(w,b) if spatial else M.point(b)
			if D.return_step(life,slot): ignored=ignored.filter(func(x):return x!=b.uid)
		elif s.get("group",false) and not spatial and not local and not V.reactive(code):
			var best:=INF; var ids:Array=s.ids.duplicate(); ids.sort()
			for uid in ids:
				if uid in ignored or not w.Realtime.Group.opposing(s,a.uid,uid): continue
				var candidate:Dictionary=w.animals[uid]
				if not candidate.alive or candidate.hp<=0: continue
				var hit:=C.live_fraction(w,candidate,f,t,M.point(candidate),shape)
				if hit>=0 and hit<best: best=hit; b=candidate
			target=M.point(b)
		var n:float=-1.0
		if not restart.is_empty() and D.return_step(life,slot):
			var vol:=B.Body.collision_volume(b)
			var ext:Variant=A.extent(b,shape) if spatial else Vector2(vol.x,vol.y)+Vector2.ONE*float(C.spec(shape).width)
			enabled=D.resume_ready(restart,leaf.carrier,age,ext,target)
		if enabled and b.uid not in ignored and cur.get("contact_enabled",true) and not w.Realtime.SpaceSkill.phased(w,b):
			n=A.fraction(f,t,target,A.extent(b,collision_shape)) if spatial else C.live_fraction(w,b,f,t,target,collision_shape)
		if width>1 and age>=int(life.start):
			for uid in s.ids:
				if uid!=b.uid and w.Realtime.Group.opposing(s,a.uid,uid) and uid not in ignored: ignored.append(uid)
		var end:Variant=f.lerp(t,n) if n>=0 else t
		var blocked:bool
		var blocker:float=-1.0; var material:Dictionary={}; var wall:Dictionary={}
		if spatial:
			blocked=local and (A.blocked(w,a,b,o,f,end,collision_shape) or A.blocked(w,a,b,o,o,end,collision_shape))
			if not local:
				wall=A.obstacle(w,a,b,f,end,shape); blocker=float(wall.get("fraction",-1.0))
				blocked=not wall.is_empty()
		else:
			blocker=C.first_blocker(w,a,b,f,end,collision_shape,ignored)
			blocked=blocker>=0 or (local and C.first_blocker(w,a,b,o,end,collision_shape)>=0)
			if not local and not a.has("underground"): material=C.Reactions.choose(w,a,f,end,shape,leaf,restart,age)
		var proof:Dictionary
		if spatial:
			proof={"origin":pack(o),"base_heading":pack(h),"from":pack(f),"to":pack(end),"age":age,"shape":shape,"branch":0,"share":100,"angle":0,"delay":0}
		elif local:
			proof={"part":cur.part,"age":age,"heading":pack(h),"from":pack(f),"to":pack(end)}
		else:
			proof={"origin":[o.x,o.y,0.0],"heading":pack(h),"from":pack(f),"to":pack(end),"age":age,"shape":shape}
			if V.reactive(code) or not life.is_empty() or leaf.get("couple",false): proof.merge({"branch":0,"share":100,"base_heading":pack(h),"delay":0})
		if D.detachable(leaf): proof.long_field=true
		if not restart.is_empty():
			proof.resume=restart.duplicate(true)
			if restart.has("vm"): proof.initial_shape=leaf.carrier
		else:
			if not local and not code.is_empty(): proof.vm=code; proof.initial_shape=leaf.carrier
			if not tr.is_empty(): proof.trace=tr.duplicate(true)
		if not local:
			if not activation.is_empty(): proof.activation=activation.duplicate(true)
			var spent:=D.spent_slots(p,i,age,m.attack.get("branch_rows",[]))
			if C.Guard.intercept(w,a,m,proof,blocker,material,i,spent): gone|=1<<i; continue
			if not material.is_empty() and (blocker<0 or f.distance_to(M.unpack(material.at))<=f.distance_to(end)*blocker+0.001):
				proof.material=material
				C.Reactions.apply(w,s,a,m,proof,i,{"target":b.uid,"enabled":enabled and cur.get("contact_enabled",true),"ignored":ignored})
				gone|=1<<i; continue
			proof.erase("activation")
		if blocked:
			if not local and cur.reflect_left>0 and not cur.anchored and f.distance_to(t)>0.001 and age<limit and global_age<C.MAX_AGE:
				if not spatial: wall=C.cave_terrain_hit(w,w.caves[a.underground.cave],f,end,shape) if a.has("underground") else C.terrain_hit(w,f,end,shape)
				if not wall.is_empty() and wall.has("normal") and absf(float(wall.fraction)-blocker)<0.0001 and wall.fraction>0.00001 and unpack(wall.normal).length_squared()>0.99:
					var bounce:Dictionary={"age":age,"normal":wall.normal,"extent":wall.extent}
					if spatial: bounce.center=wall.center
					else: bounce.cell=wall.cell
					tr.bounces.append(bounce)
					w.event("skill_reflected",a.uid,{"session":s.id,"attack":m.attack.id,"age":global_age,"branch":i,"normal":wall.normal})
					continue
			gone|=1<<i; continue
		if n>=0:
			if width>1 and rank+1>=width: m.attack.life_steps[str(i)]=age
			if slot+1>=D.count(p,i) and rank+1>=width: gone|=1<<i
			m.attack.spent_children=gone
			var contact:Dictionary={"branch":i,"share":int(p.split[i].share),"age":global_age,"shape":shape,"heading":pack(base),"native":proof}
			if not life.is_empty(): proof.life_slot=slot
			if D.active(p): contact.life_slot=slot
			if width>1:
				proof.pulse_rank=rank; contact.pulse_rank=rank
			if not activation.is_empty(): contact.activation=activation.duplicate(true)
			return {"reason":"contact","proof":contact,"target":b.uid}
		if width>1 and enabled: m.attack.life_steps[str(i)]=age
		if life.get("world",false) and age==int(life.start):
			if w.WorldFields.promote_lane(w,s,a,m,i,activation):
				gone|=1<<i; continue
		if age>=limit or global_age>=D.branch_limit(p,i) or (life.get("mode")=="pulse" and age>=int(life.start)+int(life.interval)*(int(life.count)-1)): gone|=1<<i
	m.attack.spent_children=gone
	return {"reason":"missed" if gone==(1<<p.split.size())-1 else "","proof":{}}

static func valid_pending(p:Dictionary,age:int,spatial:bool,base_heading:Array)->bool:
	var recipe:Dictionary=p.program
	if age<0 or age>D.max_age(recipe) or not D.integer(p.get("spent_children",0)) or int(p.get("spent_children",0))<0 or int(p.get("spent_children",0))>=(1<<recipe.split.size()): return false
	if p.get("detached",false) and int(p.get("spent_children",0))&D.short_mask(recipe)!=D.short_mask(recipe): return false
	var traces:Variant=p.get("compound_traces",{})
	var activations:Variant=p.get("compound_activations",{})
	if not traces is Dictionary or not activations is Dictionary: return false
	var life_steps:Variant=p.get("life_steps",{})
	if not life_steps is Dictionary or (not D.active(recipe) and p.has("life_steps")): return false
	for k in life_steps:
		if not D.valid_branch_key(k,recipe.split.size()) or D.policy(recipe,int(k)).is_empty() or not D.integer(life_steps[k]) or life_steps[k]<1 or life_steps[k]>age-int(activations.get(k,{}).get("start",0)): return false
	for k in activations:
		if not D.valid_branch_key(k,recipe.split.size()) or not recipe.split[int(k)].has("after") or not activation_valid(activations[k],spatial): return false
	for k in traces:
		if not D.valid_branch_key(k,recipe.split.size()): return false
		var leaf:=Cap.activated_leaf(recipe,int(k),activations.get(k,{})); var code:=D.code(leaf,0); var tr:Variant=traces[k]
		if not V.reactive(code) or not tr is Dictionary or not tr.get("targets") is Array: return false
		var n:int=tr.targets.size()
		var local_age:=age-int(activations.get(k,{}).get("start",0))
		if n>local_age or (not int(p.get("spent_children",0))&(1<<int(k)) and n!=local_age): return false
		if leaf.carrier=="part_contact":
			if not B.valid_trace(tr,n,spatial,code): return false
		else:
			var o:Array=activations.get(k,{}).get("origin",p.origin)
			var h:Variant=heading(unpack(base_heading),recipe.split[int(k)].angle)
			if spatial:
				if not A.trace3_valid(code,leaf.carrier,M.unpack3(o),h,n,tr): return false
			elif not C.valid_trace({"origin":o if o.size()==3 else o+[0.0],"program":leaf,"trace":tr},n,h): return false
	for i in range(recipe.split.size()):
		var activation:Dictionary=activations.get(str(i),{})
		if recipe.split[i].has("after") and activation.is_empty(): continue
		if not D.policy(recipe,i).is_empty() and age>int(activation.get("start",0)) and not int(p.get("spent_children",0))&(1<<i) and life_steps.get(str(i),0)!=age-int(activation.get("start",0)): return false
		if age>int(activation.get("start",0)) and not int(p.get("spent_children",0))&(1<<i) and V.reactive(D.code(Cap.activated_leaf(recipe,i,activation),0)) and not traces.has(str(i)): return false
	return true

static func visuals(a:Dictionary,m:Dictionary,spatial:bool,w=null)->Array:
	var p:Dictionary=m.attack.program; var o3:=M.unpack3(m.attack.origin)
	var o:Variant=o3 if spatial else Vector2(o3.x,o3.y)
	var base:Variant=M.unpack3(m.air_heading) if spatial else M.unpack(m.heading)
	var result:Array=[]
	for i in range(p.split.size()):
		if int(m.attack.get("spent_children",0))&(1<<i): continue
		var activation:Dictionary=m.attack.get("compound_activations",{}).get(str(i),{})
		if p.split[i].has("after") and activation.is_empty(): continue
		var age:=int(m.age)-int(activation.get("start",0))
		if age<0: continue
		var leaf:=Cap.activated_leaf(p,i,activation); var h:Variant=heading(base,p.split[i].angle)
		var st:=state(a,leaf,unpack(activation.origin) if not activation.is_empty() else o,h,age,m.attack.get("compound_traces",{}).get(str(i),{}))
		if w!=null:
			var first:=D.native_receipt(D.anchor(w,m,i))
			if not first.is_empty() and w.animals.has(first.target):
				var victim:Dictionary=w.animals[first.target]
				st.point=D.attached_center3(first,M.point3(w,victim)) if spatial else D.attached_center(first,M.point(victim))
				st.shape=first.rt.get("air_contact" if spatial else "carrier").shape
			else:
				var restart:=D.resume_for(w,m,i)
				if not restart.is_empty(): st=D.resume_state(restart,leaf.carrier,age)
		if leaf.has("formation"):leaf.formation_share=p.split[i].share
		st.recipe=leaf
		result.append(st)
	return result
