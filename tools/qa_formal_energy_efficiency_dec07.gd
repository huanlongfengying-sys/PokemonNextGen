extends "res://tools/qa_formal_research_flow_dec07.gd"
const E=P.Energy
func make_pika(w,p:Vector2i,teacher:bool)->Dictionary:
	var uid:String=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	w.individual.update_level(a,20)
	var u=w.individual.unit(a);u.learn_move("TACKLE",0)
	if teacher:u.learn_move("IRONTAIL",1)
	a.merge(u.state,true)
	a.moves=a.moves.filter(func(x):return x.id=="TACKLE" or teacher and x.id=="IRONTAIL")
	a.size_value=0.0;a.nature="JOLLY";a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.entertainment=0.0;a.social=25.0;a.stress=0.0;a.sleep_pressure=0.0
	return a
func practice(w,a:Dictionary,b:Dictionary,at:Vector2i,student:Dictionary,observe:bool)->void:
	for round in range(9):
		if round>0:rest(w,a,b,at)
		var sid:=begin(w,a,b)
		if sid=="":print("PRACTICE_GATE ",Combat.eligible(w,a,true)," ",Combat.eligible(w,b,true));break
		for i in range(1700):
			w.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid):break
			if (observe and E.qualified(w,student,"STEEL")) or (not observe and int(E.row(student,"STEEL").get("success",0))>=12):break
		if w.duels.has(sid):Combat.finish(w,sid,"interrupted")
		print("ENERGY_PRACTICE ",round," ",E.row(student,"STEEL"))
		if (observe and E.qualified(w,student,"STEEL")) or (not observe and int(E.row(student,"STEEL").get("success",0))>=12):break
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var at:=Vector2i(-1,-1)
	for y in range(game.cell.y-4,game.cell.y+5):
		for x in range(game.cell.x-4,game.cell.x+5):
			var q:=Vector2i(x,y)
			if w.distance(game.cell,q)<2 or w.distance(game.cell,q)>4:continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.RIGHT+Vector2i.DOWN].all(func(t):return w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(game.cell)) and [q,q+Vector2i.RIGHT].all(func(t):return w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(t.x*32.0,t.y*32.0,8))):at=q;break
		if at.x>=0:break
	check(at.x>=0,"legal formal training venue")
	if at.x<0:result();return
	var a:=make_pika(w,at,false);var b:=make_pika(w,at+Vector2i.RIGHT,true)
	check(not a.is_empty() and not b.is_empty(),"native student and mentor")
	if a.is_empty() or b.is_empty():result();return
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var recipe:Dictionary={"base":P.Capability.ID,"carrier":"line","mix":{"STEEL":100},"payload":[{"kind":"damage","share":100}]}
	check(E.aptitude(w,a,"STEEL")==65 and not E.qualified(w,a,"STEEL") and not P.knows(w,a,recipe),"compatible energy not automatically known")
	check(E.native_known(w,b,"STEEL") and P.knows(w,b,recipe),"native learned steel enables free-form carrier")
	check(not P.configure(w,a,recipe),"unknown energy cannot enter research")
	check(P.configure(w,b,recipe),"actual teacher recipe")
	if not b.has("skill_research"):result();return
	practice(w,a,b,at,a,true)
	check(E.qualified(w,a,"STEEL") and not E.mastered(w,a,"STEEL") and E.row(a,"STEEL").control==0,"real observation unlocks trial not mastery")
	check(w.events.any(func(e):return e.kind=="energy_discovered" and e.uid==a.uid and e.data.type=="STEEL"),"actual discovery receipt")
	if not E.qualified(w,a,"STEEL"):result();return
	rest(w,a,b,at)
	check(P.candidates(w,a).any(func(p):return P.same_recipe(p,recipe)) and P.configure(w,a,recipe),"new element enters ordinary candidate and compiler")
	check(not P.equip(w,a,true),"untrained experimental energy cannot equip")
	var before_factor:=E.factor(w,a,recipe)
	practice(w,a,b,at,a,false)
	check(E.mastered(w,a,"STEEL") and int(E.row(a,"STEEL").success)>=3 and E.row(a,"STEEL").control>=12,"paid practice creates real mastery")
	check(a.get("skill_research",{}).get("hits",0)>=P.MASTERY_HITS,"actual recipe mastery also completed")
	check(E.factor(w,a,recipe)>before_factor and E.windup(w,a,recipe,18)<18,"measurable output and windup improvement")
	var alternative:Dictionary={"base":P.Capability.part_id("body"),"carrier":"part_contact","mix":{"STEEL":100}}
	check(P.knows(w,a,alternative) and E.factor(w,a,alternative)==E.factor(w,a,recipe),"same energy experience transfers across actual legal recipes")
	check(not E.native_known(w,a,"STEEL"),"learning did not grant a fake native move")
	var payments:Array=w.events.filter(func(e):return e.kind=="rt_move_released" and e.uid==a.uid and e.data.get("program",{}).get("mix",{})==recipe.mix and e.data.has("training_control"))
	check(not payments.is_empty(),"trained real combat cast actually spends less SP")
	if not payments.is_empty():
		var paid:Dictionary=payments.back().data
		print("DISCOUNT_RECEIPT ",paid)
		check(RT.Stamina.valid_cost(paid,recipe.base) and paid.stamina_cost<RT.Stamina.cost(recipe.base) and paid.stamina_before-paid.stamina_after==paid.stamina_cost,"one exact reduced SP debit")
		check(w.events.any(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.session==paid.session and e.data.rt.attack==paid.attack and e.data.get("training_control")==paid.training_control and e.data.stamina_cost==paid.stamina_cost),"terminal receipt preserves cost proof")
		var forged_paid:Dictionary=paid.duplicate(true)
		forged_paid.training_control=100
		forged_paid.stamina_cost=RT.Stamina.trained_cost(recipe.base,100)
		forged_paid.stamina_after=forged_paid.stamina_before-forged_paid.stamina_cost
		check(not RT.Stamina.proof_control(a,forged_paid),"unearned discount refused by individual proof")
	check(E.battle_cost(w,a,recipe)<RT.Stamina.cost(recipe.base),"live HUD quote uses trained price")
	var material:Dictionary=recipe.duplicate(true);material.materialize=true
	check(E.battle_cost(w,a,material)==RT.Stamina.cost(recipe.base),"material budgets remain exact")

	# Existing airborne species with a ground move still cannot learn the
	# general-purpose generator. Dual-typed native ground is not blocked.
	var flying:Dictionary={"species_id":"PIDGEY","moves":[{"id":"SANDATTACK"}],"is_egg":false,"alive":true,"hp":10}
	var ground:Dictionary={"species_id":"GEODUDE","moves":[],"is_egg":false,"alive":true,"hp":10}
	var illegal:Dictionary={"base":P.Capability.ID,"carrier":"line","mix":{"GROUND":100},"payload":[{"kind":"damage","share":100}]}
	check(E.aptitude(w,flying,"GROUND")==0 and not E.qualified(w,flying,"GROUND") and not P.knows(w,flying,illegal),"flying species cannot acquire ground generator even with native ground move")
	check(E.aptitude(w,ground,"GROUND")==100 and E.qualified(w,ground,"GROUND"),"native ground retains ground capability")
	check(E.aptitude(w,a,"ELECTRIC")==100,"native electric retained")
	check(E.aptitude(w,a,"GROUND")<100,"non-native affinity is bounded")
	var snapshot:Dictionary=w.snapshot()
	var restored=clone(w)
	check(restored!=null and restored.animals[a.uid].get("energy_mastery",{})==a.energy_mastery,"canonical snapshot restores individual energy progress")
	var forged:Dictionary=snapshot.duplicate(true);forged.animals[a.uid].energy_mastery.STEEL.last_cast=int(forged.totals.battle_serial)+1
	var bad=clone(w)
	check(bad!=null and not bad.restore(forged),"future forged learning receipt rejected on actual formal model")
	var wrong:Dictionary=snapshot.duplicate(true)
	wrong.animals[a.uid].energy_mastery.STEEL.last_cast=int(a.energy_mastery.STEEL.last_seen)
	check(bad!=null and not bad.restore(wrong),"unrelated real serial cannot forge self practice")
	rest(w,a,b,at);game.ecology_view.selected=a.uid
	game.player_energy_button.pressed.emit();await process_frame
	var v=game.player_energy_view
	check(is_instance_valid(v) and v.visible and v.actor.uid==a.uid,"HUD opens selected individual's read-only energy screen")
	if is_instance_valid(v):
		var idx:=-1
		for i in range(v.picker.item_count):
			if v.picker.get_item_metadata(i)=="STEEL":idx=i;break
		check(idx>=0 and v.picker.get_item_icon(idx)!=null and v.portrait.texture!=null,"native sprites and all energy options")
		if idx>=0:
			v.picker.select(idx);v.refresh()
			check(v.bars[0].value==E.row(a,"STEEL").understanding and v.bars[1].value==E.row(a,"STEEL").control and v.bars[2].value==E.row(a,"STEEL").output,"visible values match real growth")
		if DisplayServer.get_name()!="headless":
			await process_frame;await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.motion-unification/energy-efficiency-dec07/energy-hud.png")
		v.hide()
	game.player_research_button.pressed.emit();await process_frame
	var ed=game.ecology_view.skill_editor
	check(is_instance_valid(ed) and ed.visible,"research remains available")
	if is_instance_valid(ed) and ed.visible:
		ed.energy_button.pressed.emit();await process_frame
		check(is_instance_valid(ed.energy_view) and ed.energy_view.visible and ed.energy_view.actor.uid==a.uid,"research links to same individual energy")
		ed.hide()
	root.remove_child(game);game.free();result()
