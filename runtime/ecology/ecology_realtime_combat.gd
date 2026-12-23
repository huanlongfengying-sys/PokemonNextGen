extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## First real-time move adapter. No turn ownership, secondary HP or PP.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Cognition=preload("res://runtime/ecology/ecology_combat_cognition.gd")
const Tactics=preload("res://runtime/ecology/ecology_combat_tactics.gd")
const Command=preload("res://runtime/ecology/ecology_trainer_command.gd")
const Program=preload("res://runtime/ecology/ecology_skill_program.gd")
const Compound=preload("res://runtime/ecology/ecology_skill_compound.gd")
const Fields=preload("res://runtime/ecology/ecology_skill_fields.gd")
const EntityRuntime=preload("res://runtime/ecology/ecology_skill_entity_runtime.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const BodySkill=preload("res://runtime/ecology/ecology_skill_body.gd")
const Boost=preload("res://runtime/ecology/ecology_skill_boost.gd")
const Grip=preload("res://runtime/ecology/ecology_skill_grip.gd")
const Recovery=preload("res://runtime/ecology/ecology_skill_recovery.gd")
const Counter=preload("res://runtime/ecology/ecology_skill_counter.gd")
const Combo=preload("res://runtime/ecology/ecology_skill_combo.gd")
const Sound=preload("res://runtime/ecology/ecology_skill_sound.gd")
const Area=preload("res://runtime/ecology/ecology_skill_area.gd")
const Morph=preload("res://runtime/ecology/ecology_skill_morph.gd")
const SpaceSkill=preload("res://runtime/ecology/ecology_skill_space.gd")
const AirSkill=preload("res://runtime/ecology/ecology_skill_air.gd")
const SpatialBout=preload("res://runtime/ecology/ecology_combat_spatial.gd")
const SPATIAL_BOUT_READY=true
const Secondary=preload("res://runtime/ecology/ecology_skill_secondary.gd")
const Group=preload("res://runtime/ecology/ecology_skill_group.gd")
const CopySkill=preload("res://runtime/ecology/ecology_skill_copy.gd")
const StatusSkill=preload("res://runtime/ecology/ecology_skill_status.gd")
const TransformSkill=preload("res://runtime/ecology/ecology_skill_transform.gd")
const Items=preload("res://runtime/ecology/ecology_skill_items.gd")
const SKILLS=preload("res://runtime/ecology/ecology_skill_registry.gd").MOTION
const MAX_LAUNCHES:=6
const MAX_TICKS:=60*24
# Record validation bounds, not fight duration or attack quotas.
const MAX_RECORD_TICKS:=2147483647
const MAX_RECORD_ATTACKS:=2147483647
const LOST_CONTACT_TICKS:=180
const NO_PROGRESS_TICKS:=480
static func open_fight(s:Dictionary)->bool:
	return not s.has("defender") and not s.has("competition") and not Group.ecological_contest(s) and (s.has("trainer_bout") or s.has("field_trainer") or s.get("hostile",false) or s.has("rampage") or s.has("predator") or s.has("bird_conflict"))
static func launch_allowed(s:Dictionary)->bool:
	return open_fight(s) or int(s.rt.launched)<MAX_LAUNCHES
static func group_continues(s:Dictionary)->bool:
	return s.get("group",false) and s.get("hostile",false)
static func note_knockout(s:Dictionary)->void:
	if not group_continues(s): s.rt.ending="knockout"
static func ordinary_limit(s:Dictionary)->bool:
	return not open_fight(s) and (s.rt.ticks>=MAX_TICKS or (s.rt.launched>=MAX_LAUNCHES and s.turn>=MAX_LAUNCHES))
static func connected_pair(w,a:Dictionary,b:Dictionary)->bool:
	if not a.alive or not b.alive or a.hp<=0 or b.hp<=0: return false
	if a.has("underground") or b.has("underground"): return w.Caves.combat_visible(w,a,b)
	var f:=Motor.point3(w,a); var t:=Motor.point3(w,b)
	if f.distance_to(t)>Cognition.PERCEPTION_RANGE: return false
	if f.z<0 or t.z<0: return AirSkill.Water.open_segment(w,f,t)
	return w.Habitat.sight_clear(w,f+Vector3(0,0,8),t+Vector3(0,0,8))
static func field_end(w,s:Dictionary)->void:
	if not open_fight(s) or s.rt.ending!="" or Group.paused(w,s): return
	var r:Dictionary=s.rt; var now:int=r.ticks
	# Engagement checks are low-frequency decisions, not collision physics.
	if r.has("engagement") and now%6!=0 and int(r.engagement.launched)==int(r.launched): return
	var state:Dictionary=r.get("engagement",{"contact":now,"progress":now,"distance":-1.0,"launched":r.launched})
	var distance:=INF; var contact:=false
	for i in range(s.ids.size()):
		var a:Dictionary=w.animals[s.ids[i]]
		if r.get("retired",{}).has(a.uid) or not active_actor(w,s,a): continue
		for j in range(i+1,s.ids.size()):
			var b:Dictionary=w.animals[s.ids[j]]
			if r.get("retired",{}).has(b.uid) or not active_actor(w,s,b) or not Group.opposing(s,a.uid,b.uid): continue
			if not connected_pair(w,a,b): continue
			contact=true; distance=minf(distance,Motor.point3(w,a).distance_to(Motor.point3(w,b)))
	if contact:
		state.contact=now
		if float(state.distance)<0 or distance+2.0<float(state.distance): state.progress=now; state.distance=distance
	if int(state.launched)!=int(r.launched):
		state.launched=r.launched; state.progress=now; state.distance=distance if contact else -1.0
	r.engagement=state
	# Paid projectiles, attacks and forced recoil must settle before departure.
	if not r.get("fields",{}).is_empty() or r.motors.values().any(func(m):return not m.attack.is_empty() or m.stun>0): return
	var why:=""
	# Only a real, quiet separation can end a retreat. Run Away bypasses
	# wild escape-only restraints, not geometry, pending strikes or roots.
	if not s.get("group",false):
		for uid in s.ids:
			var a:Dictionary=w.animals[uid];var m:Dictionary=r.motors[uid]
			if m.get("trainer_tactic","auto")!="withdraw" and m.get("trainer_order",{}).get("kind")!="retreat":continue
			if Secondary.escape_locked(w,s,uid):return
			# The existing predator solver considers 160 px a real escape.
			# Use the same physical boundary, rather than teleporting or
			# requiring the longer generic lost-contact timer.
			if TransformSkill.ability(a,w)=="RUNAWAY" and s.ids.all(func(other):return other==uid or w.animals[other].get("custody","")=="wild" and (not connected_pair(w,a,w.animals[other]) or Motor.point3(w,a).distance_to(Motor.point3(w,w.animals[other]))>160.0)):
				why="runaway";break
	if why=="":
		if now-int(state.contact)>=LOST_CONTACT_TICKS: why="contact_lost"
		elif now-int(state.progress)>=NO_PROGRESS_TICKS: why="no_progress"
	if why!="":
		r.ending="interrupted"; w.event("field_combat_end",s.ids[0],{"session":s.id,"reason":why,"tick":now,"actions":s.turn})
static func pp_entry(a:Dictionary,id:String)->Dictionary:
	for move in a.moves:
		if move.id==id: return move
	return {}
static func supported(a:Dictionary)->bool:
	if not Profiles.biological_mobile(a): return false
	return Program.Capability.ready(a) or a.moves.any(func(slot):return Program.FORMS.has(slot.id) and (not Program.melee(slot.id) or BodySkill.permits(a,slot.id)) and (not Program.recovery(slot.id) or Recovery.permits(a,slot.id)))
static func native_ready(a:Dictionary)->bool:
	if not Profiles.biological_mobile(a):return false
	# A payable capability or learned native technique already proves
	# supported(). Do not enumerate the same capabilities twice.
	if Program.Capability.available_bases(a).any(func(move):return Stamina.available(a,move)):return true
	return a.moves.any(func(slot):return Program.FORMS.has(slot.id) and Stamina.available(a,slot.id) and (not Program.melee(slot.id) or BodySkill.permits(a,slot.id)) and (not Program.recovery(slot.id) or Recovery.permits(a,slot.id)))
static func active_actor(w,s:Dictionary,a:Dictionary)->bool:
	if s.has("rampage"): return w.Rampage.fighting(a) if a.uid==s.rampage else w.Rampage.targetable(a)
	if s.get("water_combat",false) or (s.get("spatial_bout",false) and AirSkill.Water.submerged(a)): return AirSkill.Water.ready(a) and w.Combat.can_continue(a,true,true)
	if s.has("cave"): return a.get("underground",{}).get("cave","")==s.cave and w.Caves.combat_ready(a,false)
	if s.has("bird_conflict"): return Profiles.mobile(a) and a.energy>=15 and a.hunger<75 and a.thirst<75
	if s.has("defender") and s.defender!=a.uid and w.animals[s.defender].get("defense",{}).get("kind") in ["enemy","predator"]:
		return Profiles.mobile(a)
	if s.has("pack_prey"):
		if a.uid==s.pack_prey:return Profiles.mobile(a)
		return Profiles.mobile(a) and a.energy>=15 and a.thirst<90 and (a.hunger<90 or w.Birds.urgent_hunt(w,a))
	if open_fight(s) and not s.has("predator"):
		var paid:bool=not s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{}).is_empty()
		return Profiles.mobile(a) and (a.energy>=5 or paid) and a.hunger<95 and a.thirst<95 and a.sleep_pressure<98
	if not s.has("predator"): return w.Combat.can_continue(a,true,true)
	# A fatigued or hungry prey is still a physical target. Its attack
	# still requires paid stamina; ending the hunt before the first hit
	# merely because prey has high hunger grants artificial immunity.
	if a.uid!=s.predator:return Profiles.mobile(a)
	return Profiles.mobile(a) and a.energy>=15 and a.thirst<90 and (a.hunger<90 or w.Birds.urgent_hunt(w,a))
static func motor_state()->Dictionary:
	return {"phase":"ready","age":0,"velocity":[0.0,0.0],"heading":[0.0,0.0],"recoil":[0.0,0.0],"stun":0,"attack":{}}
static func begin(w,s:Dictionary)->void:
	s.phase="realtime"; s.rt={"ticks":0,"launched":0,"motors":{},"ending":"","resource":"stamina-v1"}
	for uid in s.ids:
		Stamina.ensure(w.animals[uid])
		s.rt.motors[uid]=motor_state(); w.animals[uid].activity="game_ready"
		if s.get("airborne_combat",false):
			var actor:Dictionary=w.animals[uid]
			var at:=Motor.point3(w,actor)
			if at.z>0.0:
				actor.erase("rt_position"); actor.rt_air=Motor.pack3(at)
			s.rt.motors[uid].air_velocity=[0.0,0.0,0.0]
			s.rt.motors[uid].air_heading=[0.0,0.0,0.0]
	for uid in s.ids:
		if TransformSkill.ability(w.animals[uid],w)=="IMPOSTER":TransformSkill.imposter(w,s,w.animals[uid])
	for uid in s.ids:
		Program.AbilityEffects.enter(w,s,w.animals[uid])
static func face(a:Dictionary,d:Vector2)->void:
	if d.length_squared()<0.0001: return
	a.direction=(6 if d.x>0 else 4) if absf(d.x)>absf(d.y) else (2 if d.y>0 else 8)
static func native_action_allowed(w,s:Dictionary,a:Dictionary,move:String)->bool:
	if not Items.move_allowed(w,s,a,move):return false
	var rule:String=Program.Registry.ACTION_RULES.get(move,"")
	if move in ["SPLASH","HIGHJUMPKICK","AXEKICK","FLY","BOUNCE","MAGNETRISE"] and Program.EnvironmentSkill.gravity(s):return false
	if move in SpaceSkill.MEDIUM_MOVES:return not SpaceSkill.medium_offer(w,s,a,move).is_empty()
	if move=="SUBSTITUTE":return float(a.hp)+a.hp_residual>maxi(1,floori(float(Vitals.maximum(a))/4.0))
	if move in ["BATONPASS","HEALINGWISH"]:return not w.Trainer.switch_offer(w,s,a,move).is_empty()
	if move=="MAGNETRISE":return Motor.Jump.magnetic_possible(w,s,a)
	if move in ["CONVERSION","CONVERSION2","CAMOUFLAGE"]:
		var other:=Group.opponent(s,a.uid)
		return w.animals.has(other) and not TransformSkill.conversion_source(w,s,a,w.animals[other],move).is_empty()
	if move in ["SPITUP","SWALLOW"] and Program.EnvironmentSkill.stock(w,s,a).is_empty():return false
	if Program.Registry.FIELD_RULES.get(move,{}).get("kind") in ["helping_hand","lure","accelerate_ally","swap_positions"]:
		if not s.get("group",false) or Program.EnvironmentSkill.ally(w,s,a)=="":return false
	if (Secondary.rule(move).get("effect")=="heal_target" or Program.Registry.FIELD_RULES.get(move,{}).get("kind")=="noop") and not Command.move_pending(s,a):return false
	if Secondary.rule(move).get("effect")=="trait":
		var uid:=Group.opponent(s,a.uid)
		return w.animals.has(uid) and TransformSkill.trait_permits(s,a,w.animals[uid])
	if Items.SELF_COSTS.get(move)=="release" and s.ids.any(func(uid):return w.animals.has(uid) and TransformSkill.ability(w.animals[uid],w)=="DAMP"):return false
	if rule=="asleep":return a.status=="SLEEP"
	if rule=="target_item":
		var uid:=Group.opponent(s,a.uid)
		return w.animals.has(uid) and w.animals[uid].held_item!=""
	if move=="STEELROLLER" and Program.EnvironmentSkill.active(s,"terrain").is_empty():return false
	if move=="AURORAVEIL":return Program.EnvironmentSkill.weather(s,w) in ["hail","snow"]
	if rule=="natural_gift":return not Items.gift_info(Items.active_item(w,a)).is_empty()
	if rule=="burnup":return "FIRE" in TransformSkill.types(w,a)
	if rule=="fling":return Items.fling_power(w,Items.active_item(w,a))>0
	if rule in ["","solar","charge","charge_defense","charge_special","ohko","ohko_ice"]:return true
	var m:Dictionary=s.rt.motors.get(a.uid,{})
	if rule in ["foe_attack","foe_priority"]:
		var uid:String=Group.opponent(s,a.uid)
		var other:Dictionary=s.rt.motors.get(uid,{})
		if other.get("phase")!="windup":return false
		var planned:String=str(other.get("intent_program","")).get_slice("/",0)
		if planned=="":planned="TACKLE"
		if rule=="foe_priority":return Program.EnvironmentSkill.priority(w,s,w.animals[uid],planned)>0
		return int(w.individual.catalog.get_record("moves",planned).get("category",2)) in [0,1] or planned==Program.Capability.ID or not Program.Capability.part_for(planned).is_empty()
	var used:Dictionary={}
	var ate:=false
	for e in w.events:
		if e.uid!=a.uid or e.data.get("session")!=s.id:continue
		if e.kind=="rt_move_released":used[e.data.move]=true
		elif e.kind=="skill_item_consumed":ate=ate or Items.berry(str(e.data.get("item","")))
		elif e.kind=="skill_item_damage":ate=ate or Items.berry(str(e.data.get("rule",{}).get("item","")))
		elif rule=="unhurt_windup" and m.get("phase")=="windup" and e.kind=="hit" and int(e.data.get("rt",{}).get("tick",-1))>=int(m.get("intent_tick",0)):return false
	match rule:
		"first":return used.is_empty()
		"berry":return ate
		"all_used":return a.moves.size()>1 and a.moves.all(func(slot):return slot.id==move or used.has(slot.id))
		"unhurt_windup":return true
	return false
static func windup_ticks(w,s:Dictionary,a:Dictionary,p:Dictionary)->int:
	var move:String=p.get("base","TACKLE")
	var n:int=SKILLS.get(move,SKILLS.TACKLE).windup
	if Program.Registry.ACTION_RULES.get(move)=="solar" and Program.EnvironmentSkill.weather(s,w)=="sun":n=SKILLS.TACKLE.windup
	if move=="GRASSYGLIDE" and Program.EnvironmentSkill.priority(w,s,a,move)>0:n=mini(n,8)
	if not Program.EnvironmentSkill.active(s,"target:quash:"+a.uid).is_empty():n*=2
	if not Program.EnvironmentSkill.active(s,"tempo").is_empty():
		var speed:=effective_stat(w,a,"SPEED")
		n=maxi(4,roundi(float(n)*clampf(speed/80.0,0.4,2.0)))
	return 1 if Program.EnvironmentSkill.accelerated(s,a,p) else Program.Energy.windup(w,a,p,n)
static func arm(w,s:Dictionary,a:Dictionary,b:Dictionary)->bool:
	if s.has("defender") and (s.defender!=a.uid or int(s.rt.launched)>=1): return false
	if s.phase!="realtime" or not s.rt.ending.is_empty() or Group.paused(w,s) or not launch_allowed(s) or not supported(a): return false
	var m:Dictionary=s.rt.motors[a.uid]
	if m.phase!="ready" or m.stun>0 or not active_actor(w,s,a) or not b.alive or b.hp<=0: return false
	var program:=Program.selected(w,s,a)
	if program.is_empty() and (Command.move_pending(s,a) or Program.chain_active(s,a) or pp_entry(a,"TACKLE").is_empty()): return false
	var move:String=program.get("base","TACKLE")
	if not Program.stage_ready(w,a,program) or not Secondary.allows(w,s,a,move) or not Items.move_allowed(w,s,a,move):return false
	if s.get("group",false) and not Group.opposing(s,a.uid,b.uid) and not Group.redirect_cast(w,s,a,m,program):return false
	if not program.has("observe") and not Cognition.visible(w,a,b) and (not Program.sound(move) or not Sound.can_hear(w,a,b)): return false
	if not Stamina.available(a,move,Program.Energy.discount(w,a,program),program) or not w.admit_carrier(a,program): return false
	var delta:=Cognition.perceived_flat(w,a,b)-Motor.point(a)
	var span:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
	var reach:=maxf(span.x,span.y)
	if Program.melee(move) and not BodySkill.can_reach(a,b,move,program,w): return false
	if group_continues(s) and program.get("carrier","body_contact")=="body_contact" and not Group.clear_contact(w,a,b): return false
	if Program.sound(move) and not Sound.can_hear(w,a,b): return false
	if Program.area(move) and Area.edge_distance(b,Motor.point(a),Motor.point(b))>Area.radius(program): return false
	if not program.has("observe") and (delta.length()>(Area.radius(program)+reach if Program.area(move) else Sound.RANGE if Program.sound(move) else 144.0 if Program.spatial_shift(move) or Program.barrier(move) or Program.boost(move) or Program.recovery(move) or Program.morph(move) or Program.copy_move(move) or Program.transform(move) else float(Carrier.spec(program.carrier).speed) if Program.ranged(move) else BodySkill.reach(a,b,move,program)+maxf(0.0,Program.Formation.radius(program)-4.0)+(60-Program.Formation.release_tick(program))*3.0*(1.0 if Program.Formation.release_tick(program)>0 else 0.0) if Program.melee(move) else reach+float(SKILLS.get(move,SKILLS.TACKLE).launch_gap)) or delta.length_squared()<0.001): return false
	if program.has("observe") and program.observe!="marked" and Motor.point3(w,a).distance_to(Motor.point3(w,b))>128.0:return false
	m.phase="windup"; m.age=0; m.heading=Motor.pack(delta.normalized()); face(a,delta); a.activity="game_ready"
	m.intent_tick=int(s.rt.ticks)
	m.intent_program=Program.recipe_key(program) if not program.is_empty() else ""
	if a.get("custody","")=="trainer":Program.Partner.tactical_followup(w,s,a,b,m,move,windup_ticks(w,s,a,program))
	return true
