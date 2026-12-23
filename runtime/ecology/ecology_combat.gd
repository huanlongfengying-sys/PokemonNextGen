extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Authoritative, bounded wild sparring. No player party, held-item or full
## trainer battle engine is invented here. All persistent HP/PP/stat data
## belongs to the existing PokemonIndividual dictionary.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Social=preload("res://runtime/ecology/caterpie_social.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Realtime=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const CohortConflict=preload("res://runtime/ecology/ecology_cohort_conflict.gd")
const SUPPORTED={"TACKLE":"lunge","BUGBITE":"bite","GUST":"gust","HARDEN":"guard","STRINGSHOT":"silk_cast"}
const MAX_ACTIONS:=6
const COOLDOWN:=720
static var type_chart:Dictionary={}
static func load_types()->bool:
	if not type_chart.is_empty(): return true
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/combat_types.json"))
	if not data is Dictionary or not data.get("types") is Dictionary: return false
	type_chart=data.types
	return type_chart.has("BUG") and type_chart.has("FLYING")
static func moves(w,a:Dictionary)->Array:
	var out:Array=[]
	for m in a.moves:
		if int(m.pp)>0 and SUPPORTED.has(m.id) and w.individual.catalog.has_record("moves",m.id): out.append(m.id)
	return out
static func can_continue(a:Dictionary,allow_paralysis:bool=false,allow_items:bool=false)->bool:
	return Profiles.mobile(a) and not Injury.needs_rest(a) and a.hunger<45 and a.thirst<55 and a.energy>=15 and a.sleep_pressure<75 and a.stress<80 and (a.status=="NONE" or allow_paralysis and Realtime.StatusSkill.DURATIONS.has(a.status)) and (a.held_item=="" or allow_items and Realtime.Items.supported(a.held_item))
static func eligible(w,a:Dictionary,research:bool=false)->bool:
	if w.get_meta("human_hostile_uid","")==a.uid:return false
	if not Climate.active(w,a):return false
	if w.Defense.active(a) or w.rampage_ids.has(a.uid): return false
	if a.has("underground") or a.has("rt_air"): return false
	if a.has("rt_walk") or a.has("rt_space"): return false
	if w.realtime_combat_enabled and not Realtime.supported(a): return false
	if w.Tribes.on_duty(w,a.uid) or w.Tribes.protected_nursery(w,w.pos(a.cell)): return false
	var free:bool=a.activity=="rest"
	if research and a.activity in ["crawl","fly","seek_play"] and a.energy>=80 and a.hunger<25 and a.thirst<30:
		free=not ["bird_hunt","bird_carry","cave_food","material_job","material_carry","meat_carry","rodent_visit","bird_survey","bird_detail","bird_fledge"].any(func(k):return a.has(k)) and (a.target=="" or w.animals.has(a.target))
	return can_continue(a,false,w.realtime_combat_enabled) and not Injury.needs_rest(a) and free and Vitals.percent(a)>=85 and a.energy>=72 and a.hunger<30 and a.thirst<38 and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and int(a.get("spar_retry",0))<=w.minute and w.duel_of(a.uid)=="" and (Realtime.native_ready(a) if w.realtime_combat_enabled else not moves(w,a).is_empty())
static func legal_spacing(a:Dictionary,b:Dictionary,delta:Vector2i,physical:bool)->bool:
	if not physical:
		return absi(delta.x)+absi(delta.y)==1
	# Winged actors need a full body-width interval. A gust crosses this
	# interval; a contact attack must lunge to the opponent's near edge.
	return (delta.x==0 and absi(delta.y)==spacing(a,b,Vector2i(0,1))) or (delta.y==0 and absi(delta.x)==spacing(a,b,Vector2i(1,0)))
static func spacing(a:Dictionary,b:Dictionary,d:Vector2i)->int:
	var volume:=Body.collision_volume(a)+Body.collision_volume(b)
	# Preserve nominal 2/3-cell winged spacing and expand for larger bodies.
	return maxi((2 if d.x==0 else 3) if Profiles.flies(a) and Profiles.flies(b) else 1,ceili((volume.y if d.x==0 else volume.x)/32.0))
static func size_receipt(a:Dictionary,b:Dictionary,physical:bool)->Dictionary:
	if not physical: return {}
	var out:Dictionary={"body_species":Realtime.TransformSkill.shape(a),"body_size":[Profiles.Size.percentile(a),Profiles.Size.percentile(b)]}
	if Realtime.TransformSkill.shape(a)!=Realtime.TransformSkill.shape(b): out.target_body_species=Realtime.TransformSkill.shape(b)
	if a.has("body_shape") or b.has("body_shape"): out.body_form=[Realtime.Morph.witness(a.get("body_shape",{})),Realtime.Morph.witness(b.get("body_shape",{}))]
	return out
static func venue(w,a:Dictionary,b:Dictionary)->Array:
	var at:Vector2i=w.pos(a.cell); var other:Vector2i=w.pos(b.cell)
	if w.spatial_motion_enabled:
		return spatial_venue(w,a,b)
	var best:=Vector2i(-1,-1); var cost:=999
	if not w.walkable(at) or at==w.player_obstacle: return []
	for d in w.DIRS:
		var interval:int=(2 if d.x==0 else 3) if w.spatial_motion_enabled and Profiles.flies(a) else 1
		var q:Vector2i=at+d*interval
		if not w.walkable(q) or q==w.player_obstacle or w.region_id(q)!=w.region_id(at): continue
		if w.Tribes.protected_nursery(w,q): continue
		var blocked:=false
		for actor in w.animals.values():
			if actor.alive and actor.uid not in [a.uid,b.uid] and not Profiles.airborne(actor) and w.pos(actor.cell)==q: blocked=true; break
		if blocked: continue
		if w.spatial_motion_enabled and Profiles.flies(a) and not w.SpatialMotion.landing_clear(w,b,q): continue
		var path:Array=w.route(other,q,Profiles.flies(b))
		if other!=q and path.is_empty(): continue
		if path.size()<cost: best=q; cost=path.size()
	return [] if best.x<0 or cost>6 else [w.xy(at),w.xy(best)]
static func spatial_venue(w,a:Dictionary,b:Dictionary)->Array:
	# Search both actual ground positions, rather than assuming the
	# inviter's current logical approach cell is a free landing site.
	var at:Vector2i=w.pos(a.cell); var other:Vector2i=w.pos(b.cell)
	var candidates:Array=[at]
	for d in w.DIRS: candidates.append(at+d)
	var best:Array=[]; var best_cost:=INF
	for p in candidates:
		if not w.SpatialMotion.landing_clear(w,a,p): continue
		if w.Tribes.protected_nursery(w,p): continue
		var path_a:Array=w.route(at,p,Profiles.flies(a),w.ground_blockers(a.uid) if not Profiles.flies(a) else {})
		if at!=p and path_a.is_empty(): continue
		for d in w.DIRS:
			var interval:int=spacing(a,b,d)
			var q:Vector2i=p+d*interval
			if w.region_id(q)!=w.region_id(p) or not w.SpatialMotion.landing_clear(w,b,q): continue
			if w.Tribes.protected_nursery(w,q): continue
			var path_b:Array=w.route(other,q,Profiles.flies(b),w.ground_blockers(b.uid) if not Profiles.flies(b) else {})
			if other!=q and path_b.is_empty(): continue
			if path_b.size()>6: continue
			var pa:=Vector3(p.x*32.0,p.y*32.0,0.0); var pb:=Vector3(q.x*32.0,q.y*32.0,0.0)
			if w.SpatialMotion.overlaps(a,pa,b,pb) or w.SpatialMotion.projected_overlap(a,pa,b,pb): continue
			var cost:float=float(maxi(path_a.size(),path_b.size()))+float(path_a.size()+path_b.size())*0.25
			if cost<best_cost: best_cost=cost; best=[w.xy(p),w.xy(q)]
	return best
static func start_group(w,ids:Array)->bool:
	return Realtime.Group.start(w,ids)
static func research_pair(a:Dictionary,b:Dictionary,settling_knockout:bool=false)->bool:
	if a.species_id==b.species_id: return true
	if Profiles.prey_for(a,b,true) or Profiles.prey_for(b,a,true): return false
	if settling_knockout:
		# A previously legal cross-species spar remains legal while its
		# authoritative terminal knockout is draining the paid actions.
		for v in [a,b]:
			if not v.alive or v.is_egg or v.has("containment") or v.has("underground") or not Profiles.get_profile(v).get("mobile",false):return false
	else:
		if not Profiles.mobile(a) or not Profiles.mobile(b):return false
	var x:=Body.collision_volume(a); var y:=Body.collision_volume(b)
	return maxf(x.length(),y.length())<=2.5*maxf(1.0,minf(x.length(),y.length()))
static func trainer_challenge_ready(w,a:Dictionary)->bool:
	if eligible(w,a):return true
	# A normal ground travel intent is interruptible; keep the exact
	# physical position and all original consent/vitality gates.
	if a.activity not in ["crawl","rest","seek_play"] or a.has("rt_space") or a.has("rt_air") or a.has("material_job") or a.has("material_carry") or a.has("meat_carry") or a.has("bird_hunt") or a.attached!="":return false
	var view:=a.duplicate(true)
	view.erase("rt_walk");view.activity="rest"
	return eligible(w,view)
