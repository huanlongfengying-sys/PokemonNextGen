extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
func _initialize()->void: call_deferred("run")
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func stock(w:Model,k:String)->int:
	var sum:=0
	for r in w.resources.values():
		if r.kind==k: sum+=int(r.stock)
	return sum
func water_stock(w:Model)->int:
	var n:=stock(w,"water")
	for a in w.animals.values():
		for f in ["bird_carry","cave_food"]:
			var pack:Dictionary=a.get(f,{})
			if pack.get("kind")=="water": n+=int(pack.amount)
	for c in w.caves.values():
		for pack in c.cache:
			if pack.kind=="water": n+=int(pack.amount)
	return n
func count(w:Model,key:String)->int: return int(w.totals.get(key,0))
func run()->void:
	var full:bool="continuous" in OS.get_cmdline_user_args()
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=full; w.continuous_space_enabled=full; w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.setup(20261203)
	for row in [["WEEDLE",Vector2i(15,15)],["PIKACHU",Vector2i(19,20)],["SPEAROW",Vector2i(23,23)],["BEEDRILL",Vector2i(32,20)],["FEAROW",Vector2i(36,25)]]:
		if w.spawn(row[0],row[1],"FEMALE",false,[],true)=="": print("NEW_SPECIES_SPAWN_FAILED ",row[0]); quit(1); return

	var leaf:=stock(w,"tree"); var water:=water_stock(w); var nectar:=stock(w,"flower"); var bad:=0; var severe:=0; var checked:=0
	var grass:=stock(w,"grass"); var shrub:=stock(w,"shrub"); var balance_errors:=0
	var severe_by:Dictionary={}; var days:=3; var begin:=Time.get_ticks_msec()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("days="): days=clampi(int(arg.substr(5)),1,90)
	for i in range(days*288):
		for sub in range(w.realtime_clock_steps()/48): w.advance_realtime(0.8)
		var balanced:=water_stock(w)==water+count(w,"water_growth")-count(w,"water_drunk")-count(w,"soil_water_draw")-count(w,"bird_water_lost")-count(w,"cave_water_lost") and stock(w,"tree")==leaf+count(w,"leaf_growth")-count(w,"leaf_eaten")-count(w,"leaf_lost")-count(w,"nest_leaf_used") and stock(w,"flower")==nectar+count(w,"nectar_growth")-count(w,"nectar_eaten")-count(w,"nectar_lost") and stock(w,"grass")==grass+count(w,"grass_growth")-count(w,"grass_eaten")-count(w,"grass_lost") and stock(w,"shrub")==shrub+count(w,"shrub_growth")-count(w,"shrub_lost")
		if not balanced or not w.Waste.valid(w.animals,w.soil,w.totals,true) or not w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil) or not w.Materials.valid_balance(w,w.animals,w.caves,w.totals): balance_errors+=1
		if w.minute!=(i+1)*5: bad+=1
		for a in w.animals.values():
			if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95):
				severe+=5; severe_by[a.species_id]=int(severe_by.get(a.species_id,0))+5
			if not w.Motor.valid_position(w,a): bad+=1
			if i%12==0 and (a.has("rt_position") or a.has("rt_space")) and w.visible_body(a):
				checked+=1
				if Space.collision_count(w,a,Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a)),true)>0: bad+=1
		if (i+1)%288==0:
			var copy:=Model.new(); copy.environment_enabled=true; copy.caves_enabled=true; copy.rodent_family_enabled=true; copy.bird_family_enabled=true; copy.spatial_motion_enabled=true; copy.realtime_combat_enabled=true; copy.continuous_ground_enabled=full; copy.continuous_space_enabled=full
			var snap:=w.snapshot()
			if not copy.restore(JSON.parse_string(JSON.stringify(snap))):
				bad+=1; print("RESTORE_FAILED day=",(i+1)/288)
				var dump:=FileAccess.open("res://.motion-unification/cap076-rejected-save.json",FileAccess.WRITE); dump.store_string(JSON.stringify(snap)); dump.close()
				quit(1); return
			else:
				w.advance_realtime(w.Motor.DT); copy.advance_realtime(w.Motor.DT)
				if norm(w.snapshot())!=norm(copy.snapshot()):
					bad+=1; print("DETERMINISM_FAILED day=",(i+1)/288)
					var x:=FileAccess.open("res://.motion-unification/cap076-diff-original.json",FileAccess.WRITE); x.store_string(norm(w.snapshot())); x.close()
					var y:=FileAccess.open("res://.motion-unification/cap076-diff-restored.json",FileAccess.WRITE); y.store_string(norm(copy.snapshot())); y.close()
				# Restore to the exact scheduled coarse boundary; the comparison
				# step is not counted as biological time.
				if not w.restore(snap): bad+=1; print("ORIGINAL_RESTORE_FAILED day=",(i+1)/288)
			print("MIXED_LONG_DAY ",(i+1)/288," minute=",w.minute," bad=",bad," severe=",severe," balances=",balance_errors," hits=",w.totals.get("hit_serial",0))
	var trials:=0; var hits:=0; var researchers:=0
	for a in w.animals.values():
		if not a.has("skill_research"): continue
		researchers+=1; trials+=int(a.skill_research.get("trials",0)); hits+=int(a.skill_research.get("hits",0))
	print("NATURAL_RESEARCH ",JSON.stringify({"researchers":researchers,"trials":trials,"hits":hits}))
	print("SEVERE_BY ",severe_by)
	for a in w.animals.values(): print("END_ACTOR ",a.species_id," hunger=",a.hunger," thirst=",a.thirst," act=",a.activity," cell=",a.cell)
	var conserved:=balance_errors==0
	print("RT_NATURAL_SMOKE ",JSON.stringify({"days":days,"bad":bad,"severe":severe,"fractional_samples":checked,"conserved":conserved,"hits":w.totals.get("hit_serial",0),"bouts":w.totals.get("spar_completed",0),"ground":w.totals.get("continuous_ground_arrivals",0),"space":w.totals.get("continuous_space_arrivals",0),"water":w.totals.water_drunk,"leaf":w.totals.leaf_eaten,"nectar":w.totals.nectar_eaten,"wall_ms":Time.get_ticks_msec()-begin}))
	quit(0 if bad==0 and severe==0 and conserved else 1)
