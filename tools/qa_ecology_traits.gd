extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Courtship=preload("res://runtime/ecology/ecology_courtship.gd")
const Habitat=preload("res://runtime/ecology/ecology_environment.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func run()->void:
	var w:=Model.new(); w.setup()
	var a:Dictionary=w.animals["wild:caterpie:000001"]; var b:Dictionary=w.animals["wild:caterpie:000002"]; var c:Dictionary=w.animals["wild:caterpie:000003"]
	var unchanged:=norm(a.contest); var base_stats:=norm(w.individual.stats(a))
	a.nature="JOLLY"; b.nature="JOLLY"
	check(Traits.traits(a)!=Traits.traits(b),"same nature still yields different individuals")
	var base:=Traits.attraction(b,a,"performance"); a.contest.beauty=255
	check(Traits.attraction(b,a,"performance")>base and norm(w.individual.stats(a))==base_stats,"beauty affects attraction but not battle stat")
	var charm:=Traits.attraction(b,a,"performance"); a.contest.sheen=255
	check(is_equal_approx(Traits.attraction(b,a,"performance"),charm),"sheen retains contest semantics, no attractiveness bonus")
	check(Traits.preferences(b,"performance")!=Traits.preferences(c,"performance") and Traits.preferences(b,"performance")!=Traits.preferences(b,"courtship"),"observer and context affect weights")
	var before:Dictionary=a.contest.duplicate(true); var perf:=Traits.performance(a,"dance")
	Traits.practice(a,"dance",25)
	check(Traits.performance(a,"dance")>perf and a.contest==before and not a.has("charm"),"experience improves derived performance, no second contest ledger")
	a.contest=JSON.parse_string(unchanged); a.practice_minutes={}
	for p in w.animals.values(): p.activity="rest"; p.entertainment=100; p.social=100
	a.cell=[10,15]; b.cell=[13,15]; c.cell=[12,15]
	for p in [a,b,c]: p.entertainment=30; p.social=30
	check(Leisure.start(w,a,"dance"),"solo session can start")
	var s:Dictionary=w.activities[a.leisure_id]
	check(Leisure.join(w,s,b,"performer",Leisure.slot_for(w,s,b)) and Leisure.join(w,s,c,"watcher",Leisure.slot_for(w,s,c)),"three distinct members including observer")
	# Spacing changes can select the participant's present cell. This fixture
	# explicitly places the participant on a legal approach cell, not the slot.
	var goal:Vector2i=w.pos(s.members[b.uid].slot)
	for d in w.DIRS:
		var from:Vector2i=goal+d
		if w.walkable(from) and from!=w.pos(a.cell) and from!=w.pos(c.cell):
			b.cell=w.xy(from); break
	check(w.pos(b.cell)!=goal and not w.route(w.pos(b.cell),goal,false).is_empty(),"traveller fixture has a real remaining route")
	var b_before:float=b.entertainment
	Leisure.tick(w)
	check(b.entertainment==b_before and b.practice_minutes.is_empty(),"travelling participant receives no leisure or practice")
	var copied:=Model.new()
	check(copied.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"in-flight session and original contest values restore")
	for i in range(6):
		# The observer assertion applies only to its original role. Once that
		# session ends, the autonomous selector may legitimately start a dance.
		if c.leisure_id!=s.id: break
		for p in [a,b,c]: p.activity="rest"
		w.minute+=5; Leisure.tick(w)
	check(int(a.practice_minutes.get("dance",0))>0 and int(c.practice_minutes.get("dance",0))==0 and w.totals.watch_minutes>0,"performer practices; watcher observes without skill farming")
	var source:Dictionary={}
	w.minute=60; Habitat.hourly(w)
	for r in w.resources.values():
		if r.kind=="leaf" and r.stock>0: source=r; break
	check(not source.is_empty(),"fallen leaf has actual source and stock")
	if not source.is_empty():
		for p in [a,b,c]: Leisure.remove(w,p); p.activity="rest"; p.hunger=10; p.thirst=10; p.energy=90; p.entertainment=40
		var leaf_cell:Vector2i=w.pos(source.cell); a.cell=w.xy(leaf_cell)
		check(Leisure.start(w,a,"play_leaf"),"leaf play finds reachable stocked object")
		var id:String=w.activities[a.leisure_id].resource; var old:int=w.resources[id].interactions; var stock:int=w.resources[id].stock
		Leisure.tick(w)
		check(w.resources[id].interactions>old and w.resources[id].stock==stock and a.activity=="play_leaf","actual nonconsumptive object interaction")
		Leisure.remove(w,a); a.activity="rest"; a.cell=w.xy(w.banks[0]); a.cleanliness=40
		check(Leisure.start(w,a,"bathe"),"bath starts only at actual bank")
		Leisure.tick(w)
		check(a.activity=="bathe" and a.cleanliness>40 and w.pos(a.cell) in w.banks,"water contact improves cleanliness at the bank")
		Leisure.remove(w,a)
	var f:Dictionary=w.animals["wild:caterpie:000007"]; var m:Dictionary=w.animals["wild:caterpie:000008"]
	for p in [f,m]:
		p.stage_age=2000; p.nectar_eaten=100; p.hunger=10; p.thirst=10; p.energy=95; p.sleep_pressure=0; p.cleanliness=90; p.activity="rest"; p.social=30
	f.cell=[16,12]; m.cell=[19,12]; w.minute=3600
	check(Courtship.ready(w,f) and Courtship.ready(w,m),"mature pair individually eligible")
	var willingness:=Traits.willing(f,m,"courtship")
	m.hp=maxi(1,ceili(Vitals.maximum(m)*0.1)); m.hp_residual=0.0; m.cleanliness=0; f.stress=100; f.social=100
	check(willingness and not Traits.willing(f,m,"courtship") and not Courtship.ready(w,m),"bilateral willingness and health can reject")
	m.hp=Vitals.maximum(m); m.hp_residual=0.0; m.cleanliness=90; f.stress=0; f.social=30
	check(Courtship.plan(w,f,m),"rendezvous selects a real free tree")
	var initial_births:int=w.totals.births
	for i in range(24):
		f.activity="rest"; m.activity="rest"; w.minute+=5; Courtship.tick(w)
		if w.totals.births>initial_births: break
	check(w.totals.births==initial_births+1 and w.events.any(func(e):return e.kind=="courtship_completed"),"mutually accepted arrival and contact result in exactly one egg")
	var bad:=w.snapshot(); bad.animals[f.uid].practice_minutes={"dance":-1}
	check(not Model.new().restore(bad),"negative practice history rejected")
	print("TRAITS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