static func start(w,first:String,second:String,research:bool=false,trainer:String="")->bool:
	if first==second or not w.animals.has(first) or not w.animals.has(second) or not load_types(): return false
	var a:Dictionary=w.animals[first]; var b:Dictionary=w.animals[second]
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(first);w.wake_cohort_actor(second)
	if trainer!="" and (not w.realtime_combat_enabled or a.get("trainer_id","")!=trainer or b.get("trainer_id","")==trainer): return false
	if (not trainer_challenge_ready(w,a) or not trainer_challenge_ready(w,b) if trainer!="" else not eligible(w,a,research) or not eligible(w,b,research)) or (trainer=="" and a.species_id!=b.species_id and not (research and w.realtime_combat_enabled and research_pair(a,b))) or w.distance(w.pos(a.cell),w.pos(b.cell))>5: return false
	if not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social"):
		w.event("spar_declined",a.uid,{"partner":b.uid}); a.spar_retry=w.minute+60; return false
	if trainer=="" and CohortConflict.resolve(w,a,b):return true
	if not w.admit_combat([first,second],trainer!=""):return false
	var slots:=venue(w,a,b)
	if slots.is_empty(): return false
	if w.realtime_combat_enabled:
		for p in [a,b]:
			if not Realtime.Program.prepare_innate_trial(w,p): return false
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	w.duels[id]={"id":id,"ids":[first,second],"slots":slots,"phase":"assemble","started":w.minute,"turn":0,"first":"","last_action":-1,"physical_spacing":w.spatial_motion_enabled and (w.size_variation_enabled or Profiles.flies(a) or a.has("size_value") or b.has("size_value")),"stages":{first:{"def":0,"speed":0},second:{"def":0,"speed":0}}}
	w.duel_members_valid=false
	if research and w.realtime_combat_enabled: w.duels[id].research_pair=true
	if trainer!="":
		w.duels[id].trainer_bout=trainer
		for p in [a,b]:w.Motor.cancel_walk(p)
	for p in [a,b]:
		if not w.spatial_motion_enabled: w.detach(p)
		p.activity="game_ready"; p.target=id
	w.event("spar_started",first,{"partner":second,"session":id})
	return true
## Research is an actual leisure choice, not a scheduled guaranteed fight.
## Both participants must still be healthy, free, willing and within a
## reachable local neighborhood. Search does not create practice receipts.
static func research_opportunity(w)->bool:
	if not w.realtime_combat_enabled or w.minute%15!=0: return false
	if w.work_limits_enabled() and w.work_combat_count()+2>w.WORK_COMBAT_LIMIT-4:return false
	var ids:Array=w.animals.keys(); ids.sort()
	var ready:Array=[]
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if eligible(w,a,true) and float(Traits.traits(a).courage)>=0.35: ready.append(a)
	# Give a previous experiment a chance to lead to a second one before
	# opening another speculative journal. Stable identity breaks ties.
	ready.sort_custom(func(x,y):
		var rx:Dictionary=x.get("skill_research",{}); var ry:Dictionary=y.get("skill_research",{})
		var sx:int=2 if int(rx.get("trials",0))>0 else 1 if not rx.is_empty() else 0
		var sy:int=2 if int(ry.get("trials",0))>0 else 1 if not ry.is_empty() else 0
		return sx>sy if sx!=sy else int(x.get("spar_retry",0))<int(y.get("spar_retry",0)) if x.get("spar_retry",0)!=y.get("spar_retry",0) else x.uid<y.uid)
	for a in ready:
		if not a.has("skill_research") and Traits.curiosity(a)<65: continue
		if not Realtime.Program.wants_research(w,a): continue
		var peers:Array=[]
		for b in ready:
			if a.uid==b.uid or not research_pair(a,b): continue
			var dist:int=w.distance(w.pos(a.cell),w.pos(b.cell))
			if dist>12 or w.region_id(w.pos(a.cell))!=w.region_id(w.pos(b.cell)): continue
			if not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social"): continue
			var interest:float=Traits.interest(b,"exercise")*(1.0-float(b.activity_saturation.exercise)/100.0)
			if interest+float(Traits.traits(b).courage)*0.8<0.85: continue
			var teacher:=Realtime.Program.mentor_prospect(w,a,b)
			peers.append({"b":b,"distance":dist,"teacher":teacher,"kin_rank":Realtime.Program.mentor_rank(w,a,b) if teacher else -1})
		peers.sort_custom(func(x,y):return x.kin_rank>y.kin_rank if x.kin_rank!=y.kin_rank else x.distance<y.distance if x.distance!=y.distance else x.b.uid<y.b.uid)
		for item in peers:
			var b:Dictionary=item.b
			if item.distance<=5:
				if venue(w,a,b).is_empty(): continue
				Realtime.Program.prepare_autonomous(w,a,b)
				# Keep the qualified teacher's actual practiced technique for
				# this accepted demonstration; never award a lesson here.
				if not item.teacher:Realtime.Program.prepare_autonomous(w,b,a)
				if start(w,a.uid,b.uid,true): return true
			else:
				var here:Vector2i=w.pos(a.cell); var there:Vector2i=w.pos(b.cell)
				var goals:Array=[]
				for d in w.DIRS:
					var dest:Vector2i=there+d
					if not w.walkable(dest) or not w.SpatialMotion.landing_clear(w,a,dest): continue
					var route:Array=w.route(here,dest,Profiles.flies(a),w.ground_blockers(a.uid) if not Profiles.flies(a) else {})
					if not route.is_empty() and route.size()<=12: goals.append({"goal":dest,"cost":route.size()})
				goals.sort_custom(func(x,y):return x.cost<y.cost if x.cost!=y.cost else w.key(x.goal)<w.key(y.goal))
				if goals.is_empty(): continue
				w.approach(a,{"id":b.uid,"goal":goals[0].goal},"seek_play")
				if a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)!=here:
					w.event("research_approach",a.uid,{"partner":b.uid,"from":w.xy(here),"goal":w.xy(goals[0].goal)})
					return true
	return false
static func request_near(w,p:Vector2i)->bool:
	var ids:Array=w.animals.keys(); ids.sort()
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if not eligible(w,a) or w.region_id(w.pos(a.cell))!=w.region_id(p) or w.distance(w.pos(a.cell),p)>5: continue
		for other in ids:
			if other==uid: continue
			var b:Dictionary=w.animals[other]
			if w.distance(w.pos(b.cell),p)>6: continue
			if start(w,uid,other): return true
	return false
static func start_defense(w,defender:String,attacker:String)->bool:
	if not w.realtime_combat_enabled or not w.animals.has(defender) or not w.animals.has(attacker) or defender==attacker or not load_types(): return false
	var a:Dictionary=w.animals[defender]; var b:Dictionary=w.animals[attacker]
	var d:Dictionary=a.get("defense",{})
	if d.get("kind") not in ["hit","enemy","predator"] or d.get("source")!=attacker or d.get("countered",true): return false
	var ecological:bool=d.kind in ["enemy","predator"]
	if not can_continue(a,false,true) or (not Profiles.mobile(b) if ecological else not can_continue(b,false,true)) or not Realtime.supported(a) or not Realtime.supported(b) or not Realtime.Stamina.available(a,"TACKLE"): return false
	if w.duel_of(defender)!="" or w.duel_of(attacker)!="" or not w.Defense.grounded(a) or not w.Defense.grounded(b): return false
	var verified:=false
	if ecological:
		verified=w.Defense.senses_enemy(w,a,b) and not w.Defense.concealed(w,a) and (w.Defense.willing_to_drive(w,a,b) or (w.Defense.find_refuge(w,a,w.pos(b.cell))=="" and w.Defense.canopy_choice(w,a,w.pos(b.cell)).is_empty() and w.Defense.escape_goal(w,a,w.pos(b.cell))==w.pos(a.cell)))
	else:
		for e in w.events:
			if e.kind=="hit" and e.uid==defender and e.data.get("attacker")==attacker and e.data.get("hostile",false)==true and e.data.get("session","")=="" and e.minute==a.get("last_hit_minute",-1): verified=true
	if not verified: return false
	if not legal_spacing(a,b,w.pos(b.cell)-w.pos(a.cell),true): return false
	if ecological:
		w.wake_cohort_actor(defender);w.wake_cohort_actor(attacker)
		if CohortConflict.resolve_hostile(w,a,b,"defense"):return true
	if not w.admit_combat([defender,attacker],true):return false
	for p in [a,b]:
		w.Social.cancel(w,p); w.Leisure.remove(w,p,"danger"); w.Courtship.cancel(w,p)
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var session:Dictionary={"id":id,"ids":[defender,attacker],"slots":[a.cell.duplicate(),b.cell.duplicate()],"phase":"assemble","started":w.minute,"turn":0,"first":defender,"last_action":-1,"physical_spacing":true,"defender":defender,"stages":{defender:{"def":0,"speed":0},attacker:{"def":0,"speed":0}}}
	w.duels[id]=session
	w.duel_members_valid=false
	d.countered=true; d.phase="counter"; d.refuge=""
	Realtime.begin(w,session)
	w.event("defense_counter_started",defender,{"source":attacker,"session":id,"kind":d.kind})
	return true
# Reuse the original hostile contact graph. One prey, independent paid
# actions, no shared HP, and exactly one eventual carcass.
static func pack_candidate(w,leader:Dictionary,prey:Dictionary,mate:Dictionary,holders:Array,engaged:bool=false)->bool:
	if mate.uid in [leader.uid,prey.uid] or not w.Birds.raid_mates(w,leader,mate) or not Profiles.prey_for(mate,prey) or not Realtime.Group.live_member(w,mate) or w.duel_of(mate.uid)!="" or not w.Birds.contact_ready(w,mate) or not Realtime.native_ready(mate) or not legal_spacing(mate,prey,w.pos(prey.cell)-w.pos(mate.cell),true) or not Realtime.connected_pair(w,mate,prey):return false
	var h:Dictionary=mate.get("bird_hunt",{})
	if not h.is_empty() and (h.get("prey")!=prey.uid or h.get("caught",false)):return false
	if not w.Birds.shared_claim(w,mate,prey,holders,engaged):return false
	if not h.is_empty():return true
	return w.Birds.hunt_ready(w,mate) and w.Birds.Life.seen(w,mate,prey,w.Birds.Life.hunt_radius(w,mate)) and w.Birds.hunt_value(w,mate,prey,0.0).get("viable",false)
static func pack_edge(w,hunter:Dictionary,prey:Dictionary)->Dictionary:
	var edge:Dictionary={"source":hunter.uid,"target":prey.uid,"self_intent":true}
	w.event("actor_engagement_intent",hunter.uid,{"edge":edge,"reason":"pack_hunt"})
	return edge
static func start_pack(w,ids:Array,edges:Array,parents:Array,prey:Dictionary,center:Array)->bool:
	if not Realtime.Group.start(w,ids,true,edges,parents):return false
	var hunters:Array=ids.slice(0,-1)
	for uid in hunters:w.Birds.join_claim(w,w.animals[uid],prey,center)
	var sid:String=w.duel_of(prey.uid)
	w.duels[sid].pack_prey=prey.uid
	w.event("pack_hunt_started",hunters[0],{"session":sid,"prey":prey.uid,"hunters":hunters})
	return true
