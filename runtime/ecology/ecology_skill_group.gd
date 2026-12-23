extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## A bounded group spar uses the same world.duels owner and RT motors.
## All participants must independently be eligible and mutually willing.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Area=preload("res://runtime/ecology/ecology_skill_area.gd")
const Registry=preload("res://runtime/ecology/ecology_skill_registry.gd")
# Open ground encounters use a contact graph, not an arbitrary roster size.
static func size_valid(n:int,hostile:bool)->bool:
	return n>=2 if hostile else n in [3,4]
static func live_member(w,a:Dictionary)->bool:
	if w.get_meta("human_hostile_uid","")==a.uid:return false
	return Profiles_mobile(w,a) and not w.Birds.dependent(a) and not w.Realtime.AirSkill.Water.submerged(a) and w.Defense.grounded(a) and not a.has("underground") and a.energy>=5 and w.Realtime.supported(a)
static func Profiles_mobile(w,a:Dictionary)->bool:
	return w.Profiles.mobile(a) and not a.has("containment")
static func mergeable(s:Dictionary)->bool:
	return s.get("group",false) and s.get("hostile",false) and s.phase=="realtime" and s.rt.ending=="" and not ecological_contest(s) and not s.has("pack_prey")
static func ecological_contest(s:Dictionary)->bool:
	return s.get("conflict_edges",[]).any(func(e):return e.has("contest"))
static func bridge_possible(w,a:Dictionary,b:Dictionary)->bool:
	if not live_member(w,a) or not live_member(w,b) or a.uid==b.uid or (a.get("trainer_id","")!="" and a.get("trainer_id","")==b.get("trainer_id","")): return false
	var x:String=w.duel_of(a.uid); var y:String=w.duel_of(b.uid)
	if x=="" and y=="": return false
	if x=="" and y!="" and w.duels[y].get("pack_prey","")==b.uid:return w.Combat.pack_join_possible(w,a,b)
	if x=="" and y!="" and ecological_contest(w.duels[y]):
		var war:Dictionary=w.duels[y]
		return not w.Competition.support_edges(w,war,a,w.Competition.support_side(w,war,b.uid)).is_empty()
	if x!="" and (not mergeable(w.duels[x]) or w.duels[x].rt.get("retired",{}).has(a.uid)): return false
	if y!="" and (not mergeable(w.duels[y]) or w.duels[y].rt.get("retired",{}).has(b.uid)): return false
	if x==y and opposing(w.duels[x],a.uid,b.uid): return false
	return w.Realtime.connected_pair(w,a,b)
static func edge_key(e:Dictionary)->String:
	var pair:Array=[e.source,e.target]; pair.sort()
	return pair[0]+"|"+pair[1]
static func request(w,a:Dictionary,b:Dictionary,edge:Dictionary)->bool:
	if not bridge_possible(w,a,b) or edge.get("source")!=a.uid or edge.get("target")!=b.uid: return false
	return queue_admitted(w,edge)
static func queue_admitted(w,edge:Dictionary)->bool:
	if w.field_requests.any(func(q):return edge_key(q.edge)==edge_key(edge)): return true
	w.field_requests.append({"edge":edge.duplicate(true),"minute":w.minute})
	return true
static func request_trainer(w,a:Dictionary,b:Dictionary,id:String)->bool:
	if a.get("trainer_id","")!=id or not w.trainers.has(id) or not bridge_possible(w,a,b): return false
	var edge:Dictionary={"source":a.uid,"target":b.uid,"intent":id}
	w.event("field_engagement_intent",a.uid,{"edge":edge.duplicate(true)})
	return request(w,a,b,edge)
static func edge_shape(e:Variant,ids:Array)->bool:
	return e is Dictionary and e.size()==3 and e.get("source") in ids and e.get("target") in ids and e.source!=e.target and ((e.has("hit") and Stamina.integer(e.hit) and e.hit>=1) or (e.has("intent") and e.intent is String and not e.intent.is_empty()) or e.get("self_intent",false)==true or (e.has("contest") and e.contest is String and e.contest.begins_with("spar:")))
static func contest_evidence(events:Array,e:Dictionary)->bool:
	for i in range(events.size()-1,-1,-1):
		var row:Dictionary=events[i]
		if row.kind!="tribe_conflict_intent" or row.data.get("session")!=e.get("contest"):continue
		var d:Dictionary=row.data
		if not d.get("sides") is Array or d.sides.size()!=2 or not d.sides.all(func(x):return x is Array and x.size() in [2,3]) or not d.get("edges") is Array or e not in d.edges:return false
		if not d.get("tribes") is Array or d.tribes.size()!=2 or d.tribes[0]==d.tribes[1] or not d.tribes.all(func(x):return x is String and x.begins_with("tribe:")):return false
		var ids:Array=d.sides[0]+d.sides[1]
		if row.uid!=d.sides[0][0] or not d.edges.all(func(x):return edge_shape(x,ids) and x.get("contest")==d.session and x.source in d.sides[0] and x.target in d.sides[1]) or not connected(ids,d.edges):return false
		if not d.get("claim") is Dictionary or d.claim.get("kind") not in ["resource","territory"] or not d.claim.get("center") is Array or d.claim.center.size()!=2 or not Stamina.integer(d.get("warning_minute")) or d.warning_minute>=row.minute or row.minute-d.warning_minute>30:return false
		# Old bounded history may have expired the original warning.
		if not events.is_empty() and int(events[0].minute)>int(d.warning_minute):return true
		for j in range(i-1,-1,-1):
			var prior:Dictionary=events[j]
			if prior.minute<d.warning_minute:break
			if prior.minute==d.warning_minute and prior.kind=="competition_warning" and prior.uid==row.uid and prior.data.get("other")==d.sides[1][0] and prior.data.get("kind")==d.claim.kind and prior.data.get("resource")==d.claim.resource and prior.data.get("center")==d.claim.center:return true
		return false
	return false
static func evidence_exists(events:Array,e:Dictionary)->bool:
	if e.has("contest"):return contest_evidence(events,e)
	if e.get("self_intent",false):return events.any(func(row):return row.kind=="actor_engagement_intent" and row.uid==e.source and row.data.get("edge")==e)
	return events.any(func(row):return (row.kind=="hit" and e.has("hit") and row.uid==e.target and row.data.get("attacker")==e.source and row.data.get("serial")==e.hit and row.data.get("hostile",false) and row.data.get("session","")=="") or (row.kind=="field_engagement_intent" and e.has("intent") and row.uid==e.source and row.data.get("edge")==e))
static func valid_requests(rows:Variant,actors:Dictionary,events:Array,now:int,trainers:Dictionary)->bool:
	if not rows is Array or rows.size()>actors.size()*actors.size(): return false
	var seen:Dictionary={}
	for q in rows:
		if not q is Dictionary or q.size()!=2 or not Stamina.integer(q.get("minute")) or q.minute<0 or q.minute>now or not edge_shape(q.get("edge"),actors.keys()): return false
		var e:Dictionary=q.edge; var k:=edge_key(e)
		if e.has("contest"):return false
		if seen.has(k) or not evidence_exists(events,e) or (e.has("intent") and (not trainers.has(e.intent) or actors[e.source].get("trainer_id","")!=e.intent)): return false
		seen[k]=true
	return true
static func quiet(s:Dictionary)->bool:
	return s.rt.get("fields",{}).is_empty() and s.rt.get("conditions",{}).is_empty() and not s.rt.has("grip") and s.rt.motors.values().all(func(m):return m.attack.is_empty() and m.stun==0 and m.phase!="windup" and int(m.get("net_until",0))<=int(s.rt.ticks) and not preload("res://runtime/ecology/ecology_skill_secondary.gd").live(s,m) and not preload("res://runtime/ecology/ecology_skill_boost.gd").active(s,m))
static func paused(w,s:Dictionary)->bool:
	if s.has("pack_prey") or ecological_contest(s):return not w.field_requests.is_empty() and w.field_requests.any(func(q):return q.edge.target in s.ids and q.edge.source not in s.ids)
	if not mergeable(s): return false
	return needs_detach(s) or w.field_requests.any(func(q):return q.edge.source in s.ids or q.edge.target in s.ids)
