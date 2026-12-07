extends "res://tools/qa_ecology_tribes.gd"
func scenario()->Dictionary:
	var w:=fixture(); w.minute=1900; w.spatial_motion_enabled=true
	var p:=Vector2i(-1,-1)
	for y in range(10,25):
		for x in range(7,25):
			var t:=Vector2i(x,y)
			if w.walkable(t) and w.walkable(t+Vector2i(3,0)) and w.walkable(t+Vector2i(0,3)) and w.walkable(t+Vector2i(3,3)): p=t; break
		if p.x>=0: break
	var a:=adult(w,p); var b:=adult(w,p+Vector2i(3,0)); pair(a,b,w)
	var id:=Tribes.create(w,a,b); var g:Dictionary=w.tribes[id]
	Tribes.elect(w,g); w.minute+=120; Tribes.elect(w,g)
	var leader:Dictionary=w.animals[g.leader]; var peer:Dictionary=b if leader.uid==a.uid else a
	return {"w":w,"g":g,"leader":leader,"peer":peer,"p":p}
func flower(w,a:Dictionary)->Dictionary:
	var best:Dictionary={}; var cost:=999
	for r in w.resources.values():
		if r.kind!="flower": continue
		var d:int=w.distance(w.pos(a.cell),w.pos(r.cell))
		if d>=3 and d<cost: best=r; cost=d
	return best
func receipt(w,kind:String,mission:String)->bool:
	return w.events.any(func(e):return e.kind==kind and e.data.get("kind","")==mission)
func drive(w,g:Dictionary)->int:
	var moves:=0
	for i in range(24):
		if g.get("mission",{}).is_empty(): break
		var leader:Dictionary=w.animals[g.leader]; var old:Vector2i=w.pos(leader.cell)
		w.tick()
		moves+=w.distance(old,w.pos(leader.cell))
	return moves
func run()->void:
	var f:=scenario(); var w:Model=f.w; var g:Dictionary=f.g; var a:Dictionary=f.leader; var b:Dictionary=f.peer
	var r:=flower(w,a)
	check(Tribes.start_mission(w,g,"patrol",r.id,[a.uid],w.pos(r.cell)),"patrol reserves real resource destination")
	check(not w.Leisure.start(w,a,"companion") and not w.Combat.eligible(w,a),"duty actor cannot acquire conflicting action")
	var reopened:=Model.new(); reopened.spatial_motion_enabled=true
	var opened:=reopened.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
	print("DUTY_RELOAD opened=",opened," current=",JSON.stringify(reopened.tribes.get(g.id,{}).get("mission",{}))," expected=",JSON.stringify(g.mission))
	check(opened and JSON.stringify(reopened.tribes[g.id].mission)==JSON.stringify(g.mission),"live duty reload preserves slots and clock")
	check(drive(w,g)>0 and receipt(w,"tribe_mission_finished","patrol"),"actual patrol walks to resource and remains on site")
	f=scenario(); w=f.w; g=f.g; a=f.leader; b=f.peer; r=flower(w,a)
	g.territory=a.cell.duplicate()
	check(not Tribes.start_mission(w,g,"migration",r.id,[a.uid],w.pos(r.cell)),"migration cannot abandon members")
	check(Tribes.start_mission(w,g,"migration",r.id,[a.uid,b.uid],w.pos(r.cell)),"all members consent to real migration")
	var old_home:Array=g.territory.duplicate(); check(g.territory==old_home,"territory not moved in advance")
	var slots:Dictionary=g.mission.get("slots",{}).duplicate(true)
	var moved:=drive(w,g)
	check(moved>0 and receipt(w,"tribe_mission_finished","migration") and g.territory==r.cell and a.cell==slots.get(a.uid) and b.cell==slots.get(b.uid),"migration commits home only after actual arrivals")
	f=scenario(); w=f.w; g=f.g; a=f.leader; b=f.peer; r=flower(w,a)
	g.territory=a.cell.duplicate(); old_home=g.territory.duplicate()
	check(Tribes.start_mission(w,g,"migration",r.id,[a.uid,b.uid],w.pos(r.cell)),"interruption fixture has accepted mission")
	b.thirst=70.0; w.tick()
	check(g.mission.is_empty() and g.territory==old_home and receipt(w,"tribe_mission_cancelled","migration"),"urgent drinking cancels without teleport or territory update")
	f=scenario(); w=f.w; g=f.g; a=f.leader; b=f.peer
	var tree:Dictionary={}; var closest:=999
	for resource in w.resources.values():
		if resource.kind!="tree": continue
		var distance:int=w.distance(w.pos(a.cell),w.pos(resource.cell))
		if distance<closest: tree=resource; closest=distance
	var egg_uid:=""
	for direction in w.DIRS:
		var cell:Vector2i=w.pos(tree.cell)+direction
		if not w.walkable(cell): continue
		egg_uid=w.spawn("CATERPIE",cell,"FEMALE",true,[a.uid,b.uid]); break
	var egg:Dictionary=w.animals[egg_uid]
	check(w.attach(egg,tree.id),"isolated real nursery attachment")
	w.Nests.migrate(w); Tribes.inherit(w,egg)
	check(not Tribes.start_mission(w,g,"migration",flower(w,a).id,[a.uid,b.uid,egg.uid],w.pos(flower(w,a).cell)),"immobile egg prevents whole-group migration")
	check(Tribes.start_mission(w,g,"nursery_watch",tree.id,[a.uid],w.pos(egg.cell)),"guard accepts actual nursery watch")
	var protected:=false
	for i in range(24):
		w.tick()
		if Tribes.protected_nursery(w,w.pos(tree.cell)): protected=true
		if g.get("mission",{}).is_empty(): break
	check(protected and receipt(w,"tribe_mission_finished","nursery_watch") and egg.alive,"physical guard presence protects nursery from new sparring and completes watch")
	f=scenario(); w=f.w; g=f.g; a=f.leader; b=f.peer
	check(Tribes.challenge(w,g,b.uid),"accepted challenge uses real combat owner")
	var session:String=g.get("challenge",{}).get("session","")
	if session!="":
		for i in range(16):
			w.tick()
			if g.challenge.is_empty(): break
		check(g.challenge.is_empty() and w.events.any(func(e):return e.kind=="tribe_challenge_resolved" and e.data.session==session),"challenge resolves from committed battle outcome")
	check(Tribes.resign(w,g) and g.leader=="" and g.retired_until>w.minute,"retirement preserves living member and temporary ineligibility")
	f=scenario(); w=f.w; g=f.g; a=f.leader; b=f.peer
	var c:=adult(w,f.p+Vector2i(0,3)); var d:=adult(w,f.p+Vector2i(3,3)); pair(a,c,w); pair(a,d,w); pair(c,d,w)
	check(Tribes.admit(w,g.id,c) and Tribes.admit(w,g.id,d),"split starts with one real four-member tribe")
	c.relationships.erase(a.uid); d.relationships.erase(a.uid); pair(c,d,w)
	check(not Tribes.split(w,g),"split requires sustained support")
	w.minute+=1440; pair(c,d,w)
	check(Tribes.split(w,g) and w.tribes.size()==2 and g.members.size()==2 and Tribes.group_of(w,c.uid)==Tribes.group_of(w,d.uid),"voluntary split conserves UIDs and capacities")
	check(Tribes.valid(w.tribes,w.animals,w.minute,w.next_tribe),"split state remains valid")
	print("TRIBE_DUTIES_QA ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
