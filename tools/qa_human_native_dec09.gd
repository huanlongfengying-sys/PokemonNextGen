extends "res://tools/qa_formal_rooms_dec09.gd"
const NPC=preload("res://runtime/ecology/ecology_human_npc.gd")
func until_minute(w,end:int)->void:
	while w.minute<end or w.biology_pending():
		w.advance_realtime(4.0,0,240)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	T.register(w,T.PLAYER,10)
	var p:=site(g)
	check(p.x>=0 and stand(g,p),"native work site")
	if p.x<0:result();return
	# Midday fixture; all subsequent time uses the real fixed-step clock.
	w.minute=720
	var uid:String=w.spawn("HUMAN",p+Vector2i(2,0),"MALE",false,[],true)
	check(uid!="","native NPC admitted")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid];var who:=NPC.owner(a)
	check(w.trainers.has(who) and NPC.valid(w,a,w.trainers,w.minute),"unique native owner and persistent mind")
	check(w.individual.unit(a).validate(a) and w.Profiles.has_part(a,"hand"),"native Pokemon identity with human body")
	a.hunger=8.0;a.thirst=8.0;a.energy=95.0;a.sleep_pressure=0.0
	a.human_mind.aim="ECO_SLEEPING_BAG"
	a.human_mind.traits.curiosity=0.30;a.human_mind.traits.sociability=0.30
	var bag=T.bag(w,who)
	bag.add("ECO_FIBER",12);bag.add("ECO_WOOD",1);bag.add("ECO_PLANK",5);bag.add("ECO_STONE",2)
	w.trainers[who].bag=bag.snapshot()
	var player_before:Dictionary=E.counts(w).duplicate()
	until_minute(w,w.minute+5)
	check(a.human_job.get("recipe","")=="sleeping_bag" and E.counts(w,who).get("ECO_FIBER")==12,"native scheduled AI starts timed job with finite materials")
	if a.human_job.is_empty():
		print("DIAG ",a.activity," ",a.hunger," ",a.thirst," ",a.energy," ",a.human_due," ",a.human_mind)
		result();return
	var due:int=a.human_job.due
	check(not w.HabitatOwner.eligible(w,a,{}) and not w.LiveArchive.can_archive(w,a),"active production cannot be archived midway")
	if due>w.minute+5:
		var job:Dictionary=a.human_job.duplicate(true);var held:Dictionary=E.counts(w,who).duplicate()
		until_minute(w,due-5)
		check(a.human_job==job and E.counts(w,who)==held,"unfinished paid job retains exclusive ownership and no premature outputs")
	until_minute(w,due)
	check(E.counts(w,who).get("ECO_SLEEPING_BAG",0)==1 and E.counts(w,who).get("ECO_FIBER",0)==0 and E.counts(w,who).get("ECO_WOOD",0)==0,"actual timed completion consumes finite inputs")
	until_minute(w,w.minute+5)
	check(a.human_equipment.slots.get("camp","")=="ECO_SLEEPING_BAG","NPC autonomously equips finished bag")
	a.human_mind.aim="ECO_BUILD_BENCH";a.human_due=w.minute
	until_minute(w,w.minute+5)
	check(a.human_job.get("recipe","")=="build_bench","same planner chooses actual furniture recipe")
	if not a.human_job.is_empty():
		until_minute(w,int(a.human_job.due))
		until_minute(w,w.minute+5)
	check(E.counts(w,who).get("ECO_BUILD_BENCH",0)==0 and NPC.stations(w,a).has("ECO_BUILD_BENCH") and E.counts(w,who).get("ECO_PLANK",0)==0,"NPC autonomously places produced structure")
	check(E.counts(w)==player_before,"NPC production cannot touch player inventory")
	# Test a separate actual resource site. No input injected for this actor.
	var grass:Dictionary={};var at:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="grass" or r.stock<=0 or r.environment.health<15 or w.resource_at(w.pos(r.cell))!=r.id:continue
		if w.distance(g.cell,w.pos(r.cell))>24:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):grass=r;at=q;break
		if not grass.is_empty():break
	check(not grass.is_empty(),"finite natural grass source")
	if not grass.is_empty():
		var uid2:String=w.spawn("HUMAN",at,"FEMALE",false,[],true)
		check(uid2!="","second independent NPC")
		if uid2!="":
			var b:Dictionary=w.animals[uid2];var who2:=NPC.owner(b)
			b.hunger=8.0;b.thirst=8.0;b.energy=95.0;b.sleep_pressure=0.0;b.human_mind.aim="ECO_SLEEPING_BAG"
			b.human_mind.traits.curiosity=0.30;b.human_mind.traits.sociability=0.30
			var stock:int=grass.stock
			until_minute(w,w.minute+15)
			check(E.counts(w,who2).get("ECO_FIBER",0)>0 and b.human_mind.memories.any(func(m):return m.task=="collect:ECO_FIBER" and m.ok),"NPC acquires actual missing material through scheduler")
			check(E.counts(w,who2).get("ECO_SLEEPING_BAG",0)==0,"insufficient materials cannot fabricate a sleeping bag")
	check(a.human_mind.completed>=3,"actual NPC receipts persisted")
	g.ecology_view.sync_actors(false);await process_frame
	check(g.ecology_view.actors.has(uid) and g.ecology_view.animator.texture("player")!=null,"native NPC visible in original human atlas")
	var forged:Dictionary=a.duplicate(true);forged.human_mind.traits.industry=2
	check(not NPC.valid(w,forged,w.trainers,w.minute),"invalid native mind rejected")
	var snap:Dictionary=g.snapshot();var saved_bag:Dictionary=E.counts(w,who).duplicate()
	check(g.apply_snapshot(snap) and g.ecology.animals.has(uid) and E.counts(g.ecology,who)==saved_bag and g.ecology.animals[uid].human_equipment.slots.get("camp","")=="ECO_SLEEPING_BAG","formal save restores NPC identity, own inventory and equipment")
	root.remove_child(g);g.free();result()