static func launch(w,s:Dictionary,a:Dictionary,m:Dictionary)->bool:
	if m.phase!="windup" or not m.attack.is_empty(): return false
	if not supported(a) or not launch_allowed(s): m.phase="ready"; m.age=0; return false
	var program:=Program.selected(w,s,a)
	if program.is_empty() and (Command.move_pending(s,a) or Program.chain_active(s,a) or pp_entry(a,"TACKLE").is_empty()): m.phase="recovery"; m.age=0; return false
	var move:String=program.get("base","TACKLE")
	if not Program.stage_ready(w,a,program) or not Secondary.allows(w,s,a,move) or not native_action_allowed(w,s,a,move) or (Stamina.advanced_stage(program) and m.has("copied")):m.phase="recovery";m.age=0;return false
	if m.has("redirect") and not Group.redirect_cast(w,s,a,m,program):
		m.phase="ready";m.age=0;m.erase("intent_program");return false
	if m.has("intent_program") and m.intent_program!=(Program.recipe_key(program) if not program.is_empty() else ""):
		m.erase("intent_program"); m.phase="recovery"; m.age=0; return false
	m.erase("intent_program")
	if StatusSkill.stalled(w,s,a) and not CopySkill.sleep_permitted(a,m,move): m.phase="recovery"; m.age=0; return false
	if Secondary.confusion_stalled(w,s,a,m): m.phase="recovery"; m.age=0; return false
	var claim:Dictionary=Counter.offer(w,s,a,move) if Counter.RULES.has(move) else {}
	if Counter.RULES.has(move) and claim.is_empty(): m.phase="recovery"; m.age=0; return false
	var offer:Dictionary=CopySkill.offer(w,s,a,move,true) if Program.copy_move(move) else {}
	if Program.copy_move(move) and offer.is_empty(): m.phase="recovery"; m.age=0; return false
	var shape_offer:Dictionary=TransformSkill.offer(w,s,a) if Program.transform(move) else {}
	if Program.transform(move) and shape_offer.is_empty(): m.phase="recovery"; m.age=0; return false
	var chain_choice:=Program.chain_choice(w,s,a)
	var control:=Program.Energy.discount(w,a,program) if not m.has("copied") and not a.has("battle_transform") else 0
	# Better control permits a final sighted aim correction before release.
	# The existing swept collision still decides whether anything hits.
	if (control>=40 or a.has("battle_transform")) and Program.ranged(move):
		var target:Dictionary=w.animals.get(Group.opponent(s,a.uid),{})
		if not target.is_empty() and Cognition.visible(w,a,target):
			var aim:=Cognition.perceived_point(w,a,target)-Motor.point3(w,a)
			if a.has("battle_transform") and s.get("airborne_combat",false) and not program.has("vm"):
				# Use observable velocity to lead a finite carrier, not a
				# homing hit. A subsequent dodge still defeats this aim.
				var foe:Dictionary=s.rt.motors.get(target.uid,{})
				var velocity:=Motor.unpack3(foe.get("air_velocity",[0.0,0.0,0.0]))
				var speed:float=Carrier.spec(program.carrier).speed
				var v2:=velocity.length_squared()-speed*speed
				var dot:=aim.dot(velocity)
				var disc:=dot*dot-v2*aim.length_squared()
				if v2< -0.001 and disc>=0.0:
					var t:=(-dot-sqrt(disc))/v2
					if t>0.0 and t<=float(Carrier.MAX_AGE)*Motor.DT:aim+=velocity*t
			if aim.length_squared()>0.001:
				var flat:=Vector2(aim.x,aim.y)
				if flat.length_squared()>0.001:m.heading=Motor.pack(flat.normalized());face(a,flat)
				if s.get("airborne_combat",false):m.air_heading=Motor.pack3(aim.normalized())
	if not w.admit_carrier(a,program):m.phase="ready";m.age=0;return false
	var medium_route:Array=SpaceSkill.medium_offer(w,s,a,move) if move in SpaceSkill.MEDIUM_MOVES else []
	if move in SpaceSkill.MEDIUM_MOVES and medium_route.is_empty():m.phase="ready";m.age=0;return false
	var pressure:Array=Program.AbilityEffects.pressure_targets(w,s,a,program)
	var pressure_cost:int=Stamina.price(move,control,program)*pressure.size()
	if pressure_cost>0 and Stamina.units(a)<Stamina.price(move,control,program)+pressure_cost:
		m.phase="ready";m.age=0;return false
	var payment:=Stamina.spend(a,move,control,program)
	if payment.is_empty(): m.phase="ready"; m.age=0; return false
	if pressure_cost>0:
		var before_pressure:int=Stamina.units(a)
		NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-float(pressure_cost)/Stamina.UNIT))
		w.event("ability_pressure",a.uid,{"session":s.id,"attack":int(s.rt.launched)+1,"targets":pressure,"before":before_pressure,"after":Stamina.units(a),"cost":pressure_cost,"cast_cost":int(payment.stamina_cost)})
	if Program.ranged(move) or Program.melee(move) or program.get("carrier","body_contact")=="body_contact":
		var aim_target:Dictionary=w.animals.get(Group.opponent(s,a.uid),{})
		if not aim_target.is_empty():
			var spread:=Secondary.aim_spread(w,s,a,aim_target,move)
			if spread>0.0:
				var yaw:float=w.rng.randf_range(-spread,spread)
				var h:=Motor.unpack(m.heading).rotated(yaw)
				m.heading=Motor.pack(h);face(a,h)
				if m.has("air_heading"):m.air_heading=Motor.pack3(Motor.unpack3(m.air_heading).rotated(Vector3.BACK,yaw))
	s.rt.launched=int(s.rt.launched)+1
	m.attack={"id":s.rt.launched,"start":int(s.rt.ticks)}; m.attack.merge(payment)
	if m.has("redirect"):m.attack.redirect=m.redirect.duplicate(true)
	m.attack.origin=Motor.pack3(Motor.point3(w,a))
	if not program.is_empty(): m.attack.program=program
	if move=="NATURALGIFT":
		m.attack.natural_gift=Items.gift_info(a.held_item);Items.write_held(w,a,"")
	if Program.Registry.ACTION_RULES.get(move)=="fling":
		m.attack.fling={"item":a.held_item,"power":Items.fling_power(w,a.held_item)}
		Items.write_held(w,a,"")
	var grants:=Program.EnvironmentSkill.take_cast(s,a,program,Program.attack_power(w,program)>0.0 if not program.is_empty() else true,Group.opponent(s,a.uid))
	if not grants.is_empty():
		m.attack.field_grants=grants
		var spent:=Program.EnvironmentSkill.spend_stock(s,a,grants)
		if not spent.is_empty():m.attack.stock_spent=spent
	if Program.chain_active(s,a):
		if not chain_choice.is_empty(): m.attack.chain=Program.chain_stamp(a,chain_choice.path)
	if not program.is_empty() and not a.has("battle_transform") and not m.has("copied") and Program.native_valid(w,program) and not Program.research_intent(a,Program.recipe_key(program)): m.attack.native_origin=true
	if not offer.is_empty(): m.attack.copy_offer=offer
	if not shape_offer.is_empty(): m.attack.transform_offer=shape_offer
	if a.has("battle_transform") and not program.is_empty(): m.attack.transform_origin=a.battle_transform.duplicate(true)
	if m.has("copied") and not program.is_empty() and Program.same_recipe(program,m.copied.recipe): m.attack.copy_origin=m.copied.duplicate(true)
	if not claim.is_empty(): m.attack.counter=claim
	if Combo.count(move)>0:
		m.attack.combo_hits=[]
		if Combo.variable(move):m.attack.combo_count=Combo.choose(w,a,move)
	if program.get("multi",false): m.attack.branch_rows=[]
	if s.get("group",false) and Program.area(move):
		m.attack.area_hits=[]; m.attack.area_seen=[]
		if Group.effects_enabled(move):m.attack.area_effects={}
	m.phase="dash"; m.age=0; a.activity="guard" if Program.barrier(move) else "silk_cast" if move in ["ELECTROWEB","STRINGSHOT"] else "gust" if Program.ranged(move) else "lunge"
	if Program.melee(move): a.activity="bite" if BodySkill.PARTS[move] in ["mouth","beak"] else "slash"
	if Program.boost(move) or Program.recovery(move) or Program.morph(move) or Program.copy_move(move) or Program.transform(move): a.activity="guard"
	if Program.sound(move): a.activity="call"
	if Program.area(move): a.activity="guard"
	if Program.spatial_shift(move): a.activity="guard"
	var receipt:Dictionary={"session":s.id,"move":move,"attack":m.attack.id,"tick":s.rt.ticks}; receipt.merge(payment)
	var choice:=Items.lock_release(w,s,a,move,int(m.attack.id))
	if not choice.is_empty():receipt.item_choice=choice
	if not medium_route.is_empty():
		SpaceSkill.medium_begin(w,s,a,m,medium_route);receipt.medium=m.attack.medium.duplicate(true)
	if m.attack.has("redirect"):receipt.redirect=m.attack.redirect.duplicate(true)
	if m.attack.has("field_grants"):receipt.field_grants=m.attack.field_grants.duplicate(true)
	if m.attack.has("stock_spent"):receipt.stock_spent=m.attack.stock_spent.duplicate(true)
	if m.attack.has("natural_gift"):receipt.natural_gift=m.attack.natural_gift.duplicate(true)
	if m.attack.has("fling"):receipt.fling=m.attack.fling.duplicate(true)
	if Program.Registry.ACTION_RULES.get(move) in ["charge_defense","charge_special"]:
		var stat:="defense" if move=="SKULLBASH" else "special_attack"
		receipt.release_stages={stat:Secondary.adjust(s,m,stat,1)}
		m.attack.release_stages=receipt.release_stages.duplicate(true)
	if Program.Registry.ACTION_RULES.get(move)=="asleep":receipt.sleep_cast=true;m.attack.sleep_cast=true
	if move=="UPROAR":receipt.uproar=Program.EnvironmentSkill.start_uproar(w,s,a,m.attack)
	if m.attack.has("program"): receipt.program=m.attack.program.duplicate(true)
	if Program.spatial_shift(move):
		receipt.space_origin=m.attack.origin.slice(0,2); receipt.space_heading=m.heading.duplicate()
	if program.get("coalesce",false):
		receipt.coherent_origin=m.attack.origin.duplicate(); receipt.coherent_heading=m.air_heading.duplicate() if s.get("airborne_combat",false) else m.heading.duplicate()
		receipt.coherent_region=EntityRuntime.Dynamic.region(s); receipt.coherent_frame=w.WorldFields.frame(w)
		if program.get("couple",false):
			m.attack.reaction_version=1; receipt.reaction_version=1
	if program.has("topology"):
		receipt.topology_origin=m.attack.origin.duplicate(); receipt.topology_heading=m.air_heading.duplicate() if s.get("airborne_combat",false) else m.heading.duplicate()
	if Program.Delivery.merge_age(program)>0:
		receipt.merge_origin=m.attack.origin.duplicate(); receipt.merge_heading=m.air_heading.duplicate() if s.get("airborne_combat",false) else m.heading.duplicate()
	if Program.Delivery.detachable(program):
		receipt.field_origin=m.attack.origin.duplicate(); receipt.field_heading=m.heading.duplicate()
		if s.get("airborne_combat",false): receipt.field_air_heading=m.air_heading.duplicate()
	if Program.Formation.world(program):receipt.formation_body=BodySkill.body_descriptor(a)
	if Program.Delivery.world_field(program) or Program.Delivery.world_lanes(program):
		receipt.world_targets=s.ids.filter(func(uid):return Group.opposing(s,a.uid,uid)); receipt.world_targets.sort()
		receipt.world_hostile=s.get("hostile",false); receipt.world_frame=w.WorldFields.frame(w)
	if m.attack.has("chain"): receipt.chain=m.attack.chain.duplicate(true)
	if m.attack.has("counter") and not receipt.has("rt"): receipt.counter=m.attack.counter.duplicate(true)
	if m.attack.has("combo_hits") and not receipt.has("rt"): receipt.combo_count=Combo.actual(move,m.attack)
	if m.attack.has("area_hits"): receipt.group_ids=s.ids.duplicate()
	if m.attack.has("branch_rows") and s.get("group",false):
		receipt.branch_group=s.ids.duplicate()
		if s.get("hostile",false): receipt.branch_edges=s.conflict_edges.duplicate(true)
	if m.attack.has("copy_origin"): receipt.copy_origin=m.attack.copy_origin.duplicate(true)
	if m.attack.has("transform_origin"): receipt.transform_origin=m.attack.transform_origin.duplicate(true)
	if m.attack.get("native_origin",false): receipt.native_origin=true
	w.event("rt_move_released",a.uid,receipt)
	Program.EnvironmentSkill.clear_bond(w,s,a,move)
	Command.released(w,s,a,move)
	if program.has("observe"):
		var target:Dictionary=w.animals.get(Group.opponent(s,a.uid),{})
		if not target.is_empty():
			var signal_proof:Dictionary=w.Birds.Life.Perception.emission(w,a,target,program.observe)
			resolve(w,s,a,target,m,"missed" if signal_proof.is_empty() else "observe",signal_proof)
	return true
static func braced(w,a:Dictionary,m:Dictionary,amount:int)->bool:
	var p:Dictionary=m.get("attack",{}).get("program",{})
	var strength:float=float(p.get("brace",0))
	return strength>0 and a.hp>0 and m.phase=="dash" and m.stun==0 and amount>0 and float(amount)<=float(w.Vitals.maximum(a))*strength/100.0*0.35 and Stamina.valid_cost(m.attack,p.base)
static func impact_stagger(w,s:Dictionary,a:Dictionary,b:Dictionary,victim:Dictionary,amount:int,recoil:Vector2)->void:
	if braced(w,b,victim,amount):
		w.event("skill_stage_braced",b.uid,{"session":s.id,"attack":victim.attack.id,"source":a.uid,"tick":s.rt.ticks,"damage":amount,"brace":victim.attack.program.brace,"incoming_recoil":Motor.pack(recoil)})
		return
	victim.recoil=Motor.pack(recoil);victim.stun=18
static func effective_stat(w,a:Dictionary,stat:String,ignore_stages:bool=false)->float:
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var native_stat:String=Program.EnvironmentSkill.stat_name(s,stat)
	var base:float=w.individual.stats(a)[native_stat]
	if stat!="HP": base=Secondary.base_stat(w,a,native_stat,TransformSkill.stat(a,native_stat,base))
	if stat!="HP": base=Items.passive(w,a,native_stat,base)
	if stat!="HP": base*=Program.AbilityEffects.stat(w,a,native_stat)
	if s.get("phase")!="realtime": return base
	base*=Program.EnvironmentSkill.stat_factor(w,a,s,stat)
	if ignore_stages:return base
	return Boost.modified(base,Boost.stage(s,s.rt.motors[a.uid],stat)+Sound.stage(s,s.rt.motors[a.uid],stat)+Secondary.stage(s,s.rt.motors[a.uid],stat))
static func damage_base(level:float,power:float,attack:float,defense:float)->float:
	return floorf(floorf((floorf(2*level/5)+2)*power*attack/maxf(1.0,defense))/50)+2
## Native conditional power is evaluated against the current bodies,
## never the turn-based catalog's sentinel base power of 1.
## Turn-dependent donor rules are evaluated on actual resolved actions in a
## 180-physics-tick reaction window. No simulated turn or synthetic damage.
static func history_power(w,a:Dictionary,b:Dictionary,move:Dictionary,rule:String)->float:
	var base:float=move.base_damage
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	if s.get("phase")!="realtime":return base
	var now:int=s.rt.ticks;var prior:Dictionary={};var own:Array=[];var side:Array=[];var target_acted:=false
	for e in w.recent_events("battle_action"):
		var d:Dictionary=e.data
		if d.get("session")!=s.id or not d.has("rt") or d.rt.get("branch_partial",false):continue
		if e.uid==a.uid:own.append(d);prior=d
		if e.uid==b.uid and now-int(d.rt.tick)<=180:target_acted=true
		if e.uid==a.uid or e.uid in s.ids and not Group.opposing(s,a.uid,e.uid):side.append(d)
	var floor_tick:int=maxi(now-180,int(prior.get("rt",{}).get("tick",0)))
	if rule=="recent_target_action":
		return base*2.0 if target_acted and w.recent_events("battle_action").any(func(e):return e.uid==b.uid and e.data.get("session")==s.id and int(e.data.get("rt",{}).get("tick",-1))>=floor_tick) else base
	if rule=="previous_failure":return base*2.0 if prior.get("effect") in ["miss","immune"] else base
	if rule=="recent_ally_move":
		return base*2.0 if w.recent_events("battle_action").any(func(e):return e.uid!=a.uid and e.uid in s.ids and not Group.opposing(s,a.uid,e.uid) and e.data.get("session")==s.id and e.data.move==move.id and e.data.get("effect")=="damage" and int(e.data.get("rt",{}).get("tick",-1))>=floor_tick) else base
	if rule=="recent_ally_ko":
		return base*2.0 if w.recent_events("hit").any(func(e):return e.uid!=a.uid and e.uid in s.ids and not Group.opposing(s,a.uid,e.uid) and e.data.get("session")==s.id and e.data.get("hp_after",1)==0 and int(e.data.get("rt",{}).get("tick",-1))>=floor_tick) else base
	if rule in ["recent_target_hit","recent_self_hit","received_hit_count"]:
		var recipient:String=b.uid if rule=="recent_target_hit" else a.uid
		var count:=0
		for e in w.recent_events("hit"):
			if e.uid!=recipient or e.data.get("session")!=s.id or e.data.get("amount",0)<=0 or not e.data.has("rt"):continue
			if rule=="received_hit_count":count+=1
			elif int(e.data.rt.tick)>=floor_tick:return base*2.0
		return minf(350.0,base+50.0*count) if rule=="received_hit_count" else base
	if rule in ["consecutive_self","consecutive_side"]:
		var actions:Array=own if rule=="consecutive_self" else side
		var streak:=0;var following:=now
		for i in range(actions.size()-1,-1,-1):
			var d:Dictionary=actions[i]
			if d.move!=move.id or d.get("effect")!="damage" or following-int(d.rt.tick)>180:break
			streak+=1;following=int(d.rt.tick)
		return minf(160.0,base*pow(2.0,streak)) if rule=="consecutive_self" else minf(200.0,base*(1+streak))
	return base
static func battle_mass(w,a:Dictionary)->float:
	var s:Dictionary=Program.EnvironmentSkill.current(w,a)
	return maxf(0.1,Profiles.Size.mass_kg(w,a)-100.0) if not Program.EnvironmentSkill.active(s,Program.EnvironmentSkill.key("self","autotomize",a.uid)).is_empty() else Profiles.Size.mass_kg(w,a)
