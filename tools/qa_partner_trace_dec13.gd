extends "res://tools/qa_partner_cycles_dec12.gd"
func run()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"PORYGON","TRACE","TACKLE")
	var b:=make(w,p+Vector2i.RIGHT*2,"EKANS","INTIMIDATE","BITE")
	if a.is_empty() or b.is_empty():check(false,"native actor placement");quit(1);return
	var s:=duel(w,a,b)
	if s.is_empty():check(false,"native encounter");quit(1);return
	print("TRACE ",JSON.stringify(w.recent_events("ability_trace"))," STAGE ",JSON.stringify(w.recent_events("ability_stage")))
	check(a.ability=="TRACE" and Ability.ability(w,a)=="INTIMIDATE","copied ability leaves genetic ability intact")
	check(w.recent_events("ability_stage").any(func(e):return e.uid==b.uid and e.data.get("ability")=="INTIMIDATE" and e.data.get("source")==a.uid),"copied entry effect actually activates")
	check(clone(w)!=null,"copied entry projection restores")
	print("TRACE_RESULT ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
