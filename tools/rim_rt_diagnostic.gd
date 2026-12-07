extends "res://runtime/ecology/ecology_realtime_combat.gd"
static func diagnose(line:int)->bool:
	print("RIM_NESTED_REJECT Realtime ",line);return false
static func valid(w,s:Dictionary,actors:Dictionary)->bool:
	var r:Variant=s.get("rt")
	if not r is Dictionary or r.get("resource")!="stamina-v1" or r.has("contact") or not r.get("motors") is Dictionary or r.motors.size()!=s.ids.size() or r.get("ending") not in ["","knockout","interrupted","round_limit"]: return diagnose(755)
	for n in [r.get("ticks"),r.get("launched")]:
		if not w.Combat.integral(n) or n<0: return diagnose(757)
	if r.ticks>MAX_TICKS+60 or r.launched>MAX_LAUNCHES or s.turn>r.launched: return diagnose(758)
	if s.has("defender") and (r.launched>1 or s.defender not in s.ids): return diagnose(759)
	if r.has("grip") and (bool(s.get("airborne_combat",false))!=r.grip.has("source_z") or not Grip.valid(r.grip,int(r.ticks),s.ids)): return diagnose(760)
	var pending:=0; var used:Dictionary={}
	for uid in s.ids:
		if not actors.has(uid) or not r.motors.has(uid): return diagnose(763)
		var a:Dictionary=actors[uid]; var m:Variant=r.motors[uid]
		if a.has("underground")!=s.has("cave") or (s.has("cave") and a.underground.cave!=s.cave): return diagnose(765)
		if not Profiles.get_profile(a).get("mobile",false) or a.is_egg or not a.alive or a.attached!="" or (a.get("space_airborne",false) and not s.get("airborne_combat",false)) or (a.hp<=0 and r.ending!="knockout") or not a.has("skill_clock") or not Stamina.valid(a): return diagnose(766)
		if not m is Dictionary or m.get("phase") not in ["ready","windup","dash","recovery","evade"] or not m.get("attack") is Dictionary: return diagnose(767)
		if s.get("group",false):
			if m.get("opponent") not in s.ids or not Group.opposing(s,uid,m.opponent): return diagnose(769)
		elif m.has("opponent"): return diagnose(770)
		if not Cognition.valid_threat(m,int(r.ticks)): return diagnose(771)
		if not Secondary.valid_motor(s,m): return diagnose(772)
		if m.has("intent_program"):
			if not m.intent_program is String or m.intent_program!="" and not Program.research_intent(a,m.intent_program) and m.intent_program!=Program.recipe_key(m.get("copied",{}).get("recipe",{})) and not a.get("battle_transform",{}).get("recipes",[]).any(func(r):return Program.recipe_key(r)==m.intent_program) and not Program.native_intent(w,a,m.intent_program): return diagnose(774)
		if m.has("cooldown"): return diagnose(775)
		if s.get("airborne_combat",false):
			if not Motor.valid_triple(m.get("air_velocity"),Motor.COMBAT_MAX_PX) or Motor.unpack3(m.air_velocity).length()>Motor.COMBAT_MAX_PX+0.001 or not Motor.valid_triple(m.get("air_heading"),1.0) or Motor.unpack3(m.air_heading).length()>1.001: return diagnose(777)
			if m.phase in ["windup","dash"] and absf(Motor.unpack3(m.air_heading).length()-1.0)>0.001: return diagnose(778)
		elif m.has("air_velocity") or m.has("air_heading"): return diagnose(779)
		for n in [m.get("age"),m.get("stun")]:
			if not w.Combat.integral(n) or n<0 or n>MAX_TICKS+60: return diagnose(781)
		if not Motor.valid_pair(m.get("velocity"),Motor.COMBAT_MAX_PX) or Motor.unpack(m.velocity).length()>Motor.COMBAT_MAX_PX+0.001 or not Motor.valid_pair(m.get("recoil"),Motor.COMBAT_MAX_PX) or Motor.unpack(m.recoil).length()>Motor.COMBAT_MAX_PX+0.001 or not Motor.valid_pair(m.get("heading"),1.0) or Motor.unpack(m.heading).length()>1.001: return diagnose(782)
		if m.has("net_material") and (not m.has("net_until") or m.net_material not in ["silk","energy"]): return diagnose(783)
		if m.has("net_until") and (not Stamina.integer(m.net_until) or m.net_until<0 or m.net_until>r.ticks+Carrier.SLOW_TICKS): return diagnose(784)
		if m.has("body_boost") and not Boost.valid(m.body_boost,int(r.ticks)): return diagnose(785)
		if m.has("guard_field") and (not Program.Payload.Guard.valid_state(m.guard_field) or m.guard_field.tick>r.ticks): return diagnose(786)
		if m.has("sound_debuff") and not Sound.valid(m.sound_debuff,int(r.ticks)): return diagnose(787)
		if m.has("grip_escape_until") and (not Stamina.integer(m.grip_escape_until) or m.grip_escape_until<1 or m.grip_escape_until>r.ticks+30): return diagnose(788)
		if m.stun>18 or (m.phase in ["windup","dash"] and absf(Motor.unpack(m.heading).length()-1.0)>0.001): return diagnose(789)
		if m.phase=="dash":
			var p:Dictionary=m.attack
			for n in [p.get("id"),p.get("start")]:
				if not w.Combat.integral(n) or n<0: return diagnose(793)
			if p.has("detached") or p.id<1 or p.id>r.launched or used.has(p.id) or p.start>r.ticks or not Stamina.valid_cost(p,str(p.get("program",{}).get("base","TACKLE"))) or Stamina.units(a)>int(p.stamina_after): return diagnose(794)
			if p.has("chain") and not Program.chain_pending_valid(a,p): return diagnose(795)
			var body_vm:bool=Program.melee(str(p.get("program",{}).get("base",""))) and Program.VM.reactive(p.get("program",{}).get("vm",[]))
			if p.has("body_trace")!=(body_vm and int(m.age)>0): return diagnose(797)
			if p.has("body_trace") and not BodySkill.valid_trace(p.body_trace,int(m.age),s.get("airborne_combat",false),p.program.get("vm",[])): return diagnose(798)
			if p.has("origin") and not Motor.valid_triple(p.origin,6240): return diagnose(799)
			if Program.spatial_shift(str(p.get("program",{}).get("base",""))) and (not p.has("origin") or int(m.age)!=int(r.ticks)-int(p.start) or int(m.age)>=maxi(1,int(p.program.space.phase)) or Motor.point3(w,a).distance_to(Motor.unpack3(p.origin))>0.002 or not SpaceSkill.ready(w,s,a,p.program)): return diagnose(800)
			if Program.ranged(str(p.get("program",{}).get("base","TACKLE"))) and (not p.has("origin") or not (Compound.valid_pending(p,int(m.age),s.get("airborne_combat",false),m.air_heading if s.get("airborne_combat",false) else m.heading) if p.program.carrier=="compound" else AirSkill.valid_pending(p,int(m.age),s,uid) if s.get("airborne_combat",false) else Carrier.valid_pending(p,int(m.age),s,uid)) or Motor.point3(w,a).distance_to(Motor.unpack3(p.origin))>0.01): return diagnose(801)
			if p.get("program",{}).get("base")=="PROTECT" and m.age>60: return diagnose(802)
			var move:String=p.get("program",{}).get("base","TACKLE")
			if not Program.venue_permits(s,move): return diagnose(804)
			if Program.Capability.internal(move) and not Program.knows(w,a,p.get("program",{})): return diagnose(805)
			if not Program.composite_venue_permits(s,p.get("program",{})) or not Program.composite_intent(w,s,a,p.get("program",{})): return diagnose(806)
			if p.has("branch_rows")!=p.get("program",{}).get("multi",false): return diagnose(807)
			if p.has("branch_rows") and not Program.Branch.valid_rows(p.program,p.branch_rows,int(p.get("spent_children",0))): return diagnose(808)
			if s.get("group",false) and Program.area(move):
				if not Group.rows_valid(p.get("area_hits"),s.ids) or not p.get("area_seen") is Array or p.area_seen.size()>s.ids.size()-1: return diagnose(810)
				var seen:Dictionary={}
				for target in p.area_seen:
					if target not in s.ids or target==uid or seen.has(target): return diagnose(813)
					seen[target]=true
				for row in p.area_hits:
					if not seen.has(row.target): return diagnose(816)
			elif p.has("area_hits") or p.has("area_seen"): return diagnose(817)
			if (Program.melee(move) or Program.boost(move) or Program.recovery(move) or Program.sound(move) or Program.area(move) or Program.morph(move) or Program.copy_move(move) or Program.transform(move)) and (m.age>(Combo.count(move)*Combo.INTERVAL if Combo.count(move)>0 else Sound.MAX_AGE if Program.sound(move) else Area.MAX_AGE if Program.area(move) else BodySkill.ACTIVE) or not p.has("origin") or Motor.point3(w,a).distance_to(Motor.unpack3(p.origin))>0.01): return diagnose(818)
			if Combo.count(move)>0 and not Combo.valid_rows(move,p.get("combo_hits")): return diagnose(819)
			if move=="COUNTER" and not Counter.valid_claim(p.get("counter"),int(p.start)): return diagnose(820)
			if p.has("native_origin") and (p.native_origin!=true or not p.has("program") or not Program.native_valid(w,p.program) or not Program.native_intent(w,a,Program.recipe_key(p.program))): return diagnose(821)
			if p.has("program") and (not Program.valid_program(p.program) or (not p.get("native_origin",false) and not Program.research_intent(a,Program.recipe_key(p.program)) and (not p.has("copy_origin") or p.copy_origin!=m.get("copied",{}) or not Program.same_recipe(p.copy_origin.get("recipe",{}),p.program)) and (not p.has("transform_origin") or p.transform_origin!=a.get("battle_transform",{}) or not p.transform_origin.get("recipes",[]).any(func(r):return Program.same_recipe(r,p.program))))): return diagnose(822)
			if p.has("avoid_probe"):
				var foe_id:String=Group.opponent(s,uid)
				if not valid_probe(p.avoid_probe,a,actors[foe_id],int(r.ticks)): return diagnose(825)
			used[p.id]=true; pending+=1
		elif not m.attack.is_empty(): return diagnose(827)
	var fields:=Fields.valid(w,s,actors,used)
	return fields>=0 and int(r.launched)==int(s.turn)+pending+fields
