extends "res://tools/qa_ecology_realtime_tackle.gd"
func run()->void:
	var w:=Model.new(); w.configure_kanto_test_profile(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.environment_enabled=true; w.caves_enabled=true; w.bird_family_enabled=true; w.rodent_family_enabled=true; w.setup()
	check(w.KantoTrialMap.install_founders(w),"fresh 316 actual founders")
	if failures.size()>0: quit(1); return
	var begin:=Time.get_ticks_msec()
	var periods:=1 if "--first-tick" in OS.get_cmdline_user_args() else 3
	for i in range(periods):
		for j in range(w.realtime_clock_steps()/48): w.advance_realtime(0.8)
		print("NATURAL_TICK ",w.minute," population=",w.animals.size()," wall_ms=",Time.get_ticks_msec()-begin)
	check(w.minute==periods*5,"full continuous scheduler advances %d minutes" % (periods*5))
	check(w.animals.values().all(func(a):return w.Motor.valid_position(w,a)),"all actor positions valid")
	var c:=Model.new(); c.configure_kanto_test_profile(); c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true; c.environment_enabled=true; c.caves_enabled=true; c.bird_family_enabled=true; c.rodent_family_enabled=true
	check(c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"live full population restore")
	print("SCOPE56_NATURAL ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)