extends RefCounted
## Goal-directed bounded forward verification, following the search / verify
## separation in locally retained GdPlanningAI (Apache-2.0). The candidate
## simulator is the existing physical VM, not a second damage authority.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Ops=preload("res://runtime/ecology/ecology_skill_operations.gd")
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const MAX_EVALUATIONS:=36
static func simple(P,p:Dictionary)->bool:
	if p.get("carrier")=="compound": return not p.has("condition")
	return (P.ranged(p.base) or P.melee(p.base)) and P.payload_allowed(p.base) and not p.has("split") and not p.has("delivery") and not p.has("topology") and not p.has("couple") and not p.has("delay") and not p.has("condition")
static func problem(w,a:Dictionary,P)->Dictionary:
	var r:Dictionary=a.get("skill_research",{})
	if r.is_empty() or int(r.trials)<12 or int(r.hits)>=P.MASTERY_HITS or not simple(P,r.recipe) or a.has("underground") or Motor.point3(w,a).z!=0: return {}
	var evidence:Array=[]; var key:String=P.recipe_key(r.recipe); var target:Dictionary={}; var kind:=""
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i]; var d:Dictionary=e.data
		if e.kind!="battle_action" or e.uid!=a.uid or not d.has("program") or P.recipe_key(d.program)!=key or not Stamina.valid_cost(d,d.move) or d.get("rt",{}).get("branch_partial",false): continue
		if d.effect=="miss" and d.rt.reason in ["missed","blocked","branch_multi"] or d.effect=="immune" and d.rt.reason=="contact":
			var b:Dictionary=w.animals.get(d.target,{})
			if b.is_empty() or b.has("underground") or Motor.point3(w,b).z!=0 or not w.Realtime.Cognition.visible(w,a,b): continue
			if target.is_empty(): target=b; kind="effective_contact" if d.effect=="immune" or d.rt.reason=="branch_multi" else "reach_contact"
			if b.uid==target.uid: evidence.append(int(d.serial))
			if evidence.size()>=3: break
	if evidence.size()<2: return {}
	var origin:=Motor.point(a); var at:=Motor.point(target)
	if origin.distance_to(at)<0.001: return {}
	return {"goal":kind,"evidence":evidence,"target":target,"origin":origin,"at":at,"velocity":observed_velocity(w,target),"sample":Ops.live_sample(w,a,target,Ops.LIVE_METRICS.keys())}
## Only current visible movement is used, never a future AI destination.
static func observed_velocity(w,b:Dictionary)->Vector2:
	var s:Dictionary=w.duels.get(w.duel_of(b.uid),{})
	var m:Dictionary=s.get("rt",{}).get("motors",{}).get(b.uid,{})
	if m.has("velocity"): return Motor.unpack(m.velocity).limit_length(200.0)
	if b.has("rt_walk"): return Motor.unpack(b.rt_walk.velocity).limit_length(200.0)
	return Vector2.ZERO
static func predicted_track(w,g:Dictionary,horizon:int,offset:int=0)->Array:
	var at:Vector2=g.at; var v:Vector2=g.get("velocity",Vector2.ZERO)
	var out:Array=[]
	for tick in range(horizon+offset):
		var next:=at+v*Motor.DT
		if v.length_squared()>0.000001:
			var cell:=Vector2i(roundi(next.x/32.0),roundi(next.y/32.0))
			if not w.inside(cell) or not w.walkable(cell): v=Vector2.ZERO
			else: at=next
		if tick>=offset: out.append(at)
	return out
## Compare observed movement, stopping, and bounded heading deviations.
## Each hypothesis is only a candidate ranking, not a real hit receipt.
static func evaluate(w,a:Dictionary,P,p:Dictionary,g:Dictionary)->Dictionary:
	if not simple(P,p): return {"score":-INF,"reaches":false}
	var v:Vector2=g.get("velocity",Vector2.ZERO)
	if v.length_squared()<0.000001: return evaluate_path(w,a,P,p,g)
	var primary:=evaluate_path(w,a,P,p,g)
	var paths:Array=[primary]
	for alternative in [Vector2.ZERO,v.rotated(PI/6.0),v.rotated(-PI/6.0)]:
		var sample:=g.duplicate(false); sample.velocity=alternative
		paths.append(evaluate_path(w,a,P,p,sample))
	primary=primary.duplicate(false)
	primary.score=float(paths[0].score)*0.55+float(paths[1].score)*0.15+float(paths[2].score)*0.15+float(paths[3].score)*0.15
	primary.reaches=paths.any(func(x):return x.reaches)
	primary.hypotheses=paths.map(func(x):return {"score":x.score,"reaches":x.reaches})
	return primary
