extends SceneTree
const G=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
var failures:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("WATER_CAPACITY ","PASS " if ok else "FAIL ",label)
func run()->void:
	ck(not G.water_diet_budget_ok([100,100,100,0],{4:90,12:20}),"overlapping food demand cannot double count plankton")
	ck(G.water_diet_budget_ok([100,100,100,20],{4:90,12:20}),"compatible alternative food covers remaining demand")
	ck(not G.water_diet_budget_ok([1000,1000,0,0],{12:1}),"plants cannot feed exclusive microfauna consumer")
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var a:Dictionary={"species_id":"HORSEA","size_value":0.5}
	ck(G.actual_diet(w,a)=="aquatic","native Horsea demand uses microfauna food units")
	var at:Vector2i=Vector2i(-1,-1)
	for r in w.resources.values():
		if w.Entities.More.water_food_compatible(w,a,r):at=w.pos(r.cell);break
	ck(at.x>=0,"real compatible resource exists")
	if at.x>=0:
		var b:=G.water_local_budget(w,a,at)
		var local:=0.0;var global_stock:=0.0
		for r in w.resources.values():
			if r.kind!="aquatic":continue
			global_stock+=float(r.stock)
			if w.Entities.Basins.id_at(w,w.pos(r.cell))==b.basin and w.Entities.liquid_at(w,w.pos(r.cell)):local+=float(r.stock)
		ck(is_equal_approx(float(b.supply.reduce(func(x,y):return x+y,0.0)),local) and local<global_stock,"only local basin stock enters the budget")
		ck(float(b.demands.get(12,0.0))>=G.daily_food(w,a),"birth reserves a new consumer's actual daily demand")
		ck(G.capacity_report(w,"HORSEA",at).local_water_food==b,"native capacity gate uses basin food allocation")
	ck(not G.water_local_budget(w,a,Vector2i(-1,-1)).room,"no birth admission outside water")
	print("WATER_CAPACITY_RESULT ",checks," failed=",failures)
	root.remove_child(game);game.free();quit(0 if failures.is_empty() else 1)
