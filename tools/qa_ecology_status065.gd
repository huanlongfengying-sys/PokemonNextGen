extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Status=preload("res://runtime/ecology/ecology_skill_status.gd")
func run()->void:
	for move in ["POISONPOWDER","SLEEPPOWDER","STUNSPORE","EMBER","ICEBEAM","THUNDERSHOCK","POISONSTING","WATERGUN","AIRSLASH"]:
		test_move(move)
	print("STATUS065_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_move(move:String)->void:
	var w:=fixture(); var p:=pair(w); var a:Dictionary=p[0]; var b:Dictionary=p[1]
	for v in p:
		v.contest.smart=255; v.iv.DEFENSE=31; v.ev.DEFENSE=252; v.iv.SPECIAL_DEFENSE=31; v.ev.SPECIAL_DEFENSE=252
		v.sleep_pressure=0
	b.nature="TIMID"
	var u=w.individual.unit(a); u.learn_move(move); a.merge(u.state,true)
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	check(P.configure(w,a,{"base":move,"carrier":P.FORMS[move],"mix":{row.type:100}}),move+" compiled")
	var s:=start(w,a,b); check(not s.is_empty(),move+" spar accepted")
	if s.is_empty(): return
	var saw:=false; var copy:Model=null
	for i in range(1400):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saw and w.events.any(func(e):return e.kind=="battle_action" and e.data.move==move and e.data.rt.reason=="contact"):
			saw=true; copy=clone(w)
		if not w.duels.has(s.id): break
	var rs:=results(w).filter(func(e):return e.data.move==move and e.data.rt.reason=="contact")
	check(not rs.is_empty(),move+" actual swept contact")
	if not rs.is_empty():
		var d:Dictionary=rs[0].data
		if move in Status.POWDERS: check(d.damage==0 and d.effect=="status" and d.rt.status_effect.applied,move+" no fictitious damage")
		elif move!="WATERGUN" and move!="AIRSLASH": check(d.damage>0 and d.rt.has("status_effect"),move+" native status chance proof")
		else: check(d.damage>0,move+" damage")
	check(copy!=null and clone(w)!=null and norm(copy.snapshot())==norm(w.snapshot()),move+" deterministic restore")
