extends SceneTree
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("WATER_WEB ","PASS " if ok else "FAIL ",label)
func stock(w)->int:
	var n:=0
	for r in w.resources.values():
		if r.kind=="aquatic":n+=int(r.stock)
	return n
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology;var M=w.Entities.More
	var kinds:Dictionary={}
	for r in w.resources.values():
		if r.kind=="aquatic":
			var k:String=M.water_food_kind(w,r);kinds[k]=int(kinds.get(k,0))+int(r.stock)
	ck(kinds.size()==4,"four distinct finite food niches on formal map")
	ck(stock(w)==int(w.totals.get("habitat049_aquatic_created",0)),"no additional initial food stock")
	ck(M.water_diet(w,{"species_id":"HORSEA"})==["plankton","benthos"],"small marine hunter can feed on microfauna")
	ck(M.water_diet(w,{"species_id":"SEEL"}).is_empty(),"fish-eating specialist cannot eat aquatic plants")
	var a:Dictionary={};var food:Dictionary={};var src:Dictionary={}
	for r in w.resources.values():
		if M.water_food_kind(w,r)!="plankton":continue
		for q in Reach.water_routes(w,w.pos(r.cell),{},6):
			var other:Dictionary=w.resources.get(w.resource_at(q),{})
			if M.water_food_kind(w,other) in ["algae","plant"] and other.stock>=3:src=other;break
		if src.is_empty():continue
		# Require the requested contact cell; do not let initial-placement
		# collision recovery silently move the subject away from the food.
		var uid:String=w.spawn("HORSEA",w.pos(r.cell),"FEMALE",false,[],false)
		if uid!="":a=w.animals[uid];food=r;break
		src={}
	ck(not a.is_empty() and not food.is_empty() and not src.is_empty(),"native filter feeder and connected producer")
	if a.is_empty():quit(1);return
	a.hunger=80.0;a.energy=95.0;a.thirst=10.0
	var prior:int=food.stock;var total:=stock(w);var prior_residue:int=a.get("digestive_residue",0)
	ck(M.forage_water(w,a) and a.hunger<80 and food.stock<prior,"actual microfauna ingestion at native body contact")
	ck(stock(w)==total-(prior-int(food.stock)) and int(a.get("digestive_residue",0))>prior_residue,"exact stock debit and digestive residue")
	var fed:float=a.hunger;var remaining:int=food.stock
	ck(not M.water_contact(w,a,w.Motor.point3(w,a)) and food.stock==remaining and a.hunger==fed,"no repeated same-minute intake")
	var before_src:int=src.stock;var old_micro:int=food.stock;var total2:=stock(w)
	ck(M.grow_microfauna(w,food),"connected producer supports trophic conversion")
	ck(src.stock==before_src-2 and food.stock==old_micro+1 and stock(w)==total2-1,"two input units, one output unit, metabolic loss")
	ck(M.valid(w,w.resources,w.water_cells,w.totals,w.environment_enabled,w.soil),"canonical aquatic and habitat stock ledger conserved")
	ck(w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"residue ledger conserved")
	var paths:=Reach.water_routes(w,w.pos(a.cell),w.ground_blockers(a.uid),24,a)
	var choices:Array=M.water_food_choice(w,a,paths)
	ck(not choices.is_empty() and choices.all(func(c):return paths.has(c.goal) and M.water_food_compatible(w,a,w.resources[c.id])),"only reachable compatible finite foods ranked")
	ck(choices.size()<2 or choices[0].score>=choices[-1].score,"food yield and real path cost determine ranking")
	var copy=S.restore_native(S.Atlas.ANCHOR,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(copy!=null,"native snapshot restores after feeding and conversion")
	if copy!=null:ck(stock(copy)==stock(w) and M.water_food_kind(copy,copy.resources[food.id])==M.water_food_kind(w,food),"same food identity and remaining biomass after restore")
	print("WATER_WEB_RESULT ",checks," failed=",failures," stock_by_kind=",kinds)
	root.remove_child(game);game.free();quit(0 if failures.is_empty() else 1)
