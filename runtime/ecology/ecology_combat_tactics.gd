extends RefCounted
## Bounded spatial utility planning. Adapted selector commitment/interrupt
## semantics from local MIT Beehave and LimboAI; bounded forward verification
## principle from local Apache-2.0 GdPlanningAI. No duplicated movement owner.
const M=preload("res://runtime/ecology/ecology_motor.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
const MAX_PLAN_TICKS:=84
const MIN_PLAN_TICKS:=18
const SEARCH_RANGE:=192.0
static func enabled(w,s:Dictionary,a:Dictionary,m:Dictionary)->bool:
	return not s.has("defender") and not s.has("competition") and not s.has("predator") and not s.get("research_pair",false) and not w.Realtime.Program.chain_active(s,a) and not (a.has("skill_research") and not a.skill_research.get("equipped",false) and not a.has("battle_transform")) and not m.has("copied") and not m.has("trainer_order") and m.get("trainer_tactic","auto") in ["auto","attack"] and not w.Realtime.AirSkill.Water.submerged(a) and not M.Jump.active(a)
static func valid(s:Dictionary,m:Dictionary)->bool:
	if m.has("tactical_retry") and (not w_int(m.tactical_retry) or m.tactical_retry<0 or m.tactical_retry>s.rt.ticks+12): return false
	if m.has("tactical_memory"):
		var k:Variant=m.tactical_memory
		if not k is Dictionary or k.size()!=5 or k.get("target") not in s.ids or not M.valid_triple(k.get("point"),Coordinates.MAX_COORD) or not w_int(k.get("tick")) or k.tick<0 or k.tick>s.rt.ticks or not Vitals.bounded(k.get("reach"),0,SEARCH_RANGE*2) or not k.get("ranged") is bool: return false
	if not m.has("tactical_plan"): return true
	var p:Variant=m.tactical_plan
	if not p is Dictionary or p.size()!=6 or p.get("target") not in s.ids or p.get("action") not in ["move","hold"]: return false
	if not M.valid_triple(p.get("goal"),Coordinates.MAX_COORD) or not M.valid_triple(p.get("seen"),Coordinates.MAX_COORD): return false
	if not w_int(p.get("born")) or not w_int(p.get("until")): return false
	return p.born>=0 and p.born<=s.rt.ticks and p.until>=p.born and p.until<=p.born+MAX_PLAN_TICKS
static func w_int(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)==floorf(float(v))
static func attack_reach(w,a:Dictionary,b:Dictionary,p:Dictionary)->float:
	var rt=w.Realtime
	if p.get("carrier")=="compound":
		var reach:=0.0
		for i in range(p.split.size()):
			var leaf:Dictionary=rt.Program.Capability.compound_leaf(p,i)
			if rt.Program.decision_damage(w,a,b,leaf)<=0.0 and not rt.Program.Operations.decision_roles(w,rt.Program,leaf).any(func(role):return role in ["bind","status"]):continue
			reach=maxf(reach,attack_reach(w,a,b,leaf))
		return reach
	var move:String=p.get("base","TACKLE")
	var span:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
	var body:=maxf(span.x,span.y)
	if rt.Program.melee(move):
		# A 3D body diagonal is only a broad-phase upper bound, not the
		# useful range of a planar limb sweep. Measure the native sampled
		# swing and target contact box without moving either actor.
		if not p.has("vm") and not a.has("underground") and absf(M.point3(w,a).z-M.point3(w,b).z)<0.01:
			var dir:Vector2=(M.point(b)-M.point(a)).normalized()
			if dir.length_squared()>0.001:
				var extent:=Vector2(w.SpatialMotion.volume(b).x,w.SpatialMotion.volume(b).y)+Vector2.ONE*float(rt.Carrier.spec("line").width)
				var maximum:=0.0
				for i in range(rt.BodySkill.ACTIVE+1):
					var point:Vector2=rt.BodySkill.point(a,move,Vector2.ZERO,dir,float(i))
					var lo:=0.0;var hi:float=rt.BodySkill.reach(a,b,move)
					for axis in range(2):
						if absf(dir[axis])<0.000001:
							if absf(point[axis])>extent[axis]:hi=-1.0
						else:
							var x:float=(point[axis]-extent[axis])/dir[axis];var y:float=(point[axis]+extent[axis])/dir[axis]
							lo=maxf(lo,minf(x,y));hi=minf(hi,maxf(x,y))
					if lo<=hi:maximum=maxf(maximum,hi)
				if maximum>0.0:return maximum
		return rt.BodySkill.reach(a,b,move)
	if rt.Program.ranged(move): return float(rt.Carrier.spec(p.carrier).speed)*0.88
	if rt.Program.area(move): return rt.Area.radius(p)+body
	return body+float(rt.SKILLS.get(move,rt.SKILLS.TACKLE).launch_gap)
static func option(w,s:Dictionary,a:Dictionary,b:Dictionary)->Dictionary:
	var rt=w.Realtime
	var best:Dictionary={}; var merit:=-INF
	var choices:Array=a.battle_transform.recipes.duplicate() if a.has("battle_transform") else rt.Program.native_combat_choices(w,s,a).duplicate()
	for p in choices:
		var damage:float=rt.Program.decision_damage(w,a,b,p)
		if damage<=0.0: continue
		var reach:=attack_reach(w,a,b,p)
		var ready:bool=rt.Stamina.available(a,p.base,rt.Program.Energy.discount(w,a,p),p)
		var value:float=damage/maxf(60.0,float(rt.Program.Energy.battle_cost(w,a,p)))
		if not ready: value*=0.65
		if value>merit: merit=value; best={"recipe":p,"reach":reach,"ranged":rt.Program.ranged(p.base),"ready":ready and rt.Program.executable(w,s,a,p)}
	return best
static func face_vector(a:Dictionary)->Vector3:
	var d:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.DOWN)
	return Vector3(d.x,d.y,0)