static func components(ids:Array,edges:Array)->Array:
	var pending:=ids.duplicate(); var out:Array=[]
	while not pending.is_empty():
		var part:Array=[pending.pop_front()]
		for i in range(ids.size()):
			var prior:=part.size()
			for e in edges:
				if e.source in part and e.target in pending: part.append(e.target); pending.erase(e.target)
				elif e.target in part and e.source in pending: part.append(e.source); pending.erase(e.source)
			if part.size()==prior: break
		out.append(part)
	return out
static func withdraw_member(w,s:Dictionary,uid:String,forced:bool=false)->bool:
	if not mergeable(s) or uid not in s.ids or w.animals[uid].hp<=0: return false
	if s.rt.get("retired",{}).has(uid): return true
	var a:Dictionary=w.animals[uid];var m:Dictionary=s.rt.motors[uid]
	if not w.Defense.grounded(a) or not forced and (m.stun>0 or w.Realtime.Secondary.escape_locked(w,s,uid)):return false
	if not m.attack.is_empty():w.Realtime.resolve(w,s,a,w.animals[opponent(s,uid)],m,"interrupted")
	if not s.rt.has("retired"):s.rt.retired={}
	s.rt.retired[uid]="withdrawn";m.phase="ready";m.age=0;m.velocity=[0.0,0.0]
	w.Realtime.Command.cancel_pending(w,s,uid,"withdrawn")
	for key in ["threat","auditory","tactical_plan","tactical_retry","tactical_memory"]:m.erase(key)
	a.activity="rest"
	w.event("field_combat_retired",uid,{"session":s.id,"reason":"withdrawn","tick":s.rt.ticks})
	w.Realtime.Program.AbilityEffects.resume_entries(w,s)
	return true
static func needs_detach(s:Dictionary)->bool:
	return s.rt.get("retired",{}).values().any(func(reason):return reason in ["withdrawn","exhausted"])
static func detach_ready(w)->void:
	for sid in w.duels.keys():
		if not w.duels.has(sid): continue
		var s:Dictionary=w.duels[sid]
		if not mergeable(s) or not needs_detach(s) or not quiet(s): continue
		var ids:Array=s.ids.filter(func(uid):return not s.rt.get("retired",{}).has(uid) and live_member(w,w.animals[uid]))
		var edges:Array=s.conflict_edges.filter(func(e):return e.source in ids and e.target in ids)
		var parts:=components(ids,edges)
		if ids.any(func(uid):return not Motor.clear(w,w.animals[uid],Motor.point(w.animals[uid]),Motor.point(w.animals[uid]))): continue
		var tactics:Dictionary={}
		for uid in ids:
			if s.rt.motors[uid].has("trainer_tactic"): tactics[uid]=s.rt.motors[uid].trainer_tactic
		var leaving:Array=s.ids.filter(func(uid):return uid not in ids)
		# An old save may already exceed the new admission budget. Let its
		# existing battles drain; never tear down a session that cannot resume.
		var retained:=0
		for part in parts:
			if part.size()>=2:retained+=part.size()
		if w.work_limits_enabled() and w.work_combat_count()-s.ids.size()+retained>w.WORK_COMBAT_LIMIT:continue
		var forms:Dictionary={}
		w.Realtime.TransformSkill.SpecialBattle.carry(s,forms)
		w.Combat.finish(w,sid,"interrupted")
		for part in parts:
			if part.size()<2: continue
			var sub:Array=edges.filter(func(e):return e.source in part and e.target in part)
			if not start(w,part,true,sub,[sid]): push_error("Field separation admission failed"); continue
			var successor:String=w.duel_of(part[0])
			w.Realtime.TransformSkill.SpecialBattle.relink(w,w.duels[successor],forms)
			for uid in part:
				if tactics.has(uid): w.duels[successor].rt.motors[uid].trainer_tactic=tactics[uid]
		for uid in leaving:
			w.event("field_combat_detached",uid,{"previous":sid,"reason":s.rt.get("retired",{}).get(uid,"unavailable")})
static func check_isolation(w,s:Dictionary,links:Dictionary={})->void:
	if not mergeable(s) or int(s.rt.ticks)%6!=0: return
	var times:Dictionary=s.rt.get("isolation",{})
	var withdrew:=false
	if links.is_empty(): links=adjacency(s)
	for uid in s.ids:
		if s.rt.get("retired",{}).has(uid): times.erase(uid); continue
		var a:Dictionary=w.animals[uid]; var m:Dictionary=s.rt.motors[uid]
		var contact:=false
		for other in links[uid]:
			if not available_target(w,s,other): continue
			if w.Realtime.connected_pair(w,a,w.animals[other]): contact=true; break
		if contact or w.Realtime.Secondary.escape_locked(w,s,uid): times.erase(uid); continue
		if not times.has(uid): times[uid]=int(s.rt.ticks)
		if int(s.rt.ticks)-int(times[uid])<w.Realtime.LOST_CONTACT_TICKS or not m.attack.is_empty() or m.stun>0 or m.phase=="windup": continue
		if not s.rt.has("retired"): s.rt.retired={}
		s.rt.retired[uid]="withdrawn"; m.phase="ready"; m.age=0; m.velocity=[0.0,0.0]
		withdrew=true
		w.Realtime.Command.cancel_pending(w,s,uid,"withdrawn");m.erase("threat"); m.erase("auditory")
		times.erase(uid); a.activity="rest"
		w.event("field_combat_retired",uid,{"session":s.id,"reason":"withdrawn","tick":s.rt.ticks})
	if times.is_empty(): s.rt.erase("isolation")
	else: s.rt.isolation=times
	if withdrew:w.Realtime.Program.AbilityEffects.resume_entries(w,s)
# Append one independently admitted body at a quiet boundary. Existing
# actors keep their motor state, battle clock, HP, energy and paid history.
static func append_member(w,s:Dictionary,actor:Dictionary,edges:Array)->bool:
	if edges.is_empty() or not quiet(s) or s.rt.ending!="" or not live_member(w,actor) or w.duel_of(actor.uid)!="" or not Motor.clear(w,actor,Motor.point(actor),Motor.point(actor)):return false
	if not w.admit_combat(s.ids+[actor.uid],true):return false
	if not edges.all(func(e):return e.source==actor.uid and e.target in s.ids and edge_shape(e,s.ids+[actor.uid]) and evidence_exists(w.events,e)):return false
	w.Social.cancel(w,actor);w.Leisure.remove(w,actor,"danger");w.Courtship.cancel(w,actor);w.Defense.clear(w,actor,"group_conflict")
	s.ids.append(actor.uid);s.slots.append(actor.cell.duplicate());s.stages[actor.uid]={"def":0,"speed":0}
	s.conflict_edges.append_array(edges.duplicate(true));w.duel_members_valid=false
	Stamina.ensure(actor);s.rt.motors[actor.uid]=w.Realtime.motor_state()
	s.rt.motors[actor.uid].opponent=nearest(w,s,actor.uid);actor.activity="game_ready"
	w.Realtime.Program.AbilityEffects.enter(w,s,actor)
	return true