static func native_power(w,a:Dictionary,b:Dictionary,move:Dictionary,rule:String)->float:
	var power:float=move.get("base_damage",0)
	if rule in ["recent_target_hit","recent_self_hit","recent_target_action","previous_failure","received_hit_count","consecutive_self","consecutive_side","recent_ally_move","recent_ally_ko"]:return history_power(w,a,b,move,rule)
	match rule:
		"natural_gift":
			var s:Dictionary=Program.EnvironmentSkill.current(w,a)
			return float(s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{}).get("natural_gift",Items.gift_info(a.held_item)).get("power",0))
		"expanding_force":
			var s:Dictionary=Program.EnvironmentSkill.current(w,a)
			return power*1.5 if Program.EnvironmentSkill.active(s,"terrain").get("kind")=="psychic" and Program.EnvironmentSkill.grounded(w,a) else power
		"trump_energy":
			var s:Dictionary=Program.EnvironmentSkill.current(w,a)
			var before:int=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{}).get("stamina_before",Stamina.units(a))
			var remaining:=floori(float(maxi(0,before-Stamina.cost("TRUMPCARD")))*5.0/Stamina.MAX)
			return [200.0,80.0,60.0,50.0,40.0][clampi(remaining,0,4)]
		"pursuit":
			var s:Dictionary=Program.EnvironmentSkill.current(w,b)
			var m:Dictionary=s.get("rt",{}).get("motors",{}).get(b.uid,{})
			var intent:String=str(m.get("intent_program","")).get_slice("/",0)
			return power*2.0 if m.get("phase")=="windup" and intent in ["UTURN","VOLTSWITCH","FLIPTURN","PARTINGSHOT","BATONPASS","HEALINGWISH"] else power
		"speed_ratio":
			var r:=effective_stat(w,a,"SPEED")/maxf(1,effective_stat(w,b,"SPEED"))
			return 150.0 if r>=4 else 120.0 if r>=3 else 80.0 if r>=2 else 60.0 if r>=1 else 40.0
		"inverse_speed":return clampf(floorf(25.0*effective_stat(w,b,"SPEED")/maxf(1,effective_stat(w,a,"SPEED")))+1.0,1.0,150.0)
		"target_mass":
			var kg:=battle_mass(w,b)
			return 20.0 if kg<10 else 40.0 if kg<25 else 60.0 if kg<50 else 80.0 if kg<100 else 100.0 if kg<200 else 120.0
		"mass_ratio":
			var r:=battle_mass(w,a)/maxf(0.001,battle_mass(w,b))
			return 120.0 if r>=5 else 100.0 if r>=4 else 80.0 if r>=3 else 60.0 if r>=2 else 40.0
		"low_hp":
			var hp:=Vitals.percent(a)
			return 200.0 if hp<=4.17 else 150.0 if hp<=10.42 else 100.0 if hp<=20.83 else 80.0 if hp<=35.42 else 40.0 if hp<=68.75 else 20.0
		"recent_lower":return power*2.0 if Secondary.recent_change(w,Program.EnvironmentSkill.current(w,a),a.uid,false) else power
		"misty_blast":return power*1.5 if Program.EnvironmentSkill.active(Program.EnvironmentSkill.current(w,a),"terrain").get("kind")=="misty" and Program.EnvironmentSkill.grounded(w,a) else power
		"weather_type":return power*2.0 if Program.EnvironmentSkill.weather(Program.EnvironmentSkill.current(w,a),w)!="" else power
		"terrain_type":return power*2.0 if Program.EnvironmentSkill.grounded(w,a) and not Program.EnvironmentSkill.active(Program.EnvironmentSkill.current(w,a),"terrain").is_empty() else power
		"paralysis_cure":return power*2.0 if b.status=="PARALYSIS" else power
		"sleep_cure":return power*2.0 if b.status=="SLEEP" else power
		"no_item":return power*2.0 if a.held_item=="" else power
		"facade":return power*2.0 if a.status in ["BURN","POISON","TOXIC","PARALYSIS"] else power
		"target_hp":return maxf(1.0,floorf(Vitals.percent(b)))
		"user_hp":return maxf(1.0,floorf(power*Vitals.percent(a)/100.0))
		"happiness":return maxf(1.0,floorf(float(a.happiness)*2.0/5.0))
		"unhappy":return maxf(1.0,floorf(float(255-a.happiness)*2.0/5.0))
		"electric_ground":return power*2.0 if Program.EnvironmentSkill.active(Program.EnvironmentSkill.current(w,a),"terrain").get("kind")=="electric" and Program.EnvironmentSkill.grounded(w,b) else power
		"target_stages":
			var s:Dictionary=Program.EnvironmentSkill.current(w,b)
			if s.is_empty():return 60.0
			var total:=0.0
			for value in Secondary.stage_vector(s,s.rt.motors[b.uid]).values():total+=maxf(0.0,float(value))
			return minf(200.0,60.0+20.0*total)
		"half_hp":return power*2.0 if Vitals.percent(b)<=50.0 else power
		"status":return power*2.0 if b.status!="NONE" else power
		"poison":return power*2.0 if b.status in ["POISON","TOXIC"] else power
		"underwater":return power*2.0 if Motor.point3(w,b).z<0 else power
		"airborne":return power*2.0 if Motor.point3(w,b).z>w.SpatialMotion.volume(b).z else power
		"knockoff":return power*1.5 if b.held_item!="" and Items.supported(b.held_item) and TransformSkill.ability(b,w)!="STICKYHOLD" else power
		"fling":
			var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
			return float(s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{}).get("fling",{}).get("power",Items.fling_power(w,a.held_item)))
		"stockpile":return float(Program.EnvironmentSkill.stock_power(w.duels.get(w.duel_of(a.uid),{}),a))
		"positive_stages":
			var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
			if s.get("phase")!="realtime":return 20.0
			var m:Dictionary=s.rt.motors[a.uid];var total:=0.0
			for stat in Secondary.STATS:
				total+=maxf(0.0,clampf(Boost.stage(s,m,stat)+Sound.stage(s,m,stat)+Secondary.stage(s,m,stat),-6.0,6.0))
			return 20.0+20.0*total
	return power
## OHKO is a native contact effect, not a gigantic fictitious base power.
static func ohko_chance(level:int,target_level:int,ice:bool,source_ice:bool,target_ice:bool,ability:String,immune:bool)->int:
	if target_level>level or immune or ability=="STURDY" or ice and target_ice:return 0
	return clampi((20 if ice and not source_ice else 30)+level-target_level,0,100)
static func ohko_effect(w,a:Dictionary,b:Dictionary,p:Dictionary)->Dictionary:
	var ice:bool=Program.Registry.POWER_RULES.get(p.base)=="ohko_ice"
	var source_ice:bool="ICE" in TransformSkill.types(w,a);var target_ice:bool="ICE" in TransformSkill.types(w,b)
	var immune:bool=Program.weighted_multiplier(w,a,b,p)<=0.0
	var ability:=TransformSkill.ability(b,w)
	var chance:=ohko_chance(int(a.level),int(b.level),ice,source_ice,target_ice,ability,immune)
	var roll:int=w.rng.randi_range(1,100)
	return {"level":a.level,"target_level":b.level,"source_ice":source_ice,"target_ice":target_ice,"ability":ability,"immune":immune,"chance":chance,"roll":roll,"applied":roll<=chance}
static func valid_ohko(d:Dictionary)->bool:
	var p:Variant=d.rt.get("ohko")
	var rule:String=Program.Registry.POWER_RULES.get(d.move,"")
	if not rule in ["ohko","ohko_ice"]:return p==null
	if d.rt.reason!="contact":return p==null
	if not p is Dictionary or p.size()!=9 or not p.get("ability") is String:return false
	for k in ["level","target_level","chance","roll"]:
		if not Stamina.integer(p.get(k)):return false
	for k in ["source_ice","target_ice","immune","applied"]:
		if not p.get(k) is bool:return false
	if p.level<1 or p.level>100 or p.target_level<1 or p.target_level>100 or p.roll<1 or p.roll>100 or p.chance!=ohko_chance(int(p.level),int(p.target_level),rule=="ohko_ice",p.source_ice,p.target_ice,p.ability,p.immune) or p.applied!=(p.roll<=p.chance):return false
	var amount:int=d.get("amount",d.get("damage",0))
	return amount==0 if not p.applied else amount==d.hp_before or amount==d.hp_before-1 and d.hp_after==1
static func damage(w,a:Dictionary,b:Dictionary,program:Dictionary={},power_override:float=-1.0,formation_age:int=0,proof:Dictionary={})->int:
	var move:Dictionary=Program.Capability.damage_record(program) if Program.Capability.internal(str(program.get("base",""))) else w.individual.catalog.get_record("moves",program.get("base","TACKLE"))
	if Program.AbilityEffects.sound_immune(w,a,b,str(program.get("base","TACKLE"))):return 0
	var tool:=BodySkill.tool_for(a,program)
	if tool!="" and power_override<0.0:power_override=float(move.base_damage)*float(BodySkill.Equipment.GOODS[tool].attack)
	var aa:Dictionary=w.individual.stats(a); var bb:Dictionary=w.individual.stats(b)
	var type_effect:float=w.Combat.effectiveness(w,a,b,str(move.type))
	var mult:float=type_effect*Items.type_factor(a,str(move.type),w)*Items.effectiveness_factor(w,a,b,type_effect)*Program.AbilityEffects.element(w,a,b,str(move.type),type_effect)
	if not program.is_empty(): mult=Program.weighted_multiplier(w,a,b,program)*Program.Energy.factor(w,a,program)*float(Stamina.output_percent(program))/100.0*Program.Formation.power_factor(program,formation_age)
	if not program.is_empty() and proof.get("reason")=="contact" and proof.has("attack"):
		var session:Dictionary=w.duels.get(w.duel_of(a.uid),{})
		var paid_attack:Dictionary=session.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{})
		if paid_attack.get("id",-1)==proof.attack:Program.AbilityEffects.absorb_contact(w,session,a,b,program,proof)
	if mult<=0: return 0
	var special:bool=int(move.category)==1
	var rule:String=Program.Registry.POWER_RULES.get(program.get("base",""),"")
	if rule=="shared_type" and not TransformSkill.types(w,a).any(func(t):return t in TransformSkill.types(w,b)):return 0
	if rule in ["ohko","ohko_ice"]:return 0
	if rule=="best_category":special=effective_stat(w,a,"SPECIAL_ATTACK")/maxf(1.0,effective_stat(w,b,"SPECIAL_DEFENSE"))>=effective_stat(w,a,"ATTACK")/maxf(1.0,effective_stat(w,b,"DEFENSE"))
	if rule=="asleep_only" and b.status!="SLEEP":return 0
	if Program.Registry.ACTION_RULES.get(program.get("base",""))=="target_item" and b.held_item=="":return 0
	if power_override<0 and rule=="fixed40":return 40
	if power_override<0 and rule=="fixed20":return 20
	if power_override<0 and rule=="random_level":return maxi(1,floori(float(a.level)*float(w.rng.randi_range(50,150))/100.0))
	if power_override<0 and rule=="level":return int(a.level)
	if power_override<0 and rule=="half_target_hp":return maxi(1,floori(float(b.hp)/2.0))
	if power_override<0 and rule=="equal_hp":return maxi(0,int(b.hp)-int(a.hp))
	if power_override<0 and rule=="self_hp":return int(a.hp)
	var critical:=false
	var rate:int=Program.EnvironmentSkill.critical_rate(w.duels.get(w.duel_of(a.uid),{}),a,int(Program.Registry.CRIT_RATES.get(program.get("base",""),0)),w)
	if rate>0 and Program.AbilityEffects.critical_allowed(w,b,a) and not Program.EnvironmentSkill.side_condition(w,Program.EnvironmentSkill.current(w,b),b.uid,"lucky_chant"):critical=w.rng.randi_range(1,100)<=rate
	if critical and proof.get("reason")=="contact" and TransformSkill.ability(b,w)=="ANGERPOINT":proof.critical=true
	var atk:=effective_stat(w,a,"SPECIAL_ATTACK" if special else "ATTACK",TransformSkill.ability(b,w)=="UNAWARE")
	if rule=="body_defense":atk=effective_stat(w,a,"DEFENSE")
	if rule=="foul_play":atk=effective_stat(w,b,"ATTACK")
	var ds:="SPECIAL_DEFENSE" if special and rule!="physical_defense" else "DEFENSE"
	var defense:=effective_stat(w,b,ds,TransformSkill.ability(a,w)=="UNAWARE")
	if rule=="ignore_defense":
		var s:Dictionary=Program.EnvironmentSkill.current(w,b)
		var native_stat:String=Program.EnvironmentSkill.stat_name(s,ds)
		defense=Items.passive(w,b,native_stat,Secondary.base_stat(w,b,native_stat,TransformSkill.stat(b,native_stat,float(w.individual.stats(b)[native_stat]))))*Program.EnvironmentSkill.stat_factor(w,b,s,ds)
	var power:float=native_power(w,a,b,move,rule) if power_override<0 else power_override
	power=Program.AbilityEffects.power(w,a,power,str(program.get("base","TACKLE")),program)
	power*=Program.AbilityEffects.rivalry(w,a,b)
	power*=Program.AbilityEffects.analytic(w,a,b)
	power*=Items.damage_factor(a,1 if special else 0,program.get("mix",{}),w,"power")
	var charges:Array=[]
	# Only the actual contact path supplies its proof; prediction is pure.
	if proof.has("attack") and proof.get("reason")=="contact" and power>0:
		var paid:Dictionary=w.duels.get(w.duel_of(a.uid),{}).get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{})
		if paid.get("id",-1)==proof.attack:
			charges=Items.damage_offer(w,a,b,program,move,paid)
			if not charges.is_empty():proof.item_damage=charges
	var base:=damage_base(float(a.level),power,atk,defense)
	var target_factor:=1.0
	if not charges.is_empty():
		# Pure attacks preserve the donor's base-power/final-damage split.
		# Mixed attacks weight actual elemental damage components, not
		# the raw energy share, avoiding a cross-term on unrelated types.
		if program.is_empty() or Program.damage_mix(w,a,program).size()==1:
			base=damage_base(float(a.level),power*Items.charge_factor(charges,"source"),atk,defense)
			target_factor=Items.charge_factor(charges,"target")
		else:
			var factors:Dictionary={}
			for row in charges:
				var factor:float=damage_base(float(a.level),power*float(row.factor),atk,defense)/base if row.role=="source" else float(row.factor)
				factors[row.type]=float(factors.get(row.type,1.0))*factor
			mult=Program.weighted_multiplier(w,a,b,program,factors)*Program.Energy.factor(w,a,program)*float(Stamina.output_percent(program))/100.0*Program.Formation.power_factor(program,formation_age)
	var stab:=1.0 if not program.is_empty() else Program.AbilityEffects.stab(w,a,str(move.type))
	var condition:=1.0 if special else 1.5 if TransformSkill.ability(a,w)=="GUTS" and a.status!="NONE" else 0.5 if a.status=="BURN" and rule!="facade" else 1.0
	var amount:=maxi(1,floori(base*stab*mult*condition*target_factor*Items.damage_factor(a,1 if special else 0,program.get("mix",{}),w)*(1.0 if critical else Program.EnvironmentSkill.screen(w,a,b,special))*float(w.rng.randi_range(85,100))/100.0*(Program.AbilityEffects.critical_factor(w,a) if critical else 1.0)*Program.AbilityEffects.damage_factor(w,a,b)))
	return mini(amount,maxi(0,int(b.hp)-1)) if rule=="nonlethal" else amount
static func evidence(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,reason:String)->Dictionary:
	var proof:Dictionary={"tick":int(s.rt.ticks),"attack":int(m.attack.id),"reason":reason,"source":Motor.pack(Motor.point(a)),"target":Motor.pack(Motor.point(b))}
	if m.attack.has("medium"):proof.medium=m.attack.medium.duplicate(true)
	for pair in [["source",a],["target",b]]:
		var j:Dictionary=pair[1].get("rt_space",{})
		if j.get("action")=="skill_medium" and float(j.point[2])<0:proof["medium_"+pair[0]]={"move":j.host,"route":j.route.duplicate(true),"completed":false}
	if m.attack.has("redirect"):proof.redirect=m.attack.redirect.duplicate(true)
	if m.attack.has("natural_gift"):proof.natural_gift=m.attack.natural_gift.duplicate(true)
	if m.attack.has("fling"):proof.fling=m.attack.fling.duplicate(true)
	if m.attack.has("sleep_cast"):proof.sleep_cast=true
	if m.attack.has("release_stages"):proof.release_stages=m.attack.release_stages.duplicate(true)
	if s.get("spatial_bout",false):
		proof.spatial_bout=true
		for pair in [["source",a],["target",b]]:
			if pair[1].get("rt_jump",{}).has("magnet"):proof["magnet_"+pair[0]]=pair[1].rt_jump.magnet.duplicate(true)
	if not s.get("airborne_combat",false) and Motor.Jump.active(b): proof.ground_target_z=Motor.point3(w,b).z
	if s.get("water_combat",false):
		proof.water_combat=true
		var f:=Motor.point3(w,a); var t:=Motor.point3(w,b)
		proof.source=Motor.pack(Vector2(f.x,f.y)); proof.target=Motor.pack(Vector2(t.x,t.y)); proof.source_z=f.z; proof.target_z=t.z
	if m.attack.get("detached",false):
		proof.detached=true; proof.source=[m.attack.origin[0],m.attack.origin[1]]
	return proof
static func contact_now(w,s:Dictionary,a:Dictionary,b:Dictionary)->bool:
	if s.get("airborne_combat",false) or Motor.Jump.active(a) or Motor.Jump.active(b): return Motor.touching3(a,b,Motor.point3(w,a),Motor.point3(w,b))
	return Motor.touching(a,b,Motor.point(a),Motor.point(b))
static func skill_contact(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,proof:Dictionary)->bool:
	if SpaceSkill.phased(w,b): return false
	var move:String=m.attack.get("program",{}).get("base","TACKLE")
	if m.attack.get("program",{}).get("carrier")=="compound":
		var air:bool=s.get("airborne_combat",false)
		var source:Variant=Motor.point3(w,a) if air else Motor.point(a)
		if m.attack.get("detached",false) or (s.get("spatial_bout",false) and Program.ranged(move)): source=Motor.unpack3(m.attack.origin) if air else Vector2(float(m.attack.origin[0]),float(m.attack.origin[1]))
		return Compound.valid_contact(a,b,m.attack.program,proof.get("air_contact" if air else "carrier"),source,Motor.point3(w,b) if air else Motor.point(b))
	if s.get("airborne_combat",false) and (Program.ranged(move) or Program.melee(move)):
		return AirSkill.valid(a,b,move,Motor.unpack3(m.attack.origin) if m.attack.get("detached",false) or (s.get("spatial_bout",false) and Program.ranged(move)) else Motor.point3(w,a),Motor.point3(w,b),proof.get("air_contact"),m.attack.program)
	if Program.ranged(move): return Carrier.valid_contact(b,proof.get("carrier"),Motor.point(b)) and Carrier.branch_matches(proof.carrier,m.attack.program)
	if Program.melee(move): return proof.get("body",{}).get("tool","")==BodySkill.tool_for(a,m.attack.program) and BodySkill.valid_contact(a,b,move,Motor.point(a),Motor.point(b),proof.get("body"),m.attack.program)
	if Program.area(move): return Area.valid_contact(b,move,Motor.point(a),Motor.point(b),proof.get("area"))
	return contact_now(w,s,a,b)
static func resolve(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,reason:String,carrier:Dictionary={})->void:
	if not w.perf_collect:
		_resolve(w,s,a,b,m,reason,carrier);return
	var move:String=m.attack.get("program",{}).get("base","TACKLE")
	var stamp:=Time.get_ticks_usec()
	_resolve(w,s,a,b,m,reason,carrier)
	w.perf_add("combat_resolve_"+move+"_"+reason,stamp)
