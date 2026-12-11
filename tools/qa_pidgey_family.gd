extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Birds=preload("res://runtime/ecology/ecology_birds.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func world()->Model:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.bird_family_enabled=true; w.setup()
	return w
func clone(w:Model)->Model:
	var c:=Model.new(); c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func stock(w:Model,kind:String)->int:
	var amount:=0
	for r in w.resources.values():
		if r.kind==kind: amount+=int(r.stock)
	return amount
func natural()->void:
	var w:=world(); var counts:Dictionary={}
	for a in w.animals.values(): counts[a.species_id]=int(counts.get(a.species_id,0))+1
	check(w.initialized and counts.get("PIDGEY")==2 and counts.get("PIDGEOTTO")==2 and counts.get("PIDGEOT")==2 and w.animals.size()==14,"same world seeds three native bird forms alongside larva family")
	if not w.initialized: return
	var seed:=stock(w,"seed"); var water:=stock(w,"water"); var before:=w.snapshot()
	check(Birds.install(w) and norm(w.snapshot())==norm(before),"founder installation is idempotent")
	var severe:=0; var bad:=0; var species_food:Dictionary={}
	for day in range(5):
		for i in range(288):
			for sub in range(w.realtime_clock_steps()/48): w.advance_realtime(0.8)
			for a in w.animals.values():
				if a.alive and (a.hunger>=95 or a.thirst>=95): severe+=5
				if not Motor.valid_position(w,a): bad+=1
				if w.Profiles.bird(a) and a.get("seed_eaten",0)>0: species_food[a.species_id]=true
		var c:=clone(w); check(c!=null and norm(c.snapshot())==norm(w.snapshot()),"day "+str(day+1)+" entire unified world restores")
		print("BIRD_DAY ",day+1," minute=",w.minute," bad=",bad," severe=",severe," counts=",w.animals.size()," totals=",JSON.stringify(w.totals))
	var carried_seed:=0; var carried_water:=0
	for a in w.animals.values():
		var pack:Dictionary=a.get("bird_carry",{})
		if pack.get("kind")=="seed": carried_seed+=int(pack.amount)
		if pack.get("kind")=="water": carried_water+=int(pack.amount)
	check(stock(w,"seed")+carried_seed==seed+int(w.totals.get("seed_growth",0))-int(w.totals.get("seed_eaten",0))-int(w.totals.get("bird_seed_lost",0))-int(w.totals.get("seed_germinated",0)),"seed stock conserved with carrying and losses")
	check(stock(w,"water")+carried_water==water+int(w.totals.get("water_growth",0))-int(w.totals.water_drunk)-int(w.totals.get("bird_water_lost",0)),"water conserved with carrying and losses")
	check(species_food.size()==3,"three native forms independently find and eat seeds")
	check(bad==0 and severe==0,"natural world no invalid fractional position or severe deprivation")
	var eggs:=0; var hatched:=0; var fed:=0
	for a in w.animals.values():
		if w.Profiles.bird(a) and a.parents.size()==2:
			eggs+=1
			if not a.is_egg: hatched+=1; fed+=int(a.get("bird_feeds",0))
	print("BIRD_LINEAGE eggs=",eggs," hatched=",hatched," feeds=",fed)
	check(eggs>0 and hatched>0 and fed>0,"natural bird courtship, eggs, hatch and actual parental feed")
func run()->void:
	natural()
	print("PIDGEY_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
