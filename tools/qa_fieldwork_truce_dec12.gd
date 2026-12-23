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
	var copy=clone(w)
	check(copy!=null,"active tribe battle snapshot restores")
	var mediation=clone(w)
	if mediation!=null:
		var stand:=Vector2i(-1,-1)
		for y in range(-4,5):
			for x in range(-4,5):
				var q:=ep+Vector2i(x,y)
				if not mediation.inside(q) or not mediation.walkable(q) or mediation.resource_at(q)!="" or not mediation.SpatialMotion.player_clear(mediation,q,q):continue
				if not s.ids.all(func(uid):return mediation.Trainer.physical_contact(mediation,q,mediation.animals[uid],5)):continue
				stand=q;break
			if stand.x>=0:break
		check(stand.x>=0,"physical mediation stance")
		if stand.x>=0:
			var hid:String=mediation.spawn("HUMAN",stand,"MALE",false,[],true)
			check(hid!="","native human mediator")
			if hid!="":
				var h:Dictionary=mediation.animals[hid];h.energy=100.0
				var mediator=Field.new()
				var lead:Dictionary={"kind":"truce","id":e.uid,"token":f.event_token(e),"p":ep}
				var weak:Dictionary=mediator.perform(mediation,h,lead)
				check(not weak.ok and mediation.duels.has(sid) and mediator.state.repute==0,"unfamiliar weak mediator cannot stop conflict")
				for uid in s.ids:
					mediation.Relations.interaction(mediation.animals[uid],mediation.HumanNPC.owner(h),"aid",6,mediation.minute)
				var resolution:Dictionary=mediator.perform(mediation,h,lead)
				print("TRUCE ",resolution)
				check(resolution.ok and not mediation.duels.has(sid) and mediator.state.repute==1,"trusted mediator stops actual conflict")
				var ended:Array=mediation.recent_events("tribe_conflict_ended")
				check(not ended.is_empty() and ended.back().data.winner==-1 and mediation.resources[resource.id].stock==initial,"no invented winner or resource transfer")
				check(not mediator.perform(mediation,h,lead).ok,"ended conflict cannot be farmed")

	var bad:Dictionary=w.snapshot()
	for forged_event in bad.events:
		if forged_event.kind=="tribe_conflict_intent" and forged_event.data.session==sid:forged_event.data.warning_minute=forged_event.minute
	var rejected=clone(w)
	check(rejected!=null and not rejected.restore(bad),"forged warning chronology rejected")
	var releases:Array=[];var hits:Array=[]
	for i in range(1800):
		w.advance_realtime(w.Motor.DT)
		if copy!=null:copy.advance_realtime(w.Motor.DT)
		if not w.duels.has(sid):break
	releases=w.recent_events("rt_move_released").filter(func(e):return e.data.session==sid)
	hits=w.recent_events("hit").filter(func(e):return e.data.get("session")==sid)
	check(not w.duels.has(sid) and not releases.is_empty() and not hits.is_empty(),"real paid combat ends")
	check(hits.all(func(e):return (e.uid in declared.sides[0] and e.data.attacker in declared.sides[1]) or (e.uid in declared.sides[1] and e.data.attacker in declared.sides[0])),"no friendly fire")
	var end:Array=w.recent_events("tribe_conflict_ended").filter(func(e):return e.data.session==sid)
	if false:
		game.ecology_view.sync_actors(false);await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.motion-unification/tribe-culture-dec07/"+("territory" if territorial else "resource")+"-final.png")
	print("TRIBE_RESULT ",end," paid=",releases.size()," hits=",hits.size())
	check(end.size()==1 and end[0].data.damage[0]+end[0].data.damage[1]>0,"real side damage determines result")
	check(not w.duels.has(sid) and f.event_live(w,"war",w.animals[e.uid],e,observer),"settled conflict becomes actual aftermath")
	check(resource.stock==initial,"battle cannot create or grant resource")
	check(copy!=null and copy.snapshot()==w.snapshot() and clone(w)!=null,"deterministic group combat replay and final save")
	root.remove_child(game);game.free();result()
