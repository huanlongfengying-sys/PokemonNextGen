extends "res://tools/qa_environment041_natural.gd"
func _initialize()->void:
	var w:=world(20261204)
	var days:=2
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--days="): days=clampi(int(arg.get_slice("=",1)),1,30)
	var initial:Dictionary={}
	for k in ["tree","flower","grass","shrub"]: initial[k]=stock(w,k)
	var initial_water:=water(w)
	var errors:=0; var severe:=0; var deaths:Dictionary={}
	for i in range(days*288):
		for j in range(int(w.realtime_clock_steps()/48)): w.advance_realtime(0.8)
		for a in w.animals.values():
			if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95): severe+=5
			if not a.alive and not deaths.has(a.uid): deaths[a.uid]=a.get("meat",{}).get("cause","untraced")
		var expected:=initial_water+count(w,"water_growth")-count(w,"water_drunk")-count(w,"soil_water_draw")-count(w,"bird_water_lost")-count(w,"cave_water_lost")
		if water(w)!=expected: errors+=1
		for row in [["tree","leaf_growth","leaf_eaten","leaf_lost","nest_leaf_used"],["flower","nectar_growth","nectar_eaten","nectar_lost",""],["grass","grass_growth","grass_eaten","grass_lost",""],["shrub","shrub_growth","","shrub_lost",""]]:
			var expected_stock:int=int(initial[row[0]])+count(w,row[1])-count(w,row[2])-count(w,row[3])-count(w,row[4])
			if stock(w,row[0])!=expected_stock: errors+=1
		if not w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil): errors+=1
		if not w.Materials.valid_balance(w,w.animals,w.caves,w.totals): errors+=1
		if (i+1)%288==0:
			check(clone(w)!=null,"day "+str((i+1)/288)+" whole snapshot restores")
			print("DAY ",(i+1)/288," severe=",severe," deaths=",deaths," balance_errors=",errors)
	check(errors==0,"13 resource stock categories and existing material owner reconcile every tick")
	check(severe==0,"no severe hunger/thirst")
	check(not deaths.values().has("untraced"),"all deaths traced")
	var flows:Dictionary={}
	for k in w.totals:
		if str(k).begins_with("habitat049_"): flows[k]=w.totals[k]
	print("NATURAL_HABITAT_FLOWS ",flows)
	print("ENV049_NATURAL ",checks," failed=",failed," days=",days," severe=",severe," deaths=",deaths," balance_errors=",errors)
	quit(1 if failed else 0)