static func reconcile(w)->void:
	detach_ready(w)
	w.Trainer.pump_recalls(w)
	if w.field_requests.is_empty(): return
	var q:Dictionary=w.field_requests[0]; var e:Dictionary=q.edge
	var a:Dictionary=w.animals.get(e.source,{}); var b:Dictionary=w.animals.get(e.target,{})
	if a.is_empty() or b.is_empty():
		w.field_requests.pop_front();return
	var target_session:Dictionary=w.duels.get(w.duel_of(b.uid),{})
	if target_session.get("pack_prey","")==b.uid:
		# Do not repeat the expensive native admission/utility check on
		# every physics frame while already-paid projectiles are settling.
		if target_session.rt.ending!="" or not a.alive or a.hp<=0 or not e.get("self_intent",false):
			w.field_requests.pop_front();return
		if not quiet(target_session):return
		if evidence_exists(w.events,e) and w.Combat.pack_join_possible(w,a,b) and append_member(w,target_session,a,[e]):
			w.Birds.join_claim(w,a,b,w.Birds.raid_center(w.animals[target_session.ids[0]]))
			w.event("group_member_joined",a.uid,{"session":target_session.id,"side":-1,"edges":[e]})
		w.field_requests.pop_front();return
	if ecological_contest(target_session):
		if target_session.rt.ending!="" or not a.alive or a.hp<=0 or not e.get("self_intent",false):w.field_requests.pop_front();return
		if not quiet(target_session):return
		var side:int=w.Competition.support_side(w,target_session,b.uid)
		var edges:Array=w.Competition.support_edges(w,target_session,a,side)
		if not edges.is_empty() and evidence_exists(w.events,e) and e in edges:
			for edge in edges:
				if edge!=e:w.event("actor_engagement_intent",a.uid,{"edge":edge,"reason":"tribe_support"})
			if append_member(w,target_session,a,edges):w.event("group_member_joined",a.uid,{"session":target_session.id,"side":side,"edges":edges})
		w.field_requests.pop_front();return
	if not evidence_exists(w.events,e) or not bridge_possible(w,a,b):
		w.field_requests.pop_front();return
	var parents:Array=[]
	for actor in [a,b]:
		var sid:String=w.duel_of(actor.uid)
		if sid!="" and sid not in parents: parents.append(sid)
	if parents.any(func(id):return not quiet(w.duels[id])): return
	var ids:Array=[]; var edges:Array=[]; var seen:Dictionary={}
	for sid in parents:
		var s:Dictionary=w.duels[sid]
		for uid in s.ids:
			if uid not in ids and not s.rt.get("retired",{}).has(uid) and live_member(w,w.animals[uid]): ids.append(uid)
		for old in s.conflict_edges:
			if not seen.has(edge_key(old)): edges.append(old.duplicate(true)); seen[edge_key(old)]=true
	for actor in [a,b]:
		if actor.uid not in ids: ids.append(actor.uid)
	if not seen.has(edge_key(e)): edges.append(e.duplicate(true))
	edges=edges.filter(func(row):return row.source in ids and row.target in ids)
	# Keep every actor with a living opposing edge. A retired actor is never
	# teleported or silently returned to combat by a topology change.
	ids=ids.filter(func(uid):return edges.any(func(row):return uid in [row.source,row.target]))
	if not size_valid(ids.size(),true) or not connected(ids,edges) or ids.any(func(uid):return not Motor.clear(w,w.animals[uid],Motor.point(w.animals[uid]),Motor.point(w.animals[uid]))):
		w.field_requests.pop_front(); return
	# Keep existing paid sessions intact while the new group is over budget.
	if not w.admit_combat(ids,true):return
	var tactics:Dictionary={}
	var forms:Dictionary={}
	for sid in parents:
		var s:Dictionary=w.duels[sid]
		w.Realtime.TransformSkill.SpecialBattle.carry(s,forms)
		for uid in s.ids:
			if s.rt.motors[uid].has("trainer_tactic"): tactics[uid]=s.rt.motors[uid].trainer_tactic
		# Existing paid actions have all settled. Do not award a victory or
		# clear physical state simply because another participant arrived.
		w.Combat.finish(w,sid,"interrupted")
	w.field_requests.pop_front()
	if not start(w,ids,true,edges,parents):
		push_error("Hostile topology handoff failed admission"); return
	var successor:String=w.duel_of(a.uid)
	w.Realtime.TransformSkill.SpecialBattle.relink(w,w.duels[successor],forms)
	for uid in tactics:
		if uid in ids: w.duels[successor].rt.motors[uid].trainer_tactic=tactics[uid]
	w.event("field_combat_regrouped",a.uid,{"session":successor,"parents":parents,"participants":ids.duplicate(),"edge":e.duplicate(true)})
static func clear_contact(w,a:Dictionary,b:Dictionary)->bool:
	var f:=Motor.point(a); var t:=Motor.point(b)
	var n:=Motor.contact_fraction(a,b,f,t)
	if n<0.0: return false
	var end:=f.lerp(t,n)
	# The physical envelope AND visual projection must both admit contact.
	return Motor.clear(w,a,f,end)
static func flank_velocity(w,a:Dictionary,b:Dictionary,desired:Vector2)->Vector2:
	if desired.length_squared()<0.001: return desired
	var stamp:=Time.get_ticks_usec() if w.perf_collect else 0
	var scoped:bool=w.get_meta("exact_combat_probe_grid",true) and w.expanded_formal_kanto and w.motion_grid_enabled and w.motion_grid.is_empty() and not a.has("underground")
	if scoped:w.motion_grid=w.SpatialMotion.grid_build(w)
	var f:=Motor.point(a); var t:=Motor.point(b); var axis:=desired.normalized()
	var probe:=minf(24.0,maxf(8.0,f.distance_to(t)*0.5))
	var best:=Vector2.ZERO; var score:=-INF
	# When the real contact envelope would obscure a smaller opponent,
	# a distance-only approach can remain parallel to that body forever.
	# Rank the existing eight candidates by their actual contact silhouette
	# as well. Do not alter either full body or the collision admission.
	var own_projection:Vector3=w.SpatialMotion.projection_body(a)
	var foe_projection:Vector3=w.SpatialMotion.projection_body(b)
	var contact_at:=Motor.contact_fraction(a,b,f,t)
	var cover_limit:float=minf(own_projection.z,foe_projection.z)*w.SpatialMotion.MAX_BODY_OCCLUSION
	var target3:=Vector3(t.x,t.y,0)
	var cover_blocked:=false
	if contact_at>=0.0:
		var q:=f.lerp(t,contact_at)
		cover_blocked=w.SpatialMotion.projection_area(own_projection,Vector3(q.x,q.y,0),foe_projection,target3)>cover_limit
	# Candidate headings use the same swept collision and solid terrain
	# queries as ordinary movement. Never exempt the defeated body.
	for angle in [0.0,PI/4,-PI/4,PI/2,-PI/2,3*PI/4,-3*PI/4,PI]:
		var d:=axis.rotated(angle); var end:=f+d*probe
		if not Motor.clear(w,a,f,end): continue
		var contact:=Motor.contact_fraction(a,b,end,t)
		var direct:bool=contact>=0 and Motor.clear(w,a,end,end.lerp(t,contact))
		var merit:float=(20.0 if direct else 0.0)+(f.distance_to(t)-end.distance_to(t))+d.dot(axis)*2.0
		if cover_blocked and contact>=0.0:
			var q:=end.lerp(t,contact)
			var cover:float=w.SpatialMotion.projection_area(own_projection,Vector3(q.x,q.y,0),foe_projection,target3)
			merit-=maxf(0.0,cover/maxf(1.0,cover_limit)-1.0)*probe*4.0
		if merit>score: score=merit; best=d
	if scoped:w.motion_grid={}
	if w.perf_collect:w.perf_add("combat_flank_search",stamp)
	return best*desired.length()
static func permits(move:String)->bool:
	var carrier:String=Registry.FORMS.get(move,"")
	if Registry.COMBOS.has(move) or move in ["COUNTER","MIRRORCOAT"] or Registry.DEBUFFS.get(move,{}).get("effect")=="trait":return false
	if Registry.FIELD_RULES.has(move):return true
	# An ordinary finite limb sweep already has a single physical target.
	# Only multi-state grabs/counters/combo chains still need group-specific
	# ownership validation; do not ban every anatomical attack with them.
	# Single-source timed self effects and single-target acoustic contact
	# already use Realtime.step_actor and its canonical receipt in a group.
	# Complex multi-state grabs, counters and combos remain excluded.
	return carrier in ["body_contact","area","net","ball","line","cloud","self_space","self_morph","self_boost","self_heal","sound","barrier"] or (carrier=="part_contact" and move not in ["BIND","WRAP","COUNTER"] and not Registry.COMBOS.has(move))
static func opponent(s:Dictionary,uid:String)->String:
	return str(s.rt.motors.get(uid,{}).get("opponent","")) if s.get("group",false) else str(s.ids[1] if uid==s.ids[0] else s.ids[0])
static func opposing(s:Dictionary,a:String,b:String)->bool:
	if a==b: return false
	if not s.get("hostile",false): return true
	return s.get("conflict_edges",[]).any(func(e):return a in [e.source,e.target] and b in [e.source,e.target])
## An observer-specific mistaken target is a decision witness, not a
## modification of the real conflict graph. It authorizes only a paid
## single-target strike, never area, detached or multi-target effects.
static func redirect_shape(s:Dictionary,uid:String,p:Variant)->bool:
	return p is Dictionary and p.size()==4+int(p.has("ability")) and (not p.has("ability") or p.ability=="LIGHTNINGROD") and p.get("source") in s.ids and p.get("target") in s.ids and p.target!=uid and not opposing(s,uid,p.target) and opposing(s,uid,p.source) and Stamina.integer(p.get("tick")) and Stamina.integer(p.get("until")) and p.tick>=0 and p.until>p.tick and p.until<=p.tick+240
