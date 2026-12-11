extends "res://tools/qa_bug100_batch15_dec10.gd"
const Archive=preload("res://runtime/ecology/ecology_live_archive.gd")
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_STONE","ECO_PLANK","ECO_CORD"]:bag.add(id,60)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var p:=site(g)
	var healed:=exact(w,"RATTATA",p)
	check(not healed.is_empty(),"actual wild resident")
	if not healed.is_empty():
		w.set_meta("local_cohort_policy",false)
		healed.activity="rest";healed.target="";healed.hunger=5.0;healed.thirst=5.0;healed.energy=100.0;healed.cleanliness=100.0;healed.social=80.0;healed.stress=0.0
		var eligible:bool=Archive.can_archive(w,healed)
		check(eligible,"healthy resident can archive initially")
		w.Injury.receive(w,healed,1,{"trauma":true})
		check(not Archive.can_archive(w,healed),"active injury keeps detailed actor")
		for i in range(100):
			w.minute+=5;w.Injury.tick(w,healed);w.Vitals.recover(w,healed)
			if w.Injury.FIELDS.all(func(k):return float(healed.get(k,0.0))==0.0):break
		check(w.Injury.FIELDS.all(func(k):return float(healed.get(k,0.0))==0.0),"actual wound healed")
		mark(90,eligible and Archive.can_archive(w,healed),"healed resident returns to low-cost archive")
	p=site(g)
	var attacker:=actor(w,p,30,"TACKLE")
	var pupa:=exact(w,"METAPOD",p+Vector2i.RIGHT*2)
	check(not attacker.is_empty() and not pupa.is_empty() and not w.Profiles.mobile(pupa),"native stationary target")
	if not attacker.is_empty() and not pupa.is_empty():
		check(w.Rampage.toggle(w,attacker.uid,true),"explicit rampage enabled")
		var started:bool=w.Rampage.begin(w,attacker,pupa)
		mark(91,started,"stationary body can be targeted by explicit rampage")
		if started:
			var initial:int=pupa.hp
			for i in range(900):
				w.advance_realtime(w.Motor.DT)
				if pupa.hp<initial or w.duel_of(attacker.uid)=="":break
			check(pupa.hp<initial and w.recent_events("hit").any(func(e):return e.uid==pupa.uid and e.data.attacker==attacker.uid),"actual paid damage to stationary target")
		w.Rampage.toggle(w,attacker.uid,false)
	check(craft(g,"BRIDGE"),"paid bridge recipe")
	var water:=Vector2i(-1,-1);var bank:=Vector2i(-1,-1)
	for cell in w.water_cells.values():
		var q:Vector2i=w.pos(cell)
		if not B.safe_cell(w,q,"ECO_BUILD_BRIDGE"):continue
		for d in w.DIRS:
			if w.walkable(q+d) and stand(g,q+d):water=q;bank=q+d;break
		if water.x>=0:break
	check(water.x>=0,"real shallow bridge site")
	if water.x>=0:
		var bridge:=install(g,"BRIDGE",water,bank)
		check(not bridge.is_empty() and stand(g,water),"actual actor stands on bridge")
		if not bridge.is_empty() and w.pos(a.cell)==water:
			w.minute=ceili(float(w.minute)/1440.0)*1440+720
			var air:float=B.local_temperature(w,water,w.Climate.air_temperature(w))
			var temperature:float=w.Entities.Thermal.ambient(w,a)
			print("BRIDGE_TEMP ",air," ",temperature)
			mark(92,is_equal_approx(air,temperature),"bridge standing body experiences air rather than river water")
	w=Session.create_at_epoch("0,6",0)
	var c:Dictionary={}
	for cave in w.caves.values():
		w.Caves.seep(w,cave);w.Caves.river_flow(w,cave)
		if cave.has("river") and cave.river.stock>0:c=cave;break
	check(not c.is_empty(),"real connected cave river")
	if not c.is_empty():
		var src:Dictionary=w.resources[c.river.source]
		var cells:Array=src.environment.basin_cells
		check(cells.size()>1,"multi-cell natural water source")
		if cells.size()>1:
			w.minute=60
			var key:String=cells[-1]
			src.environment.frozen={key:w.minute+65}
			var open:bool=cells.any(func(k):return k!=key and w.Entities.liquid_at(w,w.Caves.point(k)))
			check(open,"one frozen cell and other liquid cells")
			var before:int=c.river.stock
			w.Caves.river_flow(w,c)
			mark(93,open and int(c.river.last_in)>0 and int(c.river.stock)==before+int(c.river.last_in)-int(c.river.last_out),"partial frozen basin does not stop entire cave river")
	result()