static func start_pack_hunt(w,a:Dictionary,b:Dictionary)->bool:
	if not w.expanded_formal_kanto or not w.Birds.formal_hunts(w) or w.Birds.raid_center(a).is_empty() or not Realtime.Group.live_member(w,a) or not Realtime.Group.live_member(w,b):return false
	var holders:Array=[a];var ids:Array=[a.uid]
	# All candidates are local; actual contact space and available meal size
	# determine participation, subject to the common combat work budget.
	for mate in w.Birds.Life.Perception.candidates(w,a,160.0):
		if not pack_candidate(w,a,b,mate,holders):continue
		if not w.admit_combat(ids+[mate.uid,b.uid],true):continue
		holders.append(mate);ids.append(mate.uid)
	var edges:Array=[]
	for hunter in holders:edges.append(pack_edge(w,hunter,b))
	return start_pack(w,ids+[b.uid],edges,[],b,w.Birds.raid_center(a))
static func pack_join_possible(w,a:Dictionary,b:Dictionary)->bool:
	if not w.expanded_formal_kanto or a.is_empty() or b.is_empty() or w.Birds.raid_center(a).is_empty() or not b.alive or b.hp<=0:return false
	var sid:String=w.duel_of(b.uid);var s:Dictionary=w.duels.get(sid,{})
	if s.get("pack_prey","")!=b.uid or s.rt.ending!="" or not s.rt.get("retired",{}).is_empty():return false
	var holders:Array=s.ids.filter(func(uid):return uid!=s.pack_prey).map(func(uid):return w.animals[uid])
	return pack_candidate(w,holders[0],b,a,holders,true)
static func request_pack_join(w,a:Dictionary,b:Dictionary)->bool:
	if not pack_join_possible(w,a,b):return false
	if w.field_requests.any(func(q):return q.edge.source==a.uid and q.edge.target==b.uid):return true
	return Realtime.Group.queue_admitted(w,pack_edge(w,a,b))
static func settle_pack_hunt(w,s:Dictionary,result:String)->void:
	var prey:Dictionary=w.animals[s.pack_prey]
	var hunters:Array=s.ids.filter(func(uid):return uid!=s.pack_prey)
	var killer:=""
	for e in w.recent_events("hit"):
		if e.uid==prey.uid and e.data.get("session")==s.id and e.data.get("attacker") in hunters and e.data.get("hp_after",-1)==0:killer=e.data.attacker
	# Only the actual knockout hit can cause predation. One death, one
	# carcass; each hunter debits its own physical meal through Meat.
	if result=="knockout" and prey.alive and prey.hp==0 and killer!="" and w.animals[killer].alive and w.animals[killer].hp>0:
		prey.caught_by=killer;prey.predation_consumed=true
		w.die(prey,"predation",killer)
		w.event("hunt_kill",killer,{"prey":prey.uid,"session":s.id})
	for uid in hunters:
		var a:Dictionary=w.animals[uid]
		w.Birds.learn_contact(w,a,prey,s.id)
		var fed:bool=not prey.alive and a.alive and a.hp>0 and w.Meat.eat_ground(w,a,prey)
		if a.get("bird_hunt",{}).get("prey")==prey.uid:w.Birds.end_hunt(w,a,"fed" if fed else "meat_left" if not prey.alive else result)
		if not fed and not prey.alive and a.alive and prey.has("meat") and not prey.meat.lots.is_empty():a.target=prey.uid
	w.event("pack_hunt_ended",s.ids[0],{"session":s.id,"prey":prey.uid,"hunters":hunters,"killer":killer if not prey.alive else "","result":result})
static func start_hunt(w,a:Dictionary,b:Dictionary)->bool:
	if not w.realtime_combat_enabled or not w.continuous_space_enabled or not load_types(): return false
	if not Profiles.prey_for(a,b) or a.get("bird_hunt",{}).get("prey","")!=b.uid or a.bird_hunt.caught: return false
	if not Profiles.mobile(a) or not Profiles.mobile(b) or not Realtime.supported(a) or not Realtime.native_ready(a) or not w.Birds.population_allows_hunt(w,a): return false
	if w.duel_of(a.uid)!="" or w.duel_of(b.uid)!="" or not w.Defense.grounded(a) or not w.Defense.grounded(b) or w.Defense.concealed(w,b): return false
	if not w.Birds.contact_ready(w,a) or not legal_spacing(a,b,w.pos(b.cell)-w.pos(a.cell),true): return false
	w.wake_cohort_actor(a.uid);w.wake_cohort_actor(b.uid)
	if start_pack_hunt(w,a,b):return true
	if CohortConflict.resolve_hostile(w,a,b,"predation"):return true
	if not w.admit_combat([a.uid,b.uid],true):return false
	for p in [a,b]:
		w.Social.cancel(w,p); w.Leisure.remove(w,p,"danger"); w.Courtship.cancel(w,p)
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var session:Dictionary={"id":id,"ids":[a.uid,b.uid],"slots":[a.cell.duplicate(),b.cell.duplicate()],"phase":"assemble","started":w.minute,"turn":0,"first":a.uid,"last_action":-1,"physical_spacing":true,"predator":a.uid,"stages":{a.uid:{"def":0,"speed":0},b.uid:{"def":0,"speed":0}}}
	w.duels[id]=session
	w.duel_members_valid=false
	Realtime.begin(w,session)
	w.event("hunt_contact_started",a.uid,{"prey":b.uid,"session":id})
	return true
static func start_competition(w,a:Dictionary,b:Dictionary,claim:Dictionary)->bool:
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid);w.wake_cohort_actor(b.uid)
	if not w.realtime_combat_enabled or not load_types() or a.uid==b.uid or not w.Competition.ready(w,a) or not w.Competition.ready(w,b) or not w.Competition.near(w,a,b) or w.Competition.allies(w,a,b): return false
	var warning:Dictionary=w.Competition.recent(a,"competition_warning",b.uid,w.minute,30)
	if warning.is_empty() or warning.minute>=w.minute or claim!=w.Competition.contested(w,a,b): return false
	if not w.Competition.same_claim(warning.data,claim): return false
	if not w.Defense.grounded(a) or not w.Defense.grounded(b) or a.energy<50 or b.energy<50 or a.sleep_pressure>=65 or b.sleep_pressure>=65 or not Realtime.native_ready(a) or not Realtime.native_ready(b) or not can_continue(a,false,true) or not can_continue(b,false,true): return false
	if not w.Competition.encounter_spacing(w,a,b): return false
	if CohortConflict.resolve(w,a,b,claim):return true
	if not w.admit_combat([a.uid,b.uid],true):return false
	for p in [a,b]:
		w.Social.cancel(w,p); w.Leisure.remove(w,p,"danger"); w.Courtship.cancel(w,p)
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var session:Dictionary={"id":id,"ids":[a.uid,b.uid],"slots":[a.cell.duplicate(),b.cell.duplicate()],"phase":"assemble","started":w.minute,"turn":0,"first":a.uid,"last_action":-1,"physical_spacing":true,"competition":claim.duplicate(true),"stages":{a.uid:{"def":0,"speed":0},b.uid:{"def":0,"speed":0}}}
	w.duels[id]=session
	w.duel_members_valid=false
	Realtime.begin(w,session)
	w.event("competition_started",a.uid,{"other":b.uid,"claim":claim,"session":id})
	return true
# A trainer bout can use the native 3D solver without requiring both
# bodies to fly. The flag records geometry, not a second combat owner.
static func start_spatial(w,a:Dictionary,b:Dictionary,trainer:String,continuation:bool=false)->bool:
	if not w.Realtime.get_script_constant_map().get("SPATIAL_BOUT_READY",false): return false
	if not w.get_script().get_script_constant_map().get("SPATIAL_WATER_READY",false) and (Realtime.AirSkill.Water.submerged(a) or Realtime.AirSkill.Water.submerged(b)): return false
	if trainer=="" or a.get("trainer_id","")!=trainer or b.get("trainer_id","")==trainer or a.uid==b.uid or not w.realtime_combat_enabled or not w.continuous_space_enabled or not load_types(): return false
	if not w.trainers.has(trainer) or w.duel_of(a.uid)!="" or w.duel_of(b.uid)!="": return false
	if not w.admit_combat([a.uid,b.uid],true):return false
	for p in [a,b]:
		if not w.visible_body(p) or not p.alive or p.hp<=0 or p.is_egg or p.attached!="" or p.has("rt_walk") or (p.has("rt_space") and not Realtime.AirSkill.Water.ready(p)) or not Realtime.supported(p) or not can_continue(p,continuation and p.uid==b.uid,true) or p.leisure_id!="" or p.play_partner!="" or not p.courtship.is_empty() or w.Defense.active(p) or w.rampage_ids.has(p.uid) or not continuation and int(p.get("spar_retry",0))>w.minute: return false
		if w.Birds.dependent(p) or not Realtime.native_ready(p): return false
	var f:=Realtime.Motor.point3(w,a); var t:=Realtime.Motor.point3(w,b)
	if f.distance_to(t)>192.0 or f.distance_to(t)<0.001 or not Realtime.AirSkill.Water.open_segment(w,f,t): return false
	if not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social"): return false
	var venue_flags:Dictionary={"airborne_combat":true,"spatial_bout":true}
	for p in [a,b]:
		if not Realtime.Program.prepare_innate_trial(w,p,venue_flags): return false
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var s:Dictionary={"id":id,"ids":[a.uid,b.uid],"slots":[a.cell.duplicate(),b.cell.duplicate()],"phase":"assemble","started":w.minute,"turn":0,"first":a.uid,"last_action":-1,"physical_spacing":true,"airborne_combat":true,"spatial_bout":true,"trainer_bout":trainer,"stages":{a.uid:{"def":0,"speed":0},b.uid:{"def":0,"speed":0}}}
	Realtime.face(a,Vector2(t.x-f.x,t.y-f.y)); Realtime.face(b,Vector2(f.x-t.x,f.y-t.y))
	w.duels[id]=s; w.duel_members_valid=false; Realtime.begin(w,s)
	w.event("spatial_battle_started",a.uid,{"session":id,"partner":b.uid,"source":Realtime.Motor.pack3(f),"target":Realtime.Motor.pack3(t)})
	return true