static func redirect_live(s:Dictionary,uid:String,m:Dictionary)->bool:
	var p:Dictionary=m.get("redirect",{});var grant:Dictionary=m.get("perception",{})
	return redirect_shape(s,uid,p) and p.target==m.opponent and int(s.rt.ticks)<int(p.until) and (p.get("ability")=="LIGHTNINGROD" or p.source==grant.get("source") and p.until==grant.get("until") and int(grant.get("identity",0))>=50)
static func redirect_cast(w,s:Dictionary,a:Dictionary,m:Dictionary,p:Dictionary)->bool:
	if not redirect_live(s,a.uid,m) or not redirect_recipe(w,p):return false
	if m.redirect.get("ability")!="LIGHTNINGROD":return true
	return available_target(w,s,m.redirect.target) and w.Realtime.TransformSkill.ability(w.animals[m.redirect.target],w)=="LIGHTNINGROD" and w.Realtime.Program.AbilityEffects.electric_cast(w,a,p)
static func redirect_recipe(w,p:Dictionary)->bool:
	var rt=w.Realtime;var move:String=p.get("base","TACKLE")
	return (rt.Program.ranged(move) or p.get("carrier","body_contact")=="body_contact" or rt.Program.melee(move)) and not p.get("multi",false) and not p.has("vm") and not p.has("delivery") and not p.has("formation") and not p.has("split") and rt.Combo.count(move)==0 and move not in rt.Grip.MOVES and not rt.Counter.RULES.has(move)
static func can_strike(s:Dictionary,uid:String,target:String,m:Dictionary)->bool:
	if opposing(s,uid,target):return true
	var p:Dictionary=m.get("attack",{}).get("redirect",{})
	return redirect_shape(s,uid,p) and p.target==target and p==m.get("redirect",{}) and int(m.attack.start)>=int(p.tick) and int(m.attack.start)<int(p.until)
# The conflict graph is authoritative; build adjacency once per group tick,
# not once for every candidate in every actor scan.
static func adjacency(s:Dictionary)->Dictionary:
	var out:Dictionary={}
	for uid in s.ids: out[uid]=[]
	if s.get("hostile",false):
		for e in s.conflict_edges:
			if out.has(e.source) and out.has(e.target):
				out[e.source].append(e.target); out[e.target].append(e.source)
	else:
		for uid in s.ids: out[uid]=s.ids.filter(func(other):return other!=uid)
	return out
static func available_target(w,s:Dictionary,uid:String)->bool:
	return uid!="" and w.animals.has(uid) and not s.rt.get("retired",{}).has(uid) and w.animals[uid].alive and w.animals[uid].hp>0
static func tactical_target(w,s:Dictionary,a:Dictionary,m:Dictionary,candidates:Array,pressure:Dictionary)->String:
	var current:String=m.get("opponent","")
	var ordered:String=m.get("trainer_order",{}).get("target","")
	if ordered in candidates and available_target(w,s,ordered): return ordered
	# Committed strikes and spatial plans are never retargeted mid-flight.
	if available_target(w,s,current) and current in candidates and (int(s.rt.ticks)%18!=posmod(hash(a.uid),18) or m.has("tactical_plan")): return current
	var from:=Motor.point(a); var best:=-INF; var chosen:=""
	for uid in candidates:
		if not available_target(w,s,uid): continue
		var b:Dictionary=w.animals[uid]; var foe:Dictionary=s.rt.motors[uid]
		var dist:=from.distance_to(Motor.point(b))
		var visible:bool=w.Realtime.Cognition.visible(w,a,b)
		if uid!=current and not visible: continue
		var attack:Dictionary=foe.get("attack",{})
		var aimed:bool=foe.get("opponent")==a.uid and foe.phase in ["windup","dash"]
		var crowd:float=float(pressure.get(uid,0))-(1.0 if uid==current else 0.0)
		var merit:float=-dist*0.45-crowd*12.0+(22.0 if aimed else 0.0)+(15.0 if foe.phase=="recovery" else 0.0)+(10.0 if visible else -16.0)+(12.0 if uid==current else 0.0)
		merit+=w.Realtime.Program.Partner.rescue_bias(w,s,a,b,foe,visible)
		if merit>best: best=merit; chosen=uid
	if chosen=="":
		for uid in candidates:
			if not available_target(w,s,uid): continue
			var d:=from.distance_to(Motor.point(w.animals[uid]))
			if -d>best: best=-d; chosen=uid
	return chosen
static func nearest(w,s:Dictionary,uid:String,links:Dictionary={})->String:
	var a:Dictionary=w.animals[uid]; var distance:=INF; var chosen:=""
	if links.is_empty(): links=adjacency(s)
	for other in links.get(uid,[]):
		if not available_target(w,s,other): continue
		var d:=Motor.point(a).distance_to(Motor.point(w.animals[other]))
		if d<distance: distance=d; chosen=other
	return chosen
static func conflict_edges(w,ids:Array)->Array:
	var edges:Array=[]; var seen:Dictionary={}
	for e in w.events:
		if e.kind!="hit" or not e.data.get("hostile",false) or e.data.get("session","")!="" or w.minute-e.minute>30 or e.uid not in ids or e.data.attacker not in ids: continue
		var pair:Array=[e.uid,e.data.attacker]; pair.sort()
		var key:String=pair[0]+"|"+pair[1]
		if seen.has(key): continue
		seen[key]=true
		edges.append({"source":e.data.attacker,"target":e.uid,"hit":int(e.data.serial)})
	return edges
static func connected(ids:Array,edges:Array)->bool:
	var reached:Array=[ids[0]]
	for step in range(ids.size()):
		for e in edges:
			if e.source in reached and e.target not in reached: reached.append(e.target)
			if e.target in reached and e.source not in reached: reached.append(e.source)
	return reached.size()==ids.size()
static func start_hostile(w,ids:Array)->bool:
	return start(w,ids,true)
static func try_conflict(w,a:Dictionary)->bool:
	if not w.realtime_combat_enabled or a.get("defense",{}).get("kind")!="hit" or w.duel_of(a.uid)!="": return false
	var nearby:Array=[a.uid]
	for uid in w.animals:
		if uid==a.uid: continue
		var b:Dictionary=w.animals[uid]
		if w.duel_of(uid)=="" and w.Defense.grounded(b) and Motor.point(a).distance_to(Motor.point(b))<=128.0 and w.region_id(w.pos(a.cell))==w.region_id(w.pos(b.cell)): nearby.append(uid)
	var edges:=conflict_edges(w,nearby); var ids:Array=[a.uid]
	for pass_index in range(nearby.size()):
		var before:=ids.size()
		for edge in edges:
			if edge.source in ids and edge.target not in ids: ids.append(edge.target)
			elif edge.target in ids and edge.source not in ids: ids.append(edge.source)
		if before==ids.size(): break
	return ids.size()>=3 and start_hostile(w,ids)
