extends "res://tools/qa_partner_cycles_dec12.gd"
func sturdy_test()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"MANKEY","VITALSPIRIT","KARATECHOP")
	var b:=make(w,p+Vector2i.RIGHT,"GEODUDE","STURDY","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"sturdy placement");return
	w.individual.update_level(a,60);a.hp=Vitals.maximum(a)
	b.held_item="FOCUSSASH"
	var s:=duel(w,a,b)
	check(not s.is_empty(),"sturdy native battle")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","KARATECHOP",b.uid)
	var d:=contact(w,s,a)
	print("STURDY ",JSON.stringify(d)," ",JSON.stringify(w.recent_events("ability_sturdy")))
	check(not d.is_empty() and b.hp==1 and b.held_item=="FOCUSSASH" and w.recent_events("ability_sturdy").size()==1,"actual lethal hit preserves one HP without wasting sash")
	check(clone(w)!=null,"sturdy history restores")
func sound_test()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"JIGGLYPUFF","CUTECHARM","HYPERVOICE")
	var b:=make(w,p+Vector2i.RIGHT,"MRMIME","SOUNDPROOF","POUND")
	if a.is_empty() or b.is_empty():check(false,"soundproof placement");return
	var s:=duel(w,a,b)
	check(not s.is_empty(),"soundproof native battle")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	var hp:int=b.hp
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","HYPERVOICE",b.uid)
	var d:=contact(w,s,a)
	print("SOUNDPROOF ",JSON.stringify(d))
	check(not d.is_empty() and d.damage==0 and b.hp==hp and Stamina.valid_cost(d,d.move),"paid sound damage blocked")
	check(clone(w)!=null,"soundproof history restores")
func run()->void:
	sturdy_test();sound_test()
	print("STURDY_SOUND ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
