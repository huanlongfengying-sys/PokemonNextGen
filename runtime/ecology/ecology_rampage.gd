extends RefCounted
## Explicit player aggression intent. Never fabricate a hostile hit or a
## friendly invitation. Existing combat owner pays, sweeps and settles.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const SENSE:=192.0
const ENGAGE:=112.0
const RESUME_ENERGY:=45.0
const RETRY_MINUTES:=5
const SAME_TARGET_MINUTES:=30
const SEARCH_STRIDE:=8
const SEARCH_DURATION:=60
static func fighting(a:Dictionary)->bool:
	return Profiles.mobile(a) and a.energy>=15 and a.hunger<85 and a.thirst<85 and a.sleep_pressure<95
static func toggle(w,uid:String,on:bool)->bool:
	if not w.animals.has(uid): return false
	var a:Dictionary=w.animals[uid]
	if on:
		if not w.realtime_combat_enabled or not Profiles.mobile(a) or not w.Realtime.supported(a): return false
		if w.rampage_ids.has(uid): return true
		w.rampage_ids[uid]={"last":"","retry":0,"target_retry":0,"recovering":false}
		w.event("rampage_toggled",uid,{"enabled":true})
	else:
		if w.rampage_ids.get(uid,{}).get("searching",false):Motor.cancel_navigation(a)
		w.rampage_ids.erase(uid)
		var id:String=w.duel_of(uid)
		if id!="" and w.duels[id].get("rampage","")==uid: w.Combat.finish(w,id,"interrupted")
		w.event("rampage_toggled",uid,{"enabled":false})
	return true
static func status(w,a:Dictionary)->String:
	var state:Dictionary=w.rampage_ids.get(a.uid,{})
	if state.is_empty():return "狂暴关闭"
	if w.duel_of(a.uid)!="":return "狂暴开启 · 战斗中（G 关闭）"
	if a.energy<25 or a.hunger>=45 or a.thirst>=60 or a.sleep_pressure>=80 or state.get("recovering",false):return "狂暴开启 · 恢复体力或补给后继续（G 关闭）"
	if a.has("rt_air") or a.has("rt_space") or a.attached!="":return "狂暴开启 · 等待合法落地（G 关闭）"
	return "狂暴开启 · 主动寻找敌人（G 关闭）"
static func may_engage(w,a:Dictionary)->bool:
	var state:Dictionary=w.rampage_ids.get(a.uid,{})
	if state.is_empty(): return false
	if not fighting(a) or a.energy<25.0 or a.hunger>=45 or a.thirst>=60 or a.sleep_pressure>=80:
		state.recovering=true
	if state.get("recovering",false):
		if a.energy<RESUME_ENERGY or a.hunger>=45 or a.thirst>=60 or a.sleep_pressure>=65 or Vitals.percent(a)<35: return false
		state.recovering=false
	return w.minute>=int(state.get("retry",0)) and w.Realtime.native_ready(a)
static func settled(w,s:Dictionary,result:String)->void:
	var state:Dictionary=w.rampage_ids.get(s.rampage,{})
	if state.is_empty(): return
	var a:Dictionary=w.animals[s.rampage]
	state.retry=w.minute+RETRY_MINUTES
	state.last=s.ids[1]
	state.target_retry=w.minute+SAME_TARGET_MINUTES
	if a.energy<RESUME_ENERGY or not fighting(a):
		state.recovering=true
	# Do not immediately re-enter friendly activities or ordinary sparring.
	for uid in s.ids:
		var b:Dictionary=w.animals[uid]
		b.spar_retry=maxi(int(b.get("spar_retry",0)),w.minute+SAME_TARGET_MINUTES)
static func on_ground(a:Dictionary)->bool:
	return a.attached=="" and not a.get("space_airborne",false) and not a.has("rt_air") and not a.has("rt_space") and not a.has("underground")
static func targetable(a:Dictionary)->bool:
	return a.alive and not a.is_egg and a.hp>0 and not a.has("containment")