static func start(w,ids:Array,hostile:bool=false,provided_edges:Array=[],parents:Array=[])->bool:
	if not w.realtime_combat_enabled or not w.spatial_motion_enabled or not w.size_variation_enabled or not size_valid(ids.size(),hostile) or not w.Combat.load_types(): return false
	var underground:bool=ids.any(func(uid):return uid is String and w.animals.has(uid) and w.animals[uid].has("underground"))
	var cave_id:String=""
	if underground:
		if not hostile:return false # Existing consensual cave spar remains Caves.start_spar.
		cave_id=w.Caves.hostile_space(w,ids)
		if cave_id=="":return false
		# The partner-0200-owned Combat.valid currently explicitly rejects
		# `s.group and s.cave`. Require the owner's new save validator first;
		# never create a live duel that the formal journal cannot load.
		if not w.Combat.get_script_constant_map().get("CAVE_HOSTILE_GROUP_READY",false):return false
	var unique:Dictionary={}; var slots:Array=[]; var stages:Dictionary={}; var species:=""
	var edges:Array=(provided_edges.duplicate(true) if not provided_edges.is_empty() else conflict_edges(w,ids)) if hostile else []
	if hostile and (not edges.all(func(e):return edge_shape(e,ids) and (not e.has("contest") or contest_evidence(w.events,e))) or not connected(ids,edges)): return false
	if edges.any(func(e):return e.get("self_intent",false) and not evidence_exists(w.events,e)):return false
	if edges.any(func(e):return e.has("contest")):
		var token:String="spar:%08d"%w.next_duel
		if not edges.all(func(e):return e.get("contest")==token):return false
		var declarations:Array=w.recent_events("tribe_conflict_intent").filter(func(e):return e.data.session==token)
		if declarations.is_empty():return false
		var d:Dictionary=declarations.back().data
		if d.sides[0]+d.sides[1]!=ids or d.edges!=edges:return false
		for i in range(2):
			if not d.sides[i].all(func(uid):return w.animals.has(uid) and w.Tribes.group_of(w,uid)==d.tribes[i]):return false
		var a:Dictionary=w.animals[d.sides[0][0]];var b:Dictionary=w.animals[d.sides[1][0]]
		if w.Competition.contested(w,a,b)!=d.claim:return false
	for uid in ids:
		if not uid is String or unique.has(uid) or not w.animals.has(uid): return false
		var a:Dictionary=w.animals[uid]
		if ((not w.Caves.combat_ready(a,false) if underground else not live_member(w,a)) or w.duel_of(uid)!="" if hostile else not w.Combat.eligible(w,a)) or not w.Defense.grounded(a) or (a.has("underground") and not underground) or a.attached!="" or not Motor.clear(w,a,Motor.point(a),Motor.point(a)): return false
		if species=="": species=a.species_id
		if not hostile and a.species_id!=species: return false
		for other in unique:
			var b:Dictionary=w.animals[other]
			if not hostile and (w.region_id(w.pos(a.cell))!=w.region_id(w.pos(b.cell)) or Motor.point(a).distance_to(Motor.point(b))>128.0 or not w.Combat.Traits.willing(a,b,"social") or not w.Combat.Traits.willing(b,a,"social")): return false
		unique[uid]=true; slots.append(a.underground.cell.duplicate() if underground else a.cell.duplicate()); stages[uid]={"def":0,"speed":0}
	if not w.admit_combat(ids,hostile):return false
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var s:Dictionary={"id":id,"ids":ids.duplicate(),"slots":slots,"phase":"realtime","started":w.minute,"turn":0,"first":ids[0],"last_action":-1,"physical_spacing":true,"group":true,"stages":stages}
	if underground:s.cave=cave_id
	if hostile:
		s.hostile=true; s.conflict_edges=edges
		for uid in ids:
			var a:Dictionary=w.animals[uid]
			w.Social.cancel(w,a); w.Leisure.remove(w,a,"danger"); w.Courtship.cancel(w,a)
			w.Defense.clear(w,a,"group_conflict")
	w.duels[id]=s; w.duel_members_valid=false; w.Realtime.begin(w,s)
	for uid in ids:
		s.rt.motors[uid].opponent=nearest(w,s,uid)
		if hostile:
			var a:Dictionary=w.animals[uid]; var other:Dictionary=w.animals[s.rt.motors[uid].opponent]
			if w.Realtime.connected_pair(w,a,other): w.Realtime.face(a,Motor.point(other)-Motor.point(a))
	w.event("group_conflict_started" if hostile else "group_spar_started",ids[0],{"session":id,"participants":ids.duplicate(),"edges":edges,"parents":parents.duplicate()} if hostile else {"session":id,"participants":ids.duplicate()})
	return true
static func retire(w,s:Dictionary,links:Dictionary={},changed:Array=[])->void:
	if not w.Realtime.group_continues(s): return
	if links.is_empty(): links=adjacency(s)
	var newly_retired:=false
	for uid in (s.ids if changed.is_empty() else changed):
		var a:Dictionary=w.animals[uid]; var m:Dictionary=s.rt.motors[uid]
		if s.rt.get("retired",{}).has(uid) or w.Realtime.active_actor(w,s,a): continue
		if not m.attack.is_empty(): w.Realtime.resolve(w,s,a,w.animals[opponent(s,uid)],m,"interrupted")
		if not s.rt.has("retired"): s.rt.retired={}
		var reason:="knockout" if a.hp<=0 else "exhausted"
		s.rt.retired[uid]=reason; newly_retired=true; m.phase="ready"; m.age=0; m.velocity=[0.0,0.0]
		w.Realtime.Command.cancel_pending(w,s,uid,reason);m.erase("threat");m.erase("auditory")
		a.activity="knockdown" if a.hp<=0 else "rest"
		w.event("field_combat_retired",uid,{"session":s.id,"reason":reason,"tick":s.rt.ticks})
	if not newly_retired and not changed.is_empty(): return
	if newly_retired:w.Realtime.Program.AbilityEffects.resume_entries(w,s)
	var fighting:=false
	for uid in s.ids:
		if available_target(w,s,uid) and links[uid].any(func(other):return available_target(w,s,other)): fighting=true; break
	if not fighting and s.rt.ending=="":
		s.rt.ending="knockout" if s.rt.get("retired",{}).values().has("knockout") else "interrupted"
static func step(w,s:Dictionary)->bool:
	var before:int=s.turn
	var links:=adjacency(s)
	var pressure:Dictionary={}
	for uid in s.ids:
		var target:String=opponent(s,uid)
		if available_target(w,s,uid): pressure[target]=int(pressure.get(target,0))+1
	check_isolation(w,s,links)
	retire(w,s,links)
	for uid in s.ids:
		if s.rt.get("retired",{}).has(uid): continue
		var a:Dictionary=w.animals[uid]; var m:Dictionary=s.rt.motors[uid]
		if m.phase=="ready":
			var target:=tactical_target(w,s,a,m,links[uid],pressure) if s.get("hostile",false) else nearest(w,s,uid,links)
			var ordered:String=m.get("trainer_order",{}).get("target","")
			if ordered in links[uid] and available_target(w,s,ordered): target=ordered
			var lured:String=w.Realtime.Program.EnvironmentSkill.lure_target(w,s,a,links[uid],target)
			var original:=target
			var rod:=false
			if lured==target:
				lured=w.Realtime.Program.AbilityEffects.electric_redirect(w,s,a,s.ids,target)
				rod=lured!=target
			var false_identity:Dictionary=w.Realtime.Cognition.identity_pair(w,s,a,links[uid]) if lured==target else {}
			target=lured
			var redirect:Dictionary={}
			if rod and not opposing(s,uid,target):
				redirect={"source":original,"target":target,"tick":int(s.rt.ticks),"until":int(s.rt.ticks)+240,"ability":"LIGHTNINGROD"}
			elif not false_identity.is_empty():
				if false_identity.substitute in links[uid]:target=false_identity.substitute
				elif redirect_recipe(w,w.Realtime.Program.selected(w,s,a)):
					target=false_identity.substitute
					redirect={"source":false_identity.source,"target":target,"tick":int(s.rt.ticks),"until":int(m.perception.until)}
			if redirect.is_empty():m.erase("redirect")
			elif not redirect_live(s,uid,m) or m.get("redirect",{}).get("target")!=target:
				m.redirect=redirect
				w.event("combat_ability_redirect" if redirect.has("ability") else "combat_identity_redirect",uid,{"session":s.id,"redirect":redirect.duplicate(true)})
			if target!="" and target!=m.opponent:
				w.event("combat_target_changed",uid,{"session":s.id,"tick":s.rt.ticks,"previous":m.opponent,"target":target})
				pressure[m.opponent]=maxi(0,int(pressure.get(m.opponent,0))-1); pressure[target]=int(pressure.get(target,0))+1
				m.opponent=target; m.erase("threat"); m.erase("auditory"); m.erase("tactical_plan"); m.erase("tactical_retry"); m.erase("tactical_memory")
			if w.Realtime.group_continues(s) and target!="" and int(s.rt.ticks)%12==posmod(hash(uid),12) and w.Realtime.connected_pair(w,a,w.animals[target]) and not w.Realtime.Cognition.visible(w,a,w.animals[target]):
				# Turn toward an accessible known adversary after the old target falls.
				w.Realtime.face(a,Motor.point(w.animals[target])-Motor.point(a))
		if not w.Realtime.group_continues(s) and not w.Realtime.active_actor(w,s,a) and s.rt.ending=="":
			s.rt.ending="knockout" if a.hp==0 else "interrupted"
	if s.rt.ending=="" and w.Realtime.ordinary_limit(s):
		s.rt.ending="round_limit" if s.turn>0 else "interrupted"
	w.Realtime.field_end(w,s)
	if s.rt.ending=="":
		for uid in s.ids:
			if s.rt.get("retired",{}).has(uid) or not available_target(w,s,opponent(s,uid)): continue
			w.Realtime.Cognition.observe(w,s,w.animals[uid],w.animals[opponent(s,uid)])
	var order:Array=s.ids.duplicate()
	if s.rt.ticks%2==1: order.reverse()
	for uid in order:
		var other:=opponent(s,uid)
		if s.rt.get("retired",{}).has(uid):
			# Paid knockback still finishes even though the actor has retired.
			if s.rt.motors[uid].stun>0: w.Realtime.step_actor(w,s,w.animals[uid],w.animals[other])
			continue
		if w.Realtime.group_continues(s) and (s.rt.get("retired",{}).has(other) or w.animals[other].hp<=0):
			var m:Dictionary=s.rt.motors[uid]
			if not m.attack.is_empty(): w.Realtime.resolve(w,s,w.animals[uid],w.animals[other],m,"interrupted")
			m.phase="ready"; m.age=0
			var target:=nearest(w,s,uid,links)
			if target=="": continue
			m.opponent=target; m.erase("redirect");m.erase("threat"); m.erase("auditory"); m.erase("tactical_plan"); m.erase("tactical_retry"); m.erase("tactical_memory"); other=target
			if w.Realtime.connected_pair(w,w.animals[uid],w.animals[target]): w.Realtime.face(w.animals[uid],Motor.point(w.animals[target])-Motor.point(w.animals[uid]))
		var hit_before:int=w.totals.get("hit_serial",0)
		w.Realtime.step_actor(w,s,w.animals[uid],w.animals[other])
		retire(w,s,links,[] if int(w.totals.get("hit_serial",0))!=hit_before else [uid,other])
	w.Realtime.Fields.step(w,s)
	if s.rt.ending!="" and s.rt.motors.values().all(func(m):return m.stun==0):
		w.Combat.finish(w,s.id,s.rt.ending); w.Trainer.pump_recalls(w); return true
	return before!=s.turn