static func start_water(w,a:Dictionary,b:Dictionary)->bool:
	return Realtime.AirSkill.Water.start(w,a,b)
static func start_air(w,a:Dictionary,b:Dictionary,kind:String)->bool:
	if kind not in ["hunt","spar","nursery","territory"] or a.uid==b.uid or not w.realtime_combat_enabled or not w.continuous_space_enabled or not load_types(): return false
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid);w.wake_cohort_actor(b.uid)
	if (not Profiles.flies(a) if kind in ["spar","hunt"] else not Profiles.bird(a)) or not Realtime.supported(a) or not Realtime.supported(b) or w.Birds.dependent(a) or w.Birds.dependent(b): return false
	if w.duel_of(a.uid)!="" or w.duel_of(b.uid)!="" or not Realtime.native_ready(a): return false
	if (not w.Birds.contact_ready(w,a) if kind=="hunt" and w.expanded_formal_kanto else a.energy<40) or b.hp<=0 or not a.alive or not b.alive: return false
	for p in [a,b]:
		if p.attached!="" or p.has("rt_space") or p.has("rt_walk") or p.has("rt_air"): return false
	var source:=Realtime.Motor.point3(w,a); var target:=Realtime.Motor.point3(w,b)
	if source.z<=0.0 and target.z<=0.0: return false
	if source.distance_to(target)>192.0 or not w.Habitat.sight_clear(w,source,target): return false
	if kind=="hunt":
		if not Profiles.prey_for(a,b) or a.get("bird_hunt",{}).get("prey","")!=b.uid or a.bird_hunt.caught or not w.Birds.population_allows_hunt(w,a) or w.Defense.concealed(w,b): return false
	elif kind=="spar":
		if not Profiles.flies(b) or source.z<=0.0 or target.z<=0.0 or not can_continue(a,false,true) or not can_continue(b,false,true) or not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social") or int(a.get("spar_retry",0))>w.minute or int(b.get("spar_retry",0))>w.minute: return false
		if w.Birds.dependent(a) or w.Birds.dependent(b) or not a.courtship.is_empty() or not b.courtship.is_empty() or a.leisure_id!="" or b.leisure_id!="": return false
	elif not Profiles.bird(b) or not w.Birds.conflict_authorized(w,a,b,kind): return false
	if kind=="hunt" and CohortConflict.resolve_hostile(w,a,b,"predation","air"):return true
	if kind=="spar" and CohortConflict.resolve(w,a,b,{},"air"):return true
	if not w.admit_combat([a.uid,b.uid],kind!="spar"):return false
	if kind=="spar":
		for p in [a,b]:
			if not Realtime.Program.prepare_innate_trial(w,p,{"airborne_combat":true}): return false
	for p in [a,b]:
		w.Social.cancel(w,p); w.Leisure.remove(w,p,"danger" if kind!="spar" else "spar"); w.Courtship.cancel(w,p)
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var s:Dictionary={"id":id,"ids":[a.uid,b.uid],"slots":[a.cell.duplicate(),b.cell.duplicate()],"phase":"assemble","started":w.minute,"turn":0,"first":a.uid,"last_action":-1,"physical_spacing":true,"airborne_combat":true,"stages":{a.uid:{"def":0,"speed":0},b.uid:{"def":0,"speed":0}}}
	if kind=="hunt": s.predator=a.uid
	elif kind!="spar": s.bird_conflict=kind
	w.duels[id]=s; w.duel_members_valid=false; Realtime.begin(w,s)
	w.event("hunt_contact_started" if kind=="hunt" else "bird_air_battle_started",a.uid,{"prey":b.uid,"partner":b.uid,"kind":kind,"session":id})
	return true
static func stage(value:int)->float:
	return (2.0+value)/2.0 if value>=0 else 2.0/(2.0-value)
static func effectiveness(w,a:Dictionary,b:Dictionary,type:String)->float:
	if Realtime.Program.AbilityEffects.immune_element(w,a,b,type):return 0.0
	var force:bool=type=="GROUND" and Realtime.Program.EnvironmentSkill.forced_ground(w.duels.get(w.duel_of(b.uid),{}),b.uid)
	if type=="GROUND" and not force and (Realtime.Program.AbilityEffects.defender_ability(w,a,b)=="LEVITATE" or not Realtime.Program.EnvironmentSkill.magnetic(w.duels.get(w.duel_of(b.uid),{}),b.uid).is_empty()):return 0.0
	var s:Dictionary=w.duels.get(w.duel_of(b.uid),{})
	var rule:="grounded" if force else "identified_ghost" if not Realtime.Program.EnvironmentSkill.active(s,"target:identified_ghost:"+b.uid).is_empty() else "identified_dark" if not Realtime.Program.EnvironmentSkill.active(s,"target:identified_dark:"+b.uid).is_empty() else ""
	return effectiveness_types(Realtime.TransformSkill.types(w,b),type,Realtime.TransformSkill.ability(a,w),rule)
static func effectiveness_types(defenders:Array,type:String,ability:String="",rule:String="")->float:
	if not load_types(): return 0.0
	var mult:=1.0
	for defender in defenders:
		if rule=="water_weakness" and type=="ICE" and defender=="WATER":mult*=2.0;continue
		var row:Dictionary=type_chart.get(defender,{})
		if type in row.get("immunities",[]) and not (rule=="grounded" and type=="GROUND" and defender=="FLYING" or (rule=="identified_ghost" or ability=="SCRAPPY") and type in ["NORMAL","FIGHTING"] and defender=="GHOST" or rule=="identified_dark" and type=="PSYCHIC" and defender=="DARK"): return 0.0
		if type in row.get("weaknesses",[]): mult*=2.0
		if type in row.get("resistances",[]): mult*=0.5
	if mult<1.0 and ability=="TINTEDLENS": mult*=2.0
	return mult
static func choose(w,a:Dictionary,s:Dictionary)->String:
	var options:=moves(w,a); var best:=""; var score:=-1.0
	for id in options:
		var m:Dictionary=w.individual.catalog.get_record("moves",id)
		var value:float=float(m.base_damage)
		if id=="HARDEN" and int(s.stages[a.uid].def)<1: value=24+float(a.hp)/float(w.individual.stats(a).HP)*30
		var other:String=s.ids[1] if a.uid==s.ids[0] else s.ids[0]
		if id=="STRINGSHOT" and int(s.stages[other].speed)>=-2: value=20+float(Traits.traits(a).curiosity)*30
		if value>score: best=id; score=value
	return best
static func turn(w,s:Dictionary,a:Dictionary,b:Dictionary,id:String)->bool:
	if not w.duels.has(s.get("id","")) or not is_same(w.duels[s.id],s) or s.phase!="fight" or a.uid not in s.ids or b.uid not in s.ids or a.uid==b.uid: return false
	if int(s.get("last_action",-1))>=w.minute: return false
	if (int(s.turn)%2==0 and a.uid!=s.first) or (int(s.turn)%2==1 and a.uid==s.first): return false
	if not is_same(w.animals[a.uid],a) or not is_same(w.animals[b.uid],b): return false
	if not can_continue(a) or not can_continue(b) or id not in moves(w,a) or not legal_spacing(a,b,w.pos(b.cell)-w.pos(a.cell),bool(s.get("physical_spacing",false))): return false
	if w.spatial_motion_enabled and (a.attached!="" or b.attached!="" or w.SpatialMotion.airborne(a) or w.SpatialMotion.airborne(b)): return false
	# Exact catalog data and shared stats; bounded sparring formula, not a
	# claim of porting every original Essentials battle modifier.
	var m:Dictionary=w.individual.catalog.get_record("moves",id)
	var old_pp:=0
	for move in a.moves:
		if move.id==id: old_pp=int(move.pp); break
	Social.face(w,a,b); Social.face(w,b,a)
	a.activity=SUPPORTED[id]; a.target=b.uid
	a.battle_action_minute=w.minute
	b.activity="game_ready"; b.target=a.uid
	var accuracy:float=float(m.accuracy)*(1.3 if Realtime.TransformSkill.ability(a,w)=="COMPOUNDEYES" else 1.0)
	var landed:bool=(m.accuracy==0 or w.rng.randf()*100.0<accuracy) and w.SpatialMotion.attack_corridor(w,a,b,id)
	var amount:=0; var before:int=b.hp; var effect:="miss"
	if landed:
		if id=="HARDEN":
			s.stages[a.uid].def=mini(6,int(s.stages[a.uid].def)+1); effect="defense"
		elif id=="STRINGSHOT":
			s.stages[b.uid].speed=maxi(-6,int(s.stages[b.uid].speed)-2); effect="speed"
		else:
			var mult:=effectiveness(w,a,b,str(m.type))
			if mult>0:
				var aa:Dictionary=w.individual.stats(a); var bb:Dictionary=w.individual.stats(b)
				var attack:float=aa.ATTACK if int(m.category)==0 else aa.SPECIAL_ATTACK
				var defense:float=float(bb.DEFENSE)*stage(int(s.stages[b.uid].def)) if int(m.category)==0 else float(bb.SPECIAL_DEFENSE)
				var stab:=1.5 if m.type in w.individual.species(a).types else 1.0
				var base:=floorf(floorf((floorf(2*float(a.level)/5)+2)*float(m.base_damage)*attack/maxf(1,defense))/50)+2
				amount=maxi(1,floori(base*stab*mult*float(w.rng.randi_range(85,100))/100.0))
				if not w.apply_battle_hit(s.id,int(s.turn),a.uid,b.uid,id,before,amount): return false
				effect="damage"; amount=before-int(b.hp)
			else: effect="immune"
	for move in a.moves:
		if move.id==id: move.pp=old_pp-1; break
	var serial:int=int(w.totals.get("battle_serial",0))+1; w.totals.battle_serial=serial
	var receipt:Dictionary={"serial":serial,"session":s.id,"turn":s.turn,"move":id,"target":b.uid,"from":a.cell.duplicate(),"to":b.cell.duplicate(),"effect":effect,"hp_before":before,"hp_after":int(b.hp),"damage":amount,"pp_before":old_pp,"pp_after":old_pp-1,"physical_spacing":s.get("physical_spacing",false)}
	receipt.merge(size_receipt(a,b,bool(s.get("physical_spacing",false))))
	var displaced:Dictionary=w.SpatialMotion.knockback(w,a,b,id,amount)
	if not displaced.is_empty(): receipt.knockback=displaced
	w.event("battle_action",a.uid,receipt)
	NutritionSize.pay_energy(a,maxf(0,float(a.energy)-1.5)); NutritionSize.pay_energy(b,maxf(0,float(b.energy)-0.5))
	for p in [a,b]:
		p.entertainment=minf(100,float(p.entertainment)+3.0); p.social=minf(100,float(p.social)+2.0); Traits.practice(p,"sparring",5)
		Relations.contact(p,b.uid if p.uid==a.uid else a.uid,5,w.minute)
	s.turn=int(s.turn)+1; s.last_action=w.minute
	if displaced.get("result","")=="displaced": s.phase="reposition"
	return true
