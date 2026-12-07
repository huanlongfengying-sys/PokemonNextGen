extends RefCounted
## Intent adapter only. Actual movement, costs and damage remain in Realtime.
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
const TACTICS=["auto","attack","defend","withdraw"]
const ACTIONS=["move","evade","stop","retreat","jump","guard","counter"]
static func pending(s:Dictionary,a:Dictionary)->Dictionary:
	return s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("trainer_order",{})
static func move_pending(s:Dictionary,a:Dictionary)->bool:
	return pending(s,a).get("kind")=="move"
static func recipe_for(w,a:Dictionary,value:String)->Dictionary:
	if not value.begins_with("recipe:"): return w.Realtime.Program.native_recipe(w,value)
	var key:=value.trim_prefix("recipe:")
	var p:Dictionary=w.Realtime.Program.records(a).get(key,{}).get("recipe",{})
	return p if not p.is_empty() and w.Realtime.Program.recipe_key(p)==key and w.Realtime.Program.research_intent(a,key) and w.Realtime.Program.chain_allowed(w,a,p) else {}
static func recipe(w,s:Dictionary,a:Dictionary)->Dictionary:
	var o:=pending(s,a)
	if o.get("kind")!="move" or int(s.rt.ticks)<int(o.react) or int(s.rt.ticks)>int(o.expires): return {}
	var p:=recipe_for(w,a,str(o.move))
	if o.get("target",w.Realtime.Group.opponent(s,a.uid))!=w.Realtime.Group.opponent(s,a.uid) or not w.Realtime.Program.Operations.evaluate(w,s,a,w.Realtime.Program,o.get("condition","always"),p): return {}
	return p if w.Realtime.Program.knows(w,a,p) and w.Realtime.Program.executable(w,s,a,p) and w.Realtime.Stamina.available(a,p.base,w.Realtime.Program.Energy.discount(w,a,p),p) else {}
static func cave_can_signal(w,cave:String,at:Vector2i,a:Dictionary)->bool:
	if a.get("underground",{}).get("cave","")!=cave or not w.caves.has(cave): return false
	var c:Dictionary=w.caves[cave]; var from:=Vector2(at)*32.0; var dest:Vector2=w.Motor.point(a)
	if from.distance_to(dest)>224.0: return false
	var n:=maxi(1,ceili(from.distance_to(dest)/4.0))
	for i in range(n+1):
		if w.Caves.tile(c,w.Caves.local_cell(from.lerp(dest,float(i)/n))).is_empty(): return false
	return true
static func source_at(w,at:Vector2i,a:Dictionary)->Vector2i:
	var cave:String=a.get("underground",{}).get("cave","")
	if cave!="":
		if w.cave_player.get("cave","")==cave and w.pos(w.cave_player.cell)==at and cave_can_signal(w,cave,at,a): return at
		if not w.cave_player.is_empty(): return Vector2i(-1,-1)
		for p in w.caves.get(cave,{}).get("portals",[]):
			if not p.open or w.distance(at,w.pos(p.surface))>1: continue
			if not w.Habitat.sight_clear(w,Vector3(at.x*32.0,at.y*32.0,16),Vector3(p.surface[0]*32.0,p.surface[1]*32.0,8)): continue
			var mouth:Vector2i=w.pos(p.inside)
			if cave_can_signal(w,cave,mouth,a): return mouth
		return Vector2i(-1,-1)
	if not w.cave_player.is_empty() or not w.inside(at) or w.region_id(at)!=w.region_id(w.pos(a.cell)) or w.distance(at,w.pos(a.cell))>7: return Vector2i(-1,-1)
	return at if can_signal(w,{},at,a) else Vector2i(-1,-1)
static func can_signal(w,s:Dictionary,at:Vector2i,a:Dictionary)->bool:
	if s.has("cave") or a.has("underground"): return cave_can_signal(w,str(s.get("cave",a.get("underground",{}).get("cave",""))),at,a)
	if w.distance(at,w.pos(a.cell))>7: return false
	var origin:=Vector3(at.x*32.0,at.y*32.0,16)
	var target:Vector3=w.Motor.point3(w,a)
	if target.z<0:
		# Surface signal enters a real continuous liquid column, not through rock/ice.
		var surface:=Vector3(target.x,target.y,-0.01)
		return target.z>=-48.0 and w.Habitat.sight_clear(w,origin,Vector3(target.x,target.y,0.1)) and w.Realtime.AirSkill.Water.segment(w,surface,target)
	return w.Habitat.sight_clear(w,origin,target+Vector3(0,0,8))
static func hear(w,id:String,at:Vector2i,a:Dictionary)->bool:
	return Trainer.owned(a,id) and not Trainer.contained(a) and w.trainers.has(id) and a.alive and a.hp>0 and source_at(w,at,a).x>=0