static func rows_valid(rows:Variant,ids:Array=[])->bool:
	if not rows is Array or (not ids.is_empty() and rows.size()>=ids.size()): return false
	var seen:Dictionary={}; var last:=0
	for row in rows:
		if not row is Dictionary or row.size()!=3 or not row.get("target") is String or seen.has(row.target) or (not ids.is_empty() and row.target not in ids) or not Stamina.integer(row.get("serial")) or row.serial<=last or not Stamina.integer(row.get("amount")) or row.amount<1: return false
		seen[row.target]=true; last=int(row.serial)
	return true
static func total(rows:Array)->int:
	var n:=0
	for row in rows: n+=int(row.amount)
	return n
static func actual_rows(events:Array,rows:Array,uid:String,id:String,attack:int,move:String)->bool:
	if not rows_valid(rows): return false
	for row in rows:
		if not events.any(func(e):return e.kind=="hit" and e.uid==row.target and e.data.get("attacker")==uid and e.data.get("session")==id and e.data.get("serial")==row.serial and e.data.get("amount")==row.amount and e.data.get("move")==move and e.data.get("rt",{}).get("attack")==attack and e.data.rt.get("area_strike",false)): return false
	return true
static func effects_enabled(move:String)->bool:
	return Area.BASE.get(move,{}).get("effects",false)
static func effect_success(rows:Dictionary)->bool:
	return rows.values().any(func(x):return x==true)
static func valid_effect_rows(rows:Variant,ids:Array=[])->bool:
	if not rows is Dictionary:return false
	for uid in rows:
		if not uid is String or not rows[uid] is bool or (not ids.is_empty() and uid not in ids):return false
	return true
static func record_effect(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,swept:Dictionary,old:int,amount:int,secondary:Dictionary,status:Dictionary)->void:
	if secondary.is_empty() and status.is_empty():return
	var move:String=m.attack.program.base
	var proof:Dictionary=w.Realtime.evidence(w,s,a,b,m,"contact")
	proof.area=swept.proof
	if not secondary.is_empty():proof.secondary=secondary
	if not status.is_empty():proof.status_effect=status
	var success:bool=secondary.get("applied",false) or status.get("applied",false)
	var receipt:Dictionary={"session":s.id,"move":move,"target":b.uid,"from":a.cell.duplicate(),"to":b.cell.duplicate(),"effect":"damage" if amount>0 else "status" if status.get("applied",false) else "debuff" if secondary.get("applied",false) else "miss","hp_before":old,"hp_after":int(b.hp),"damage":amount,"rt":proof,"program":m.attack.program.duplicate(true),"hit":int(w.totals.hit_serial) if amount>0 else 0}
	receipt.merge(w.Combat.size_receipt(a,b,true))
	m.attack.area_effects[b.uid]=success
	w.event("skill_area_contact",a.uid,receipt)
	w.Realtime.StatusSkill.synchronize_action(w,s,a,b,receipt)
	if not secondary.is_empty() and w.Realtime.Secondary.rule(move).get("recipient","target")!="self":
		w.Realtime.Program.AbilityEffects.on_secondary(w,s,a,b,secondary,int(m.attack.id))
static func valid_effect_receipt(w,e:Dictionary,actors:Dictionary,releases:Dictionary)->bool:
	var d:Dictionary=e.data
	if not actors.has(e.uid) or not actors.has(d.get("target")) or e.uid==d.target or not effects_enabled(str(d.get("move",""))) or not d.get("rt") is Dictionary or not d.get("program") is Dictionary or not w.Realtime.Program.valid_program(d.program) or d.program.base!=d.move or d.program.carrier!="area":return false
	for k in ["hp_before","hp_after","damage","hit"]:
		if not Stamina.integer(d.get(k)) or d[k]<0:return false
	if d.hp_before-d.hp_after!=d.damage or d.hp_after<=0 or (d.hit>0)!=(d.damage>0) or (d.effect=="damage")!=(d.damage>0):return false
	var r:Dictionary=d.rt
	if r.get("reason")!="contact" or r.has("area_strike") or (not r.has("secondary") and not r.has("status_effect")):return false
	if not Stamina.integer(r.get("attack")) or not Stamina.integer(r.get("tick")) or not d.get("session") is String:return false
	var spec:Dictionary=w.Realtime.Secondary.rule(d.move)
	var status_spec:Dictionary=w.Realtime.StatusSkill.spec(w,d.move)
	if r.has("secondary")!=not spec.is_empty() or r.has("status_effect")!=not status_spec.is_empty():return false
	if d.damage==0 and d.move not in Registry.STATUS_CONTACT and not Registry.DEBUFFS.has(d.move):return false
	var key:String=d.session+":"+str(int(r.attack))
	if releases.has(key):
		var paid:Dictionary=releases[key]
		if paid.uid!=e.uid or not paid.data.has("group_ids") or d.target not in paid.data.group_ids or paid.data.tick>r.tick or not w.Realtime.Program.same_recipe(paid.data.get("program",{}),d.program):return false
	if not d.get("body_size") is Array or d.body_size.size()!=2:return false
	var a:Dictionary={"species_id":d.get("body_species",""),"is_egg":false,"size_value":d.body_size[0]}
	var b:Dictionary={"species_id":d.get("target_body_species",d.get("body_species","")),"is_egg":false,"size_value":d.body_size[1]}
	for actor in [a,b]:
		if not w.Profiles.supports_species(actor.species_id) or not w.Profiles.Size.valid(actor):return false
	if w.Profiles.Size.percentile(actors[e.uid])!=w.Profiles.Size.percentile(a) or w.Profiles.Size.percentile(actors[d.target])!=w.Profiles.Size.percentile(b):return false
	for k in ["from","to"]:
		if not d.get(k) is Array or d[k].size()!=2 or not Stamina.integer(d[k][0]) or not Stamina.integer(d[k][1]) or not w.inside(w.pos(d[k])):return false
	if d.has("body_form"):
		if not d.body_form is Array or d.body_form.size()!=2:return false
		for i in range(2):
			var form:Variant=d.body_form[i]
			if not w.Realtime.Morph.valid_witness(form):return false
			if not w.Realtime.Morph.neutral(form):
				var actor:Dictionary=a if i==0 else b
				actor.body_shape=w.Realtime.Morph.descriptor(form)
	return w.Realtime.valid_proof(w,d,a,b,d.damage>0)
