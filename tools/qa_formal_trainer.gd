extends SceneTree
const Training=preload("res://runtime/ecology/ecology_trainer.gd")
const MODEL=preload("res://runtime/ecology/caterpie_world.gd")
var failed:=0
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false
	game.ecology_clock_enabled=false
	root.add_child(game)
	await process_frame
	var w=game.ecology
	if w==null or not "trainers" in w:
		check(false,"formal world trainer owner missing")
		game.queue_free(); quit(1); return
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal founder registry retained")
	var before_count:int=w.animals.size()
	var player:=Training.PLAYER
	check(Training.register(w,player,Training.STARTER_BALLS),"native bag starter allocation")
	check(not Training.register(w,player,Training.STARTER_BALLS),"cannot allocate starter kit twice")
	var b=Training.bag(w,player)
	check(b.quantity("POKEBALL")==Training.STARTER_BALLS,"starter inventory count")
	var a:Dictionary={}
	var point:=Vector2i(-1,-1)
	# Real founder: choose a stationary valid actor and legal visible player cell.
	for candidate in w.animals.values():
		if not Training.quiet(w,candidate) or candidate.hp<=0: continue
		var here:Vector2i=w.pos(candidate.cell)
		for d in w.DIRS:
			var p:Vector2i=here+d*3
			if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p): continue
			if Training.eligible(w,player,p,candidate): a=candidate; point=p; break
		if not a.is_empty(): break
	if a.is_empty():
		check(false,"no physically reachable initial founder")
		game.queue_free(); quit(1); return
	var uid:String=a.uid
	var identity:Array=[a.uid,a.personal_id,a.species_id,a.iv.duplicate(true),a.ev.duplicate(true),a.moves.duplicate(true)]
	var hp:int=a.hp
	var rng_before:String=str(w.rng.state)
	check(not Training.throw_ball(w,player,Vector2i(-1,-1),uid,"POKEBALL").ok and str(w.rng.state)==rng_before and Training.bag(w,player).quantity("POKEBALL")==Training.STARTER_BALLS,"invalid reach consumes no ball or RNG")
	# Actual native rolls, never force a successful result. Positive capture
	# is not counted unless a normal paid ball truly succeeds.
	var attempts:=0
	var caught:=false
	while attempts<Training.STARTER_BALLS:
		if not Training.eligible(w,player,point,a): break
		var result:=Training.throw_ball(w,player,point,uid,"POKEBALL")
		if not result.get("ok",false): break
		attempts+=1
		if result.get("caught",false): caught=true; break
		# A frightened target is allowed to settle without invented care.
		# Do not artificially change HP, trust, or RNG to force success.
		w.Defense.clear(w,a,"qa_wait_for_second_throw")
	check(attempts>0 and Training.bag(w,player).quantity("POKEBALL")==Training.STARTER_BALLS-attempts,"exact one ball per actual attempt")
	check(caught,"real native capture succeeded")
	if caught:
		check(a.uid==uid and w.animals.size()==before_count and Training.team(w,player)==[uid],"same UID, one roster projection")
		check([a.uid,a.personal_id,a.species_id,a.iv,a.ev,a.moves]==identity and int(a.hp)==hp,"attributes, HP, moves unchanged")
		check(Training.contained(a) and not w.visible_body(a) and not w.Profiles.mobile(a),"contained actor absent from world and motor")
		check(not Training.throw_ball(w,player,point,uid,"POKEBALL").ok,"no double capture")
		var save:Dictionary=w.snapshot()
		var replacement=MODEL.new()
		replacement.configure_kanto_test_profile(true)
		replacement.spatial_motion_enabled=true; replacement.size_variation_enabled=true
		replacement.realtime_combat_enabled=true; replacement.continuous_ground_enabled=true; replacement.continuous_space_enabled=true
		replacement.caves_enabled=true; replacement.environment_enabled=true; replacement.rodent_family_enabled=true; replacement.bird_family_enabled=true
		var loaded:bool=replacement.restore(save)
		check(loaded,"real snapshot restores captured actor and inventory")
		if loaded:
			check(Training.team(replacement,player)==[uid] and Training.contained(replacement.animals[uid]),"saved ownership and containment preserved")
			check(Training.bag(replacement,player).quantity("POKEBALL")==Training.STARTER_BALLS-attempts,"saved ball expenditure")
		var old:Dictionary=a.duplicate(true)
		w.bio_actor(uid)
		check(a==old,"contained clock does not simulate stale outside location")
		w.player_obstacle=point
		var released:=Training.release_actor(w,player,point,uid)
		check(released and w.visible_body(a) and w.animals.size()==before_count,"legal release reuses same entity")
		if released:
			check(Training.set_mode(w,player,uid,"follow") and a.trainer_mode=="follow","follow is a goal")
			check(not Training.set_mode(w,"trainer:stranger",uid,"stay"),"unauthorized instruction rejected")
			check(Training.set_mode(w,player,uid,"stay") and Training.set_mode(w,player,uid,"free"),"stay and free goals")
			check(Training.recall(w,player,point,uid) and Training.contained(a),"recall through spatial admission")
	print("TRAINER_QA ",checks-failed,"/",checks)
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
