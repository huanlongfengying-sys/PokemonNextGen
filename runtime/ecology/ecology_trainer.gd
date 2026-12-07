extends RefCounted
## Authority remains in world.animals. A team is an ordered view of the
## actor's custody fields; the native bag is the only item-count owner.
const Bag=preload("res://runtime/pokemon_bag.gd")
const Capture=preload("res://runtime/pokemon_capture.gd")
const Party=preload("res://runtime/pokemon_party.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const PLAYER="trainer:player"
const MODES=["follow","free","stay"]
const STARTER_BALLS=10

static func trainer_id(id:String)->bool:
	return id.begins_with("trainer:") and id.length()>8 and id.length()<=96

static func register(w,id:String,starter_balls:int=0)->bool:
	if not trainer_id(id) or w.trainers.has(id) or starter_balls<0: return false
	var bag=Bag.new(w.individual.catalog)
	if starter_balls>0 and not bag.add("POKEBALL",starter_balls): return false
	w.trainers[id]={"bag":bag.snapshot()}
	return true

static func bag(w,id:String)->RefCounted:
	if not w.trainers.has(id): return null
	var b=Bag.new(w.individual.catalog)
	if not b.restore(w.trainers[id].bag): return null
	return b

static func team(w,id:String)->Array:
	var rows:Array=[]
	for a in w.animals.values():
		if a.get("trainer_id","")==id and a.alive: rows.append(a)
	rows.sort_custom(func(a,b): return int(a.party_slot)<int(b.party_slot))
	return rows.map(func(a):return a.uid)

static func slot(w,id:String)->int:
	var used:Dictionary={}
	for uid in team(w,id): used[int(w.animals[uid].party_slot)]=true
	for i in range(Party.PARTY_LIMIT):
		if not used.has(i): return i
	return -1

static func owned(a:Dictionary,id:String)->bool:
	return a.get("custody","")=="trainer" and a.get("trainer_id","")==id

static func contained(a:Dictionary)->bool:
	return a.has("containment")

static func relation(a:Dictionary,id:String)->Dictionary:
	return a.get("relationships",{}).get(id,{"affinity":0,"trust":0,"contact_minutes":0,"last_contact":-1})

static func willingness(a:Dictionary,id:String)->float:
	var r:=relation(a,id)
	return clampf((float(r.trust)*0.65+float(r.affinity)*0.35)/100.0,0.0,1.0)

static func permission(a:Dictionary,id:String,order:String)->bool:
	if not owned(a,id) or not a.alive: return false
	if order=="release": return contained(a)
	if order not in MODES and order!="recall": return false
	if order=="recall" and a.get("ball","")=="": return false
	# Emergency and social needs can override a non-emergency goal.
	return true

static func contact(w,id:String,at:Vector2i,a:Dictionary,limit:int=3)->bool:
	if not w.trainers.has(id) or not w.inside(at) or not a.alive or a.is_egg or not w.visible_body(a): return false
	if w.region_id(at)!=w.region_id(w.pos(a.cell)) or w.distance(at,w.pos(a.cell))>limit: return false
	if not w.Defense.detectable(w,at,a): return false
	var from:=Vector3(at.x*32.0,at.y*32.0,16.0)
	return w.Habitat.sight_clear(w,from,w.Motor.point3(w,a)+Vector3(0,0,8))

static func greet(w,id:String,at:Vector2i,uid:String)->bool:
	if w.biology_pending() or not w.animals.has(uid): return false
	var a:Dictionary=w.animals[uid]
	if not contact(w,id,at,a) or w.Defense.active(a) or w.duel_of(uid)!="" or a.hp<=0: return false
	var r:=relation(a,id)
	if int(r.last_contact)>=0 and w.minute-int(r.last_contact)<5: return false
	Relations.contact(a,id,0,w.minute,true)
	record(w,a,"trainer_contact",{"trainer":id})
	return true

static func record(w,a:Dictionary,kind:String,data:Dictionary)->void:
	w.event(kind,a.uid,data)
	Relations.remember(a,{"kind":kind,"minute":w.minute,"data":data.duplicate(true)})

static func quiet(w,a:Dictionary)->bool:
	if w.duel_of(a.uid)!="" or w.rampage_ids.has(a.uid) or a.is_egg or not a.alive: return false
	if a.attached!="" or a.play_partner!="" or a.leisure_id!="" or not a.courtship.is_empty(): return false
	if not w.Defense.grounded(a) or w.Birds.dependent(a) or w.Tribes.on_duty(w,a.uid): return false
	for k in ["underground","bird_carry","bird_hunt","material_job","material_carry","cave_food","meat_carry","caught_by","rt_air","rt_space","rt_walk","battle_transform","morph","body_shape"]:
		if a.has(k): return false
	for hunter in w.animals.values():
		if hunter.get("bird_hunt",{}).get("prey","")==a.uid: return false
	return true

static func eligible(w,id:String,at:Vector2i,a:Dictionary)->bool:
	return not w.biology_pending() and a.get("custody","")=="wild" and a.hp>0 and slot(w,id)>=0 and contact(w,id,at,a,5) and quiet(w,a)

static func bind(w,a:Dictionary,id:String,ball_id:String,put_inside:bool)->void:
	var index:=slot(w,id)
	w.Tribes.leave(w,a.uid,"trainer_join")
	w.Defense.clear(w,a,"trainer_join")
	w.SpatialMotion.release(a)
	a.erase("region_journey");a.custody="trainer"; a.trainer_id=id; a.party_slot=index
	a.ball=ball_id; a.original_trainer=id; a.obtained_map=w.region_id(w.pos(a.cell))
	a.trainer_mode="free"; a.trainer_anchor=a.cell.duplicate()
	if put_inside: enter(w,a,id)
	record(w,a,"trainer_joined",{"trainer":id,"ball":ball_id,"slot":index,"voluntary":not put_inside})

# Capture admission is not social invitation admission. A walking or
# conventionally fighting target can be hit by the physical ball.
static func capture_reason(w,id:String,at:Vector2i,a:Dictionary)->String:
	if w.biology_pending():return "world_transaction_pending"
	if a.get("custody","")!="wild":return "already_owned"
	if not a.alive or a.is_egg or a.hp<=0:return "invalid_capture_target"
	if slot(w,id)<0:return "party_full"
	if not contact(w,id,at,a,5):return "target_out_of_reach"
	if a.attached!="" or w.Birds.dependent(a) or w.Tribes.on_duty(w,a.uid) or w.rampage_ids.has(a.uid):return "target_reserved"
	for key in ["underground","bird_carry","bird_hunt","material_job","material_carry","cave_food","meat_carry","caught_by","rt_air","rt_space","battle_transform","morph","body_shape"]:
		if a.has(key):return "target_busy_"+key
	for hunter in w.animals.values():
		if hunter.get("bird_hunt",{}).get("prey","")==a.uid:return "target_hunted"
	var sid:String=w.duel_of(a.uid)
	if sid!="":
		var s:Dictionary=w.duels[sid]
		if s.ids.size()!=2 or s.has("predator") or s.has("competition") or s.has("rampage") or s.has("cave") or s.get("airborne_combat",false) or s.get("water_combat",false):return "target_special_bout"
	return ""
static func begin_throw(w,id:String,at:Vector2i,uid:String,ball_id:String)->Dictionary:
	if not w.animals.has(uid): return {"ok":false,"reason":"missing_target"}
	var a:Dictionary=w.animals[uid]
	var reason:=capture_reason(w,id,at,a)
	if reason!="":return {"ok":false,"reason":reason}
	var b=bag(w,id)
	if b==null or ball_id not in Capture.BALLS or "PokeBall" not in w.individual.catalog.get_record("items",ball_id).get("flags",[]) or not b.remove(ball_id): return {"ok":false,"reason":"no_ball"}
	w.trainers[id].bag=b.snapshot()
	var origin:=Vector2(at)*32.0
	var target:Vector2=w.Motor.point(a)
	var token:Dictionary={"ok":true,"trainer":id,"uid":uid,"ball":ball_id,"origin":origin,"aim":target,"at":at,"settled":false}
	w.event("trainer_ball_launched",uid,{"trainer":id,"ball":ball_id,"origin":w.Motor.pack(origin),"aim":w.Motor.pack(target)})
	return token

# Sweep the current actual body positions, not a frozen target at launch.
# The first contact with a solid or a different body blocks the chosen throw.
static func ball_contact(w,token:Dictionary,from:Vector2,to:Vector2)->Dictionary:
	var best:=2.0; var hit_uid:=""
	var terrain:=Carrier.terrain_hit(w,from,to,"ball")
	if not terrain.is_empty(): best=float(terrain.fraction)
	for other in w.animals.values():
		if not other.alive or not w.visible_body(other) or absf(w.Motor.point3(w,other).z)>16: continue
		var f:=Carrier.fraction(other,from,to,w.Motor.point(other),"ball")
		if f>=0 and f<best: best=f; hit_uid=other.uid
	return {} if best>1.0 else {"fraction":best,"uid":hit_uid,"point":from.lerp(to,best)}

static func settle_throw(w,token:Dictionary,hit:bool,legacy_dodge:bool=false)->Dictionary:
	if not token.get("ok",false) or token.get("settled",true): return {"ok":false,"reason":"already_settled"}
	token.settled=true
	var id:String=token.trainer; var uid:String=token.uid; var ball_id:String=token.ball; var at:Vector2i=token.at
	var result:Dictionary={"ok":true,"caught":false,"shakes":0,"missed":true}
	if not w.animals.has(uid): return result
	var a:Dictionary=w.animals[uid]
	if hit and capture_reason(w,id,at,a)=="":
		var strength:float=float(w.individual.stats(a).ATTACK)
		var speed:float=w.individual.speed_stat(a)
		var trust:=willingness(a,id)
		var resistance:float=clampf((float(a.energy)/100.0)*0.5+strength/(strength+100.0)*0.25+speed/(speed+100.0)*0.25,0.0,1.0)
		var dodge:float=clampf(speed/(speed+120.0)*float(a.energy)/100.0*(1.0-trust)*0.25,0.0,0.25)
		if not legacy_dodge or w.rng.randf()>=dodge:
			result=Capture.attempt(w.individual.unit(a),ball_id,{"wild":true,"capture_forbidden":false,"physical_resistance_multiplier":clampf(1.35-resistance+trust*0.55,0.35,1.9)},w.rng)
			result["missed"]=false
	record(w,a,"trainer_ball_thrown",{"trainer":id,"ball":ball_id,"caught":result.get("caught",false),"shakes":result.get("shakes",0),"missed":result.get("missed",false)})
	if result.get("caught",false):
		var sid:String=w.duel_of(uid)
		if sid!="":w.Combat.finish(w,sid,"interrupted")
		w.Social.cancel(w,a);w.Leisure.remove(w,a,"trainer_capture");w.Courtship.cancel(w,a)
		bind(w,a,id,ball_id,true)
	elif a.alive and a.get("custody","")=="wild" and w.duel_of(uid)=="": w.Defense.alert(w,a,"player",at,"player")
	return result

# Legacy low-level native test entry: production input uses the same paid
# token/sweep/settlement incrementally through TrainerBallFlight.
static func throw_ball(w,id:String,at:Vector2i,uid:String,ball_id:String)->Dictionary:
	var token:=begin_throw(w,id,at,uid,ball_id)
	if not token.ok: return token
	var contact:=ball_contact(w,token,token.origin,token.aim)
	return settle_throw(w,token,contact.get("uid","")==uid,true)

static func join(w,id:String,at:Vector2i,uid:String,ball_id:String="POKEBALL")->bool:
	if not w.animals.has(uid): return false
	var a:Dictionary=w.animals[uid]
	if not eligible(w,id,at,a) or willingness(a,id)<0.65 or w.Defense.active(a): return false
	var b=bag(w,id)
	if b==null or ball_id not in Capture.BALLS or not b.remove(ball_id): return false
	w.trainers[id].bag=b.snapshot()
	bind(w,a,id,ball_id,false)
	return true

static func enter(w,a:Dictionary,id:String)->void:
	w.Defense.clear(w,a,"contained")
	w.SpatialMotion.release(a)
	w.Motor.cancel_walk(a)
	w.journey_paths.erase(a.uid); w.space_segments.erase(a.uid)
	a.erase("rt_position"); a.erase("space_destination")
	a.target=""; a.activity="rest"
	# A unique ball container is attached to the original UID. The default
	# internal environment explicitly suspends external biology; no healing.
	a.containment={"id":"ball:"+a.uid,"kind":"ball","owner":id,"clock":"paused"}
	w.motion_grid.clear(); w.motion_index_cache={}
	record(w,a,"trainer_contained",{"trainer":id,"container":a.containment.id})

# Unlike catching a stranger, recalling an owned actor may interrupt routine
# navigation and social activity. The ball/UID is the existing authority.
static func recall_result(w,id:String,at:Vector2i,uid:String)->Dictionary:
	if w.biology_pending():return {"ok":false,"reason":"world_transaction_pending","uid":uid}
	if not w.animals.has(uid):return {"ok":false,"reason":"missing_target"}
	var a:Dictionary=w.animals[uid]
	if not permission(a,id,"recall") or contained(a):return {"ok":false,"reason":"not_recallable","uid":uid}
	if not contact(w,id,at,a,6):return {"ok":false,"reason":"recall_out_of_reach","uid":uid}
	# Do not erase a live carrying, nesting, transformation or spatial
	# transaction. Return an actual reason instead of corrupting its ledger.
	for k in ["underground","bird_carry","bird_hunt","material_job","material_carry","cave_food","meat_carry","caught_by","rt_air","rt_space","battle_transform","morph","body_shape"]:
		if a.has(k):return {"ok":false,"reason":"recall_busy_"+k,"uid":uid}
	if a.attached!="" or w.Birds.dependent(a) or w.Tribes.on_duty(w,uid):return {"ok":false,"reason":"recall_reserved","uid":uid}
	for hunter in w.animals.values():
		if hunter.get("bird_hunt",{}).get("prey","")==uid:return {"ok":false,"reason":"recall_hunted","uid":uid}
	var sid:String=w.duel_of(uid)
	if sid!="":
		var s:Dictionary=w.duels[sid]
		if s.has("predator") or s.has("competition") or s.has("rampage"):return {"ok":false,"reason":"recall_special_bout","uid":uid}
		if s.get("hostile",false) and s.ids.size()>2:
			if not w.Realtime.Group.withdraw_member(w,s,uid):return {"ok":false,"reason":"recall_wait_combat","uid":uid}
			w.Realtime.Group.detach_ready(w)
			if w.duel_of(uid)!="":
				var pending:Dictionary=w.get_meta("trainer_pending_recalls",{})
				pending[uid]={"trainer":id,"at":at};w.set_meta("trainer_pending_recalls",pending)
				return {"ok":true,"pending":true,"reason":"recall_wait_combat","uid":uid}
		else:
			w.Combat.finish(w,sid,"interrupted")
	w.Motor.cancel_walk(a)
	w.Social.cancel(w,a);w.Leisure.remove(w,a,"trainer_recall");w.Courtship.cancel(w,a)
	w.Defense.clear(w,a,"trainer_recall")
	if not quiet(w,a):return {"ok":false,"reason":"recall_reserved","uid":uid}
	enter(w,a,id)
	return {"ok":true,"uid":uid}
static func recall(w,id:String,at:Vector2i,uid:String)->bool:
	return recall_result(w,id,at,uid).get("ok",false)

# Only the original world owns the withdrawal queue. Complete the same
# request when the paid encounter has settled; never auto-recall a stranger.
static func pump_recalls(w)->void:
	if not w.has_meta("trainer_pending_recalls") or w.biology_pending():return
	var rows:Dictionary=w.get_meta("trainer_pending_recalls",{})
	for uid in rows.keys():
		if w.duel_of(uid)!="":continue
		var q:Dictionary=rows[uid];rows.erase(uid)
		var at:Vector2i=w.player_obstacle if q.trainer==PLAYER and w.inside(w.player_obstacle) else q.at
		var result:=recall_result(w,q.trainer,at,uid)
		if not result.get("ok",false):w.event("trainer_recall_failed",uid,{"trainer":q.trainer,"reason":result.get("reason","unavailable")})
	if rows.is_empty():w.remove_meta("trainer_pending_recalls")

static func release_actor(w,id:String,at:Vector2i,uid:String)->bool:
	if w.biology_pending() or not w.animals.has(uid) or not w.inside(at): return false
	var a:Dictionary=w.animals[uid]
	if not permission(a,id,"release"): return false
	for radius in range(2,7):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius: continue
				var p:=at+Vector2i(x,y)
				if not w.inside(p) or w.region_id(at)!=w.region_id(p) or not w.SpatialMotion.landing_clear(w,a,p): continue
				if w.Profiles.aquatic_resident(a) and not w.Entities.Basins.supports(w,a,p):continue
				a.cell=w.xy(p); a.erase("containment"); a.trainer_anchor=a.cell.duplicate()
				a.activity="rest"; a.target=""
				w.motion_grid.clear(); w.motion_index_cache={}
				record(w,a,"trainer_released",{"trainer":id,"cell":a.cell.duplicate()})
				return true
	return false

static func set_mode(w,id:String,uid:String,mode:String)->bool:
	if w.biology_pending() or not w.animals.has(uid): return false
	var a:Dictionary=w.animals[uid]
	if not permission(a,id,mode) or mode not in MODES: return false
	a.trainer_mode=mode; a.trainer_anchor=a.cell.duplicate()
	record(w,a,"trainer_goal",{"trainer":id,"mode":mode})
	return true

static func goal_tick(w,a:Dictionary)->bool:
	if a.get("custody","")!="trainer" or contained(a) or not w.Profiles.mobile(a): return false
	if a.hunger>=39 or a.thirst>=50 or a.energy<30 or w.Injury.needs_rest(a) or w.Defense.active(a) or w.duel_of(a.uid)!="" or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty(): return false
	var mode:String=a.trainer_mode
	var at:Vector2i=w.player_obstacle if a.trainer_id==PLAYER and mode=="follow" else w.pos(a.trainer_anchor)
	if not w.inside(at): return false
	var here:Vector2i=w.pos(a.cell)
	var radius:int=3 if mode=="follow" else 8 if mode=="free" else 2
	if w.distance(here,at)<=radius: return false
	# Orders are goals, not forced position changes. A frightened or
	# exhausted creature can ignore them and attend to its real needs.
	if a.stress>85 and willingness(a,a.trainer_id)<0.4: return false
	var options:Array[Vector2i]=[]
	for d in w.DIRS:
		var p:Vector2i=at+d*2
		if w.inside(p) and w.region_id(p)==w.region_id(here) and (w.Entities.liquid_at(w,p) if w.Profiles.aquatic_resident(a) else w.walkable(p)): options.append(p)
	options.sort_custom(func(p,q):return w.distance(here,p)<w.distance(here,q))
	for p in options:
		if w.Profiles.aquatic_resident(a):
			var path:Array=w.Courtship.water_path(w,here,p)
			if not path.is_empty() and w.Motor.queue_ground(w,a,path[0],"swim"): return true
		else:
			w.approach(a,{"id":a.trainer_id,"goal":p},"fly" if w.Profiles.flies(a) else "crawl")
			if a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)!=here: return true
	return false

