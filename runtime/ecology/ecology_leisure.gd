extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Activity registry: one authoritative session per participant, unique ground
## slots, travel before participation, independent leisure/social benefit.
const Needs=preload("res://runtime/ecology/ecology_needs.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Habitat=preload("res://runtime/ecology/ecology_environment.gd")
const Games=preload("res://runtime/ecology/ecology_games.gd")
const Tasks=preload("res://runtime/ecology/ecology_activity_tasks.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const MODES={
	"dance":{"category":"rhythm","duration":25,"group":true,"resource":"","energy":1.1,"joy":7.0},
	"hop":{"category":"exercise","duration":15,"group":false,"resource":"","energy":1.4,"joy":7.0},
	"roll":{"category":"exercise","duration":15,"group":false,"resource":"","energy":0.9,"joy":6.0},
	"sunbathe":{"category":"relax","duration":25,"group":true,"resource":"","energy":0.0,"joy":4.0},
	"sniff":{"category":"nature","duration":15,"group":false,"resource":"flower","energy":0.3,"joy":6.0},
	"observe":{"category":"discovery","duration":15,"group":false,"resource":"tree","energy":0.2,"joy":5.0},
	"aerial_show":{"category":"flight","duration":25,"group":true,"resource":"","energy":1.8,"joy":8.0},
	"climb":{"category":"exploration","duration":15,"group":false,"resource":"tree","energy":1.2,"joy":6.0},
	"chat":{"category":"conversation","duration":20,"group":true,"resource":"","energy":0.2,"joy":1.0},
	"play_leaf":{"category":"nature","duration":20,"group":false,"resource":"leaf","energy":0.8,"joy":8.0},
	"hide":{"category":"exploration","duration":20,"group":false,"resource":"grass","energy":0.2,"joy":6.0},
	"play_water":{"category":"exercise","duration":20,"group":false,"resource":"water","energy":0.9,"joy":8.0},
	"bathe":{"category":"relax","duration":15,"group":false,"resource":"water","energy":0.4,"joy":5.0},
	"companion":{"category":"conversation","duration":25,"group":true,"resource":"","energy":0.0,"joy":2.0},
	"chase":{"category":"exercise","duration":180,"group":true,"resource":"","energy":1.6,"joy":8.5},
	"hide_seek":{"category":"exploration","duration":120,"group":true,"resource":"","energy":1.0,"joy":6.5},
	"race":{"category":"exercise","duration":60,"group":true,"resource":"","energy":1.6,"joy":6.5},
	"leaf_push":{"category":"exercise","duration":120,"group":false,"resource":"leaf","energy":0.8,"joy":6.6},
	"leaf_toss":{"category":"exercise","duration":120,"group":false,"resource":"leaf","energy":1.2,"joy":6.9},
	"leaf_balance":{"category":"rhythm","duration":120,"group":false,"resource":"leaf","energy":0.4,"joy":6.0},
	"leaf_collect":{"category":"discovery","duration":120,"group":false,"resource":"leaf","energy":0.7,"joy":6.0},
	"flower_watch":{"category":"nature","duration":120,"group":false,"resource":"flower","energy":0.1,"joy":5.6},
	"pond_watch":{"category":"relax","duration":120,"group":false,"resource":"water","energy":0.1,"joy":5.4},
	"branch_rest":{"category":"relax","duration":120,"group":false,"resource":"tree","energy":0,"joy":5.2},
	"dawn_watch":{"category":"relax","duration":120,"group":false,"resource":"","energy":0,"joy":5.8},
	"stretching":{"category":"exercise","duration":120,"group":false,"resource":"","energy":0.3,"joy":5.7},
	"solo_call":{"category":"rhythm","duration":120,"group":false,"resource":"","energy":0.3,"joy":5.8},
	"scent_trail":{"category":"discovery","duration":120,"group":false,"resource":"flower","energy":0.8,"joy":6.4},
	"tree_circuit":{"category":"exploration","duration":120,"group":false,"resource":"tree","energy":1.2,"joy":6.6},
	"shore_walk":{"category":"exploration","duration":120,"group":false,"resource":"water","energy":0.8,"joy":6.4},
	"glide_course":{"category":"flight","duration":120,"group":false,"resource":"","energy":0.8,"joy":6.8},
	"dive_course":{"category":"flight","duration":120,"group":false,"resource":"","energy":1.2,"joy":7.1},
	"obstacle_course":{"category":"exercise","duration":120,"group":false,"resource":"tree","energy":1.1,"joy":6.8},
	"mirror_game":{"category":"rhythm","duration":120,"group":true,"resource":"","energy":0.7,"joy":6.8},
	"call_response":{"category":"conversation","duration":120,"group":true,"resource":"","energy":0.3,"joy":5.8},
	"formation_flight":{"category":"flight","duration":120,"group":true,"resource":"","energy":1.4,"joy":7.1},
	"leaf_pass":{"category":"nature","duration":120,"group":true,"resource":"leaf","energy":0.5,"joy":6.8},
	"splash_game":{"category":"exercise","duration":120,"group":true,"resource":"water","energy":0.8,"joy":7.0}}
const CATEGORIES=["rhythm","exercise","relax","nature","discovery","flight","exploration","conversation"]
static func defaults(a:Dictionary)->void:
	if not a.has("leisure_id"): a.leisure_id=""
	if not a.has("activity_saturation"): a.activity_saturation={}
	if not a.has("last_discovery_age"): a.last_discovery_age=0
	if not a.has("discoveries"): a.discoveries=[]
	for c in CATEGORIES:
		if not a.activity_saturation.has(c): a.activity_saturation[c]=0.0
	Traits.defaults(a)
static func migrate_preferences(a:Dictionary,now:int)->bool:
	if a.has("activity_saturation") or a.has("last_discovery_age"): return false
	if a.has("boredom"):
		if not a.boredom is Dictionary: return false
		for c in CATEGORIES:
			if not Vitals.bounded(a.boredom.get(c),0,100): return false
		a.activity_saturation=a.boredom.duplicate(true)
	if a.has("curiosity") and not Vitals.bounded(a.curiosity,0,100): return false
	if a.has("interest"):
		if not a.interest is Dictionary: return false
		for c in CATEGORIES:
			if not Vitals.bounded(a.interest.get(c),0.75,1.25): return false
	a.last_discovery_age=0
	for event in a.get("memories",[]):
		if event is Dictionary and event.get("kind")=="observed_resource" and Vitals.bounded(event.get("minute"),0,now):
			a.last_discovery_age=maxi(int(a.last_discovery_age),maxi(0,int(a.age)-(now-int(event.minute))))
	for key in ["boredom","curiosity","interest"]: a.erase(key)
	defaults(a)
	return true
static func eligible(a:Dictionary,ongoing:bool=false)->bool:
	if a.get("bird_home","")!="" or a.has("bird_carry") or a.has("bird_hunt"): return false
	if a.has("bird_avoid") or a.has("bird_survey") or a.has("bird_detail") or a.has("rt_air"): return false
	if not a.get("defense",{}).is_empty(): return false
	if not ongoing and (a.has("rt_walk") or a.has("rt_space")): return false
	return Needs.mobile(a) and not Injury.needs_rest(a) and (ongoing or a.activity=="rest") and a.hunger<39 and a.thirst<50 and a.energy>48 and Vitals.percent(a)>=65 and a.sleep_pressure<72 and a.stress<80 and a.play_partner=="" and a.get("courtship",{}).is_empty()
static func supported(a:Dictionary,mode:String)->bool:
	if not MODES.has(mode) or not Needs.mobile(a): return false
	if mode in Tasks.MODES: return Tasks.supported(a,mode)
	var p:Dictionary=Profiles.get_profile(a)
	if mode=="aerial_show": return p.fly
	if mode in ["hide","hide_seek"]: return p.body=="worm" and Habitat.fits_grass(a)
	if mode in ["roll","hop"]: return p.body=="worm" or (mode=="hop" and Profiles.bird(a))
	if mode=="climb": return p.climb
	return true
static func decay(a:Dictionary)->void:
	if not a.alive or a.is_egg: return
	for c in CATEGORIES: a.activity_saturation[c]=snappedf(maxf(0,float(a.activity_saturation[c])-0.08),0.001)
static func ordered_members(s:Dictionary)->Array:
	# JSON object order is not an activity priority contract.
	var ids:Array=s.members.keys(); ids.sort()
	return ids
static func remove(w,a:Dictionary,reason:String="interrupted")->void:
	if a.leisure_id!="" and reason!="complete": w.Motor.cancel_navigation(a)
	var id:String=a.leisure_id; a.leisure_id=""
	if not w.activities.has(id): return
	var session:Dictionary=w.activities[id]
	if session.mode in Games.MODES and reason!="complete":
		# One authoritative cancellation receipt per actual accepted game,
		# including biological interruption before Games.tick. Never make a
		# frequency comparison look better by omitting externally ended games.
		if session.has("game") or session.members.size()>=2 or reason=="cancelled":
			if not w.totals.has("games_cancelled"): w.totals.games_cancelled={}
			w.totals.games_cancelled[session.mode]=int(w.totals.games_cancelled.get(session.mode,0))+1
			for uid in ordered_members(session):
				var other:Dictionary=w.animals[uid]
				w.Motor.cancel_navigation(other); other.leisure_id=""; other.invitation_retry=maxi(int(other.invitation_retry),w.minute+30)
				w.event("game_cancelled",uid,{"session":id,"mode":session.mode,"reason":reason,"phase":session.get("game",{}).get("phase","unconfigured")})
				w.event("leisure_left",uid,{"session":id,"mode":session.mode,"reason":reason,"minutes":session.members[uid].minutes})
			w.activities.erase(id)
			return
		a.invitation_retry=maxi(int(a.invitation_retry),w.minute+30)
	if session.mode in Tasks.MODES:
		# External interruptions (damage/death/evolution) use the same atomic
		# group release as the five-minute scheduler, including carried leaves.
		if reason!="complete" and session.has("task"):
			var members:Array=ordered_members(session)
			for uid in members:
				if uid==a.uid: continue
				var other:Dictionary=w.animals[uid]
				Tasks.leave(w,session,other)
				w.Motor.cancel_navigation(other); other.leisure_id=""; other.invitation_retry=maxi(int(other.invitation_retry),w.minute+30)
				w.event("leisure_left",uid,{"session":id,"mode":session.mode,"reason":reason,"minutes":session.members[uid].minutes})
				session.members.erase(uid)
		Tasks.leave(w,session,a)
		if reason!="complete": a.invitation_retry=maxi(int(a.invitation_retry),w.minute+30)
	if session.members.has(a.uid) and reason!="complete":
		w.event("leisure_left",a.uid,{"session":id,"mode":session.mode,"reason":reason,"minutes":session.members[a.uid].minutes})
	session.members.erase(a.uid)
	if session.members.is_empty(): w.activities.erase(id)
static func slot_clear(w,s:Dictionary,a:Dictionary,p:Vector2i)->bool:
	if not w.spatial_motion_enabled:
		for uid in s.members:
			if w.animals.has(uid) and Vector2(p).distance_to(Vector2(w.pos(s.members[uid].slot)))<Profiles.clearance(a)+Profiles.clearance(w.animals[uid]): return false
		return true
	var loc:=Vector3(p.x*32.0,p.y*32.0,0.0); var entries:Array=[]
	for uid in s.members:
		if not w.animals.has(uid): continue
		var b:Dictionary=w.animals[uid]; var q:Vector2i=w.pos(s.members[uid].slot)
		var bp:=Vector3(q.x*32.0,q.y*32.0,0.0)
		if w.SpatialMotion.overlaps(a,loc,b,bp): return false
		entries.append([bp,bp,bp,Vector3.ZERO,w.SpatialMotion.projection_body(b),false])
	return w.SpatialMotion.projection_permits(a,loc,loc,entries)
static func slot_for(w,s:Dictionary,a:Dictionary)->Array:
	var center:Vector2i=w.pos(s.center); var occupied:Dictionary={}
	for m in s.members.values(): occupied[w.key(w.pos(m.slot))]=true
	# Capacity is the count of reachable non-overlapping ground cells, not a pair cap.
	var candidates:Array=[]
	var radius:=4 if Profiles.flies(a) or s.mode in ["dance","aerial_show"] else 2
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var p:=center+Vector2i(x,y)
			if absi(x)+absi(y)>radius or occupied.has(w.key(p)) or not w.walkable(p,false): continue
			if not w.get_meta("exact_ordered_leisure_slot",true):
				if not slot_clear(w,s,a,p): continue
				if w.pos(a.cell)!=p and w.route(w.pos(a.cell),p,Profiles.flies(a)).is_empty(): continue
			candidates.append(p)
	candidates.sort_custom(func(x,y):return w.distance(w.pos(a.cell),x)<w.distance(w.pos(a.cell),y) if w.distance(w.pos(a.cell),x)!=w.distance(w.pos(a.cell),y) else w.key(x)<w.key(y))
	# Selection is a total order. Test exact legality in that order and stop
	# at the first valid slot; unreachable or occupied candidates still fail.
	if w.get_meta("exact_ordered_leisure_slot",true):
		for p in candidates:
			if not slot_clear(w,s,a,p):continue
			if w.pos(a.cell)!=p and w.route(w.pos(a.cell),p,Profiles.flies(a)).is_empty():continue
			return w.xy(p)
		return []
	return w.xy(candidates[0]) if not candidates.is_empty() else []
static func join(w,s:Dictionary,a:Dictionary,role:String,slot:Array)->bool:
	if w.Tribes.on_duty(w,a.uid) or w.HumanNPC.Adventure.reserved(w,a): return false
	if not eligible(a) or a.leisure_id!="" or w.duel_of(a.uid)!="" or slot.size()!=2: return false
	if s.mode in Tasks.MODES and (s.has("task") or role!="performer" or not supported(a,s.mode)): return false
	if s.mode in Games.MODES:
		if s.has("game") or role!="performer" or not supported(a,s.mode): return false
		for uid in s.members:
			if s.mode in ["chase","race"] and Profiles.flies(a)!=Profiles.flies(w.animals[uid]): return false
			if w.spatial_motion_enabled and s.mode in ["chase","race"] and not Games.chase_peer(w,w.animals[uid],a): return false
	if not w.walkable(w.pos(slot),false) or role not in ["performer","watcher"]: return false
	for m in s.members.values():
		if m.slot==slot: return false
	if not slot_clear(w,s,a,w.pos(slot)): return false
	s.members[a.uid]={"role":role,"slot":slot.duplicate(),"minutes":0,"joined":w.minute,"contacts":{}}
	a.leisure_id=s.id; w.event("leisure_joined",a.uid,{"session":s.id,"mode":s.mode,"role":role}); return true
static func start(w,a:Dictionary,mode:String,decision:Dictionary={})->bool:
	if w.Tribes.on_duty(w,a.uid) or not Climate.active(w,a) or w.HumanNPC.Adventure.reserved(w,a): return false
	if not supported(a,mode) or not eligible(a) or a.leisure_id!="" or w.duel_of(a.uid)!="": return false
	var spec:Dictionary=MODES[mode]
	if mode=="sunbathe" and not Climate.sunbathe(w): return false
	var center:Vector2i=w.pos(a.cell); var resource:=""
	if spec.resource!="":
		var target:Dictionary=decision.target if w.get_meta("exact_leisure_start_reuse",true) and decision.get("mode","")==mode and decision.get("uid","")==a.uid and decision.get("minute",-1)==w.minute else w.nearest(a,spec.resource,spec.resource in ["leaf","water"])
		if target.is_empty(): return false
		center=target.goal; resource=target.id
		if w.distance(w.pos(a.cell),center)>8: return false
	if not w.walkable(center,false): return false
	var id:String="activity:%08d"%w.next_activity; w.next_activity+=1
	var s:Dictionary={"id":id,"mode":mode,"center":w.xy(center),"resource":resource,"created":w.minute,"members":{},"group_minutes":0,"group_completed":false}
	w.activities[id]=s
	if not join(w,s,a,"performer",w.xy(center)): w.activities.erase(id); return false
	return true
## All resource-based leisure modes already require the selected stand
## point to be at most eight cells away. Prove impossibility cheaply
## before constructing occupancy masks and testing swept admissions.
static func local_resource_possible(w,a:Dictionary,kind:String)->bool:
	var center:Vector2i=w.pos(a.cell)
	if kind=="water":
		var radius:int=8+w.Motor.Contact.shore_margin(a) if w.continuous_space_enabled else 8
		for p in w.indexed_banks(center,radius):
			if w.distance(center,p)<=radius:return true
		return false
	if kind not in ["tree","flower","leaf","grass"]:return true
	var radius:=10 if kind=="flower" and w.continuous_space_enabled else 8 if kind=="grass" else 9
	for id in w.indexed_resource_ids(kind,center,radius):
		var r:Dictionary=w.resources.get(id,{})
		if r.get("kind")==kind and w.distance(center,w.pos(r.cell))<=radius:return true
	return false
static func select_mode(w,a:Dictionary,decision:Dictionary={})->String:
	if not w.expanded_formal_kanto or not w.get_meta("exact_leisure_score_order",true):return select_mode_original(w,a)
	var best:="";var score:=-1.0;var best_order:=2147483647;var best_target:Dictionary={}
	var source_cache:Dictionary={};var query_context:Dictionary={}
	var exact_local:bool=w.get_meta("exact_local_leisure",true)
	var order:Array=[];var ordinal:=0
	for mode in MODES:
		if supported(a,mode) and mode not in ["chat","companion"]:
			order.append({"mode":mode,"bound":mode_score(w,a,mode,{},true),"order":ordinal})
		ordinal+=1
	order.sort_custom(func(x,y):return x.bound>y.bound if x.bound!=y.bound else x.order<y.order)
	for row in order:
		if float(row.bound)<score:break
		var mode:String=row.mode
		if not supported(a,mode): continue
		if mode in ["chat","companion"]: continue # peer-based sessions need an actual willing peer
		if mode=="race":
			if not w.spatial_motion_enabled: continue
			if a.energy<72 or a.hunger>=25 or a.thirst>=35 or a.invitation_retry>w.minute or not Games.race_venue_available(w,a) or not w.animals.values().any(func(b):return Games.chase_peer(w,a,b)): continue
		if mode=="chase" and (a.energy<72 or a.hunger>=25 or a.thirst>=35 or a.invitation_retry>w.minute or not Games.chase_field(w,w.pos(a.cell)) or not w.animals.values().any(func(b):return Games.chase_peer(w,a,b))): continue
		if mode=="hide_seek" and not hide_seek_available(w,a): continue
		if mode in Tasks.MODES and a.invitation_retry>w.minute:continue
		if mode in Tasks.MODES and (not exact_local or mode!="shore_walk") and not Tasks.available(w,a,mode):continue
		if mode=="sunbathe" and not Climate.sunbathe(w): continue
		var spec:Dictionary=MODES[mode]; var c:String=spec.category
		var target:Dictionary={}
		if spec.resource!="":
			if not source_cache.has(spec.resource):
				source_cache[spec.resource]=w.nearest(a,spec.resource,spec.resource in ["leaf","water"],query_context) if not exact_local or local_resource_possible(w,a,spec.resource) else {}
			target=source_cache[spec.resource]
			if target.is_empty() or w.distance(w.pos(a.cell),target.goal)>8: continue
		if exact_local and mode=="shore_walk" and not Tasks.available(w,a,mode,target):continue
		if mode=="leaf_collect" and Tasks.nearest_tree(w,a,w.pos(w.resources[target.id].cell),true).is_empty():continue
		var v:float=mode_score(w,a,mode,target)
		if v>score or (best!="" and v==score and int(row.order)<best_order):
			score=v;best=mode;best_order=int(row.order);best_target=target
	if not best.is_empty() and not best_target.is_empty() and not decision.is_empty():
		decision.mode=best;decision.uid=a.uid;decision.minute=w.minute;decision.target=best_target
	return best
static func mode_score(w,a:Dictionary,mode:String,target:Dictionary,optimistic:bool=false)->float:
	var spec:Dictionary=MODES[mode];var c:String=spec.category
	var v:float=float(Traits.interest(a,c))*(1.0-float(a.activity_saturation[c])/110.0)*float(spec.joy)
	# Stable individual taste within a category. Novelty derives from real
	# practice and curiosity; there is no separate progress/attribute ledger.
	v*=0.75+0.65*Traits.fraction(a,"leisure:"+mode)
	v+=2.8*(1.0-Traits.skill(a,mode))*float(Traits.traits(a).curiosity)
	if mode=="sunbathe": v+=(100.0-float(a.energy))/22.0+Needs.safety(a)/65.0
	if mode=="sniff" and (optimistic or target.id not in a.discoveries): v+=float(Traits.curiosity(a))/40.0
	if mode=="leaf_collect":
		v+=float(Traits.traits(a).cooperation)*2.0+float(Traits.curiosity(a))/45.0
	if mode=="observe": v+=float(Traits.curiosity(a))/30.0+Traits.derived(w,a).learning
	if mode in ["climb","hop","aerial_show"]: v+=float(Traits.traits(a).courage)*Needs.safety(a)/100.0
	if mode=="bathe": v+=(100-float(a.cleanliness))/22.0
	if mode in ["dance","aerial_show"]: v+=Traits.performance(a,mode)*1.5
	if mode=="dance" and a.social<65: v+=float(Traits.traits(a).social)*2
	if mode=="hide_seek":
		# Novel shared exploration is evaluated against all other leisure.
		# A tired/hungry individual or an unavailable peer cannot choose it.
		v+=float(Traits.curiosity(a))/40.0+(100-float(a.social))/55.0+float(Traits.traits(a).curiosity)
		v-=Traits.skill(a,"hide_seek")*0.8
	if mode=="chase": v+=float(Traits.traits(a).courage)*1.5+(100-float(a.social))/60.0
	if mode=="race": v+=Traits.fraction(a,"competition")*2.0+(100.0-float(a.social))/80.0
	if w.spatial_motion_enabled:
		# Value low-exertion leisure when energy is limited, and novelty
		# from the individual's own experience, never global coverage.
		v-=float(spec.energy)*maxf(0.0,75.0-float(a.energy))/24.0
		var repeated:=0
		for memory in a.memories:
			if w.minute-int(memory.minute)>360: continue
			if memory.kind in ["leisure_completed","game_completed"] and memory.data.get("mode","")==mode: repeated+=1
		v-=minf(2.5,repeated*0.85)
	if mode in Tasks.MODES:
		v+=1.1*(1.0-Traits.skill(a,mode))
		if mode in Tasks.ROUTES: v+=float(Traits.curiosity(a))/65.0
		if mode in Tasks.GROUP: v+=(100-float(a.social))/48.0
		if mode=="dawn_watch": v+=1.5
	# Deterministic variation from time and UID, not an unconditioned random action.
	v+=float(posmod(hash(a.uid+mode+str(w.minute/30)),19))/20.0
	return v
static func select_mode_original(w,a:Dictionary)->String:
	var best:=""; var score:=-1.0
	var source_cache:Dictionary={}; var query_context:Dictionary={}
	var exact_local:bool=w.expanded_formal_kanto and w.get_meta("exact_local_leisure",true)
	for mode in MODES:
		if not supported(a,mode): continue
		if mode in ["chat","companion"]: continue # peer-based sessions need an actual willing peer
		if mode=="race":
			if not w.spatial_motion_enabled: continue
			if a.energy<72 or a.hunger>=25 or a.thirst>=35 or a.invitation_retry>w.minute or not Games.race_venue_available(w,a) or not w.animals.values().any(func(b):return Games.chase_peer(w,a,b)): continue
		if mode=="chase" and (a.energy<72 or a.hunger>=25 or a.thirst>=35 or a.invitation_retry>w.minute or not Games.chase_field(w,w.pos(a.cell)) or not w.animals.values().any(func(b):return Games.chase_peer(w,a,b))): continue
		if mode=="hide_seek" and not hide_seek_available(w,a): continue
		if mode in Tasks.MODES and a.invitation_retry>w.minute:continue
		if mode in Tasks.MODES and (not exact_local or mode!="shore_walk") and not Tasks.available(w,a,mode):continue
		if mode=="sunbathe" and not Climate.sunbathe(w): continue
		var spec:Dictionary=MODES[mode]; var c:String=spec.category
		var target:Dictionary={}
		if spec.resource!="":
			if not source_cache.has(spec.resource):
				source_cache[spec.resource]=w.nearest(a,spec.resource,spec.resource in ["leaf","water"],query_context) if not exact_local or local_resource_possible(w,a,spec.resource) else {}
			target=source_cache[spec.resource]
			if target.is_empty() or w.distance(w.pos(a.cell),target.goal)>8: continue
		if exact_local and mode=="shore_walk" and not Tasks.available(w,a,mode,target):continue
		var v:float=float(Traits.interest(a,c))*(1.0-float(a.activity_saturation[c])/110.0)*float(spec.joy)
		# Stable individual taste within a category. Novelty derives from real
		# practice and curiosity; there is no separate progress/attribute ledger.
		v*=0.75+0.65*Traits.fraction(a,"leisure:"+mode)
		v+=2.8*(1.0-Traits.skill(a,mode))*float(Traits.traits(a).curiosity)
		if mode=="sunbathe": v+=(100.0-float(a.energy))/22.0+Needs.safety(a)/65.0
		if mode=="sniff" and target.id not in a.discoveries: v+=float(Traits.curiosity(a))/40.0
		if mode=="leaf_collect":
			var tree:=Tasks.nearest_tree(w,a,w.pos(w.resources[target.id].cell),true)
			if tree.is_empty(): continue
			v+=float(Traits.traits(a).cooperation)*2.0+float(Traits.curiosity(a))/45.0
		if mode=="observe": v+=float(Traits.curiosity(a))/30.0+Traits.derived(w,a).learning
		if mode in ["climb","hop","aerial_show"]: v+=float(Traits.traits(a).courage)*Needs.safety(a)/100.0
		if mode=="bathe": v+=(100-float(a.cleanliness))/22.0
		if mode in ["dance","aerial_show"]: v+=Traits.performance(a,mode)*1.5
		if mode=="dance" and a.social<65: v+=float(Traits.traits(a).social)*2
		if mode=="hide_seek":
			# Novel shared exploration is evaluated against all other leisure.
			# A tired/hungry individual or an unavailable peer cannot choose it.
			v+=float(Traits.curiosity(a))/40.0+(100-float(a.social))/55.0+float(Traits.traits(a).curiosity)
			v-=Traits.skill(a,"hide_seek")*0.8
		if mode=="chase": v+=float(Traits.traits(a).courage)*1.5+(100-float(a.social))/60.0
		if mode=="race": v+=Traits.fraction(a,"competition")*2.0+(100.0-float(a.social))/80.0
		if w.spatial_motion_enabled:
			# Value low-exertion leisure when energy is limited, and novelty
			# from the individual's own experience, never global coverage.
			v-=float(spec.energy)*maxf(0.0,75.0-float(a.energy))/24.0
			var repeated:=0
			for memory in a.memories:
				if w.minute-int(memory.minute)>360: continue
				if memory.kind in ["leisure_completed","game_completed"] and memory.data.get("mode","")==mode: repeated+=1
			v-=minf(2.5,repeated*0.85)
		if mode in Tasks.MODES:
			v+=1.1*(1.0-Traits.skill(a,mode))
			if mode in Tasks.ROUTES: v+=float(Traits.curiosity(a))/65.0
			if mode in Tasks.GROUP: v+=(100-float(a.social))/48.0
			if mode=="dawn_watch": v+=1.5
		# Deterministic variation from time and UID, not an unconditioned random action.
		v+=float(posmod(hash(a.uid+mode+str(w.minute/30)),19))/20.0
		if v>score: score=v; best=mode
	return best
static func hide_seek_available(w,a:Dictionary)->bool:
	if not Profiles.capability(a,"grass_play") or a.hunger>25 or a.thirst>35 or a.energy<70 or a.invitation_retry>w.minute: return false
	var center:Vector2i=w.pos(a.cell)
	if Games.grass_sites(w,center).size()<3: return false
	for b in w.animals.values():
		if b.uid==a.uid or not Profiles.capability(b,"grass_play") or b.leisure_id!="" or not eligible(b) or b.entertainment>82 or b.hunger>25 or b.thirst>35 or b.energy<65: continue
		if w.distance(center,w.pos(b.cell))>6: continue
		if Traits.willing(a,b,"social") and Traits.willing(b,a,"social"): return true
	return false
static func try_join(w,a:Dictionary)->bool:
	if a.entertainment>85 and a.social>75: return false
	if a.invitation_retry>w.minute: return false
	var ids:Array=w.activities.keys(); ids.sort()
	for id in ids:
		var s:Dictionary=w.activities[id]; var spec:Dictionary=MODES[s.mode]
		if s.mode in Games.MODES and s.has("game"): continue
		if s.mode in Tasks.MODES and s.has("task"): continue
		if not spec.group or w.minute-int(s.created)>15 or w.distance(w.pos(a.cell),w.pos(s.center))>6: continue
		var role:="performer" if supported(a,s.mode) and (a.entertainment<70 or s.mode in ["chat","companion"]) else "watcher"
		if role=="watcher" and s.mode not in ["dance","aerial_show"]: continue
		if a.social>90 and Needs.sociability(a)<0.4: continue
		var host:Dictionary={}; var host_score:=-1.0; var members:Array=s.members.keys(); members.sort()
		for uid in members:
			if s.members[uid].role!="performer" or not w.animals.has(uid): continue
			var candidate:Dictionary=w.animals[uid]
			var rating:float=Traits.attraction(a,candidate,"social")+Traits.derived(w,candidate).leadership*0.35
			if rating>host_score: host_score=rating; host=candidate
		if host.is_empty(): continue
		if not Traits.willing(a,host,"performance" if s.mode in ["dance","aerial_show"] else "social") or (role=="performer" and not Traits.willing(host,a,"social")):
			a.invitation_retry=w.minute+20; w.event("leisure_declined",a.uid,{"session":s.id,"host":host.uid}); return false
		var slot:=slot_for(w,s,a)
		if join(w,s,a,role,slot): return true
	return false
static func invite_chase(w,a:Dictionary,ids:Array,game_mode:String="chase")->bool:
	if a.invitation_retry>w.minute or a.energy<65 or (game_mode not in Tasks.GROUP and game_mode!="hide_seek" and float(Traits.traits(a).social)<0.40): return false
	for uid in ids:
		var b:Dictionary=w.animals[uid]
		if w.archived_actor(uid):continue
		if uid==a.uid or b.leisure_id!="" or not eligible(b) or b.entertainment>(82 if game_mode=="hide_seek" else 75) or b.energy<60 or w.distance(w.pos(a.cell),w.pos(b.cell))>(6 if game_mode=="hide_seek" else 5 if game_mode in Tasks.GROUP else 4): continue
		if game_mode in Tasks.GROUP and (b.hunger>=30 or b.thirst>=42 or b.energy<65): continue
		if game_mode=="hide_seek" and (b.hunger>25 or b.thirst>35 or b.energy<65): continue
		if not supported(b,game_mode) or (game_mode=="race" and Profiles.flies(a)!=Profiles.flies(b)): continue
		if game_mode in ["chase","race"] and not Games.chase_peer(w,a,b): continue
		if not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social"): continue
		if start(w,a,game_mode):
			var session:Dictionary=w.activities[a.leisure_id]
			if join(w,session,b,"performer",slot_for(w,session,b)): return true
			remove(w,a)
	return false
static func tick(w)->void:
	var state:Dictionary={}
	while not advance_tick(w,state): pass
static func advance_tick(w,state:Dictionary)->bool:
	# One atomic actor or session per call. The formal biology owner yields
	# between calls without changing the simulation order or minute.
	if state.is_empty():
		var ids:Array=w.animals.keys();ids.sort()
		if not w.live_archive_state.is_empty() or not w.cohort_clock_members.is_empty():ids=ids.filter(func(uid):return not w.archived_actor(uid))
		state.phase=0;state.ids=ids;state.cursor=0
	if int(state.phase)==0:
		while int(state.cursor)<state.ids.size():
			var id:String=state.ids[int(state.cursor)];state.cursor+=1
			if w.animals[id].leisure_id=="":continue
			tick_cancel_actor(w,id);return false
		state.phase=1;state.cursor=0
	if int(state.phase)==1:
		while int(state.cursor)<state.ids.size():
			var id:String=state.ids[int(state.cursor)];state.cursor+=1
			if not admission_due(w,w.animals[id]):continue
			tick_admit_actor(w,id,state.ids);return false
		var sessions:Array=w.activities.keys();sessions.sort()
		state.phase=2;state.ids=sessions;state.cursor=0
	if int(state.cursor)<state.ids.size():
		var id:String=state.ids[int(state.cursor)];state.cursor+=1
		tick_session(w,id);return false
	state.clear();return true
static func tick_cancel_actor(w,id:String)->void:
	var a:Dictionary=w.animals[id]
	if a.leisure_id!="" and not eligible(a):
		var s:Dictionary=w.activities.get(a.leisure_id,{})
		if w.continuous_space_enabled and eligible(a,true) and w.duel_of(id)=="": return
		# Cancel the entire scripted group atomically when one member leaves,
		# including any carried object. No invalid half-session may persist.
		if s.get("mode","") in Tasks.MODES:
			for uid in ordered_members(s): remove(w,w.animals[uid],"interrupted")
		else: remove(w,a)
static func admission_due(w,a:Dictionary)->bool:
	if a.leisure_id!="" or a.activity!="rest" or w.archived_actor(a.uid):return false
	# Existing sessions and safety cancellation still run every tick.
	# New optional decisions use stable identity buckets; urgent social
	# and boredom needs remain eligible immediately.
	if w.expanded_formal_kanto and w.staggered_ticklist_enabled and a.entertainment>20 and a.social>25 and not w.optional_due(a,15):return false
	return eligible(a) and w.duel_of(a.uid)=="" and not w.HumanNPC.Adventure.reserved(w,a)
static func tick_admit_actor(w,id:String,ids:Array)->void:
	var a:Dictionary=w.animals[id]
	if try_join(w,a): return
	# Different personalities seek novelty at different levels of boredom.
	# Avoid synchronizing an entire founding population at one threshold.
	var threshold:float=58.0+10.0*float(Traits.traits(a).curiosity) if w.expanded_formal_kanto else 58.0
	if a.entertainment<=threshold or Traits.curiosity(a)>=85:
		var decision:Dictionary={"requested":true}
		var mode:=select_mode(w,a,decision)
		if mode in ["chase","race"]:
			decision.clear()
			if invite_chase(w,a,ids,mode): return
			mode=""
		if mode in Tasks.GROUP:
			decision.clear()
			if invite_chase(w,a,ids,mode): return
			mode=""
		if mode=="hide_seek":
			decision.clear()
			if invite_chase(w,a,ids,"hide_seek"): return
			mode="hide" if supported(a,"hide") else ""
		if mode in ["hop","roll","aerial_show"] and float(a.activity_saturation.exercise)<55.0 and a.social<65 and Traits.fraction(a,"competition")>Traits.fraction(a,"leisure:"+mode) and (not w.spatial_motion_enabled or (a.energy>=72 and a.hunger<25 and a.thirst<35)):
			decision.clear()
			var game_mode:String="race" if Traits.fraction(a,"competition")>0.50 else "chase"
			if w.spatial_motion_enabled and game_mode=="race" and not Games.race_venue_available(w,a): game_mode="chase"
			if w.spatial_motion_enabled and game_mode=="chase" and not Games.chase_field(w,w.pos(a.cell)): game_mode=""
			if game_mode!="" and invite_chase(w,a,ids,game_mode): return
		if mode!="": start(w,a,mode,decision)
	elif a.social<48:
		# Start conversation only if another real, available actor can join.
		for other in ids:
			var b:Dictionary=w.animals[other]
			if w.archived_actor(other):continue
			if other==id or b.leisure_id!="" or not eligible(b) or b.social>75 or w.distance(w.pos(a.cell),w.pos(b.cell))>4 or not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social"): continue
			if start(w,a,"companion" if a.energy<70 or float(Traits.traits(a).social)<0.4 else "chat"):
				var session:Dictionary=w.activities[a.leisure_id]
				if not join(w,session,b,"performer",slot_for(w,session,b)): remove(w,a)
			break
static func tick_session(w,id:String)->void:
	if not w.activities.has(id): return
	var s:Dictionary=w.activities[id]; var spec:Dictionary=MODES[s.mode]; var active:Array=[]
	if w.minute-int(s.created)>(180 if s.mode in Games.MODES or s.mode in Tasks.MODES else 80) or (s.resource!="" and not w.resources.has(s.resource)):
		for uid in ordered_members(s): remove(w,w.animals[uid])
		return
	if s.mode in Tasks.MODES:
		var outcome:=Tasks.tick(w,s,spec)
		if outcome!="continue":
			var counter:="tasks_completed" if outcome=="complete" else "tasks_cancelled"
			if not w.totals.has(counter): w.totals[counter]={}
			w.totals[counter][s.mode]=int(w.totals[counter].get(s.mode,0))+1
			for uid in ordered_members(s):
				if outcome=="complete": w.event("leisure_completed",uid,{"mode":s.mode,"role":"performer","minutes":s.members[uid].minutes,"session":id})
				remove(w,w.animals[uid],"complete" if outcome=="complete" else "cancelled")
		return
	if s.mode in Games.MODES:
		var result:=Games.tick(w,s)
		if result=="complete":
			if not w.totals.has("games_completed"): w.totals.games_completed={}
			w.totals.games_completed[s.mode]=int(w.totals.games_completed.get(s.mode,0))+1
			for uid in ordered_members(s):
				w.event("game_completed",uid,{"mode":s.mode,"session":s.id,"minutes":s.members[uid].minutes,"outcome":s.game.duplicate(true)})
				remove(w,w.animals[uid],"complete")
		elif result=="cancel":
			var members:=ordered_members(s)
			if not members.is_empty(): remove(w,w.animals[members[0]],"cancelled")
		return
	for uid in ordered_members(s):
		var a:Dictionary=w.animals[uid]; var m:Dictionary=s.members[uid]
		if w.continuous_space_enabled and w.Motor.exercise_job(a):
			if not Needs.mobile(a) or a.hunger>=39 or a.thirst>=50 or a.energy<=48 or Injury.needs_rest(a) or not a.get("defense",{}).is_empty(): remove(w,a)
			continue
		if not eligible(a,w.continuous_space_enabled): remove(w,a); continue
		if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): continue
		var goal:Vector2i=w.pos(m.slot)
		if not w.walkable(goal,false): remove(w,a); continue
		if w.pos(a.cell)!=goal:
			w.approach(a,{"id":s.resource if s.resource!="" else s.id,"goal":goal},"fly" if Profiles.flies(a) else "seek_play")
			continue
		if w.continuous_space_enabled and s.mode in ["hop","roll"] and m.role=="performer":
			if a.has("rt_space"): continue
			if not bool(m.get("exercise_done",false)):
				w.Motor.queue_exercise(w,a,s.mode,s.id)
				continue
			m.erase("exercise_done")
		if w.spatial_motion_enabled and s.mode!="climb" and not w.SpatialMotion.arrive(w,a,goal,m.role=="performer" and s.mode in ["dance","aerial_show"] and Profiles.flies(a)): continue
		if s.mode in ["play_leaf","hide","play_water","bathe"] and not Habitat.interact(w,a,s): remove(w,a); continue
		if s.mode=="climb":
			if not w.attach(a,s.resource):
				if not a.has("rt_space"): remove(w,a)
				continue
		else: w.detach(a)
		a.target=s.resource; active.append(uid)
	var performers:=0; var performer_ids:Array=[]
	for uid in active:
		if s.members[uid].role=="performer": performers+=1; performer_ids.append(uid)
	var social_count:=active.size() if performers>0 else 0
	if s.mode in ["chat","companion"] and social_count<2: return
	if social_count>=2:
		s.group_minutes=int(s.group_minutes)+5; w.totals.play_minutes=int(w.totals.play_minutes)+5
		if s.group_minutes>=20 and not s.group_completed:
			s.group_completed=true; w.totals.play_sessions=int(w.totals.play_sessions)+1
	for uid in active:
		var a:Dictionary=w.animals[uid]; var m:Dictionary=s.members[uid]
		var nearby:Array=[]; var nearby_performers:Array=[]
		for other in active:
			if uid==other or w.distance(w.pos(a.cell),w.pos(w.animals[other].cell))>6: continue
			nearby.append(other)
			if other in performer_ids: nearby_performers.append(other)
		if m.role=="watcher" and nearby_performers.is_empty(): continue
		if s.mode in ["chat","companion"] and nearby_performers.is_empty(): continue
		var category:String=spec.category; var joy:float=float(spec.joy)*float(Traits.interest(a,category))*maxf(0.12,1.0-float(a.activity_saturation[category])/100.0)
		a.activity="watch" if m.role=="watcher" else "rest" if w.continuous_space_enabled and s.mode in ["hop","roll"] else s.mode
		if s.mode!="chase":
			var look:Vector2i=w.pos(s.center)-w.pos(a.cell)
			if s.resource!="" and w.resources.has(s.resource) and w.resources[s.resource].kind!="water": look=w.pos(w.resources[s.resource].cell)-w.pos(a.cell)
			if look!=Vector2i.ZERO: a.direction=6 if absi(look.x)>absi(look.y) and look.x>0 else 4 if absi(look.x)>absi(look.y) else 2 if look.y>0 else 8
		if m.role=="watcher":
			var quality:=0.0
			for other in nearby_performers:
				quality+=Traits.performance(w.animals[other],s.mode)*0.5+Traits.attraction(a,w.animals[other],"performance")*0.5
			joy*=0.35+0.5*quality/nearby_performers.size()
		else: Traits.practice(a,s.mode,5)
		a.entertainment=minf(100,float(a.entertainment)+joy); a.activity_saturation[category]=minf(100,float(a.activity_saturation[category])+3.2)
		NutritionSize.pay_energy(a,maxf(0,float(a.energy)-float(spec.energy)*(0.3 if m.role=="watcher" else 1.0))); a.hunger=minf(100,float(a.hunger)+0.15)
		if not nearby.is_empty():
			if int(m.minutes)==0: w.event("social_contact_started",uid,{"session":s.id,"mode":s.mode,"partner":nearby[0]})
			a.social=minf(100,float(a.social)+4.0)
			for other in nearby:
				Relations.contact(a,other,5,w.minute)
				if not m.has("contacts"): m.contacts={}
				m.contacts[other]=int(m.contacts.get(other,0))+5
		else: w.totals.solo_minutes=int(w.totals.solo_minutes)+5
		if s.mode in ["observe","sniff","climb"] and s.resource!="" and s.resource not in a.discoveries:
			a.discoveries.append(s.resource); if_discovery(a)
		m.minutes=int(m.minutes)+5
		w.totals.leisure_modes[s.mode]=int(w.totals.leisure_modes.get(s.mode,0))+5
		if m.role=="watcher": w.totals.watch_minutes=int(w.totals.watch_minutes)+5
		if m.minutes>=int(spec.duration):
			for other in active:
				if uid!=other and m.get("contacts",{}).get(other,0)>=20: Relations.contact(a,other,0,w.minute,true)
			w.event("leisure_completed",uid,{"mode":s.mode,"role":m.role,"minutes":m.minutes,"session":id}); remove(w,a,"complete")
