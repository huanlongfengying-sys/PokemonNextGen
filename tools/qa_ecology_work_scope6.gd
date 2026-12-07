extends "res://tools/qa_ecology_material045.gd"
func run()->void:
	var w:=fresh(); var a:=add_actor(w,point(w),0.5)
	var bank:=Vector2i(-1,-1); var plant:Dictionary={}
	for p in w.banks:
		if not w.DIRS.any(func(d):return w.Entities.potable_at(w,p+d)): continue
		for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var r:Dictionary=w.resources.get(w.resource_at(p+d),{})
			if r.get("kind") in w.Entities.PLANTS and r.has("environment"):
				bank=p; plant=r; break
		if not plant.is_empty(): break
	check(not plant.is_empty(),"native actual rooted plant beside water")
	if plant.is_empty(): quit(1); return
	a.cell=w.xy(bank); a.activity="rest"
	var soil:Dictionary=w.soil[w.key(w.pos(plant.cell))]; soil.moisture=15
	check(not w.SkillWork.irrigate(w,a),"unlearned work does not create resources")
	var unit=w.individual.unit(a); unit.learn_move("WATERPULSE"); a.merge(unit.state,true)
	var water:int=w.resources["water:pond"].stock; var energy:=Stamina.units(a)
	check(w.SkillWork.irrigate(w,a),"actual learned skill irrigates reachable dry rooted plant")
	check(w.resources["water:pond"].stock==water-1 and soil.moisture==19 and Stamina.units(a)==energy-960,"native water and SP debits with actual soil gain")
	check(not w.SkillWork.irrigate(w,a),"cannot immediately repeat work")
	check(copy_env(w)!=null,"work receipt and world restore")
	var f:=fresh(); var b:=add_actor(f,point(f),0.5)
	var site:Vector2i=f.banks[0]; b.cell=f.xy(site); b.activity="rest"; b.thirst=75; b.hunger=10
	var frozen:Dictionary={}; for d in f.DIRS: if f.water_cells.has(f.key(site+d)): frozen[f.key(site+d)]=f.minute+120
	f.resources["water:pond"].environment.frozen=frozen
	check(not frozen.is_empty() and not f.SkillWork.thaw(f,b),"unlearned thaw rejected")
	var u=f.individual.unit(b); u.learn_move("EMBER"); b.merge(u.state,true)
	var before:=Stamina.units(b); var count:=frozen.size(); var stock:int=f.resources["water:pond"].stock
	check(f.SkillWork.thaw(f,b),"learned heat opens frozen drinking point")
	check(f.resources["water:pond"].environment.get("frozen",{}).size()==count-1 and Stamina.units(b)==before-840 and f.resources["water:pond"].stock==stock,"thaw pays SP and preserves water")
	check(copy_env(f)!=null,"thaw receipt and restore")
	print("WORK_SCOPE6_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