static func finish(w,id:String,result:String)->void:
	if not w.duels.has(id): return
	w.motion_grid.clear()
	var s:Dictionary=w.duels[id]
	var rt:bool=s.phase=="realtime"
	if rt:
		Realtime.finish_pending(w,s)
		for uid in s.ids:Realtime.Command.cancel_pending(w,s,uid,"battle_ended")
	elif w.continuous_space_enabled:
		for uid in s.ids: w.Motor.cancel_navigation(w.animals[uid])
	w.duels.erase(id)
	w.duel_members_valid=false
	if rt: Realtime.EntityRuntime.prune(w)
	if rt:w.Trainer.settle_payday(w,s,result)
	w.Experience.settle_combat(w,s,result)
	if rt and int(s.turn)>0 and result in ["knockout","round_limit","interrupted"]:
		for uid in s.ids:
			if not s.rt.get("retired",{}).has(uid):Realtime.Program.AbilityEffects.pickup(w,w.animals[uid],id)
	var replacement:Dictionary=s.get("rt",{}).get("switch_request",{})
	if not replacement.is_empty() and w.Trainer.settle_switch(w,s,replacement):return
	for uid in s.ids: Realtime.Program.prune_chain(w,w.animals[uid])
	if s.has("competition"):
		w.Competition.settle(w,s,result)
		return
	if s.has("rampage"):
		var attacker:Dictionary=w.animals[s.rampage]
		var victim:Dictionary=w.animals[s.ids[1]]
		if result=="knockout" and victim.alive and victim.hp==0 and attacker.alive and attacker.hp>0 and w.events.any(func(e):return e.kind=="hit" and e.uid==victim.uid and e.data.get("session")==id and e.data.get("attacker")==attacker.uid and e.data.get("hp_after",-1)==0):
			w.die(victim,"battle",attacker.uid)
			w.event("rampage_kill",attacker.uid,{"target":victim.uid,"session":id})
		w.Rampage.settled(w,s,result)
		w.event("rampage_bout_ended",s.rampage,{"session":id,"target":s.ids[1],"result":result,"actions":s.turn})
		return
	if s.get("hostile",false):
		for uid in s.ids: w.animals[uid].spar_retry=w.minute+COOLDOWN
		if s.has("pack_prey"):settle_pack_hunt(w,s,result)
		elif Realtime.Group.ecological_contest(s):w.Competition.settle_group(w,s,result)
		w.event("group_conflict_ended",s.ids[0],{"session":id,"result":result,"participants":s.ids.duplicate()})
		return
	if s.has("predator"):
		var predator:Dictionary=w.animals[s.predator]; var prey:Dictionary=w.animals[s.ids[1]]
		w.Birds.learn_contact(w,predator,prey,id)
		if result=="knockout" and prey.hp==0 and predator.hp>0 and predator.has("bird_hunt") and predator.bird_hunt.prey==prey.uid:
			predator.bird_hunt.caught=true; prey.caught_by=predator.uid
			w.event("hunt_caught",predator.uid,{"prey":prey.uid,"session":id})
			if w.Birds.formal_hunts(w) and prey.alive and w.events.any(func(e):return e.kind=="hit" and e.uid==prey.uid and e.data.get("session")==id and e.data.get("attacker")==predator.uid and e.data.get("hp_after",-1)==0):
				prey.predation_consumed=true
				w.die(prey,"predation",predator.uid)
				w.event("hunt_kill",predator.uid,{"prey":prey.uid,"session":id})
				# The carcass owner enforces physical contact and debits actual mass.
				var fed:bool=w.Meat.eat_ground(w,predator,prey)
				w.Birds.end_hunt(w,predator,"fed" if fed else "meat_left")
				if not fed and prey.has("meat") and not prey.meat.lots.is_empty():
					# Keep the actual kill as the next feeding destination.
					predator.target=prey.uid
		elif w.Birds.unsafe_contact(w,predator,prey):
			w.Birds.end_hunt(w,predator,"unsafe_contact")
		elif not (w.Birds.formal_hunts(w) and result in ["interrupted","round_limit"] and predator.alive and predator.hp>0 and prey.alive and prey.hp>0 and predator.get("bird_hunt",{}).get("prey","")==prey.uid and w.minute-int(predator.bird_hunt.started)<=(150 if w.Birds.formal_hunts(w) else 90) and predator.energy>=35 and (predator.hunger<95 and predator.thirst<70 or w.Birds.urgent_hunt(w,predator))):
			w.Birds.end_hunt(w,predator,result)
		w.event("hunt_contact_ended",predator.uid,{"session":id,"result":result,"actions":s.turn})
		return
	if s.has("defender"):
		var defender:Dictionary=w.animals[s.defender]
		var enemy:Dictionary=w.animals[s.ids[1]]
		if defender.get("defense",{}).get("kind") in ["enemy","predator"]:
			var landed:=false
			for e in w.events:
				if e.kind=="hit" and e.uid==enemy.uid and e.data.get("session")==id and e.data.get("attacker")==defender.uid and e.data.get("amount",0)>0: landed=true; break
			if landed:
				w.Birds.end_hunt(w,enemy,"driven_off")
				if enemy.hp>0: w.Defense.alert(w,enemy,defender.uid,w.pos(defender.cell),"hit")
				w.event("enemy_driven_off",defender.uid,{"source":enemy.uid,"session":id})
		w.event("defense_counter_ended",s.defender,{"session":id,"result":result,"actions":s.turn})
		return
	if s.has("bird_conflict"):
		var defender:Dictionary=w.animals[s.ids[0]]; var intruder:Dictionary=w.animals[s.ids[1]]
		for uid in s.ids: w.animals[uid].spar_retry=w.minute+COOLDOWN
		var driven:bool=intruder.hp==0 and defender.hp>0
		if driven:
			intruder.bird_avoid={"source":defender.uid,"until":w.minute+180,"cell":defender.cell.duplicate(),"kind":s.bird_conflict}
			if s.bird_conflict=="territory":
				defender.bird_territory_wins=int(defender.get("bird_territory_wins",0))+1
				w.Tribes.Strategy.record(w,defender,intruder,{"kind":"territory","center":defender.cell})
		elif defender.hp==0 and intruder.hp>0 and s.bird_conflict=="territory":
			w.Tribes.Strategy.record(w,intruder,defender,{"kind":"territory","center":defender.cell})
		w.event("bird_conflict_ended",defender.uid,{"session":id,"kind":s.bird_conflict,"opponent":intruder.uid,"result":result,"driven":driven})
		return
	for uid in s.ids:
		var a:Dictionary=w.animals[uid]
		# A cancelled rendezvous with no committed combat is not a full bout.
		# Biological readiness and mutual willingness still gate any retry.
		var recovery:int=180 if s.get("research_pair",false) and int(s.turn)>0 and Vitals.percent(a)>=85 and not Injury.needs_rest(a) else COOLDOWN
		a.spar_retry=w.minute+(120 if w.spatial_motion_enabled and int(s.turn)==0 and result not in ["knockout","round_limit"] else recovery)
		# A completed observation can be retained as a mastered technique
		# without spending an extra entire bout merely on the equip action.
		if s.get("research_pair",false) and int(a.get("skill_research",{}).get("hits",0))>=Realtime.Program.MASTERY_HITS and not a.skill_research.equipped:
			Realtime.Program.equip(w,a,true)
		var peers:Array=s.ids.filter(func(other):return other!=uid)
		w.event("spar_finished" if result in ["knockout","round_limit"] else "spar_cancelled",uid,{"session":id,"result":result,"actions":s.turn,"partner":peers[0],"participants":s.ids.duplicate()} if s.get("group",false) else {"session":id,"result":result,"actions":s.turn,"partner":peers[0]})
		if result in ["knockout","round_limit"]:
			for other in peers: Relations.contact(a,other,0,w.minute,true)
	if result in ["knockout","round_limit"]: w.totals.spar_completed=int(w.totals.get("spar_completed",0))+1
	else: w.totals.spar_cancelled=int(w.totals.get("spar_cancelled",0))+1
	if rt:
		for group in w.tribes.values():
			if group.get("challenge",{}).get("session","")==id: w.Tribes.resolve_challenge(w,group)
