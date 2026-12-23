extends "res://tools/qa_partner_cycles_dec12.gd"
# Preserve the real nocturnal activity gate in the existing fixture.
func fresh()->Model:
	var w:=super.fresh()
	if "--night" in OS.get_cmdline_user_args():w.minute=60
	return w
func recoil_case(ability:String)->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"CLEFAIRY",ability,"DOUBLEEDGE")
	var b:=make(w,p+Vector2i.RIGHT*2,"CLEFAIRY","CUTECHARM","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"placement");return
	w.individual.update_level(b,35);b.hp=Vitals.maximum(b)
	var s:=duel(w,a,b)
	check(not s.is_empty(),"recoil encounter "+ability)
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","DOUBLEEDGE",b.uid).ok,"paid legal attack")
	var d:=contact(w,s,a)
	var rows:=w.recent_events("skill_vital_exchange")
	print("GUARD_RECOIL ",ability," ",JSON.stringify(rows))
	check(not d.is_empty() and d.damage>0 and not rows.is_empty() and (rows.back().data.get("magic_guard",false) and rows.back().data.before==rows.back().data.after if ability=="MAGICGUARD" else rows.back().data.after<rows.back().data.before),"actual recoil contrast "+ability)
	check(clone(w)!=null,"restore "+ability)
func run()->void:
	recoil_case("MAGICGUARD");recoil_case("CUTECHARM")
	print("MAGIC_GUARD_RESULT ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
