extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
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
	var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id)
	# Nursery geometry is tested under a real clear day. Storm flight
	# restrictions are a separate climate behavior, not a nursery failure.
	var at:=720
	for day in range(30):
		if C.Climate.daily(l,day*1440).weather=="clear":at=day*1440+720;break
	l.minute=at;s.minute=at;l.load_identity()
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
		var local_seed:Dictionary={}
		for food in ready.resources.values():
			if food.kind=="seed" and food.stock>=5 and C.cell(r.cell).distance_to(C.cell(food.cell))<=12:
				local_seed=food;break
		if local_seed.is_empty():continue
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
		if ok and C.Nests.egg_slot(l,l.resources[r.id],a,b,a.branch_slot,b.branch_slot)>=0:tree=l.resources[r.id];seed=l.resources[local_seed.id];placed=true;break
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
	var live:=S.restore_native(id,JSON.parse_string(JSON.stringify(s)))
	ck(live!=null,"real nursery snapshot native restore before transfer")
	if live==null:quit(1);return
	live.set_meta("habitat_owner_enabled",true);live.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var child_id:String=child.uid
	var before:int=live.totals.get("seed_eaten",0)
	O.admit(live)
	ck(live.habitat_records.has(child_id) and parents.all(func(uid):return live.habitat_records.has(uid)),"nursery and both parents leave detailed AI registry together")
	if not live.habitat_records.has(child_id):quit(1);return
	ck(live.Nests.occupied_by_child(live,live.resources[tree.id],live.Nests.entries(live.resources[tree.id])[0]),"archived nursery retains real nest occupancy")
	ck(not live.Nests.slot_free(live,live.resources[tree.id],int(child.branch_slot)),"archived branch slot remains reserved")
	for i in range(8):live.tick()
	var after:Dictionary=live.snapshot()
	var chick:Dictionary=after.animals[child_id]
	ck(chick.bird_feeds>0 and chick.hunger<70 and int(live.totals.get("seed_eaten",0))>before,"group deadline provisions chick from real finite food")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(after)))!=null,"nursery canonical merged restore")
	live.set_meta("lod_motion_focus",live.pos(live.resources[tree.id].cell));live.cohort_focus_changed()
	ck(live.animals.has(child_id) and parents.all(func(uid):return live.animals.has(uid)),"whole family materializes when approached")
	print("BIRD_OWNER_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"feeds":chick.bird_feeds,"archived":live.habitat_records.size(),"active":live.animals.size()}))
	quit(0 if failures.is_empty() else 1)
