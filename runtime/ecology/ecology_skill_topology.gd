extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## A phase graph partitions original paid leaves. The actual movement VM
## computes every coordinate; phase changes cannot teleport or mint shares.
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Framework=preload("res://runtime/ecology/ecology_skill_framework.gd")
const MAX_PHASES:=8
static var geometry_cache:Dictionary={}
static func compile(raw:Variant,p:Dictionary)->Array:
	if not raw is Array or raw.size()<2 or raw.size()>MAX_PHASES or not p.has("split"): return []
	var angles:Array=p.split.map(func(x):return int(x.angle))
	var result:Array=[]; var prev:=-1; var last:Array=[]
	for i in range(raw.size()):
		var phase:Variant=raw[i]
		if not phase is Dictionary or not phase.keys().all(func(k):return k in ["at","groups","contact"]) or not VM.integer(phase.get("at")) or phase.at<=prev or phase.at>50 or not phase.get("groups") is Array or phase.groups.is_empty(): return []
		if i==0 and phase.at!=0: return []
		var contact:Variant=phase.get("contact",i==raw.size()-1)
		if not contact is bool: return []
		var used:Array=[]; var groups:Array=[]
		for raw_group in phase.groups:
			if not raw_group is Array or raw_group.is_empty(): return []
			var group:Array=[]
			for angle in raw_group:
				if not VM.integer(angle) or int(angle) not in angles or int(angle) in used: return []
				used.append(int(angle)); group.append(int(angle))
			group.sort(); groups.append(group)
		if used.size()!=angles.size(): return []
		groups.sort_custom(func(a,b):return a[0]<b[0])
		if groups==last: return []
		result.append({"at":int(phase.at),"groups":groups,"contact":contact})
		prev=int(phase.at); last=groups
	if not result.back().contact: return []
	return result
static func index_at(p:Dictionary,age:int)->int:
	var n:=0
	for i in range(p.topology.size()):
		if int(p.topology[i].at)>=age: break
		n=i
	return n
static func mask_for(p:Dictionary,group:Array)->int:
	var mask:=0
	for i in range(p.split.size()):
		if group.any(func(x):return int(x)==int(p.split[i].angle)): mask|=1<<i
	return mask
static func mask(p:Dictionary,bi:int,age:int)->int:
	for group in p.topology[index_at(p,age)].groups:
		if group.any(func(x):return int(x)==int(p.split[bi].angle)): return mask_for(p,group)
	return 0
static func weight(p:Dictionary,bits:int)->int:
	var result:=0
	for i in range(p.split.size()):
		if bits&(1<<i): result+=int(p.split[i].share)
	return result
static func representative(p:Dictionary,bi:int,age:int,spent:int=0)->bool:
	var bits:=mask(p,bi,age)&~spent
	return bits&(1<<bi)!=0 and bits&((1<<bi)-1)==0
static func valid_mask(p:Dictionary,bi:int,age:int,bits:Variant)->bool:
	if not VM.integer(bits) or bits<=0 or bi<0 or bi>=p.split.size(): return false
	return int(bits)&~mask(p,bi,age)==0 and int(bits)&(1<<bi)!=0 and int(bits)&((1<<bi)-1)==0
static func after_mask(_p:Dictionary,_age:int,spent:int)->int:
	# Partition changes never move spent tokens back into the live set.
	# Unspent members of a group can still merge and split.
	return spent
static func consume(w,a:Dictionary,m:Dictionary,bi:int,age:int,gone:int,reason:String)->int:
	var p:Dictionary=m.attack.program; var live:=mask(p,bi,age)&~gone
	if live==0: return gone
	var id:String=w.duel_of(a.uid)
	w.event("skill_topology_consumed",a.uid,{"session":id,"attack":int(m.attack.id),"tick":int(w.duels[id].rt.ticks),"age":age,"branch":bi,"mask":live,"share":weight(p,live),"reason":reason,"program":p.duplicate(true)})
	m.attack.spent_children=gone|live
	return gone|live
