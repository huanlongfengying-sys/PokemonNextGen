extends "res://tools/qa_pidgey_family.gd"
func run()->void:
	var w:=world()
	var seed:=stock(w,"seed"); var water:=stock(w,"water")
	var severe:=0; var invalid:=0; var noticed:Dictionary={}; var fled:Dictionary={}
	for i in range(288):
		for sub in range(w.realtime_clock_steps()/48): w.advance_realtime(0.8)
		for a in w.animals.values():
			if a.alive and (a.hunger>=95 or a.thirst>=95): severe+=5
			if not Motor.valid_position(w,a): invalid+=1
			if a.get("defense",{}).get("kind") in ["enemy","predator"]:
				noticed[a.uid]=true
				if a.has("rt_walk") or a.has("rt_space") or w.Defense.concealed(w,a): fled[a.uid]=true
	var carried_seed:=0; var carried_water:=0
	for a in w.animals.values():
		var pack:Dictionary=a.get("bird_carry",{})
		if pack.get("kind")=="seed": carried_seed+=int(pack.amount)
		if pack.get("kind")=="water": carried_water+=int(pack.amount)
	check(noticed.size()>0 and fled.size()>0,"naturally occurring unselected enemy avoidance")
	check(stock(w,"seed")+carried_seed==seed+int(w.totals.get("seed_growth",0))-int(w.totals.get("seed_eaten",0))-int(w.totals.get("bird_seed_lost",0))-int(w.totals.get("seed_germinated",0)),"one-day mixed seed conservation")
	check(stock(w,"water")+carried_water==water+int(w.totals.get("water_growth",0))-int(w.totals.water_drunk)-int(w.totals.get("bird_water_lost",0)),"one-day mixed water conservation")
	check(severe==0 and invalid==0,"no severe deprivation or invalid position with proactive avoidance")
	var c:=clone(w)
	check(c!=null and norm(c.snapshot())==norm(w.snapshot()),"whole mixed world saves after one day")
	print("ENEMY_NATURAL noticed=",noticed.size()," fled=",fled.size()," severe=",severe," invalid=",invalid," totals=",JSON.stringify(w.totals)," checks=",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