# A small local snapshot of visible additional bodies and paid lanes.
# Candidate scores are evaluated against this snapshot, not global scans.
static func crowd_context(w,s:Dictionary,a:Dictionary,b:Dictionary)->Array:
	if not s.get("group",false) or s.ids.size()<3: return []
	var at:=M.point3(w,a);var out:Array=[]
	var hostile:Array=w.Realtime.Group.adjacency(s).get(a.uid,[])
	for uid in s.ids:
		if uid==a.uid or uid==b.uid or not w.Realtime.Group.available_target(w,s,uid):continue
		var other:Dictionary=w.animals[uid];var pos:=M.point3(w,other)
		if pos.distance_to(at)>112.0 or not w.Realtime.Cognition.visible(w,a,other):continue
		var motor:Dictionary=s.rt.motors[uid];var threat:bool=uid in hostile
		var axis:=Vector3.ZERO
		if threat and motor.phase=="dash" and not motor.attack.is_empty():
			axis=Vector3(float(motor.heading[0]),float(motor.heading[1]),0).normalized()
		var radius:float=clampf(w.SpatialMotion.volume(other).length()+w.SpatialMotion.volume(a).length()+8.0,10.0,48.0)
		out.append({"point":pos,"axis":axis,"radius":radius,"hostile":threat,"distance":pos.distance_to(at)})
	out.sort_custom(func(x,y):return x.distance<y.distance)
	return out.slice(0,8)
static func crowd_penalty(c:Dictionary,p:Vector3)->float:
	var cost:=0.0
	for h in c.get("crowd",[]):
		var rel:Vector3=p-h.point
		var radius:float=h.radius
		cost+=maxf(0.0,1.0-rel.length()/(radius*1.8))*(16.0 if h.hostile else 9.0)
		if h.hostile and h.axis.length_squared()>0.1:
			var along:float=rel.dot(h.axis)
			if along>=0.0 and along<=144.0:
				var side:float=(rel-h.axis*along).length()
				cost+=maxf(0.0,1.0-side/maxf(8.0,radius))*24.0
	return cost
