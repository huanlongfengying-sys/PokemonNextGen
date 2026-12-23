extends "res://tools/qa_partner_growth_dec13.gd"
func trial(ability:String)->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"BULBASAUR","OVERGROW","LEECHSEED")
	var b:=make(w,p+Vector2i.RIGHT*2,"CLEFAIRY",ability,"TACKLE")
	if a.is_empty() or b.is_empty():check(false,"placement");return
	w.individual.update_level(b,25);b.hp=Vitals.maximum(b)
	w.continuous_space_enabled=true;w.Trainer.register(w,w.Trainer.PLAYER,10);w.Trainer.bind(w,a,w.Trainer.PLAYER,"POKEBALL",false);friendly(a,b,w)
	var s:Dictionary={}
	if Combat.start_spatial(w,a,b,w.Trainer.PLAYER):s=w.duels[w.duel_of(a.uid)]
	if s.is_empty():check(false,"battle admission");return
	RT.Command.bind_direct(w,b.uid)
	a.hp-=3
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","LEECHSEED",b.uid).ok,"legal seed release")
	var d:=result_for(w,s,a,"LEECHSEED")
	if d.is_empty():check(false,"seed contact");return
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"tactic","defend")
	advance(w,s,130)
	var rows:=w.recent_events("skill_target_condition_pulse")
	print("INDIRECT ",ability," ",JSON.stringify(rows))
	check(rows.any(func(e):return e.uid==b.uid and (e.data.get("target_magic_guard",false) and e.data.before==e.data.after and e.data.gain.before==e.data.gain.after if ability=="MAGICGUARD" else e.data.before>e.data.after)),"actual periodic damage contrast")
	var restored:=Model.new()
	restored.spatial_motion_enabled=true;restored.realtime_combat_enabled=true;restored.continuous_ground_enabled=true;restored.continuous_space_enabled=true;restored.individual.load_kanto()
	var ok:=restored.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
	if not ok:diagnostics(w)
	check(ok,"periodic receipt restores")
func run()->void:
	trial("MAGICGUARD");trial("CUTECHARM")
	print("INDIRECT_RESULT ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