static func tick(w)->void:
	var keys:Array=w.duels.keys(); keys.sort()
	for id in keys:
		var s:Dictionary=w.duels[id]; var a:Dictionary=w.animals[s.ids[0]]; var b:Dictionary=w.animals[s.ids[1]]
		if s.phase=="realtime": continue
		if not can_continue(a,false,w.realtime_combat_enabled) or not can_continue(b,false,w.realtime_combat_enabled) or w.minute-int(s.started)>75: finish(w,id,"interrupted"); continue
		if s.phase in ["assemble","reposition"]:
			var arrived:=true
			for i in range(2):
				var p:Dictionary=w.animals[s.ids[i]]; var goal:Vector2i=w.pos(s.slots[i])
				if goal==w.player_obstacle or not w.walkable(goal): arrived=false; break
				if p.has("rt_walk") or p.has("rt_space") or p.has("rt_air"): arrived=false; continue
				if w.pos(p.cell)!=goal: w.approach(p,{"id":id,"goal":goal},"fly" if Profiles.flies(p) else "seek_play"); arrived=false
				elif w.spatial_motion_enabled and not w.SpatialMotion.arrive(w,p,goal): arrived=false
			if not arrived:
				# Re-evaluate a blocked venue only after a real bounded attempt,
				# and never extend the original session's 75-minute deadline.
				if w.spatial_motion_enabled and w.minute-int(s.started)>=20 and w.minute%15==0 and (int(a.get("space_wait",0))>=2 or int(b.get("space_wait",0))>=2 or w.pos(s.slots[0])==w.player_obstacle or w.pos(s.slots[1])==w.player_obstacle):
					var replacement:=spatial_venue(w,a,b)
					if not replacement.is_empty() and replacement!=s.slots:
						s.slots=replacement; w.event("spar_venue_changed",a.uid,{"session":id,"slots":replacement.duplicate(true)})
				continue
			Social.face(w,a,b); Social.face(w,b,a)
			a.activity="game_ready"; b.activity="game_ready"
			if s.phase=="assemble": s.first=a.uid if w.individual.stats(a).SPEED>=w.individual.stats(b).SPEED else b.uid
			if w.realtime_combat_enabled and s.phase=="assemble": Realtime.begin(w,s); continue
			s.phase="fight"; s.last_action=w.minute
			continue
		if w.pos(a.cell)!=w.pos(s.slots[0]) or w.pos(b.cell)!=w.pos(s.slots[1]): finish(w,id,"left_venue"); continue
		# Every pair of actions re-evaluates speed stages for the next round.
		if int(s.turn)%2==0:
			var sa:float=float(w.individual.stats(a).SPEED)*stage(int(s.stages[a.uid].speed))
			var sb:float=float(w.individual.stats(b).SPEED)*stage(int(s.stages[b.uid].speed))
			s.first=a.uid if sa>=sb else b.uid
		var actor:Dictionary=w.animals[s.first] if int(s.turn)%2==0 else b if s.first==a.uid else a
		var target:Dictionary=b if actor.uid==a.uid else a
		var move:=choose(w,actor,s)
		if move=="" or not turn(w,s,actor,target,move): finish(w,id,"no_move"); continue
		if target.hp==0: finish(w,id,"knockout")
		elif int(s.turn)>=MAX_ACTIONS: finish(w,id,"round_limit")
		elif not can_continue(actor) or not can_continue(target): finish(w,id,"interrupted")
	# Autonomous opportunity, not a scripted combat event. At most one new
	# bout per quarter hour; biological/relationship/venue gates remain strict.
	if w.work_limits_enabled() and w.work_combat_count()+2>w.WORK_COMBAT_LIMIT-4:return
	if w.minute%15!=0: return
	var ids:Array=w.animals.keys(); ids.sort()
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if not eligible(w,a) or float(Traits.traits(a).courage)<0.40: continue
		var research:=Realtime.Program.wants_research(w,a)
		if a.entertainment>70 and not research: continue
		var exercise_interest:float=float(Traits.interest(a,"exercise"))*(1.0-float(a.activity_saturation.exercise)/100.0)
		if exercise_interest+float(Traits.traits(a).courage)*0.8<1.0: continue
		for other in ids:
			if other==uid: continue
			var b:Dictionary=w.animals[other]
			if not eligible(w,b) or a.species_id!=b.species_id or w.distance(w.pos(a.cell),w.pos(b.cell))>5: continue
			if (b.entertainment>80 and not research and not Realtime.Program.wants_research(w,b)) or float(Traits.traits(b).courage)<0.35: continue
			if float(Traits.interest(b,"exercise"))*(1.0-float(b.activity_saturation.exercise)/100.0)+float(Traits.traits(b).courage)*0.8<0.85: continue
			if w.realtime_combat_enabled and (w.minute%120==0 or research or Realtime.Program.wants_research(w,b)) and Traits.willing(a,b,"social") and Traits.willing(b,a,"social") and not venue(w,a,b).is_empty():
				Realtime.Program.prepare_autonomous(w,a)
				Realtime.Program.prepare_autonomous(w,b)
				if Realtime.Program.area(str(a.get("skill_research",{}).get("recipe",{}).get("base",""))):
					for third in ids:
						if third!=uid and third!=other and start_group(w,[uid,other,third]): return
			if start(w,uid,other): return
static func valid(w,duels:Dictionary,actors:Dictionary,now:int,next_id:int)->bool:
	var used:Dictionary={}
	for id in duels:
		var s:Variant=duels[id]
		if not s is Dictionary or s.get("id")!=id or not id is String or not id.begins_with("spar:") or not id.get_slice(":",1).is_valid_int() or int(id.get_slice(":",1))>=next_id: return false
		if s.get("phase") not in ["assemble","fight","reposition","realtime"] or not s.get("ids") is Array or not s.get("slots") is Array or s.slots.size()!=s.ids.size() or not s.get("stages") is Dictionary: return false
		if s.has("group"):
			if s.group!=true or not Realtime.Group.size_valid(s.ids.size(),s.get("hostile",false)) or s.phase!="realtime" or s.has("cave") or s.has("airborne_combat") or s.has("predator") or s.has("defender") or s.has("bird_conflict") or not s.get("physical_spacing",false): return false
		elif s.ids.size()!=2: return false
		if s.has("rampage") and (s.rampage!=s.ids[0] or s.phase!="realtime" or s.has("group") or s.has("defender") or s.has("predator") or s.has("bird_conflict") or s.has("cave") or not s.get("physical_spacing",false) or not actors.has(s.ids[0]) or not actors.has(s.ids[1]) or w.distance(w.pos(s.slots[0]),w.pos(s.slots[1]))>6): return false
		if s.has("hostile") and (s.hostile!=true or not s.get("group",false) or not s.get("conflict_edges") is Array or s.conflict_edges.is_empty()): return false
		if s.has("pack_prey"):
			if not s.get("hostile",false) or s.ids.size()<2 or (s.pack_prey not in s.ids or s.pack_prey==s.ids[0]) or not actors.has(s.pack_prey) or s.conflict_edges.size()!=s.ids.size()-1:return false
			if not actors.has(s.ids[0]):return false
			var leader:Dictionary=actors[s.ids[0]]
			if w.Birds.raid_center(leader).is_empty():return false
			for uid in s.ids:
				if uid==s.pack_prey:continue
				if not actors.has(uid) or not Profiles.prey_for(actors[uid],actors[s.pack_prey]) or actors[uid].get("bird_hunt",{}).get("prey")!=s.pack_prey or not s.conflict_edges.has({"source":uid,"target":s.pack_prey,"self_intent":true}):return false
				if w.Birds.raid_center(actors[uid])!=w.Birds.raid_center(leader) or w.HomeRanges.family(w,actors[uid])!=w.HomeRanges.family(w,leader):return false
		if s.has("competition") and (s.phase!="realtime" or s.ids.size()!=2 or not s.competition is Dictionary or s.has("group") or s.has("predator") or s.has("defender") or s.has("rampage") or s.has("bird_conflict") or s.has("airborne_combat") or s.has("cave") or not s.get("physical_spacing",false)): return false
		if not integral(s.get("turn")) or not integral(s.get("started")) or int(s.turn)<0 or int(s.turn)>(Realtime.MAX_RECORD_ATTACKS if s.phase=="realtime" and Realtime.open_fight(s) else MAX_ACTIONS if s.phase=="realtime" else MAX_ACTIONS-1) or int(s.started)<0 or int(s.started)>now or (s.phase!="realtime" and now-int(s.started)>75): return false
		if not integral(s.get("last_action",-1)) or int(s.get("last_action",-1))>now: return false
		if s.has("hit_turn") and (not integral(s.hit_turn) or int(s.hit_turn)<0 or int(s.hit_turn)>=int(s.turn)): return false
		if s.phase=="assemble" and (s.turn!=0 or s.get("first")!=""): return false
		if s.phase in ["fight","reposition","realtime"] and s.get("first") not in s.ids: return false
		if s.phase=="realtime" and not Realtime.valid(w,s,actors): return false
		if s.has("defender"):
			if s.phase!="realtime" or s.defender!=s.ids[0] or not actors.has(s.defender) or s.turn>1: return false
			var defense:Dictionary=actors[s.defender].get("defense",{})
			if defense.get("kind") not in ["hit","enemy","predator"] or defense.get("source")!=s.ids[1] or defense.get("phase")!="counter" or not defense.get("countered",false): return false
			if defense.kind in ["enemy","predator"] and not w.Defense.natural_enemy(actors[s.ids[0]],actors[s.ids[1]]): return false
		if s.has("predator"):
			if s.has("defender") or s.phase!="realtime" or s.predator!=s.ids[0] or not actors.has(s.predator) or not actors.has(s.ids[1]): return false
			if not Profiles.prey_for(actors[s.predator],actors[s.ids[1]]) or actors[s.predator].get("bird_hunt",{}).get("prey","")!=s.ids[1]: return false
		if s.has("water_combat"):
			if s.water_combat!=true or not s.get("airborne_combat",false) or s.phase!="realtime" or s.has("predator") or s.has("bird_conflict") or s.has("defender") or not w.continuous_space_enabled or not s.ids.all(func(uid):return Realtime.AirSkill.Water.submerged(actors[uid])): return false
		elif s.has("airborne_combat"):
			if s.airborne_combat!=true or s.phase!="realtime" or s.has("defender") or (not s.get("spatial_bout",false) and (not Profiles.flies(actors[s.ids[0]]) or (not s.has("predator") and not Profiles.flies(actors[s.ids[1]])))): return false
		if s.has("spatial_bout") and (s.spatial_bout!=true or not s.has("trainer_bout") or not s.get("airborne_combat",false) or s.has("water_combat") or not w.continuous_space_enabled): return false
		if s.has("bird_conflict") and (not s.get("airborne_combat",false) or s.has("predator") or s.bird_conflict not in ["nursery","territory"]): return false
		if s.phase!="realtime" and s.has("rt"): return false
		if s.phase=="reposition" and (s.turn<1 or not s.get("physical_spacing",false)): return false
		for i in range(s.ids.size()):
			var uid:Variant=s.ids[i]; var p:Variant=s.slots[i]
			if not actors.has(uid) or used.has(uid) or not p is Array or p.size()!=2 or not w.inside(w.pos(p)): return false
			var a:Dictionary=actors[uid]
			if (s.phase!="realtime" and not can_continue(a,false,s.phase=="assemble" and w.realtime_combat_enabled)) or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty(): return false
			if s.phase=="fight" and a.cell!=p: return false
			var st:Variant=s.stages.get(uid)
			if not st is Dictionary or not integral(st.get("def")) or not integral(st.get("speed")) or int(st.def) not in range(0,7) or int(st.speed) not in range(-6,1): return false
			used[uid]=true
		if s.has("physical_spacing") and not s.physical_spacing is bool: return false
		if s.has("cave") and (s.phase!="realtime" or s.has("airborne_combat") or s.has("predator") or s.has("defender") or s.has("bird_conflict") or not s.cave is String): return false
		if s.get("group",false):
			for uid in s.ids:
				if not s.get("hostile",false) and actors[uid].species_id!=actors[s.ids[0]].species_id: return false
		elif s.has("competition"):
			if not w.Competition.valid_slots(w,s): return false
		elif not s.has("rampage") and not s.get("airborne_combat",false) and ((actors[s.ids[0]].species_id!=actors[s.ids[1]].species_id and not s.has("trainer_bout") and not s.has("predator") and not s.has("defender") and not (s.get("research_pair",false) and research_pair(actors[s.ids[0]],actors[s.ids[1]],s.get("rt",{}).get("ending")=="knockout" and (actors[s.ids[0]].hp==0 or actors[s.ids[1]].hp==0)))) or not legal_spacing(actors[s.ids[0]],actors[s.ids[1]],w.pos(s.slots[1])-w.pos(s.slots[0]),bool(s.get("physical_spacing",false)))): return false
		if s.has("field_trainer") and (not s.field_trainer is String or s.field_trainer=="" or not (s.has("cave") or s.has("water_combat")) or actors[s.ids[0]].get("trainer_id","")!=s.field_trainer or actors[s.ids[1]].get("trainer_id","")==s.field_trainer): return false
		if s.has("trainer_bout") and (not s.trainer_bout is String or s.trainer_bout=="" or not actors.has(s.ids[0]) or actors[s.ids[0]].get("trainer_id","")!=s.trainer_bout or actors[s.ids[1]].get("trainer_id","")==s.trainer_bout or s.has("group") or s.has("research_pair") or s.has("predator") or s.has("defender") or s.has("rampage") or s.has("cave") or s.has("competition") or (s.get("airborne_combat",false) and not s.get("spatial_bout",false))): return false
		if s.has("research_pair") and (s.research_pair!=true or not w.realtime_combat_enabled or s.has("group") or s.has("predator") or s.has("defender") or s.has("rampage") or s.has("airborne_combat") or not research_pair(actors[s.ids[0]],actors[s.ids[1]],s.get("rt",{}).get("ending")=="knockout" and (actors[s.ids[0]].hp==0 or actors[s.ids[1]].hp==0))): return false
	return next_id>=1