static func _resolve(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,reason:String,carrier:Dictionary={})->void:
	if m.attack.is_empty(): return
	if reason=="contact" and s.get("group",false) and not Group.can_strike(s,a.uid,b.uid,m):
		return
	var partial:bool=m.attack.has("branch_rows") and reason=="contact"
	if m.attack.has("branch_rows") and not partial:
		Program.Branch.finish(w,s,a,b,m,reason); return
	if m.attack.has("combo_hits"):
		settle_combo(w,s,a,b,m,reason,carrier); return
	if m.attack.has("area_hits"):
		Group.settle_area(w,s,a,b,m,reason); return
	var old:int=b.hp; var amount:=0; var effect:="miss"
	var proof:=evidence(w,s,a,b,m,reason)
	if partial: proof.branch_partial=true
	if m.attack.has("counter"): proof.counter=m.attack.counter.duplicate(true)
	if reason=="guard_blocked" and carrier.has("guard"): proof.guard=carrier.guard
	var move:String=m.attack.get("program",{}).get("base","TACKLE")
	if reason=="observe":
		proof.emission=carrier
	elif not carrier.is_empty() and not carrier.has("guard"):
		if s.get("airborne_combat",false) and (Program.ranged(move) or Program.melee(move)): proof.air_contact=carrier
		elif Program.melee(move): proof.body=carrier
		elif Program.area(move): proof.area=carrier
		else: proof.carrier=carrier
	if move in ["ELECTROWEB","STRINGSHOT"] and reason=="contact" and not Program.has_payload(m.attack.get("program",{})): proof.net_until=int(s.rt.ticks)+Carrier.SLOW_TICKS
	if s.has("cave"): proof.cave=s.cave
	if s.get("airborne_combat",false):
		proof.source_z=float(m.attack.origin[2]) if m.attack.get("detached",false) or (s.get("spatial_bout",false) and Program.ranged(move)) else Motor.point3(w,a).z; proof.target_z=Motor.point3(w,b).z
		if s.get("spatial_bout",false) and Program.ranged(move): proof.source=m.attack.origin.slice(0,2)
	if Program.transform(move):
		if reason=="transform":
			var form:=TransformSkill.apply(w,s,a,m)
			if not form.is_empty(): proof.transform=form; effect="transform"
			else: proof.reason="missed"
	elif Program.spatial_shift(move):
		if reason=="space":
			var shifted:=SpaceSkill.apply(w,s,a,m)
			if not shifted.is_empty():
				proof.space=shifted; proof.source=shifted.to.duplicate(); effect="space"
			else: proof.reason="missed"
	elif Program.copy_move(move):
		if reason=="copy":
			var copied:=CopySkill.apply(w,s,a,m)
			if not copied.is_empty(): proof.copy=copied; effect="copy"
			else: proof.reason="missed"
	elif Program.morph(move):
		if reason=="morph":
			var shape:=Morph.apply(w,s,a,m)
			if not shape.is_empty(): proof.morph=shape; effect="morph"
			else: proof.reason="missed"
	elif Program.sound(move):
		if reason=="sound":
			var heard:=Sound.apply(w,s,a,b,m) if not Program.AbilityEffects.sound_immune(w,a,b,move) else {}
			if not heard.is_empty(): proof.sound=heard; effect="debuff"
			else: proof.reason="missed"
	elif Program.recovery(move):
		if reason=="heal":
			var healing:=Recovery.apply(w,a,m.attack.program,m.attack)
			if not healing.is_empty():
				proof.heal=healing; effect="heal"
				if healing.has("weather"):
					var nullifier:=Program.EnvironmentSkill.weather_nullifier(w,s)
					if nullifier!="":proof.weather_nullifier=nullifier
			else: proof.reason="missed"
	elif Program.boost(move):
		if reason=="boost":
			var change:=Program.EnvironmentSkill.apply(w,s,a,m.attack) if Program.EnvironmentSkill.has(move) else Boost.effect(s,m,m.attack.program,10000,w)
			if not change.is_empty():
				proof["field_condition" if Program.EnvironmentSkill.has(move) else "boost"]=change;effect="defense"
				if move=="GROWTH":
					var nullifier:=Program.EnvironmentSkill.weather_nullifier(w,s)
					if nullifier!="":proof.weather_nullifier=nullifier
				if change.get("kind")=="swap_positions":proof.source=change.support[0].source_to.duplicate()
			else: proof.reason="missed"
	elif Program.barrier(move):
		if reason=="intercept":
			proof.guard=carrier.guard
			effect="defense"
	elif reason=="observe":
		var result:=Program.Payload.apply(w,s,a,b,m,proof,old)
		effect=result.effect
	elif reason=="contact" and a.hp>0 and b.hp>0 and skill_contact(w,s,a,b,m,proof):
		var foe:Dictionary=s.rt.motors[b.uid]
		var guard_field:=Program.EnvironmentSkill.contact_guard(w,s,a,b,move)
		if not guard_field.is_empty():
			proof.reason="guard_blocked";proof.field_block=guard_field
		elif shield_active(foe) and move!="FEINT":
			var block:Dictionary={"defender":b.uid,"attack":m.attack.id,"shield":foe.attack.id,"tick":int(s.rt.ticks)}
			resolve(w,s,b,a,foe,"intercept",{"guard":block})
			proof.reason="guard_blocked"; proof.guard=block
		elif not Program.EnvironmentSkill.active(s,Program.EnvironmentSkill.key("self","substitute",b.uid)).is_empty() and not Program.has_payload(m.attack.get("program",{})) and w.Realtime.TransformSkill.ability(a,w)!="INFILTRATOR" and not "Sound" in w.individual.catalog.get_record("moves",move).get("flags",[]) and not "IgnoresSubstitute" in w.individual.catalog.get_record("moves",move).get("flags",[]):
			proof.substitute=Program.EnvironmentSkill.substitute_guard(w,s,a,b,m.attack.program,int(carrier.get("share",100)))
			proof.reason="guard_blocked"
		elif Program.AbilityEffects.sound_immune(w,a,b,move):effect="immune"
		elif not partial and Program.Partner.apply_soft_guard(w,s,a,b,m.attack,proof):
			proof.reason="guard_blocked"
		elif Program.has_payload(m.attack.get("program",{})):
			if Program.melee(move):
				if not m.attack.has("hit_targets"): m.attack.hit_targets=[]
				if not BodySkill.register_hit(m.attack.hit_targets,b.uid): return
			var result:=Program.Payload.apply(w,s,a,b,m,proof,old)
			amount=result.amount; effect=result.effect
			var impact_recipe:Dictionary=Program.Capability.compound_leaf(m.attack.program,int(carrier.get("branch",0))) if m.attack.program.get("carrier")=="compound" else m.attack.program
			var impact_age:=int(carrier.get("native",carrier).get("age",0))
			if amount>0 and effect=="damage" and Program.Formation.impulse_factor(impact_recipe,impact_age)>0.0:
				var victim:Dictionary=s.rt.motors[b.uid]
				var impulse:float=w.SpatialMotion.hit_impulse(a,b,"TACKLE",amount,w.individual.stats(b).HP)*Program.Formation.impulse_factor(impact_recipe,impact_age)
				var v:=Profiles.Size.impulse_response(b,impulse,Profiles.get_profile(b))*96.0
				var incoming:Vector2=(Motor.point(b)-Motor.point(a)).normalized()*minf(v,Motor.COMBAT_MAX_PX)
				impact_stagger(w,s,a,b,victim,amount,incoming)
				proof.impulse=snappedf(impulse,0.000001);proof.recoil=Motor.pack(incoming);proof.hp_max=w.individual.stats(b).HP
		elif move=="STRINGSHOT":
			foe.net_until=int(s.rt.ticks)+Carrier.SLOW_TICKS
			foe.net_material="silk"
			proof.net_until=foe.net_until
			effect="speed"
			w.event("net_bound",b.uid,{"session":s.id,"attack":m.attack.id,"until":foe.net_until,"source":a.uid,"material":"silk"})
		elif move in StatusSkill.CONTACT:
			var mirror:=Program.EnvironmentSkill.reflection(s,b,move)
			var state:=StatusSkill.actual_effect(w,a,b,m,0,int(carrier.get("share",100))) if mirror.is_empty() else StatusSkill.actual_effect(w,b,a,m,0,int(carrier.get("share",100)))
			if not mirror.is_empty():proof.magic_coat=mirror.duplicate(true)
			if not state.is_empty():
				proof.status_effect=state
				effect="status" if state.applied else "miss"
		elif Secondary.DEBUFFS.has(move):
			var mirror:=Program.EnvironmentSkill.reflection(s,b,move)
			var state:=Secondary.apply(w,s,a,b,m) if mirror.is_empty() else Secondary.apply(w,s,b,a,m)
			if not mirror.is_empty():proof.magic_coat=mirror.duplicate(true)
			if not state.is_empty():
				proof.secondary=state
				if move=="DEFOG":proof.fields_cleared=Program.EnvironmentSkill.defog(w,s,b)
				effect=("heal" if state.kind=="heal_target" else "debuff") if state.applied else "miss"
		elif Program.Registry.POWER_RULES.get(move,"") in ["ohko","ohko_ice"]:
			proof.ohko=ohko_effect(w,a,b,m.attack.program)
			amount=int(b.hp) if proof.ohko.applied else 0
		else:
			if move=="FEINT":
				if shield_active(foe):resolve(w,s,b,a,foe,"interrupted")
				proof.protections_broken=Program.EnvironmentSkill.break_protections(w,s,b)
			if move=="RAGINGBULL" or move=="BRICKBREAK" and m.attack.program.mix=={"FIGHTING":100}:proof.screens_broken=Program.EnvironmentSkill.break_screens(w,s,b)
			amount=Counter.damage(w,a,b,m.attack.program,m.attack.counter) if Counter.RULES.has(move) else damage(w,a,b,Program.Payload.Chemistry.damage_recipe(m.attack.get("program",{}),carrier),-1.0,int(carrier.get("age",0)),proof)
		if not proof.has("payload_budget") and carrier.has("share"): amount=floori(float(amount)*float(carrier.share)/100.0)
		if not proof.has("payload_budget") and amount>0:
			if Program.melee(move):
				if not m.attack.has("hit_targets"): m.attack.hit_targets=[]
				if not BodySkill.register_hit(m.attack.hit_targets,b.uid): return
			# This permit exists only synchronously during the actual swept
			# contact. The public old turn adapter cannot use it.
			s.rt.contact={"attacker":a.uid,"target":b.uid,"attack":m.attack.id,"turn":s.turn,"proof":proof}
			var hit:bool=w.hit(a,b,amount,false,{"session":s.id,"turn":s.turn,"move":move,"hp_before":old,"rt":proof})
			s.rt.erase("contact")
			if hit:
				effect="damage"; amount=old-int(b.hp)
				if Program.Registry.POWER_RULES.get(move)=="terrain_clear":
					var field:Dictionary=Program.EnvironmentSkill.active(s,"terrain")
					if not field.is_empty():
						s.rt.conditions.erase("terrain")
						w.event("skill_terrain_cleared",a.uid,{"session":s.id,"attack":m.attack.id,"tick":s.rt.ticks,"move":move,"field":field.duplicate(true)})
				var secondary:=Secondary.apply(w,s,a,b,m)
				if not secondary.is_empty(): proof.secondary=secondary
				var state:=StatusSkill.apply(w,s,a,b,m,int(carrier.get("share",100)))
				if not state.is_empty(): proof.status_effect=state
				if move in Grip.MOVES and b.hp>0:
					var grip:=Grip.attach(w,s,a,b,m,proof)
					if not grip.is_empty(): proof.grip=grip
				if int(m.attack.get("program",{}).get("mix",{}).get("FIRE",0))>=40 and foe.get("net_material")=="silk" and int(foe.get("net_until",0))>int(s.rt.ticks):
					foe.net_until=int(s.rt.ticks); foe.erase("net_material")
					w.event("silk_burned",b.uid,{"session":s.id,"attack":m.attack.id,"source":a.uid,"tick":s.rt.ticks})
				var victim:Dictionary=s.rt.motors[b.uid]
				if move=="ELECTROWEB":
					victim.net_until=int(s.rt.ticks)+Carrier.SLOW_TICKS
					victim.net_material="energy"
					proof.net_until=victim.net_until
					w.event("net_bound",b.uid,{"session":s.id,"attack":m.attack.id,"until":victim.net_until,"source":a.uid})
				elif (not Program.ranged(move) and not Program.melee(move) and not Program.area(move)) or Program.Formation.impulse_factor(m.attack.get("program",{}),int(carrier.get("age",0)))>0.0:
					var impulse:float=w.SpatialMotion.hit_impulse(a,b,"TACKLE",amount,w.individual.stats(b).HP)
					if m.attack.get("program",{}).has("formation"):impulse*=Program.Formation.impulse_factor(m.attack.program,int(carrier.get("age",0)))
					var v:=Profiles.Size.impulse_response(b,impulse,Profiles.get_profile(b))*96.0
					var incoming:Vector2=(Motor.point(b)-Motor.point(a)).normalized()*minf(v,Motor.COMBAT_MAX_PX)
					impact_stagger(w,s,a,b,victim,amount,incoming)
					proof.impulse=snappedf(impulse,0.000001); proof.recoil=Motor.pack(incoming); proof.hp_max=w.individual.stats(b).HP
			else: amount=0; proof.reason="interrupted"
		elif not proof.has("payload_budget") and effect not in ["speed","status","debuff"] and not proof.has("status_effect") and not proof.has("secondary"): effect="miss" if proof.reason=="guard_blocked" else "immune"
	if Program.Registry.FIELD_RULES.get(move,{}).get("kind")=="switch_hit" and (effect=="damage" or effect=="debuff") and a.hp>0 and b.hp>0:
		var replacement:=Program.EnvironmentSkill.apply(w,s,a,m.attack)
		if not replacement.is_empty():proof.field_condition=replacement
	var serial:int=int(w.totals.get("battle_serial",0))+1; w.totals.battle_serial=serial
	var receipt:Dictionary={"serial":serial,"session":s.id,"turn":s.turn,"move":move,"target":b.uid,"from":a.cell.duplicate(),"to":b.cell.duplicate(),"effect":effect,"hp_before":old,"hp_after":int(b.hp),"damage":amount,"physical_spacing":true,"rt":proof}
	for k in ["resource","stamina_before","stamina_after","stamina_cost","cooldown_ticks","training_control"]:
		if m.attack.has(k):receipt[k]=m.attack[k]
	if s.has("cave"): receipt.from=a.underground.cell.duplicate(); receipt.to=b.underground.cell.duplicate()
	if proof.get("water_combat",false) or proof.get("spatial_bout",false):
		receipt.from=w.xy(Vector2i(roundi(float(proof.source[0])/32),roundi(float(proof.source[1])/32))); receipt.to=w.xy(Vector2i(roundi(float(proof.target[0])/32),roundi(float(proof.target[1])/32)))
	if proof.get("detached",false): receipt.from=w.xy(Vector2i(roundi(float(proof.source[0])/32.0),roundi(float(proof.source[1])/32.0)))
	receipt.merge(w.Combat.size_receipt(a,b,true))
	if m.attack.has("program"): receipt.program=m.attack.program.duplicate(true)
	if m.attack.has("copy_origin"): receipt.copy_origin=m.attack.copy_origin.duplicate(true)
	if m.attack.has("transform_origin"): receipt.transform_origin=m.attack.transform_origin.duplicate(true)
	if m.attack.get("native_origin",false): receipt.native_origin=true
	if m.attack.has("counter") and not receipt.has("rt"): receipt.counter=m.attack.counter.duplicate(true)
	if m.attack.has("combo_hits") and not receipt.has("rt"): receipt.combo_count=Combo.actual(move,m.attack)
	if not partial: Program.settle(w,s,a,m.attack,receipt)
	if not partial:
		var tool:=BodySkill.tool_for(a,m.attack.get("program",{}))
		if tool!="":BodySkill.Equipment.damage(w,a.human_equipment,tool,1,w.HumanNPC.owner(a))
	if move=="TACKLE": Cognition.settle(w,s,a,b,m,receipt)
	elif not partial:Cognition.settle_observation(w,s,a,b,m,receipt)
	w.event("battle_action",a.uid,receipt)
	if not partial:Program.Partner.action(w,s,a,b,receipt)
	StatusSkill.synchronize_action(w,s,a,b,receipt)
	if proof.reason=="contact" and effect in ["damage","immune"] and Program.attack_power(w,m.attack.get("program",{}))>0.0:
		Program.AbilityEffects.heal_absorption(w,s,a,b,m.attack.program,int(m.attack.id))
	var status_target:Dictionary=a if proof.has("magic_coat") else b
	if proof.has("secondary") and w.Realtime.Secondary.rule(move).get("recipient","target")!="self":
		Program.AbilityEffects.on_secondary(w,s,b if status_target==a else a,status_target,proof.secondary,int(m.attack.id))
	if effect=="status" and Items.cures(status_target.held_item,status_target.status):
		Items.consume(w,status_target,status_target,status_target.held_item,"status",0,s.id)
	if effect=="damage":
		var actual_serial:int=int(w.totals.hit_serial)
		Items.after_hit(w,s,a,b,move,actual_serial,amount)
		if not partial: Items.after_move(w,s,a,actual_serial,amount)
	if not partial:Items.after_terminal(w,s,a,receipt)
	if not partial and proof.get("secondary",{}).get("kind")=="force_exit" and proof.secondary.applied and b.hp>0:
		if s.get("group",false):Group.withdraw_member(w,s,b.uid,true)
		else:s.rt.ending="interrupted"
	if partial:
		m.attack.branch_rows.append(Program.Branch.row(receipt,int(w.totals.hit_serial) if amount>0 else 0))
		if a.hp==0 or b.hp==0: note_knockout(s)
		return
	s.turn=int(s.turn)+1; s.last_action=w.minute
	CopySkill.consume(m)
	m.attack={}; m.phase="recovery"; m.age=0
	if reason!="missed": m.velocity=[0.0,0.0]
	a.activity="rest" if a.hp>0 else "knockdown"
	if effect=="damage":
		NutritionSize.pay_energy(b,maxf(0,float(b.energy)-0.5))
		if not Program.dangerous(s):
			for p in [a,b]:
				p.entertainment=minf(100,float(p.entertainment)+3.0); p.social=minf(100,float(p.social)+2.0); Traits.practice(p,"sparring",5)
				Relations.contact(p,b.uid if p.uid==a.uid else a.uid,5,w.minute)
	var replacement:Dictionary=proof.get("field_condition",{})
	if replacement.get("kind","") in ["switch_pass","switch_heal","switch_hit"]:
		s.rt.switch_request=replacement.duplicate(true);s.rt.ending="interrupted"
	if a.hp==0 or b.hp==0: note_knockout(s)
static func desired(w,a:Dictionary,b:Dictionary,m:Dictionary,other:Dictionary,tracked:Variant=null)->Vector2:
	if not native_ready(a) or not (bool(tracked) if tracked is bool else Cognition.visible(w,a,b)): return Vector2.ZERO
	var direction:Vector2=(Cognition.perceived_flat(w,a,b)-Motor.point(a)).normalized()
	return direction*Motor.actor_speed(w,a)
