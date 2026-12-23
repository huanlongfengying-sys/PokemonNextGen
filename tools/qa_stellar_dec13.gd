extends SceneTree
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
var fails:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:fails+=1
	print("PASS " if ok else "FAIL ",label)
func done()->void:
	print("STELLAR_QA ",checks-fails,"/",checks)
	quit(0 if fails==0 else 1)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game)
	await process_frame
	var w=game.ecology
	var owner:=Trainer.PLAYER
	if not w.trainers.has(owner):Trainer.register(w,owner,10)
	var at:=Vector2i(-1,-1)
	for y in range(game.cell.y-4,game.cell.y+8):
		for x in range(game.cell.x-4,game.cell.x+8):
			var p:=Vector2i(x,y)
			if w.distance(p,game.cell)<2 or w.distance(p,game.cell)>5:continue
			if [p,p+Vector2i.RIGHT,p+Vector2i.DOWN,p+Vector2i.RIGHT+Vector2i.DOWN].all(func(q):return w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q)) and [p,p+Vector2i.RIGHT].all(func(q):return w.region_id(q)==w.region_id(game.cell) and w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(q.x*32.0,q.y*32.0,8))):
				at=p;break
		if at.x>=0:break
	check(at.x>=0,"real legal ground")
	if at.x<0:done();return
	var uid:String=w.spawn("CATERPIE",at,"FEMALE")
	var foe:String=w.spawn("CATERPIE",at+Vector2i.RIGHT,"MALE")
	check(uid!="" and foe!="","native actors")
	if uid=="" or foe=="":done();return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for p in [a,b]:
		p.activity="rest";p.sleep_pressure=0;p.hunger=5;p.thirst=5;p.energy=95;p.stress=0;p.social=20
		p.relationships[foe if p.uid==uid else uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}

	var bag=Trainer.bag(w,owner)
	check(bag.add("TERAORB") and bag.add("STELLARTERASHARD",50),"controlled real inventory")
	w.trainers[owner].bag=bag.snapshot()
	check(Special.change_type(w,owner,uid,"STELLARTERASHARD").ok and a.tera_type=="STELLAR","paid stellar shard conversion")
	check(w.Realtime.Command.start(w,owner,game.cell,uid,foe),"native encounter")
	var sid:String=w.duel_of(uid)
	if sid=="":done();return
	for i in range(12):
		w.Combat.tick(w)
		if w.duels.has(sid) and w.duels[sid].phase=="realtime":break
		w.advance_realtime(0.5)
	if not w.duels.has(sid) or w.duels[sid].phase!="realtime":check(false,"battle ready");done();return
	var s:Dictionary=w.duels[sid]
	check(game.trainer_battle_action("tera","","","always",uid).ok,"stellar activated by native order")
	check(w.Realtime.TransformSkill.types(w,a)==["BUG"],"stellar retains defensive types")
	var P=w.Realtime.Program
	var recipe:Dictionary=P.native_recipe(w,"TACKLE")
	var blast:Dictionary=P.native_recipe(w,"TERABLAST")
	check(is_equal_approx(P.AbilityEffects.stab(w,a,"NORMAL"),1.2) and is_equal_approx(P.AbilityEffects.stab(w,a,"BUG"),2.0),"first-use native and nonnative boosts")
	check(Special.base_power(w,a,40.0,"TACKLE",recipe)==60.0,"native low power floor")
	check(P.damage_mix(w,a,blast)=={"STELLAR":100} and Special.base_power(w,a,80.0,"TERABLAST",blast)==100.0,"stellar blast element and power")
	check(P.damage_effectiveness(w,a,b,blast,"STELLAR")==1.0,"stellar damage vs ordinary defender")
	check(not w.Realtime.Command.issue(w,owner,game.cell,uid,"move","TERABLAST",foe).ok,"does not grant unlearned blast")
	check(w.Realtime.Command.issue(w,owner,game.cell,uid,"move","TACKLE",foe).ok,"actual learned attack ordered")
	for i in range(720):
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="stellar_action_settled" and e.uid==uid):break
		if not w.duels.has(sid):break
	var events:Array=w.events.filter(func(e):return e.kind=="stellar_action_settled" and e.uid==uid)
	check(not events.is_empty(),"native paid hit consumes stellar element")
	if events.is_empty():print("DIAG ",w.events.filter(func(e):return e.uid==uid and e.kind in ["rt_move_released","battle_action"]));done();return
	check("NORMAL" in events[0].data.types,"actual damaging element consumed")
	if w.duels.has(sid):
		check(Special.used_types(w,a).has("NORMAL") and is_equal_approx(P.AbilityEffects.stab(w,a,"NORMAL"),1.0),"no repeated nonnative boost")
		check(is_equal_approx(P.AbilityEffects.stab(w,a,"BUG"),2.0),"unused element keeps boost")
		var snapshot:Dictionary=w.snapshot()
		var restored=load("res://runtime/ecology/caterpie_world.gd").new()
		restored.configure_kanto_test_profile(true)
		restored.spatial_motion_enabled=true;restored.size_variation_enabled=true
		restored.realtime_combat_enabled=true;restored.continuous_ground_enabled=true;restored.continuous_space_enabled=true
		restored.caves_enabled=true;restored.environment_enabled=true;restored.rodent_family_enabled=true;restored.bird_family_enabled=true
		var ok:bool=restored.restore(snapshot)
		check(ok,"active stellar snapshot restored")
		if ok:check(Special.used_types(restored,restored.animals[uid]).has("NORMAL"),"used element persisted")
	else:check(false,"battle ended before persistence check")
	done()
