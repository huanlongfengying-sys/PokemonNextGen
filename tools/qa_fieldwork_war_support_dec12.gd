extends "res://tools/qa_formal_wild_end.gd"
const Field=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
const C=preload("res://runtime/ecology/ecology_competition.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
func make(w,species:String,p:Vector2i)->Dictionary:
	var uid:String=w.spawn(species,p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	w.individual.update_level(a,20)
	var u=w.individual.unit(a);u.learn_move("TACKLE",0)
	a.moves=a.moves.filter(func(x):return x.id=="TACKLE")
	a.size_value=0.0;a.nature="BRAVE";a.age=4320;a.stage_age=4320;a.activity="rest";a.hunger=30.0;a.thirst=5.0;a.energy=98.0;a.entertainment=90.0;a.social=90.0;a.stress=0.0;a.sleep_pressure=0.0
	return a
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var at:=Vector2i(-1,-1);var resource:Dictionary={}
	for r in w.resources.values():
		if r.kind!="seed":continue
		var q:Vector2i=w.pos(r.cell)
		if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>25:continue
		if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.ONE].all(func(t):return w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(q)):
			at=q;resource=r;break
	check(at.x>=0,"actual finite seed venue")
	if at.x<0:result();return
	var aa:=make(w,"PIKACHU",at);var ab:=make(w,"PIKACHU",at+Vector2i.DOWN)
	var ba:=make(w,"RATTATA",at+Vector2i.RIGHT);var bb:=make(w,"RATTATA",at+Vector2i.ONE)
	check(not aa.is_empty() and not ab.is_empty() and not ba.is_empty() and not bb.is_empty(),"four actual bodies")
	if aa.is_empty() or ab.is_empty() or ba.is_empty() or bb.is_empty():result();return
	for pair in [[aa,ab],[ba,bb]]:
		pair[0].relationships[pair[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		pair[1].relationships[pair[0].uid]=pair[0].relationships[pair[1].uid].duplicate(true)
		check(w.Tribes.create(w,pair[0],pair[1])!="","real tribe forms")
	var territorial:bool="territory" in OS.get_cmdline_user_args()
	if territorial:
		for pair in [[aa,ab],[ba,bb]]:
			var group:Dictionary=w.tribes[w.Tribes.group_of(w,pair[0].uid)]
			w.Tribes.elect(w,group)
		w.minute+=120
		for pair in [[aa,ab],[ba,bb]]:
			var group:Dictionary=w.tribes[w.Tribes.group_of(w,pair[0].uid)]
			w.Tribes.elect(w,group)
			check(group.leader!="","actual elected tribe leader")
			if group.leader=="":result();return
			group.territory=w.xy(w.Tribes.territory(w,group))
	else:
		resource.stock=1
		for a in [aa,ab,ba,bb]:
			a.target=resource.id;a.activity="crawl"
	var initial:int=int(resource.stock)
	var claim:=C.contested(w,aa,ba)
	check(claim.get("kind","")==("territory" if territorial else "resource"),"specific real claim type")
	check(not claim.is_empty() and not C.start_group_contest(w,aa,ba,claim,{}),"no warning no group admission")
	var hits_before:int=int(w.totals.get("hit_serial",0))
	C.tick(w)
	var warnings:Array=w.recent_events("competition_warning")
	check(warnings.any(func(e):return e.uid in [aa.uid,ab.uid,ba.uid,bb.uid]) and w.duels.is_empty() and int(w.totals.get("hit_serial",0))==hits_before,"real warnings without fake damage")
	w.minute+=5
	C.tick(w)
	var sid:String=w.duel_of(aa.uid)
	print("TRIBE_TRACE ",warnings," DUELS ",w.duels.keys()," power=",C.power(w,aa,ba)/C.power(w,ba,aa))
	check(sid!="" and w.Realtime.Group.ecological_contest(w.duels[sid]),"ordinary competition scheduler escalates to true group combat")
	if sid=="" or not w.Realtime.Group.ecological_contest(w.duels[sid]):result();return
	var s:Dictionary=w.duels[sid];var declared:=C.group_claim(w,s)
	var f=Field.new()
	var e:Dictionary=w.recent_events("tribe_conflict_intent").back()
	var war:Dictionary={}
	var observer:=Vector2i(-1,-1)
	var ep:Vector2i=w.pos(w.animals[e.uid].cell)
	for y in range(-8,9):
		for x in range(-8,9):
			var q:=ep+Vector2i(x,y)
			if not w.inside(q) or not w.walkable(q) or w.distance(q,ep)<7 or w.distance(q,ep)>10:continue
			if not w.Trainer.physical_contact(w,q,w.animals[e.uid],10):continue
			for row in f.scan(w,q):
				if row.kind=="war" and row.id==e.uid:war=row;observer=q;break
			if not war.is_empty():break
		if not war.is_empty():break
	check(not war.is_empty(),"actual tribe conflict discovered from local observation")
	check(not war.is_empty() and f.event_live(w,"war",w.animals[e.uid],e,observer),"active native war proof")

	check(s.ids.size()==4 and s.conflict_edges.size()>=3 and declared.sides.size()==2,"two actual competing sides")
	check(resource.stock==initial and int(w.totals.get("hit_serial",0))==hits_before,"admission creates neither stock nor hit")
	var stand:=Vector2i(-1,-1)
	var candidates:Array=[]
	for y in range(-4,5):
		for x in range(-4,5):candidates.append(ep+Vector2i(x,y))
	candidates.sort_custom(func(x,y):return w.distance(x,w.pos(ba.cell))<w.distance(y,w.pos(ba.cell)))
	for q in candidates:
		if not w.inside(q) or not w.walkable(q) or w.resource_at(q)!="" or not w.SpatialMotion.player_clear(w,q,q):continue
		if s.ids.any(func(uid):return w.pos(w.animals[uid].cell)==q):continue
		if not s.ids.all(func(uid):return w.Trainer.physical_contact(w,q,w.animals[uid],5)):continue
		stand=q;break
	check(stand.x>=0,"actual physical support stance")
	if stand.x<0:result();return
	var hero:Dictionary=game.native_avatar.body(game)
	hero.cell=w.xy(stand);hero.erase("rt_position");hero.energy=100.0
	game.cell=stand;w.motion_grid.clear();w.motion_index_cache={}
	w.individual.update_level(hero,30);hero.hp=w.Vitals.maximum(hero)
	var field=game.fieldwork
	var support:Dictionary={"kind":"support","id":e.uid,"token":f.event_token(e),"p":ep}
	var weak:Dictionary=field.perform(w,hero,support,{"side":0})
	check(not weak.ok and w.field_requests.is_empty(),"unknown human cannot enter trusted side")
	for uid in declared.sides[0]:w.Relations.interaction(w.animals[uid],w.Trainer.PLAYER,"aid",6,w.minute)
	check(not w.Competition.support_edges(w,s,hero,0).is_empty() and w.Competition.support_edges(w,s,hero,1).is_empty(),"actual individual relations decide accepted side")
	var prior_clock:int=s.rt.ticks;var prior_roster:Array=s.ids.duplicate()
	var prior_motors:Dictionary=s.rt.motors.duplicate(true)
	var prior_hp:Array=prior_roster.map(func(uid):return w.animals[uid].hp)
	var prior_energy:Array=prior_roster.map(func(uid):return w.animals[uid].energy)
	var input:=InputEventKey.new();input.pressed=true;input.keycode=KEY_F
	game.get_viewport().push_input(input,true);await process_frame
	check(is_instance_valid(game.trainer_menu) and game.trainer_menu.visible,"real F menu")
	var selected:=-1
	for i in range(game.trainer_menu_rows.size()):
		var item:Dictionary=game.trainer_menu_rows[i]
		if item.get("kind")=="field_support_0":selected=i;break
	print("SUPPORT_MENU ",game.trainer_menu_rows)
	check(selected>=0,"trusted faction action visible")
	if selected<0:root.remove_child(game);game.free();result();return
	game.trainer_menu.hide()
	game.trainer_context_selected(selected)
	check(w.field_requests.size()==1 and w.duel_of(hero.uid)=="","real menu queues support without instant membership")
	if w.field_requests.is_empty():root.remove_child(game);game.free();result();return
	w.Realtime.Group.reconcile(w)
	check(w.duel_of(hero.uid)==sid and s.ids.size()==5 and s.rt.ticks==prior_clock,"one existing battle, real fifth body, unchanged clock")
	if w.duel_of(hero.uid)!=sid:root.remove_child(game);game.free();result();return
	check(prior_roster.all(func(uid):return s.rt.motors[uid]==prior_motors[uid]) and prior_roster.map(func(uid):return w.animals[uid].hp)==prior_hp and prior_roster.map(func(uid):return w.animals[uid].energy)==prior_energy,"existing paid motor and biological state preserved")
	check(declared.sides[0].size()==2 and w.Tribes.group_of(w,hero.uid)=="" and w.Competition.contest_sides(w,s)[0].has(hero.uid),"original tribe declaration unchanged, outsider not member")
	check(declared.sides[0].all(func(uid):return not w.Realtime.Group.opposing(s,hero.uid,uid)) and declared.sides[1].any(func(uid):return w.Realtime.Group.opposing(s,hero.uid,uid)),"real faction opposition")
	var copy=clone(w)
	check(copy!=null,"expanded war save restore")
	var bad:Dictionary=w.snapshot()
	for row in bad.events:
		if row.kind=="group_member_joined":row.data.side=1
	var reject=clone(w)
	check(reject!=null and not reject.restore(bad),"forged faction rejected")
	var rival:String=s.rt.motors[hero.uid].opponent
	print("SUPPORT_STANCE ",stand," rival ",w.animals[rival].cell," distance ",w.Motor.point(hero).distance_to(w.Motor.point(w.animals[rival])))
	check(game.native_avatar.attack(game,rival,"punch"),"real player attack command in original war")
	for i in range(1800):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
	print("HERO_ORDER_TRACE ",w.events.filter(func(row):return row.uid==hero.uid and row.kind in ["actor_order","trainer_order_executed","trainer_order_expired","trainer_order_cancelled","battle_action","rt_move_released"]))
	check(w.recent_events("rt_move_released").any(func(row):return row.uid==hero.uid and row.data.session==sid),"supporter releases paid native move")
	var end:Array=w.recent_events("tribe_conflict_ended").filter(func(row):return row.data.session==sid)
	var hits:Array=w.recent_events("hit").filter(func(row):return row.data.get("session")==sid)
	print("SUPPORT_FINISH ",end," hits=",hits.size()," hero releases ",w.recent_events("rt_move_released").filter(func(row):return row.uid==hero.uid))
	check(not w.duels.has(sid) and end.size()==1 and end[0].data.get("participants",[]).size()==2,"actual battle settled with supporters")
	check(end.size()==1 and end[0].data.sides==declared.sides and resource.stock==initial,"original resource rights and stock preserved")
	check(clone(w)!=null,"final supported conflict saves")
	root.remove_child(game);game.free();result()
