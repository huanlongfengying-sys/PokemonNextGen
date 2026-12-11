extends "res://tools/qa_building_components_dec10.gd"
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const DEVICES=["GENERATOR","BATTERY","WIRE","SWITCH","SENSOR","ACTUATOR","MOTOR","HEATER","COOLER","FAN","PUMP"]
func make(g,id:String)->bool:
	g.player_survival.energy=100.0
	return E.complete(g.ecology,g.player_equipment,g.player_survival,id).ok
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_STONE","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_QUARTZ","ECO_CORD","ECO_CHARCOAL"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in DEVICES:
		var id:String="ECO_BUILD_"+str(k)
		check(B.TYPES.has(id) and B.texture(B.TYPES[id].art)!=null and g.PlayerUI.item_icon(id)!=null,"art "+str(k))
		check(make(g,"build_"+str(k).to_lower()),"paid "+str(k))
	var p:=site(g)
	check(p.x>=0,"clear power site")
	if p.x<0:result();return
	var generator:=install(g,"GENERATOR",p,p+Vector2i.DOWN)
	var battery:=install(g,"BATTERY",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var wire:=install(g,"WIRE",p+Vector2i(2,0),p+Vector2i(2,1))
	var switch:=install(g,"SWITCH",p+Vector2i(3,0),p+Vector2i(3,1))
	var heater:=install(g,"HEATER",p+Vector2i(4,0),p+Vector2i(4,1))
	var sensor:=install(g,"SENSOR",p+Vector2i(4,1),p+Vector2i(4,2))
	check([generator,battery,wire,switch,heater,sensor].all(func(r):return not r.is_empty()),"physical six-node power grid")
	if [generator,battery,wire,switch,heater,sensor].any(func(r):return r.is_empty()):result();return
	var start:int=w.minute
	check(not B.power_active(w,heater) and battery.building.charge==0,"no free starting electricity")
	check(stand(g,p+Vector2i.DOWN),"stand generator")
	var fuel:int=E.counts(w).get("ECO_CHARCOAL",0)
	check(B.operate(w,g.player_survival,generator,g.cell,"fuel") and E.counts(w).get("ECO_CHARCOAL",0)==fuel-2,"finite generator fuel")
	# Isolated hour-boundary fixtures exercise the same settlement entry
	# as native and dormant clocks. No production clock or save is touched.
	w.minute=start+60
	var snap:Dictionary=w.snapshot()
	var remote:=Macro.Ledger.new(snap,Macro.Atlas.ANCHOR)
	remote.minute=w.minute
	B.power_hourly(remote);B.power_hourly(w)
	check(B.power_active(w,heater) and B.power_active(w,sensor) and battery.building.charge==15,"24 generated, 9 consumed, 15 stored")
	check(snap.resources[battery.id].building.charge==battery.building.charge and snap.resources[heater.id].building.powered_until==heater.building.powered_until,"dormant grid exact parity")
	B.power_hourly(w)
	check(battery.building.charge==15,"same timestamp cannot duplicate power")
	check(B.local_temperature(w,p+Vector2i(4,0),20.0)>25.0,"powered heater changes local temperature")
	check(stand(g,p+Vector2i(4,2)) and menu(g,sensor,"resource_build_inspect_facility"),"powered sensor menu")
	check(stand(g,p+Vector2i(3,1)) and B.operate(w,g.player_survival,switch,g.cell,"power_toggle") and not B.power_active(w,heater),"disconnect immediate")
	w.minute=start+120;B.power_hourly(w)
	check(not B.power_active(w,heater) and not B.power_active(w,sensor) and battery.building.charge==39,"isolated load cannot draw battery")
	check(B.operate(w,g.player_survival,switch,g.cell,"power_toggle"),"reconnect")
	check(stand(g,p+Vector2i.DOWN) and B.operate(w,g.player_survival,generator,g.cell,"extinguish"),"generator fuel cutoff")
	w.minute=start+180;B.power_hourly(w)
	check(B.power_active(w,heater) and battery.building.charge==30,"battery-only consumption conserved")
	var q:=site(g)
	check(q.x>=0,"second clear site")
	if q.x>=0:
		var motor:=install(g,"MOTOR",q,q+Vector2i.DOWN)
		var cooler:=install(g,"COOLER",q+Vector2i.RIGHT,q+Vector2i(1,1))
		var fan:=install(g,"FAN",q+Vector2i(2,0),q+Vector2i(2,1))
		var actuator:=install(g,"ACTUATOR",q+Vector2i(3,0),q+Vector2i(3,1))
		check([motor,cooler,fan,actuator].all(func(r):return not r.is_empty()),"four additional electric devices placed")
		check(not B.power_active(w,cooler) and not B.power_active(w,motor) and not B.power_active(w,fan) and not B.power_active(w,actuator),"isolated devices inactive")
		check(B.power_active(w,heater),"independent grid remains powered after construction")
		check(make(g,"build_generator") and make(g,"build_sensor") and make(g,"build_door"),"second grid components paid")
		var other:=install(g,"GENERATOR",q+Vector2i(0,1),q+Vector2i(0,2))
		var eyes:=install(g,"SENSOR",q+Vector2i(3,1),q+Vector2i(3,2))
		var gate:=install(g,"DOOR",q+Vector2i(4,0),q+Vector2i(4,1))
		check(not other.is_empty() and not eyes.is_empty() and not gate.is_empty(),"second grid sensor actuator and door placed")
		if not other.is_empty() and not eyes.is_empty() and not gate.is_empty():
			for day in range(30):
				w.minute=day*1440+660
				if w.Climate.light(w,w.minute+60)>=0.45:break
			check(stand(g,q+Vector2i(0,2)) and B.operate(w,g.player_survival,other,g.cell,"fuel"),"second generator fueled")
			w.minute+=60;B.power_hourly(w)
			check(B.power_active(w,cooler) and B.power_active(w,fan) and B.power_active(w,motor),"additional loads actually powered")
			check(B.local_temperature(w,q+Vector2i.RIGHT,30.0)<25.0,"powered cooler reduces local heat")
			check(B.local_temperature(w,q+Vector2i(2,0),30.0)<28.0,"powered fan cools local environment")
			check(gate.building.open and w.walkable(q+Vector2i(4,0)),"sensor actuator opens physical door")
	var pump:Dictionary={};var source:Dictionary={};var drive:Dictionary={}
	check(make(g,"build_generator"),"pump generator crafted")
	for id in w.resource_kind_index.get("spring",[]):
		var spring:Dictionary=w.resources[id]
		if int(spring.stock)<=0:continue
		for d in w.DIRS:
			var at:Vector2i=w.pos(spring.cell)+d
			if not B.safe_cell(w,at,"ECO_BUILD_PUMP"):continue
			for dd in w.DIRS:
				var gp:Vector2i=at+dd
				if gp==w.pos(spring.cell) or not B.safe_cell(w,gp,"ECO_BUILD_GENERATOR"):continue
				for ddd in w.DIRS:
					var s:Vector2i=gp+ddd
					if s==at or not stand(g,s):continue
					drive=install(g,"GENERATOR",gp,s)
					if not drive.is_empty():break
				if not drive.is_empty():break
			if drive.is_empty():continue
			for dd in w.DIRS:
				var s:Vector2i=at+dd
				if not stand(g,s):continue
				pump=install(g,"PUMP",at,s)
				if not pump.is_empty():source=spring;break
			break
		if not drive.is_empty():break
	check(not pump.is_empty() and not drive.is_empty(),"electric pump and generator placed by real spring")
	if not pump.is_empty():
		var before:int=source.stock
		B.facility_hourly(w)
		check(source.stock==before and pump.building.water==0,"unpowered pump cannot draw")
		for d in w.DIRS:
			if stand(g,w.pos(drive.cell)+d):break
		check(B.operate(w,g.player_survival,drive,g.cell,"fuel"),"pump generator fueled")
		w.minute+=60;B.facility_hourly(w)
		var amount:=mini(12,before)
		check(pump.building.water==amount and source.stock==before-amount,"powered pump conserves spring stock")
	await capture_day(g,"power_dec10")
	check(clone(w)!=null,"canonical power save restore")
	root.remove_child(g);g.free();result()