static func ground_candidate(w,a:Dictionary,b:Dictionary)->bool:
	if a.uid==b.uid or not targetable(b) or w.duel_of(b.uid)!="" or not on_ground(b) or w.Defense.concealed(w,b): return false
	var p:=Motor.point3(w,a); var q:=Motor.point3(w,b)
	return p.distance_to(q)<=SENSE and w.Habitat.sight_clear(w,p+Vector3(0,0,8),q+Vector3(0,0,8))
static func target(w,a:Dictionary,state:Dictionary)->Dictionary:
	var out:Dictionary={}; var best:=INF
	var ids:Array=w.animals.keys(); ids.sort()
	for uid in ids:
		var b:Dictionary=w.animals[uid]
		if not ground_candidate(w,a,b) or (uid==state.last and w.minute<int(state.get("target_retry",0))): continue
		var score:=Motor.point(a).distance_to(Motor.point(b))
		# Prefer another encountered individual after a completed bout.
		if uid==state.last: score+=SENSE
		if score<best: best=score; out=b
	return out
static func begin(w,a:Dictionary,b:Dictionary)->bool:
	if not may_engage(w,a) or not ground_candidate(w,a,b) or (b.uid==w.rampage_ids[a.uid].last and w.minute<int(w.rampage_ids[a.uid].get("target_retry",0))) or not w.Defense.grounded(a) or w.duel_of(a.uid)!="" or not w.Combat.load_types(): return false
	if Motor.point(a).distance_to(Motor.point(b))>ENGAGE or not Motor.clear(w,a,Motor.point(a),Motor.point(a)) or not Motor.clear(w,b,Motor.point(b),Motor.point(b)): return false
	if not w.admit_combat([a.uid,b.uid],true):return false
	for p in [a,b]:
		Motor.cancel_walk(p)
		w.Social.cancel(w,p); w.Leisure.remove(w,p,"danger"); w.Courtship.cancel(w,p); w.Defense.clear(w,p,"rampage")
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var s:Dictionary={"id":id,"ids":[a.uid,b.uid],"slots":[a.cell.duplicate(),b.cell.duplicate()],"phase":"realtime","started":w.minute,"turn":0,"first":a.uid,"last_action":-1,"physical_spacing":true,"rampage":a.uid,"stages":{a.uid:{"def":0,"speed":0},b.uid:{"def":0,"speed":0}}}
	w.duels[id]=s; w.duel_members_valid=false; w.Realtime.begin(w,s)
	w.Realtime.face(a,Motor.point(b)-Motor.point(a))
	w.Realtime.face(b,Motor.point(a)-Motor.point(b))
	w.rampage_ids[a.uid].last=b.uid
	w.event("rampage_bout_started",a.uid,{"session":id,"target":b.uid})
	return true
static func step(w)->void:
	var ids:Array=w.rampage_ids.keys(); ids.sort()
	for uid in ids:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not a.alive:
			w.rampage_ids.erase(uid); continue
		if w.duel_of(uid)!="" or not may_engage(w,a):continue
		var state:Dictionary=w.rampage_ids[uid]
		# Explicit aggression supersedes optional ground travel, but not
		# carrying, committed medium transitions or urgent needs.
		if a.has("rt_walk") and not state.get("searching",false) and search_ready(a) and not a.has("material_carry") and not a.has("meat_carry") and not a.has("bird_carry") and not w.Tribes.on_duty(w,uid):
			Motor.cancel_walk(a);w.Social.cancel(w,a);w.Leisure.remove(w,a,"danger");w.Courtship.cancel(w,a);w.Defense.clear(w,a,"rampage");w.SpatialMotion.release(a)
		if not w.Defense.grounded(a) and not (state.get("searching",false) and a.has("rt_walk")):continue
		var b:=target(w,a,state)
		if not b.is_empty() and Motor.point(a).distance_to(Motor.point(b))<=ENGAGE:
			if state.get("searching",false) and a.has("rt_walk"):Motor.cancel_walk(a)
			if begin(w,a,b):
				state.erase("search_goal"); state.searching=false; continue
		# Throttle failed path searches, not the nearby contact check.
		if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"):continue
		var now:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
		if now<int(state.get("next_plan",0)):continue
		state.next_plan=now+60
		tick_actor(w,a)
