extends SceneTree
const World=preload("res://runtime/ecology/caterpie_world.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
var checks:int=0
var failed:Array=[]
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed.append(label)
		push_error(label)
func run()->void:
	var w=World.new()
	w.configure_kanto_test_profile()
	w.environment_enabled=true
	w.caves_enabled=true
	w.spatial_motion_enabled=true
	w.size_variation_enabled=true
	w.realtime_combat_enabled=true
	w.continuous_space_enabled=true
	w.continuous_ground_enabled=true
	w.setup()
	check(w.initialized,"Kanto world initializes")
	if not w.initialized: finish(); return
	var food:Dictionary={}
	for r in w.resources.values():
		if r.kind=="aquatic" and r.stock>0 and w.Entities.liquid_at(w,w.pos(r.cell)):
			food=r; break
	check(not food.is_empty(),"finite aquatic plant source exists")
	if food.is_empty(): finish(); return
	var wet:Vector2i=w.pos(food.cell)
	var start:Vector2i=wet+Vector2i.LEFT
	if not w.Entities.liquid_at(w,start): start=wet+Vector2i.RIGHT
	check(w.Entities.liquid_at(w,start),"adjacent resident lane is liquid")
	if not w.Entities.liquid_at(w,start): finish(); return
	var uid:String=w.spawn("MAGIKARP",start,"MALE")
	check(uid!="","aquatic resident spawns in water")
	if uid=="": finish(); return
	var a:Dictionary=w.animals[uid]
	check(Profiles.aquatic_resident(a) and not w.walkable(start),"water body has no ground support")
	check(w.spawn("MAGIKARP",w.banks[0],"MALE")=="","aquatic resident cannot spawn dry")
	check(not w.Motor.queue_ground(w,a,w.banks[0],"crawl"),"aquatic resident cannot queue dry route")
	a.hunger=80.0
	check(not w.Entities.More.water_contact(w,a,w.Motor.point3(w,a)),"feeding without plant contact refused")
	check(w.Motor.queue_ground(w,a,wet,"crawl"),"water body queues real adjacent route")
	var begin:Vector2=w.Motor.point(a)
	var intermediate:bool=false
	for i in range(1000):
		if not a.has("rt_walk"): break
		w.Motor.advance_walk(w,a)
		if w.Motor.point(a).distance_to(begin)>0.01 and w.pos(a.cell)==start: intermediate=true
	check(intermediate,"water route traverses intermediate physical positions")
	check(not a.has("rt_walk") and w.pos(a.cell)==wet and w.Motor.point(a).distance_to(Vector2(wet)*32.0)<0.01,"water route physically arrives")
	var stock:int=food.stock
	var hunger:float=a.hunger
	check(w.Entities.More.water_contact(w,a,w.Motor.point3(w,a)),"water plant feeding requires actual contact")
	check(food.stock<stock and a.hunger<hunger,"aquatic feeding debits finite plant stock")
	var pond:Dictionary=w.resources["water:pond"]
	stock=pond.stock
	a.thirst=80.0
	w.drink(a)
	check(pond.stock<stock and a.thirst<80.0,"resident drinking debits pond stock")
	check(not w.Motor.move(w,a,Vector2(w.banks[0])*32.0),"direct dry displacement refused")
	check(w.pos(a.cell)==wet and w.Entities.liquid_at(w,w.pos(a.cell)),"resident remains liquid supported")
	check(w.Motor.queue_ground(w,a,start,"crawl"),"return route queues without teleport")
	for i in range(1000):
		if not a.has("rt_walk"): break
		w.Motor.advance_walk(w,a)
	check(w.pos(a.cell)==start and not a.has("rt_walk"),"return route physically arrives")
	a.hunger=80.0
	var food_before:int=food.stock
	w.tick()
	check(a.has("rt_walk") and food.stock==food_before,"autonomous hunger queues water motion before feeding")
	for i in range(1000):
		if not a.has("rt_walk"): break
		w.Motor.advance_walk(w,a)
	w.tick()
	check(w.pos(a.cell)==wet and food.stock<food_before,"autonomous grazer debits only after arrival")
	var hover_uid:String=""
	for y in range(35,45):
		for x in range(5,30):
			var candidate:=Vector2i(x,y)
			if not w.walkable(candidate) or w.resource_at(candidate)!="": continue
			hover_uid=w.spawn("MAGNEMITE",candidate,"GENDERLESS")
			if hover_uid!="": break
		if hover_uid!="": break
	check(hover_uid!="","floating body has legal placement")
	if hover_uid!="":
		var hover:Dictionary=w.animals[hover_uid]
		var origin:Vector2=w.Motor.point(hover)
		check(w.Motor.move_air(w,hover,Vector3(origin.x,origin.y,4.0)) and hover.has("rt_air"),"floating body physically hovers above support")
	var dig_uid:String=""
	for y in range(35,45):
		for x in range(5,30):
			var candidate:=Vector2i(x,y)
			if not w.walkable(candidate) or w.resource_at(candidate)!="": continue
			dig_uid=w.spawn("SANDSHREW",candidate,"MALE")
			if dig_uid!="": break
		if dig_uid!="": break
	check(dig_uid!="","declared digger has legal ground placement")
	if dig_uid!="":
		var digger:Dictionary=w.animals[dig_uid]
		digger.energy=100.0; digger.hunger=5.0; digger.thirst=5.0
		check(w.Rodents.surface_tick(w,digger),"declared digger enters real cave adapter")
	var saved:Dictionary=w.snapshot()
	var resumed=World.new()
	resumed.configure_kanto_test_profile()
	resumed.environment_enabled=true
	resumed.caves_enabled=true
	resumed.spatial_motion_enabled=true
	resumed.size_variation_enabled=true
	resumed.realtime_combat_enabled=true
	resumed.continuous_space_enabled=true
	resumed.continuous_ground_enabled=true
	resumed.setup()
	check(resumed.restore(saved) and resumed.pos(resumed.animals[uid].cell)==wet,"resident snapshot restores in water")
	var forged:Dictionary=saved.duplicate(true)
	forged.animals[uid].cell=w.xy(w.banks[0])
	check(not resumed.restore(forged),"forged stranded resident snapshot rejected")
	var before_health:float=w.Vitals.percent(a)
	a.cell=w.xy(w.banks[0])
	w.tick_animal(a)
	check(w.Vitals.percent(a)<before_health and a.activity=="stranded","water-only respiration harms an actually stranded body")
	finish()
func finish()->void:
	print("KANTO_HABITAT_MOTION_LIVE checks=",checks," failed=",failed)
	if failed.is_empty(): print("KANTO_HABITAT_MOTION_LIVE_OK")
	quit(0 if failed.is_empty() else 1)
func _initialize()->void:
	call_deferred("run")
