extends "res://tools/qa_ecology_space_operations.gd"
const C=preload("res://runtime/ecology/ecology_competition.gd")
func add(w:Model,species:String,p:Vector2i)->Dictionary:
	var id:=w.spawn(species,p,"FEMALE",false,[],true)
	if id=="": return {}
	var a:Dictionary=w.animals[id]
	a.size_value=0.35; a.age=4320; a.stage_age=4320; a.energy=98.0; a.hunger=5.0; a.thirst=5.0; a.activity="rest"; a.stress=0.0; a.sleep_pressure=0.0; a.entertainment=90.0; a.social=90.0; a.nature="BRAVE"
	var u=w.individual.unit(a); u.learn_move("TACKLE",0); a.merge(u.state,true)
	return a
func blank()->Model:
	var w:=new_model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=480
	return w
func event_rows(w:Model,kind:String)->Array:
	return w.events.filter(func(e):return e.kind==kind)
func test_territory()->void:
	var w:=blank(); var at:=point(w)
	var a:=add(w,"SCYTHER",at); var b:=add(w,"PINSIR",at+Vector2i.RIGHT)
	check(not a.is_empty() and not b.is_empty(),"actual cross-species adults")
	if a.is_empty() or b.is_empty(): return
	b.cell=w.xy(at+Vector2i.RIGHT*Combat.spacing(a,b,Vector2i.RIGHT))
	w.HomeRanges.tick_actor(w,a)
	check(a.get("ecology_home",[])==a.cell and w.Profiles.solitary(a),"individual range follows actual settlement")
	check(not w.Tribes.mature(a) and not w.Tribes.mature(b),"solitary adults cannot form a tribe")
	check(not Combat.Traits.willing(a,b,"social"),"solitary stranger not an automatic playmate")
	var bad:=w.snapshot(); bad.animals[a.uid].ecology_home=[-1,0]
	check(not new_model().restore(bad),"invalid personal range rejected")
	check(not C.contested(w,a,b).is_empty() and C.near(w,a,b),"territorial overlap is actual local evidence")
	var prior:int=int(w.totals.get("hit_serial",0))
	C.tick(w)
	check(event_rows(w,"competition_warning").size()==1 and w.duels.is_empty() and int(w.totals.get("hit_serial",0))==prior,"warning precedes combat and does not fabricate a hit")
	w.minute+=5
	C.tick(w)
	var id:=w.duel_of(a.uid)
	print("TERRITORY_RATIO ",C.power(w,a,b)/maxf(1.0,C.power(w,b,a))," id=",id," defense=",a.get("defense",{}),"/",b.get("defense",{}))
	check(id!="" and w.duels[id].has("competition"),"persistent cross-species standoff starts native duel")
	if id=="": return
	var copy:=clone(w); check(copy!=null,"active contest restores")
	bad=w.snapshot(); bad.duels[id].competition.center=[-1,0]
	check(not new_model().restore(bad),"forged contest claim rejected")
	for i in range(1800):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
	check(not w.duels.has(id) and event_rows(w,"competition_ended").size()==1,"native combat reaches settlement")
	var paid:=releases(w).filter(func(e):return e.data.session==id)
	var actual:=hits(w).filter(func(e):return e.data.session==id)
	check(not paid.is_empty() and not actual.is_empty(),"actual paid native damage, not scripted victory")
	check(event_rows(w,"spar_finished").is_empty() and int(a.relationships[b.uid].trust)==0,"rival encounter is not friendly spar")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"deterministic contest replay")
	print("CONTEST_RESULT ",event_rows(w,"competition_ended"))
