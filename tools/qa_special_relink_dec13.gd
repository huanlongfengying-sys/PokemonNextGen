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
	print("SPECIAL_RELINK_QA ",checks-fails,"/",checks)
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

	var c_uid:String=w.spawn("CATERPIE",at+Vector2i.DOWN,"MALE")
	check(c_uid!="","third real actor")
	if c_uid=="":done();return
	var c:Dictionary=w.animals[c_uid]
	c.activity="rest";c.sleep_pressure=0;c.hunger=5;c.thirst=5;c.energy=95;c.stress=0
	var bag=Trainer.bag(w,owner)
	bag.add("TERAORB");bag.add("STELLARTERASHARD",50);w.trainers[owner].bag=bag.snapshot()
	check(Special.change_type(w,owner,uid,"STELLARTERASHARD").ok,"paid stellar type")
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"actual hostile group")
	var sid:String=w.duel_of(uid)
	if sid=="":done();return
	check(w.Realtime.Command.issue(w,owner,game.cell,uid,"tera").ok,"actual hostile activation")
	check(w.Realtime.Group.request_trainer(w,a,c,owner),"new live opponent joins")
	w.Realtime.Group.reconcile(w)
	var next:String=w.duel_of(uid)
	check(next!="" and next!=sid and not w.duels.has(sid) and w.duels[next].ids.size()==3,"real topology handoff")
	if next=="" or next==sid:done();return
	check(Special.state(w,a).get("type")=="STELLAR" and not Special.charged(w,owner),"form and spent orb carried")
	check(w.events.any(func(e):return e.kind=="special_form_relinked" and e.uid==uid and e.data.session==next),"native relink receipt")
	check(not w.Realtime.Command.issue(w,owner,game.cell,uid,"tera").ok,"cannot re-activate after regrouping")
	var save:Dictionary=w.snapshot()
	var restored=load("res://runtime/ecology/caterpie_world.gd").new()
	restored.configure_kanto_test_profile(true)
	restored.spatial_motion_enabled=true;restored.size_variation_enabled=true
	restored.realtime_combat_enabled=true;restored.continuous_ground_enabled=true;restored.continuous_space_enabled=true
	restored.caves_enabled=true;restored.environment_enabled=true;restored.rodent_family_enabled=true;restored.bird_family_enabled=true
	var ok:bool=restored.restore(save)
	check(ok,"native regrouped snapshot")
	if ok:check(Special.state(restored,restored.animals[uid]).get("type")=="STELLAR","restored relinked form")
	done()
