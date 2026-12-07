extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Courtship=preload("res://runtime/ecology/ecology_courtship.gd")
var fails:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: fails.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var w:=Model.new(); w.setup()
	var uid:="wild:caterpie:000001"; var a:Dictionary=w.animals[uid]
	# Isolated individual fixture: no other actor or social history exists.
	for id in w.animals.keys():
		if id==uid: continue
		w.detach(w.animals[id]); w.animals.erase(id)
	a.entertainment=20; a.social=20
	for i in range(288): w.tick()
	check(w.totals.solo_minutes>0 and w.totals.play_sessions==0 and a.relationships.is_empty(),"isolated larva entertains itself without phantom peer")
	check(w.totals.births==0 and w.animals.size()==1,"no automatic population replacement")
	# Environmental loss fixture: the water body and food-producing capacity
	# are exhausted. No actor values are changed to force a successful test.
	w=Model.new(); w.setup()
	for r in w.resources.values():
		if r.kind in ["tree","flower","water"]: r.stock=0; r.capacity=0
	for i in range(5*288): w.tick()
	var live:=0
	for p in w.animals.values():
		if p.alive: live+=1
	check(w.totals.leaf_eaten==0 and w.totals.nectar_eaten==0 and w.totals.water_drunk==0,"depleted food and water cannot be consumed")
	check(w.totals.deaths>0 and live<8,"unmet needs cause natural health loss and mortality")
	check(w.totals.births==0,"resource pressure does not fabricate eggs")
	# Filled venue: occupy every tree with genuine attached fixture animals.
	w=Model.new(); w.setup()
	var f:Dictionary=w.animals["wild:caterpie:000007"]; var m:Dictionary=w.animals["wild:caterpie:000008"]
	for r in w.resources.values():
		if r.kind!="tree": continue
		var p:Vector2i=w.available_cells(r,false)[0]
		for i in range(3):
			var id:String=w.spawn("METAPOD",p,"FEMALE")
			w.attach(w.animals[id],r.id)
	check(not Courtship.plan(w,f,m),"full tree venues cannot be reserved for courtship")
	# A participant's urgent needs interrupt a real round without awarding a win.
	w=Model.new(); w.setup(); w.minute=420
	a=w.animals[uid]; var b:Dictionary=w.animals["wild:caterpie:000002"]
	for p in [a,b]: p.activity="rest"; p.cell=[16,16]; p.hunger=0; p.thirst=0; p.energy=95; p.entertainment=20; p.social=20
	var started:=Leisure.start(w,a,"race")
	if not started: check(false,"interrupt fixture start"); quit(1); return
	var session:String=a.leisure_id; var s:Dictionary=w.activities[session]
	if not Leisure.join(w,s,b,"performer",Leisure.slot_for(w,s,b)): check(false,"interrupt fixture peer"); quit(1); return
	Leisure.tick(w); b.hunger=100; b.activity="eat_leaf"; a.activity="rest"
	Leisure.tick(w)
	check(not w.activities.has(session) and int(w.totals.get("games_completed",{}).get("race",0))==0,"urgent hunger cancels game, no false finish")
	print("PRESSURE_QA ",checks," failed=",fails)
	quit(0 if fails.is_empty() else 1)