static func evaluate_path(w,a:Dictionary,P,p:Dictionary,g:Dictionary)->Dictionary:
	var heading:Vector2=g.origin.direction_to(g.at)
	if p.carrier!="compound": return evaluate_leaf(w,a,P,p,g,g.origin,heading,60)
	var hits:Array=[]; var score:=0.0; var active:=0.0
	for i in range(p.split.size()):
		var lane:Dictionary=p.split[i]; var start:=0; var origin:Vector2=g.origin; var activation:Dictionary={}
		if lane.has("after"):
			var dep:Dictionary=lane.after; var prior:Dictionary=hits[int(dep.lane)]
			if not prior.get("contact",false):
				hits.append({"contact":false}); continue
			start=int(prior.age)+int(dep.delay)
			if dep.origin=="contact": origin=prior.point
			if dep.inherit: activation={"registers":prior.registers}
		if start>=60: hits.append({"contact":false}); continue
		var leaf:Dictionary=P.Capability.activated_leaf(p,i,activation)
		var result:=evaluate_leaf(w,a,P,leaf,g,origin,heading.rotated(deg_to_rad(lane.angle)),60-start,start)
		result.age=int(result.get("age",0))+start
		hits.append(result)
		score+=float(result.score)*float(lane.share)/100.0
		active+=float(result.active_share)*float(lane.share)/100.0
	return {"score":score,"reaches":active>0.0,"active_share":active,"lanes":hits}
static func evaluate_leaf(w,a:Dictionary,P,p:Dictionary,g:Dictionary,origin:Vector2,heading:Vector2,limit:int,offset:int=0)->Dictionary:
	var at:Vector2=g.at
	var body:bool=P.melee(p.base); var horizon:int=mini(limit,P.BodySkill.ACTIVE if body else 60)
	var policy:Dictionary=P.Delivery.policy(p,0); var pulse:bool=policy.get("mode")=="pulse"
	var code:Array=P.Delivery.code(p,0); var trace:Dictionary={"targets":[],"bounces":[],"sensors":[]}
	var track:=predicted_track(w,g,horizon,offset)
	for i in range(horizon):
		trace.targets.append(Motor.pack(track[i])); trace.sensors.append(g.sample)
	var previous:Vector2=P.BodySkill.program_state(a,p,origin,heading,0,trace).point if body else origin
	var closest:=previous.distance_to(at); var best:=0.0; var hit_age:=0
	var contacted:=false; var hit_point:=origin; var memory:Dictionary={}
	for age in range(1,horizon+1):
		at=track[age-1]
		var st:Dictionary=P.BodySkill.program_state(a,p,origin,heading,age,trace) if body else VM.sample(code,p.carrier,origin,heading,age,trace)
		if body: previous=st.get("sweep_from",previous)
		var point:Vector2=st.point; var shape:String="line" if body else st.shape
		var slot:int=P.Delivery.due(policy,age) if pulse else 0
		var t:float=w.Realtime.Carrier.fraction(g.target,previous,point,at,shape) if slot>=0 and st.get("contact_enabled",true) else -1.0
		var end:Vector2=previous.lerp(point,t) if t>=0 else point
		var wall:Dictionary=w.Realtime.Carrier.terrain_hit(w,previous,end,shape)
		if not wall.is_empty():
			if not body and st.get("reflect_left",0)>0 and not st.anchored and wall.fraction>0.00001 and wall.has("normal"):
				trace.bounces.append({"age":age,"normal":wall.normal,"extent":wall.extent,"cell":wall.cell})
				previous=VM.sample(code,p.carrier,origin,heading,age,trace).point
				continue
			break
		if st.get("contact_enabled",true):
			closest=minf(closest,end.distance_to(at))
			if t>=0:
				if not contacted:
					contacted=true; hit_point=end; memory=st.get("registers",{}).duplicate(true); hit_age=age
				var context:Dictionary=g.sample.duplicate(); context.merge({"age":age,"travel":st.get("travel",0),"target_distance":end.distance_to(at),"bounces":st.get("bounces",0),"speed":float(st.speed)*100.0,"height":0,"anchored":int(st.anchored)},true)
				context.merge(P.Payload.Chemistry.properties(p,{},age-1),true)
				context.merge(st.get("registers",{}))
				context.merge(VM.observation_context(trace,age-1,end,at),true)
				context.body_part=Ops.BODY_PARTS.find(st.get("part",""))+1
				context.extension=float(st.get("extension",0.0))*100.0 if body else 0.0
				var active:=0.0
				for row in p.get("payload",[{"kind":"damage","share":100}]):
					if row.has("when") and not VM.Flow.matches(row.when,context): continue
					# No hidden type lookup: a past immunity is evidence, but
					# different elements remain an unverified hypothesis.
					if row.kind in ["damage","bind","status"]: active+=float(row.share)
				best+=active*float(P.Delivery.share(p,{"share":100,"branch":0,"life_slot":slot}))/100.0
				# A single-contact carrier terminates on first enabled contact,
				# including an ineffective payload. Never imagine later hits.
				if not pulse: break
		previous=point
	return {"score":best*2.0-closest*0.25-float(hit_age)*0.03,"reaches":best>0,"age":hit_age,"active_share":best,"contact":contacted,"point":hit_point,"registers":memory}