static func state(p:Dictionary,bi:int,origin:Variant,h:Variant,age:int)->Dictionary:
	var code:Array=p.split[bi].get("vm",p.get("vm",[]))
	if VM.has_material(code): code=VM.lower_material(code,preload("res://runtime/ecology/ecology_skill_chemistry.gd").properties(p))
	return VM.sample3(code,p.carrier,origin,h,age) if origin is Vector3 else VM.sample(code,p.carrier,origin,h,age)
static func groups_at(p:Dictionary,n:int,origin:Variant,h:Variant,age:int,shared:bool=false,spent:int=-1)->Array:
	var result:Array=[]
	for group in p.topology[n].groups:
		var first:Dictionary={}; var bits:=mask_for(p,group)
		for bi in range(p.split.size()):
			if not bits&(1<<bi): continue
			var st:=state(p,bi,origin,h,age)
			if first.is_empty(): first=st
			elif first.point.distance_to(st.point)>0.001 or (shared and (first.shape!=st.shape or first.heading.distance_to(st.heading)>0.001 or absf(first.speed-st.speed)>0.001 or first.anchored!=st.anchored)): return []
		if first.is_empty(): return []
		var live:=bits if spent<0 else bits&~spent
		var entry:Dictionary={"angles":group.duplicate(),"point":Motor.pack3(first.point) if origin is Vector3 else Motor.pack(first.point),"share":weight(p,live)}
		if spent>=0: entry.live_mask=live
		result.append(entry)
	return result
static func geometry_valid(p:Dictionary)->bool:
	var key:=JSON.stringify(p,"",true).sha256_text()
	if geometry_cache.has(key): return geometry_cache[key]
	var okay:=true
	for child in p.split:
		var code:Array=child.get("vm",p.get("vm",[]))
		if code.is_empty() or VM.reactive(code) or JSON.stringify(code).contains('"height"'):
			okay=false; break
	if okay:
		for i in range(p.topology.size()):
			var row:Dictionary=p.topology[i]; var last:int=int(p.topology[i+1].at) if i+1<p.topology.size() else 60
			var separated:Dictionary={}
			for age in range(int(row.at),last+1):
				var a:=groups_at(p,i,Vector2.ZERO,Vector2.RIGHT,age,age>int(row.at))
				var b:=groups_at(p,i,Vector3.ZERO,Vector3(1,0,0.35).normalized(),age,age>int(row.at))
				if a.is_empty() or b.is_empty():
					okay=false; break
				for j in range(a.size()):
					for k in range(j):
						if Motor.unpack(a[j].point).distance_to(Motor.unpack(a[k].point))>0.01: separated[str(j)+":"+str(k)]=true
			if not okay or separated.size()!=row.groups.size()*(row.groups.size()-1)/2:
				okay=false; break
	if geometry_cache.size()>=64: geometry_cache.erase(geometry_cache.keys()[0])
	geometry_cache[key]=okay
	return okay
static func stage(w,a:Dictionary,m:Dictionary,age:int,spatial:bool)->bool:
	var p:Dictionary=m.attack.program
	if not p.has("topology"): return true
	var n:=index_at(p,age); var old:=int(m.attack.get("topology_stage",0))
	if n==old: return true
	if n!=old+1 or age!=int(p.topology[n].at)+1: return false
	var origin:=Motor.unpack3(m.attack.origin)
	var h:Variant=Motor.unpack3(m.air_heading) if spatial else Motor.unpack(m.heading)
	var pos:Variant=origin if spatial else Vector2(origin.x,origin.y)
	var before:=int(m.attack.get("spent_children",0)); var after:=after_mask(p,age,before)
	var points:=groups_at(p,n,pos,h,age-1,false,after)
	if points.is_empty(): return false
	var id:String=w.duel_of(a.uid)
	var fn:Callable=func():
		m.attack.topology_stage=n; m.attack.spent_children=after
		w.event("skill_topology_transition",a.uid,{"session":id,"attack":int(m.attack.id),"tick":int(w.duels[id].rt.ticks),"age":age,"stage":n,"origin":m.attack.origin.duplicate(),"heading":m.air_heading.duplicate() if spatial else m.heading.duplicate(),"before_mask":before,"after_mask":after,"groups":points,"program":p.duplicate(true)})
	var steps:Array[Callable]=[fn]
	return Framework.execute_effects({"session":id,"attack":m.attack.id,"topology_stage":n},steps)
