extends RefCounted
## One scheduler for every paid physical carrier. A cast identity survives
## changes of venue/owner (motor -> detached -> world). The serialized
## native attack or world descriptor is the single authority for energy.
const Dynamic=preload("res://runtime/ecology/ecology_skill_coherent.gd")
static func key(s:Dictionary,attack:Dictionary)->String:
	return s.id+":"+str(int(attack.id))
static func live(w,s:Dictionary,k:String,m:Dictionary)->bool:
	return (not m.attack.is_empty() and key(s,m.attack)==k) or s.rt.get("fields",{}).has(k.get_slice(":",2)) or w.world_fields.has(k)
static func step(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,spatial:bool)->void:
	if m.attack.is_empty(): return
	if m.attack.get("program",{}).get("coalesce",false):
		Dynamic.queue(w,s,a,b,m,spatial); return
	var k:=key(s,m.attack)
	w.Realtime.Program.Framework.step_field(w,k,func():
		step_native(w,s,a,b,m,spatial,true)
		return live(w,s,k,m))
## Native adapters own only geometry and the effect transaction.
## The GAS lifecycle owns repeated scheduling, including detached ticks.
static func step_native(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,spatial:bool,allow_transfer:bool,only_branch:int=-1)->void:
	var probe:Callable=func():return w.Realtime.Compound.sweep(w,s,a,b,m,spatial,only_branch) if m.attack.program.carrier=="compound" else w.Realtime.AirSkill.sweep(w,a,b,m,only_branch) if spatial else w.Realtime.Carrier.sweep(w,a,b,m,only_branch)
	var swept:Dictionary=probe.call()
	if m.attack.has("branch_rows"):
		while swept.reason=="contact" and s.rt.ending=="":
			var target:Dictionary=w.animals[swept.get("target",b.uid)]
			w.Realtime.resolve(w,s,a,target,m,"contact",swept.proof)
			if s.rt.ending!="" or m.attack.is_empty(): break
			swept=probe.call()
		if m.attack.is_empty(): return
		if s.rt.ending!="" or swept.reason!="":
			w.Realtime.Program.Branch.finish(w,s,a,b,m,"interrupted" if s.rt.ending!="" else swept.reason)
		elif allow_transfer:
			var moved:bool=w.Realtime.Fields.detach(w,s,a,b,m)
			if not moved and w.Realtime.Program.Formation.world(m.attack.program) and int(m.age)>=int(m.attack.program.delivery.start):w.Realtime.Program.Branch.finish(w,s,a,b,m,"interrupted")
	elif swept.reason!="":
		w.Realtime.resolve(w,s,a,b,m,swept.reason,swept.proof)
static func live_keys(w)->Dictionary:
	var wanted:Dictionary={}; var components:Dictionary={}
	for s in w.duels.values():
		if s.phase!="realtime": continue
		for uid in s.rt.motors:
			var attack:Dictionary=s.rt.motors[uid].attack
			if not attack.is_empty():
				wanted[key(s,attack)]=true
				if attack.get("program",{}).get("coalesce",false):
					for bi in range(w.Realtime.Program.Delivery.children(attack.program).size()):
						if not int(attack.get("spent_children",0))&(1<<bi): components[Dynamic.component_key(s,attack,bi)]=true
		for f in s.rt.get("fields",{}).values(): wanted[key(s,f.attack)]=true
	for id in w.world_fields: wanted[id]=true
	for k in w.coherent_members:
		if w.coherent_members[k].any(func(member):return components.has(member)): wanted[k]=true
	return wanted
static func prune(w)->void:
	if w.field_runners.is_empty(): return
	var wanted:=live_keys(w)
	for k in w.field_runners.keys():
		if wanted.has(k): continue
		w.field_runners[k].close(); w.field_runners.erase(k); w.coherent_members.erase(k)
