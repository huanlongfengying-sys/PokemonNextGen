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
	print("SPECIAL_BATTLE_QA ",checks-fails,"/",checks)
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
	check(bag.quantity("TERAORB")==0,"no free orb")
	var started:bool=w.Realtime.Command.start(w,owner,game.cell,uid,foe)
	check(started,"trainer native battle")
	if not started:
		print("DIAG hear=",w.Realtime.Command.hear(w,owner,game.cell,a)," ready=",w.Combat.trainer_challenge_ready(w,a),"/",w.Combat.trainer_challenge_ready(w,b)," visible=",w.visible_body(b)," venue=",w.Combat.venue(w,a,b)," willing=",w.Combat.Traits.willing(a,b,"social"),"/",w.Combat.Traits.willing(b,a,"social")," status=",a.status,"/",b.status," levels=",a.level,"/",b.level)
		print("DETAIL ",w.Combat.Climate.active(w,a)," mobile ",w.Combat.Profiles.mobile(a)," native ",w.Realtime.native_ready(a)," continue ",w.Combat.can_continue(a,false,true)," hp ",a.hp," sleep ",a.sleep_pressure," nursery ",w.Tribes.protected_nursery(w,w.pos(a.cell))," age ",a.get("age")," moves ",a.moves)
		done();return
	var sid:String=w.duel_of(uid)
	for i in range(12):
		w.Combat.tick(w)
		if w.duels.has(sid) and w.duels[sid].phase=="realtime":break
		w.advance_realtime(0.5)
	check(w.duels.has(sid) and w.duels[sid].phase=="realtime","native realtime phase")
	if not w.duels.has(sid) or w.duels[sid].phase!="realtime":done();return
	var s:Dictionary=w.duels[sid]
	var identity:Array=[a.uid,a.species_id,a.personal_id,a.hp,a.moves.duplicate(true),a.iv.duplicate(true)]
	var original:Array=w.Realtime.TransformSkill.types(w,a)
	game.ecology_view.sync_actors()
	await process_frame
	check(original==["BUG"],"native type")
	a.tera_type="GROUND"
	check(not w.Realtime.Command.issue(w,owner,game.cell,uid,"tera").ok,"reject missing orb")
	check(bag.add("TERAORB"),"fixture legitimate key item")
	w.trainers[owner].bag=bag.snapshot()
	var before:float=w.Combat.effectiveness(w,b,a,"ELECTRIC")
	var result:Dictionary=game.trainer_battle_action("tera","","","always",uid)
	check(result.get("ok",false),"formal player command activates")
	if not result.get("ok",false):print("DIAG ",result," motor ",s.rt.motors[uid].phase);done();return
	check(w.Realtime.TransformSkill.types(w,a)==["GROUND"],"defense uses tera type")
	check(before!=w.Combat.effectiveness(w,b,a,"ELECTRIC") and is_equal_approx(w.Combat.effectiveness(w,b,a,"ELECTRIC"),0.0),"real damage chart electric immunity")
	check(is_equal_approx(w.Realtime.Program.AbilityEffects.stab(w,a,"GROUND"),1.5) and is_equal_approx(w.Realtime.Program.AbilityEffects.stab(w,a,"BUG"),1.5),"native STAB and original STAB")
	check([a.uid,a.species_id,a.personal_id,a.hp,a.moves,a.iv]==identity,"no duplicate or mutation of canonical actor")
	check(not w.Realtime.Command.issue(w,owner,game.cell,uid,"tera").ok,"reject repeated tera")
	check(Trainer.bag(w,owner).quantity("TERAORB")==1,"orb remains reusable")
	check(Special.valid_history(w,w.duels,w.animals,w.events),"active receipt validation")
	game.ecology_view.sync_actors()
	for i in range(3):await process_frame
	var node:Node2D=game.ecology_view.actors.get(uid)
	check(node!=null,"active actor rendered")
	if node!=null:
		var mat:ShaderMaterial=node.get_node("Sprite").material
		check(float(mat.get_shader_parameter("tera_strength"))>0.0,"native actor crystal material")
		check(mat.get_shader_parameter("tera_pattern")!=null,"original texture loaded")
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	check(img!=null and img.save_png("res://qa_reports/special_tera_gpu_dec13.png")==OK,"real GPU frame saved")
	var tera_recipe:Dictionary=w.Realtime.Program.native_recipe(w,"TERABLAST")
	check(not tera_recipe.is_empty() and w.Realtime.Program.damage_mix(w,a,tera_recipe)=={"GROUND":100},"Tera Blast resolves active element")
	var save:Dictionary=w.snapshot()
	var restored=load("res://runtime/ecology/caterpie_world.gd").new()
	restored.configure_kanto_test_profile(true)
	restored.spatial_motion_enabled=true;restored.size_variation_enabled=true
	restored.realtime_combat_enabled=true;restored.continuous_ground_enabled=true;restored.continuous_space_enabled=true
	restored.caves_enabled=true;restored.environment_enabled=true;restored.rodent_family_enabled=true;restored.bird_family_enabled=true
	var ok:bool=restored.restore(save)
	check(ok,"native snapshot restore with active form")
	if ok:check(restored.Realtime.TransformSkill.types(restored,restored.animals[uid])==["GROUND"],"restored effective type")
	w.Combat.finish(w,sid,"interrupted")
	check(w.Realtime.TransformSkill.types(w,a)==original and Special.state(w,a).is_empty(),"battle end restores typing")
	await process_frame
	done()
