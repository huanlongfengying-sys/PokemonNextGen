extends "res://tools/qa_components24_dec10.gd"
func mark(id:int,ok:bool,msg:String)->void:
	check(ok,"BUG%03d "%id+msg)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CORD","ECO_FIBER","ECO_WOOD","ECO_CHARCOAL","ECO_CANTEEN_FULL","ECO_QUARTZ","ECO_CLOTH","ECO_HONEY","ORANBERRY"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var needs:=B.S.fresh();needs.thirst=40
	var before:Dictionary=E.counts(w).duplicate()
	mark(1,not E.use_item(w,needs,"ECO_HONEY") and E.counts(w)==before,"zero-effect item cannot be consumed")
	needs=B.S.fresh();needs.hp=0;needs.activity="sleep";needs.hunger=5;needs.thirst=5
	B.S.tick(needs,60)
	mark(2,needs.hp==0 and not B.S.eat(w,needs,"ORANBERRY"),"dead legacy physiology cannot revive or eat")
	needs=B.S.fresh();needs.energy=50
	var prior:=needs.duplicate(true)
	mark(3,not B.S.spend(needs,-10) and needs==prior,"negative expenditure cannot generate energy")
	var box:=NextGenPokemonBag.new(w.individual.catalog);box.add("ECO_WOOD",5)
	mark(4,not box.exchange({"ECO_WOOD":1.5},{"ECO_STONE":1}) and box.quantity("ECO_WOOD")==5,"fractional conversion rejected atomically")
	mark(5,not box.can_add("ECO_WOOD",9223372036854775807),"integer overflow cannot bypass capacity")
	mark(6,is_equal_approx(E.defend(w,g.player_equipment,0.25),0.25),"damage reduction cannot amplify tiny injury")
	var p:=site(g)
	check(stand(g,p+Vector2i.RIGHT),"moving pressure fixture")
	var a:Dictionary=g.native_avatar.body(g)
	a.rt_position=[float(p.x*32),float(p.y*32)]
	mark(7,B.measure(w,p,"pressure")>=30.0 and B.measure(w,p+Vector2i.RIGHT,"pressure")<30.0,"pressure reads physical position not stale logical cell")
	a.erase("rt_position")
	var wet:=Vector2i(-1,-1)
	for value in w.water_cells.values():
		var q:Vector2i=w.pos(value)
		if w.DIRS.all(func(d):return w.water_cells.has(w.key(q+d))):
			wet=q;break
	check(wet.x>=0,"soil-free water site")
	if wet.x>=0:mark(8,is_nan(B.measure(w,wet,"moisture")),"no soil is missing reading, not saturated")
	for k in ["GENERATOR","GENERATOR","GENERATOR","GENERATOR","SENSOR","SIGNAL_LAMP","TIMER","COUNTER","HEATER","FAN","EVAPORATOR","EVAPORATOR","CONDENSER","FILTER"]:
		check(craft(g,k),"paid "+k)
	p=site(g)
	var sensor:=install(g,"SENSOR",p,p+Vector2i.DOWN)
	var lamp:=install(g,"SIGNAL_LAMP",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var gen:=install(g,"GENERATOR",p+Vector2i.UP,p+Vector2i(1,-1))
	if [sensor,lamp,gen].any(func(r):return r.is_empty()):check(false,"signal setup")
	else:
		w.minute=(int(w.minute/1440)+1)*1440
		check(stand(g,p+Vector2i(1,-1)) and op(g,gen,"fuel"),"paid dark circuit")
		mark(9,not B.visual_lit(w,gen),"generator is not a campfire light")
		w.minute+=60;B.power_hourly(w)
		check(w.Climate.light(w)<0.1 and B.power_active(w,sensor),"powered night sensor")
		mark(10,not B.visual_lit(w,lamp),"unasserted indicator cannot self-trigger bright sensor")
	p=site(g)
	var timer:=install(g,"TIMER",p,p+Vector2i.DOWN)
	var counter:=install(g,"COUNTER",p+Vector2i.RIGHT,p+Vector2i(1,1))
	gen=install(g,"GENERATOR",p+Vector2i.UP,p+Vector2i(1,-1))
	if [timer,counter,gen].any(func(r):return r.is_empty()):check(false,"timer setup")
	else:
		check(stand(g,p+Vector2i(1,-1)) and op(g,gen,"fuel"),"paid clock circuit")
		w.minute+=60;B.power_hourly(w)
		w.minute+=60;B.power_hourly(w)
		mark(11,counter.building.count==2,"hourly timer emits consecutive distinct pulses")
	p=site(g)
	var heater:=install(g,"HEATER",p,p+Vector2i.DOWN)
	var fan:=install(g,"FAN",p+Vector2i.RIGHT,p+Vector2i(1,1))
	gen=install(g,"GENERATOR",p+Vector2i.UP,p+Vector2i(1,-1))
	if [heater,fan,gen].any(func(r):return r.is_empty()):check(false,"heat setup")
	else:
		check(stand(g,p+Vector2i(1,-1)) and op(g,gen,"fuel"),"paid heat circuit")
		w.minute+=60;B.power_hourly(w)
		check(B.power_active(w,heater) and B.power_active(w,fan),"both thermal consumers active")
		B.rooms(w)
		var rows:Array=w.get_meta("building_heat_sites")[p]
		var first:float=B.local_temperature(w,p,19.0)
		rows.reverse()
		var second:float=B.local_temperature(w,p,19.0)
		rows.reverse()
		mark(12,is_equal_approx(first,second) and is_equal_approx(first,24.0),"thermal result independent of cache order")
	p=site(g)
	var evap:=install(g,"EVAPORATOR",p,p+Vector2i.DOWN)
	if evap.is_empty():check(false,"evaporator setup")
	else:
		check(stand(g,p+Vector2i.DOWN),"evaporator access")
		for i in range(4):check(op(g,evap,"water_store"),"paid liquid")
		check(op(g,evap,"fuel"),"paid evaporation fuel")
		for i in range(3):w.minute+=60;B.process_hourly(w)
		mark(13,evap.building.vapor==12 and evap.building.water==8,"final paid combustion hour included")
	p=site(g)
	var ep:=p;var cp:=p+Vector2i.RIGHT
	if B.id_at(ep)>B.id_at(cp):ep=cp;cp=p
	var ev:=install(g,"EVAPORATOR",ep,ep+Vector2i.DOWN)
	var cond:=install(g,"CONDENSER",cp,cp+Vector2i.DOWN)
	gen=install(g,"GENERATOR",cp+Vector2i.UP,cp+Vector2i(1,-1))
	if [ev,cond,gen].any(func(r):return r.is_empty()):check(false,"phase setup")
	else:
		check(stand(g,ep+Vector2i.DOWN) and op(g,ev,"water_store") and op(g,ev,"fuel"),"fund phase input")
		check(stand(g,cp+Vector2i(1,-1)) and op(g,gen,"fuel"),"fund phase condenser")
		w.minute+=60;B.power_hourly(w);B.process_hourly(w)
		mark(14,ev.building.vapor==4 and cond.building.water==0,"condensation consumes start-of-phase vapor only")
		w.minute+=60;B.power_hourly(w);B.process_hourly(w)
		check(cond.building.water==4 and ev.building.vapor+ev.building.water+cond.building.water==5,"next phase conserves water")
	check(clone(w)!=null,"canonical restore before isolated filter input")
	var filter:Dictionary={};var water:=Vector2i(-1,-1)
	if int(E.counts(w).get("ECO_BUILD_FILTER",0))<1:check(false,"missing filter fixture");result();return
	for value in w.water_cells.values():
		var q:Vector2i=w.pos(value)
		if w.region_id(q)!=g.map_id or not w.Entities.liquid_at(w,q):continue
		for d in w.DIRS:
			var shore:Vector2i=q+d
			if not B.safe_cell(w,shore,"ECO_BUILD_FILTER"):continue
			for dd in w.DIRS:
				var st:Vector2i=shore+dd
				if not stand(g,st):continue
				filter=install(g,"FILTER",shore,st)
				if not filter.is_empty():water=q;break
			if not filter.is_empty():break
		if not filter.is_empty():break
	check(not filter.is_empty(),"real filter shore")
	if not filter.is_empty():
		# Isolated residual-channel test, not a natural pollution source claim.
		var old:Dictionary=w.ambient_energy.duplicate(true);var stamp:int=w.ambient_minute;var totals:Dictionary=w.totals.duplicate(true)
		w.ambient_energy={};w.ambient_minute=-1
		w.AmbientTransport.absorb(w,{"kind":"contaminate_water","energy":10,"cell":w.xy(water)})
		check(op(g,filter,"filter"),"paid final filter")
		mark(15,w.ambient_energy.is_empty() and w.ambient_minute==-1,"filter clearing last solute clears canonical stamp")
		w.ambient_energy=old;w.ambient_minute=stamp;w.totals=totals
	result()