static func valid_event(d:Dictionary,release:Dictionary)->bool:
	if d.size()!=11 or not d.get("program") is Dictionary: return false
	var p:Dictionary=d.program
	if not p.has("topology") or compile(p.topology,p).is_empty() or not geometry_valid(p): return false
	for k in ["stage","age","attack","tick","before_mask","after_mask"]:
		if not VM.integer(d.get(k)): return false
	if d.stage<=0 or d.stage>=p.topology.size() or d.age!=int(p.topology[int(d.stage)].at)+1 or d.before_mask<0 or d.before_mask>=(1<<p.split.size()) or d.after_mask!=after_mask(p,int(d.age),int(d.before_mask)): return false
	if not Motor.valid_triple(d.get("origin"),Coordinates.MAX_COORD) or not d.get("heading") is Array: return false
	var spatial:bool=d.heading.size()==3
	if not (Motor.valid_triple(d.heading,1) if spatial else Motor.valid_pair(d.heading,1)): return false
	var h:Variant=Motor.unpack3(d.heading) if spatial else Motor.unpack(d.heading)
	if absf(h.length()-1.0)>0.001: return false
	if not release.is_empty() and (d.session!=release.session or d.attack!=release.attack or d.tick-release.tick!=int(d.age)+int(p.get("delay",0)) or d.origin!=release.get("topology_origin") or d.heading!=release.get("topology_heading") or JSON.stringify(p,"",true)!=JSON.stringify(release.get("program",{}),"",true)): return false
	var origin:=Motor.unpack3(d.origin); var pos:Variant=origin if spatial else Vector2(origin.x,origin.y)
	var expected:=groups_at(p,int(d.stage),pos,h,int(d.age)-1,false,int(d.after_mask))
	if expected.is_empty() or not d.get("groups") is Array or d.groups.size()!=expected.size(): return false
	for i in range(expected.size()):
		var x:Variant=d.groups[i]; var y:Dictionary=expected[i]
		if not x is Dictionary or x.size()!=4 or x.get("angles")!=y.angles or x.get("share")!=y.share or x.get("live_mask")!=y.live_mask or not (Motor.valid_triple(x.get("point"),Coordinates.MAX_COORD) if spatial else Motor.valid_pair(x.get("point"),Coordinates.MAX_COORD)): return false
		if (Motor.unpack3(x.point).distance_to(Motor.unpack3(y.point)) if spatial else Motor.unpack(x.point).distance_to(Motor.unpack(y.point)))>0.003: return false
	return true
static func valid_pending(p:Dictionary,age:int)->bool:
	var recipe:Dictionary=p.get("program",{})
	if not recipe.has("topology"): return not p.has("topology_stage")
	var stage_now:Variant=p.get("topology_stage",0)
	var spent:Variant=p.get("spent_children",0)
	return VM.integer(stage_now) and stage_now==index_at(recipe,age) and VM.integer(spent) and int(spent)==after_mask(recipe,age,int(spent))
