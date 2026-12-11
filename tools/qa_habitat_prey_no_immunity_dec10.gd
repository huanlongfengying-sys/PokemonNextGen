extends "res://tools/qa_habitat_migration_dec09.gd"
func run():
	var w:=S.create_at_epoch("7,5",720*96)
	if w==null:quit(2);return
	var start:=Vector2i(-1,-1)
	for y in range(8,w.map_height-8):
		for x in range(8,w.map_width-8):
			var p:=Vector2i(x,y)
			if [p,p+Vector2i(2,0),p+Vector2i(4,0)].all(func(q):return w.walkable(q) and w.SpatialMotion.player_clear(w,q,q)):
				start=p;break
		if start.x>=0:break
	ck(start.x>=0,"legal generated terrain")
	if start.x<0:quit(1);return
	var aid:String=w.spawn("PIDGEY",start,"MALE",false,[],true)
	var bid:String=w.spawn("CATERPIE",start+Vector2i(2,0),"FEMALE",false,[],true)
	var cid:String=w.spawn("CATERPIE",start+Vector2i(4,0),"MALE",false,[],true)
	ck(aid!="" and bid!="" and cid!="","native hunter and prey bodies")
	if aid=="" or bid=="" or cid=="":quit(1);return
	var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid]
	w.individual.update_level(a,50);w.individual.update_level(b,5)
	a.hp=w.Vitals.maximum(a);a.hunger=85.0;a.thirst=0.0;a.energy=100.0;a.bird_hunt_retry=0
	b.hp=w.Vitals.maximum(b);b.hunger=0.0;b.thirst=0.0;b.energy=90.0
	var base:Dictionary=w.snapshot()
	# Isolated encounter fixtures: same actual bodies and terrain for each
	# case, with only the tested social metadata changed. No user saves.
	for role in ["ordinary","tribe","parent","guardian"]:
		var s:Dictionary=base.duplicate(true)
		var ledger:=C.Ledger.new(s,"7,5")
		var hunter:Dictionary=s.animals[aid];var prey:Dictionary=s.animals[bid]
		var child:Dictionary=s.animals[cid]
		if role=="tribe":
			# Candidate filter previously excluded every tribe member,
			# including young members admitted by existing inheritance.
			s.tribes["fixture:tribe"]={"id":"fixture:tribe","family":"caterpie","created":ledger.minute,"members":{bid:ledger.minute,cid:ledger.minute},"leader":"","nominee":"","nominated_at":-1,"leader_since":-1,"last_invite":-1}
		elif role=="parent":
			child.parents=[bid];child.is_egg=true
		elif role=="guardian":
			child.family_guardian=bid
		var idx:=C.index(s)
		# Restrict this unit of the real hunt scheduler to the selected
		# local encounter; unrelated generated founders are not the test.
		idx.members_by_sector={C.key(C.sector(ledger.pos(prey.cell))):[bid]}
		ck(ledger.Profiles.prey_for(hunter,prey),role+": edible prey")
		var energy:float=hunter.energy
		C.hunt(s,ledger,hunter,{},idx)
		var receipts:Array=s.events.filter(func(e):return e.kind=="remote_cohort_hunt" and e.uid==aid and e.data.prey==bid)
		ck(receipts.size()==1 and hunter.energy<energy,role+": real paid hunt against selected body")
		ck(not prey.alive and prey.has("meat") and s.events.any(func(e):return e.kind=="death" and e.uid==bid and e.data.cause=="predation"),role+": real death and source-owned meat")
		if role=="tribe":ck(not s.tribes["fixture:tribe"].members.has(bid),"tribe registry removes dead member")
		if not receipts.is_empty():print("NO_IMMUNITY_HUNT ",role," ",JSON.stringify(receipts.back().data))
	print("PREY_NO_IMMUNITY ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
