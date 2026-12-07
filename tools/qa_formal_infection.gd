extends "res://tools/qa_formal_ecology.gd"
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
func run()->void:
	start(); await process_frame
	var w=game.ecology
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.activities.clear(); w.minute=420
	var at:=Vector2i(-1,-1)
	for y in range(9,28):
		for x in range(10,22):
			var p:=Vector2i(x,y)
			if w.walkable(p) and w.walkable(p+Vector2i.RIGHT) and w.walkable(p+Vector2i.DOWN):
				at=p; break
		if at.x>=0: break
	check(at.x>=0,"legal isolated disease venue")
	if at.x<0: stop(); quit(2); return
	var attacker:String=w.spawn("CATERPIE",at,"FEMALE")
	var uid:String=w.spawn("CATERPIE",at+Vector2i.RIGHT,"MALE")
	var victim:Dictionary=w.animals[uid]
	victim.cleanliness=5.0; victim.hunger=5.0; victim.thirst=5.0; victim.energy=10.0
	# Only initial controlled conditions are set. The authoritative hit,
	# injury, contamination, KO/health and rest scheduler own all results.
	check(w.hit(w.animals[attacker],victim,ceili(float(victim.hp)*0.55),false,{"trauma":true}),"actual damaging event creates disease risk")
	check(not Injury.infected(victim) and victim.wound>20,"no injected infection")
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact(),"actual Route 1 entrance")
	check(follow(route_to(func(p):return w.distance(p,w.pos(victim.cell))<=4)),"walk within observation range")
	game.ecology_view.hud_canvas.hide()
	game.ecology_clock_enabled=true
	var timeout:=Time.get_ticks_msec()+18000
	while not Injury.infected(victim) and Time.get_ticks_msec()<timeout:
		await process_frame
	game.ecology_clock_enabled=false
	check(Injury.infected(victim) and victim.alive and int(w.totals.get("infections",0))==1,"actual main clock crosses infection threshold without scripted infection")
	if not Injury.infected(victim): stop(); quit(1); return
	await capture("formal_infection_007_active")
	var hit_count:int=w.totals.hit_serial
	check(follow(route_to(func(p):return p.x==Model.SEAM_X-1 and not game.edge_target(game.get_map_data(game.map_id),p,6).is_empty())),"walk to actual forest seam")
	var seam:Vector2i=game.cell
	check(game.request_step(6,false) and game.map_id==game.POND_ID and game.ecology==w,"east transition retains infected identity")
	var before_minute:int=w.minute; var before_health:float=Vitals.percent(victim)
	game.ecology_clock_enabled=true; await create_timer(2.5).timeout; game.ecology_clock_enabled=false
	check(w.minute>before_minute and Vitals.percent(victim)<before_health and w.totals.hit_serial==hit_count,"offscreen infection progresses without additional battle")
	check(game.save_queue.drain(),"infection state unified save")
	var saved:Dictionary=game.snapshot()
	stop(); start(); await process_frame; w=game.ecology; victim=w.animals[uid]
	check(norm(game.snapshot())==norm(saved) and Injury.infected(victim),"exact infected registry restored from eastern map")
	var state:=norm(w.snapshot()); Injury.tick(w,victim)
	check(norm(w.snapshot())==state,"same-minute illness settlement cannot replay on reload")
	check(game.request_step(4,false) and game.cell==seam and game.ecology==w,"return west without replacing registry")
	# Advance actual scheduler, not direct health or cleanliness writes.
	# Severe trauma includes an actual exhausted starting state. Assess
	# multi-day recovery, including its 24h intermediate result; no health
	# injection or skip of the scheduler. The initial 24h run is retained.
	var recovery_start:int=w.minute
	for i in range(864):
		w.tick()
		if i%144==143: print("FORMAL_RECOVERY_TRACE ",JSON.stringify({"elapsed":w.minute-recovery_start,"health":Vitals.percent(victim),"infection":victim.infection_load,"wound":victim.wound,"energy":victim.energy,"hunger":victim.hunger,"thirst":victim.thirst,"activity":victim.activity}))
		if not victim.alive or (not Injury.infected(victim) and victim.wound==0 and victim.bleeding==0): break
	game.ecology_view.sync_actors()
	print("FORMAL_RECOVERY ",JSON.stringify({"uid":uid,"minute":w.minute,"alive":victim.alive,"health":Vitals.percent(victim),"infection":victim.infection_load,"wound":victim.wound,"bleeding":victim.bleeding,"cleanliness":victim.cleanliness}))
	check(victim.alive and victim.wound==0 and victim.bleeding==0 and not Injury.infected(victim),"actual autonomous recovery after cross-map reload")
	check(int(w.totals.get("infections_resolved",0))==1 and w.totals.hit_serial==hit_count,"one onset and recovery without additional damage receipts")
	game._commit_autosave(); check(game.save_queue.drain(),"recovered individual saved")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_INFECTION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
