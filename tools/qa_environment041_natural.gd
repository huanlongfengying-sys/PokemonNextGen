extends "res://tools/qa_environment039.gd"
const Store=preload("res://runtime/realtime_save.gd")
func source_fingerprint()->String:
	var paths:Array[String]=[]
	for directory in ["res://runtime/ecology","res://runtime/ecology/data"]:
		for file in DirAccess.get_files_at(directory):
			if file.get_extension() in ["gd","gdshader","json","png","txt"]: paths.append(directory+"/"+file)
	paths.append_array(["res://runtime/pokemon_individual.gd","res://runtime/pokemon_catalog.gd","res://tools/qa_environment041_natural.gd"])
	paths.sort()
	var signature:=""
	for p in paths: signature+=p+":"+FileAccess.get_sha256(p)+"\n"
	return signature.sha256_text()
func stock(w:W,kind:String)->int:
	var total:=0
	for r in w.resources.values():
		if r.kind==kind: total+=int(r.stock)
	return total
func water(w:W)->int:
	var n:=stock(w,"water")
	for a in w.animals.values():
		for f in ["bird_carry","cave_food"]:
			var pack:Dictionary=a.get(f,{})
			if pack.get("kind")=="water": n+=int(pack.amount)
	for c in w.caves.values():
		for pack in c.cache:
			if pack.kind=="water": n+=int(pack.amount)
	return n
func count(w:W,key:String)->int: return int(w.totals.get(key,0))
func _initialize()->void:
	var seed:=20261204; var days:=2; var stop_day:=0; var journal_id:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed=int(arg.get_slice("=",1))
		if arg.begins_with("--days="): days=clampi(int(arg.get_slice("=",1)),1,90)
		if arg.begins_with("--stop-day="): stop_day=clampi(int(arg.get_slice("=",1)),1,90)
		if arg.begins_with("--journal="): journal_id=arg.get_slice("=",1)
	var w:=world(seed)
	var initial:Dictionary={}
	for k in ["tree","flower","grass","shrub"]: initial[k]=stock(w,k)
	var initial_water:=water(w)
	var severe:=0; var errors:=0
	var deaths:Dictionary={}
	var start_tick:=0
	var journal:RefCounted
	var fingerprint:=""
	if journal_id!="":
		if not journal_id.is_valid_identifier(): push_error("Invalid isolated QA journal id"); quit(2); return
		journal=Store.new("res://.environment-046/"+journal_id+".json")
		fingerprint=source_fingerprint()
		for candidate in journal.candidates():
			var s:Dictionary=candidate.state
			if s.get("fingerprint")!=fingerprint or s.get("seed")!=seed or s.get("days")!=days or not w.restore(s.get("world")): continue
			start_tick=int(s.tick); initial=s.initial; initial_water=int(s.initial_water)
			severe=int(s.severe); errors=int(s.errors); deaths=s.deaths
			checks=int(s.checks); failed=int(s.failed); journal.adopt(candidate)
			print("RESUME tick=",start_tick," minute=",w.minute," source=",fingerprint)
			break
		if start_tick==0 and journal.has_history(): push_error("No compatible exact-source checkpoint"); quit(2); return
	for i in range(start_tick,days*288):
		for j in range(int(w.realtime_clock_steps()/48)): w.advance_realtime(0.8)
		for a in w.animals.values():
			if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95): severe+=5
			if not a.alive and not deaths.has(a.uid):
				var meat:Dictionary=a.get("meat",{})
				deaths[a.uid]=meat.get("cause","untraced")
				print("DEATH ",a.uid," minute=",w.minute," cause=",deaths[a.uid]," killer=",meat.get("killer",""))
		var expected:=initial_water+count(w,"water_growth")-count(w,"water_drunk")-count(w,"soil_water_draw")-count(w,"bird_water_lost")-count(w,"cave_water_lost")
		if water(w)!=expected:
			errors+=1
			if errors<=3: print("WATER_MISMATCH minute=",w.minute," expected=",expected," actual=",water(w))
		for row in [["tree","leaf_growth","leaf_eaten","leaf_lost","nest_leaf_used"],["flower","nectar_growth","nectar_eaten","nectar_lost",""],["grass","grass_growth","grass_eaten","grass_lost",""],["shrub","shrub_growth","","shrub_lost",""]]:
			var expected_stock:int=int(initial[row[0]])+count(w,row[1])-count(w,row[2])-count(w,row[3])-count(w,row[4])
			if stock(w,row[0])!=expected_stock:
				errors+=1
				if errors<=3: print("STOCK_MISMATCH ",row[0]," minute=",w.minute," expected=",expected_stock," actual=",stock(w,row[0]))
		if (i+1)%288==0:
			var c:=clone(w)
			check(c!=null,"day "+str((i+1)/288)+" whole snapshot restores")
			print("DAY ",(i+1)/288," severe=",severe," deaths=",deaths," balance_errors=",errors)
			if journal!=null:
				var committed:bool=journal.commit({"fingerprint":fingerprint,"seed":seed,"days":days,"tick":i+1,"world":w.snapshot(),"initial":initial,"initial_water":initial_water,"severe":severe,"errors":errors,"deaths":deaths,"checks":checks,"failed":failed})
				if not committed: push_error("QA checkpoint commit failed"); quit(2); return
			if stop_day>0 and (i+1)/288>=stop_day and i+1<days*288:
				print("CHECKPOINT_ONLY day=",stop_day," target=",days," no final verdict")
				quit(2); return
	check(severe==0,"no severe hunger/thirst")
	check(errors==0,"all water and four plant stock balances exact every tick")
	check(not deaths.values().has("untraced"),"all observed deaths have actual causes")
	print("ENV041_NATURAL seed=",seed," days=",days," severe=",severe," balance_errors=",errors," deaths=",deaths," checks=",checks," failed=",failed)
	quit(1 if failed else 0)