static func if_discovery(a:Dictionary)->void:
	a.last_discovery_age=int(a.age)
	if a.discoveries.size()>48: a.discoveries.pop_front()
static func valid_actor(a:Dictionary)->bool:
	if a.has("boredom") or a.has("interest") or a.has("curiosity"): return false
	if not a.leisure_id is String or not a.activity_saturation is Dictionary or a.activity_saturation.size()!=CATEGORIES.size() or not a.discoveries is Array or a.discoveries.size()>48: return false
	if not Vitals.bounded(a.last_discovery_age,0,float(a.age)) or a.last_discovery_age!=floor(float(a.last_discovery_age)): return false
	for c in CATEGORIES:
		if not Vitals.bounded(a.activity_saturation.get(c),0,100): return false
	return Traits.valid(a)
static func valid_sessions(w,sessions:Dictionary,actors:Dictionary,resources:Dictionary,now:int,next_id:int)->bool:
	var seen:Dictionary={}; var largest:=0
	for id in sessions:
		var s:Variant=sessions[id]
		if not id is String or not id.begins_with("activity:") or not id.get_slice(":",1).is_valid_int() or not s is Dictionary or s.get("id")!=id or not MODES.has(s.get("mode")): return false
		largest=maxi(largest,int(id.get_slice(":",1)))
		if not s.get("center") is Array or s.center.size()!=2 or not w.inside(w.pos(s.center)) or not s.get("members") is Dictionary or s.members.is_empty(): return false
		if s.resource!="" and not resources.has(s.resource): return false
		if int(s.created)>now or int(s.created)<0 or int(s.group_minutes)<0 or not s.group_completed is bool: return false
		var slots:Dictionary={}
		for uid in s.members:
			if seen.has(uid) or not actors.has(uid) or actors[uid].leisure_id!=id or actors[uid].play_partner!="" or not actors[uid].alive or actors[uid].is_egg: return false
			var m:Dictionary=s.members[uid]
			if m.role not in ["performer","watcher"] or not m.slot is Array or m.slot.size()!=2 or not w.inside(w.pos(m.slot)) or int(m.minutes)<0 or int(m.minutes)>=int(MODES[s.mode].duration): return false
			if not m.has("contacts"): m.contacts={}
			if m.has("exercise_done") and (s.mode not in ["hop","roll"] or m.role!="performer" or not m.exercise_done is bool or not m.exercise_done): return false
			if not m.contacts is Dictionary: return false
			for other in m.contacts:
				if other==uid or not actors.has(other) or not (m.contacts[other] is int or m.contacts[other] is float) or m.contacts[other]<0 or m.contacts[other]>m.minutes: return false
			var k:String=w.key(w.pos(m.slot))
			if slots.has(k): return false
			slots[k]=true; seen[uid]=true
		if s.mode in Games.MODES and not Games.valid(w,s,actors,resources): return false
		if s.mode in Tasks.MODES and not Tasks.valid(w,s,actors,resources): return false
	for a in actors.values():
		if a.leisure_id!="" and not seen.has(a.uid): return false
	return next_id>largest