static func context(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->Dictionary:
	var rt=w.Realtime
	var f:=M.point3(w,a); var t:Vector3=rt.Cognition.perceived_point(w,a,b)
	var optimized:bool=w.get_meta("exact_tactical_context",true)
	var own:Dictionary={} if optimized else option(w,s,a,b)
	var selected:Dictionary=rt.Program.selected(w,s,a)
	# The actual native selected recipe owns release. An unavailable move
	# can guide range positioning, but cannot be launched by this planner.
	var selected_power:float=rt.Program.attack_power(w,selected) if not selected.is_empty() else 40.0 if not rt.pp_entry(a,"TACKLE").is_empty() else 0.0
	if selected_power>0 and selected.is_empty(): selected=rt.Program.native_recipe(w,"TACKLE")
	if not selected.is_empty():
		var local_action:bool=rt.Program.recovery(selected.base) or rt.Program.boost(selected.base) or rt.Program.barrier(selected.base) or rt.Program.spatial_shift(selected.base)
		own={"recipe":selected,"reach":144.0 if local_action else attack_reach(w,a,b,selected),"ranged":rt.Program.ranged(selected.base),"ready":rt.Stamina.available(a,selected.base,rt.Program.Energy.discount(w,a,selected),selected) and rt.Program.executable(w,s,a,selected),"support":selected_power<=0.0}
	elif optimized:own=option(w,s,a,b)
	var span:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
	var body:=maxf(span.x,span.y)
	var foe:Dictionary=s.rt.motors[b.uid]
	var threat:Dictionary=m.get("threat",{})
	# Only the visible current pose/paid attack is used; no hidden enemy
	# move list or future decision is read.
	var observed:Dictionary=foe.get("attack",{}).get("program",{})
	var enemy_reach:=body+M.actor_speed(w,b,1.6)*0.38+12.0
	if not observed.is_empty() and rt.Program.attack_power(w,observed)>0:
		enemy_reach=attack_reach(w,b,a,observed)
	var enemy_ranged:bool=not observed.is_empty() and rt.Program.ranged(observed.base)
	var prior:Dictionary=m.get("tactical_memory",{})
	var now:int=s.rt.ticks
	if observed.is_empty() and prior.get("target")==b.uid and now-int(prior.get("tick",0))<=300 and float(prior.get("reach",0))>0:
		enemy_reach=float(prior.reach); enemy_ranged=prior.ranged
	m.tactical_memory={"target":b.uid,"point":M.pack3(t),"tick":now,"reach":clampf(enemy_reach,0,SEARCH_RANGE*2),"ranged":enemy_ranged}
	var cautious:=clampf(0.65-Traits.traits(a).courage+0.5*(1.0-Vitals.percent(a)/100.0)+0.25*(1.0-float(a.energy)/100.0),0.05,0.95)
	var reach:float=own.get("reach",body+12.0)
	var ranged:bool=own.get("ranged",false)
	var goal_gap:=clampf(maxf(reach*0.58,minf(enemy_reach+12.0,reach*0.82)),body+5.0,maxf(body+5.0,reach*0.86)) if ranged else maxf(body+1.0,reach*0.78)
	var risk:=clampf((1.0-Vitals.percent(a)/100.0)*0.65+(1.0-float(a.energy)/100.0)*0.30+(0.5-Traits.traits(a).courage)*0.25,0.0,1.0)
	var escape:bool=risk>0.77 and rt.open_fight(s)
	if escape: goal_gap=maxf(goal_gap,SEARCH_RANGE-12.0)
	var speed:=M.actor_speed(w,a,2.0 if not ranged and f.distance_to(t)>reach and not escape else 1.65)
	if s.get("airborne_combat",false) and Profiles.flies(a): speed=minf(M.COMBAT_MAX_PX,M.locomotion_speed(w,a,"flight_escape"))
	var v:=M.unpack3(foe.air_velocity) if s.get("airborne_combat",false) else Vector3(float(foe.velocity[0]),float(foe.velocity[1]),0)
	var window:bool=foe.phase=="recovery" or foe.phase=="dash" and not threat.is_empty() and not rt.Cognition.live(s,m)
	return {"at":f,"target":t,"predicted":t+v.limit_length(M.COMBAT_MAX_PX)*0.30,"forward":face_vector(b),"own":own,"ready":own.get("ready",false) and not selected.is_empty(),"range":reach,"ideal":goal_gap,"body":body,"enemy_reach":enemy_reach,"enemy_ranged":enemy_ranged,"caution":cautious,"speed":speed,"window":window,"escape":escape,"crowd":crowd_context(w,s,a,b),"threat":threat if rt.Cognition.live(s,m) else {},"foe_phase":foe.phase}
static func score(w,a:Dictionary,b:Dictionary,c:Dictionary,p:Vector3)->float:
	var dist:float=p.distance_to(c.predicted)
	var error:float=absf(dist-float(c.ideal))
	var ranged:bool=c.own.get("ranged",false)
	var flank:float= -c.forward.dot((p-c.target).normalized())
	var safety:=clampf((dist-float(c.enemy_reach))/maxf(12.0,float(c.enemy_reach)), -1.0,1.0)
	var clear:bool=w.Habitat.sight_clear(w,p+Vector3(0,0,8),c.target+Vector3(0,0,8)) if not a.has("underground") else true
	var lane:=0.0
	if not c.threat.is_empty():
		var axis:=M.unpack3(c.threat.heading).normalized(); var rel:=p-M.unpack3(c.threat.origin)
		var perpendicular:=rel-axis*maxf(0.0,rel.dot(axis))
		lane=clampf(perpendicular.length()/maxf(6.0,float(c.body)),0.0,2.0)
	var gap_weight:=1.5 if c.escape else 0.95 if ranged else 1.25
	var value:float=-error*gap_weight + flank*(4.0+float(c.caution)*9.0) + safety*(20.0 if ranged else 5.0)*float(c.caution)+lane*10.0*float(c.caution)
	if not clear: value+=8.0*float(c.caution) if c.enemy_ranged and not c.window else -16.0
	if dist<=float(c.range) and clear and c.ready and not c.escape: value+=8.0
	return value-crowd_penalty(c,p)
static func plan(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,normal:String)->Dictionary:
	if not enabled(w,s,a,m) or normal!="attack":
		m.erase("tactical_plan"); m.erase("tactical_retry"); return {}
	var rt=w.Realtime
	var now:int=s.rt.ticks; var at:=M.point3(w,a)
	var old:Dictionary=m.get("tactical_plan",{})
	if old.is_empty() and now<int(m.get("tactical_retry",0)): return {}
	if not old.is_empty() and old.target==b.uid and now<old.until and (old.action=="hold" or at.distance_to(M.unpack3(old.goal))>2.0) and now%6!=0: return old
	var seen:bool=rt.Cognition.visible(w,a,b)
	if not seen:
		# Reacquire by normal visual search; a short committed movement may
		# continue toward the last observed point, never a hidden new pose.
		if not old.is_empty() and old.target==b.uid and now<old.until and old.action=="move" and at.distance_to(M.unpack3(old.goal))>2.0: return old
		var memory:Dictionary=m.get("tactical_memory",{})
		if memory.get("target")==b.uid and now-int(memory.tick)<=180 and now%6==0:
			var remembered:=M.unpack3(memory.point)
			var toward:Vector3=(remembered-at).normalized()
			if not Profiles.flies(a): toward.z=0.0; toward=toward.normalized()
			var side:=Vector3(-toward.y,toward.x,0).normalized()
			var step:=clampf(M.actor_speed(w,a,1.65)*0.65,4.0,32.0)
			for d in [toward,(toward+side).normalized(),(toward-side).normalized(),side,-side]:
				var q:Vector3=at+d*step
				if d.length()<0.1 or q.z<0 or q.z>244 or not M.clear3(w,a,at,q): continue
				if q.distance_to(remembered)>SEARCH_RANGE-6: continue
				var p:Dictionary={"target":b.uid,"action":"move","goal":M.pack3(q),"seen":memory.point.duplicate(),"born":now,"until":now+30}
				m.tactical_plan=p; return p
		m.erase("tactical_plan"); m.tactical_retry=now+6; return {}
	var target:Vector3=rt.Cognition.perceived_point(w,a,b)
	if not old.is_empty() and old.target==b.uid and now<old.until and (old.action=="hold" or at.distance_to(M.unpack3(old.goal))>2.0) and target.distance_to(M.unpack3(old.seen))<maxf(12.0,at.distance_to(target)*0.25):
		var foe:Dictionary=s.rt.motors[b.uid]
		# A recovery opportunity can interrupt a movement commitment once
		# the minimum action duration has actually elapsed.
		if now-int(old.born)<MIN_PLAN_TICKS:return old
		# Once committed minimum motion completes, reassess the actual
		# shot window even if the pursuer is not recovering. Otherwise
		# equal-speed opponents kite indefinitely without releasing.
		if foe.phase!="recovery" and now%6!=0:return old
	var c:=context(w,s,a,b,m)
	if c.own.is_empty() or c.speed<1.0:
		m.erase("tactical_plan"); m.tactical_retry=now+12; return {}
	var dist:=at.distance_to(target)
	var ranged:bool=c.own.get("ranged",false)
	var in_range:bool=dist<=float(c.range)
	# A local limb fighter in recovery can circle a nearby opponent to
	# change its exposure while retaining contact distance. Select a real
	# swept path along the contact ring, never a species-specific motion.
	if m.phase=="recovery" and not ranged and not c.escape and not c.enemy_ranged and dist>1.0 and dist<=float(c.range)+6.0 and at.z==target.z:
		var radial:=at-target
		var angle:=clampf(float(c.speed)*0.65/dist,0.12,0.50)
		var best:=at;var merit:=-INF
		for sign_value in [-1.0,1.0]:
			var q:=target+radial.rotated(Vector3.BACK,angle*sign_value)
			if not M.clear3(w,a,at,q):continue
			var exposure:float=-c.forward.dot((q-target).normalized())-crowd_penalty(c,q)*0.08
			if exposure>merit:best=q;merit=exposure
		if best!=at:
			var p:Dictionary={"target":b.uid,"action":"move","goal":M.pack3(best),"seen":M.pack3(target),"born":now,"until":now+MIN_PLAN_TICKS}
			m.tactical_plan=p;return p
	# Use a real release window instead of continually postponing a strike.
	var safe_fire:bool=ranged and dist>=maxf(float(c.body)+8.0,minf(float(c.ideal)-8.0,float(c.enemy_reach)*0.80)) and c.threat.is_empty()
	if m.phase=="ready" and c.ready and in_range and (c.window or safe_fire or c.own.get("support",false) and c.threat.is_empty()) and not c.escape and crowd_penalty(c,at)<15.0 and (not ranged or dist>=float(c.body)+3.0):
		m.erase("tactical_plan"); m.tactical_retry=now+6; return {}
	var front:= (target-at).normalized()
	if not Profiles.flies(a): front.z=0.0; front=front.normalized()
	if front.length()<0.1: front=Vector3.RIGHT
	var side:=Vector3(-front.y,front.x,0).normalized()
	if side.length()<0.1: side=Vector3.RIGHT
	var horizon:=lerpf(0.75,1.25,Traits.contest(a,"smart"))
	var stride:=clampf(float(c.speed)*horizon,4.0,64.0)
	var best:=at; var base:=score(w,a,b,c,at); var best_score:=base
	var ranked:Array=[]
	var dirs:Array[Vector3]=[front,-front,side,-side,(front+side).normalized(),(front-side).normalized(),(-front+side).normalized(),(-front-side).normalized()]
	if s.get("airborne_combat",false) and Profiles.flies(a):
		dirs.append_array([Vector3.BACK,Vector3.FORWARD,(front+Vector3.BACK).normalized(),(front+Vector3.FORWARD).normalized()])
	for d in dirs:
		# Sample the full horizon and the distance necessary to reach the
		# preferred band. A legal long move can still overshoot a melee window.
		var along:float=d.dot((c.predicted-at).normalized())
		var band_delta:float=at.distance_to(c.predicted)-float(c.ideal)
		var short:=clampf(absf(band_delta),4.0,stride)
		for length in [stride,short]:
			var q:Vector3=at+d*length
			if q.z<0 or q.z>244 or q.distance_to(target)>SEARCH_RANGE-6: continue
			if not ranged and not c.escape and not in_range and along<=0.0 and c.threat.is_empty(): continue
			var value:=score(w,a,b,c,q)-at.distance_to(q)*0.10
			if value>base: ranked.append({"goal":q,"score":value,"order":ranked.size()})
	# Exact same maximum-utility selection, but perform expensive swept
	# collision only on candidates that can beat the current position.
	ranked.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.order<y.order)
	for candidate in ranked:
		if M.clear3(w,a,at,candidate.goal):
			best=candidate.goal;best_score=candidate.score;break
	var gain:=best_score-base
	var pressured:bool=(ranged or c.escape) and dist<float(c.ideal)-8.0
	var useful:bool=not in_range or not c.ready or pressured or not c.threat.is_empty() and gain>8.0 or crowd_penalty(c,at)>15.0 and crowd_penalty(c,best)<crowd_penalty(c,at)-5.0
	if best!=at and useful and gain> (2.0 if not in_range or pressured else 4.0):
		var duration:=clampi(ceili(at.distance_to(best)/maxf(1.0,float(c.speed))*M.HZ)+6,MIN_PLAN_TICKS,MAX_PLAN_TICKS)
		var p:Dictionary={"target":b.uid,"action":"move","goal":M.pack3(best),"seen":M.pack3(target),"born":now,"until":now+duration}
		m.tactical_plan=p
		w.event("combat_tactical_plan",a.uid,{"session":s.id,"tick":now,"target":b.uid,"from":M.pack3(at),"goal":p.goal.duplicate(),"until":p.until,"range":snappedf(float(c.range),0.000001),"ideal":snappedf(float(c.ideal),0.000001),"gain":snappedf(gain,0.000001)})
		return p
	if not ranged and c.ready and not in_range and dist<=float(c.range)+12.0 and at.distance_to(c.predicted)<float(c.range) and c.threat.is_empty():
		# Let an approaching opponent enter the strike envelope rather than
		# wasting the last few pixels of approach and exposing the body.
		var p:Dictionary={"target":b.uid,"action":"hold","goal":M.pack3(at),"seen":M.pack3(target),"born":now,"until":now+MIN_PLAN_TICKS}
		m.tactical_plan=p
		w.event("combat_tactical_wait",a.uid,{"session":s.id,"tick":now,"target":b.uid,"until":p.until})
		return p
	m.erase("tactical_plan"); m.tactical_retry=now+12
	return {}
