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
	print("TERA_ITEM_QA ",checks-fails,"/",checks)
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
	var player:Dictionary=Special.trainer_body(w,owner)
	check(not player.is_empty() and player.get("player_avatar",false),"canonical trainer body")
	check(bag.add("GROUNDTERASHARD",49) and bag.add("TERAORB"),"controlled real inventory fixture")
	w.trainers[owner].bag=bag.snapshot()
	check(not Special.change_type(w,owner,uid,"GROUNDTERASHARD").ok and Trainer.bag(w,owner).quantity("GROUNDTERASHARD")==49,"insufficient shards preserve inventory")
	bag=Trainer.bag(w,owner)
	check(bag.add("GROUNDTERASHARD"),"fiftieth shard")
	w.trainers[owner].bag=bag.snapshot()
	game.player_bag_toggle()
	await process_frame
	var view=game.player_bag_view
	check(is_instance_valid(view) and view.visible,"actual formal bag")
	if not is_instance_valid(view):done();return
	view.set_pocket(9);view.selected="GROUNDTERASHARD";view.show_detail()
	check(view.action.visible,"shard action visible")
	view.action.pressed.emit()
	var choice:=-1
	for i in range(view.item_targets.item_count):
		var d:Dictionary=view.item_targets.get_item_metadata(i)
		if d.uid==uid and d.mode=="tera_shard":choice=i;break
	check(choice>=0,"real party shard action")
	if choice<0:done();return
	view.item_targets.id_pressed.emit(choice);view.item_targets.hide()
	check(a.get("tera_type")=="GROUND" and Trainer.bag(w,owner).quantity("GROUNDTERASHARD")==0,"50 shards paid through actual bag UI")
	check(not Special.change_type(w,owner,uid,"GROUNDTERASHARD").ok,"no duplicate debit")
	game.player_bag_close()
	check(w.Realtime.Command.start(w,owner,game.cell,uid,foe),"native encounter")
	var sid:String=w.duel_of(uid)
	if sid=="":done();return
	for i in range(12):
		w.Combat.tick(w)
		if w.duels.has(sid) and w.duels[sid].phase=="realtime":break
		w.advance_realtime(0.5)
	if not w.duels.has(sid) or w.duels[sid].phase!="realtime":check(false,"native battle ready");done();return
	check(game.trainer_battle_action("tera","","","always",uid).ok and not Special.charged(w,owner),"activation drains canonical trainer orb")
	check(Trainer.bag(w,owner).quantity("TERAORB")==1,"physical orb not consumed")
	check(not Special.recharge(w,owner).ok,"no remote free refill")
	w.Combat.finish(w,sid,"interrupted")
	check(not Special.charged(w,owner),"charge persists past battle")
	var snapshot:Dictionary=w.snapshot()
	var restored=load("res://runtime/ecology/caterpie_world.gd").new()
	restored.configure_kanto_test_profile(true)
	restored.spatial_motion_enabled=true;restored.size_variation_enabled=true
	restored.realtime_combat_enabled=true;restored.continuous_ground_enabled=true;restored.continuous_space_enabled=true
	restored.caves_enabled=true;restored.environment_enabled=true;restored.rodent_family_enabled=true;restored.bird_family_enabled=true
	var ok:bool=restored.restore(snapshot)
	check(ok,"canonical snapshot restore")
	if ok:
		check(not Special.charged(restored,owner) and restored.animals[uid].get("tera_type")=="GROUND","changed type and spent charge persist")
		check(Trainer.bag(restored,owner).quantity("GROUNDTERASHARD")==0,"debit persists")
	done()