static func integral(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and v==floor(float(v))
static func valid_receipts(w,receipts:Array,actors:Dictionary,totals:Dictionary,now:int)->bool:
	var counters:Dictionary={"hit":0,"battle_action":0}; var rt_results:Dictionary={}; var releases:Dictionary={}
	var last_hit:Dictionary={};var last_sturdy:=0
	var partner_actions:Dictionary={};var partner_guards:Dictionary={};var first_partner_action:=0
	var evades:Dictionary={}; var guards:Dictionary={}; var material_used:Dictionary={}; var delivery_partial:Dictionary={}
	for field in ["hit_serial","battle_serial"]:
		if not integral(totals.get(field,0)) or totals.get(field,0)<0: return false
	for e in receipts:
		if not e is Dictionary or not e.get("kind") is String or not integral(e.get("minute")) or e.minute<0 or e.minute>now or not e.get("data") is Dictionary: return false
		if e.kind=="rt_evade_started":
			var d:Dictionary=e.data
			if not actors.has(e.get("uid")) or not actors.has(d.get("opponent")) or e.uid==d.opponent or not d.get("session") is String or not d.session.begins_with("spar:") or not Realtime.Stamina.valid_cost(d,"EVADE"): return false
			for k in ["intent","first","identify","react","decide","tick"]:
				if not integral(d.get(k)) or d[k]<0 or d[k]>Realtime.MAX_RECORD_TICKS: return false
			if d.intent>d.first or d.first>d.react or d.first>d.identify or d.identify>d.first+8 or d.identify>d.decide or d.react>d.decide or d.decide>d.tick or not Realtime.Motor.valid_triple(d.get("from"),Coordinates.MAX_COORD) or not Realtime.Motor.valid_triple(d.get("direction"),1.0): return false
			var key:String=d.session+":"+e.uid+":"+str(int(d.intent))
			if evades.has(key): return false
			evades[key]=true
		if e.kind=="rt_move_released" and e.data.has("resource"):
			var d:Dictionary=e.data
			if not actors.has(e.get("uid")) or not d.get("session") is String or not d.session.begins_with("spar:") or not Realtime.Program.FORMS.has(d.get("move")) or not integral(d.get("attack")) or d.attack<1 or d.attack>Realtime.MAX_RECORD_ATTACKS or not integral(d.get("tick")) or d.tick<1 or d.tick>Realtime.MAX_RECORD_TICKS or not Realtime.Stamina.valid_cost(d,str(d.move)): return false
			var key:String=d.session+":"+str(int(d.attack))
			if d.has("program") and (not Realtime.Program.valid_program(d.program) or d.program.base!=d.move): return false
			if not Realtime.Stamina.proof_control(actors[e.uid],d):return false
			if Realtime.Program.spatial_shift(str(d.move)):
				if not Realtime.Motor.valid_pair(d.get("space_origin"),maxf(w.map_width,w.map_height)*32.0) or not Realtime.Motor.valid_pair(d.get("space_heading"),1.0) or absf(Realtime.Motor.unpack(d.space_heading).length()-1.0)>0.001: return false
			elif d.has("space_origin") or d.has("space_heading"): return false
			if Realtime.Program.Capability.internal(str(d.move)) and not d.has("program"): return false
			if d.has("native_origin") and (d.native_origin!=true or not Realtime.Program.native_valid(w,d.get("program")) or d.has("copy_origin") or d.has("transform_origin")): return false
			if releases.has(key): return false
			releases[key]=e
		if e.kind in ["grip_escape","grip_released"] and not Realtime.Grip.valid_event(e,actors): return false
		if e.kind=="skill_selfcare" and not Realtime.Recovery.valid_selfcare(w,e,actors): return false
		if e.kind=="skill_excavation" and not w.Caves.valid_excavation(e,actors): return false
		if e.kind in ["skill_irrigation","skill_thaw","skill_deposit"] and not w.SkillWork.valid_receipt(w,e,actors): return false
		if e.kind=="skill_material_contact":
			var d:Dictionary=e.data
			if not Realtime.Carrier.Reactions.valid_event(w,e,actors,releases,material_used,delivery_partial): return false
		if e.kind=="skill_area_contact" and not Realtime.Group.valid_effect_receipt(w,e,actors,releases):return false
		if e.kind=="ability_sturdy":
			var h:Dictionary=e.data
			if not actors.has(e.uid) or not actors.has(h.get("source")) or not integral(h.get("hit")) or h.hit<=last_sturdy or h.hit>int(totals.get("hit_serial",0)) or not integral(h.get("cap")) or h.cap<=1 or h.get("before")!=h.cap or h.get("after")!=1:return false
			if not last_hit.is_empty() and (last_hit.uid!=e.uid or last_hit.data.serial!=h.hit or last_hit.data.attacker!=h.source or last_hit.data.hp_before!=h.before or last_hit.data.hp_after!=h.after):return false
			last_sturdy=int(h.hit)
		if e.kind not in counters: continue
		var d:Dictionary=e.data
		if d.has("rt") and (not d.has("body_size") or not d.has("body_species") or not d.has("from") or not d.has("to") or not d.get("session") is String or not d.session.begins_with("spar:")): return false
		if not actors.has(e.get("uid")) or not integral(d.get("serial")) or int(d.serial)<=int(counters[e.kind]): return false
		var field:String="hit_serial" if e.kind=="hit" else "battle_serial"
		if int(d.serial)>int(totals.get(field,0)): return false
		if e.kind=="battle_action" and d.get("rt",{}).has("partner_guard"):
			if d.rt.get("reason")!="guard_blocked" or not d.get("target") is String or not Realtime.Program.Partner.valid_soft_guard(w,d):return false
			var g:Dictionary=d.rt.partner_guard
			var key:String=d.session+":"+d.target+":"+str(g.kind)
			if partner_guards.has(key):return false
			var prior:Dictionary=partner_actions.get(int(g.source),{})
			if prior.is_empty():
				if first_partner_action>0 and int(g.source)>=first_partner_action:return false
			elif prior.data.session!=d.session or prior.data.damage<=0 or prior.data.rt.tick!=g.tick:return false
			elif g.kind=="sky" and (prior.uid!=d.target or prior.data.move!="HYPERBEAM"):return false
			elif g.kind=="soft" and (prior.uid!=e.uid or prior.data.target!=d.target or prior.data.move!=d.move):return false
			partner_guards[key]=true
		if e.kind=="battle_action":
			if first_partner_action==0:first_partner_action=int(d.serial)
			partner_actions[int(d.serial)]=e
		counters[e.kind]=int(d.serial)
		if e.kind=="hit":
			last_hit=e
			# A player projection is deliberately not a duplicate world animal.
			# Its native hit receipt has its own paid-contact proof envelope.
			if d.has("player_contact"):
				if d.get("attacker")!="human:player" or d.get("fatal")!=false or d.get("session")!="" or d.has("rt") or d.has("world_field") or d.has("hostile") or not integral(d.get("amount")) or d.amount<=0 or not integral(d.get("hp_before")) or not integral(d.get("hp_after")) or d.hp_after<0 or d.hp_before-d.hp_after!=d.amount:return false
				var c:Variant=d.player_contact
				if not c is Dictionary or not Realtime.Program.valid_program(d.get("program",{})) or d.program.base!=d.get("move") or not c.get("payment") is Dictionary or c.payment.get("program")!=d.program or not Realtime.Stamina.valid_cost(c.payment,d.move):return false
				if not integral(c.get("age")) or c.age<1 or c.age>180 or not Realtime.Motor.valid_pair(c.get("point"),maxf(w.map_width,w.map_height)*32.0):return false
				for k in ["from","to"]:
					if not d.get(k) is Array or d[k].size()!=2 or not integral(d[k][0]) or not integral(d[k][1]) or not w.inside(w.pos(d[k])):return false
				continue
			if not actors.has(d.get("attacker")) or d.attacker==e.uid or not integral(d.get("amount")) or d.amount<=0 or not d.get("fatal") is bool: return false
			if d.has("hp_before") and (not integral(d.hp_before) or not integral(d.get("hp_after")) or d.hp_after<0 or d.hp_before-d.hp_after!=d.amount): return false
		else:
			if not actors.has(d.get("target")) or d.target==e.uid or (not SUPPORTED.has(d.get("move")) and not (Realtime.Program.FORMS.has(d.get("move","")) and d.has("rt"))) or d.get("effect") not in ["damage","miss","immune","defense","speed","heal","combo","debuff","morph","area_multi","copy","transform","status","branch_multi","space"]: return false
			for f in ["damage","hp_before","hp_after"]:
				if not integral(d.get(f)) or d[f]<0: return false
			if d.get("rt",{}).get("secondary",{}).get("kind") in ["heal_target","vital_share"]:
				if not Realtime.Secondary.valid_action(d):return false
			elif d.hp_before-d.hp_after!=d.damage or (d.effect=="damage")!=(d.damage>0): return false
			if d.has("resource"):
				if not d.has("rt") or not Realtime.Stamina.valid_cost(d,d.move) or not Realtime.Stamina.proof_control(actors[e.uid],d): return false
			else:
				if not integral(d.get("pp_before")) or not integral(d.get("pp_after")) or d.pp_after<0 or d.pp_before-d.pp_after!=1: return false
			if d.has("knockback"):
				var k:Variant=d.knockback
				if not k is Dictionary or not d.get("physical_spacing",false) or d.move not in ["TACKLE","GUST"] or d.damage<=0 or k.get("result") not in ["resisted","blocked","displaced"]: return false
				for n in [k.get("impulse"),k.get("distance")]:
					if not (n is int or n is float) or not is_finite(float(n)) or n<0: return false
				for f in ["from","to"]:
					if not k.get(f) is Array or k[f].size()!=2 or not integral(k[f][0]) or not integral(k[f][1]) or not w.inside(w.pos(k[f])): return false
				if k.from!=d.to: return false
				if not integral(k.get("hp_max")) or k.hp_max<d.hp_before: return false
				if not d.get("body_size") is Array or d.body_size.size()!=2 or not Profiles.supports_species(d.get("body_species","")): return false
				var source:Dictionary={"species_id":d.body_species,"size_value":d.body_size[0],"is_egg":false}
				var victim:Dictionary={"species_id":d.get("target_body_species",d.body_species),"size_value":d.body_size[1],"is_egg":false}
				if not Profiles.supports_species(victim.species_id): return false
				if not Profiles.Size.valid(source) or not Profiles.Size.valid(victim): return false
				var impulse:float=w.SpatialMotion.hit_impulse(source,victim,d.move,int(d.damage),int(k.hp_max))
				var distance:float=w.SpatialMotion.Dynamics.displacement(victim,impulse,Profiles.get_profile(victim))
				if absf(float(k.impulse)-impulse)>0.000002 or absf(float(k.distance)-distance)>0.000002 or (k.result=="resisted")!=(distance<1.0): return false
				var moved:bool=k.result=="displaced"
				if moved!=(w.distance(w.pos(k.from),w.pos(k.to))==1) or (not moved and k.from!=k.to): return false
				if moved and (k.distance<1.0 or w.pos(k.to)-w.pos(k.from)!=(w.pos(d.to)-w.pos(d.from)).sign()): return false
		for f in ["from","to"]:
			if not d.has(f): continue
			if not d[f] is Array or d[f].size()!=2 or not integral(d[f][0]) or not integral(d[f][1]) or not w.inside(w.pos(d[f])): return false
		if d.has("from") and d.has("to"):
			var delta:Vector2i=w.pos(d.to)-w.pos(d.from)
			# Historical receipts can predate evolution; preserve the old
			# one-cell contract. Extended receipts require a recorded venue.
			if d.has("body_size") or d.has("body_species"):
				if not d.get("physical_spacing",false) or not Profiles.supports_species(d.get("body_species","")) or not d.get("body_size") is Array or d.body_size.size()!=2: return false
				var first:String=d.attacker if e.kind=="hit" else e.uid; var second:String=e.uid if e.kind=="hit" else d.target
				var a:Dictionary={"species_id":d.body_species,"is_egg":false,"size_value":d.body_size[0]}; var b:Dictionary={"species_id":d.get("target_body_species",d.body_species),"is_egg":false,"size_value":d.body_size[1]}
				if d.get("rt",{}).has("payload_perception"):a.uid=first
				# Historical body uses the recorded species; learned energy knowledge
				# belongs to the canonical actor, not a fabricated temporary body.
				a.moves=actors[first].get("moves",[])
				a.energy_mastery=actors[first].get("energy_mastery",{})
				# Learned human techniques must survive historical-body reconstruction.
				if a.species_id==actors[first].get("species_id") and actors[first].has("human_mind"):
					a.human_mind=actors[first].human_mind
				if not Profiles.supports_species(b.species_id): return false
				if not Profiles.Size.valid(a) or not Profiles.Size.valid(b) or Profiles.Size.percentile(actors[first])!=Profiles.Size.percentile(a) or Profiles.Size.percentile(actors[second])!=Profiles.Size.percentile(b): return false
				if d.has("body_form"):
					if not d.body_form is Array or d.body_form.size()!=2: return false
					for factor in d.body_form:
						if not Realtime.Morph.valid_witness(factor): return false
					if not Realtime.Morph.neutral(d.body_form[0]): a.body_shape=Realtime.Morph.descriptor(d.body_form[0])
					if not Realtime.Morph.neutral(d.body_form[1]): b.body_shape=Realtime.Morph.descriptor(d.body_form[1])
				if d.has("rt"):
					if not Realtime.Program.FORMS.has(d.move) or not Profiles.get_profile(a).get("mobile",false) or not Realtime.valid_proof(w,d,a,b,e.kind=="hit" or d.get("effect")=="damage"): return false
					var key:String=str(d.get("session",""))+":"+str(int(d.rt.attack))+":"+str(e.kind)
					if d.rt.get("branch_partial",false):
						var branch:=int(Realtime.Program.Branch.contact(d.rt).branch)
						var paid_id:String=d.session+":"+str(int(d.rt.attack))
						if material_used.has(paid_id+":"+str(branch)): return false
						key+=":"+str(Realtime.Program.Delivery.contact_index(d.program,Realtime.Program.Branch.contact(d.rt)))
						if e.kind=="battle_action":
							var rows:Array=delivery_partial.get(paid_id,[])
							rows.append(Realtime.Program.Branch.row(d,0)); delivery_partial[paid_id]=rows
					if e.kind=="hit" and d.rt.has("combo_strike"): key+=":"+str(int(d.rt.combo_strike.index))
					if e.kind=="hit" and d.rt.get("area_strike",false): key+=":"+e.uid
					if rt_results.has(key): return false
					rt_results[key]=true
					if d.rt.get("reason") in ["intercept","guard_blocked"] and not d.rt.has("field_block") and not d.rt.has("substitute") and not d.rt.has("partner_guard"):
						var g:Dictionary=d.rt.guard
						var guard_key:String=d.session+":"+str(int(g.shield))
						if d.rt.reason=="intercept":
							if guards.has(guard_key) or g.defender!=e.uid: return false
							guards[guard_key]={"proof":g,"opponent":d.target}
						elif guards.has(guard_key):
							var record:Dictionary=guards[guard_key]
							if record.proof!=g or record.opponent!=e.uid: return false
							guards.erase(guard_key)
						elif releases.has(guard_key): return false
					if d.rt.has("grip") and (e.kind!="battle_action" or d.rt.grip.holder!=e.uid): return false
					if d.has("program"):
						if not Realtime.Program.valid_program(d.program) or d.program.base!=d.move: return false
						if e.kind=="hit":
							if not Realtime.Program.Capability.internal(str(d.move)) and d.program.carrier==Realtime.Program.FORMS[d.move] and not Realtime.Program.has_vm(d.program) and not Realtime.Program.has_payload(d.program): return false
							var paid_key:String=d.session+":"+str(int(d.rt.attack))
							if releases.has(paid_key):
								var paid:Dictionary=releases[paid_key]
								if paid.uid!=d.attacker or not Realtime.Program.same_recipe(paid.data.get("program",{}),d.program): return false
					if d.has("native_origin") and (d.native_origin!=true or e.kind!="battle_action" or not Realtime.Program.native_valid(w,d.get("program")) or d.has("copy_origin") or d.has("transform_origin")): return false
					if e.kind=="battle_action" and d.has("resource"):
						var release_key:String=d.session+":"+str(int(d.rt.attack))
						if releases.has(release_key):
							var release:Dictionary=releases[release_key]
							if release.uid!=e.uid or release.data.tick>d.rt.tick or release.data.has("program")!=d.has("program") or (d.has("program") and not Realtime.Program.same_recipe(release.data.program,d.program)): return false
							if release.data.get("native_origin",false)!=d.get("native_origin",false): return false
							if d.rt.has("space") and (release.data.get("space_origin")!=d.rt.space.from or release.data.get("space_heading")!=d.rt.space.heading or int(d.rt.tick)-int(release.data.tick)!=int(d.rt.space.age)): return false
							for f in ["resource","stamina_before","stamina_after","stamina_cost","cooldown_ticks","training_control"]:
								if release.data.get(f)!=d.get(f): return false
				elif d.has("world_field"):
					if e.kind!="hit" or not d.world_field is Dictionary or not d.get("physical_spacing",false): return false
				elif not legal_spacing(a,b,delta,true): return false
			elif w.distance(w.pos(d.from),w.pos(d.to))!=1 and (not d.get("physical_spacing",false) or not ((delta.x==0 and absi(delta.y)==2) or (delta.y==0 and absi(delta.x)==3))): return false
	return guards.is_empty()