# Region patrol uses terrain and a bounded route, not hidden enemy coordinates.
# Like a job giver, the search yields to real food, sleep and medical jobs.
static func search_ready(a:Dictionary)->bool:
	return a.hunger<45 and a.thirst<60 and a.energy>=RESUME_ENERGY and a.sleep_pressure<65 and Vitals.percent(a)>=65
static func search(w,a:Dictionary,state:Dictionary)->bool:
	if not search_ready(a) or a.has("rt_air") or a.has("rt_walk") or a.has("rt_space"): return false
	var here:Vector2i=w.pos(a.cell)
	var goal:Vector2i=w.pos(state.search_goal) if state.has("search_goal") else Vector2i(-1,-1)
	if not w.inside(goal) or w.distance(here,goal)<=1 or w.minute>=int(state.get("search_until",0)):
		var previous:Vector2i=goal
		var rotation:int=posmod(int(state.get("search_index",0))+hash(a.uid),4)
		var visits:Array=state.get("visited",[])
		visits.append(w.xy(here))
		if visits.size()>16: visits.pop_front()
		state.visited=visits
		goal=Vector2i(-1,-1)
		for j in range(4):
			var d:Vector2i=w.DIRS[(rotation+j)%4]
			for length in [SEARCH_STRIDE,SEARCH_STRIDE/2]:
				var q:=here+d*int(length)
				if not w.walkable(q) or q==previous or visits.any(func(v):return w.distance(w.pos(v),q)<3) or (not Profiles.flies(a) and w.route(here,q,false,w.ground_blockers(a.uid)).is_empty()): continue
				goal=q; state.search_index=int(state.get("search_index",0))+j+1; break
			if goal.x>=0: break
		if goal.x<0:
			state.visited=[]; state.search_index=int(state.get("search_index",0))+1; return false
		state.search_goal=w.xy(goal); state.search_until=w.minute+SEARCH_DURATION
		w.event("rampage_search_started",a.uid,{"goal":state.search_goal.duplicate()})
	w.Social.cancel(w,a); w.Leisure.remove(w,a,"danger"); w.Courtship.cancel(w,a)
	w.approach(a,{"id":"","goal":goal},"fly" if Profiles.flies(a) else "crawl")
	state.searching=a.has("rt_walk") or a.has("rt_space")
	return state.searching
static func tick_actor(w,a:Dictionary)->bool:
	if not may_engage(w,a):
		var pending:Dictionary=w.rampage_ids.get(a.uid,{})
		if pending.get("searching",false) and (a.hunger>=45 or a.thirst>=60 or a.energy<25):
			Motor.cancel_navigation(a); pending.searching=false
		return false
	if not w.Defense.grounded(a) and (not Profiles.flies(a) or a.has("rt_air") or a.has("rt_space") or a.has("rt_walk")): return false
	var state:Dictionary=w.rampage_ids[a.uid]
	var b:=target(w,a,state)
	if b.is_empty(): return search(w,a,state) if w.kanto_test_profile else false
	state.erase("search_goal"); state.searching=false
	if begin(w,a,b): return true
	var goal:=Vector2i(-1,-1); var best:=INF
	for d in w.DIRS:
		var q:Vector2i=w.pos(b.cell)+d
		if not w.walkable(q) or not w.SpatialMotion.landing_clear(w,a,q): continue
		var n:=Motor.point(a).distance_to(Vector2(q*32))
		if n<best: best=n; goal=q
	if goal.x<0: return false
	w.Social.cancel(w,a); w.Leisure.remove(w,a,"danger"); w.Courtship.cancel(w,a)
	w.approach(a,{"id":b.uid,"goal":goal},"fly" if Profiles.flies(a) else "crawl")
	state.searching=a.has("rt_walk") or a.has("rt_space")
	return state.searching
