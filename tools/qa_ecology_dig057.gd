extends "res://tools/qa_cave035_combat.gd"
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var w:=W.new()
	w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	w.setup(20261204)
	var c:Dictionary=w.caves["burrow:0001"]
	var a:Dictionary=w.animals.get(c.owner,{})
	if a.is_empty():
		for p in w.animals.values():
			if p.species_id=="RATTATA": a=p; break
	if a.is_empty(): quit(1); return
	var u=w.individual.unit(a); u.learn_move("DIG"); a.merge(u.state,true)
	a.hunger=5.0; a.thirst=5.0; a.energy=98.0
	a.cell=c.portals[0].surface.duplicate()
	check(C.enter(w,a,c.id,0),"actual cave entry")
	var here:=Vector2i(4,7); var target:=Vector2i(4,6)
	a.underground.cell=C.xy(here)
	check(C.floor_clear(c,a,M.point(a)) and C.tile(c,target).is_empty(),"actual solid adjacent earth")
	check(not C.excavate(w,a,c.id,Vector2i(0,0)),"remote and boundary digging denied")
	var energy:=Stamina.units(a); var tiles:int=c.tiles.size()
	check(C.excavate(w,a,c.id,target) and c.dig.work==10 and Stamina.units(a)==energy-240,"one paid native dig step")
	check(not C.excavate(w,a,c.id,target) and c.dig.work==10,"same tick work cannot duplicate")
	var saved:=clone(w); check(saved!=null,"partial paid excavation restores")
	for i in range(2):
		for j in range(60):
			Stamina.step(a)
			if saved!=null: Stamina.step(saved.animals[a.uid])
		w.minute+=5
		check(C.excavate(w,a,c.id,target),"next legal five minute dig step")
		if saved!=null:
			saved.minute+=5; C.excavate(saved,saved.animals[a.uid],c.id,target)
	check(c.tiles.size()==tiles+1 and not C.tile(c,target).is_empty() and c.dig.is_empty() and Stamina.units(a)==energy-720,"one physical tile opens after 15 minutes and exactly 12 SP")
	check(saved!=null and norm(saved.snapshot())==norm(w.snapshot()) and clone(w)!=null,"deterministic real earth work")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="skill_excavation": e.data.work_after+=5; break
	var verify:=clone(w)
	check(verify!=null and not verify.restore(bad),"forged work receipt rejected in compatible world")
	check(w.events.any(func(e):return e.kind=="burrow_excavated" and e.uid==a.uid and e.data.minutes==15 and e.data.work==30),"receipt distinguishes labor minutes from earth work")
	print("DIG057_QA ",checks," failed=",failed)
	quit(1 if failed else 0)
