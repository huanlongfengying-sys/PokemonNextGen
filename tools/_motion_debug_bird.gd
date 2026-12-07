extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func world(seed:int)->Model:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.bird_family_enabled=true; w.setup(seed)
	return w
func clone(w:Model)->Model:
	var c:=Model.new(); c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true; c.bird_family_enabled=true
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func stock(w:Model,kind:String)->int:
	var amount:=0
	for r in w.resources.values():
		if r.kind==kind: amount+=int(r.stock)
	return amount
func carried(w:Model,kind:String)->int:
	var amount:=0
	for a in w.animals.values():
		var pack:Dictionary=a.get("bird_carry",{})
		if pack.get("kind")==kind: amount+=int(pack.amount)
	return amount
func geometry(w:Model)->void:
	var birds:Array=[]; var prey:Dictionary={}
	for a in w.animals.values():
		if w.Profiles.bird(a): birds.append(a)
		elif a.species_id=="CATERPIE": prey=a
	check(birds.size()==6 and not prey.is_empty(),"original bird founders and actual prey identities")
	if birds.is_empty() or prey.is_empty(): return
	var a:Dictionary=birds[0]; var volume:=Body.collision_volume(a)+Body.collision_volume(prey)
	var target:=Vector3(200,200,0)
	check(Motor.contact3(a,prey,target+Vector3(-volume.x-15,0,volume.z+20),target+Vector3(volume.x+15,0,volume.z+20),target)<0,"overflight cannot hit ground prey")
	var origin:=target+Vector3(-volume.x-15,0,volume.z+15)
	var endpoint:=target+Vector3(-volume.x,0,volume.z)
	var fraction:=Motor.contact3(a,prey,origin,endpoint,target)
	check(fraction>=0 and Motor.touching3(a,prey,origin.lerp(endpoint,fraction),target),"swept dive intersects actual 3D body")
	var shrub:=0; var grass:=0; var dirt:=0
	for r in w.resources.values():
		if r.kind=="shrub": shrub+=1
		elif r.kind=="grass" and str(r.id).begins_with("grass:patch:"): grass+=1
		elif r.kind=="dust": dirt+=1
	check(shrub>0 and grass>0 and dirt>0,"native cover and bathing resources installed")
	var before:=norm(w.snapshot()); w.Habitat.install_bird_cover(w)
	check(norm(w.snapshot())==before,"cover installation is idempotent")
	var c:=clone(w); check(c!=null and norm(c.snapshot())==before,"initial unified save roundtrip")
	check(w.Birds.valid_food_ledger(w,w.animals,w.totals),"initial prey food ledger")
	var bad:=w.totals.duplicate(true); bad.prey_mass_food=5; bad.prey_food_eaten=6
	check(not w.Birds.valid_food_ledger(w,w.animals,bad),"reject forged food mass")
func soak(w:Model,days:int)->void:
	var initial_seed:=stock(w,"seed"); var initial_water:=stock(w,"water")
	var observed:Dictionary={}; var receipt_keys:Dictionary={}; var invalid:=0; var severe:=0
	for day in range(1,days+1):
		for tick in range(288):
			for sub in range(int(w.realtime_clock_steps()/48)): w.advance_realtime(0.8)
			for a in w.animals.values():
				if not Motor.valid_position(w,a) or not Motor.valid_air(w,a): invalid+=1
				if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95): severe+=5

		var levels:Dictionary={}; var alive:Dictionary={}; var birds:=0; var prey:=0
		for a in w.animals.values():
			if not a.alive or a.is_egg: continue
			alive[a.species_id]=int(alive.get(a.species_id,0))+1
			if w.Profiles.bird(a):
				birds+=1; var band:=str(floori(float(a.level)/10.0)*10); levels[band]=int(levels.get(band,0))+1
			elif a.species_id=="CATERPIE": prey+=1
		print("BIRD031_DAY ",JSON.stringify({"day":day,"alive":alive,"bird_levels":levels,"birds":birds,"prey":prey,"severe_minutes":severe,"invalid":invalid,"observed":observed}))
		check(w.Birds.valid_food_ledger(w,w.animals,w.totals),"prey mass conservation day %d"%day)
		check(stock(w,"seed")+carried(w,"seed")==initial_seed+int(w.totals.get("seed_growth",0))-int(w.totals.get("seed_eaten",0))-int(w.totals.get("bird_seed_lost",0)),"seed conservation day %d"%day)
		check(stock(w,"water")+carried(w,"water")==initial_water+int(w.totals.get("water_growth",0))-int(w.totals.get("water_drunk",0))-int(w.totals.get("bird_water_lost",0)),"water conservation day %d"%day)
		if day==1 or day in [30,60,90,180,365] or day==days:
			var c:=clone(w)
			if c==null:
				var debug=load("res://tools/_motion_debug_world.gd").new(); debug.spatial_motion_enabled=true; debug.size_variation_enabled=true; debug.realtime_combat_enabled=true; debug.continuous_ground_enabled=true; debug.continuous_space_enabled=true; debug.bird_family_enabled=true
				debug.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
			elif norm(c.snapshot())!=norm(w.snapshot()):
				for key in w.snapshot():
					if norm(c.snapshot().get(key))!=norm(w.snapshot()[key]): print("MISMATCH ",key)
			check(c!=null and norm(c.snapshot())==norm(w.snapshot()),"physical life save roundtrip day %d"%day)
			check(birds>0 and prey>0,"mixed population survives day %d"%day)
			if c==null: return
	check(invalid==0,"no invalid physical position")
	check(severe==0,"no severe deprivation in candidate population")
	if days>=30:
		for kind in ["hunt_contact_started","bird_survey_waypoint","feed_chick","chick_first_flight","chick_self_fed","bird_nursery_watch","bird_detail_completed"]:
			check(int(observed.get(kind,0))>0,"natural observed receipt: "+kind)
		# Report rare conflicts/leadership without requiring fabricated wins or
		# a fixed rank distribution. Actual scarcity is the calibration result.
		print("BIRD031_RARE ",JSON.stringify({"aerial_battle":observed.get("bird_air_battle_started",0),"territory_conflict":observed.get("bird_conflict_ended",0),"alarm":observed.get("bird_alarm_relay",0),"migration":observed.get("tribe_mission_finished",0)}))
func run()->void:
	var seed:=20261203; var days:=0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed=int(arg.get_slice("=",1))
		elif arg.begins_with("--days="): days=clampi(int(arg.get_slice("=",1)),0,365)
	var w:=world(seed)
	check(w.initialized,"world initialized")
	if w.initialized:
		geometry(w)
		if days>0: soak(w,days)
	print("BIRD031_QA ",checks," failed=",failures," seed=",seed," days=",days)
	quit(0 if failures.is_empty() else 1)
