extends "res://tools/qa_formal_research_flow_dec07.gd"
func make(w,p:Vector2i)->Dictionary:
	var uid:String=w.spawn("CHARIZARD",p,"FEMALE",false,[],true)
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
	var a:=make(w,at);var b:=make_actor(w,at+Vector2i.RIGHT)
	if "ko" not in OS.get_cmdline_user_args():w.individual.update_level(b,80)
	check(not a.is_empty() and not b.is_empty(),"native fire flying body and partner")
	if a.is_empty() or b.is_empty():result();return
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var raw:Dictionary={"base":P.Capability.part_id("claw"),"carrier":"part_contact","mix":{"FLYING":100},"formation":{"compression":50,"spin":1800,"shear":75},"output":300}
	if "payload" in OS.get_cmdline_user_args():raw.payload=[{"kind":"damage","share":100}]
	if "throw" in OS.get_cmdline_user_args():raw.formation.release=8
	raw.vm=[{"op":"remember","slot":"r0","value":{"const":100}},{"op":"wait","ticks":8},{"op":"turn","degrees":25},{"op":"track","rate":10},{"op":"motion","param":"velocity","value":{"metric":"r0"}}]

	var p:=P.compile(raw)
	check(not p.is_empty() and P.knows(w,a,p),"legal rotating compressed attached sphere")
	if p.is_empty():result();return
	check(P.same_recipe(P.invention_graph(p),p),"canonical graph roundtrip")
	if "throw" in OS.get_cmdline_user_args():
		var o:Vector2=w.Motor.point(a);var h:=Vector2.RIGHT
		var trace:Dictionary={"targets":[],"bounces":[]}
		for i in range(60):
			trace.targets.append(RT.Motor.pack(o+Vector2(68,0)))
		var attach:=RT.BodySkill.program_state(a,p,o,h,8,trace)
		var flight:=RT.BodySkill.program_state(a,p,o,h,18,trace)
		var first:=RT.BodySkill.program_state(a,p,o,h,9,trace)
		check(first.heading.angle()>0.05 and absf(flight.heading.angle())<absf(first.heading.angle()),"post-release turn and live tracking steer detached carrier")
		check(attach.registers.r0==100 and flight.registers.r0==100 and flight.pc>attach.pc,"same register and task execution persists across release")
		check(RT.BodySkill.program_state(a,p,o,h,18,trace).point==flight.point,"deterministic replay")
		check(not attach.contact_enabled and flight.contact_enabled and not flight.anchored and Vector2(flight.point).distance_to(Vector2(attach.point))>28.0,"detached trajectory follows real limb endpoint then travels")
		check(P.recipe_key(p)!=P.recipe_key(p.merged({"formation":{"compression":50,"spin":1800}},true)),"throw identity distinct")

	var initial:=P.Formation.flow(p,0);var later:=P.Formation.flow(p,60)
	check(initial.core>initial.shell and later.core>later.shell and later.core-later.shell<initial.core-initial.shell,"viscous differential rotation decays")
	check(absf(initial.core+initial.shell-later.core-later.shell)<0.001 and absf(initial.retained-1.0)<0.001 and later.retained<initial.retained,"angular momentum conserved and energy dissipated")
	check(P.Formation.power_factor(p,60)<P.Formation.power_factor(p,0) and P.Formation.impulse_factor(p,60)>P.Formation.impulse_factor(p,0),"actual age changes transfer and residual power")
	var unsheared:=p.duplicate(true);unsheared.formation.erase("shear")
	check(P.recipe_key(p)!=P.recipe_key(unsheared),"shear archive identity")
	var wide:=p.duplicate(true);wide.formation.compression=100
	check(P.Formation.radius(p)<P.Formation.radius(wide) and P.Formation.power_factor(p)>P.Formation.power_factor(wide),"compression exchanges reach for local intensity")
	var still:=p.duplicate(true);still.formation.spin=0;still.formation.erase("shear")
	check(P.Formation.phase(p,1)!=P.Formation.phase(p,2) and P.Formation.impulse_factor(p)>0.0 and P.Formation.power_factor(p)<P.Formation.power_factor(still),"spin rotates independently and reserves energy for recoil")
	check(P.recipe_key(p)!=P.recipe_key(wide) and P.recipe_key(p)!=P.recipe_key(still),"distinct archive identities")
	if "payload" in OS.get_cmdline_user_args():
		check(P.has_payload(p),"same formation combines with ordinary effect recipe")

	var bad:=p.duplicate(true);bad.formation.spin=1900
	check(P.compile(bad).is_empty(),"reject excessive spin")
	bad=p.duplicate(true);bad.carrier="ball";bad.base=P.Capability.ID
	check(P.compile(bad).is_empty(),"reject unsupported detached formation")
	check(not P.knows(w,b,p),"incompatible body and energy cannot learn")
	game.ecology_view.sync_actors(false);game.ecology_view.selected=a.uid;game.player_research_button.pressed.emit();await process_frame
	var ed=game.ecology_view.skill_editor
	check(is_instance_valid(ed) and ed.visible,"actual research interface")
	if not is_instance_valid(ed) or not ed.visible:result();return
	var basic:=p.duplicate(true);basic.erase("formation");basic.erase("output")
	ed.advanced_switch.button_pressed=true;ed.set_recipe(basic);ed.refresh()
	ed.formation_toggle.button_pressed=true;ed.compression.value=50;ed.spin_rate.value=1800;ed.shear_rate.value=75;ed.output_scale.value=300
	if "throw" in OS.get_cmdline_user_args():ed.release_tick.value=8
	check(ed.draft()==p and not ed.get_ok_button().disabled,"direct controls compose rotating sphere")
	if DisplayServer.get_name()!="headless":
		await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.motion-unification/formation-vm-dec07/shear-editor.png")
	ed.get_ok_button().pressed.emit();await process_frame
	check(a.get("skill_research",{}).get("recipe",{})==p,"actual research submission")
	if not a.has("skill_research"):result();return
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,b,hold),"legal sparring partner")
	var sid:=""
	if Combat.start(w,a.uid,b.uid,true):
		sid=w.duel_of(a.uid)
		for n in range(400):
			Combat.tick(w)
			if not w.duels.has(sid):sid="";break
			if w.duels[sid].phase=="realtime":break
			w.advance_realtime(w.Motor.DT)
	# Move the partner away in real bounded motor steps before the cast.
	# Keep existing terrain, movement payments and legal arena slots.
	if sid!="" and "throw" in OS.get_cmdline_user_args():
		var h:Vector2=(w.Motor.point(b)-w.Motor.point(a)).normalized()
		for n in range(12):
			if not w.Motor.move(w,b,w.Motor.point(b)+h*3.0):break
		check(w.Motor.point(b).distance_to(w.Motor.point(a))>44.0,"legal separation permits observable flight")
	check(sid!="","mutual spar")
	if sid=="":result();return
	var release:Dictionary={};var terminal:Dictionary={};var copied=false;var flight_seen:=false
	for i in range(1500):
		w.advance_realtime(w.Motor.DT)
		for e in w.events:
			if e.uid!=a.uid or e.data.get("session")!=sid:continue
			if e.kind=="rt_move_released" and P.same_recipe(e.data.get("program",{}),p):release=e.data
			if e.kind=="battle_action" and P.same_recipe(e.data.get("program",{}),p):terminal=e.data
		if not release.is_empty() and not copied:
			copied=true;check(clone(w)!=null,"active paid formation restores")
			if DisplayServer.get_name()!="headless":
				game.ecology_view.sync_actors(true);game.ecology_view.sync_realtime_actors();game.ecology_view.animate_actors(w.Motor.DT)
				var node:Node2D=game.ecology_view.actors.get(a.uid)
				check(node!=null and node.get_node("SkillGlow").visible and node.has_meta("rt_body_offset"),"visible energy volume attached to actual limb")
				await process_frame;await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.motion-unification/formation-vm-dec07/impact.png")
		if "throw" in OS.get_cmdline_user_args() and not flight_seen and w.duels.has(sid):
			var motor:Dictionary=w.duels[sid].rt.motors[a.uid]
			if motor.phase=="dash" and motor.age>=16 and P.same_recipe(motor.attack.get("program",{}),p):
				flight_seen=true
				var copy=clone(w)
				check(copy!=null,"snapshot restores during detached flight")
				check(motor.attack.body_trace.targets.size()==int(motor.age),"reactive target trace persists through release")
				if copy!=null:
					var c:Dictionary=copy.duels[sid].rt.motors[a.uid]
					var restored:Dictionary=RT.BodySkill.program_state(copy.animals[a.uid],p,copy.Motor.point(copy.animals[a.uid]),RT.Motor.unpack(c.heading),int(c.age),c.attack.body_trace)
					var actual:Dictionary=RT.BodySkill.program_state(a,p,w.Motor.point(a),RT.Motor.unpack(motor.heading),int(motor.age),motor.attack.body_trace)
					check(Vector2(restored.point).distance_to(Vector2(actual.point))<0.002,"restored flight state exactly reconstructed")
				if DisplayServer.get_name()!="headless":
					game.ecology_view.sync_realtime_actors();game.ecology_view.animate_actors(w.Motor.DT)
					var node:Node2D=game.ecology_view.actors.get(a.uid)
					check(node!=null and node.get_node("SkillGlow").visible and Vector2(node.get_meta("rt_body_offset",Vector2.ZERO)).length()>30.0,"GPU flying ball no longer overlaps limb")
					await process_frame;await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("res://.motion-unification/formation-vm-dec07/shear-flight.png")
		if not terminal.is_empty() or not w.duels.has(sid):break
	check(not release.is_empty() and RT.Stamina.valid_cost(release,p.base) and release.stamina_cost==2160,"actual 36 SP debit")
	print("FORMATION_TERMINAL ",terminal)
	check(not terminal.is_empty() and terminal.get("damage",0)>0 and terminal.get("rt",{}).has("body"),"actual local swept contact")
	check(terminal.get("rt",{}).get("impulse",0)>0 and terminal.get("rt",{}).has("recoil"),"real rotational impact transfers impulse")
	if "throw" in OS.get_cmdline_user_args():check(flight_seen and terminal.get("rt",{}).get("body",{}).get("age",0)>8,"no contact before detachment")
	if "payload" in OS.get_cmdline_user_args():check(terminal.get("rt",{}).get("payload_budget",{}).get("share",0)==100,"real payload has original paid budget")

	print("VALIDATORS ",Combat.valid_receipts(w,w.events,w.animals,w.totals,w.minute)," research ",P.valid_research_receipts(w.animals,w.events)," energy ",P.Energy.valid_history(w,w.animals,w.events)," wisdom ",P.Wisdom.valid_history(w,w.animals,w.events)," individual ",P.valid_actor(a,int(w.totals.battle_serial),w.minute)," rt ",RT.valid_proof(w,terminal,a,b,true))
	for e in w.events:
		if e.kind in ["hit","battle_action"] and e.data.get("program",{}).has("formation"):
			print("PROOF ",e.kind," ",RT.valid_proof(w,e.data,a,b,e.kind=="hit" or e.data.get("effect")=="damage")," ",e.data)
	if "ko" in OS.get_cmdline_user_args():check(b.hp==0 and clone(w)!=null,"immediate KO active snapshot restores")
	else:check(b.hp>0 and clone(w)!=null,"non-KO active snapshot restores")
	var before:Vector2=w.Motor.point(b)
	for i in range(10):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
	if "ko" not in OS.get_cmdline_user_args():check(w.Motor.point(b).distance_to(before)>0.01,"recoil actually changes physical position")
	print("DUEL_STATE ",w.duels.get(sid,{}).get("rt",{}).get("ending","")," target hp ",b.hp," active ",w.duels.has(sid))
	if w.duels.has(sid):
		print("DUEL_VALID ",RT.valid(w,w.duels[sid],w.animals))
		for i in range(100):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
	check(clone(w)!=null,"terminal formation and recoil restore")
	if not terminal.is_empty():
		var forged:=terminal.duplicate(true);forged.stamina_cost=720;forged.stamina_after=forged.stamina_before-720
		check(not RT.Stamina.valid_cost(forged,p.base),"underpaid high output denied")
		var snapshot:Dictionary=w.snapshot()
		for e in snapshot.events:
			if e.kind=="battle_action" and e.data.get("serial")==terminal.serial:e.data.rt.impulse+=1.0
		var restored=clone(w)
		check(restored!=null and not restored.restore(snapshot),"forged impact impulse denied")
	root.remove_child(game);game.free();result()
