extends "res://tools/qa_ecology_unified_motion.gd"
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
func run()->void:
	var w:=fixture(); w.minute=420
	var a:Dictionary={}; var b:Dictionary={}
	for y in range(30,43):
		for x in range(6,26):
			var p:=Vector2i(x,y); var q:=p+Vector2i(3,0)
			var pa:Dictionary={"uid":"probe:a","species_id":"PIDGEY","is_egg":false,"size_value":0.5,"attached":""}
			var pb:Dictionary={"uid":"probe:b","species_id":"PIDGEOTTO","is_egg":false,"size_value":0.5,"attached":""}
			if not Space.landing_clear(w,pa,p) or not Space.landing_clear(w,pb,q): continue
			if not Space.permits(w,pa,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,36)) or not Space.permits(w,pb,Vector3(q.x*32,q.y*32,0),Vector3(q.x*32,q.y*32,36)): continue
			a=add(w,"PIDGEY",p); b=add(w,"PIDGEOTTO",q)
			if not a.is_empty() and not b.is_empty(): break
			if not a.is_empty(): w.animals.erase(a.uid); a={}
			if not b.is_empty(): w.animals.erase(b.uid); b={}
		if not a.is_empty() and not b.is_empty(): break
	check(not a.is_empty() and not b.is_empty(),"legal mixed bird bodies")
	if a.is_empty() or b.is_empty(): quit(1); return
	for v in [a,b]:
		var unit=w.individual.unit(v); unit.learn_move("TACKLE",0); unit.learn_move("TRANSFORM" if v==a else "GUST",1); v.merge(unit.state,true)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0; v.contest.smart=255
		var p:=w.pos(v.cell); Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"real takeoff")
	b.moves=[RT.pp_entry(b,"GUST").duplicate(true)]
	b.nature="BRAVE";b.contest.smart=0;b.iv.SPEED=0;b.ev.SPEED=0
	b.shiny=true
	a.direction=6; b.direction=6
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.configure(w,a,{"base":"TRANSFORM","carrier":"transform","mix":{"NORMAL":100}}),"learned transform config")
	var orig:String=norm([a.uid,a.species_id,a.iv,a.ev,a.moves,a.shiny])
	var max_hp:int=Vitals.maximum(a); var old_vol:=Body.collision_volume(a); var old_asset:String=w.Profiles.asset(a)
	check(w.Combat.start_air(w,a,b,"spar"),"accepted mixed-stage air spar")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]; var id:String=s.id; var m:Dictionary=s.rt.motors[a.uid]
	RT.Command.bind_direct(w,b.uid)
	check(RT.air_arm(w,s,a,b,m),"actual transform windup")
	var copy:Model=null; var seen:=false; var pending:Model=null
	for i in range(1440):
		w.advance_realtime(Motor.DT)
		if pending!=null: pending.advance_realtime(Motor.DT)
		elif not seen and m.attack.has("transform_offer"):
			pending=clone(w); check(pending!=null,"pending paid transform reload"); RT.Command.bind_direct(pending,b.uid) if pending!=null else false
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not seen and a.has("battle_transform"):
			seen=true
			check(Body.collision_volume(a).x>old_vol.x and w.Profiles.asset(a)=="PIDGEOTTO_shiny","actual copied geometry and native sprite")
			check(RT.effective_stat(w,a,"ATTACK")==float(w.individual.stats(b).ATTACK) and Vitals.maximum(a)==max_hp,"borrowed combat stats and own HP")
			check(norm([a.uid,a.species_id,a.iv,a.ev,a.moves,a.shiny])==orig,"biological identity and learned slots unchanged")
			copy=clone(w); check(copy!=null,"active transform reload"); RT.Command.bind_direct(copy,b.uid) if copy!=null else false
			var forged:=w.snapshot(); forged.animals[a.uid].battle_transform.stats.ATTACK+=1
			check(not Model.new().restore(forged),"forged form stats rejected")
		if not w.duels.has(id): break
	check(seen,"actual transform resolved")
	print("FLIGHT_TRACE ",JSON.stringify(w.events.filter(func(e):return e.kind in ["battle_action","rt_move_released","spar_finished"] and e.uid in [a.uid,b.uid]).map(func(e):return [e.uid,e.kind,e.data.get("move"),e.data.get("effect"),e.data.get("rt",{}).get("reason"),e.data.get("damage"),e.data.get("rt",{}).get("source"),e.data.get("rt",{}).get("target"),e.data.get("rt",{}).get("source_z"),e.data.get("rt",{}).get("target_z"),e.data.get("result")])));

	var uses:=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.has("transform_origin") and e.data.damage>0)
	check(not uses.is_empty() and Stamina.valid_cost(uses[0].data,uses[0].data.move),"actual borrowed technique pays own SP")
	check(not a.has("battle_transform") and w.Profiles.asset(a)==old_asset and Body.collision_volume(a)==old_vol,"reverted form on duel end")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"active transform deterministic resume")
	check(pending!=null and norm(pending.snapshot())==norm(w.snapshot()),"paid transform deterministic resume")
	check(clone(w)!=null,"completed history restores")
	print("TRANSFORM062_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