static func step_area(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->void:
	var move:String=m.attack.program.base
	m.velocity=[0.0,0.0]; a.activity="guard"
	if not Area.safe(w,s,a,m.attack.program): settle_area(w,s,a,b,m,"blocked"); return
	for uid in s.ids:
		if not opposing(s,a.uid,uid) or uid in m.attack.area_seen or s.rt.get("retired",{}).has(uid): continue
		var target:Dictionary=w.animals[uid]
		if not target.alive or target.hp<=0: continue
		var swept:=Area.sweep(w,s,a,target,m)
		if swept.reason!="contact": continue
		m.attack.area_seen.append(uid)
		if w.Realtime.Program.AbilityEffects.sound_immune(w,a,target,move):continue
		var guard:Dictionary=w.Realtime.Program.EnvironmentSkill.contact_guard(w,s,a,target,move)
		if not guard.is_empty():
			w.event("skill_area_guard",uid,{"session":s.id,"source":a.uid,"attack":m.attack.id,"tick":s.rt.ticks,"move":move,"field":guard})
			continue
		var old:int=target.hp
		var secondary:Dictionary={};var status:Dictionary={}
		if move in w.Realtime.StatusSkill.CONTACT:
			status=w.Realtime.StatusSkill.actual_effect(w,a,target,m,0)
		elif w.Realtime.Secondary.DEBUFFS.has(move):
			secondary=w.Realtime.Secondary.apply(w,s,a,target,m)
		if move in w.Realtime.StatusSkill.CONTACT or w.Realtime.Secondary.DEBUFFS.has(move):
			record_effect(w,s,a,target,m,swept,old,0,secondary,status)
			continue
		var proof:Dictionary=w.Realtime.evidence(w,s,a,target,m,"contact"); proof.area=swept.proof; proof.area_strike=true
		var amount:int=w.Realtime.damage(w,a,target,m.attack.program,-1.0,0,proof)
		if amount<=0:
			w.Realtime.Program.AbilityEffects.heal_absorption(w,s,a,target,m.attack.program,int(m.attack.id))
			continue
		s.rt.contact={"attacker":a.uid,"target":uid,"attack":m.attack.id,"turn":s.turn,"proof":proof}
		var applied:bool=w.hit(a,target,amount,false,{"session":s.id,"turn":s.turn,"move":move,"hp_before":old,"rt":proof})
		s.rt.erase("contact")
		if applied:
			m.attack.area_hits.append({"target":uid,"serial":int(w.totals.hit_serial),"amount":old-int(target.hp)})
			status=w.Realtime.StatusSkill.apply(w,s,a,target,m)
			if effects_enabled(move):secondary=w.Realtime.Secondary.apply(w,s,a,target,m)
			if effects_enabled(move) and (not secondary.is_empty() or not status.is_empty()):record_effect(w,s,a,target,m,swept,old,int(m.attack.area_hits.back().amount),secondary,status)
			w.Realtime.Items.after_hit(w,s,a,target,move,int(w.totals.hit_serial),int(m.attack.area_hits.back().amount))
			w.Realtime.Program.AbilityEffects.heal_absorption(w,s,a,target,m.attack.program,int(m.attack.id))
			NutritionSize.pay_energy(target,maxf(0,float(target.energy)-0.5))
			if target.hp==0 or a.hp==0:
				w.Realtime.note_knockout(s)
				if not w.Realtime.group_continues(s) or a.hp==0: break
	if m.age>=Area.MAX_AGE or m.attack.area_seen.size()>=s.ids.filter(func(uid):return opposing(s,a.uid,uid)).size() or s.rt.ending!="": settle_area(w,s,a,b,m,"area_multi")
static func settle_area(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,reason:String)->void:
	var rows:Array=m.attack.area_hits.duplicate(true)
	var move:String=m.attack.program.base
	var effects:Dictionary=m.attack.get("area_effects",{})
	var success:bool=not rows.is_empty() or effect_success(effects)
	var proof:Dictionary=w.Realtime.evidence(w,s,a,b,m,reason if reason in ["blocked","interrupted"] else "area_multi" if success else "missed")
	proof.area_hits=rows
	if m.attack.has("area_effects"):proof.area_effects=effects.duplicate(true)
	var serial:int=int(w.totals.get("battle_serial",0))+1; w.totals.battle_serial=serial
	var receipt:Dictionary={"serial":serial,"session":s.id,"turn":s.turn,"move":move,"target":b.uid,"from":a.cell.duplicate(),"to":b.cell.duplicate(),"effect":"area_multi" if success else "miss","hp_before":int(b.hp),"hp_after":int(b.hp),"damage":0,"area_damage":total(rows),"physical_spacing":true,"rt":proof,"program":m.attack.program.duplicate(true)}
	if m.attack.get("native_origin",false): receipt.native_origin=true
	for k in ["resource","stamina_before","stamina_after","stamina_cost","cooldown_ticks"]: receipt[k]=m.attack[k]
	receipt.merge(w.Combat.size_receipt(a,b,true))
	w.Realtime.Program.settle(w,s,a,m.attack,receipt)
	for row in rows: w.Experience.observe_move(w.animals[row.target],move,serial,true,false)
	w.event("battle_action",a.uid,receipt)
	if not rows.is_empty(): w.Realtime.Items.after_move(w,s,a,int(rows.back().serial),total(rows))
	w.Realtime.Items.after_terminal(w,s,a,receipt)
	if a.hp==0: w.Realtime.note_knockout(s)
	s.turn=int(s.turn)+1; s.last_action=w.minute
	m.attack={}; m.phase="recovery"; m.age=0; m.velocity=[0.0,0.0]; a.activity="rest"
static func valid_history(duels:Dictionary,events:Array)->bool:
	var starts:Dictionary={}; var releases:Dictionary={}; var hits:Dictionary={}; var settled:Dictionary={}; var effects:Dictionary={};var required_effects:Dictionary={}
	var floor_serial:=0; var external:Dictionary={}; var conflicts:Dictionary={}
	var sensory:Dictionary={};var decisions:Dictionary={};var redirected:Dictionary={};var packs:Dictionary={};var contest_sides:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind in ["group_spar_started","group_conflict_started"]:
			if not d.get("participants") is Array or not size_valid(d.participants.size(),e.kind=="group_conflict_started") or d.participants[0]!=e.uid or starts.has(d.get("session")): return false
			starts[d.session]=d.participants
			if e.kind=="group_conflict_started":
				if not d.get("edges") is Array or d.edges.is_empty(): return false
				for edge in d.edges:
					if not edge_shape(edge,d.participants): return false
					var inherited:bool=d.get("parents",[]).any(func(parent):return edge in conflicts.get(parent,[]))
					if edge.has("hit"):
						var prior:Dictionary=external.get(int(edge.hit),{})
						if not inherited and (floor_serial==0 or edge.hit>=floor_serial) and (prior.is_empty() or prior.uid!=edge.target or prior.data.attacker!=edge.source or e.minute-prior.minute>30): return false
					elif not inherited and not evidence_exists(events,edge): return false
				if not connected(d.participants,d.edges): return false
				if d.edges.any(func(x):return x.has("contest")):
					if not d.edges.all(func(x):return x.get("contest")==d.session):return false
					var declarations:Array=events.filter(func(x):return x.kind=="tribe_conflict_intent" and x.data.get("session")==d.session)
					if declarations.is_empty():return false
					var declaration:Dictionary=declarations.back().data
					if declaration.sides[0]+declaration.sides[1]!=d.participants or declaration.edges!=d.edges:return false
					contest_sides[d.session]=declaration.sides.duplicate(true)
				conflicts[d.session]=d.edges
		if e.kind=="group_member_joined":
			var sid:String=d.get("session","");var side:Variant=d.get("side")
			if not starts.has(sid) or not Stamina.integer(side) or e.uid in starts[sid] or not d.get("edges") is Array or d.edges.is_empty():return false
			var members:Array=starts[sid]+[e.uid]
			var rivals:Array=[]
			if packs.has(sid) and int(side)==-1:rivals=[packs[sid]]
			elif contest_sides.has(sid) and int(side) in [0,1]:rivals=contest_sides[sid][1-int(side)]
			else:return false
			var seen:Dictionary={}
			for edge in d.edges:
				if not edge_shape(edge,members) or edge.source!=e.uid or edge.target not in rivals or not edge.get("self_intent",false) or seen.has(edge.target) or not evidence_exists(events,edge):return false
				seen[edge.target]=true
			starts[sid]=members;conflicts[sid]=conflicts[sid]+d.edges
			if int(side)>=0:contest_sides[sid][int(side)].append(e.uid)
		if e.kind=="pack_hunt_started":
			var sid:String=d.get("session","")
			if packs.has(sid) or not d.get("hunters") is Array or d.hunters.is_empty() or not d.get("prey") is String or e.uid!=d.hunters[0] or starts.get(sid,[])!=d.hunters+[d.prey]:return false
			if conflicts.get(sid,[])!=d.hunters.map(func(uid):return {"source":uid,"target":d.prey,"self_intent":true}):return false
			packs[sid]=d.prey
		if e.kind=="battle_action" and d.get("rt",{}).has("payload_perception"):
			sensory[d.session+"|"+d.target]=d.rt.payload_perception
		if e.kind in ["combat_identity_redirect","combat_ability_redirect"]:
			var sid:String=d.get("session","");var p:Variant=d.get("redirect")
			if not conflicts.has(sid) or not starts.has(sid) or e.uid not in starts[sid] or not redirect_shape({"ids":starts[sid],"hostile":true,"conflict_edges":conflicts[sid]},e.uid,p):return false
			var key:String=sid+"|"+e.uid;var grant:Dictionary=sensory.get(key,{})
			if e.kind=="combat_ability_redirect":
				if p.get("ability")!="LIGHTNINGROD":return false
			elif p.has("ability") or grant.get("source")!=p.source or grant.get("until")!=p.until or int(grant.get("identity",0))<50:return false
			decisions[key]=p
		if e.kind=="rt_move_released" and d.has("redirect"):
			var key:String=d.session+"|"+e.uid;var p:Variant=d.redirect
			if p!=decisions.get(key,{}) or not p is Dictionary or d.tick<p.tick or d.tick>=p.until:return false
			var grant:Dictionary=sensory.get(key,{})
			if p.get("ability")=="LIGHTNINGROD":
				var mix:Dictionary=d.get("program",{}).get("mix",{})
				if mix.size()!=1 or float(mix.get("ELECTRIC",0))!=100.0 or d.get("program",{}).get("multi",false):return false
			elif grant.get("source")!=p.source or grant.get("until")!=p.until or int(grant.get("identity",0))<50:return false
			redirected[d.session+":"+str(int(d.attack))]={"uid":e.uid,"redirect":p}
		if e.kind=="hit" and floor_serial==0: floor_serial=int(d.serial)
		if e.kind=="hit" and d.get("hostile",false) and d.get("session","")=="": external[int(d.serial)]=e
		if e.kind=="rt_move_released" and d.has("group_ids"):
			if not Area.BASE.has(d.move) or not d.group_ids is Array or not size_valid(d.group_ids.size(),conflicts.has(d.session)) or e.uid not in d.group_ids or (starts.has(d.session) and starts[d.session]!=d.group_ids): return false
			releases[d.session+":"+str(int(d.attack))]=e
		if e.kind=="hit" and starts.has(d.get("session","")):
			if e.uid not in starts[d.session] or d.attacker not in starts[d.session] or not permits(d.move): return false
			if conflicts.has(d.session) and not opposing({"hostile":true,"conflict_edges":conflicts[d.session]},d.attacker,e.uid):
				var permit:Dictionary=redirected.get(d.session+":"+str(int(d.get("rt",{}).get("attack",0))),{})
				if permit.get("uid")!=d.attacker or permit.get("redirect",{}).get("target")!=e.uid or permit.get("redirect")!=d.get("rt",{}).get("redirect"):return false
		if e.kind=="battle_action" and d.get("rt",{}).has("redirect"):
			var permit:Dictionary=redirected.get(d.session+":"+str(int(d.rt.attack)),{})
			if permit.get("uid")!=e.uid or permit.get("redirect",{}).get("target")!=d.target or permit.get("redirect")!=d.rt.redirect:return false
		if e.kind=="hit" and d.get("rt",{}).get("area_strike",false):
			var key:String=d.session+":"+str(int(d.rt.attack))
			if settled.has(key) or not Area.BASE.has(d.move): return false
			if conflicts.has(d.session) and not opposing({"hostile":true,"conflict_edges":conflicts[d.session]},d.attacker,e.uid): return false
			if releases.has(key) and (releases[key].uid!=d.attacker or e.uid not in releases[key].data.group_ids or releases[key].data.move!=d.move): return false
			var rows:Array=hits.get(key,[])
			if rows.any(func(r):return r.target==e.uid): return false
			rows.append({"target":e.uid,"serial":int(d.serial),"amount":int(d.amount)}); hits[key]=rows
			if effects_enabled(d.move) and d.get("hp_after",0)>0:
				var required:Array=required_effects.get(key,[])
				required.append(e.uid);required_effects[key]=required
		if e.kind=="skill_area_contact":
			var key:String=d.session+":"+str(int(d.rt.attack))
			if settled.has(key) or (starts.has(d.session) and not releases.has(key)) or (conflicts.has(d.session) and not opposing({"hostile":true,"conflict_edges":conflicts[d.session]},e.uid,d.target)):return false
			if releases.has(key) and (releases[key].uid!=e.uid or d.target not in releases[key].data.group_ids or releases[key].data.move!=d.move):return false
			var rows:Dictionary=effects.get(key,{})
			if rows.has(d.target):return false
			if d.damage>0 and (releases.has(key) or (floor_serial>0 and d.hit>=floor_serial)) and not hits.get(key,[]).any(func(x):return x.target==d.target and x.serial==d.hit and x.amount==d.damage):return false
			rows[d.target]=d.rt.get("secondary",{}).get("applied",false) or d.rt.get("status_effect",{}).get("applied",false)
			effects[key]=rows
		if e.kind=="battle_action" and d.get("rt",{}).has("area_hits"):
			var key:String=d.session+":"+str(int(d.rt.attack)); var rows:Array=d.rt.area_hits
			var contact_rows:Dictionary=d.rt.get("area_effects",{})
			if not valid_effect_rows(contact_rows) or not required_effects.get(key,[]).all(func(x):return contact_rows.has(x)):return false
			var retained_effects:Dictionary=effects.get(key,{})
			if not retained_effects.keys().all(func(x):return contact_rows.get(x)==retained_effects[x]) or releases.has(key) and contact_rows!=retained_effects:return false
			if settled.has(key) or not rows_valid(rows) or total(rows)!=d.get("area_damage") or (d.effect=="area_multi")!=(not rows.is_empty() or effect_success(contact_rows)): return false
			if releases.has(key) and (releases[key].uid!=e.uid or not rows_valid(rows,releases[key].data.group_ids)): return false
			var retained:Array=rows.filter(func(r):return int(r.serial)>=floor_serial)
			var actual:Array=hits.get(key,[])
			if retained.size()!=actual.size(): return false
			for i in range(retained.size()):
				for k in ["target","serial","amount"]:
					if retained[i][k]!=actual[i][k]: return false
			settled[key]=true
	for s in duels.values():
		if not s.get("group",false): continue
		if starts.get(s.id,[])!=s.ids: return false
		if s.get("pack_prey","")!=packs.get(s.id,""):return false
		if s.get("hostile",false) and (conflicts.get(s.id,[])!=s.get("conflict_edges",[]) or not connected(s.ids,s.conflict_edges)): return false
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid];var attack:Dictionary=m.attack
			if m.has("redirect"):
				if m.redirect!=decisions.get(s.id+"|"+uid,{}) or m.redirect.target!=m.opponent:return false
			if attack.has("redirect"):
				var permit:Dictionary=redirected.get(s.id+":"+str(int(attack.id)),{})
				if permit.get("uid")!=uid or permit.get("redirect")!=attack.redirect or attack.redirect!=m.get("redirect"):return false
			if not attack.has("area_hits"): continue
			var key:String=s.id+":"+str(int(attack.id))
			if not releases.has(key) or releases[key].uid!=uid or settled.has(key) or not actual_rows(events,attack.area_hits,uid,s.id,int(attack.id),attack.program.base): return false
			if attack.area_hits.size()!=hits.get(key,[]).size(): return false
			var contact_rows:Dictionary=attack.get("area_effects",{})
			if not valid_effect_rows(contact_rows,s.ids) or contact_rows!=effects.get(key,{}) or not contact_rows.keys().all(func(x):return x in attack.area_seen) or not required_effects.get(key,[]).all(func(x):return contact_rows.has(x)):return false
	return true
