extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("BIRD_COHORT ","PASS " if ok else "FAIL ",label)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var parents:Array=[];var tree:Dictionary={};var seed:Dictionary={}
	for r in w.resources.values():
		if r.kind!="tree" or w.Entities.tree_slots(r)<3:continue
		var choices:Array=[]
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			if w.walkable(q):choices.append(q)
		if choices.size()<2:continue
		var seeds:Array=w.indexed_resource_ids("seed",w.pos(r.cell),16)
		for rid in seeds:
			if w.resources[rid].stock>=5 and w.distance(w.pos(r.cell),w.pos(w.resources[rid].cell))<=16:seed=w.resources[rid];break
		if seed.is_empty():continue
		for gender in ["FEMALE","MALE"]:
			for q in choices:
				var uid:String=w.spawn("PIDGEY",q,gender,false,[],true)
				if uid!="":parents.append(uid);choices.erase(q);break
		if parents.size()==2:tree=r;break
		if not parents.is_empty():break
	ck(parents.size()==2 and not tree.is_empty(),"native birds and actual tree/seed habitat")
	if parents.size()!=2 or tree.is_empty():quit(1);return
	var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);l.minute=360;s.minute=360;l.load_identity()
	var a:Dictionary=s.animals[parents[0]];var b:Dictionary=s.animals[parents[1]]
	for parent in [a,b]:
		parent.age=4320;parent.stage_age=4320;parent.energy=98.0;parent.thirst=2.0;parent.sleep_pressure=0.0;parent.stress=0.0;parent.activity="rest"
		for meal in range(8):
			if int(parent.get("seed_eaten",0))>=20:break
			parent.hunger=95.0
			for food in l.resources.values():
				if food.kind=="seed" and food.id!=seed.id and food.stock>0 and C.eat(s,parent,{},C.index(s),l,food.id):break
		parent.hunger=2.0
	# Controlled starting poses on actual legal ground. Search the existing
	# forest instead of demanding that the first tree support both birds.
	var ready:=s.duplicate(true);var placed:=false
	for r in ready.resources.values():
		if r.kind!="tree" or C.Entity.tree_slots(r)<3:continue
		if C.cell(r.cell).distance_to(C.cell(seed.cell))>12:continue
		s=ready.duplicate(true);l=C.Ledger.new(s,id)
		a=s.animals[parents[0]];b=s.animals[parents[1]]
		var ok:=true
		for parent in [a,b]:
			var start:=false
			for d in l.DIRS:
				var q:=C.cell(r.cell)+Vector2i(d)
				if not l.walkable(q) or not C.stage_site(l,parent,q,true):continue
				parent.cell=l.xy(q);parent.erase("rt_position");start=true;break
			if not start:ok=false;break
			var plan:=C.perch_plan(l,parent,l.resources[r.id],C.Motor.point3(l,parent),40)
			if plan.is_empty():ok=false;break
			C.perch_commit(l,parent,plan)
		if ok and C.Nests.egg_slot(l,l.resources[r.id],a,b,a.branch_slot,b.branch_slot)>=0:tree=l.resources[r.id];placed=true;break
	ck(placed,"both parents and predicted egg fit original tree")
	ck(a.attached==tree.id and b.attached==tree.id and a.branch_slot!=b.branch_slot,"distinct real occupied branches")
	ck(C.Courtship.ready(l,a) and C.Courtship.ready(l,b),"actual seed intake and mature reproductive readiness")
	if a.attached=="" or b.attached=="":quit(1);return
	var prior:=s.duplicate(true);var born:=0
	for trial in range(12):
		s=prior.duplicate(true);l=C.Ledger.new(s,id)
		for skip in range(trial):l.rng.randf()
		born=C.breed_special(s,l,id,C.index(s),{},40);s.rng_state=str(l.rng.state)
		if born>0:break
	print("BIRD_BREED_DIAG ",JSON.stringify({"born":born,"tree":s.resources[tree.id],"events":s.events.slice(-5)}))
	ck(born>0,"native courtship probability and material-funded nest clutch")
	if born<=0:quit(1);return
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"nest clutch native restore")
	var child:Dictionary={}
	for p in s.animals.values():
		if p.is_egg and parents[0] in p.parents and parents[1] in p.parents:child=p;break
	ck(not child.is_empty() and child.attached==tree.id,"egg has real nest and both parent identities")
	if child.is_empty():quit(1);return
	child.age=C.Reproduction.incubation(child);child.stage_age=child.age;s.minute+=child.age;l.minute=s.minute
	child.egg_steps=l.individual.remaining_egg_steps(child) if l.load_identity() else 0
	ck(C.hatch(l,child) and C.Birds.dependent(child),"actual hatch in physical nest")
	child.hunger=70.0;child.thirst=5.0
	var before:int=s.totals.get("seed_eaten",0);var available:Dictionary={parents[0]:40,parents[1]:40}
	var fed:=C.bird_provision(s,l,available)
	ck(fed==1 and child.bird_feeds==1 and child.hunger<70 and int(s.totals.get("seed_eaten",0))>before,"parent paid round trip and real chick food")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"nursery feed native restore")
	print("BIRD_COHORT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"births":born,"fed":fed}))
	quit(0 if failures.is_empty() else 1)