# Native ranged and limb attackers keep an advantageous physical distance
# between releases; no random teleport or movement during committed casts.
static func native_reposition(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	if s.has("competition") or s.get("research_pair",false) or Program.chain_active(s,a) or a.has("skill_research") or a.has("battle_transform") or m.has("copied") or m.has("trainer_order") or m.get("trainer_tactic","auto") not in ["auto","attack"]: return false
	if not Cognition.visible(w,a,b) or StatusSkill.immobile(a) or not Profiles.mobile(a): return false
	var choices:Array=Program.native_combat_choices(w,s,a).filter(func(p):return Program.attack_power(w,p)>0)
	if not choices.any(func(p):return Program.ranged(p.base) or Program.melee(p.base)): return false
	var ranged:bool=choices.any(func(p):return Program.ranged(p.base))
	var range_px:=0.0
	for p in choices:
		if Program.ranged(p.base): range_px=maxf(range_px,float(Carrier.spec(p.carrier).speed)*0.55)
	var f:=Motor.point(a); var t:=Cognition.perceived_flat(w,a,b); var away:Vector2=(f-t).normalized()
	if away.length_squared()<0.01: return false
	var span:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
	var close:float=maxf(span.x,span.y)+8.0
	var gap:=f.distance_to(t)
	var sign_dir:float=1.0 if posmod(hash(a.uid)+int(s.rt.launched),2)==0 else -1.0
	var steer:Vector2=away.orthogonal()*sign_dir
	if ranged and gap<close+16.0: steer=(away+steer*0.5).normalized()
	elif ranged and gap>maxf(close+20.0,range_px): steer=(-away+steer*0.25).normalized()
	elif not ranged and gap>close+10.0: steer=(-away+steer*0.25).normalized()
	elif not ranged and gap<close: steer=(away+steer).normalized()
	var speed:float=Motor.actor_speed(w,a)*0.75
	for direction in [steer,steer.reflect(away),away]:
		var v:Vector2=direction.normalized()*speed
		if Motor.move(w,a,f+v*Motor.DT):
			m.velocity=Motor.pack(v); face(a,t-Motor.point(a)); a.activity="crawl"
			return true
	return false
static func brake(w,a:Dictionary,m:Dictionary,elapsed:float=Motor.DT)->void:
	var v:=Motor.accelerate(a,Motor.unpack(m.velocity),Vector2.ZERO,elapsed)
	if v.length()<0.10 or not Motor.move(w,a,Motor.point(a)+v*elapsed,false,true,-1.0,[],elapsed): v=Vector2.ZERO
	m.velocity=Motor.pack(v)
static func air_move(w,a:Dictionary,p:Vector3,forced:bool=false)->bool:
	if Profiles.flies(a): return Motor.move_air(w,a,p,forced)
	return absf(p.z)<0.001 and Motor.move(w,a,Vector2(p.x,p.y),forced)
static func air_arm(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	if m.phase!="ready" or m.stun>0 or not launch_allowed(s) or not active_actor(w,s,a) or not Cognition.visible(w,a,b): return false
	var delta:=Cognition.perceived_point(w,a,b)-Motor.point3(w,a)
	var program:=Program.selected(w,s,a)
	if program.is_empty() and (Command.move_pending(s,a) or Program.chain_active(s,a) or pp_entry(a,"TACKLE").is_empty()): return false
	var move:String=program.get("base","TACKLE")
	if not Secondary.allows(w,s,a,move):return false
	if not Stamina.available(a,move,Program.Energy.discount(w,a,program),program) or not w.admit_carrier(a,program): return false
	if Program.sound(move) and not Sound.can_hear(w,a,b): return false
	var span:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
	if Program.melee(move) and not AirSkill.can_reach(w,a,b,move,program): return false
	if delta.length()>(Sound.RANGE if Program.sound(move) else float(Carrier.spec(program.carrier).speed) if Program.ranged(move) else 144.0 if Program.boost(move) or Program.barrier(move) or Program.copy_move(move) or Program.transform(move) else span.length()+48.0+(60-Program.Formation.release_tick(program))*3.0*(1.0 if Program.Formation.release_tick(program)>0 else 0.0)) or delta.length()<0.001: return false
	if not Profiles.flies(a):
		if not s.get("spatial_bout",false):
			if absf(delta.z)>span.z+0.06: return false
			delta.z=0.0
		elif not Program.ranged(move) and not Program.melee(move) and not Motor.Jump.active(a):
			if absf(delta.z)>span.z+0.06: return false
			delta.z=0.0
	if delta.length()<0.001: return false
	var heading:=delta.normalized()
	m.air_heading=Motor.pack3(heading)
	var flat:=Vector2(heading.x,heading.y)
	m.heading=Motor.pack(flat.normalized() if flat.length()>0.001 else Vector2.RIGHT)
	m.phase="windup"; m.age=0; face(a,flat); a.activity="game_ready"
	m.intent_tick=int(s.rt.ticks)
	m.intent_program=Program.recipe_key(program) if not program.is_empty() else ""
	if a.get("custody","")=="trainer":Program.Partner.tactical_followup(w,s,a,b,m,move,windup_ticks(w,s,a,program))
	return true
static func step_air_actor(w,s:Dictionary,a:Dictionary,b:Dictionary)->void:
	var m:Dictionary=s.rt.motors[a.uid]; var other:Dictionary=s.rt.motors[b.uid]
	var at:=Motor.point3(w,a); var target:=Motor.point3(w,b)
	m.age=int(m.age)+1
	if s.get("spatial_bout",false) and Motor.Jump.active(a): SpatialBout.step_jump(w,s,a,b,m); return
	if m.stun>0:
		m.erase("direct_motion")
		if not m.attack.is_empty(): resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		m.stun=int(m.stun)-1; m.air_velocity=[0.0,0.0,0.0]
		var recoil:=Motor.unpack(m.recoil)
		var step:=Vector3(recoil.x,recoil.y,-45.0 if Profiles.flies(a) and at.z>0.0 else 0.0)*Motor.DT
		var dest:=at+step; dest.z=maxf(0.0,dest.z)
		if air_move(w,a,dest,true): recoil=recoil.move_toward(Vector2.ZERO,maxf(24.0,recoil.length()*8.0)*Motor.DT)
		else: recoil=Vector2.ZERO
		m.recoil=Motor.pack(recoil if m.stun>0 else Vector2.ZERO); a.activity="hurt" if a.hp>0 else "knockdown"
		return
	if s.rt.ending!="" or not active_actor(w,s,a): return
	if StatusSkill.immobile(a):
		if not m.attack.is_empty(): resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		m.air_velocity=[0.0,0.0,0.0]
		if at.z>0: air_move(w,a,Vector3(at.x,at.y,maxf(0.0,at.z-30.0*Motor.DT)),true)
		a.activity="sleep" if a.status=="SLEEP" else "rest"; return
	if Secondary.flinching(s,m):
		if not m.attack.is_empty(): resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		m.air_velocity=[0.0,0.0,0.0]; a.activity="flinch"; return
	var grounded_force:=Program.EnvironmentSkill.forced_ground(s,a.uid)
	if grounded_force and at.z>0.001:
		if not m.attack.is_empty():resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup":m.phase="recovery";m.age=0
		var next:=Vector3(at.x,at.y,maxf(0.0,at.z-90.0*Motor.DT))
		air_move(w,a,next,true)
		m.air_velocity=[0.0,0.0,0.0];a.activity="land"
		return
	var bird:=Profiles.flies(a) and not grounded_force
	if bird and (float(a.energy)<17.0 or Vitals.percent(a)<25.0):
		s.rt.ending="interrupted"; return
	if Grip.holding(s,a.uid):
		m.air_velocity=[0.0,0.0,0.0]; a.activity="guard"; return
	if Grip.caught(s,a.uid):
		if not m.attack.is_empty(): resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		var away:=Grip.escape_direction3(w,s,a,b)
		if not bird: away.z=0.0
		var flee:=away*Motor.actor_speed(w,a,2.0)*Grip.factor(s,a.uid)
		var dest:=at+flee*Motor.DT; dest.z=clampf(dest.z,0.0,244.0) if bird else 0.0
		if not air_move(w,a,dest): flee=Vector3.ZERO
		m.air_velocity=Motor.pack3(flee); face(a,Vector2(flee.x,flee.y)); a.activity="bank_turn" if bird else "crawl"
		return
	if Command.before(w,s,a,b,m): return
	var velocity:=Motor.unpack3(m.air_velocity)
	var want:=Vector3.ZERO
	var tactical:Dictionary={}
	var tracking:=false
	var cap:=minf(Motor.COMBAT_MAX_PX,Motor.locomotion_speed(w,a,"fly" if bird else "escape"))
	if m.phase=="windup":
		var chosen_program:=Program.selected(w,s,a)
		var chosen:String=chosen_program.get("base","TACKLE")
		if m.age>=windup_ticks(w,s,a,chosen_program):
			if s.get("spatial_bout",false) and Cognition.visible(w,a,b): SpatialBout.aim(w,a,b,m)
			launch(w,s,a,m)
			if m.phase=="dash" and (Program.sound(chosen) or Program.boost(chosen) or Program.ranged(chosen) or Program.melee(chosen) or Program.barrier(chosen) or Program.copy_move(chosen) or Program.transform(chosen)):
				m.air_velocity=[0.0,0.0,0.0]; return
	elif m.phase=="dash":
		var move:String=m.attack.get("program",{}).get("base","TACKLE")
		if Program.copy_move(move) or Program.transform(move):
			m.air_velocity=[0.0,0.0,0.0]; a.activity="guard"
			if m.age>=12: resolve(w,s,a,b,m,"transform" if Program.transform(move) else "copy")
			return
		if Combo.count(move)>0:
			m.air_velocity=[0.0,0.0,0.0]; step_combo(w,s,a,b,m); return
		if Program.ranged(move) or Program.melee(move):
			m.air_velocity=[0.0,0.0,0.0]
			a.activity="silk_cast" if move in ["STRINGSHOT","ELECTROWEB"] else "gust" if Program.ranged(move) else "bite" if BodySkill.PARTS[move] in ["mouth","beak"] else "slash"
			EntityRuntime.step(w,s,a,b,m,true)
			return
		if Program.barrier(move):
			m.air_velocity=[0.0,0.0,0.0]; a.activity="guard"
			if m.age>=60: resolve(w,s,a,b,m,"missed")
			return
		if Program.sound(move):
			m.air_velocity=[0.0,0.0,0.0]; a.activity="call"
			if Sound.can_hear(w,a,b) and Sound.distance(w,a,b)<=float(m.age)*Sound.SPEED: resolve(w,s,a,b,m,"sound")
			elif m.age>=Sound.MAX_AGE: resolve(w,s,a,b,m,"missed")
			return
		if Program.boost(move):
			m.air_velocity=[0.0,0.0,0.0]; a.activity="guard"
			if m.age>=12: resolve(w,s,a,b,m,"boost")
			return
		var heading:=Motor.unpack3(m.air_heading)
		cap=minf(Motor.COMBAT_MAX_PX,Motor.locomotion_speed(w,a,"dive" if bird and heading.z< -0.1 else "flight_escape" if bird else "escape"))
		want=heading*minf(Motor.COMBAT_MAX_PX,cap*(1.35 if move=="QUICKATTACK" else 1.0)*speed_boost(s,m)*slow(s,m))
	elif m.phase=="recovery":
		tactical=Tactics.plan(w,s,a,b,m,"attack")
		if not tactical.is_empty():
			tracking=Cognition.visible(w,a,b); want=Tactics.velocity(w,s,a,tactical)*slow(s,m)*speed_boost(s,m)
		if m.age>=SKILLS.TACKLE.recovery: m.phase="ready"; m.age=0
	else:
		var delta:=Cognition.perceived_point(w,a,b)-at
		if s.has("predator") and s.predator!=a.uid and not bird:
			delta.z=0.0
			want=-delta.normalized()*cap
			if delta.length()>192.0: s.rt.ending="interrupted"; return
			# Only a trapped prey may strike instead of running.
			if not Motor.clear(w,a,Motor.point(a),Motor.point(a)+Vector2(want.x,want.y)*Motor.DT):
				if air_arm(w,s,a,b,m): return
				want=Vector3.ZERO
		else:
			if Tactics.enabled(w,s,a,m): Cognition.reacquire(w,s,a,b,m)
			var decision:=Command.decision(w,s,a,b,m,Cognition.choose(w,s,a,b,m))
			if decision!="attack": m.erase("tactical_plan"); m.erase("tactical_retry")
			if decision=="evade":
				want=Cognition.direction(w,s,a,b,m)*Cognition.speed(w,a,true)*slow(s,m)
				a.activity="bank_turn" if bird else "crawl"
			elif decision=="withdraw":
				want=-delta.normalized()*cap*slow(s,m)
			elif decision=="attack":
				m.phase="ready"
				tactical=Tactics.plan(w,s,a,b,m,decision)
				if not tactical.is_empty():
					tracking=Cognition.visible(w,a,b); want=Tactics.velocity(w,s,a,tactical)*slow(s,m)*speed_boost(s,m)
				else:
					if air_arm(w,s,a,b,m): return
					if s.get("spatial_bout",false) and SpatialBout.attack_jump(w,s,a,b,m): return
					if not bird: delta.z=0.0
					if Cognition.visible(w,a,b): want=delta.normalized()*cap*slow(s,m)
	var inertia:=maxf(0.1,Profiles.Size.inertia(a,Profiles.get_profile(a)))
	velocity=velocity.move_toward(want,maxf(20.0,maxf(velocity.length(),want.length()))/(0.16*inertia)*Motor.DT).limit_length(Motor.COMBAT_MAX_PX)
	if not tactical.is_empty() and tactical.action=="move": velocity=velocity.limit_length(at.distance_to(Motor.unpack3(tactical.goal))/Motor.DT)
	var dest:=at+velocity*Motor.DT; dest.z=clampf(dest.z,0.0,244.0) if bird else 0.0
	var fraction:float=-1.0
	if m.phase=="dash":
		fraction=Motor.contact3(a,b,at,dest,target)
		if fraction>=0.0: dest=at.lerp(dest,fraction)
	if dest.distance_to(at)>0.00001 and not air_move(w,a,dest):
		m.air_velocity=[0.0,0.0,0.0]
		if not tactical.is_empty(): m.erase("tactical_plan"); m.tactical_retry=s.rt.ticks+6
		if m.phase=="dash": resolve(w,s,a,b,m,"blocked")
		return
	m.air_velocity=Motor.pack3(velocity)
	Cognition.travelled(m,at.distance_to(Motor.point3(w,a)),Motor.point3(w,a))
	var seen:=Cognition.perceived_point(w,a,b) if tracking else at
	face(a,Vector2(seen.x-at.x,seen.y-at.y) if tracking else Vector2(velocity.x,velocity.y))
	if m.phase=="dash":
		Cognition.probe(w,s,a,b,m,at,Motor.point3(w,a))
		a.activity="dive" if bird and velocity.z< -1.0 else "lunge"
		if fraction>=0.0 and contact_now(w,s,a,b): resolve(w,s,a,b,m,"contact")
		elif m.age>=SKILLS.get(str(m.attack.get("program",{}).get("base","TACKLE")),SKILLS.TACKLE).dash: resolve(w,s,a,b,m,"missed")
	elif m.phase=="ready": a.activity="pull_up" if bird and velocity.z>8.0 else "fly" if bird else "crawl"
static func step_actor(w,s:Dictionary,a:Dictionary,b:Dictionary,elapsed:float=Motor.DT)->void:
	var stamp:=Time.get_ticks_usec() if w.perf_collect else 0
	var phase:String=s.rt.motors[a.uid].phase
	var move:String=s.rt.motors[a.uid].attack.get("program",{}).get("base","TACKLE") if w.perf_collect and phase=="dash" else ""
	_step_actor(w,s,a,b,elapsed)
	if w.perf_collect:
		w.perf_add("combat_actor_"+phase,stamp)
		if move!="":w.perf_add("combat_dash_"+move,stamp)
	# Body shape, altitude or visibility may change without locomotion.
	if not w.motion_grid.is_empty():
		w.SpatialMotion.grid_update(w,w.motion_grid,a)
		w.SpatialMotion.grid_update(w,w.motion_grid,b)
static func _step_actor(w,s:Dictionary,a:Dictionary,b:Dictionary,elapsed:float=Motor.DT)->void:
	if SpaceSkill.medium_step(w,s,a,b,s.rt.motors[a.uid]):return
	if s.get("water_combat",false) or (s.get("spatial_bout",false) and AirSkill.Water.submerged(a)):
		Program.Payload.Guard.expire(s,s.rt.motors[a.uid]); AirSkill.Water.step(w,s,a,b); return
	if s.get("airborne_combat",false):
		Program.Payload.Guard.expire(s,s.rt.motors[a.uid]); step_air_actor(w,s,a,b); return
	var m:Dictionary=s.rt.motors[a.uid]; var other:Dictionary=s.rt.motors[b.uid]
	Program.Payload.Guard.expire(s,m)
	m.age=int(m.age)+1
	if Motor.Jump.active(a):
		var old:=Motor.point3(w,a)
		Motor.Jump.step(w,a)
		Cognition.travelled(m,old.distance_to(Motor.point3(w,a)),Motor.point3(w,a))
		m.velocity=[0.0,0.0]
		if m.stun>0: m.stun=int(m.stun)-1
		if not Motor.Jump.active(a): m.phase="ready"; m.age=0
		return
	if m.stun>0:
		if not m.attack.is_empty(): resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		m.erase("direct_motion")
		m.stun=int(m.stun)-1; m.velocity=[0.0,0.0]
		var recoil:=Motor.unpack(m.recoil)
		if recoil.length()>0.1:
			if not Motor.move(w,a,Motor.point(a)+recoil*Motor.DT,true): recoil=Vector2.ZERO
			else: recoil=recoil.move_toward(Vector2.ZERO,maxf(24.0,recoil.length()*8.0)*Motor.DT)
		m.recoil=Motor.pack(recoil if m.stun>0 else Vector2.ZERO); a.activity="hurt" if a.hp>0 else "knockdown"
		return
	if not s.rt.ending.is_empty() or not active_actor(w,s,a): return
	if s.has("rampage") and not Profiles.biological_mobile(a):
		m.velocity=[0.0,0.0];a.activity="pupa_rest" if Profiles.stage(a,"pupa") else "rest";return
	var sleeping_cast:bool=a.status=="SLEEP" and not s.has("cave") and CopySkill.sleep_permitted(a,m,m.attack.get("program",{}).get("base",Program.selected(w,s,a).get("base","")))
	if StatusSkill.immobile(a) and not sleeping_cast:
		if not m.attack.is_empty(): resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		m.velocity=[0.0,0.0]; a.activity="sleep" if a.status=="SLEEP" else "rest"; return
	if Secondary.flinching(s,m):
		if not m.attack.is_empty(): resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		brake(w,a,m); a.activity="flinch"; return
	if Grip.holding(s,a.uid):
		brake(w,a,m); a.activity="bite"; return
	if Grip.caught(s,a.uid):
		if not m.attack.is_empty(): resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		var away:=Grip.escape_direction(w,s,a,b)
		var flee:=Motor.accelerate(a,Motor.unpack(m.velocity),away*Motor.actor_speed(w,a,2.0)*Grip.factor(s,a.uid))
		if not Motor.move(w,a,Motor.point(a)+flee*Motor.DT): flee=Vector2.ZERO
		m.velocity=Motor.pack(flee); face(a,away); a.activity="crawl"
		if m.phase=="recovery" and m.age>=SKILLS.TACKLE.recovery: m.phase="ready"; m.age=0
		return
	if s.has("predator") and s.predator!=a.uid and m.phase in ["ready","evade"]:
		var away:Vector2=(Motor.point(a)-Motor.point(b)).normalized()
		var retreat:=Motor.accelerate(a,Motor.unpack(m.velocity),away*minf(Motor.COMBAT_MAX_PX,Motor.locomotion_speed(w,a,"escape")),elapsed)
		face(a,retreat); a.activity="crawl"
		if Motor.move(w,a,Motor.point(a)+retreat*elapsed,false,true,-1.0,[],elapsed):
			m.velocity=Motor.pack(retreat)
			if Motor.point(a).distance_to(Motor.point(b))>160.0: s.rt.ending="interrupted"
			return
		m.velocity=[0.0,0.0]
		# Cornered prey may release its own learned Tackle. No forced hit.
		if arm(w,s,a,b): return
		return
	if s.has("defender") and s.defender!=a.uid:
		var away:Vector2=(Motor.point(a)-Motor.point(b)).normalized()
		var retreat:=Motor.accelerate(a,Motor.unpack(m.velocity),away*Motor.actor_speed(w,a))
		face(a,retreat); a.activity="crawl"
		if not Motor.move(w,a,Motor.point(a)+retreat*Motor.DT): retreat=Vector2.ZERO
		m.velocity=Motor.pack(retreat)
		return
	if Command.before(w,s,a,b,m): brake(w,a,m); return
	if Command.drive_direct(w,s,a,m,elapsed):return
	if m.phase=="windup":
		var program:=Program.selected(w,s,a)
		var chosen:String=program.get("base","TACKLE")
		# Ordinary autonomous limb strikes can step into the swing during
		# preparation. The paid active sweep is still stationary and exact.
		# Keep its telegraph visible; no turn or position changes after release.
		if program.get("carrier","")=="part_contact" and Program.Formation.release_tick(program)==0 and Tactics.enabled(w,s,a,m) and Cognition.visible(w,a,b):
			var from:=Motor.point(a);var delta:=Cognition.perceived_flat(w,a,b)-from
			var span:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
			var gap:=maxf(span.x,span.y)+2.0
			var want:=delta.normalized()*minf(Motor.actor_speed(w,a,1.65),maxf(0.0,delta.length()-gap)/Motor.DT)
			var v:=Motor.accelerate(a,Motor.unpack(m.velocity),want*slow(s,m)*speed_boost(s,m))
			if v.length_squared()>0.001 and Motor.move(w,a,from+v*Motor.DT):m.velocity=Motor.pack(v)
			else:m.velocity=[0.0,0.0]
			var aim:=Cognition.perceived_flat(w,a,b)-Motor.point(a)
			if aim.length_squared()>0.001:m.heading=Motor.pack(aim.normalized());face(a,aim)
		else:brake(w,a,m)
		if m.age>=windup_ticks(w,s,a,program): launch(w,s,a,m)
		return
	if m.phase=="dash":
		var move:String=m.attack.get("program",{}).get("base","TACKLE")
		if Program.spatial_shift(move):
			m.velocity=[0.0,0.0]; a.activity="guard"
			if int(m.age)>=maxi(1,int(m.attack.program.space.phase)): resolve(w,s,a,b,m,"space")
			return
		if Program.copy_move(move) or Program.transform(move):
			m.velocity=[0.0,0.0]; a.activity="guard"
			if m.age>=12: resolve(w,s,a,b,m,"transform" if Program.transform(move) else "copy")
			return
		if Program.morph(move):
			m.velocity=[0.0,0.0]; a.activity="guard"
			if m.age>=12: resolve(w,s,a,b,m,"morph")
			return
		if Program.area(move):
			if m.attack.has("area_hits"): Group.step_area(w,s,a,b,m); return
			m.velocity=[0.0,0.0]; a.activity="guard"
			var wave:=Area.sweep(w,s,a,b,m)
			if wave.reason!="": resolve(w,s,a,b,m,wave.reason,wave.proof)
			return
		if Program.sound(move):
			m.velocity=[0.0,0.0]; a.activity="call"
			if Sound.can_hear(w,a,b) and Sound.distance(w,a,b)<=float(m.age)*Sound.SPEED: resolve(w,s,a,b,m,"sound")
			elif m.age>=Sound.MAX_AGE: resolve(w,s,a,b,m,"missed")
			return
		if Program.recovery(move):
			m.velocity=[0.0,0.0]; a.activity="guard"
			if m.age>=12: resolve(w,s,a,b,m,"heal")
			return
		if Program.boost(move):
			m.velocity=[0.0,0.0]; a.activity="guard"
			if m.age>=12: resolve(w,s,a,b,m,"boost")
			return
		if Combo.count(move)>0:
			step_combo(w,s,a,b,m); return
		if Program.melee(move):
			m.velocity=[0.0,0.0]; a.activity="bite" if BodySkill.PARTS[move] in ["mouth","beak"] else "slash"
			var local_hit:=BodySkill.sweep(w,a,b,m)
			if local_hit.reason!="": resolve(w,s,a,b,m,local_hit.reason,local_hit.proof)
			if not m.attack.is_empty() and Program.Formation.world(m.attack.program) and int(m.age)>=int(m.attack.program.delivery.start):
				if s.rt.ending!="" or not Fields.detach(w,s,a,b,m):Program.Branch.finish(w,s,a,b,m,"interrupted")
			return
		if Program.barrier(move):
			m.velocity=[0.0,0.0]; a.activity="guard"
			if m.age>=60: resolve(w,s,a,b,m,"missed")
			return
		if Program.ranged(str(m.attack.get("program",{}).get("base","TACKLE"))):
			m.velocity=[0.0,0.0]; a.activity="silk_cast" if m.attack.program.base in ["ELECTROWEB","STRINGSHOT"] else "gust"
			EntityRuntime.step(w,s,a,b,m,false)
			return
		var from:=Motor.point(a); var heading:=Motor.unpack(m.heading)
		var v:=Motor.accelerate(a,Motor.unpack(m.velocity),(heading*Motor.actor_speed(w,a,SKILLS.get(move,SKILLS.TACKLE).speed_multiplier)*slow(s,m)*speed_boost(s,m)*Grip.factor(s,a.uid)).limit_length(Motor.COMBAT_MAX_PX))
		var to:=from+v*Motor.DT; var t:=Motor.contact3(a,b,Vector3(from.x,from.y,0),Vector3(to.x,to.y,0),Motor.point3(w,b)) if Motor.Jump.active(b) else Motor.contact_fraction(a,b,from,to)
		if t>=0.0: to=from.lerp(to,t)
		if not Motor.move(w,a,to,false,false): resolve(w,s,a,b,m,"blocked"); return
		Cognition.probe(w,s,a,b,m,Vector3(from.x,from.y,0),Motor.point3(w,a))
		m.velocity=Motor.pack(v)
		if t>=0.0 and contact_now(w,s,a,b): resolve(w,s,a,b,m,"missed" if SpaceSkill.phased(w,b) else "contact")
		elif m.age>=SKILLS.get(move,SKILLS.TACKLE).dash: resolve(w,s,a,b,m,"missed")
		return
	if m.phase=="recovery":
		var tactical:=Tactics.plan(w,s,a,b,m,"attack")
		if not Tactics.drive_ground(w,s,a,b,m,tactical): brake(w,a,m)
		if m.age>=SKILLS.TACKLE.recovery: m.phase="ready"; m.age=0
		return
	var ready_stamp:=Time.get_ticks_usec() if w.perf_collect else 0
	if not s.has("research_pair") and not Program.chain_active(s,a) and not a.has("skill_research") and not m.has("trainer_order"): Cognition.reacquire(w,s,a,b,m)
	if w.perf_collect:w.perf_add("combat_ready_reacquire",ready_stamp);ready_stamp=Time.get_ticks_usec()
	var decision:=Command.decision(w,s,a,b,m,Cognition.choose(w,s,a,b,m))
	if w.perf_collect:w.perf_add("combat_ready_decision",ready_stamp);ready_stamp=Time.get_ticks_usec()
	if decision!="attack": m.erase("tactical_plan"); m.erase("tactical_retry")
	if decision=="hold" or sleeping_cast and decision!="attack":
		brake(w,a,m,elapsed); return
	if s.has("competition") and decision=="attack" and m.phase=="ready" and Program.selected(w,s,a).get("base","TACKLE")=="TACKLE":
		var flank:Vector2=w.Competition.flank(w,a,b)
		if a.uid==s.ids[0] and flank.length()>0.1:
			var origin:=Motor.point(a)
			var step:=flank.limit_length(Motor.actor_speed(w,a)*Motor.DT)
			if Motor.move(w,a,origin+step):
				m.velocity=[0.0,0.0]; face(a,step); a.activity="crawl"; return
		elif a.uid!=s.ids[0] and other.phase=="ready" and Program.selected(w,s,b).get("base","TACKLE")=="TACKLE" and w.Competition.flank(w,b,a).length()>0.1:
			brake(w,a,m); return
	if decision=="attack" and m.phase=="ready":
		var tactical:=Tactics.plan(w,s,a,b,m,decision)
		if Tactics.drive_ground(w,s,a,b,m,tactical,elapsed): return
		if arm(w,s,a,b): return
	if sleeping_cast:brake(w,a,m,elapsed);return
	if w.perf_collect:w.perf_add("combat_ready_tactics",ready_stamp);ready_stamp=Time.get_ticks_usec()
	var tracked:bool=Cognition.visible(w,a,b)
	var want:=desired(w,a,b,m,other,tracked if w.get_meta("exact_combat_sense_reuse",true) else null)
	if decision=="attack" and not Program.native_offensive(w,s,a) and not a.has("skill_research") and not Program.chain_active(s,a) and not Command.move_pending(s,a):
		want=(Motor.point(a)-Motor.point(b)).normalized()*Motor.actor_speed(w,a)
	if group_continues(s) and decision=="attack" and m.phase=="ready" and Program.selected(w,s,a).get("carrier","body_contact")=="body_contact" and not Group.clear_contact(w,a,b):
		want=Group.flank_velocity(w,a,b,want)
	if decision=="withdraw": want=(Motor.point(a)-Motor.point(b)).normalized()*Motor.actor_speed(w,a,2.0)
	if decision=="evade":
		var dir:=Cognition.direction(w,s,a,b,m)
		want=Vector2(dir.x,dir.y)*Cognition.speed(w,a,false)
	var v:=Motor.accelerate(a,Motor.unpack(m.velocity),(want*slow(s,m)*speed_boost(s,m)).limit_length(Motor.COMBAT_MAX_PX),elapsed)
	face(a,v); a.activity="crawl" if v.length()>0.1 else "game_ready"
	var origin:=Motor.point(a)
	if not Motor.move(w,a,origin+v*elapsed,false,true,-1.0,[],elapsed):
		v=Vector2.ZERO
		if decision=="attack" and m.phase=="ready" and want.length_squared()>0.01 and not a.has("skill_research") and not Program.chain_active(s,a):
			var flank:=Group.flank_velocity(w,a,b,want)
			if flank.length_squared()>0.01 and Motor.move(w,a,origin+flank.limit_length(Motor.COMBAT_MAX_PX)*elapsed,false,true,-1.0,[],elapsed): v=flank; face(a,Motor.point(b)-Motor.point(a)); a.activity="crawl"
	if decision=="attack" and tracked and not Program.chain_active(s,a) and not a.has("skill_research"):
		face(a,Cognition.perceived_flat(w,a,b)-Motor.point(a))
	Cognition.travelled(m,origin.distance_to(Motor.point(a)),Motor.point3(w,a))
	m.velocity=Motor.pack(v)
	if w.perf_collect:w.perf_add("combat_ready_motion",ready_stamp)
static func shield_active(m:Dictionary)->bool:
	var move:String=m.get("attack",{}).get("program",{}).get("base","")
	return m.get("phase")=="dash" and Program.barrier(move) and int(m.age)<60 and Stamina.valid_cost(m.attack,move)
static func slow(s:Dictionary,m:Dictionary)->float:
	return 0.55 if int(m.get("net_until",0))>int(s.rt.ticks) or Secondary.trapped(s,m) else 1.0
static func speed_boost(s:Dictionary,m:Dictionary)->float:
	return Boost.modified(100.0,Boost.stage(s,m,"SPEED")+Sound.stage(s,m,"SPEED")+Secondary.stage(s,m,"SPEED"))/100.0
static func finish_pending(w,s:Dictionary)->void:
	if s.phase!="realtime": return
	Fields.step(w,s,true)
	for uid in s.ids:
		var other:String=Group.opponent(s,uid)
		var m:Dictionary=s.rt.motors[uid]
		if not m.attack.is_empty(): resolve(w,s,w.animals[uid],w.animals[other],m,"interrupted")
		if w.animals[uid].alive: w.animals[uid].activity="rest" if w.animals[uid].hp>0 else "knockdown"
	for uid in s.ids:
		w.animals[uid].erase("battle_transform");w.animals[uid].erase("battle_trait")
## No attacks are simulated approximately. Only an unseen, autonomous pair
## with no active threat, status, field or command may wait for a 10Hz
## ready-phase decision. The session and stamina clocks remain authoritative.
static func ready_lod_steps(w,s:Dictionary,a:Dictionary,b:Dictionary)->int:
	var r:Dictionary=s.rt
	var eligible:bool=int(w.get_meta("lod_motion_stride",1))==6 and w.expanded_formal_kanto and r.ending=="" and not s.get("group",false) and not s.get("spatial_bout",false) and not s.get("airborne_combat",false) and not s.get("water_combat",false) and not s.has("cave") and not s.has("competition") and not s.has("defender") and not s.has("rampage") and not s.has("research_pair") and r.get("fields",{}).is_empty() and r.get("conditions",{}).is_empty() and not r.has("grip") and w.world_fields.is_empty() and w.field_runners.is_empty() and w.rampage_ids.is_empty()
	if eligible:
		var focus:Vector2i=w.get_meta("lod_motion_focus",Vector2i(-1,-1));var radius:int=int(w.get_meta("lod_motion_radius",32))
		for actor in [a,b]:
			var m:Dictionary=r.motors[actor.uid];var p:Vector2i=w.pos(actor.cell)
			if actor.get("custody","wild")!="wild" or actor.has("skill_research") or actor.has("underground") or actor.has("rt_air") or actor.has("rt_space") or actor.status!="NONE" and actor.status!="" or m.phase!="ready" or int(m.stun)>0 or not m.attack.is_empty() or Cognition.live(s,m) or not m.get("auditory",{}).is_empty() or m.has("trainer_order") or m.has("guard_field") or m.has("net_until") or m.has("sound_debuff") or Secondary.live(s,m) or Boost.active(s,m) or not active_actor(w,s,actor) or Motor.Jump.active(actor):eligible=false;break
			if w.inside(focus) and maxi(absi(p.x-focus.x),absi(p.y-focus.y))<=radius:eligible=false;break
			if w.inside(w.player_obstacle) and w.distance(p,w.player_obstacle)<=12:eligible=false;break
	if not eligible:r.erase("lod_ready_wait");return 1
	var n:int=int(r.get("lod_ready_wait",0))+1
	var cadence:=12 if w.get_meta("local_cohort_policy",false) else 6
	if n<cadence:
		r.lod_ready_wait=n
		for uid in s.ids:r.motors[uid].age=int(r.motors[uid].age)+1
		return 0
	r.erase("lod_ready_wait");return n

static func fixed_step(w,clock_ids:Variant=null)->bool:
	var stamp:=Time.get_ticks_usec() if w.perf_collect else 0
	Group.reconcile(w)
	if w.perf_collect:w.perf_add("combat_reconcile",stamp)
	var changed:=false; var ids:Array=w.duels.keys(); ids.sort()
	var live:Dictionary={}
	for id in ids:
		if w.duels[id].phase=="realtime": live.merge(w.duels[id].rt.motors)
	if clock_ids is Array:
		for uid in clock_ids:
			if w.animals.has(uid) and not w.animals[uid].has("containment"):
				var motor:Dictionary=live.get(uid,{})
				Stamina.step(w.animals[uid],str(motor.get("phase","")),int(motor.get("stun",0))>0)
	else:
		for a in w.animals.values():
			if a.has("containment") or not a.has("skill_clock"): continue
			var motor:Dictionary=live.get(a.uid,{})
			Stamina.step(a,str(motor.get("phase","")),int(motor.get("stun",0))>0)
	for id in ids:
		var s:Dictionary=w.duels[id]
		if s.phase!="realtime": continue
		var before:int=s.turn; s.rt.ticks=int(s.rt.ticks)+1
		if s.rt.ending=="":
			Secondary.step_traps(w,s)
			Program.EnvironmentSkill.step(w,s)
		if s.get("group",false):
			w.motion_grid.clear()
			changed=Group.step(w,s) or changed
			continue
		Grip.update(w,s)
		var a:Dictionary=w.animals[s.ids[0]]; var b:Dictionary=w.animals[s.ids[1]]
		# Both observers sample the same pre-movement frame. Old saves have
		# no intent stamp; reconstruct only the currently live cue once.
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]
			if m.phase in ["windup","dash"] and not m.has("intent_tick"): m.intent_tick=maxi(0,int(s.rt.ticks)-int(m.age))
		if s.rt.ending=="":
			stamp=Time.get_ticks_usec() if w.perf_collect else 0
			Cognition.observe(w,s,a,b); Cognition.observe(w,s,b,a)
			if w.perf_collect:w.perf_add("combat_observe",stamp)
		if s.rt.ending=="" and (not active_actor(w,s,a) or not active_actor(w,s,b)): s.rt.ending="knockout" if a.hp==0 or b.hp==0 else "interrupted"
		if s.rt.ending=="" and s.has("predator") and w.Birds.unsafe_contact(w,a if a.uid==s.predator else b,b if a.uid==s.predator else a):s.rt.ending="interrupted"
		if s.rt.ending=="" and s.has("rampage") and s.rt.ticks>=120 and s.rt.motors.values().all(func(m):return m.attack.is_empty() and m.phase!="windup") and s.rt.get("fields",{}).is_empty():
			var aggressor:Dictionary=w.animals[s.rampage]
			if aggressor.energy<25 or not native_ready(aggressor): s.rt.ending="interrupted"
		if s.rt.ending=="" and ordinary_limit(s): s.rt.ending="round_limit" if s.turn>0 else "interrupted"
		field_end(w,s)
		if s.has("defender") and s.rt.ending=="" and s.turn>=1 and s.rt.motors[s.defender].phase=="ready": s.rt.ending="round_limit"
		var ready_steps:=ready_lod_steps(w,s,a,b)
		if ready_steps==0:continue
		var elapsed:=Motor.DT*ready_steps
		var order:int=int(s.rt.ticks/ready_steps)%2 if ready_steps>1 else int(s.rt.ticks)%2
		if order==0: step_actor(w,s,a,b,elapsed); step_actor(w,s,b,a,elapsed if s.rt.motors[b.uid].phase=="ready" else Motor.DT)
		else: step_actor(w,s,b,a,elapsed); step_actor(w,s,a,b,elapsed if s.rt.motors[a.uid].phase=="ready" else Motor.DT)
		if not s.rt.get("fields",{}).is_empty(): w.motion_grid.clear()
		stamp=Time.get_ticks_usec() if w.perf_collect else 0
		Fields.step(w,s)
		if w.perf_collect:w.perf_add("combat_fields",stamp)
		Grip.update(w,s)
		if s.rt.ending!="" and s.rt.motors[a.uid].stun==0 and s.rt.motors[b.uid].stun==0:
			w.Combat.finish(w,id,s.rt.ending); changed=true
		changed=changed or before!=s.turn
	# Coalesced fields may affect actors outside the current pair.
	if not w.coherent_queue.is_empty(): w.motion_grid.clear()
	return EntityRuntime.Dynamic.flush(w) or changed
static func hit_authorized(w,s:Dictionary,a:Dictionary,b:Dictionary,context:Dictionary)->bool:
	if s.get("group",false) and not Group.can_strike(s,a.uid,b.uid,s.rt.motors.get(a.uid,{})): return false
	if s.phase!="realtime" or not Program.FORMS.has(context.get("move")) or not context.get("rt") is Dictionary or int(context.get("turn",-1))!=int(s.turn) or (not context.rt.has("combo_strike") and not context.rt.get("area_strike",false) and not context.rt.get("branch_partial",false) and int(s.get("hit_turn",-1))>=int(s.turn)): return false
	var permit:Dictionary=s.rt.get("contact",{}); var m:Dictionary=s.rt.motors.get(a.uid,{})
	if context.rt.get("detached",false)!=m.get("attack",{}).get("detached",false): return false
	if context.rt.get("detached",false):
		var f:Dictionary=s.rt.get("fields",{}).get(str(int(m.attack.id)),{})
		if f.get("owner")!=a.uid or not is_same(f.get("attack"),m.attack) or context.rt.source!=m.attack.origin.slice(0,2): return false
	if context.rt.get("branch_partial",false):
		var c:=Program.Branch.contact(context.rt)
		if not m.get("attack",{}).has("branch_rows") or not Program.Delivery.valid_contact(m.attack.program,c): return false
		var idx:=Program.Delivery.contact_index(m.attack.program,c); var bi:=int(c.get("branch",0))
		if (not Program.Delivery.active(m.attack.program) and not int(m.attack.get("spent_children",0))&(1<<bi)) or Program.Branch.seen(m.attack.branch_rows,idx): return false
		if Program.Delivery.active(m.attack.program) and Program.Delivery.age(c)!=int(m.age)-int(m.attack.program.get("delay",0)): return false
	if context.rt.has("combo_strike"):
		var strike:Dictionary=context.rt.combo_strike
		if not m.get("attack",{}).has("combo_hits") or not Combo.valid_strike(str(context.move),strike) or strike.count!=Combo.actual(str(context.move),m.attack) or Combo.seen(m.attack.combo_hits,int(strike.index)) or int(strike.index)!=Combo.index(int(m.age),str(context.move)) or Combo.local_age(int(m.age),str(context.move))>(Carrier.MAX_AGE if Combo.ranged(str(context.move)) else BodySkill.ACTIVE): return false
	if context.rt.get("area_strike",false):
		if not s.get("group",false) or not Program.area(str(context.move)) or not m.get("attack",{}).has("area_hits") or b.uid not in s.ids or m.attack.area_hits.any(func(row):return row.target==b.uid) or b.uid not in m.attack.area_seen: return false
	return permit.get("attacker")==a.uid and permit.get("target")==b.uid and permit.get("turn")==s.turn and permit.get("proof")==context.rt and m.get("phase")=="dash" and not m.get("attack",{}).is_empty() and m.attack.id==permit.attack and int(context.get("hp_before",-1))==int(b.hp) and context.move==m.attack.get("program",{}).get("base","TACKLE") and skill_contact(w,s,a,b,m,context.rt)
static func valid(w,s:Dictionary,actors:Dictionary)->bool:
	var r:Variant=s.get("rt")
	if not r is Dictionary or r.get("resource")!="stamina-v1" or r.has("contact") or not r.get("motors") is Dictionary or r.motors.size()!=s.ids.size() or r.get("ending") not in ["","knockout","interrupted","round_limit"]: return false
	if r.has("lod_ready_wait") and (not w.Combat.integral(r.lod_ready_wait) or int(r.lod_ready_wait)<1 or int(r.lod_ready_wait)>11):return false
	for n in [r.get("ticks"),r.get("launched")]:
		if not w.Combat.integral(n) or n<0: return false
	if r.ticks>(MAX_RECORD_TICKS if open_fight(s) else MAX_TICKS+60) or r.launched>(MAX_RECORD_ATTACKS if open_fight(s) else MAX_LAUNCHES) or s.turn>r.launched: return false
	if r.has("engagement"):
		var e:Variant=r.engagement
		if not open_fight(s) or not e is Dictionary or e.size()!=4 or not Vitals.bounded(e.get("distance"),-1.0,Cognition.PERCEPTION_RANGE): return false
		for key in ["contact","progress","launched"]:
			if not w.Combat.integral(e.get(key)) or e[key]<0 or e[key]>(r.launched if key=="launched" else r.ticks): return false
	if r.has("isolation"):
		if not group_continues(s) or not r.isolation is Dictionary: return false
		for uid in r.isolation:
			if uid not in s.ids or not w.Combat.integral(r.isolation[uid]) or r.isolation[uid]<0 or r.isolation[uid]>r.ticks: return false
	if r.has("retired"):
		if not group_continues(s) or not r.retired is Dictionary: return false
		for uid in r.retired:
			if uid not in s.ids or r.retired[uid] not in ["knockout","exhausted","withdrawn"] or (r.retired[uid]=="knockout" and actors[uid].hp>0): return false
	if s.has("defender") and (r.launched>1 or s.defender not in s.ids): return false
	if r.has("grip") and (bool(s.get("airborne_combat",false))!=r.grip.has("source_z") or not Grip.valid(r.grip,int(r.ticks),s.ids)): return false
	var pending:=0; var used:Dictionary={}
	for uid in s.ids:
		if not actors.has(uid) or not r.motors.has(uid): return false
		var a:Dictionary=actors[uid]; var m:Variant=r.motors[uid]
		if a.has("underground")!=s.has("cave") or (s.has("cave") and a.underground.cave!=s.cave): return false
		if not Profiles.get_profile(a).get("mobile",false) or a.is_egg or not a.alive or a.attached!="" or (a.get("space_airborne",false) and not s.get("airborne_combat",false)) or (a.hp<=0 and r.ending!="knockout" and not (group_continues(s) and r.get("retired",{}).get(uid)=="knockout")) or not a.has("skill_clock") or not Stamina.valid(a): return false
		if not m is Dictionary or m.get("phase") not in ["ready","windup","dash","recovery","evade"] or not m.get("attack") is Dictionary: return false
		if s.get("group",false):
			if m.get("opponent") not in s.ids or (not Group.opposing(s,uid,m.opponent) and (not Group.redirect_shape(s,uid,m.get("redirect")) or m.redirect.target!=m.opponent or m.redirect.tick>r.ticks)): return false
		elif m.has("opponent"): return false
		if m.has("item_choice") and (not Items.valid_lock(w,m.item_choice,int(r.launched)) or m.item_choice.item!=a.held_item):return false
		if m.has("unburden") and (m.unburden!=true or a.held_item!=""):return false
		if m.has("flash_fire") and m.flash_fire!=true:return false
		if m.has("gas_entry_pending") and (m.gas_entry_pending not in Program.AbilityEffects.ENTRY_ABILITIES or m.gas_entry_pending!=TransformSkill.raw_ability(a) or TransformSkill.gas_source(s,actors)==""):return false
		if not Command.valid(w,s,a,m) or not Cognition.valid_threat(m,int(r.ticks)) or not Tactics.valid(s,m): return false
		if not Secondary.valid_motor(s,m): return false
		if not Program.Partner.valid_tactics(s,m):return false
		if m.has("intent_program"):
			if not m.intent_program is String or m.intent_program!="" and not Program.research_intent(a,m.intent_program) and m.intent_program!=Program.recipe_key(m.get("copied",{}).get("recipe",{})) and not a.get("battle_transform",{}).get("recipes",[]).any(func(r):return Program.recipe_key(r)==m.intent_program) and not Program.native_intent(w,a,m.intent_program): return false
		if m.has("cooldown"): return false
		if s.get("airborne_combat",false):
			if not Motor.valid_triple(m.get("air_velocity"),Motor.COMBAT_MAX_PX) or Motor.unpack3(m.air_velocity).length()>Motor.COMBAT_MAX_PX+0.001 or not Motor.valid_triple(m.get("air_heading"),1.0) or Motor.unpack3(m.air_heading).length()>1.001: return false
			if m.phase in ["windup","dash"] and absf(Motor.unpack3(m.air_heading).length()-1.0)>0.001: return false
		elif m.has("air_velocity") or m.has("air_heading"): return false
		for n in [m.get("age"),m.get("stun")]:
			if not w.Combat.integral(n) or n<0 or n>(MAX_RECORD_TICKS if open_fight(s) else MAX_TICKS+60): return false
		if not Motor.valid_pair(m.get("velocity"),Motor.COMBAT_MAX_PX) or Motor.unpack(m.velocity).length()>Motor.COMBAT_MAX_PX+0.001 or not Motor.valid_pair(m.get("recoil"),Motor.COMBAT_MAX_PX) or Motor.unpack(m.recoil).length()>Motor.COMBAT_MAX_PX+0.001 or not Motor.valid_pair(m.get("heading"),1.0) or Motor.unpack(m.heading).length()>1.001: return false
		if m.has("net_material") and (not m.has("net_until") or m.net_material not in ["silk","energy"]): return false
		if m.has("net_until") and (not Stamina.integer(m.net_until) or m.net_until<0 or m.net_until>r.ticks+Carrier.SLOW_TICKS): return false
		if m.has("body_boost") and not Boost.valid(m.body_boost,int(r.ticks)): return false
		if m.has("guard_field") and (not Program.Payload.Guard.valid_state(m.guard_field) or m.guard_field.tick>r.ticks): return false
		if m.has("sound_debuff") and not Sound.valid(m.sound_debuff,int(r.ticks)): return false
		if m.has("grip_escape_until") and (not Stamina.integer(m.grip_escape_until) or m.grip_escape_until<1 or m.grip_escape_until>r.ticks+30): return false
		if m.stun>18 or (m.phase in ["windup","dash"] and absf(Motor.unpack(m.heading).length()-1.0)>0.001): return false
		if m.phase=="dash":
			var p:Dictionary=m.attack
			if p.has("item_gem"):
				var gem:Variant=p.item_gem
				if not gem is Dictionary or gem.size()!=2 or not gem.get("item") is String or Items.Use.held_rule(gem.item).get("damage_charge",{}).get("role")!="source" or not Stamina.integer(gem.get("hit")) or gem.hit<1:return false
			for n in [p.get("id"),p.get("start")]:
				if not w.Combat.integral(n) or n<0: return false
			if p.has("detached") or p.id<1 or p.id>r.launched or used.has(p.id) or p.start>r.ticks or not Stamina.valid_cost(p,str(p.get("program",{}).get("base","TACKLE"))) or not Stamina.proof_control(a,p) or Stamina.units(a)>int(p.stamina_after): return false
			if p.has("chain") and not Program.chain_pending_valid(a,p): return false
			var body_vm:bool=Program.melee(str(p.get("program",{}).get("base",""))) and Program.VM.reactive(p.get("program",{}).get("vm",[]))
			if p.has("body_trace")!=(body_vm and int(m.age)>0): return false
			if p.has("body_trace") and not BodySkill.valid_trace(p.body_trace,int(m.age),s.get("airborne_combat",false),p.program.get("vm",[])): return false
			if p.get("body_trace",{}).has("locks") and (not s.get("group",false) or not p.body_trace.locks.all(func(uid):return uid in s.ids and Group.opposing(s,a.uid,uid))):return false
			if p.has("origin") and not Motor.valid_triple(p.origin,Coordinates.MAX_COORD): return false
			if Program.spatial_shift(str(p.get("program",{}).get("base",""))) and (not p.has("origin") or int(m.age)!=int(r.ticks)-int(p.start) or int(m.age)>=maxi(1,int(p.program.space.phase)) or Motor.point3(w,a).distance_to(Motor.unpack3(p.origin))>0.002 or not SpaceSkill.ready(w,s,a,p.program)): return false
			if Program.ranged(str(p.get("program",{}).get("base","TACKLE"))) and not Combo.ranged(str(p.program.base)) and (not p.has("origin") or not (Compound.valid_pending(p,int(m.age),s.get("airborne_combat",false),m.air_heading if s.get("airborne_combat",false) else m.heading) if p.program.carrier=="compound" else AirSkill.valid_pending(p,int(m.age),s,uid) if s.get("airborne_combat",false) else Carrier.valid_pending(p,int(m.age),s,uid)) or (not s.get("spatial_bout",false) and Motor.point3(w,a).distance_to(Motor.unpack3(p.origin))>0.01)): return false
			if Program.barrier(str(p.get("program",{}).get("base",""))) and m.age>60: return false
			var move:String=p.get("program",{}).get("base","TACKLE")
			if not Program.venue_permits(s,move): return false
			if Program.Capability.internal(move) and not Program.knows(w,a,p.get("program",{})): return false
			if not Program.composite_venue_permits(s,p.get("program",{})) or not Program.composite_intent(w,s,a,p.get("program",{})): return false
			if p.has("branch_rows")!=p.get("program",{}).get("multi",false): return false
			if p.has("branch_rows") and not Program.Branch.valid_rows(p.program,p.branch_rows,int(p.get("spent_children",0))): return false
			if s.get("group",false) and Program.area(move):
				if not Group.rows_valid(p.get("area_hits"),s.ids) or not p.get("area_seen") is Array or p.area_seen.size()>s.ids.size()-1: return false
				var seen:Dictionary={}
				for target in p.area_seen:
					if target not in s.ids or target==uid or seen.has(target): return false
					seen[target]=true
				for row in p.area_hits:
					if not seen.has(row.target): return false
			elif p.has("area_hits") or p.has("area_seen"): return false
			if (Program.melee(move) or Program.boost(move) or Program.recovery(move) or Program.sound(move) or Program.area(move) or Program.morph(move) or Program.copy_move(move) or Program.transform(move)) and (m.age>(Combo.actual(move,p)*Combo.interval(move) if Combo.count(move)>0 else Sound.MAX_AGE if Program.sound(move) else Area.MAX_AGE if Program.area(move) else Program.Formation.life(p.get("program",{}))) or not p.has("origin") or Motor.point3(w,a).distance_to(Motor.unpack3(p.origin))>0.01): return false
			if Combo.count(move)>0:
				var n:=Combo.actual(move,p)
				if not Combo.valid_count(move,n) or not Combo.valid_rows(move,p.get("combo_hits"),n) or p.has("combo_count")!=Combo.variable(move) or int(m.age)>n*Combo.interval(move):return false
				if Combo.ranged(move) and (not p.has("origin") or Motor.point3(w,a).distance_to(Motor.unpack3(p.origin))>0.01):return false
			if Counter.RULES.has(move) and not Counter.valid_claim(p.get("counter"),int(p.start)): return false
			if p.has("native_origin") and (p.native_origin!=true or not p.has("program") or not Program.native_valid(w,p.program) or not Program.native_intent(w,a,Program.recipe_key(p.program))): return false
			if p.has("program") and (not Program.valid_program(p.program) or (not p.get("native_origin",false) and not Program.research_intent(a,Program.recipe_key(p.program)) and (not p.has("copy_origin") or p.copy_origin!=m.get("copied",{}) or not Program.same_recipe(p.copy_origin.get("recipe",{}),p.program)) and (not p.has("transform_origin") or p.transform_origin!=a.get("battle_transform",{}) or not p.transform_origin.get("recipes",[]).any(func(r):return Program.same_recipe(r,p.program))))): return false
			if p.has("avoid_probe"):
				var foe_id:String=Group.opponent(s,uid)
				if not valid_probe(p.avoid_probe,a,actors[foe_id],int(r.ticks)): return false
			used[p.id]=true; pending+=1
		elif not m.attack.is_empty(): return false
	var fields:=Fields.valid(w,s,actors,used)
	return fields>=0 and int(r.launched)==int(s.turn)+pending+fields
static func valid_probe(p:Variant,a:Dictionary,b:Dictionary,ticks:int)->bool:
	if not p is Dictionary or not Stamina.integer(p.get("tick")) or p.tick<1 or p.tick>ticks: return false
	for key in ["from","to","before","target","paid_end"]:
		if not Motor.valid_triple(p.get(key),Coordinates.MAX_COORD): return false
	var from:=Motor.unpack3(p.from); var to:=Motor.unpack3(p.to)
	var before:=Motor.unpack3(p.before); var paid_end:=Motor.unpack3(p.paid_end)
	return Vitals.bounded(p.get("travel"),1.0,12000) and before.distance_to(paid_end)>1.0 and before.distance_to(paid_end)<=float(p.travel)+0.02 and from.distance_to(to)<=Motor.COMBAT_MAX_PX*Motor.DT+0.001 and Motor.contact3(a,b,from,to,before)>=0.0 and Motor.contact3(a,b,from,to,paid_end)<0.0 and Motor.contact3(a,b,from,to,Motor.unpack3(p.target))<0.0
static func valid_proof(w,d:Dictionary,a:Dictionary,b:Dictionary,damage_hit:bool)->bool:
	var r:Variant=d.get("rt")
	if not r is Dictionary or not w.Combat.integral(r.get("tick")) or not w.Combat.integral(r.get("attack")) or r.tick<1 or r.tick>MAX_RECORD_TICKS or r.attack<1 or r.attack>MAX_RECORD_ATTACKS or r.get("reason") not in ["contact","blocked","missed","interrupted","intercept","guard_blocked","boost","heal","combo","sound","morph","area_multi","copy","transform","branch_multi","space","observe"]: return false
	if r.has("critical") and (r.critical!=true or r.reason!="contact"):return false
	if not Motor.valid_pair(r.get("source"),maxf(w.map_width,w.map_height)*32.0) or not Motor.valid_pair(r.get("target"),maxf(w.map_width,w.map_height)*32.0): return false
	var source:=Motor.unpack(r.source); var target:=Motor.unpack(r.target)
	if d.move in SpaceSkill.MEDIUM_MOVES and (not SpaceSkill.valid_medium(r.get("medium"),d.move) or damage_hit and not r.medium.completed):return false
	if r.reason=="observe":
		var p:Dictionary=d.get("program",{})
		return not damage_hit and not d.has("attacker") and d.get("damage",0)==0 and d.hp_before==d.hp_after and Program.valid_program(p) and p.get("base")==d.move and p.has("observe") and (not Program.Capability.internal(str(d.move)) or Program.Capability.permits_profile(Program.Energy.receipt_profile(w,a),p)) and Program.Payload.profile_rows_valid(Program.Energy.receipt_profile(w,a),p) and w.Birds.Life.Perception.emission_valid(p,r) and Program.Payload.valid(w,d,[],false,a) and not r.has("carrier") and not r.has("air_contact") and not r.has("body") and not r.has("recoil") and w.pos(d.from)==Vector2i(roundi(source.x/32.0),roundi(source.y/32.0)) and w.pos(d.to)==Vector2i(roundi(target.x/32.0),roundi(target.y/32.0))
	if r.has("emission") or (d.get("program",{}).has("observe") and r.reason not in ["missed","interrupted"]):return false
	if Program.Capability.internal(str(d.move)) and (not d.get("program") is Dictionary or not Program.Capability.permits_profile(Program.Capability.profile_for(a,w) if d.move==Program.Capability.MORPH else Program.Energy.receipt_profile(w,a),d.program)): return false
	if r.has("observed") and not r.observed is bool: return false
	if d.get("effect")=="status" and not Program.has_payload(d.get("program",{})) and (not r.has("status_effect") or d.move not in StatusSkill.CONTACT): return false
	if r.has("magic_coat") and not Program.EnvironmentSkill.valid_reflection(d):return false
	if d.move in StatusSkill.CONTACT and r.reason=="contact" and not r.has("status_effect") and not Program.has_payload(d.get("program",{})): return false
	var target_types:Array=w.individual.catalog.get_record("species",str(d.get("target_body_species",d.body_species))).get("types",[])
	if not Program.Branch.valid_proof(d) or not valid_ohko(d): return false
	if r.has("sleep_cast")!=(Program.Registry.ACTION_RULES.get(d.move)=="asleep") or r.has("sleep_cast") and r.sleep_cast!=true:return false
	if r.has("release_stages")!=(Program.Registry.ACTION_RULES.get(d.move) in ["charge_defense","charge_special"]) or r.has("release_stages") and (not r.release_stages is Dictionary or r.release_stages.size()!=1 or not Secondary.valid_delta(r.release_stages.get("defense" if d.move=="SKULLBASH" else "special_attack"),1)):return false
	if r.has("natural_gift")!=(d.move=="NATURALGIFT") or r.has("natural_gift") and not Items.valid_gift(r.natural_gift):return false
	if r.has("fling")!=(d.move=="FLING") or r.has("fling") and not Items.valid_fling(w,r.fling):return false
	var compound:bool=d.get("program",{}).get("carrier")=="compound"
	if r.has("payload_budget"):
		if compound:
			var spatial:bool=r.has("source_z")
			if not Compound.valid_contact(a,b,d.program,r.get("air_contact" if spatial else "carrier"),Vector3(source.x,source.y,float(r.source_z)) if spatial else source,Vector3(target.x,target.y,float(r.target_z)) if spatial else target): return false
		elif r.has("source_z"):
			if not r.has("target_z") or r.has("carrier") or not AirSkill.valid(a,b,d.move,Vector3(source.x,source.y,float(r.source_z)),Vector3(target.x,target.y,float(r.target_z)),r.get("air_contact"),d.program): return false
		elif Program.melee(str(d.move)):
			if r.has("air_contact") or r.has("carrier") or not BodySkill.valid_contact(a,b,str(d.move),source,target,r.get("body"),d.get("program",{})): return false
		elif r.has("air_contact") or not Carrier.valid_contact(b,r.get("carrier"),target) or not Carrier.branch_matches(r.carrier,d.program): return false
	if Program.has_payload(d.get("program",{})) and not Program.Payload.profile_rows_valid(Program.Energy.receipt_profile(w,a),d.program): return false
	if not Program.Payload.valid(w,d,target_types,damage_hit,a): return false
	if r.has("secondary") and not Secondary.valid_action(d):return false
	if r.get("secondary",{}).get("kind")=="spite" and r.secondary.has("pp"):
		if r.secondary.pp!=w.individual.catalog.get_record("moves",r.secondary.prior).get("total_pp",0):return false
	if d.has("target") and d.get("damage",0)>0 and Secondary.on_user(d.move) and not r.has("secondary"):return false
	if Secondary.DEBUFFS.has(d.move) and r.reason=="contact" and not r.has("secondary"):return false
	if r.has("evade"):
		var e:Variant=r.evade
		if not e is Dictionary or damage_hit or r.reason!="missed" or not r.get("observed",false) or not Stamina.integer(e.get("tick")) or e.tick>r.tick or e.tick<1 or not Vitals.bounded(e.get("travel"),1.0,12000): return false
		if not valid_probe(e.get("sweep"),a,b,int(r.tick)) or e.sweep.tick<e.tick or not Motor.valid_triple(e.get("after"),Coordinates.MAX_COORD): return false
		var after:=Vector3(target.x,target.y,float(r.get("target_z",r.get("ground_target_z",0))))
		var before:=Motor.unpack3(e.sweep.before)
		var jump_sweep:bool=float(e.sweep.paid_end[2])>float(e.sweep.before[2])+1.0 and float(e.sweep.before[2])==0.0 and (not r.has("source_z") or r.get("spatial_bout",false))
		if after.distance_to(Motor.unpack3(e.after))>0.001 or (not jump_sweep and before.distance_to(after)<=1.0) or float(e.travel)+0.01<float(e.sweep.travel): return false
	if w.pos(d.from)!=Vector2i(roundi(source.x/32.0),roundi(source.y/32.0)) or w.pos(d.to)!=Vector2i(roundi(target.x/32.0),roundi(target.y/32.0)): return false
	if r.has("ground_target_z"):
		if r.has("source_z") or r.has("target_z") or not Vitals.bounded(r.ground_target_z,0.000001,Motor.Jump.MAX_HEIGHT) or not Motor.Jump.capable(b): return false
		if damage_hit and not (Program.ranged(str(d.move)) or Program.melee(str(d.move)) or Program.area(str(d.move)) or compound) and not Motor.touching3(a,b,Vector3(source.x,source.y,0),Vector3(target.x,target.y,float(r.ground_target_z))): return false
	if r.has("source_z") or r.has("target_z"):
		var water:bool=r.get("water_combat",false)==true
		var mixed:bool=r.get("spatial_bout",false)==true
		if r.has("spatial_bout") and (not mixed or not r.spatial_bout is bool or water): return false
		if r.has("water_combat") and (not water or not r.water_combat is bool): return false
		for z in [r.get("source_z"),r.get("target_z")]:
			if not (z is int or z is float) or not is_finite(float(z)) or (z>=0 if water else (z<0.0 and not mixed) or z>244.0): return false
		if water:
			if r.source_z< -Profiles.dive_depth(a) or r.target_z< -Profiles.dive_depth(b): return false
		elif mixed:
			if r.source_z< -Profiles.dive_depth(a) and not SpaceSkill.valid_medium_side(r.get("medium_source"),r.source_z) or r.target_z< -Profiles.dive_depth(b) and not SpaceSkill.valid_medium_side(r.get("medium_target"),r.target_z): return false
			if r.source_z>0 and not Profiles.flies(a) and ((not Motor.Jump.capable(a) and not r.has("magnet_source")) or r.source_z>Motor.Jump.MAX_HEIGHT): return false
			if r.target_z>0 and not Profiles.flies(b) and ((not Motor.Jump.capable(b) and not r.has("magnet_target")) or r.target_z>Motor.Jump.MAX_HEIGHT): return false
		elif not Profiles.flies(a) and r.source_z!=0.0 or not Profiles.flies(b) and r.target_z!=0.0: return false
		if not Program.venue_permits({"airborne_combat":true,"water_combat":water,"spatial_bout":mixed},str(d.move)): return false
		if damage_hit and not (Program.ranged(str(d.move)) or Program.melee(str(d.move))) and (r.reason!="contact" or not Motor.touching3(a,b,Vector3(source.x,source.y,r.source_z),Vector3(target.x,target.y,r.target_z))): return false
	elif r.has("air_contact"): return false
	if Combo.count(str(d.move))>0:
		if damage_hit and (not Combo.valid_strike(d.move,r.get("combo_strike")) or r.reason!="contact"):return false
		if not damage_hit and (not Combo.valid_count(d.move,r.get("combo_count",Combo.count(d.move))) or not Combo.valid_rows(d.move,r.get("combo_hits"),int(r.get("combo_count",Combo.count(d.move)))) or r.reason not in ["combo","missed","interrupted","blocked","guard_blocked"]):return false
	if Counter.RULES.has(d.move):
		if not r.get("counter") is Dictionary or (d.has("target") and r.counter.source!=d.target):return false
		if damage_hit and int(d.get("amount",d.get("damage",0)))>Counter.multiplier(d.move)*int(r.counter.get("amount",0)):return false
	if Program.transform(str(d.move)):
		if damage_hit or r.reason not in ["transform","missed","interrupted"] or r.has("recoil"): return false
		if r.reason=="transform" and (d.get("effect")!="transform" or not TransformSkill.valid(w,r.get("transform")) or r.transform.source!=d.target or r.transform.attack!=r.attack or r.transform.tick!=r.tick): return false
		if r.reason!="transform" and r.has("transform"): return false
	elif Program.spatial_shift(str(d.move)):
		if damage_hit or r.reason not in ["space","missed","interrupted"] or r.has("recoil") or r.has("space")!=(r.reason=="space"): return false
		if r.reason=="space" and (d.effect!="space" or not Program.valid_program(d.get("program")) or not SpaceSkill.valid_proof(w,d.program,r.space,source)): return false
	elif Program.copy_move(str(d.move)):
		if damage_hit or r.reason not in ["copy","missed","interrupted"] or r.has("recoil"): return false
		if r.reason=="copy" and (d.get("effect")!="copy" or not CopySkill.valid(w,r.get("copy")) or (r.copy.source!=d.target and not CopySkill.once(r.copy)) or r.copy.attack!=r.attack or r.copy.tick!=r.tick): return false
		if r.reason!="copy" and r.has("copy"): return false
	elif Program.morph(str(d.move)):
		if damage_hit or r.reason not in ["morph","missed","interrupted"] or r.has("recoil"): return false
		if r.reason=="morph":
			if d.get("effect")!="morph" or not Program.valid_program(d.get("program")) or not r.get("morph") is Dictionary or not Morph.valid(r.morph,int(r.morph.get("started",-1))) or not Morph.matches(r.morph,d.program) or r.morph.attack!=r.attack or r.morph.session!=d.session: return false
			if not Morph.same_witness(Morph.witness(a.get("body_shape",{})),Morph.witness(r.morph)): return false
	elif Program.area(str(d.move)):
		if r.has("recoil"): return false
		if r.has("area_strike") and (r.area_strike!=true or not damage_hit or d.has("target")): return false
		if r.has("area_effects") and (not r.has("area_hits") or not Group.valid_effect_rows(r.area_effects)):return false
		if r.has("area_hits") and (damage_hit or not Group.rows_valid(r.area_hits) or Group.total(r.area_hits)!=d.get("area_damage") or (d.get("effect")=="area_multi")!=(not r.area_hits.is_empty() or Group.effect_success(r.get("area_effects",{})))): return false
		if damage_hit or r.reason in ["contact","guard_blocked"]:
			if r.reason not in ["contact","guard_blocked"] or not Area.valid_contact(b,d.move,source,target,r.get("area")): return false
			if d.has("program") and r.area.mix!=d.program.mix: return false
	elif Program.sound(str(d.move)):
		if damage_hit or r.reason not in ["sound","missed","interrupted"] or r.has("recoil"): return false
		if r.reason=="sound":
			if d.get("effect")!="debuff" or not Program.valid_program(d.get("program")) or not Sound.valid(r.get("sound"),int(r.tick)) or r.sound.move!=d.move or r.sound.mix!=d.program.mix or r.sound.until!=r.tick+Sound.DURATION: return false
			if Vector3(source.x,source.y,float(r.get("source_z",0))).distance_to(Vector3(target.x,target.y,float(r.get("target_z",0))))>minf(float(r.sound.age)*Sound.SPEED,Sound.RANGE if r.sound.clear else Sound.OCCLUDED)+0.002: return false
	elif Program.recovery(str(d.move)):
		if damage_hit or r.reason not in ["heal","missed","interrupted"] or r.has("recoil"): return false
		if r.reason=="heal" and (d.get("effect")!="heal" or not Program.valid_program(d.get("program")) or not Recovery.valid(r.get("heal"),d.program)): return false
	elif Program.boost(str(d.move)):
		if damage_hit or r.reason not in ["boost","missed","interrupted"] or r.has("recoil"): return false
		if r.reason=="boost" and Program.EnvironmentSkill.has(d.move):
			if d.get("effect")!="defense" or not Program.EnvironmentSkill.valid_receipt(r.get("field_condition"),d) or r.has("boost"):return false
		elif r.reason=="boost" and (d.get("effect")!="defense" or not Boost.valid(r.get("boost"),int(r.tick)) or r.boost.move!=d.move or r.boost.until!=r.tick+Boost.DURATION): return false
		if r.reason=="boost" and not Program.EnvironmentSkill.has(d.move):
			if not Program.valid_program(d.get("program")): return false
			var recipe:Dictionary=d.program.duplicate(true)
			recipe.mix=r.boost.mix
			if not Program.same_recipe(d.program,recipe): return false
	elif Program.melee(str(d.move)):
		if r.has("grip"):
			if not damage_hit or d.move not in Grip.MOVES or not Grip.valid(r.grip,int(r.tick),[r.grip.get("holder"),d.target]) or r.grip.victim!=d.target or r.grip.move!=d.move or r.grip.tick!=r.tick or r.grip.attack!=r.attack or r.grip.source!=r.source or r.grip.target!=r.target: return false
			if r.has("source_z")!=r.grip.has("source_z") or r.has("source_z") and (r.source_z!=r.grip.source_z or r.target_z!=r.grip.target_z): return false
		if r.has("recoil") and Program.Formation.impulse_factor(d.get("program",{}),int(r.get("body",r.get("air_contact",{})).get("age",0)))<=0.0: return false
		if damage_hit or r.reason=="guard_blocked":
			if r.reason not in ["contact","guard_blocked"]: return false
			if r.has("source_z"):
				if not AirSkill.valid(a,b,d.move,Vector3(source.x,source.y,r.source_z),Vector3(target.x,target.y,r.target_z),r.get("air_contact"),d.get("program",{})): return false
			elif not BodySkill.valid_contact(a,b,str(d.move),source,target,r.get("body"),d.get("program",{})): return false
	elif Program.barrier(str(d.move)):
		if damage_hit or r.reason not in ["intercept","missed","interrupted"] or r.has("recoil") or r.has("carrier"): return false
		if r.reason=="intercept" and (d.get("effect")!="defense" or not valid_guard(r.get("guard"),int(r.attack),int(r.tick),str(d.target),true)): return false
	elif compound:
		if (r.has("recoil") and (not r.get("branch_partial",false) or not r.has("payload_budget"))) or (r.get("branch_partial",false) and not r.has("payload_budget") and r.reason!="guard_blocked"): return false
	elif Program.ranged(str(d.move)):
		if r.has("source_z"):
			if (damage_hit or d.get("effect") in ["speed","status"] or r.has("status_effect") or r.has("secondary") or r.reason=="guard_blocked") and (r.reason not in ["contact","guard_blocked"] or r.get("air_contact",{}).get("initial_shape",r.get("air_contact",{}).get("shape"))!=d.get("program",{}).get("carrier",Program.FORMS[d.move]) or not AirSkill.valid(a,b,d.move,Vector3(source.x,source.y,r.source_z),Vector3(target.x,target.y,r.target_z),r.get("air_contact"),d.get("program",{}))): return false
		else:
			if (damage_hit or d.get("effect") in ["speed","status"] or r.has("status_effect") or r.has("secondary")) and (r.reason!="contact" or not Carrier.valid_contact(b,r.get("carrier"),target) or r.carrier.get("initial_shape",r.carrier.get("shape","net"))!=d.get("program",{}).get("carrier",Program.FORMS[d.move]) or Vector2(Motor.unpack3(r.carrier.origin).x,Motor.unpack3(r.carrier.origin).y).distance_to(source)>0.002): return false
			if (damage_hit or d.get("effect") in ["speed","status"] or r.has("status_effect") or r.has("secondary") or r.reason=="guard_blocked") and d.has("program") and (not Carrier.valid_contact(b,r.get("carrier"),target) or not Carrier.branch_matches(r.carrier,d.program)): return false
		if r.has("recoil") or (d.move in ["ELECTROWEB","STRINGSHOT"] and not Program.has_payload(d.get("program",{})) and (damage_hit or d.get("effect") in ["speed","status"] or r.has("status_effect")) and (not Stamina.integer(r.get("net_until")) or r.net_until!=r.tick+Carrier.SLOW_TICKS)): return false
	elif not r.has("source_z") and (damage_hit or r.reason=="guard_blocked") and (r.reason not in ["contact","guard_blocked"] or not (Motor.touching3(a,b,Vector3(source.x,source.y,0),Vector3(target.x,target.y,float(r.ground_target_z))) if r.has("ground_target_z") else Motor.touching(a,b,source,target))): return false
	if r.reason=="guard_blocked" and (damage_hit or (not Program.Partner.valid_soft_guard(w,d) if r.has("partner_guard") else not Program.EnvironmentSkill.valid_substitute(d) if r.has("substitute") else not Program.EnvironmentSkill.valid_contact_guard(w,d) if r.has("field_block") else not valid_guard(r.get("guard"),int(r.attack),int(r.tick),str(d.target),false))): return false
	if r.has("recoil"):
		if not damage_hit or not Motor.valid_pair(r.recoil,Motor.COMBAT_MAX_PX) or Motor.unpack(r.recoil).length()>Motor.COMBAT_MAX_PX+0.001 or not (r.get("impulse") is int or r.get("impulse") is float) or not is_finite(float(r.impulse)) or r.impulse<0: return false
		if not w.Combat.integral(r.get("hp_max")) or r.hp_max<d.hp_before: return false
		var actual:float=w.SpatialMotion.hit_impulse(a,b,"TACKLE",int(d.damage),int(r.hp_max))
		var impact_recipe:Dictionary=d.get("program",{})
		var contact:Dictionary=r.get("carrier",r.get("air_contact",r.get("body",{})))
		var impact_age:=int(contact.get("native",contact).get("age",0))
		if compound:
			var lane:int=int(r.get("carrier",r.get("air_contact",{})).get("branch",-1))
			if lane<0 or lane>=impact_recipe.split.size():return false
			impact_recipe=Program.Capability.compound_leaf(impact_recipe,lane)
			if Program.Formation.impulse_factor(impact_recipe,impact_age)<=0.0:return false
		if impact_recipe.has("formation"):actual*=Program.Formation.impulse_factor(impact_recipe,impact_age)
		if absf(float(r.impulse)-actual)>0.000002: return false
		var expected:Vector2=(target-source).normalized()*minf(Profiles.Size.impulse_response(b,float(r.impulse),Profiles.get_profile(b))*96.0,Motor.COMBAT_MAX_PX)
		if expected.distance_to(Motor.unpack(r.recoil))>0.001: return false
	return true

static func valid_guard(g:Variant,id:int,tick:int,target:String,shield:bool)->bool:
	if not g is Dictionary or g.size()!=4 or not g.get("defender") is String or not Stamina.integer(g.get("attack")) or not Stamina.integer(g.get("shield")) or not Stamina.integer(g.get("tick")): return false
	return g.tick==tick and g.attack>=1 and g.attack<=MAX_RECORD_ATTACKS and g.shield>=1 and g.shield<=MAX_RECORD_ATTACKS and g.attack!=g.shield and (int(g.shield)==id if shield else int(g.attack)==id and g.defender==target)

## Each physical strike uses the existing synchronous hit permit. Only the
## final summary advances the duel's launch counter and research trial.
static func step_combo(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->void:
	var move:String=m.attack.program.base
	var index:=Combo.index(int(m.age),move); var age:=Combo.local_age(int(m.age),move)
	var ranged:=Combo.ranged(move);var n:=Combo.actual(move,m.attack)
	m.velocity=[0.0,0.0]; a.activity="gust" if ranged else "bite" if BodySkill.PARTS[move]=="beak" else "slash"
	if index>=n: settle_combo(w,s,a,b,m,"combo"); return
	if (move in Combo.RAMP or move=="TRIPLEAXEL") and index>0 and not Combo.seen(m.attack.combo_hits,index-1):settle_combo(w,s,a,b,m,"combo");return
	if Combo.seen(m.attack.combo_hits,index) or age>(Carrier.MAX_AGE if ranged else BodySkill.ACTIVE): return
	var sampled:Dictionary={"attack":m.attack,"heading":m.heading,"age":age}
	var airborne:bool=s.get("airborne_combat",false)
	if airborne: sampled.air_heading=m.air_heading
	var contact:=AirSkill.sweep(w,a,b,sampled) if airborne else Carrier.sweep_one(w,a,b,sampled) if ranged else BodySkill.sweep(w,a,b,sampled)
	if contact.reason=="blocked": settle_combo(w,s,a,b,m,"blocked"); return
	if contact.reason!="contact": return
	var proof:=evidence(w,s,a,b,m,"contact")
	if airborne:
		proof.air_contact=contact.proof; proof.source_z=Motor.point3(w,a).z; proof.target_z=Motor.point3(w,b).z
	elif ranged:proof.carrier=contact.proof
	else: proof.body=contact.proof
	if s.has("cave"): proof.cave=s.cave
	var foe:Dictionary=s.rt.motors[b.uid]
	if shield_active(foe):
		var guard:Dictionary={"defender":b.uid,"attack":m.attack.id,"shield":foe.attack.id,"tick":int(s.rt.ticks)}
		resolve(w,s,b,a,foe,"intercept",{"guard":guard})
		settle_combo(w,s,a,b,m,"guard_blocked",{"guard":guard,"body":contact.proof}); return
	proof.combo_strike=Combo.strike(move,index,n)
	var power:float=float(w.individual.catalog.get_record("moves",move).base_damage)
	if move in Combo.RAMP:
		power*=pow(2.0,index)
		if not Program.EnvironmentSkill.active(s,Program.EnvironmentSkill.key("self","curl",a.uid)).is_empty():power*=2.0
	elif move=="TRIPLEAXEL":power*=index+1
	elif not Combo.repeated(move):power*=n*float(proof.combo_strike.share)/100.0
	var amount:=damage(w,a,b,m.attack.program,power,0,proof)
	if amount<=0: return
	var old:int=b.hp
	s.rt.contact={"attacker":a.uid,"target":b.uid,"attack":m.attack.id,"turn":s.turn,"proof":proof}
	var applied:bool=w.hit(a,b,amount,false,{"session":s.id,"turn":s.turn,"move":move,"hp_before":old,"rt":proof})
	s.rt.erase("contact")
	if not applied: settle_combo(w,s,a,b,m,"interrupted"); return
	m.attack.combo_hits.append({"index":index,"serial":int(w.totals.hit_serial),"amount":old-int(b.hp)})
	if move=="TWINEEDLE":
		var status:=StatusSkill.apply(w,s,a,b,m)
		if not status.is_empty():
			proof.status_effect=status
			var row:Dictionary={"session":s.id,"move":move,"target":b.uid,"damage":old-int(b.hp),"effect":"damage","rt":proof,"program":m.attack.program.duplicate(true)}
			row.merge(w.Combat.size_receipt(w,a,b,true))
			w.event("skill_combo_status",a.uid,row)
			StatusSkill.synchronize_action(w,s,a,b,row)
	Items.after_hit(w,s,a,b,move,int(w.totals.hit_serial),old-int(b.hp))
	NutritionSize.pay_energy(b,maxf(0,float(b.energy)-0.5))
	if b.hp==0 or a.hp==0:
		note_knockout(s); settle_combo(w,s,a,b,m,"combo")
static func settle_combo(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,reason:String,extra:Dictionary={})->void:
	if m.attack.is_empty() or not m.attack.has("combo_hits"): return
	var rows:Array=m.attack.combo_hits.duplicate(true); var move:String=m.attack.program.base
	var proof:=evidence(w,s,a,b,m,reason if reason in ["blocked","interrupted","guard_blocked"] else "combo" if not rows.is_empty() else "missed")
	if s.has("cave"): proof.cave=s.cave
	proof.combo_hits=rows
	if move=="SCALESHOT" and not rows.is_empty():proof.secondary=Secondary.apply(w,s,a,b,m)
	if move=="UPROAR":Program.EnvironmentSkill.end_uproar(s,a)
	if move in Combo.RAMPAGE and reason=="combo" and m.age>=Combo.interval(move)*Combo.actual(move,m.attack):proof.combo_confusion=Secondary.confuse(w,a,m)
	if Combo.variable(move):proof.combo_count=Combo.actual(move,m.attack)
	if s.get("airborne_combat",false):
		proof.source_z=Motor.point3(w,a).z; proof.target_z=Motor.point3(w,b).z
	if extra.has("guard"):
		proof.guard=extra.guard
		if s.get("airborne_combat",false): proof.air_contact=extra.body
		elif Combo.ranged(move):proof.carrier=extra.body
		else: proof.body=extra.body
	var serial:int=int(w.totals.get("battle_serial",0))+1; w.totals.battle_serial=serial
	var receipt:Dictionary={"serial":serial,"session":s.id,"turn":s.turn,"move":move,"target":b.uid,"from":a.cell.duplicate(),"to":b.cell.duplicate(),"effect":"combo" if not rows.is_empty() else "miss","hp_before":int(b.hp),"hp_after":int(b.hp),"damage":0,"combo_damage":Combo.total(rows),"physical_spacing":true,"rt":proof,"program":m.attack.program.duplicate(true)}
	if m.attack.has("copy_origin"): receipt.copy_origin=m.attack.copy_origin.duplicate(true)
	if m.attack.has("transform_origin"): receipt.transform_origin=m.attack.transform_origin.duplicate(true)
	if m.attack.get("native_origin",false): receipt.native_origin=true
	for k in ["resource","stamina_before","stamina_after","stamina_cost","cooldown_ticks","training_control"]:
		if m.attack.has(k):receipt[k]=m.attack[k]
	if s.has("cave"): receipt.from=a.underground.cell.duplicate(); receipt.to=b.underground.cell.duplicate()
	receipt.merge(w.Combat.size_receipt(a,b,true))
	Program.settle(w,s,a,m.attack,receipt)
	if not rows.is_empty(): w.Experience.observe_move(b,move,serial,true,false)
	w.event("battle_action",a.uid,receipt)
	if not rows.is_empty(): Items.after_move(w,s,a,int(rows.back().serial),Combo.total(rows))
	if a.hp==0: note_knockout(s)
	s.turn=int(s.turn)+1; s.last_action=w.minute
	CopySkill.consume(m)
	m.attack={}; m.phase="recovery"; m.age=0; m.velocity=[0.0,0.0]; a.activity="rest"
