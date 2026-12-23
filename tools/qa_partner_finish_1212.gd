extends "res://tools/qa_partner_cycles_dec12.gd"
func critical()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"MANKEY","VITALSPIRIT","STORMTHROW")
	var b:=make(w,p+Vector2i.RIGHT,"MANKEY","ANGERPOINT","SCRATCH")
	if a.is_empty() or b.is_empty():check(false,"spawn critical");return
	w.individual.update_level(b,25)
	var s:=duel(w,a,b)
	check(not s.is_empty(),"critical native bout")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","STORMTHROW",b.uid)
	var d:=contact(w,s,a)
	print("CRIT ",JSON.stringify(d)," ",w.recent_events("ability_stage"))
	check(not d.is_empty() and d.damage>0 and b.hp>0 and RT.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")==6,"paid critical impact triggers max attack")
	check(clone(w)!=null,"critical history restores")
func magnetic()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"MAGNEMITE","STURDY","TACKLE")
	var b:=make(w,p+Vector2i.RIGHT,"MAGNEMITE","MAGNETPULL","TACKLE")
	var s:=duel(w,a,b)
	check(not s.is_empty(),"magnet native bout")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	var initial:=Motor.point(a)
	check(RT.Secondary.escape_locked(w,s,a.uid),"steel target escape locked")
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"tactic","withdraw")
	advance(w,s,120)
	print("MAGNET ",Motor.point(a).distance_to(initial)," ",w.duel_of(a.uid))
	check(w.duel_of(a.uid)==s.id and RT.Secondary.escape_locked(w,s,a.uid),"actual withdrawal does not exit while trapped")
	check(clone(w)!=null,"magnetic battle restore")
func guard_test()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"MACHOP","NOGUARD","DYNAMICPUNCH")
	var b:=make(w,p+Vector2i.RIGHT,"SNORLAX","THICKFAT","TACKLE")
	var s:=duel(w,a,b)
	check(not s.is_empty(),"No Guard native bout")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","DYNAMICPUNCH",b.uid)
	var d:=contact(w,s,a)
	print("NOGUARD ",JSON.stringify(d))
	check(not d.is_empty() and d.damage>0 and Stamina.valid_cost(d,d.move),"No Guard legal paid impact")
	check(clone(w)!=null,"No Guard history restores")
func run()->void:
	critical();magnetic();guard_test()
	print("REMAINING ABILITIES ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)

