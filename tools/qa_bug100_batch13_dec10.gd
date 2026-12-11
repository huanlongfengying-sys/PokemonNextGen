extends "res://tools/qa_components24_dec10.gd"
const H=preload("res://runtime/ecology/ecology_human_npc.gd")
const Settlement=preload("res://runtime/ecology/ecology_human_settlement.gd")
func mark(id:int,ok:bool,msg:String)->void:check(ok,"BUG%03d "%id+msg)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_STONE","ECO_WOOD","ECO_PLANK","ECO_FIBER","ECO_CORD"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["FIRE","FIRE"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var first:=install(g,"FIRE",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var other:=install(g,"FIRE",p+Vector2i.LEFT,p+Vector2i(-1,1))
	check(not first.is_empty() and not other.is_empty(),"two actual stations")
	if first.is_empty() or other.is_empty():result();return
	check(stand(g,p),"native player at station before resident spawn")
	var uid:String=w.spawn("HUMAN",p+Vector2i(0,3),"FEMALE",false,[],true)
	check(uid!="","real independent resident")
	if uid=="":result();return
	var b:Dictionary=w.animals[uid]
	w.minute=(int(w.minute/1440)+1)*1440+720
	for actor in [a,b]:
		actor.age=2880;actor.stage_age=2880;actor.hunger=0.0;actor.thirst=0.0;actor.energy=100.0;actor.sleep_pressure=0.0;actor.activity="observe"
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.pos(a.cell)==p,"native player remains at station")
	var group_id:String=w.Tribes.create(w,a,b)
	check(group_id!="","actual settlement registry")
	if group_id!="":
		var group:Dictionary=w.tribes[group_id]
		group.human_work={"goal":"ECO_BUILD_BENCH","worker":a.uid,"minute":w.minute,"progress":5,"recipe":"build_bench","cell":a.cell.duplicate(),"duration":25}
		var reassigned:=Settlement.plan(w,group,[b.uid])
		mark(65,not reassigned.is_empty() and reassigned.get("worker")==b.uid and not reassigned.has("progress"),"manual worker cannot indefinitely freeze settlement partial project")
	check(op(g,first,"fuel"),"original station lit")
	var first_end:int=first.building.fuel_until
	w.minute+=20
	check(op(g,other,"fuel"),"later alternative lit")
	# Put resident at the actual same contact location after moving the player away.
	check(stand(g,p+Vector2i(3,2)),"player vacates production tile")
	var moved:=false
	for step in range(10):
		if w.pos(b.cell)==p:break
		w.minute+=5
		if not H.move_to(w,b,p):break
		moved=true
		for i in range(3000):
			if not b.has("rt_walk"):break
			w.Motor.advance_walk(w,b)
	check(moved and w.pos(b.cell)==p,"resident walks and actually reaches both fires")
	b.energy=100.0;b.hunger=0.0;b.thirst=0.0;b.sleep_pressure=0.0;b.activity="observe"
	var inventory=T.bag(w,H.owner(b));inventory.add("ECO_WOOD",4);w.trainers[H.owner(b)].bag=inventory.snapshot()
	var partial:Dictionary={"goal":"ECO_BUILD_SMELTER","worker":b.uid,"minute":w.minute,"progress":10,"recipe":"charcoal","cell":b.cell.duplicate(),"duration":30,"station":first.id,"heat_until":first_end}
	var resumed:=Settlement.resume_native(w,b,partial)
	var retained:bool=resumed and b.human_job.get("station")==first.id and int(b.human_job.get("due",0))==w.minute+20
	if resumed:
		w.minute+=20;H.finish(w,b)
	mark(66,retained and E.counts(w,H.owner(b)).get("ECO_CHARCOAL",0)==2,"partial production resumes its original still-valid station and finishes")
	# The reverse direction uses the resident actually present at the fire.
	check(stand(g,p+Vector2i(1,1)),"player approaches reserved resident fire")
	b.human_job={"recipe":"charcoal","cell":b.cell.duplicate(),"started":w.minute,"due":w.minute+30,"station":first.id,"heat_until":first_end}
	g.native_avatar.publish(g)
	g.queue_gear("craft","charcoal");g.pump_gear()
	check(g.craft_job.is_empty(),"manual request cannot start on resident's reserved station")
	g.cancel_craft();b.human_job={}

	# Independent manual reservation on a fresh site, real scene queue.
	p=site(g)
	check(craft(g,"FIRE"),"paid manual station")
	var manual:=install(g,"FIRE",p,p+Vector2i.DOWN)
	check(not manual.is_empty() and op(g,manual,"fuel"),"manual station lit")
	if not manual.is_empty():
		g.native_avatar.publish(g)
		g.queue_gear("craft","charcoal");g.pump_gear()
		check(g.craft_job.get("station")==manual.id,"actual UI crafting job started")
		var blocked:=H.station_busy(w,b,manual.id)
		g.cancel_craft()
		mark(67,blocked and not H.station_busy(w,b,manual.id),"manual craft reservation visible to residents and clears on cancel")
		g.queue_gear("craft","charcoal");g.pump_gear()
		check(not g.craft_job.is_empty(),"second real manual work")
		g.player_auto_toggle()
		var clean:bool=g.auto_player.enabled and g.craft_job.is_empty() and not H.station_busy(w,b,manual.id)
		if not g.craft_job.is_empty():g.cancel_craft()
		g.queue_gear("craft","charcoal");g.pump_gear()
		mark(68,clean and not g.auto_player.enabled and not g.craft_job.is_empty(),"native manual and auto production have mutually exclusive control")
		g.cancel_craft()

	result()
