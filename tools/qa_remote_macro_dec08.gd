extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("REMOTE_CALENDAR ","PASS " if ok else "FAIL ",label)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var movers:Array=[];var origins:Dictionary={};var energies:Dictionary={}
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a) or w.Profiles.air_support(a):continue
		for d in w.DIRS:
			if w.Motor.queue_ground(w,a,w.pos(a.cell)+d,"crawl"):
				movers.append(a.uid);origins[a.uid]=a.cell.duplicate();energies[a.uid]=a.energy;break
		if movers.size()>=8:break
	ck(movers.size()>=4,"several independently admitted native movement jobs")
	w.set_meta("lod_motion_stride",6);w.set_meta("lod_event_queue",true);w.set_meta("remote_cohort_enabled",true)
	ck(movers.size()>0 and w.animals[movers[0]].has("rt_walk"),"ordinary jobs have canonical native motor reservations")
	var goal:=S.clock(w)+240
	for i in range(4):
		if S.advance_remote_toward(w,goal,0,1):break
	ck(S.clock(w)==goal and w.minute==0,"exact requested elapsed clock without skipped biology")
	ck(w.lod_motion_updates>0 or w.cohort_travel_arrivals>0,"production clock actually executes due movement")
	var arrived:=0
	for uid in movers:
		var a:Dictionary=w.snapshot().animals[uid]
		if a.cell!=origins[uid] and a.energy<energies[uid]:arrived+=1
	ck(arrived>=4,"real movement and energy debit")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native snapshot validates after calendar travel")
	var cave_world:=S.model(S.Atlas.ANCHOR);cave_world.setup();cave_world.minute=720
	cave_world.set_meta("lod_motion_stride",6);cave_world.set_meta("lod_event_queue",true)
	var cave_uid:="";var dest:=Vector2i(-1,-1)
	for c in cave_world.caves.values():
		if c.kind!="mountain":continue
		for i in range(c.portals.size()):
			var p:Vector2i=cave_world.Caves.pos(c.portals[i].surface)
			cave_uid=cave_world.spawn("RATTATA",p,"MALE",false,[],true)
			if cave_uid=="":continue
			var a:Dictionary=cave_world.animals[cave_uid]
			if not cave_world.Caves.enter(cave_world,a,c.id,i):cave_uid="";continue
			var here:Vector2i=cave_world.Caves.pos(a.underground.cell)
			for d in cave_world.DIRS:
				var q:Vector2i=here+d
				if not cave_world.Caves.fits(c,q,cave_world.Caves.required_width(a)):continue
				cave_world.Caves.request_move(cave_world,a,q)
				if a.underground.has("motion"):dest=q;break
			if dest.x>=0:break
			cave_uid=""
		if cave_uid!="":break
	ck(cave_uid!="" and dest.x>=0,"real cave entrance and adjacent reserved passage")
	if cave_uid!="":
		var a:Dictionary=cave_world.animals[cave_uid];var energy:float=a.energy
		var cave_goal:=S.clock(cave_world)+240
		while not S.advance_native_toward(cave_world,cave_goal,0):pass
		ck(cave_world.Caves.pos(a.underground.cell)==dest and a.energy<energy,"cave interval settles reserved edge and actual cost")
	var flyer:="";var landing:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="flower":continue
		var p:Vector2i=w.pos(r.cell)
		if not w.walkable(p) or w.ground_blockers("").has(w.key(p)):continue
		flyer=w.spawn("BUTTERFREE",p,"MALE",false,[],true)
		if flyer=="":continue
		var a:Dictionary=w.animals[flyer]
		for d in w.DIRS:
			if w.SpatialMotion.landing_clear(w,a,p+d):landing=p+d;break
		if landing.x>=0:break
		flyer=""
	ck(flyer!="" and landing.x>=0,"native free flying cohort resident")
	if flyer!="":
		var a:Dictionary=w.animals[flyer];a.energy=95.0;a.hunger=55.0
		w.remote_cohort_state=C.prepare(w)
		ck(C.eligible(w,a) and w.remote_cohort_state.members.has(flyer),"flight species enters habitat cohort")
		ck(C.travel(w,a,landing) and (a.has("rt_space") or a.has("rt_walk")),"cohort selects native flight job rather than teleporting")
		ck(not C.eligible(w,a),"in-flight transaction returns to exact job owner")
		var next:=S.clock(w)+240
		for i in range(4):
			if S.advance_remote_toward(w,next,0,1):break
		ck(S.clock(w)==next,"flight interval and biology clock continue")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"flight and ground state reloads")
	print("REMOTE_CALENDAR_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"deadline_ticks":w.lod_event_ticks,"motion_updates":w.lod_motion_updates,"travel_arrivals":w.cohort_travel_arrivals,"arrived":arrived}))
	quit(0 if failures.is_empty() else 1)
