extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func fixture()->Model:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.minute=420
	for r in w.resources.values(): r.occupants.clear()
	return w
func point(w:Model)->Vector2i:
	for y in range(32,42):
		for x in range(6,26):
			var p:=Vector2i(x,y); var legal:=true
			for dy in range(-2,3):
				for dx in range(-2,5):
					if not w.walkable(p+Vector2i(dx,dy)): legal=false
			if legal: return p
	return Vector2i(-1,-1)
func add_actor(w:Model,p:Vector2i,q:float)->Dictionary:
	var id:=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
	var a:Dictionary=w.animals[id]; a.size_value=q; a.activity="rest"; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.entertainment=45.0; a.social=25.0; a.stress=0.0; a.nature="JOLLY"
	var unit=w.individual.unit(a); unit.learn_move("TACKLE",0); a.merge(unit.state,true)
	return a
func pair(w:Model,q1:float=0.5,q2:float=0.5)->Array:
	var p:=point(w); var a:=add_actor(w,p,q1); var b:=add_actor(w,p+Vector2i.RIGHT,q2)
	a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	return [a,b]
func start(w:Model,a:Dictionary,b:Dictionary)->Dictionary:
	if not Combat.start(w,a.uid,b.uid): return {}
	var id:=w.duel_of(a.uid)
	for i in range(10):
		w.advance_realtime(0.8)
		if not w.duels.has(id): break
		if w.duels[id].phase=="realtime": return w.duels[id]
	return {}