func test_resource()->void:
	var w:=blank(); var at:=point(w); var a:=add(w,"PIKACHU",at); var b:=add(w,"RATTATA",at+Vector2i.RIGHT)
	check(not a.is_empty() and not b.is_empty(),"actual resource competitors")
	if a.is_empty() or b.is_empty(): return
	# A controlled finite resource fixture. The original resource stock owner
	# and normal seek/withdraw paths remain unchanged.
	var id:="qa-shared-seed"; w.add_resource(id,"seed",at+Vector2i.DOWN,10)
	var r:Dictionary=w.resources[id]; r.stock=3
	a.hunger=40.0; b.hunger=29.0; a.energy=98.0; b.energy=52.0
	for v in [a,b]: v.target=id; v.activity="crawl"
	var old:=int(r.stock); var cell:=w.pos(b.cell)
	check(C.contested(w,a,b).get("resource","")==id,"both current resource intents compete for scarce native stock")
	C.tick(w); w.minute+=5; C.tick(w)
	check(event_rows(w,"competition_yielded").size()==1 and w.duels.is_empty(),"asymmetric competition resolves by retreat without forced battle")
	check(int(r.stock)==old,"warning and retreat grant no resources")
	check(C.avoidance_cost(w,b,id)>0 and w.Defense.active(b),"loser remembers resource and enters original flee controller")
	for i in range(120):
		w.advance_realtime(Motor.DT)
		if w.pos(b.cell)!=cell: break
	check(w.pos(b.cell)!=cell or Motor.point(b).distance_to(Vector2(cell)*32.0)>1.0,"withdrawal follows physical motion")
	b.hunger=80.0
	check(C.avoidance_cost(w,b,id)==0,"urgent survival overrides resource avoidance")
	check(clone(w)!=null,"retreat and memory survive snapshot")