static func start(w,id:String,at:Vector2i,uid:String,target:String)->bool:
	if not w.animals.has(uid) or not w.animals.has(target) or uid==target or w.biology_pending(): return false
	var a:Dictionary=w.animals[uid]; var b:Dictionary=w.animals[target]
	if not hear(w,id,at,a) or b.get("trainer_id","")==id or source_at(w,at,b).x<0: return false
	if a.has("underground") or b.has("underground"):
		if not a.has("underground") or not b.has("underground") or not w.Caves.start_spar(w,a,b): return false
		w.duels[w.duel_of(uid)].field_trainer=id
		return true
	var wet_a:bool=w.Realtime.AirSkill.Water.submerged(a); var wet_b:bool=w.Realtime.AirSkill.Water.submerged(b)
	if wet_a and wet_b and a.species_id==b.species_id:
		if not w.Combat.start_water(w,a,b): return false
		w.duels[w.duel_of(uid)].field_trainer=id
		return true
	if w.Realtime.get_script_constant_map().get("SPATIAL_BOUT_READY",false) and (wet_a or wet_b or w.Profiles.aquatic_resident(a) or w.Profiles.aquatic_resident(b) or w.Profiles.flies(a) or w.Profiles.flies(b) or w.Motor.point3(w,a).z>0 or w.Motor.point3(w,b).z>0):
		return w.Combat.start_spatial(w,a,b,id)
	if not w.visible_body(b): return false
	if w.Realtime.Group.bridge_possible(w,a,b): return w.Realtime.Group.request_trainer(w,a,b,id)
	return w.Combat.start(w,uid,target,false,id)
static func issue(w,id:String,at:Vector2i,uid:String,kind:String,value:String="",target:String="",condition:Variant="always")->Dictionary:
	if not w.animals.has(uid) or w.biology_pending(): return {"ok":false,"reason":"missing_or_busy"}
	var a:Dictionary=w.animals[uid]
	if not hear(w,id,at,a): return {"ok":false,"reason":"not_heard_or_owned"}
	var sid:String=w.duel_of(uid)
	if sid=="" or w.duels[sid].phase!="realtime": return {"ok":false,"reason":"not_fighting"}
	var s:Dictionary=w.duels[sid]; var m:Dictionary=s.rt.motors[uid]
	if s.rt.ending!="": return {"ok":false,"reason":"venue"}
	if kind=="tactic":
		if value not in TACTICS: return {"ok":false,"reason":"unknown_tactic"}
		if value=="auto": m.erase("trainer_tactic"); m.erase("trainer_order"); m.erase("trainer_hold_until")
		else: m.trainer_tactic=value
		w.event("trainer_tactic",uid,{"session":sid,"trainer":id,"value":value})
		return {"ok":true,"uid":uid}
	if kind not in ACTIONS: return {"ok":false,"reason":"unknown_order"}
	if kind=="move":
		var p:=recipe_for(w,a,value)
		if not w.Realtime.Program.knows(w,a,p) or not w.Realtime.Program.venue_permits(s,p.base): return {"ok":false,"reason":"unknown_or_unsupported_move"}
		if not w.Realtime.Stamina.COSTS.has(p.base): return {"ok":false,"reason":"unknown_or_unsupported_move"}
		if not w.Realtime.Program.Operations.guard_valid(condition): return {"ok":false,"reason":"invalid_condition"}
		if target=="": target=w.Realtime.Group.opponent(s,uid)
		if target not in s.ids or not w.Realtime.Group.opposing(s,uid,target) or not w.animals[target].alive or w.animals[target].hp<=0: return {"ok":false,"reason":"invalid_target"}
	var trust:=Trainer.willingness(a,id)
	if kind in ["move","counter"] and (float(a.stress)>55.0+40.0*trust or float(a.energy)<15.0):
		w.event("trainer_order_refused",uid,{"session":sid,"kind":kind,"reason":"risk"})
		return {"ok":false,"reason":"refused"}
	if kind=="jump" and not (s.get("water_combat",false) or (s.get("spatial_bout",false) and w.Realtime.AirSkill.Water.submerged(a)) or (s.get("airborne_combat",false) and w.Profiles.flies(a)) or w.Realtime.Cognition.ground_jump_possible(w,s,a)): return {"ok":false,"reason":"no_legal_vertical_motion"}
	var now:int=s.rt.ticks
	var delay:=ceili((w.Realtime.Cognition.reaction_seconds(w,a)+w.Realtime.Cognition.judgment_seconds(a,value if kind=="move" else "TACKLE")*(1.0-trust*0.5))*w.Motor.HZ)
	m.erase("trainer_hold_until")
	m.trainer_order={"kind":kind,"move":value if kind=="move" else "","issued":now,"react":now+delay,"expires":now+delay+(360 if kind=="move" else 180 if kind in ["evade","guard","jump"] else 45),"source":w.xy(source_at(w,at,a))}
	if kind=="move":
		m.trainer_order.target=target; m.trainer_order.condition=w.Realtime.Program.Operations.normalize_guard(condition)
	w.event("trainer_order",uid,{"session":sid,"trainer":id,"kind":kind,"move":m.trainer_order.move,"tick":now})
	return {"ok":true,"uid":uid,"reason":"cooldown_wait" if kind=="move" and not w.Realtime.Stamina.available(a,recipe_for(w,a,value).get("base",""),w.Realtime.Program.Energy.discount(w,a,recipe_for(w,a,value)),recipe_for(w,a,value)) else "accepted"}
