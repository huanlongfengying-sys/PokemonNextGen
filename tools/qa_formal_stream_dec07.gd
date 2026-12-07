extends "res://tools/qa_formal_research_flow_dec07.gd"
func make_fire(w,p:Vector2i)->Dictionary:
	var uid:String=w.spawn("CHARMANDER",p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	w.individual.update_level(a,35)
	a.size_value=0.0;a.nature="JOLLY";a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.entertainment=0.0;a.social=25.0;a.stress=0.0;a.sleep_pressure=0.0
	return a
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
	check(at.x>=0,"legal formal venue")
	if at.x<0:result();return
	var a:=make_fire(w,at);var b:=make_fire(w,at+Vector2i.RIGHT)
	check(not a.is_empty() and not b.is_empty(),"native fire actors")
	if a.is_empty() or b.is_empty():result();return
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var raw:Dictionary={"base":P.Capability.ID,"carrier":"cloud","mix":{"FIRE":100},"output":600,"split":[],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":10,"count":4},"multi":true}
	raw.erase("split")
	raw.delivery={"mode":"pulse","start":7,"interval":1,"count":20,"stream":true}
	var p:=P.compile(raw)
	check(not p.is_empty() and P.knows(w,a,p),"dense fire stream legal")
	if p.is_empty():result();return
	check(P.same_recipe(P.invention_graph(p),p),"output graph round trip")
	var allocated:=0
	for slot in range(20):allocated+=P.Delivery.share(p,{"branch":0,"share":100,"life_slot":slot})
	check(allocated==100 and P.Delivery.remaining(p,0,10)==50,"twenty consecutive slices partition exact paid energy")
	var maxrate:=p.duplicate(true);maxrate.delivery={"mode":"pulse","start":1,"interval":1,"count":60,"stream":true}
	check(not P.compile(maxrate).is_empty(),"sixty physics samples legal")
	var invalid:=maxrate.duplicate(true);invalid.split=[{"angle":-15,"share":50},{"angle":15,"share":50}]
	check(P.compile(invalid).is_empty(),"reject zero-token slices")
	invalid=p.duplicate(true);invalid.delivery.erase("stream")
	check(P.compile(invalid).is_empty(),"legacy pulse limits remain unchanged")

	var low:=p.duplicate(true);low.erase("output")
	check(P.recipe_key(low)!=P.recipe_key(p) and RT.Stamina.price(p.base,0,p)==4320 and RT.Stamina.price(low.base,0,low)==720,"sixfold paid energy and distinct archive identity")
	var bad:=p.duplicate(true);bad.output=625
	check(P.compile(bad).is_empty(),"reject over budget")
	bad=p.duplicate(true);bad.materialize=true
	check(P.compile(bad).is_empty(),"unsupported material cannot overdraw")
	a.energy=71.0
	check(not RT.Stamina.available(a,p.base,0,p),"insufficient SP refuses")
	a.energy=98.0
	game.ecology_view.sync_actors(false);game.ecology_view.selected=a.uid;game.player_research_button.pressed.emit();await process_frame
	var ed=game.ecology_view.skill_editor
	check(is_instance_valid(ed) and ed.visible,"formal HUD opens")
	if not is_instance_valid(ed) or not ed.visible:result();return
	ed.advanced_switch.button_pressed=true
	var single:Dictionary={"base":P.Capability.ID,"carrier":"cloud","mix":{"FIRE":100},"payload":[{"kind":"damage","share":100}]}
	ed.set_recipe(single);ed.refresh()
	ed.pulse_count.value=4;ed.pulse_start.value=58;ed.pulse_gap.value=58
	check(not ed.draft().is_empty() and ed.draft().delivery.start+ed.draft().delivery.interval*3<=60,"pulse timing controls clamp to legal physical life")
	ed.pulse_count.value=1
	check(ed.draft()==single,"single pulse reset preserves legal plain cast")
	ed.set_recipe(low);ed.refresh()
	ed.output_scale.value=600;ed.pulse_count.value=20;ed.pulse_gap.value=1;ed.pulse_start.value=7
	check(ed.pulse_count.value==20 and ed.draft()==p,"direct output and pulse controls create exact canonical recipe")
	check(ed.output_scale.value==600 and ed.draft()==p and not ed.get_ok_button().disabled,"editor roundtrip and valid submission")
	if DisplayServer.get_name()!="headless":
		await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.motion-unification/formation-vm-dec07/editor.png")
	ed.get_ok_button().pressed.emit();await process_frame
	check(a.get("skill_research",{}).get("recipe",{})==p,"actual research submission")
	if not a.has("skill_research"):result();return
	var hold:Dictionary={"carrier":"line","mix":{"FIRE":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,b,hold),"legal opposing training cast")
	var sid:=begin(w,a,b)
	check(sid!="","mutual spar")
	if sid=="":result();return
	var release:Dictionary={};var terminal:Dictionary={};var active_copy=null;var captured:=false
	for i in range(1200):
		w.advance_realtime(w.Motor.DT)
		if active_copy!=null:active_copy.advance_realtime(w.Motor.DT)
		for e in w.events:
			if e.uid!=a.uid or e.data.get("session")!=sid:continue
			if e.kind=="rt_move_released" and P.same_recipe(e.data.get("program",{}),p):release=e.data
			if e.kind=="battle_action" and not e.data.get("rt",{}).get("branch_partial",false) and P.same_recipe(e.data.get("program",{}),p):terminal=e.data
		if not release.is_empty() and not captured:
			captured=true;active_copy=clone(w)
			if DisplayServer.get_name()!="headless":
				game.ecology_view.sync_actors(false);await process_frame;await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.motion-unification/formation-vm-dec07/wave.png")
		if not release.is_empty() and terminal.is_empty() and w.duels.has(sid) and w.duels[sid].rt.motors[a.uid].get("age",0)==20 and DisplayServer.get_name()!="headless":
			game.ecology_view.sync_actors(false);await process_frame;await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.motion-unification/formation-vm-dec07/wave-mid.png")
		if not terminal.is_empty() or not w.duels.has(sid):break
	check(not release.is_empty() and RT.Stamina.valid_cost(release,p.base) and release.stamina_before-release.stamina_after==4320,"real 72 SP debit")
	check(not terminal.is_empty() and RT.Stamina.valid_cost(terminal,p.base) and terminal.stamina_cost==4320,"terminal retains exact payment")
	if not terminal.is_empty():
		print("WAVE_RECEIPT ",terminal)
		check(terminal.get("branch_damage",0)>0 and terminal.rt.get("branch_rows",[]).size()>0,"actual pulse damage")
		var total:=0
		for x in w.events:
			if x.uid==a.uid and x.kind=="battle_action" and x.data.get("session")==sid and x.data.get("rt",{}).get("branch_partial",false):
				total+=int(x.data.rt.get("payload_budget",{}).get("share",0))
				var c:Dictionary=x.data.rt.get("carrier",{})
				check(x.data.rt.payload_budget.share==5 and c.age==7+c.life_slot,"real pulse uses one paid five percent slice at exact tick")
		check(total>0 and total<=100,"no duplicated branch energy")
		check(terminal.rt.branch_rows.size()>=5,"multiple consecutive real contacts")
	check(active_copy!=null and clone(w)!=null,"active and terminal snapshots restore")
	if not release.is_empty():
		var forged:=release.duplicate(true);forged.stamina_cost=720;forged.stamina_after=forged.stamina_before-720
		check(not RT.Stamina.valid_cost(forged,p.base),"forged underpayment refused")
	root.remove_child(game);game.free();result()
