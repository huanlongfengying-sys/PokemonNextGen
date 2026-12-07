extends "res://tools/qa_ecology_unified_motion.gd"
func run()->void:
	food_case("PIKACHU","seed")
	food_case("BEEDRILL","flower")
	var w:=fixture()
	var a:Dictionary={}
	for r in w.resources.values():
		if r.kind!="water": continue
		for y in range(1,w.map_height-1):
			for x in range(1,w.map_width-1):
				var p:=Vector2i(x,y)
				var probe:Dictionary={"uid":"probe","species_id":"PIKACHU","is_egg":false,"size_value":0.5,"attached":""}
				var site:=Motor.Contact.water_site(w,probe,p,w.water_cells)
				if site.is_empty() or not Space.landing_clear(w,probe,p) or not Motor.clear(w,probe,Vector2(p)*32.0,site.stand): continue
				a=add(w,"PIKACHU",p)
				if not a.is_empty(): break
			if not a.is_empty(): break
		if not a.is_empty(): break
	check(not a.is_empty(),"new body has measured legal water contact")
	if not a.is_empty():
		a.thirst=75; var initial:int=w.resources["water:pond"].stock
		for i in range(25):
			w.drink(a)
			if w.resources["water:pond"].stock<initial: break
			if a.has("rt_space"): finish(w,a)
			elif a.has("rt_walk"):
				for j in range(500):
					Motor.advance_walk(w,a)
					if not a.has("rt_walk"): break
			w.minute+=5
		check(w.resources["water:pond"].stock<initial and a.thirst<75,"actual water debited at mouth contact")
		check(clone(w)!=null,"real consumption snapshot reload")
	print("CAP073_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