func clone(w:Model)->Model:
	var other:=Model.new(); other.spatial_motion_enabled=true; other.realtime_combat_enabled=true
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func releases(w:Model)->Array: return w.events.filter(func(e):return e.kind=="rt_move_released")
func results(w:Model)->Array: return w.events.filter(func(e):return e.kind=="battle_action" and e.data.has("rt"))
func hits(w:Model)->Array: return w.events.filter(func(e):return e.kind=="hit" and e.data.has("rt"))
func test_hit()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	a.iv.SPEED=31; b.iv.SPEED=0
	var s:=start(w,a,b); check(not s.is_empty(),"accepted original invitation enters fixed-step combat")
	if s.is_empty(): return
	var id:String=s.id; var hp:int=a.hp+b.hp; var pp:int=RT.pp_entry(a,"TACKLE").pp+RT.pp_entry(b,"TACKLE").pp
	var stamina:int=Stamina.state(a).value+Stamina.state(b).value
	w.advance_realtime(Motor.DT)
	check(s.rt.motors[a.uid].phase=="windup" and s.rt.motors[b.uid].phase=="windup","both actors independently prepare; no turn order")
	var before:=norm(w.snapshot()); check(not w.apply_battle_hit(id,0,a.uid,b.uid,"TACKLE",int(b.hp),999) and norm(w.snapshot())==before,"old turn API cannot inject real-time damage")
	for i in range(17): w.advance_realtime(Motor.DT)
	check(releases(w).is_empty() and a.hp+b.hp==hp and Stamina.state(a).value+Stamina.state(b).value==stamina,"windup does not spend stamina or pre-hit HP")
	w.advance_realtime(Motor.DT)
	check(releases(w).size()==2 and RT.pp_entry(a,"TACKLE").pp+RT.pp_entry(b,"TACKLE").pp==pp and Stamina.state(a).value+Stamina.state(b).value==stamina-2*Stamina.cost("TACKLE") and a.hp+b.hp==hp,"both releases spend shared stamina without consuming PP or pre-hit HP")
	var restored:=clone(w); check(restored!=null and norm(restored.snapshot())==norm(w.snapshot()),"mid-dash save restores exact motors, cooldown and consumed stamina")
	if restored==null: return
	var first_a:=Motor.point(a); var first_b:=Motor.point(b); var moved:=false; var legal:=true; var step:=0
	while hits(w).is_empty() and step<180 and w.duels.has(id):
		w.advance_realtime(Motor.DT); restored.advance_realtime(Motor.DT); step+=1
		if Motor.point(a)!=first_a or Motor.point(b)!=first_b: moved=true
		if Space.collision_count(w,a,Space.location(w,a,w.pos(a.cell),0,false),true)>0: legal=false
	check(moved and legal and not hits(w).is_empty() and a.hp+b.hp<hp,"continuous actual displacement and first contact, without physical penetration")
	check(norm(w.snapshot())==norm(restored.snapshot()),"same high-frequency continuation after mid-dash load")
	if hits(w).is_empty(): print("HIT_FAILURE ",JSON.stringify(w.snapshot().duels)); return
	var hit:Dictionary=hits(w)[0]; var victim:Dictionary=w.animals[hit.uid]; var victim_start:=Motor.point(victim); var hit_pp:int=RT.pp_entry(a,"TACKLE").pp+RT.pp_entry(b,"TACKLE").pp
	check(hit.data.rt.reason=="contact" and Motor.touching(w.animals[hit.data.attacker],victim,Motor.unpack(hit.data.rt.source),Motor.unpack(hit.data.rt.target)),"damage receipt records actual measured-body contact")
	var save:=w.snapshot(); var copy:=clone(w); check(copy!=null,"save at real impact and recoil")
	var forged:=save.duplicate(true)
	for e in forged.events:
		if e.kind=="hit" and e.data.has("rt"): e.data.rt.source[0]+=100; break
	check(copy!=null and not copy.restore(forged) and norm(copy.snapshot())==norm(save),"forged contact refused transactionally")
	for i in range(12):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
	# Actor order alternates; a victim may already take its first recoil step
	# during the same fixed tick that emits the hit receipt. Measure from the
	# authoritative contact position, not the partially displaced observation.
	var contact_position:=Motor.unpack(hit.data.rt.target)
	var impact_direction:Vector2=(contact_position-Motor.unpack(hit.data.rt.source)).normalized()
	check((Motor.point(victim)-contact_position).dot(impact_direction)>0.05 and (Motor.point(victim)-victim_start).dot(impact_direction)>0.0,"mass-dependent impact actually moves the victim at 60Hz")
	check(RT.pp_entry(a,"TACKLE").pp+RT.pp_entry(b,"TACKLE").pp==hit_pp and hit_pp==pp,"interrupted launched attack never consumes PP")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"actual recoil after reload is deterministic")
	var loops:=0
	while w.duels.has(id) and loops<1600: w.advance_realtime(Motor.DT); loops+=1
	var rs:=results(w); var used:Dictionary={}; var unique:=true
	for e in rs:
		if used.has(e.data.rt.attack) or not Stamina.valid_cost(e.data,"TACKLE"): unique=false
		used[e.data.rt.attack]=true
	print("TACKLE_BOUT ",JSON.stringify({"elapsed_steps":loops+step,"releases":releases(w).size(),"results":rs.size(),"hits":hits(w).size(),"hp":[a.hp,b.hp],"positions":[Motor.point(a),Motor.point(b)],"completed":w.totals.get("spar_completed",0)}))
	check(not w.duels.has(id) and a.alive and b.alive and unique and rs.size()==releases(w).size(),"bounded nonlethal bout settles every release exactly once")
	check(clone(w)!=null,"post-bout offset positions and history restore")
