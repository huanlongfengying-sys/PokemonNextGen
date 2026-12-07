extends "res://tools/qa_ecology_unified_motion.gd"
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Animator=preload("res://runtime/ecology/ecology_animator.gd")
func run()->void:
	food_case("SPEAROW","seed")
	var w:=fixture(); w.minute=420
	var a:Dictionary={}; var b:Dictionary={}
	for y in range(30,43):
		for x in range(6,26):
			var p:=Vector2i(x,y); var q:=p+Vector2i(2,0)
			var probe:Dictionary={"uid":"probe","species_id":"SPEAROW","is_egg":false,"size_value":0.5,"attached":""}
			if not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,probe,q): continue
			if not Space.permits(w,probe,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,36)) or not Space.permits(w,probe,Vector3(q.x*32,q.y*32,0),Vector3(q.x*32,q.y*32,36)): continue
			a=add(w,"SPEAROW",p); b=add(w,"SPEAROW",q)
			if not a.is_empty() and not b.is_empty(): break
			if not a.is_empty(): w.animals.erase(a.uid); a={}
			if not b.is_empty(): w.animals.erase(b.uid); b={}
		if not a.is_empty() and not b.is_empty(): break
	check(not a.is_empty() and not b.is_empty(),"data-only new bird species spawned")
	if a.is_empty() or b.is_empty(): quit(1); return
	check(Animator.new().texture(Profiles.asset(a))!=null,"exact native walking atlas found")
	for v in [a,b]:
		check(v.moves.any(func(m):return m.id=="PECK") and RT.supported(v),"actual native beak skill inherited")
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0; v.contest.smart=255 if v.uid==a.uid else 0; v.ev.SPEED=0; v.iv.SPEED=0
		var p:=w.pos(v.cell)
		Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"physical takeoff inherited")
	a.direction=6; b.direction=4; b.nature="BRAVE"
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.Combat.start_air(w,a,b,"spar"),"air spar inherited")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]
	var copy:Model=null; var saved:=false
	for i in range(1440):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and w.events.any(func(e):return e.kind=="rt_move_released"):
			saved=true; copy=clone(w)
		if not w.duels.has(s.id): break
	var found:=w.events.filter(func(e):return e.kind=="battle_action" and e.data.move=="PECK" and e.data.effect=="damage" and e.data.get("native_origin",false))
	check(not found.is_empty(),"actual aerial peck damage, native slot")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact save replay inherited")
	check(Profiles.offspring(a)=="SPEAROW" and w.Tribes.POLICY.has("spearow"),"offspring and group policies generated from same declaration")
	check(not a.has("skill_research") and not b.has("skill_research"),"no fake research")
	print("CAP075_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
