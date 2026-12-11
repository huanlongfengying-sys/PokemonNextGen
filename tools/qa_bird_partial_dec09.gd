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
	# Each deadline buys only one five-minute unit of actual work. The
	# predicted egg size can vary as other world RNG draws occur, so assert
	# exact material debit and paid progress, not a fixed four-twig nest.
	var r:Dictionary=s.resources[tree.id]
	var paid:=0;var work:=0;var built:=0;var attempts:=0;var restored_once:=false;var born:=0
	var ok:=true
	for i in range(18):
		var before_stock:int=r.stock+r.environment.products.branch
		var before_material:int=r.get("nest",{}).get("materials",0)
		s.minute+=20;l.minute=s.minute
		var budget:Dictionary={parents[0]:5,parents[1]:5}
		born+=C.breed_special(s,l,id,C.index(s),budget,5)
		var used:int=5-int(budget[parents[0]])
		var material:int=r.get("nest",{}).get("materials",0)-before_material
		var events:Array=s.events.filter(func(e):return e.minute==s.minute and e.uid==a.uid)
		var part:Array=events.filter(func(e):return e.kind=="remote_bird_courtship_progress")
		var tried:bool=events.any(func(e):return e.kind=="breeding_attempt")
		paid+=used
		if material>0:
			ok=ok and material<=2 and used==5 and before_stock-r.stock-r.environment.products.branch==material and part.is_empty() and not tried
			built+=5
		elif not part.is_empty():
			ok=ok and used==5 and int(part[0].data.minutes)==5 and int(part[0].data.progress)==work+5
			work+=5
		elif tried:
			ok=ok and used==5 and work==15
			work+=5;attempts+=1
		else:ok=ok and used==0
		if work==10 and not restored_once:
			s.rng_state=str(l.rng.state)
			var live:=S.restore_native(id,JSON.parse_string(JSON.stringify(s)))
			ck(live!=null,"partial bird courtship restores")
			if live==null:quit(1);return
			s=live.snapshot();l=C.Ledger.new(s,id);l.load_identity()
			a=s.animals[parents[0]];b=s.animals[parents[1]];r=s.resources[tree.id]
			ck(a.cohort_pair.progress==10 and b.cohort_pair.progress==10,"both parents retain exactly ten paid minutes")
			restored_once=true
		if attempts>0:break
	ck(ok and paid==built+work and built>=10,"all short deadlines spend exact labor and finite material")
	ck(restored_once and work==20 and attempts==1 and not a.has("cohort_pair") and not b.has("cohort_pair"),"four real courtship steps reach one original fertility roll")
	s.rng_state=str(l.rng.state)
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"completed bird courtship canonical restore")
	var old:Dictionary=s.animals[parents[0]];var host:String=old.attached;var cost:=C.branch_depart(l,old,40)
	ck(cost>0 and old.attached=="" and not old.uid in s.resources[host].occupants,"adult bird can leave occupied nest on paid geometry route")
	print("BIRD_PARTIAL_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"births":born,"paid":paid,"nest_work":built,"courtship":work,"attempts":attempts}))
	quit(0 if failures.is_empty() else 1)