func test_miss()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	a.iv.SPEED=0; b.iv.SPEED=31; b.ev.SPEED=252
	var s:=start(w,a,b); check(not s.is_empty(),"real invitation for dodge fixture")
	if s.is_empty(): return
	# Isolated fixture: defender has an existing cooldown and enough actual
	# speed for a perpendicular move. Neither result nor HP is injected.
	b.skill_clock.cooldowns.TACKLE=Stamina.COOLDOWNS.TACKLE
	var initial:=Motor.point(b); var hp:int=b.hp; var dir:Vector2=(Motor.point(b)-Motor.point(a)).normalized(); var sid:String=s.id
	for i in range(200):
		w.advance_realtime(Motor.DT)
		if not results(w).is_empty(): break
	var rs:=results(w); var d:Dictionary=rs[0].data if not rs.is_empty() else {}
	print("TACKLE_DODGE ",JSON.stringify({"result":d,"target_travel":str(Motor.point(b)-initial),"hp":b.hp,"phase":s.rt.motors[b.uid].phase}))
	check(not rs.is_empty() and d.effect=="miss" and d.rt.reason=="missed" and b.hp==hp and absf((Motor.point(b)-initial).dot(dir.orthogonal()))>8.0,"locked-direction attack misses an actually sidestepping target")
	if w.duels.has(sid): Combat.finish(w,sid,"interrupted")
func test_stamina()->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	RT.pp_entry(a,"TACKLE").pp=0; RT.pp_entry(b,"TACKLE").pp=0
	var s:=start(w,a,b); check(not s.is_empty(),"zero legacy PP does not prevent real-time combat")
	if s.is_empty(): return
	var initial_units:=Stamina.units(a)
	for i in range(19): w.advance_realtime(Motor.DT)
	check(releases(w).size()==2 and RT.pp_entry(a,"TACKLE").pp==0 and RT.pp_entry(b,"TACKLE").pp==0,"zero PP actors release real attacks by stamina")
	var amount:int=Stamina.units(a)
	check(amount==initial_units-Stamina.cost("TACKLE") and not a.has("battle_stamina") and Stamina.cooldown(a,"TACKLE")==Stamina.COOLDOWNS.TACKLE,"one debit and independent release cooldown")
	check(Stamina.spend(a,"TACKLE").is_empty() and Stamina.units(a)==amount,"cooldown blocks repeated spend even with ample stamina")
	var snap:=w.snapshot(); var copy:=clone(w)
	var forged:=snap.duplicate(true); forged.animals[a.uid].energy=100.1
	check(copy!=null and not copy.restore(forged) and norm(copy.snapshot())==norm(snap),"over-capacity stamina rejected transactionally")
	forged=snap.duplicate(true); forged.animals[a.uid].skill_clock.cooldowns.TACKLE=999
	check(copy!=null and not copy.restore(forged),"forged cooldown rejected")
	forged=snap.duplicate(true)
	for e in forged.events:
		if e.kind=="rt_move_released" and e.uid==a.uid: e.data.stamina_cost=1; break
	check(copy!=null and not copy.restore(forged),"forged release debit rejected")
	Combat.finish(w,s.id,"interrupted")
	check(Stamina.units(a)==amount and Stamina.cooldown(a,"TACKLE")>0,"ending session cannot refill stamina or clear cooldown")
	for i in range(Stamina.REGEN_DELAY): Stamina.step(a)
	check(Stamina.units(a)==amount and Stamina.cooldown(a,"TACKLE")==0,"cooldown expires independently while regeneration delay remains")
	Stamina.step(a); check(Stamina.units(a)==amount,"fixed seconds alone cannot refill unified SP")
	a.activity="rest"; a.hunger=0.0; a.thirst=0.0; a.sleep_pressure=0.0
	w.tick_animal(a); check(Stamina.units(a)>amount,"actual ecology rest restores the shared SP balance")
	a.energy=float(Stamina.cost("TACKLE")-1)/Stamina.UNIT
	check(not Stamina.available(a,"TACKLE") and Stamina.spend(a,"TACKLE").is_empty(),"ready cooldown alone cannot bypass insufficient stamina")
	a.energy=99.99; Vitals.restore_energy(a,3.0,true)
	check(Stamina.units(a)==Stamina.MAX,"recovery cannot exceed capacity")
	check(clone(w)!=null,"out-of-session stamina and original zero PP persist")
