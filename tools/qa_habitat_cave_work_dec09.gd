extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var checks:=0;var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("CAVE_WORK ","PASS " if ok else "FAIL ",label)
func nearby(w,sp:String,p:Vector2i,gender:String)->Dictionary:
	for d in [Vector2i.ZERO]+Array(w.DIRS):
		var q:Vector2i=p+d
		if not w.walkable(q):continue
		var uid:String=w.spawn(sp,q,gender,false,[],true)
		if uid!="":return w.animals[uid]
	return {}
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var cave:Dictionary={}
	for c in w.caves.values():
		if c.kind=="burrow":cave=c;break
	if cave.is_empty():quit(2);return
	var parents:Array=[]
	for gender in ["FEMALE","MALE"]:
		var a:=nearby(w,"RATTATA",w.pos(cave.portals[0].surface),gender)
		if a.is_empty():break
		a.age=28800;a.stage_age=28800;a.hunger=2.0;a.thirst=2.0;a.energy=98.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest"
		parents.append(a)
	ck(parents.size()==2,"actual burrow and native parents")
	if parents.size()!=2:quit(1);return
	var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);var places:Array=[]
	for k in cave.tiles:
		var q:=C.Caves.point(k)
		if cave.tiles[k].room!="nursery":continue
		for d in l.DIRS:
			var p:Vector2i=q+d
			if C.Caves.tile(cave,p).get("room","")!="nursery":continue
			if C.Caves.floor_clear(cave,parents[0],Vector2(q)*32.0) and C.Caves.floor_clear(cave,parents[1],Vector2(p)*32.0):places=[q,p];break
		if not places.is_empty():break
	ck(places.size()==2,"adjacent nursery sites fit real bodies")
	if places.size()!=2:quit(1);return
	var pids:Array=[]
	for i in range(2):
		var a:Dictionary=s.animals[parents[i].uid];pids.append(a.uid)
		a.cell=cave.portals[0].surface.duplicate();a.erase("rt_position");a.underground={"cave":cave.id,"cell":l.xy(places[i]),"entry":0,"since":0,"intent":"shelter"};a.burrow_home=cave.id
		var b:Dictionary=parents[1-i];a.relationships[b.uid]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":0}
	s.minute=360;l.minute=360
	var source:=s.duplicate(true);var born:=0
	for roll in range(8):
		s=source.duplicate(true);l=C.Ledger.new(s,id)
		for skip in range(roll):l.rng.randf()
		born=C.breed_special(s,l,id,C.index(s),{},40);s.rng_state=str(l.rng.state)
		if born>0:break
	ck(born>0,"native genetic nursery clutch")
	if born<=0:quit(1);return
	var child:Dictionary={};var stand:=Vector2i(-1,-1)
	var c:Dictionary=s.caves[cave.id];var parent:Dictionary=s.animals[pids[0]]
	for a in s.animals.values():
		if not a.is_egg or pids[0] not in a.parents or pids[1] not in a.parents:continue
		for d in l.DIRS:
			var q:Vector2i=C.cell(a.underground.cell)+d
			if not C.Caves.floor_clear(c,parent,Vector2(q)*32.0) or C.Caves.occupied(l,c.id,q,parent.uid):continue
			child=a;stand=q;break
		if not child.is_empty():break
	ck(not child.is_empty(),"choose a real offspring with reachable caregiver stand")
	if child.is_empty():quit(1);return
	child.age=C.Reproduction.incubation(child);child.stage_age=child.age;s.minute+=child.age;l.minute=s.minute
	l.load_identity();child.egg_steps=l.individual.remaining_egg_steps(child)
	ck(C.hatch(l,child) and l.Rodents.dependent(child),"actual nursery hatch")
	# Controlled finite existing cargo fixture, debit original seed stock
	# and preserve the native conservation equation before any scheduler run.
	var seed:Dictionary={}
	for r in s.resources.values():
		if r.kind=="seed" and int(r.stock)>=3:seed=r;break
	if seed.is_empty():quit(2);return
	seed.stock-=3;s.totals.cave_seed_collected=int(s.totals.get("cave_seed_collected",0))+3
	parent.cave_food={"kind":"seed","amount":3,"expires":s.minute+120,"child":child.uid}
	for pid in pids:
		var a:Dictionary=s.animals[pid];a.hunger=4.0;a.thirst=4.0;a.energy=98.0;a.sleep_pressure=0.0;a.activity="rest"
	# Find a legal adjacent delivery cell, keeping the other parent and
	# every nursery body as physical placement constraints.
	parent.underground.cell=l.xy(stand)
	ck(not C.Caves.occupied(l,c.id,stand,parent.uid),"legal adjacent caregiver and real carried stock")
	child.hunger=65.0;child.thirst=5.0
	var live:=S.restore_native(id,JSON.parse_string(JSON.stringify(s)))
	ck(live!=null,"finite carried-food fixture native restore")
	if live==null:quit(1);return
	live.set_meta("habitat_owner_enabled",true);live.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var uid:String=child.uid;var food_before:int=live.totals.get("cave_seed_eaten",0)
	O.admit(live)
	ck(live.habitat_records.has(uid) and pids.all(func(x):return live.habitat_records.has(x)),"family including active carried cargo owned by cave cohorts")
	for i in range(4):live.tick()
	var after:Dictionary=live.snapshot();var b:Dictionary=after.animals[uid]
	ck(b.rodent_feeds>0 and b.hunger<65 and int(live.totals.get("cave_seed_eaten",0))-food_before==3,"paid delivery and exactly three seed units consumed")
	ck(not after.animals[pids[0]].has("cave_food"),"carried transaction committed once")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(after)))!=null,"merged cave nursery and cargo conservation restore")
	# Native stored pack: second controlled finite existing stock, processed
	# by the group nursery event rather than a native child AI.
	var target:Dictionary=live.habitat_records.get(uid,{})
	if target.is_empty():quit(1);return
	var stored:Dictionary=live.caves[cave.id];var donor:Dictionary=live.resources[seed.id]
	if int(donor.stock)<3:quit(2);return
	donor.stock-=3;live.totals.cave_seed_collected=int(live.totals.cave_seed_collected)+3
	stored.cache.append({"kind":"seed","amount":3,"expires":live.minute+120})
	target.hunger=60.0;target.thirst=4.0
	for pid in pids:
		var a:Dictionary=live.habitat_records[pid];a.hunger=4.0;a.thirst=4.0;a.energy=98.0
	var fed_before:int=target.rodent_feeds
	var ll:=C.Ledger.new(O.ledger_state(live),id);ll.individual=live.individual
	for pid in pids:
		var a:Dictionary=live.habitat_records[pid]
		var route:=C.cave_route_to_room(ll,stored,a,"storage")
		var paths:Array=[]
		if not route.is_empty():
			for d in ll.DIRS:
				paths.append(C.Caves.actor_path(ll,stored,a,C.cell(route.back()),C.cell(target.underground.cell)+d).size())
		print("CARE_DIAG ",JSON.stringify({"parent":pid,"cell":a.underground.cell,"route":route.size(),"paths":paths,"child":target.underground.cell,"cache":stored.cache,"due":live.habitat_groups[live.habitat_member_keys[pid]].due}))
	for i in range(12):
		live.tick()
		if i%4==3:print("CARE_PROGRESS ",JSON.stringify({"minute":live.minute,"cache":stored.cache,"hunger":target.hunger,"feeds":target.rodent_feeds,"parents":pids.map(func(pid):var a:Dictionary=live.habitat_records.get(pid,live.animals.get(pid,{}));return {"uid":pid,"cell":a.get("underground",{}),"cargo":a.get("cave_food",{}),"hunger":a.hunger,"energy":a.energy,"archived":live.habitat_records.has(pid)})}))
		if int(target.rodent_feeds)>fed_before:break
	ck(int(target.rodent_feeds)>fed_before and stored.cache.is_empty(),"shared storage supplies dependent child at group deadline")
	var final:Dictionary=live.snapshot()
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(final)))!=null,"shared nursery stock and original identities restore")
	print("CAVE_WORK_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"feeds":target.rodent_feeds,"births":born,"minute":live.minute}))
	quit(0 if failures.is_empty() else 1)

