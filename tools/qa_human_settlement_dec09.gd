extends SceneTree
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const T=preload("res://runtime/ecology/ecology_tribes.gd")
const NPC=preload("res://runtime/ecology/ecology_human_npc.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const C=preload("res://runtime/ecology/ecology_human_settlement.gd")
const E=NPC.E
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("SETTLEMENT ","PASS " if ok else "FAIL ",label)
func result()->void:
	print("SETTLEMENT_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
func supplies(w,a:Dictionary,items:Dictionary)->void:
	var owner:=NPC.owner(a);var bag=w.Trainer.bag(w,owner)
	for id in items:bag.add(id,items[id])
	w.trainers[owner].bag=bag.snapshot()
func resident(w,uid:String)->Dictionary:return w.habitat_records.get(uid,w.animals.get(uid,{}))
func run()->void:
	var region:="7,5";var w:=Session.create_at_epoch(region,0)
	if w==null:quit(2);return
	var ids:Array=[]
	for y in range(48,mini(100,w.map_height-5)):
		if ids.size()==2:break
		for x in range(48,mini(100,w.map_width-5)):
			if x%24>16 or y%24>16:continue
			var p:=Vector2i(x,y)
			if not w.walkable(p) or not w.walkable(p+Vector2i.RIGHT) or not w.walkable(p+Vector2i.UP):continue
			for q in [p,p+Vector2i.RIGHT]:
				var uid:=w.spawn("HUMAN",q,"MALE" if ids.is_empty() else "FEMALE",false,[],true)
				if uid!="":ids.append(uid)
			if ids.size()==2:break
			if not ids.is_empty():quit(2);return
	ck(ids.size()==2,"two native human adults at real adjacent sites")
	if ids.size()!=2:result();return
	w.minute=600
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		a.age=2880;a.stage_age=2880;a.hunger=0.0;a.thirst=0.0;a.energy=98.0;a.social=10.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest"
		a.human_mind.traits.curiosity=0.3;a.human_mind.traits.sociability=0.3
	var a:Dictionary=w.animals[ids[0]];var b:Dictionary=w.animals[ids[1]]
	ck(T.create(w,a,b)=="","strangers cannot instantly form a settlement")
	# Real cohort contacts must earn the bond; initial trust is not injected.
	supplies(w,a,{"ECO_PLANK":5})
	supplies(w,b,{"ECO_STONE":4})
	var initial:Dictionary=w.snapshot()
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	O.admit(w)
	ck(ids.all(func(uid):return w.habitat_records.has(uid) and not w.animals.has(uid)),"human bodies enter ordinary habitat owner")
	var group:=""
	for i in range(36):
		w.tick()
		group=T.group_of(w,ids[0])
		if group!="":break
	ck(group!="" and T.group_of(w,ids[1])==group and T.bond(resident(w,ids[0]),resident(w,ids[1]),w.minute),"paid contacts build mutual trust and naturally form settlement")
	if group=="":
		print("DIAG ",w.minute," ",resident(w,ids[0]).relationships," ",resident(w,ids[1]).relationships," ",w.events.slice(-10))
		result();return
	var g:Dictionary=w.tribes[group]
	ck(g.family=="human" and g.members.size()==2,"canonical group identity and members")
	var prior_player:Dictionary=E.counts(w).duplicate()
	var bench:Dictionary={}
	var labor:int=0
	var transferred:=false
	var paid_receipts:=0
	var mid:Dictionary={}
	for i in range(48):
		w.tick()
		if mid.is_empty() and g.get("human_work",{}).has("progress"):mid=w.snapshot()
		for e in w.events:
			if e.kind=="human_settlement_supply" and e.data.tribe==group:transferred=true
			if e.kind=="remote_human_labor" and e.data.tribe==group and e.data.recipe=="build_bench":
				# Do not count the same receipt multiple times.
				if int(e.minute)>paid_receipts:labor+=int(e.data.minutes);paid_receipts=int(e.minute)
		for r in w.resources.values():
			if w.Entities.Buildings.type_of(r)=="ECO_BUILD_BENCH":bench=r;break
		if not bench.is_empty():break
	ck(transferred,"settlement transfers finite material between consenting members")
	ck(labor>=25,"remote group paid full bench recipe duration")
	ck(not bench.is_empty(),"remote settlement produces and places actual bench")
	ck(E.counts(w,NPC.owner(a)).get("ECO_PLANK",0)+E.counts(w,NPC.owner(b)).get("ECO_PLANK",0)==0 and E.counts(w,NPC.owner(a)).get("ECO_STONE",0)+E.counts(w,NPC.owner(b)).get("ECO_STONE",0)==2,"bench consumes actual collective material with reserve preserved")
	ck(E.counts(w)==prior_player,"settlement cannot touch player inventory")
	ck(ids.all(func(uid):return w.habitat_records.has(uid)),"remote production did not materialize every worker")
	ck(not mid.is_empty(),"incomplete paid work remains a persistent partial project")
	if not mid.is_empty():
		var partial:Dictionary=mid.tribes[group].human_work
		ck(partial.progress<partial.duration and mid.trainers[NPC.owner(a)].bag.get("ECO_PLANK",0)==5,"unfinished work has no output and retains inputs")
		var wrong:Dictionary=mid.tribes.duplicate(true);wrong[group].human_work.progress=partial.duration
		ck(not T.valid(wrong,mid.animals,int(mid.minute),int(mid.next_tribe),Vector2i(w.map_width,w.map_height)),"forged completed labor is rejected")
		var copy:Dictionary=mid.duplicate(true);var ledger:=Macro.Ledger.new(copy,region)
		var before:=JSON.stringify(copy.trainers);var prior_work:=JSON.stringify(copy.tribes[group].human_work)
		Macro.human_settlement_work(copy,ledger,{ids[0]:0,ids[1]:0})
		ck(JSON.stringify(copy.trainers)==before and JSON.stringify(copy.tribes[group].human_work)==prior_work,"zero free labor cannot create an item")
		Macro.human_settlement_work(copy,ledger,{ids[0]:20,ids[1]:20})
		ck(JSON.stringify(copy.trainers)==before and JSON.stringify(copy.tribes[group].human_work)==prior_work,"same deadline cannot be credited twice")
		ledger.minute=1440;copy.minute=1440
		Macro.human_settlement_work(copy,ledger,{ids[0]:20,ids[1]:20})
		ck(JSON.stringify(copy.trainers)==before and JSON.stringify(copy.tribes[group].human_work)==prior_work,"night rest does not advance elective production")
		var near=Session.restore_native(region,JSON.parse_string(JSON.stringify(mid)))
		ck(near!=null,"actual partial labor survives native save restore")
		if near!=null:
			var worker:Dictionary=near.animals[partial.worker]
			var at:Vector2i=near.pos(worker.cell)
			for d in near.DIRS:
				var view:Vector2i=at+d*2
				if near.walkable(view) and near.SpatialMotion.player_clear(near,view,view):
					near.player_obstacle=view;break
			near.set_meta("lod_motion_focus",at)
			near.set_meta("habitat_owner_enabled",false)
			for i in range(5):
				near.tick()
				if near.events.any(func(e):return e.kind=="human_settlement_resume" and e.uid==partial.worker):break
			ck(near.events.any(func(e):return e.kind=="human_settlement_resume" and e.uid==partial.worker and int(e.data.prior_minutes)==int(partial.progress) and int(e.data.remaining)==int(partial.duration)-int(partial.progress)),"near owner resumes only the unpaid recipe time")
			var result_count:int=E.counts(near,NPC.owner(worker)).get("ECO_BUILD_BENCH",0)
			for i in range(8):
				near.tick()
				if E.counts(near,NPC.owner(worker)).get("ECO_BUILD_BENCH",0)>0 or near.Entities.Buildings.type_of(near.resources.get(near.resource_at(at+Vector2i.UP),{}))=="ECO_BUILD_BENCH":break
			ck(E.counts(near,NPC.owner(worker)).get("ECO_BUILD_BENCH",0)==1 or near.resources.values().any(func(r):return near.Entities.Buildings.type_of(r)=="ECO_BUILD_BENCH"),"near owner actually completes inherited work")
	# A separate copy of the initial real regional snapshot tests the fully
	# dormant backend, never just the live archive facade.
	var state:Dictionary=initial;var direct_ok:=true
	var built:=false
	for i in range(24):
		var out:=Macro.advance(state,Macro.clock(state)+1920,region)
		if not out.get("ok",false):
			print("DORMANT_BOUNDARY ",state.minute," ",out.reason);direct_ok=false;break
		state=out.snapshot
		if state.resources.values().any(func(r):return r.get("building",{}).get("type","")=="ECO_BUILD_BENCH"):built=true;break
	ck(direct_ok and built,"fully dormant snapshot creates settlement and native bench without materializing a world")
	if built:ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"fully dormant construction restores as original native world")
	if bench.is_empty():print("DIAG ",w.minute," ",g," ",E.counts(w,NPC.owner(a))," ",E.counts(w,NPC.owner(b))," ",w.events.filter(func(e):return e.kind.begins_with("remote_human") or e.kind.begins_with("human_settlement")).slice(-15))
	var thirsty:Dictionary=resident(w,ids[0])
	supplies(w,thirsty,{"ECO_CANTEEN_FULL":1})
	thirsty.thirst=65.0
	for i in range(8):
		w.tick()
		if E.counts(w,NPC.owner(thirsty)).get("ECO_CANTEEN",0)==1:break
	ck(E.counts(w,NPC.owner(thirsty)).get("ECO_CANTEEN_FULL",0)==0 and E.counts(w,NPC.owner(thirsty)).get("ECO_CANTEEN",0)==1 and thirsty.thirst<40 and w.events.any(func(e):return e.kind=="remote_human_reserve" and e.uid==ids[0]),"actual remote deadline consumes carried water rather than ignoring personal reserves")
	var snap:Dictionary=w.snapshot()
	var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(snap)))
	ck(restored!=null,"settlement work, resources and personal bags pass native save restore")
	if restored!=null:
		ck(restored.tribes.has(group) and E.counts(restored,NPC.owner(a))==E.counts(w,NPC.owner(a)),"same settlement and individual property survive reload")
	var center:Vector2i=w.pos(resident(w,ids[0]).cell)
	w.set_meta("lod_motion_focus",center);w.cohort_focus_changed()
	ck(ids.all(func(uid):return w.animals.has(uid) and not w.habitat_records.has(uid)) and w.tribes.has(group),"approach materializes original members as whole group")
	if not bench.is_empty():ck(w.resources.has(bench.id) and w.Entities.Buildings.valid(w,w.resources[bench.id],w.minute),"built structure remains native and valid on wake")
	result()
