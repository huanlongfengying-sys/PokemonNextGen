extends "res://tools/qa_ecology_water_contact.gd"
const Energy=preload("res://runtime/ecology/ecology_energy_mastery.gd")
func run()->void:
	var w:=fixture(); var a:Dictionary={}; var site:Dictionary={}
	for p in w.banks:
		var probe:Dictionary={"uid":"probe","species_id":"CATERPIE","is_egg":false,"size_value":0.5,"attached":""}
		var candidate:=Motor.Contact.water_site(w,probe,p,w.water_cells)
		if candidate.is_empty() or not Space.landing_clear(w,probe,p) or not Motor.clear(w,probe,Vector2(p)*32,candidate.stand):continue
		var uid:=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
		if uid=="":continue
		a=w.animals[uid];a.size_value=0.5;a.hunger=0;a.thirst=75;a.energy=98;a.hp=Vitals.maximum(a);a.hp_residual=0.0;a.activity="rest";site=candidate;break
	check(not a.is_empty(),"real water bank fixture")
	if a.is_empty():quit(1);return
	var stock:int=w.resources["water:pond"].stock
	w.drink(a)
	check(Energy.row(a,"WATER").is_empty() and w.resources["water:pond"].stock==stock,"no energy insight before consumption")
	for i in range(3000):
		Motor.advance_space(w,a)
		if not a.has("rt_space"):break
	w.drink(a)
	var r:=Energy.row(a,"WATER")
	check(w.resources["water:pond"].stock<stock and int(r.get("understanding",0))==1,"real water consumption grants insight")
	check(int(r.get("control",-1))==0 and int(r.get("output",-1))==0 and not Energy.qualified(w,a,"WATER"),"contact cannot grant incompatible energy generation")
	var c:=fixture();var snap:=w.snapshot()
	check(c.restore(JSON.parse_string(JSON.stringify(snap))) and norm(c.snapshot())==norm(snap),"environment proof survives canonical restore")
	print("ENERGY_ENV_QA ",checks," failed=",failures);quit(0 if failures.is_empty() else 1)
