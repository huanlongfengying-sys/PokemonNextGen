extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Animator=preload("res://runtime/ecology/ecology_animator.gd")
func run()->void:
	var w:=fixture(); var p:=point(w)
	var uid:=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
	var bid:=w.spawn("PIKACHU",p+Vector2i.RIGHT,"MALE",false,[],true)
	check(uid!="" and bid!="","second independent body template spawned")
	if uid=="" or bid=="": quit(1); return
	var a:Dictionary=w.animals[uid]; var b:Dictionary=w.animals[bid]
	for v in [a,b]:
		v.size_value=0.5; v.activity="rest"; v.hunger=5.0; v.thirst=5.0; v.energy=98.0; v.entertainment=45.0; v.social=25.0; v.stress=0.0; v.nature="JOLLY"; v.contest.smart=255
	a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(Profiles.get_profile(a).body=="biped" and Profiles.has_part(a,"tail") and not Profiles.has_part(a,"wing"),"real biped profile")
	check(Animator.new().texture(Profiles.asset(a))!=null,"original local native atlas inherited")
	check(a.moves.any(func(m):return m.id=="THUNDERSHOCK") and not a.has("skill_research"),"native learned electric move without artificial research")
	var s:=start(w,a,b); check(not s.is_empty(),"native combat automatic admission")
	if s.is_empty(): quit(1); return
	for i in range(1400):
		w.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
	var used:=releases(w).filter(func(e):return e.data.get("native_origin",false) and e.data.move!="TACKLE")
	check(not used.is_empty() and not a.has("skill_research"),"native actual SP expenditure not special Tackle")
	check(clone(w)!=null,"native biped combat save")
	# Ground shelter uses actual rest and the existing SP balance, not a tree.
	var rest_world:=fixture(); var rest_id:=rest_world.spawn("PIKACHU",point(rest_world),"FEMALE",false,[],true)
	a=rest_world.animals[rest_id]; a.activity="rest"; a.energy=30; a.sleep_pressure=80; a.hunger=5; a.thirst=5
	var before:float=a.energy
	rest_world.tick_animal(a)
	check(a.activity=="sleep" and a.energy>before and a.attached=="","physiology-selected ground sleep")
	check(clone(rest_world)!=null,"ground sleep save")
	print("CAP072_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
