extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Tribes=preload("res://runtime/ecology/ecology_tribes.gd")
var failed:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failed.append(label)
	print("PASS " if ok else "FAIL ",label)
func bond(a:Dictionary,b:Dictionary,w,trust:int=80)->void:
	a.relationships[b.uid]={"affinity":80,"trust":trust,"contact_minutes":180,"last_contact":w.minute}
func pair(a:Dictionary,b:Dictionary,w)->void:
	bond(a,b,w); bond(b,a,w)
func adult(w,p:Vector2i)->Dictionary:
	var uid:String=w.spawn("BUTTERFREE",p,"FEMALE")
	var a:Dictionary=w.animals[uid]; a.stage_age=1440; a.age=1440; a.activity="rest"; a.hunger=5.0; a.thirst=5.0; a.energy=95.0; a.social=85.0; a.entertainment=90.0; a.stress=0.0
	return a
func fixture()->Model:
	var w:=Model.new(); w.setup(); w.minute=1800
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.tribes.clear()
	return w
func positions(w,n:int)->Array:
	var out:Array=[]
	for y in range(5,42,3):
		for x in range(5,58,3):
			var p:=Vector2i(x,y)
			if w.walkable(p) and out.size()<n: out.append(p)
	return out
func run()->void:
	var w:=fixture(); var p:=positions(w,22); var members:Array=[]
	for at in p: members.append(adult(w,at))
	check(Tribes.create(w,members[0],members[1])=="","strangers cannot form a tribe")
	# Controlled social-history fixture; natural simulation is separate.
	var a:Dictionary=members[0]; var b:Dictionary=members[1]
	b.cell=w.xy(w.pos(a.cell)+Vector2i(3,0)); pair(a,b,w)
	var id:=Tribes.create(w,a,b)
	check(id!="" and w.tribes[id].members.size()==2 and w.tribes[id].leader=="","mutual real-history qualification creates leaderless tribe")
	if id=="": quit(1); return
	check(Tribes.create(w,a,b)=="","one tribe per UID")
	var g:Dictionary=w.tribes[id]
	var c:Dictionary=members[2]; c.cell=w.xy(w.pos(a.cell)+Vector2i(0,3)); pair(a,c,w); pair(b,c,w)
	check(Tribes.admit(w,id,c),"third consenting adult joins")
	# All three adults select a through stronger incoming trust. Two
	# consecutive hours of supported candidacy, not a random alpha spawn.
	bond(b,a,w,100); bond(c,a,w,100); bond(b,c,w,4); bond(c,b,w,4)
	var before:Dictionary=w.individual.stats(a).duplicate(true)
	Tribes.elect(w,g)
	check(g.nominee==a.uid and g.leader=="","supported nomination is not instant leadership")
	w.minute+=60; Tribes.elect(w,g)
	check(g.leader=="","confirmation interval enforced")
	w.minute+=60; Tribes.elect(w,g)
	check(g.leader==a.uid and w.individual.stats(a)==before,"elected leader preserves actual stats")
	# Actual shared activity owner, including walking to the venue and
	# legitimate interruption/needs, not an invented follower reward.
	a.social=20.0; b.social=20.0; c.social=20.0
	Tribes.organize(w,g)
	var sid:String=a.leisure_id
	check(sid!="" and w.activities.has(sid) and w.activities[sid].members.size()==2,"leader organizes a mutually accepted actual activity")
	if sid!="":
		var progress:=false
		for t in range(12):
			w.tick()
			for e in w.events:
				if e.kind=="social_contact_started" and e.data.session==sid: progress=true
		check(progress,"group meeting reaches real social contact")
	for uid in g.members.keys(): w.Leisure.remove(w,w.animals[uid])
	# Fill using genuine admission checks. The test relocates only isolated
	# fixture participants before admission; production never does so.
	for i in range(3,20):
		var m:Dictionary=members[i]; m.cell=w.xy(w.pos(a.cell)+Vector2i(0,3)); pair(a,m,w)
		if not Tribes.admit(w,id,m): break
	check(g.members.size()==20,"exactly twenty living members admitted")
	var extra:Dictionary=members[20]; extra.cell=w.xy(w.pos(a.cell)+Vector2i(3,0)); pair(a,extra,w)
	check(not Tribes.admit(w,id,extra) and Tribes.group_of(w,extra.uid)=="","21st consenting adult rejected without deleting it")
	var egg_uid:=w.spawn("CATERPIE",w.pos(a.cell),"FEMALE",true,[a.uid,b.uid]); var egg:Dictionary=w.animals[egg_uid]
	Tribes.inherit(w,egg)
	check(egg.alive and Tribes.group_of(w,egg_uid)=="","full tribe does not erase or forcibly admit newborn")
	Tribes.leave(w,members[19].uid,"test_departure"); Tribes.inherit(w,egg)
	check(g.members.size()==20 and Tribes.group_of(w,egg_uid)==id,"egg counts toward twenty once a seat is available")
	check(not Tribes.candidate(egg),"egg cannot become leader")
	var state:=w.snapshot(); var restored:=Model.new()
	var opened:=restored.restore(JSON.parse_string(JSON.stringify(state)))
	var expected:=JSON.stringify(w.tribes,"",true)
	print("TRIBE_RESTORE opened=",opened," actual=",JSON.stringify(restored.tribes,"",true)," expected=",expected)
	check(opened and JSON.stringify(restored.tribes,"",true)==expected,"single snapshot preserves tribe and election")
	var bad:Dictionary=state.duplicate(true); bad.tribes[id].members[extra.uid]=w.minute
	check(not restored.restore(bad) and JSON.stringify(restored.tribes,"",true)==expected,"over-capacity corrupted save rejected transactionally")
	bad=state.duplicate(true); bad.tribes[id].leader=extra.uid
	check(not restored.restore(bad),"non-member leader rejected")
	bad=state.duplicate(true); var duplicate:Dictionary=g.duplicate(true); duplicate.id="tribe:000002"; bad.next_tribe=3; bad.tribes[duplicate.id]=duplicate
	check(not restored.restore(bad),"duplicate UID membership rejected")
	var old:Dictionary=state.duplicate(true); old.erase("tribes"); old.erase("next_tribe")
	check(Model.new().restore(old),"pre-tribe snapshots migrate without reseeding")
	w.die(a)
	check(g.leader=="" and not g.members.has(a.uid) and Tribes.group_of(w,a.uid)=="","death immediately vacates leadership and membership")
	# Separate three-adult succession fixture with unanimous trust for b.
	var v:=fixture(); var pp:=positions(v,3); var x:=adult(v,pp[0]); var y:=adult(v,pp[1]); var z:=adult(v,pp[2]); z.cell=v.xy(v.pos(x.cell)+Vector2i(0,3)); pair(x,y,v); pair(x,z,v); pair(y,z,v)
	var gid:=Tribes.create(v,x,y)
	if gid!="":
		Tribes.admit(v,gid,z); var gg:Dictionary=v.tribes[gid]; bond(y,x,v,100); bond(z,x,v,100); bond(y,z,v,4); bond(z,y,v,4)
		Tribes.elect(v,gg); v.minute+=120; Tribes.elect(v,gg); v.die(x)
		bond(z,y,v,100); bond(y,z,v,4); Tribes.elect(v,gg); v.minute+=120; Tribes.elect(v,gg)
		check(gg.leader==y.uid or gg.leader==z.uid,"survivors elect a new leader after vacancy")
	else: check(false,"succession fixture")
	print("TRIBE_QA ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
