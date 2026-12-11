extends "res://tools/qa_components24_dec10.gd"
const H=preload("res://runtime/ecology/ecology_human_npc.gd")
const R=preload("res://runtime/ecology/ecology_reproduction.gd")
func mark(id:int,ok:bool,msg:String)->void:check(ok,"BUG%03d "%id+msg)
func exact(w,sp:String,p:Vector2i,gender:String="MALE")->Dictionary:
	var uid:String=w.spawn(sp,p,gender,false,[],true)
	return w.animals.get(uid,{})
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var bag=T.bag(w,T.PLAYER)
	for item in ["ECO_STONE","ECO_WOOD","ECO_PLANK","ECO_RAW_METAL","ECO_CORD","POKEBALL"]:bag.add(item,30)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var p:=site(g)
	check(stand(g,p),"native player at real site")
	var b:=exact(w,"HUMAN",p+Vector2i.RIGHT)
	check(not b.is_empty(),"independent trainer body")
	if not b.is_empty():
		var who:=H.owner(b)
		var here:Vector2i=w.pos(b.cell)
		check(T.contact(w,who,here,a,5),"native contact with player")
		mark(69,T.capture_reason(w,who,here,a)!="" and not T.eligible(w,who,here,a),"native player avatar cannot enter invalid custody")
	var target:=exact(w,"RATTATA",p+Vector2i.DOWN*2)
	check(not target.is_empty(),"native capture target")
	if not target.is_empty():
		var token:Dictionary=T.begin_throw(w,T.PLAYER,g.cell,target.uid,"POKEBALL")
		check(token.get("ok",false),"real paid ball token")
		if token.get("ok",false):
			var alias:=token.duplicate(true)
			var one:Dictionary=T.settle_throw(w,token,false)
			var count:int=w.recent_events("trainer_ball_thrown").size()
			var two:Dictionary=T.settle_throw(w,alias,false)
			mark(70,one.ok and not two.ok and w.recent_events("trainer_ball_thrown").size()==count,"copied paid token cannot settle twice")
	p=site(g)
	var mineral:=exact(w,"GEODUDE",p)
	var corpse:=exact(w,"GEODUDE",p+Vector2i.RIGHT)
	check(not mineral.is_empty() and not corpse.is_empty(),"real mineral eater and donor")
	if not mineral.is_empty() and not corpse.is_empty():
		w.die(corpse,"age")
		check(w.Meat.material_stock(corpse)>2,"real finite inorganic corpse")
		var before:int=corpse.body_remains.stock_g
		mineral.hunger=80.0
		var copy:=corpse.duplicate(true)
		var ok:bool=w.Meat.material_debit(w,mineral,copy,1)
		mark(71,not ok and mineral.hunger==80.0 and corpse.body_remains.stock_g==before,"stale copied corpse cannot feed real miner without debit")
		mineral.hunger=0.0
		ok=w.Meat.material_debit(w,mineral,corpse,1)
		mark(72,not ok and corpse.body_remains.stock_g==before,"sated mineral eater must not destroy finite material")
		mineral.hunger=80.0
		var ghost:=mineral.duplicate(true)
		ok=w.Meat.material_debit(w,ghost,corpse,1)
		check(not ok and corpse.body_remains.stock_g==before,"copied eater cannot debit real body either")
		mineral.hunger=80.0
		check(w.Meat.material_debit(w,mineral,corpse,1) and corpse.body_remains.stock_g==before-100 and mineral.hunger<80.0,"legitimate mineral transaction")
	p=site(g)
	var hunter:=exact(w,"PIDGEY",p)
	var mom:=exact(w,"CATERPIE",p+Vector2i(2,0),"FEMALE")
	var dad:=exact(w,"CATERPIE",p+Vector2i(3,0))
	check(not hunter.is_empty() and not mom.is_empty() and not dad.is_empty(),"native hunter and egg parents")
	if not [hunter,mom,dad].any(func(x):return x.is_empty()):
		var uid:String=w.spawn("CATERPIE",p+Vector2i.RIGHT,"FEMALE",true,[mom.uid,dad.uid],true)
		check(uid!="","native fertilized egg")
		if uid!="":
			var egg:Dictionary=w.animals[uid];hunter.hunger=85.0;hunter.energy=100.0
			var copy:=hunter.duplicate(true)
			mark(73,not w.Meat.consume_egg(w,copy,egg) and egg.alive and hunter.hunger==85.0,"stale predator cannot consume canonical egg")
			if egg.alive:check(w.Meat.consume_egg(w,hunter,egg) and not egg.alive and hunter.hunger<85.0,"legitimate egg intake")
	p=site(g)
	var ditto:=exact(w,"DITTO",p,"GENDERLESS")
	var male:=exact(w,"RATTATA",p+Vector2i.RIGHT)
	check(not ditto.is_empty() and not male.is_empty(),"native Ditto and male breeding pair")
	if not ditto.is_empty() and not male.is_empty():
		for actor in [ditto,male]:
			actor.hunger=0.0;actor.thirst=0.0;actor.energy=100.0
		mark(74,is_equal_approx(R.probability(ditto,male),R.probability(male,ditto)),"Ditto conception independent of parent argument order")
		R.finish(w,male,ditto,2)
		var first_cost:float=male.energy
		var ditto_cost:float=ditto.energy
		for actor in [ditto,male]:
			actor.hunger=0.0;actor.thirst=0.0;actor.energy=100.0
		R.finish(w,ditto,male,2)
		mark(75,male.energy==first_cost and ditto.energy==ditto_cost,"clutch costs independent of argument order")
	result()