func test_social()->void:
	var w:=blank(); var at:=point(w)
	var a:=add(w,"PIKACHU",at); var b:=add(w,"PIKACHU",at+Vector2i.RIGHT)
	for v in [a,b]:
		var other:Dictionary=b if v.uid==a.uid else a
		v.relationships[other.uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
	check(w.Tribes.create(w,a,b)!="","family can use original consenting tribe owner")
	check(w.Tribes.group_of(w,a.uid)==w.Tribes.group_of(w,b.uid) and C.allies(w,a,b),"same tribe is not a rival")
	var modes:Dictionary={}
	for p in w.Profiles.FAMILY.values(): modes[p.social_mode]=int(modes.get(p.social_mode,0))+1
	check(w.Profiles.FAMILY.size()==151 and modes.size()==4,"all 151 declarations have explicit social mode")
	print("SOCIAL_MODES ",modes)
func test_resource_kinds()->void:
	var w:=blank()
	for kind in ["water","tree"]:
		var site:Dictionary={}; var cells:Array=[]
		for r in w.resources.values():
			if r.kind!=kind: continue
			var here:=w.pos(r.cell) if kind!="water" else (w.banks[0] if not w.banks.is_empty() else w.pos(r.cell))
			var choices:Array=[]
			for y in range(-2,3):
				for x in range(-2,3):
					var p:=here+Vector2i(x,y)
					if w.walkable(p) and w.distance(p,here)<=3: choices.append(p)
			if choices.size()>=2: site=r; cells=choices; break
		check(not site.is_empty(),"actual map "+kind+" resource")
		if site.is_empty(): continue
		w.animals.clear()
		var a:=add(w,"PIKACHU",cells[0]); var b:=add(w,"RATTATA",cells[1])
		if a.is_empty() or b.is_empty(): check(false,"resource adults "+kind); continue
		for v in [a,b]:
			v.target=site.id; v.activity="crawl"
			if kind=="water": v.thirst=62.0
			else: v.sleep_pressure=78.0; v.energy=38.0
		site.stock=1
		check(C.ready(w,a) and C.ready(w,b) and C.contested(w,a,b).get("resource","")==site.id,"actual finite "+kind+" resource with biological demand")
		check(not w.Combat.start_competition(w,a,b,C.contested(w,a,b)),"no forced fight on resource demand alone")
func test_scheduler()->void:
	var w:=blank(); var at:=point(w)
	var a:=add(w,"SCYTHER",at); var b:=add(w,"PINSIR",at+Vector2i.RIGHT)
	if a.is_empty() or b.is_empty(): check(false,"scheduler fixture"); return
	b.cell=w.xy(at+Vector2i(1,1))
	check(not Combat.legal_spacing(a,b,Vector2i(1,1),true) and C.encounter_spacing(w,a,b),"diagonal actual encounter does not require grid alignment")
	var warning:=false; var contest:=false; var finished:=false
	for i in range(24):
		w.tick()
		warning=warning or not event_rows(w,"competition_warning").is_empty()
		contest=contest or not event_rows(w,"competition_started").is_empty()
		for sub in range(48):
			w.advance_realtime(Motor.DT)
		finished=finished or not event_rows(w,"competition_ended").is_empty()
		if finished: break
	check(a.has("ecology_home") and b.has("ecology_home"),"ordinary biology settles individual territories")
	check(warning and contest and finished,"ordinary five-minute scheduler generates and settles territorial conflict")
	print("DIAGONAL_TRACE ",w.events.filter(func(e):return e.kind in ["competition_started","competition_ended","rt_move_released","battle_action","hit"])); check(not hits(w).is_empty(),"naturally scheduled encounter has native HP receipts")
	check(clone(w)!=null,"naturally scheduled competition restores")
	print("SCHEDULER ",w.minute," warnings=",event_rows(w,"competition_warning").size()," started=",event_rows(w,"competition_started").size()," ended=",event_rows(w,"competition_ended").size())
func test_regional_admission()->void:
	var w:=blank(); var sites:Array[Vector2i]=[]; var region_counts:Dictionary={}
	for y in range(3,w.map_height-3):
		for x in range(3,w.map_width-3):
			var p:=Vector2i(x,y); var q:=p+Vector2i.RIGHT; var region:int=w.region_id(p)
			if region!=w.region_id(q) or int(region_counts.get(region,0))>=3 or not w.walkable(p) or not w.walkable(q): continue
			if sites.any(func(s):return s.distance_to(p)<8.0): continue
			var a:=add(w,"SCYTHER",p); var b:=add(w,"PINSIR",q)
			if a.is_empty() or b.is_empty() or not C.near(w,a,b):
				if not a.is_empty(): w.animals.erase(a.uid)
				if not b.is_empty(): w.animals.erase(b.uid)
				continue
			w.HomeRanges.tick_actor(w,a)
			if C.contested(w,a,b).is_empty():
				w.animals.erase(a.uid); w.animals.erase(b.uid); continue
			sites.append(p); region_counts[region]=int(region_counts.get(region,0))+1
		if sites.size()>=6: break
	check(sites.size()==6 and region_counts.size()==2,"six independent real encounters in both regions")
	if sites.size()!=6: return
	C.tick(w)
	var participants:Dictionary={}; var warnings_by_region:Dictionary={}
	for e in event_rows(w,"competition_warning"):
		participants[e.uid]=true; participants[e.data.other]=true
		var region:int=w.region_id(w.pos(w.animals[e.uid].cell))
		warnings_by_region[region]=int(warnings_by_region.get(region,0))+1
	check(participants.size()==12 and warnings_by_region==region_counts,"both regions receive local admission, no actor warned twice in one tick")
func test_group_pressure()->void:
	var w:=blank(); var at:=point(w); var groups:Array=[]
	for row in range(2):
		var members:Array=[]
		for x in range(3):
			var a:=add(w,"PIKACHU" if row==0 else "RATTATA",at+Vector2i(x,row*2))
			if a.is_empty(): check(false,"six actual group members admitted"); return
			members.append(a)
		for a in members:
			for b in members:
				if a.uid!=b.uid: a.relationships[b.uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		groups.append(members)
	var a:Dictionary=groups[0][0]; var b:Dictionary=groups[1][0]
	var ungrouped:=C.power(w,a,b)
	var ids:Array=[]
	for members in groups:
		var id:String=w.Tribes.create(w,members[0],members[1])
		if id=="" or not w.Tribes.admit(w,id,members[2]): check(false,"two voluntary tribes form"); return
		ids.append(id)
	check(ids[0]!=ids[1] and C.power(w,a,b)>ungrouped,"nearby real allies affect intimidation without invented combat power")
	var resource:="qa-tribe-shared-seed"; w.add_resource(resource,"seed",at+Vector2i(1,1),10)
	var r:Dictionary=w.resources[resource]; r.stock=3
	for members in groups:
		for member in members: member.hunger=40.0; member.target=resource; member.activity="crawl"
	var stock:int=r.stock; C.tick(w)
	var warnings:=event_rows(w,"competition_warning")
	check(warnings.size()>=2 and warnings.all(func(e):return not C.allies(w,w.animals[e.uid],w.animals[e.data.other])),"group resource contention admits multiple real rivals, never same-group targets")
	w.minute+=5; C.tick(w)
	check(event_rows(w,"competition_yielded").size()+event_rows(w,"competition_started").size()>=2 and r.stock==stock,"multiple group rivals independently retreat or enter native combat without resource grants")
	check(w.Tribes.valid(w.tribes,w.animals,w.minute,w.next_tribe),"group conflict preserves canonical membership")
func run()->void:
	test_social(); test_resource(); test_resource_kinds(); test_territory(); test_scheduler(); test_regional_admission(); test_group_pressure()
	print("ECOLOGY_COMPETITION ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