static func edits(P,p:Dictionary)->Array:
	if p.get("carrier")=="compound":
		var groups:Array=[]; var count:=0
		for i in range(p.split.size()):
			var variants:Array=[]
			for leaf in edits(P,P.Capability.compound_leaf(p,i)):
				var q:=p.duplicate(true)
				if leaf.has("vm"): q.split[i].vm=leaf.vm
				else: q.split[i].erase("vm")
				if leaf.has("reaction_interval"): q.split[i].reaction_interval=leaf.reaction_interval
				if leaf.get("structural",false):q.split[i].structural=true
				if leaf.has("delivery"): q.split[i].delivery=leaf.delivery
				else: q.split[i].erase("delivery")
				variants.append(q)
			if p.split[i].has("after"):
				var q:=p.duplicate(true); q.split[i].erase("after"); variants.push_front(q)
			groups.append(variants); count=maxi(count,variants.size())
		var out:Array=[]
		for j in range(count):
			for variants in groups:
				if j<variants.size(): out.append(variants[j])
		return out
	var out:Array=[]; var code:Array=p.get("vm",[])
	for i in range(mini(code.size(),6)):
		var q:=p.duplicate(true); q.vm.remove_at(i)
		if q.vm.is_empty(): q.erase("vm")
		out.append(q)
	# Select from actual primitive registry rather than named move recipes.
	for name in Ops.MOVEMENT:
		if name not in ["resume","untrack","track","velocity","turn","accelerate"]: continue
		var row:Dictionary={"op":name}
		for field in Ops.MOVEMENT[name]:
			var values:Array=Ops.MOVEMENT[name][field]; row[field]=values[values.size()/2]
		var q:=p.duplicate(true); q.vm=code.duplicate(true); q.vm.append(row); out.append(q)
	for name in ["contact_on","contact_off"]:
		var q:=p.duplicate(true); q.vm=code.duplicate(true); q.vm.append({"op":name}); out.append(q)
	# Backward requirement expansion: a declared effect's guard is an
	# unsatisfied prerequisite. Derive a timed contact window from it,
	# rather than inventing a species-specific move or a successful hit.
	for row in p.get("payload",[]):
		if not row.has("when"): continue
		for hold in [false,true]:
			var q:=p.duplicate(true); var before:Array=[{"op":"contact_off"}]; var after:Array=[{"op":"contact_on"}]
			if hold: before.append({"op":"anchor"}); after.push_front({"op":"resume"})
			before.append({"op":"await","when":row.when.duplicate(true),"timeout":12,"then":after,"else":[{"op":"contact_off"}]})
			q.vm=before+code.duplicate(true); out.append(q)
	if p.has("reaction_interval"):
		for delta in [-1,1]:
			var q:=p.duplicate(true); q.reaction_interval=clampi(int(p.reaction_interval)+delta,1,60); out.append(q)
	if p.get("delivery",{}).get("mode")=="pulse" and not p.delivery.get("detach",false):
		for delta in [-2,-1,1,2]:
			var q:=p.duplicate(true); q.delivery.start=clampi(int(p.delivery.start)+delta,1,60); out.append(q)
	return out
static func propose(w,a:Dictionary,P,records:Dictionary)->Dictionary:
	var g:=problem(w,a,P)
	if g.is_empty(): return {}
	var parent:Dictionary=a.skill_research.recipe; var baseline:=evaluate(w,a,P,parent,g)
	if baseline.reaches: return {} # current reach problem not reproduced
	var seen:Dictionary={P.recipe_key(parent):true}; var queue:Array=[{"recipe":parent,"depth":0,"priority":0.0}]; var best:Dictionary={}; var highest:float=baseline.score; var n:=0
	while not queue.is_empty() and n<MAX_EVALUATIONS:
		queue.sort_custom(func(x,y):return x.priority>y.priority)
		var node:Dictionary=queue.pop_front()
		if node.depth>=2: continue
		for raw in edits(P,node.recipe):
			var p:Dictionary=P.compile(raw); var key:String=P.recipe_key(p)
			if p.is_empty() or seen.has(key) or not P.knows(w,a,p): continue
			seen[key]=true; n+=1
			var result:=evaluate(w,a,P,p,g); var score:float=result.score-float(node.depth+1)*0.1
			if result.reaches and score>highest and not records.has(key): highest=score; best=p
			if node.depth==0: queue.append({"recipe":p,"depth":1,"priority":score})
			if n>=MAX_EVALUATIONS: break
	return {"recipe":best,"goal":g.goal,"evidence":g.evidence,"evaluations":n,"baseline":baseline,"prediction":evaluate(w,a,P,best,g)} if not best.is_empty() else {}
