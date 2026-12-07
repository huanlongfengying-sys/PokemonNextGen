extends "res://tools/qa_environment041_natural.gd"
func _initialize()->void:
	var days:=30; var seed:=20261204; var full:=true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--days="): days=clampi(int(arg.get_slice("=",1)),1,90)
		if arg.begins_with("--seed="): seed=int(arg.get_slice("=",1))
		if arg=="--grid": full=false
	var w:=W.new()
	w.environment_enabled=true; w.caves_enabled=true; w.bird_family_enabled=true; w.rodent_family_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true
	w.continuous_ground_enabled=full; w.continuous_space_enabled=full
	w.setup(seed)
	var initial:Dictionary={}
	for k in ["tree","flower","grass","shrub"]: initial[k]=stock(w,k)
	var initial_water:=water(w)
	var errors:=0; var severe:=0; var deaths:Dictionary={}; var begin:=Time.get_ticks_msec()
	var lowest:=100.0; var highest:=0.0
	for i in range(days*288):
		for j in range(int(w.realtime_clock_steps()/48)): w.advance_realtime(0.8)
		var expected:=initial_water+count(w,"water_growth")-count(w,"water_drunk")-count(w,"soil_water_draw")-count(w,"bird_water_lost")-count(w,"cave_water_lost")
		if water(w)!=expected: errors+=1
		for row in [["tree","leaf_growth","leaf_eaten","leaf_lost","nest_leaf_used"],["flower","nectar_growth","nectar_eaten","nectar_lost",""],["grass","grass_growth","grass_eaten","grass_lost",""],["shrub","shrub_growth","","shrub_lost",""]]:
			var expected_stock:int=int(initial[row[0]])+count(w,row[1])-count(w,row[2])-count(w,row[3])-count(w,row[4])
			if stock(w,row[0])!=expected_stock: errors+=1
		if not w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil) or not w.Entities.Next.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves) or not w.Materials.valid_balance(w,w.animals,w.caves,w.totals): errors+=1
		for a in w.animals.values():
			if not a.alive:
				if not deaths.has(a.uid): deaths[a.uid]=a.get("meat",{}).get("cause","untraced")
				continue
			if not a.is_egg and (a.hunger>=95 or a.thirst>=95): severe+=5
			if not w.Entities.Thermal.valid(a) or not w.Motor.valid_position(w,a): errors+=1
			lowest=minf(lowest,float(a.get("body_temperature",26.0))); highest=maxf(highest,float(a.get("body_temperature",26.0)))
		if (i+1)%288==0:
			var c:=W.new()
			c.environment_enabled=true; c.caves_enabled=true; c.bird_family_enabled=true; c.rodent_family_enabled=true; c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=full; c.continuous_space_enabled=full
			var snap:=w.snapshot()
			var restored:=c.restore(JSON.parse_string(JSON.stringify(snap)))
			check(restored,"day "+str((i+1)/288)+" complete snapshot restores")
			if not restored:
				var file:=FileAccess.open("res://.environment-054/natural_rejected_"+str(full)+".json",FileAccess.WRITE); file.store_string(JSON.stringify(snap)); file.close()
				quit(1); return
			print("DAY ",(i+1)/288," population=",w.animals.values().filter(func(a):return a.alive).size()," severe=",severe," deaths=",deaths," balance_errors=",errors," elapsed_ms=",Time.get_ticks_msec()-begin)
			if errors>0:
				quit(1); return
	check(errors==0,"all old and new stock categories, material balance, motion and temperature valid every tick")
	check(severe==0,"no severe hunger or thirst")
	check(not deaths.values().has("untraced"),"all observed deaths traced")
	var flows:Dictionary={}
	for k in w.totals:
		if str(k).begins_with("habitat053_"): flows[k]=w.totals[k]
	print("FLOWS ",flows," TEMPERATURE ",lowest,"..",highest)
	print("ENV054_NATURAL ",checks," failed=",failed," days=",days," continuous=",full," severe=",severe," deaths=",deaths," balances=",errors)
	quit(1 if failed else 0)
