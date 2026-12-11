extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
var failures:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("SURVIVAL_FIX ","PASS " if ok else "FAIL ",label)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty() or not game.apply_snapshot(rows[0].state):quit(2);return
	var w=game.ecology
	var far:Dictionary={};var owner:Dictionary=w.Entities.Basins.rows(w)[0]
	var farthest:=0
	for p in w.banks:
		var d:int=w.distance(p,w.pos(owner.cell))
		if d>farthest and d>100 and w.walkable(p) and w.DIRS.any(func(dir):return w.Entities.potable_at(w,p+dir)):
			farthest=d;far={"cell":p}
	ck(not far.is_empty(),"actual connected river has banks far from resource anchor")
	if not far.is_empty():
		var actor:Dictionary={}
		for p in w.indexed_banks(far.cell,8):
			if w.distance(p,w.pos(owner.cell))<100:continue
			var uid:String=w.spawn("RATTATA",p,"MALE",false,[],false)
			if uid!="":actor=w.animals[uid];break
		ck(not actor.is_empty(),"actual dry-bank body spawned in detached fixture")
		if not actor.is_empty():
			actor.thirst=80.0;actor.energy=95.0;actor.hunger=10.0
			var target:Dictionary=w.nearest(actor,"water")
			ck(not target.is_empty() and target.id==owner.id and target.distance<=16,"local river bank resolves remote basin owner")
			var old:float=actor.thirst;var old_water:int=w.totals.water_drunk
			for i in range(1800):
				if not actor.has("rt_walk") and not actor.has("rt_space") and i%30==0:w.drink(actor)
				w.advance_realtime(w.Motor.DT)
				if actor.thirst<old and int(w.totals.water_drunk)>old_water:break
			ck(actor.thirst<old and int(w.totals.water_drunk)>old_water,"physical river approach and real water debit")
	var M=w.Entities.More;var fish:Dictionary={}
	for r in w.resources.values():
		if r.kind!="aquatic" or r.stock<=0 or M.water_food_kind(w,r) not in ["plankton","benthos"]:continue
		var uid:String=w.spawn("HORSEA",w.pos(r.cell),"FEMALE",false,[],false)
		if uid!="":fish=w.animals[uid];break
	ck(not fish.is_empty(),"water specialist native actor")
	if not fish.is_empty():
		fish.hunger=41.0;fish.energy=95.0
		ck(M.water_food_due(w,fish),"water food decision before old threshold")
		var resource:Dictionary=w.resources[w.resource_at(w.pos(fish.cell))];var before:int=resource.stock
		ck(M.forage_water(w,fish) and fish.hunger<41.0 and int(resource.stock)<before,"early feeding consumes real existing stock")
	print("SURVIVAL_FIX_RESULT ",checks," failed=",failures," remote_bank_distance=",farthest)
	root.remove_child(game);game.free();quit(0 if failures.is_empty() else 1)