static func velocity(w,s:Dictionary,a:Dictionary,p:Dictionary,elapsed:float=M.DT)->Vector3:
	if p.action=="hold": return Vector3.ZERO
	var at:=M.point3(w,a)
	var delta:=M.unpack3(p.goal)-at
	var multiplier:=1.65
	if w.animals.has(p.target):
		var b:Dictionary=w.animals[p.target]
		var recipe:Dictionary=w.Realtime.Program.selected(w,s,a)
		if recipe.is_empty() and not w.Realtime.pp_entry(a,"TACKLE").is_empty():recipe=w.Realtime.Program.native_recipe(w,"TACKLE")
		if not recipe.is_empty() and w.Realtime.Program.attack_power(w,recipe)>0 and not w.Realtime.Program.ranged(recipe.base) and delta.dot(M.point3(w,b)-at)>0.0 and Vitals.percent(a)>25.0:
			multiplier=2.0
	var speed:=M.actor_speed(w,a,multiplier)
	if s.get("airborne_combat",false) and Profiles.flies(a): speed=minf(M.COMBAT_MAX_PX,M.locomotion_speed(w,a,"flight_escape"))
	return delta.limit_length(speed*elapsed)/elapsed

# Only the existing motor may change physical position. This step consumes
# the ordinary motion-energy path, applies inertia and never grants evasion.
static func drive_ground(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,p:Dictionary,elapsed:float=M.DT)->bool:
	if p.is_empty(): return false
	var rt=w.Realtime
	var v3:=velocity(w,s,a,p,elapsed)
	var desired:Vector2=Vector2(v3.x,v3.y)*rt.slow(s,m)*rt.speed_boost(s,m)
	var before:=M.point(a)
	var was_visible:bool=rt.Cognition.visible(w,a,b)
	var v:=M.accelerate(a,M.unpack(m.velocity),desired,elapsed)
	var remaining:=M.unpack3(p.goal)-M.point3(w,a)
	if p.action=="move": v=v.limit_length(remaining.length()/elapsed)
	if v.length()>0.01 and not M.move(w,a,before+v*elapsed,false,true,-1.0,[],elapsed):
		m.velocity=[0.0,0.0]; m.erase("tactical_plan"); m.tactical_retry=s.rt.ticks+6
		return false
	m.velocity=M.pack(v)
	if was_visible: rt.face(a,M.point(b)-M.point(a))
	elif v.length()>0.01: rt.face(a,v)
	a.activity="crawl" if v.length()>0.1 else "game_ready"
	return true