func test_legacy_active_migration()->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var s:=start(w,a,b)
	check(not s.is_empty(),"legacy active migration starts with a real accepted session")
	if s.is_empty(): return
	for i in range(19): w.advance_realtime(Motor.DT)
	check(releases(w).size()==2 and results(w).is_empty(),"legacy migration fixture captures committed releases before hit")
	var old:=w.snapshot(); old.schema=3
	for p in old.animals.values():
		# Construct the pre-v4 storage layout from the actual live session.
		# Old ecology energy and old battle SP are intentionally different.
		var amount:=Stamina.units(p)
		p.health=100.0; p.energy=95.0; p.enjoyment=0
		p.boredom=p.activity_saturation.duplicate(true); p.erase("activity_saturation")
		p.interest={}
		for category in w.Leisure.CATEGORIES: p.interest[category]=w.Leisure.Traits.interest(p,category)
		p.curiosity=45.0; p.erase("last_discovery_age"); p.erase("hp_residual")
		if p.has("skill_clock"):
			p.battle_stamina={"value":amount,"delay":p.skill_clock.delay,"cooldowns":p.skill_clock.cooldowns.duplicate(true)}
			p.erase("skill_clock")
	var migrated:=fixture()
	var ok:=migrated.restore(JSON.parse_string(JSON.stringify(old)))
	check(ok and migrated.duels.has(s.id),"serialized schema3 in-flight attack restores active session")
	if not ok: return
	var same:=true
	for uid in s.ids:
		var p:Dictionary=migrated.animals[uid]
		if p.has("battle_stamina") or p.has("health") or Stamina.units(p)!=int(old.animals[uid].battle_stamina.value) or Stamina.cooldown(p,"TACKLE")!=Stamina.cooldown(w.animals[uid],"TACKLE") or p.hp!=w.animals[uid].hp: same=false
	check(same and norm(migrated.duels[s.id])==norm(s),"active migration preserves paid SP, cooldown, HP and attack ownership")
	for i in range(180):
		migrated.advance_realtime(Motor.DT)
		if not hits(migrated).is_empty(): break
	var unique:=true; var paid:Dictionary={}
	for e in releases(migrated):
		var key:=str(e.data.session)+":"+str(e.data.attack)
		if paid.has(key): unique=false
		paid[key]=true
	check(not hits(migrated).is_empty() and unique and releases(migrated).size()>=2 and clone(migrated)!=null,"migrated in-flight attack reaches real contact without duplicate release; v4 reload remains valid")
func run()->void:
	check(Motor.speed(1)>0 and Motor.speed(63)<Motor.speed(200) and Motor.speed(200)<Motor.speed(548) and Motor.speed(548)==Motor.TEST_MAX_PX and Motor.speed(1000)==Motor.TEST_MAX_PX,"548 common speed cap and monotonic effective speed")
	var w:=fixture(); var p:=point(w); var a:=add_actor(w,p,0.6); var b:=a.duplicate(true); b.iv.SPEED=0; a.iv.SPEED=31
	check(Motor.actor_speed(w,a)>Motor.actor_speed(w,b),"actual calculated speed stat affects motor velocity")
	var start_pos:=Motor.point(a); w.player_obstacle=p+Vector2i.RIGHT
	check(not Motor.clear(w,a,start_pos,start_pos+Vector2(64,0)) and not Motor.move(w,a,start_pos+Vector2(64,0)) and Motor.point(a)==start_pos,"swept motor rejects crossing actual player obstacle and oversized fixed step")
	var mid:=start_pos+Vector2(0,3.5); check(Motor.move(w,a,mid) and Motor.point(a).distance_to(mid)<0.001 and w.pos(a.cell)==p,"physical sub-cell position is authoritative, grid is derived")
	check(Space.location(w,a,w.pos(a.cell),0,false)==Vector3(mid.x,mid.y,0),"shared ecology occupancy observes fractional motor position")
	var old:=w.snapshot(); var disabled:=Model.new(); disabled.spatial_motion_enabled=true
	check(not disabled.restore(old),"older engine cannot restore new combat mode")
	test_hit(); test_miss(); test_stamina(); test_legacy_active_migration()
	print("REALTIME_TACKLE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
