extends "res://tools/qa_ecology_material045.gd"
func run()->void:
	var w:=fresh(); var a:=add_actor(w,point(w),0.5)
	var bank:=Vector2i(-1,-1); var plant:Dictionary={}
	for p in w.banks:
		if not w.DIRS.any(func(d):return w.Entities.potable_at(w,p+d)): continue
		for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var r:Dictionary=w.resources.get(w.resource_at(p+d),{})
			if r.get("kind") in w.Entities.PLANTS and r.has("environment"):
				bank=p; plant=r; break
		if not plant.is_empty(): break
	check(not plant.is_empty(),"native actual rooted plant beside water")
	if plant.is_empty(): quit(1); return
	a.cell=w.xy(bank); a.activity="rest"
	var soil:Dictionary=w.soil[w.key(w.pos(plant.cell))]; soil.moisture=15
	check(not w.SkillWork.irrigate(w,a),"unlearned work does not create resources")
	if "--deposit" in OS.get_cmdline_user_args():
		var caster=w.individual.unit(a)
		caster.learn_move("THUNDERSHOCK");caster.learn_move("SHADOWBALL");a.merge(caster.state,true)
		var before:=Stamina.units(a)
		var worked:=false
		for d in w.DIRS:
			if w.SkillWork.deposit(w,a,bank+d,"ground_charge"):worked=true;break
		check(worked and Stamina.units(a)<before and int(w.totals.get("ambient_charge_input",0))==before-Stamina.units(a),"paid contact deposits finite charge")
		check(worked and copy_env(w)!=null,"charge contact restores")
		print("DEPOSIT_RESULT ",checks," ",failures);quit(0 if failures.is_empty() else 1);return
	var unit=w.individual.unit(a); unit.learn_move("WATERGUN"); a.merge(unit.state,true)
	var water:int=w.resources["water:pond"].stock; var energy:=Stamina.units(a)
	check(not w.SkillWork.irrigate(w,a,"missing") and Stamina.units(a)==energy,"stale target costs nothing")
	check(w.SkillWork.irrigate(w,a,plant.id),"actual learned skill irrigates reachable dry rooted plant")
	check(w.resources["water:pond"].stock==water-1 and soil.moisture==19 and Stamina.units(a)==energy-480,"native water and SP debits with actual soil gain")
	check(not w.SkillWork.irrigate(w,a),"cannot immediately repeat work")
	if "--trace-receipt" in OS.get_cmdline_user_args():
		var e:Dictionary=w.events.filter(func(x):return x.kind=="skill_irrigation").back()
		var e2:Dictionary=JSON.parse_string(JSON.stringify(e))
		print("RECEIPT ",e," VALID ",w.SkillWork.valid_receipt(w,e,w.animals)," JSON ",w.SkillWork.valid_receipt(w,e2,w.animals))
		print("PROOF ",w.SkillWork.contact(w,e2.data.program,Motor.unpack(e2.data.source),Motor.unpack(e2.data.target),"irrigate")," SAVED ",e2.data.contact)
	check(copy_env(w)!=null,"work receipt and world restore")
	print("WORK048_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
