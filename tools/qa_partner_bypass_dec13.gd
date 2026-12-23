extends "res://tools/qa_partner_growth_dec13.gd"
func run()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"PINSIR","MOLDBREAKER","EARTHQUAKE")
	var b:=make(w,p+Vector2i.RIGHT*2,"KOFFING","LEVITATE","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"placement");quit(1);return
	check(Combat.effectiveness(w,a,b,"GROUND")>0,"Mold Breaker bypasses Levitate")
	a.ability="HYPERCUTTER"
	check(Combat.effectiveness(w,a,b,"GROUND")==0,"ordinary ground attack still immune")
	a.ability="MOLDBREAKER"
	var s:=duel(w,a,b)
	if s.is_empty():check(false,"native battle");quit(1);return
	RT.Command.bind_direct(w,b.uid)
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","EARTHQUAKE",b.uid).ok,"paid legal Pinsir order")
	var d:=result_for(w,s,a,"EARTHQUAKE")
	print("BYPASS_CONTACT ",JSON.stringify(d))
	check(not d.is_empty() and d.damage>0 and Stamina.valid_cost(d,d.move) and b.ability=="LEVITATE","native ground damage without rewriting ability")
	check(clone(w)!=null,"canonical restore")
	print("PARTNER_BYPASS ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
