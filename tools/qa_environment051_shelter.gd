extends "res://tools/qa_environment049.gd"

func travel_case()->void:
	var w:=fixture()
	var a:Dictionary={}
	for r in w.resources.values():
		if r.kind!="log": continue
		for d in [Vector2i(3,0),Vector2i(-3,0),Vector2i(0,3),Vector2i(0,-3)]:
			var p:Vector2i=w.pos(r.cell)+d
			if not w.walkable(p): continue
			a=animal(w,"CATERPIE",p)
			if a.is_empty(): continue
			a.energy=30.0; a.hunger=10.0; a.thirst=10.0
			if w.Entities.More.seek_shelter(w,a) and (a.has("rt_walk") or a.has("rt_space")):
				break
			w.animals.erase(a.uid); a={}
		if not a.is_empty(): break
	check(not a.is_empty(),"log neighbourhood supplies a real shelter route")
	if a.is_empty(): return
	var start:Vector2i=w.pos(a.cell)
	var initial:float=a.energy
	check(a.energy<=initial and w.pos(a.cell)==start,"travel grants no remote rest credit")
	check(clone(w)!=null,"in-flight shelter route restores")
	var arrived:=false
	for i in range(12):
		if not settle(w,a,4800): break
		if w.pos(a.cell)!=start: arrived=true
		w.minute+=5
		var before:float=a.energy
		if w.Entities.More.opportunistic(w,a) and a.activity=="rest":
			check(a.energy>before,"physical shelter contact restores energy")
			break
		if not a.has("rt_walk") and not a.has("rt_space") and a.activity!="rest":
			w.Entities.More.seek_shelter(w,a)
	check(arrived and a.activity=="rest","shelter route traversed before resting")
	check(audit(w) and clone(w)!=null,"shelter contact preserves stock and save")

func contact_case()->void:
	var w:=fixture()
	for kind in ["log","moss","reed"]:
		var r:Dictionary=first(w,kind)
		var a:Dictionary=near_actor(w,r,"CATERPIE")
		check(not a.is_empty(),kind+" has a physical approach cell")
		if a.is_empty(): continue
		a.energy=30.0; a.hunger=10.0; a.thirst=10.0
		var stock:int=r.stock
		check(w.Entities.More.work(w,a,r,"rest") and a.energy>30.0 and r.stock==stock,kind+" rests without creating stock")
		check(not w.Entities.More.work(w,a,r,"rest"),kind+" prevents same-minute duplicate rest")
		w.minute+=5
	check(audit(w) and clone(w)!=null,"three shelter resources and exact balances restore")

func depletion_case()->void:
	var w:=fixture()
	var r:Dictionary=first(w,"log")
	var a:Dictionary=near_actor(w,r,"RATICATE")
	check(not a.is_empty(),"log can be reached for paid material harvest")
	if a.is_empty(): return
	var initial:int=r.stock
	var taken:=0
	for i in range(initial):
		if not w.Materials.pick(w,a,r,"wood",1): break
		w.Materials.lose(w,a,"shelter_depletion_test")
		taken+=1
		w.minute+=5
	a.energy=30.0; a.hunger=10.0; a.thirst=10.0
	check(taken==initial and r.stock==0 and r.environment.health==0.0,"real material packets deplete and remove log shelter")
	check(not w.Entities.More.work(w,a,r,"rest"),"depleted log gives no rest credit")
	check(audit(w) and clone(w)!=null,"depleted log and paid material loss restore")

func _initialize()->void:
	travel_case(); contact_case(); depletion_case()
	print("ENV051_SHELTER ",checks," failed=",failed)
	quit(1 if failed else 0)
