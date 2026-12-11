extends "res://tools/qa_components24_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	if not "autosave_enabled" in g:check(false,"formal scene");result();return
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_CORD","ECO_STONE","ECO_REFINED_METAL"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["HAND_CRANK","COMPRESSOR","PISTON","DOOR"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var crank:=install(g,"HAND_CRANK",p,p+Vector2i.DOWN)
	var comp:=install(g,"COMPRESSOR",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var piston:=install(g,"PISTON",p+Vector2i(2,0),p+Vector2i(2,1))
	var door:=install(g,"DOOR",p+Vector2i(3,0),p+Vector2i(3,1))
	if [crank,comp,piston,door].any(func(r):return r.is_empty()):check(false,"setup");result();return
	check(B.stored_force(comp)==0.0 and stand(g,p+Vector2i(1,1)) and not op(g,comp,"release_work"),"empty accumulator cannot drive")
	check(stand(g,p+Vector2i.DOWN) and op(g,crank,"crank"),"actual human energy drives compressor")
	var low:int=comp.building.work
	check(low>0 and low<4 and B.stored_force(comp)>0,"finite lossy compression")
	check(stand(g,p+Vector2i(1,1)) and not op(g,comp,"release_work") and not door.building.open and comp.building.work==low,"low pressure cannot move load or consume fictitious work")
	check(stand(g,p+Vector2i.DOWN),"crank access")
	for i in range(12):
		g.player_survival.energy=100.0
		check(op(g,crank,"crank"),"paid compression "+str(i))
	check(comp.building.work==24 and is_equal_approx(B.stored_force(comp),6.0),"bounded full pressure")
	var prior:int=comp.building.work
	check(stand(g,p+Vector2i(1,1)) and op(g,comp,"release_work") and door.building.open and comp.building.work<prior and B.stored_force(comp)<6.0,"pressure actuates real piston and consumes stored work")
	var remaining:int=comp.building.work
	check(not op(g,comp,"release_work") and comp.building.work==remaining,"no load no phantom debit")
	var stale:Dictionary=comp.duplicate(true)
	check(B.mechanical_run(w,stale,4,6.0)==0 and B.connected(w,stale,B.mechanical_node).is_empty(),"detached source rejected")
	check(clone(w)!=null,"canonical restore with partially discharged accumulator")
	result()