static func valid(w,rows:Variant,actors:Dictionary)->bool:
	if not rows is Dictionary: return false
	for id in rows:
		if not id is String or not trainer_id(id) or not rows[id] is Dictionary or rows[id].size()!=1: return false
		var b=Bag.new(w.individual.catalog)
		if not b.restore(rows[id].get("bag")): return false
	var occupied:Dictionary={}
	for a in actors.values():
		if a.get("custody","")=="wild":
			if a.has("trainer_id") or a.has("containment") or a.has("party_slot") or a.has("trainer_mode") or a.has("trainer_anchor"): return false
			continue
		var id:Variant=a.get("trainer_id")
		if a.get("custody")!="trainer" or not id is String or not rows.has(id) or a.original_trainer=="" or a.ball=="" or a.is_egg: return false
		if not w.Combat.integral(a.get("party_slot")) or int(a.party_slot)<0 or int(a.party_slot)>=Party.PARTY_LIMIT: return false
		if a.alive:
			var key:String=id+":"+str(int(a.party_slot))
			if occupied.has(key): return false
			occupied[key]=true
		var anchor:Variant=a.get("trainer_anchor")
		if a.get("trainer_mode") not in MODES or not anchor is Array or anchor.size()!=2 or not w.inside(w.pos(anchor)): return false
		if contained(a):
			if not a.alive or a.containment!={"id":"ball:"+a.uid,"kind":"ball","owner":id,"clock":"paused"} or a.attached!="" or a.play_partner!="" or a.leisure_id!="" or not a.courtship.is_empty() or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("underground"): return false
	return true
