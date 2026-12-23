extends "res://tools/qa_formal_rooms_dec09.gd"
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
func run()->void:
	var mind:=Brain.fresh("trainer:test")
	check(Brain.valid(mind) and mind.traits!=Brain.fresh("trainer:another").traits,"distinct deterministic personalities")
	var step:=Brain.next_step("ECO_SLEEPING_BAG",1,{}, {},E.RECIPES,E.GOODS,B.TYPES)
	check(step.kind=="collect" and step.item=="ECO_FIBER","sleeping bag plans actual material deficit")
	step=Brain.next_step("ECO_FORGED_HAMMER",1,{}, {},E.RECIPES,E.GOODS,B.TYPES)
	check(step.kind=="collect" and step.item=="ECO_STONE","recursive forge depends on quarry before metal")
	step=Brain.next_step("ECO_FORGED_HAMMER",1,{"ECO_REFINED_METAL":8,"ECO_PLANK":3},{},E.RECIPES,E.GOODS,B.TYPES)
	check(step.kind=="craft" and step.recipe=="build_anvil","recursive recipe discovers missing station")
	step=Brain.next_step("ECO_FORGED_HAMMER",1,{"ECO_BUILD_ANVIL":1,"ECO_REFINED_METAL":8,"ECO_PLANK":2},{},E.RECIPES,E.GOODS,B.TYPES)
	check(step.kind=="place" and step.item=="ECO_BUILD_ANVIL","inventory facility needs placement not duplication")
	step=Brain.next_step("ECO_REFINED_METAL",1,{"ECO_RAW_METAL":3,"ECO_CHARCOAL":2},{"ECO_BUILD_SMELTER":{"remaining":0}},E.RECIPES,E.GOODS,B.TYPES)
	check(step.kind=="fuel","unlit station requires fuel")
	var cyclic={"a":{"out":"A","quantity":1,"in":{"B":1}},"b":{"out":"B","quantity":1,"in":{"A":1}}}
	step=Brain.next_step("A",1,{}, {},cyclic,{}, {})
	check(step.kind=="blocked","cyclic recipe safely bounded")
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.step_duration=0.035
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var p:=site(g)
	check(p.x>=0,"native production area")
	if p.x<0:result();return
	check(stand(g,p),"actual player position")
	# Separate owner uses identical native transaction code; no extra inventory.
	var other:="trainer:qa_other"
	check(T.register(w,other,0),"second native trainer ledger")
	var ob=T.bag(w,other)
	ob.add("ECO_WOOD",2);ob.add("ECO_STONE",4);ob.add("ORANBERRY",1);ob.add("ECO_PLANK",2)
	w.trainers[other].bag=ob.snapshot()
	var own:Dictionary=E.counts(w).duplicate();var needs:=S.fresh();var eq:=E.fresh()
	check(E.complete(w,eq,needs,"blade",false,other,g.cell).ok and E.counts(w)==own and E.counts(w,other).get("ECO_STONE_BLADE")==1,"second owner crafts from own bag only")
	check(E.equip(w,eq,"ECO_STONE_BLADE",other) and E.work(w,eq,"wood",other).id=="ECO_STONE_BLADE","second owner equips native tool")
	needs.hunger=50
	check(S.eat(w,needs,"ORANBERRY",other) and needs.hunger<50 and E.counts(w)==own,"second owner eats own food")
	check(E.damage(w,eq,"ECO_STONE_BLADE",60,other) and not E.counts(w,other).has("ECO_STONE_BLADE") and E.counts(w)==own,"second owner breaks own equipment")
	var built_at:=p+Vector2i(1,0)
	check(E.complete(w,eq,needs,"build_floor",false,other,p).ok and B.place(w,needs,"ECO_BUILD_FLOOR",built_at,p,false,other) and E.counts(w,other).get("ECO_BUILD_FLOOR",0)==1 and E.counts(w)==own,"second owner crafts and places actual structure from own bag")
	check(B.operate(w,needs,B.layer_at(w,built_at,1),p,"pack",other) and E.counts(w,other).get("ECO_BUILD_FLOOR",0)==2 and E.counts(w)==own,"second owner packs own structure without changing player inventory")
	var projected:Dictionary=g.Human.projection(g.Human.fresh(),needs,"human:qa_other")
	check(g.Human.is_actor(projected) and w.Profiles.has_part(projected,"hand") and w.Realtime.Program.Energy.aptitude(w,projected,"FIGHTING")==100,"nonplayer identity uses same body and energy capabilities")
	# Controlled starting supplies, one missing input must be acquired from
	# native ecology, not supplied by the test. All crafting uses real time.
	var bag=T.bag(w,T.PLAYER)
	for id in {"ECO_FIBER":12,"ECO_WOOD":4,"ECO_PLANK":5,"ECO_STONE":2,"ORANBERRY":6}:
		bag.add(id,{"ECO_FIBER":12,"ECO_WOOD":4,"ECO_PLANK":5,"ECO_STONE":2,"ORANBERRY":6}[id])
	w.trainers[T.PLAYER].bag=bag.snapshot()
	g.auto_player.mind.home={"region":g.region_active,"cell":w.xy(g.cell)}
	g.auto_player.mind.aim="ECO_SLEEPING_BAG"
	g.auto_player.mind.traits.curiosity=0.3;g.auto_player.mind.traits.sociability=0.3
	g.auto_player.reset(g,true)
	var made:=false
	for i in range(1000):
		await process_frame
		# The native scene no longer ticks the legacy controller. Exercise its adapter explicitly.
		g.auto_player.tick(g,0.05)
		if not g.craft_job.is_empty():
			var end:int=g.craft_job.started+g.craft_job.duration
			while w.minute<end:
				w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
		if E.counts(w).get("ECO_SLEEPING_BAG",0)==1 and g.player_equipment.slots.get("camp")=="ECO_SLEEPING_BAG":made=true;break
	check(made and E.counts(w).get("ECO_FIBER",0)==0 and E.counts(w).get("ECO_WOOD",0)==3,"autopilot chooses timed craft, pays actual inputs and equips sleeping bag")
	g.player_auto_manual()
	# Same brain resumes a different goal from stored intention. Build a
	# workbench using recipe inputs, and physically place it.
	g.auto_player.mind.aim="ECO_BUILD_BENCH"
	g.auto_player.reset(g,true)
	var built:=false
	for i in range(1400):
		await process_frame
		# The native scene no longer ticks the legacy controller. Exercise its adapter explicitly.
		g.auto_player.tick(g,0.05)
		if not g.craft_job.is_empty():
			var end:int=g.craft_job.started+g.craft_job.duration
			while w.minute<end:
				w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
		if g.auto_player.observed_facilities(g).has("ECO_BUILD_BENCH"):built=true;break
	check(built and E.counts(w).get("ECO_BUILD_BENCH",0)==0 and E.counts(w).get("ECO_PLANK",0)==0,"autopilot crafts and places native workbench without manual building")
	g.player_auto_manual()
	# Actual missing input from a nearby natural grass resource.
	var grass:Dictionary={};var at:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="grass" or r.stock<=0 or r.environment.health<15 or w.resource_at(w.pos(r.cell))!=r.id:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):grass=r;at=q;break
		if not grass.is_empty():break
	check(not grass.is_empty() and stand(g,at),"real finite grass source for AI")
	if not grass.is_empty():
		g.player_survival.energy=100.0;g.player_survival.hunger=0;g.player_survival.thirst=0;g.player_survival.sleep_pressure=0
		var old:int=grass.stock
		var q:Dictionary=g.auto_player.search(g,"collect:ECO_FIBER",12)
		for i in range(100):
			if not q.get("pending",false):break
			q=g.auto_player.search(g,"collect:ECO_FIBER",12)
		check(not q.is_empty() and q.kind=="resource_fiber","planner sees actual material source")
		g.auto_player.enabled=true;g.auto_player.issue(g,q)
		for i in range(500):
			if E.counts(w).get("ECO_FIBER",0)>0:break
			await process_frame
		check(E.counts(w).get("ECO_FIBER",0)>0 and w.recent_events("player_material_collected").size()>0,"AI executes native collection and bag credit")
		g.player_auto_manual()
	check(g.auto_player.mind.completed>=3 and Brain.valid(g.auto_player.mind),"actual receipts persist in bounded memory")
	g.player_survival.energy=100.0;g.player_survival.thirst=0.0;g.player_survival.hunger=0.0;g.player_survival.hp=100.0
	var training_bag=T.bag(w,T.PLAYER)
	training_bag.add("ECO_BUILD_TRAINING_TARGET",1)
	w.trainers[T.PLAYER].bag=training_bag.snapshot()
	var target:Dictionary={}
	for d in w.DIRS:
		if B.place(w,g.player_survival,"ECO_BUILD_TRAINING_TARGET",g.cell+d,g.cell):
			target=B.layer_at(w,g.cell+d,2)
			break
	check(not target.is_empty(),"real physical training site")
	if not target.is_empty():
		var hp:int=target.building.hp
		var energy:float=g.player_survival.energy
		check(g.auto_player.study(g),"AI issues existing paid training task")
		check(target.building.hp<hp and g.player_survival.energy==energy-4 and g.player_skills.talents.is_empty() and not g.auto_player.study(g),"native training spends stamina and wears target once")
	var snap:Dictionary=g.snapshot()
	var saved:Dictionary=snap.ecology.animals[snap.native_player_uid].human_mind
	var forged:Dictionary=saved.duplicate(true);forged.traits.industry=2
	check(not Brain.valid(forged),"invalid mind rejected")
	check(g.apply_snapshot(snap) and g.auto_player.mind==saved and not g.auto_player.enabled,"native full save restores mind, manual default")
	root.remove_child(g);g.free();result()
