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
func run()->void:
	var full:bool="continuous" in OS.get_cmdline_user_args()
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=full; w.continuous_space_enabled=full; w.setup(20261203)
	var leaf:=stock(w,"tree"); var water:=stock(w,"water"); var nectar:=stock(w,"flower"); var bad:=0; var severe:=0; var checked:=0
	var days:=3; var begin:=Time.get_ticks_msec()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("days="): days=clampi(int(arg.substr(5)),1,30)
	for i in range(days*288):
		for sub in range(w.realtime_clock_steps()/48): w.advance_realtime(0.8)
		if w.minute!=(i+1)*5: bad+=1; print("BAD_CLOCK ",i," ",w.minute)
		for a in w.animals.values():
			if a.alive and (a.hunger>=95 or a.thirst>=95): severe+=5
			if not w.Motor.valid_position(w,a): bad+=1; print("BAD_POSITION ",i," ",a.uid," ",a.cell," ",a.get("rt_position",[])," attached=",a.attached," airborne=",a.get("space_airborne",false)," activity=",a.activity," target=",a.target," leisure=",a.leisure_id," rt_space=",a.get("rt_space",{}))
			if i%12==0 and (a.has("rt_position") or a.has("rt_space")) and w.visible_body(a):
				checked+=1
				if Space.collision_count(w,a,Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a)),true)>0: bad+=1; print("BAD_COLLISION ",i," ",a.uid," ",a.cell," ",a.get("rt_space",{}))
		if (i+1)%288==0:
			var copy:=Model.new(); copy.spatial_motion_enabled=true; copy.realtime_combat_enabled=true; copy.continuous_ground_enabled=full; copy.continuous_space_enabled=full
			var snap:=w.snapshot()
			if not copy.restore(JSON.parse_string(JSON.stringify(snap))): bad+=1; print("BAD_RESTORE"); FileAccess.open("res://speed_025_bad_restore.json",FileAccess.WRITE).store_string(JSON.stringify(snap))
			else:
				w.advance_realtime(w.Motor.DT); copy.advance_realtime(w.Motor.DT)
				if norm(w.snapshot())!=norm(copy.snapshot()): bad+=1; print("BAD_CONTINUATION")
				# Restore to the exact scheduled coarse boundary; the comparison
				# step is not counted as biological time.
				if not w.restore(snap): bad+=1; print("BAD_REWIND")
			print("RT_NATURAL_DAY ",(i+1)/288," minute=",w.minute," bad=",bad," severe=",severe," hits=",w.totals.get("hit_serial",0))
	var conserved:=stock(w,"tree")==leaf+int(w.totals.leaf_growth)-int(w.totals.leaf_eaten)-int(w.totals.get("nest_leaf_used",0)) and stock(w,"water")==water+int(w.totals.get("water_growth",0))-int(w.totals.water_drunk) and stock(w,"flower")==nectar+int(w.totals.nectar_growth)-int(w.totals.nectar_eaten)
	print("RT_NATURAL_SMOKE ",JSON.stringify({"days":days,"bad":bad,"severe":severe,"fractional_samples":checked,"conserved":conserved,"hits":w.totals.get("hit_serial",0),"bouts":w.totals.get("spar_completed",0),"ground":w.totals.get("continuous_ground_arrivals",0),"space":w.totals.get("continuous_space_arrivals",0),"water":w.totals.water_drunk,"leaf":w.totals.leaf_eaten,"nectar":w.totals.nectar_eaten,"wall_ms":Time.get_ticks_msec()-begin}))
	quit(0 if bad==0 and severe==0 and conserved else 1)
