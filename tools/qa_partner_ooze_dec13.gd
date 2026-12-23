extends "res://tools/qa_partner_cycles_dec12.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func coastal_world()->Model:
	for y in range(-8,9):
		for x in range(-8,9):
			var id:="%d,%d"%[x,y]
			if S.Atlas.tile(id).biome=="coast":return S.create_at_epoch(id,480*96)
	return null
func encounter(move:String)->void:
	var w:=coastal_world()
	if w==null:check(false,"coast generation");return
	var a:Dictionary={};var b:Dictionary={}
	var probe={"species_id":"TENTACOOL"}
	for raw in w.water_cells.values():
		var p:=w.pos(raw)
		if not w.Entities.Basins.supports(w,probe,p):continue
		if not w.inside(p) or w.animals.values().any(func(v):return w.distance(w.pos(v.cell),p)<5):continue
		for d in w.DIRS:
			var q:=p+d*2
			if not w.walkable(q) or w.Entities.liquid_at(w,q):continue
			if not w.Habitat.sight_clear(w,Vector3(q.x*32,q.y*32,8),Vector3(p.x*32,p.y*32,8)):continue
			b=make(w,p,"TENTACOOL","LIQUIDOOZE","ACID")
			a=make(w,q,"BULBASAUR","OVERGROW",move)
			break
		if not b.is_empty() and not a.is_empty():break
	if a.is_empty() or b.is_empty():check(false,"native placement "+move);return
	w.individual.update_level(b,35);b.hp=Vitals.maximum(b)
	w.Trainer.register(w,w.Trainer.PLAYER,10);w.Trainer.bind(w,a,w.Trainer.PLAYER,"POKEBALL",false);friendly(a,b,w)
	var s:Dictionary={}
	if Combat.start_spatial(w,a,b,w.Trainer.PLAYER):s=w.duels[w.duel_of(a.uid)]
	check(not s.is_empty(),"native ooze encounter "+move)
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move",move,b.uid).ok,"legal paid order "+move)
	if move=="GIGADRAIN":
		var d:=contact(w,s,a)
		var rows:=w.recent_events("skill_vital_exchange")
		print("OOZE_HIT ",JSON.stringify(d)," ",JSON.stringify(rows))
		check(not d.is_empty() and d.damage>0 and not rows.is_empty() and rows.back().data.get("liquid_ooze")==b.uid and rows.back().data.after<rows.back().data.before,"direct damage drains the attacker instead")
	else:
		advance(w,s,500)
		var rows:=w.recent_events("skill_target_condition_pulse")
		print("OOZE_SEED ",JSON.stringify(rows))
		check(rows.any(func(e):return e.uid==b.uid and e.data.get("liquid_ooze",false) and e.data.gain.after<e.data.gain.before),"native seed pulse reverses actual transfer")
	check(S.restore_native(w.get_meta("region_id"),JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"ooze canonical restore "+move)
func run()->void:
	encounter("GIGADRAIN");encounter("LEECHSEED")
	print("OOZE_RESULT ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
