extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var counts:Dictionary={}
var food_by_actor:Dictionary={}
var deaths:Array=[]
func _initialize()->void:call_deferred("run")
func event(e:Dictionary)->void:
	var k:String=e.kind
	if k in ["eat_seed","eat_leaf","nectar","meat_eaten","absorb_fruit","plant_germinated","fruit_ripened","death","competition_warning","tribe_conflict_ended"]:
		counts[k]=int(counts.get(k,0))+1
		if k in ["eat_seed","eat_leaf","nectar","meat_eaten","absorb_fruit"]:food_by_actor[e.uid]=int(food_by_actor.get(e.uid,0))+1
		if k=="death":deaths.append(e)
func stocks(w)->Dictionary:
	var d:Dictionary={"seed":0,"fruit":0}
	for r in w.resources.values():
		if r.kind=="seed":d.seed+=int(r.stock)
		d.fruit+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
	return d
func run()->void:
	var w=S.create("4,3",0,0)
	if w==null:print("NUTRITION_NATURAL_SETUP_FAILED");quit(2);return
	var start:int=Time.get_ticks_msec();var initial:=stocks(w)
	var initial_population:int=w.animals.size()
	var initial_totals:Dictionary=w.totals.duplicate(true)
	w.ecology_receipt.connect(event)
	var last:=0
	var severe_actor_minutes:=0
	var peak_hunger:=0.0
	print("NUTRITION_NATURAL_START ",JSON.stringify({"stocks":initial,"population":initial_population,"minute":w.minute}))
	while w.minute<4320 and Time.get_ticks_msec()-start<150000:
		w.advance_realtime(maxf(w.Motor.DT,4.0-w.rt_fraction),0,240)
		if w.minute>last:
			for a in w.animals.values():
				if a.alive and not a.is_egg:
					peak_hunger=maxf(peak_hunger,float(a.hunger))
					if a.hunger>=95:severe_actor_minutes+=w.minute-last
			last=w.minute
			if last%360==0:print("NUTRITION_NATURAL_PROGRESS ",last," ",JSON.stringify(stocks(w))," ",JSON.stringify(counts))
	var final:=stocks(w)
	var live:int=w.animals.values().filter(func(a):return a.alive).size()
	var copy=S.restore_native("4,3",JSON.parse_string(JSON.stringify(w.snapshot())))
	var delta:Dictionary={}
	for k in ["seed_growth","seed_eaten","seed_germinated","fruit_growth","fruit_eaten"]:
		delta[k]=int(w.totals.get(k,0))-int(initial_totals.get(k,0))
	print("NUTRITION_NATURAL_RESULT ",JSON.stringify({"minutes":w.minute,"initial":initial,"final":final,"initial_population":initial_population,"live":live,"paid_feeders":food_by_actor.size(),"counts":counts,"deltas":delta,"severe_actor_minutes":severe_actor_minutes,"peak_hunger":peak_hunger,"deaths":deaths,"restore":copy!=null,"wall_ms":Time.get_ticks_msec()-start}))
	quit(0 if copy!=null and food_by_actor.size()>0 and w.minute>=1440 else 1)