static func valid_history(duels:Dictionary,events:Array)->bool:
	var paid:Dictionary={}; var stages:Dictionary={}; var consumed:Dictionary={}; var closed:Dictionary={}; var contacts:Dictionary={}; var intercepted:Dictionary={}
	for e in events:
		var d:Dictionary=e.data; var p:Dictionary=d.get("program",{})
		if e.kind=="rt_move_released" and p.has("topology"):
			var k:String=d.session+":"+str(int(d.attack))
			if not Motor.valid_triple(d.get("topology_origin"),Coordinates.MAX_COORD) or not d.get("topology_heading") is Array: return false
			paid[k]=e; stages[k]=0; consumed[k]=0
		elif e.kind=="skill_topology_transition":
			if not p.has("topology") or not d.get("session") is String or not VM.integer(d.get("attack")): return false
			var k:String=d.session+":"+str(int(d.attack))
			if closed.has(k) or (not paid.has(k) and events.size()!=500): return false
			if paid.has(k) and paid[k].uid!=e.uid: return false
			if not valid_event(d,paid.get(k,{}).get("data",{})): return false
			if stages.has(k) and int(d.stage)!=int(stages[k])+1: return false
			if paid.has(k) and int(d.before_mask)!=int(consumed[k]): return false
			if not paid.has(k) and int(d.before_mask)&int(consumed.get(k,0))!=int(consumed.get(k,0)): return false
			stages[k]=int(d.stage); consumed[k]=int(d.after_mask)
		elif e.kind in ["skill_material_contact","skill_guard_intercepted"]:
			var k:String=str(d.get("session",""))+":"+str(int(d.get("attack",0)))
			if not paid.has(k): continue
			if not d.get("sweep") is Dictionary or not VM.integer(d.sweep.get("age")) or not VM.integer(d.get("branch")): return false
			var recipe:Dictionary=paid[k].data.program; var age:int=int(d.sweep.age); var bi:int=int(d.branch)
			if bi<0 or bi>=recipe.split.size() or int(stages[k])!=index_at(recipe,age) or not representative(recipe,bi,age,int(consumed[k])): return false
			var bits:=mask(recipe,bi,age)&~int(consumed[k])
			if d.sweep.get("topology_mask")!=bits: return false
			var token:String=k+":"+str(age)+":"+str(bi)
			if intercepted.has(token): return false
			intercepted[token]=bits
		elif e.kind=="skill_topology_consumed":
			if not p.has("topology") or not d.get("session") is String or not VM.integer(d.get("attack")) or not VM.integer(d.get("age")) or not VM.integer(d.get("branch")) or not VM.integer(d.get("tick")) or not VM.integer(d.get("mask")) or d.get("reason") not in ["contact","blocked","expired","missed"]: return false
			var k:String=d.session+":"+str(int(d.attack)); var bi:int=int(d.branch); var age:int=int(d.age); var bits:int=int(d.mask)
			if closed.has(k) or not valid_mask(p,bi,age,bits) or d.get("share")!=weight(p,bits): return false
			if not paid.has(k) and events.size()!=500: return false
			if paid.has(k):
				var release:Dictionary=paid[k]
				if release.uid!=e.uid or JSON.stringify(release.data.program,"",true)!=JSON.stringify(p,"",true) or int(d.tick)-int(release.data.tick)!=age+int(p.get("delay",0)) or int(stages[k])!=index_at(p,age) or bits!=mask(p,bi,age)&~int(consumed[k]): return false
			if int(consumed.get(k,0))&bits: return false
			var token:String=k+":"+str(age)+":"+str(bi)
			if intercepted.has(token):
				if intercepted[token]!=bits or d.reason!="blocked": return false
				intercepted.erase(token)
			consumed[k]=int(consumed.get(k,0))|bits
			if d.reason=="contact":
				if contacts.has(token): return false
				contacts[token]=bits
		elif e.kind=="battle_action" and p.has("topology"):
			var k:String=d.session+":"+str(int(d.rt.attack))
			if closed.has(k): return false
			if d.rt.get("branch_partial",false):
				var c:Dictionary=d.rt.get("carrier",d.rt.get("air_contact",{}))
				var bi:int=int(c.branch); var age:int=int(c.age)
				var bits:Variant=c.get("topology_mask")
				if not valid_mask(p,bi,age,bits) or (paid.has(k) and int(stages[k])!=index_at(p,age)): return false
				var token:String=k+":"+str(age)+":"+str(bi)
				if contacts.has(token):
					if contacts[token]!=bits: return false
					contacts.erase(token)
				elif paid.has(k) or events.size()!=500: return false
			else: closed[k]=true
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]; var a:Dictionary=m.attack
			if not a.get("program",{}).has("topology"): continue
			var k:String=s.id+":"+str(int(a.id))
			if not paid.has(k) or paid[k].uid!=uid or closed.has(k) or int(stages[k])!=int(a.get("topology_stage",0)) or int(a.get("spent_children",0))!=int(consumed[k]): return false
	return intercepted.is_empty() and contacts.is_empty()