static func released(w,s:Dictionary,a:Dictionary,move:String)->void:
	var o:=pending(s,a)
	var cast:Dictionary=s.rt.motors[a.uid].get("attack",{}).get("program",{})
	if o.get("kind")=="move" and recipe_for(w,a,o.move).get("base")==move and w.Realtime.Program.same_recipe(recipe_for(w,a,o.move),cast):
		s.rt.motors[a.uid].erase("trainer_order")
		w.event("trainer_order_executed",a.uid,{"session":s.id,"kind":"move","move":move,"tick":s.rt.ticks})
static func cancel_pending(w,s:Dictionary,uid:String,reason:String)->void:
	var m:Dictionary=s.get("rt",{}).get("motors",{}).get(uid,{})
	var o:Dictionary=m.get("trainer_order",{})
	if o.is_empty():return
	m.erase("trainer_order")
	w.event("trainer_order_cancelled",uid,{"session":s.id,"kind":o.kind,"move":o.move,"tick":s.rt.ticks,"reason":reason})
static func before(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	var now:int=s.rt.ticks
	if m.has("trainer_hold_until"):
		if now<=int(m.trainer_hold_until): return true
		m.erase("trainer_hold_until")
	var o:=pending(s,a)
	if o.is_empty(): return false
	if now>int(o.expires):
		w.event("trainer_order_expired",a.uid,{"session":s.id,"kind":o.kind,"move":o.move,"tick":now,"reason":"no_legal_opportunity"})
		m.erase("trainer_order"); return false
	if now<int(o.react) or o.kind=="move": return false
	if m.stun>0: return false
	if o.kind=="stop":
		if m.phase=="dash": w.Realtime.resolve(w,s,a,b,m,"interrupted")
		if m.phase=="windup": m.phase="ready"; m.age=0; m.erase("intent_program")
		m.erase("trainer_order"); m.trainer_hold_until=now+12
		w.event("trainer_order_executed",a.uid,{"session":s.id,"kind":"stop","tick":now})
		return true
	if m.phase=="dash": return false
	if o.kind=="counter":
		var enemy:Dictionary=s.rt.motors[b.uid]
		if enemy.phase!="recovery": return false
		var choice:Dictionary=w.Realtime.Program.selected(w,s,a)
		var move:String=choice.get("base","TACKLE")
		var p:Dictionary=w.Realtime.Program.native_recipe(w,move)
		if w.Realtime.Program.knows(w,a,p) and w.Realtime.Stamina.available(a,move):
			o.kind="move"; o.move=move; o.expires=now+mini(360,maxi(45,int(o.react)+360-now))
		return false
	if o.kind=="guard":
		for slot in a.moves:
			var move:String=slot.id
			var p:Dictionary=w.Realtime.Program.native_recipe(w,move)
			if w.Realtime.Program.barrier(move) and w.Realtime.Program.knows(w,a,p) and w.Realtime.Stamina.available(a,move):
				o.kind="move"; o.move=move; o.expires=mini(int(o.react)+360,now+180); return false
	if o.kind in ["evade","guard","jump"]:
		var foe:Dictionary=s.rt.motors[b.uid]
		if foe.phase not in ["windup","dash"]:
			# A defensive order must not be replaced by a fresh attack while
			# waiting for the next actual threat. Existing paid moves settle.
			if m.phase=="windup":m.phase="ready";m.age=0;m.erase("intent_program")
			return false
		if not can_signal(w,s,w.pos(o.source),b): return false
		var axis:Vector3=w.Motor.unpack3(foe.air_heading) if s.get("airborne_combat",false) else Vector3(float(foe.heading[0]),float(foe.heading[1]),0)
		if axis.length()<0.9: return false
		var intent:int=foe.get("intent_tick",now)
		var t:Dictionary=m.get("threat",{})
		if t.get("intent",-1)!=intent:
			t={"intent":intent,"first":now,"last":now,"identify":now,"react":now,"decide":now,"origin":w.Motor.pack3(w.Motor.point3(w,b)),"heading":w.Motor.pack3(axis),"ended":false,"cautious":true}
			m.threat=t
		t.cautious=true
		# A received warning supplies judgment information, but never skips the
		# physical response delay already accrued by the creature.
		if not t.has("evade_tick"): t.decide=mini(int(t.decide),maxi(now,maxi(int(t.react),int(t.identify))))
		if t.has("evade_tick") and int(t.evade_tick)<int(o.react): return false
		if m.phase=="windup":
			m.phase="ready"; m.age=0; m.erase("intent_program")
		if m.phase in ["ready","evade"] and w.Realtime.Cognition.choose(w,s,a,b,m,o.kind=="jump",o.kind=="evade" or o.kind=="guard")=="evade":
			if o.kind=="jump" and float(t.get("evade_direction",[0,0,0])[2])<=0: return false
			if float(t.get("evade_direction",[0,0,0])[2])>0 and (not s.get("airborne_combat",false) or (s.get("spatial_bout",false) and not w.Profiles.flies(a))) and not w.Realtime.AirSkill.Water.submerged(a):
				var before:Vector3=w.Motor.point3(w,a)
				if not w.Motor.Jump.begin(w,s,a): return false
				w.Realtime.Cognition.travelled(m,before.distance_to(w.Motor.point3(w,a)),w.Motor.point3(w,a))
			m.erase("trainer_order")
			w.event("trainer_order_executed",a.uid,{"session":s.id,"kind":o.kind,"tick":now})
			if w.Motor.Jump.active(a): return true
		return false
	if o.kind=="retreat":
		if m.phase=="windup": m.phase="ready"; m.age=0; m.erase("intent_program")
		if w.Motor.point3(w,a).distance_to(w.Motor.point3(w,b))>=96.0:
			m.erase("trainer_order")
			w.event("trainer_order_executed",a.uid,{"session":s.id,"kind":"retreat","tick":now})
	return false
static func decision(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,normal:String)->String:
	if normal=="evade": return normal
	var o:=pending(s,a)
	if o.get("kind")=="retreat" and int(s.rt.ticks)>=int(o.react): return "withdraw"
	if o.get("kind") in ["evade","guard","jump"] and int(s.rt.ticks)>=int(o.react):return "hold"
	if move_pending(s,a):
		return "attack" if not recipe(w,s,a).is_empty() else "hold"
	var t:String=m.get("trainer_tactic","auto")
	if t=="withdraw": return "withdraw"
	if t=="defend":
		if not w.Realtime.Cognition.live(s,m): return "hold"
		m.threat.cautious=true
		var choice:String=w.Realtime.Cognition.choose(w,s,a,b,m)
		return "hold" if choice=="attack" else choice
	if t=="attack": return "attack"
	return normal
static func valid(w,s:Dictionary,a:Dictionary,m:Dictionary)->bool:
	if m.has("trainer_tactic") and (a.get("custody")!="trainer" or m.trainer_tactic not in TACTICS): return false
	if m.has("trainer_hold_until") and (a.get("custody")!="trainer" or not w.Combat.integral(m.trainer_hold_until) or m.trainer_hold_until<0 or m.trainer_hold_until>s.rt.ticks+12): return false
	if not m.has("trainer_order"): return true
	var o:Variant=m.trainer_order
	if a.get("custody")!="trainer" or not o is Dictionary or o.size() not in [6,8] or o.get("kind") not in ACTIONS or not o.get("move") is String: return false
	for k in ["issued","react","expires"]:
		if not w.Combat.integral(o.get(k)): return false
	if o.issued<0 or o.issued>s.rt.ticks or o.react<o.issued or o.react>o.issued+180 or o.expires<o.react or o.expires>o.react+360: return false
	if not o.get("source") is Array or o.source.size()!=2 or not o.source.all(func(n):return w.Combat.integral(n)): return false
	if s.has("cave"):
		var p:Vector2i=w.pos(o.source)
		# Cave dimensions are validated against the saved cave graph by the world owner.
		if p.x<1 or p.y<1 or p.x>=26 or p.y>=20: return false
	elif not w.inside(w.pos(o.source)): return false
	if o.kind!="move": return o.size()==6 and o.move==""
	if o.size()==8 and (not o.has("target") or o.target not in s.ids or not w.Realtime.Group.opposing(s,a.uid,o.target) or not w.Realtime.Program.Operations.guard_valid(o.get("condition"))): return false
	return w.Realtime.Program.knows(w,a,recipe_for(w,a,o.move),false)
