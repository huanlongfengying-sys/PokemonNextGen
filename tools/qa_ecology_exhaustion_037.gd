extends "res://tools/qa_ecology_unified_motion.gd"

func run()->void:
	var w:=fixture()
	w.minute=420
	var a:=add(w,"PIDGEOTTO",Vector2i(54,20))
	check(not a.is_empty(),"reproduced exhausted bird at original failure cell")
	if a.is_empty(): quit(1); return
	a.energy=0.0; a.thirst=85.338; a.hunger=36.16; a.sleep_pressure=69.92
	var origin:=location(w,a)
	var water_before:int=w.totals.water_drunk
	var ground:=w.pos(a.cell)
	check(not Motor.queue_space(w,a,origin+Vector3(0,0,36),ground,0,true,"fly"),"empty SP cannot start another takeoff")
	w.tick_animal(a)
	check(a.activity=="sleep" and a.energy>0 and a.energy<2 and location(w,a)==origin,"actual grounded sleep restores only earned SP")
	var restored:=clone(w)
	check(restored!=null and norm(restored.snapshot())==norm(w.snapshot()),"exhausted rest persists through save")
	var initial_hp:int=a.hp; var minimum_hp:int=a.hp
	var no_invalid:=true
	var recovered:=false
	for i in range(96):
		for sub in range(int(w.realtime_clock_steps()/48)): w.advance_realtime(0.8)
		minimum_hp=mini(minimum_hp,int(a.hp))
		if not Motor.valid_position(w,a): no_invalid=false
		if int(w.totals.water_drunk)>water_before and a.thirst<60:
			recovered=true; break
	check(no_invalid,"exhaustion recovery does not teleport")
	check(recovered and a.alive and minimum_hp==initial_hp,"bird actually reaches water and drinks before critical damage")
	check(a.energy>=0 and a.energy<=100 and clone(w)!=null,"recovered unified state is save-valid")
	print("EXHAUSTION_QA ",checks," failed=",failures," thirst=",a.thirst," energy=",a.energy," elapsed=",w.minute-420)
	quit(0 if failures.is_empty() else 1)
