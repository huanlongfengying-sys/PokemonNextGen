extends "res://tools/qa_ecology_skill_autonomous122.gd"
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); u.learn_move("BUGBITE"); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
	var hold:Dictionary={"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}
	check(P.configure_chain(w,b,hold),"nonlethal native partner")
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"wait","ticks":6},{"op":"anchor"}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":45,"count":6,"detach":true,"world":true},"multi":true}
	check(P.configure(w,a,p) and mastery(w,a,b) and P.equip(w,a,true),"world field earned genuine mastery")
	rest_fixture(w,a,b); a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b); a.hp_residual=0.0; b.hp_residual=0.0
	var bite:=P.native_recipe(w,"BUGBITE")
	var plan:Dictionary={"mode":"sequence","steps":[{"when":"always","recipe":p},{"when":{"op":"lte","metric":"target_distance","value":64},"recipe":bite}]}
	check(P.configure_chain(w,a,plan),"mixed persistent energy and body sequence admitted")
	var s:=start(w,a,b)
	check(not s.is_empty(),"actual mixed sequence battle")
	if s.is_empty(): quit(1); return
	var id:=""; var copy:Model=null; var overlap:=false; var next_paid:=false; var completed:=false
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if id=="":
			for k in w.world_fields:
				if w.world_fields[k].field.paid.session==s.id and w.world_fields[k].field.owner==a.uid:
					id=k; copy=clone(w)
					check(copy!=null and a.skill_chain_progress.path==[0],"field transfer settles first leaf and reloads")
					break
		if id!="" and w.world_fields.has(id):
			var rr:=releases(w).filter(func(e):return e.uid==a.uid and e.data.session==s.id and e.data.move=="BUGBITE")
			if not rr.is_empty():
				next_paid=Stamina.valid_cost(rr[0].data,"BUGBITE") and rr[0].data.chain.path==[1]
				overlap=true
			if results(w).any(func(e):return e.uid==a.uid and e.data.session==s.id and e.data.move=="BUGBITE" and e.data.rt.reason=="contact"): completed=true
		if completed or not w.duels.has(s.id): break
	check(id!="" and overlap and next_paid,"body action actually releases while paid world entity remains active")
	check(completed,"physical body contact while field remains active")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"concurrent field and native body exact replay")
	var pulses:=w.events.filter(func(e):return e.kind=="world_field_pulse" and e.data.id==id)
	check(w.world_fields.has(id) and F.entity_budget(w,[id])>0,"unspent field allocation remains separate from paid body action")
	check(not pulses.is_empty(),"independent field scheduler actually advances during subsequent body action")
	print("FRAMEWORK165_PARALLEL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
