extends "res://tools/qa_cave_expeditions_dec13.gd"
# Only existing, permitted native social cave spar. Not hostile raid proof.
func walk_actor(w,a:Dictionary,goal:Vector2i)->bool:
	if w.pos(a.underground.cell)==goal:return true
	w.Caves.request_move(w,a,goal)
	for tick in range(16000):
		if not a.underground.has("motion"):break
		w.Caves.advance(w,a)
	return w.pos(a.underground.cell)==goal and not a.underground.has("motion")
func ready(w,a:Dictionary)->void:
	a.activity="rest";a.energy=98.0;a.hunger=5.0;a.thirst=5.0;a.stress=0.0;a.social=10.0;a.cleanliness=100.0;a.nature="JOLLY";a.sleep_pressure=0
	for k in a.contest:a.contest[k]=200
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var hero:Dictionary=g.native_avatar.body(g)
	var cave:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax" and c.get("large_gallery_v1",false):cave=c;break
	check(not cave.is_empty(),"real formal wide cave")
	if cave.is_empty():result();return
	var mouth:Vector2i=w.pos(cave.portals[0].surface)
	check(stand(g,mouth) and g.mountain_portal(),"actual player native entrance")
	if not hero.has("underground"):result();return
	var entry:Vector2i=w.pos(cave.portals[0].inside)
	var here:Vector2i=entry
	for k in cave.tiles:
		var q:Vector2i=w.Caves.point(k)
		if q.distance_to(entry)<3 or q.distance_to(entry)>6:continue
		if not w.Caves.floor_clear(cave,hero,Vector2(q)*32.0) or w.Caves.actor_path(w,cave,hero,entry,q).is_empty():continue
		here=q;break
	check(here!=entry and travel(g,cave,here),"native player vacates mouth")
	var uid:String=w.spawn("RATTATA",mouth,"MALE")
	check(uid!="" and w.Caves.enter(w,w.animals[uid],cave.id,0),"native first rodent entry")
	if uid=="" or not w.animals[uid].has("underground"):result();return
	var a:Dictionary=w.animals[uid]
	var site:Vector2i=entry
	var second:Vector2i=entry
	for k in cave.tiles:
		var q:Vector2i=w.Caves.point(k)
		if q.distance_to(here)>4 or q.distance_to(here)<2 or q.distance_to(entry)<2 or not w.Caves.combat_clear(w,a,Vector2(q)*32.0,Vector2(q)*32.0):continue
		if cave.tiles[k].room in ["nursery","passage","storage"]:continue
		if w.Caves.actor_path(w,cave,a,entry,q).is_empty():continue
		for d in w.Caves.DIRS:
			var r:Vector2i=q+d
			if r==entry or r==here or w.Caves.tile(cave,r).get("room","passage") in ["nursery","passage","storage"] or not w.Caves.combat_clear(w,a,Vector2(r)*32.0,Vector2(r)*32.0):continue
			site=q;second=r;break
		if site!=entry:break
	check(site!=entry and walk_actor(w,a,site),"native first fighter walks to legal room")
	var foe:String=w.spawn("RATTATA",mouth,"FEMALE")
	check(foe!="" and w.Caves.enter(w,w.animals[foe],cave.id,0),"native second rodent entry")
	if foe=="" or not w.animals[foe].has("underground"):result();return
	var b:Dictionary=w.animals[foe]
	check(walk_actor(w,b,second),"native opposing fighter walks to legal room")
	w.Trainer.bind(w,a,w.Trainer.PLAYER,"POKEBALL",false)
	a.relationships[w.Trainer.PLAYER]={"affinity":95,"trust":95,"contact_minutes":300,"last_contact":w.minute}
	for pair in [[a,b],[b,a]]:
		ready(w,pair[0]);pair[0].relationships[pair[1].uid]={"affinity":95,"trust":95,"contact_minutes":300,"last_contact":w.minute}
		w.individual.update_level(pair[0],35);pair[0].hp=w.Vitals.maximum(pair[0]);pair[0].hp_residual=0.0
		if not pair[0].moves.any(func(x):return x.id=="TACKLE"):
			var unit=w.individual.unit(pair[0]);unit.learn_move("TACKLE",0 if pair[0].moves.size()>=4 else -1);pair[0].merge(unit.state,true)
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add("ZRING");bag.add("NORMALIUMZ");w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	var view=g.cave_view
	g.orbit_center();g.camera.force_update_scroll();await process_frame;view.sync(0.0)
	check(view.animator.visual_world==w,"underground animator binds actual world")
	check(view.actors.has(uid) and view.actors.has(foe),"both native fighters visible")
	var started:Dictionary=g.trainer_battle_action("start","",foe,"always",uid)
	print("CAVE_SPARRING_START ",started)
	check(started.get("ok",false),"actual allowed trainer cave spar")
	var sid:String=w.duel_of(uid)
	if sid=="":result();return
	check(w.duels[sid].get("cave","")==cave.id and not w.duels[sid].get("hostile",false),"existing lawful underground spar only")
	w.Realtime.Command.bind_direct(w,foe)
	var before_order:Dictionary=g.snapshot()
	var order:Dictionary=g.trainer_battle_action("z_move","TACKLE",foe,"always",uid)
	check(order.ok,"real Z move order underground")
	if not order.ok:print(order);result();return
	var released:=false;var flight:=false;var impact:=false;var sound:=false;var resonance:=false
	var receipt:Dictionary={}
	for tick in range(850):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		view.sync(0.0)
		if view.actors.has(uid):
			var conv:Dictionary=view.actors[uid].get_meta("rt_visual_conversion",{})
			flight=flight or conv.get("move")=="BREAKNECKBLITZ"
		for fx in view.visual_transients:
			if not is_instance_valid(fx):continue
			if fx.has_meta("z_resonance"):resonance=true
			if fx.get_meta("special_receipt","")=="z_power_released":released=true
			if fx.get_meta("special_receipt","")=="z_power_settled":
				impact=fx.has_node("BattleVFX") and fx.get_node("BattleVFX").art.texture!=null
				sound=fx.get_node("ActionSound").playing
		for e in w.events:
			if e.uid==uid and e.kind=="battle_action" and e.data.get("z_conversion",{}).get("move")=="BREAKNECKBLITZ":receipt=e.data
		if not receipt.is_empty():break
	print("CAVE_Z_NATIVE ",receipt)
	check(released and resonance,"real Z release and ring resonance in cave")
	check(flight,"paid native dash carries actual Z visual metadata")
	check(int(receipt.get("damage",0))>0 and receipt.get("rt",{}).get("cave","")==cave.id,"actual native underground Z hit")
	check(impact and sound,"actual underground receipt creates existing impact atlas and playing audio")
	check(view.special_lights.size()<=2 and view.special_lights.any(func(lamp):return lamp.enabled and lamp.energy>0.0),"bounded shared lighting from real underground special receipt")
	check(view.visual_transients.any(func(fx):return is_instance_valid(fx) and fx.has_node("BattleVFX") and fx.get_node("BattleVFX").art.material!=null and fx.get_node("BattleVFX").art.material.light_mode==CanvasItemMaterial.LIGHT_MODE_UNSHADED),"paid special energy is actually visible in darkness")
	if not DisplayServer.get_name()=="headless":
		await capture("cave_special_z_lit_0839_dec14")
		var snapshot:Dictionary=w.snapshot()
		for yaw in [0.55,1.2]:
			g.orbit_set_pose(yaw,0.78);view.sync(0.0);await process_frame
			check(view.actors.has(uid) and view.actors.has(foe),"native fighters retained in rotated cave")
		check(w.snapshot()==snapshot,"camera changes do not affect world")
	var count_before:int=view.visual_transients.size()
	view.sync(0.0)
	check(view.visual_transients.size()<=count_before,"receipt cursor prevents repeat effect")
	w.Realtime.Command.bind_direct(w,"")
	check(g.apply_snapshot(g.snapshot()),"native snapshot with underground special action")
	w=g.ecology;view=g.cave_view;view.sync(0.0)
	check(view.visual_transients.is_empty(),"reload consumes old visual receipts without replay")
	# Same initial native session, same player command and RNG, but no
	# presentation. The actual hit and its paid receipt must match.
	check(g.apply_snapshot(before_order),"restore pre-order in-memory baseline for parity")
	w=g.ecology;view=g.cave_view
	view.animator.particles_enabled=false;view.animator.sounds_enabled=false
	w.Realtime.Command.bind_direct(w,foe)
	var silent_order:Dictionary=g.trainer_battle_action("z_move","TACKLE",foe,"always",uid)
	check(silent_order.ok,"same native player order with effects and audio off")
	var silent:Dictionary={}
	for tick in range(850):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT);view.sync(0.0)
		for e in w.events:
			if e.uid==uid and e.kind=="battle_action" and e.data.get("z_conversion",{}).get("move")=="BREAKNECKBLITZ":silent=e.data
		if not silent.is_empty():break
	print("CAVE_Z_SILENT ",silent)
	check(not silent.is_empty() and silent.damage==receipt.damage and silent.hp_before==receipt.hp_before and silent.hp_after==receipt.hp_after and silent.stamina_after==receipt.stamina_after and silent.z_conversion==receipt.z_conversion,"native damage, HP, stamina and conversion identical with effects disabled")
	check(view.special_lights.all(func(lamp):return not lamp.enabled) and view.visual_transients.all(func(fx):return not is_instance_valid(fx) or not fx.has_node("BattleVFX")),"no special light or particle created when disabled")
	print("CAVE_SPECIAL_VISUAL ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
