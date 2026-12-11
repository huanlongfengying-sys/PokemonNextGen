extends "res://tools/qa_formal_buildings_dec09.gd"
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func site(g)->Vector2i:
	var w=g.ecology;var origin:Vector2i=g.cell
	for radius in range(3,52):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:continue
				var p:=origin+Vector2i(x,y);var ok:=true
				for yy in range(-1,6):
					for xx in range(-1,5):
						var q:=p+Vector2i(xx,yy)
						if w.region_id(q)!=w.region_id(p) or not B.safe_cell(w,q):ok=false;break
					if not ok:break
				if ok:return p
	return Vector2i(-1,-1)
func kit(g,item:String,p:Vector2i,at:Vector2i,assist:bool=false)->bool:
	if not stand(g,at):return false
	var w=g.ecology;g.player_survival.energy=100.0
	var n:int=E.counts(w).get(item,0)
	g.begin_build(item);g.queue_build(p,assist);g.pump_build();g.cancel_build()
	return B.type_of(B.layer_at(w,p,B.layer(item)))==item and int(E.counts(w).get(item,0))==n-1 and is_equal_approx(float(g.player_survival.energy),99.5 if assist else 98.0)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	check(B.texture("roof")!=null and g.PlayerUI.item_icon("ECO_BUILD_ROOF")!=null,"roof donor art and UI icon load")
	var bag=T.bag(w,T.PLAYER)
	# Explicit isolated fixture supplies, not natural collection claims.
	for id in {"ECO_PLANK":100,"ECO_CORD":40,"ECO_WOOD":30,"ECO_STONE":12,"ECO_RAW_METAL":5}:
		bag.add(id,{"ECO_PLANK":100,"ECO_CORD":40,"ECO_WOOD":30,"ECO_STONE":12,"ECO_RAW_METAL":5}[id])
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var recipes={"build_wall":11,"build_door":1,"build_floor":2,"build_fire":1,"build_roof":3}
	for name in recipes:
		var ok:=true
		for i in range(recipes[name]):
			g.player_survival.energy=100.0
			var before:Dictionary=E.counts(w).duplicate();var r:Dictionary=E.RECIPES[name]
			var done:=E.complete(w,g.player_equipment,g.player_survival,name)
			if not done.ok or int(E.counts(w).get(r.out,0))!=int(before.get(r.out,0))+int(r.quantity) or not r["in"].keys().all(func(id):return int(E.counts(w).get(id,0))==int(before.get(id,0))-int(r["in"][id])):ok=false;break
		check(ok,"real material conversion "+name)
	var p:=site(g)
	check(p.x>=0,"clear native surface room site")
	if p.x<0:result();return
	var a:=p+Vector2i(1,1);var b:=p+Vector2i(2,1);var door:=p+Vector2i(1,0)
	check(kit(g,"ECO_BUILD_FLOOR",a,a),"floor can be laid under player")
	check(kit(g,"ECO_BUILD_FLOOR",b,a),"adjacent floor placement")
	var before:Dictionary=E.counts(w).duplicate()
	check(not B.place(w,g.player_survival,"ECO_BUILD_ROOF",b,a) and before==E.counts(w),"unsupported roof rejected with no item debit")
	check(kit(g,"ECO_BUILD_FIRE",b,a),"fire can be placed on actual floor")
	check(B.type_of(B.layer_at(w,b,1))=="ECO_BUILD_FLOOR" and B.type_of(B.layer_at(w,b,2))=="ECO_BUILD_FIRE" and not w.walkable(b),"stacked layers retain collision priority")
	for y in range(3):
		for x in range(4):
			if x in [1,2] and y==1:continue
			var q:=p+Vector2i(x,y)
			var at:=q+(Vector2i.UP if y==0 else Vector2i.DOWN if y==2 else Vector2i.LEFT if x==0 else Vector2i.RIGHT)
			var item:="ECO_BUILD_DOOR" if q==door else "ECO_BUILD_WALL"
			check(kit(g,item,q,at),"placed boundary "+str(q))
	check(not B.indoor(w,a),"walls alone do not make a roofed room")
	check(kit(g,"ECO_BUILD_ROOF",a,a),"roof supported by walls and placed above player")
	check(not B.indoor(w,a),"partial roof is not sealed")
	check(kit(g,"ECO_BUILD_ROOF",b,a),"roof over solid furniture")
	check(B.indoor(w,a) and B.indoor(w,b) and B.rooms(w).get(a)==B.rooms(w).get(b),"fully covered closed room recognized")
	check(w.walkable(a) and not w.walkable(b) and w.ground_path.is_point_solid(b),"roof does not replace floor or furniture collisions")
	var d:Dictionary=B.layer_at(w,door,2);var f:Dictionary=B.layer_at(w,b,2)
	check(menu(g,d,"resource_build_door") and not B.indoor(w,a),"opening actual door invalidates enclosure")
	check(menu(g,d,"resource_build_door") and B.indoor(w,a),"closing door recomputes enclosure")
	var outside:float=w.Climate.air_temperature(w)
	var cold:float=B.local_temperature(w,a,outside)
	check(is_equal_approx(cold,lerpf(outside,float(w.Climate.daily(w).temperature),0.65)),"room insulation uses actual regional climate")
	check(menu(g,f,"resource_build_fuel"),"fire lit by actual resource menu")
	var warm:float=B.local_temperature(w,a,outside)
	check(warm>cold and is_equal_approx(warm-cold,1.5),"finite lit fire actually warms indoor cell")
	var stamp:Dictionary=B.rooms(w)
	check(is_same(stamp,B.rooms(w)),"room topology reused without another scan")
	check(g.ecology_view.plants.has(B.layer_at(w,a,0).id) and g.ecology_view.plants[B.layer_at(w,a,0).id].get_parent().z_index==4,"roof native render layer")
	await capture("room_inside_dec09")
	check(stand(g,p+Vector2i(1,-1)),"outside view position")
	await capture("room_outside_dec09")
	var region_snapshot:Dictionary=w.snapshot()
	var ledger=Macro.Ledger.new(region_snapshot,g.region_active)
	check(B.indoor(ledger,a) and not ledger.walkable(b) and is_equal_approx(B.local_temperature(ledger,a,outside),warm),"remote cohort ledger preserves layered collision and temperature")
	# Synthetic ownership fixture: bind an actual native spawned actor; no fake species.
	var target:=p+Vector2i(2,3);var human:=p+Vector2i(1,3);var helper_at:=p+Vector2i(3,3)
	check(stand(g,human),"helper test stand")
	before=E.counts(w).duplicate()
	check(not B.place(w,g.player_survival,"ECO_BUILD_WALL",target,human,true) and before==E.counts(w),"helper request without worker does not spend")
	var uid:String=w.spawn("RATTATA",helper_at,"MALE")
	check(uid!="","actual native assistant spawn")
	if uid=="" :result();return
	var helper:Dictionary=w.animals[uid]
	T.bind(w,helper,T.PLAYER,"POKEBALL",false)
	helper.energy=100.0;helper.hunger=0.0;helper.thirst=0.0
	check(B.worker_ready(w,helper,target,human),"assistant is present, owned, mobile, equipped with suitable anatomy")
	check(kit(g,"ECO_BUILD_WALL",target,human,true) and is_equal_approx(float(helper.energy),96.0),"Shift assisted real construction pays both ledgers")
	var wr:Dictionary=B.layer_at(w,target,2);var hp:int=wr.building.hp
	check(menu(g,wr,"resource_build_team_demolish") and wr.building.hp<hp and is_equal_approx(float(helper.energy),88.0),"actual team demolish spends helper stamina and damages wall")
	# A single wild rodent uses the existing physical environment work owner.
	var wild_at:=p+Vector2i(4,5);var wild_target:=p+Vector2i(4,4)
	check(kit(g,"ECO_BUILD_WALL",wild_target,p+Vector2i(3,4)),"standalone wall for wild gnaw")
	check(kit(g,"ECO_BUILD_ROOF",wild_target,p+Vector2i(3,4)),"roof on actual supporting wall")
	check(stand(g,p+Vector2i(0,4)),"player clears native spawn exclusion radius")
	var uid2:String=w.spawn("RATTATA",wild_at,"MALE")
	check(uid2!="","wild native rodent spawned")
	if uid2!="" and not B.layer_at(w,wild_target,2).is_empty():
		var rodent:Dictionary=w.animals[uid2]
		rodent.energy=100.0;rodent.hunger=0.0;rodent.thirst=0.0;rodent.activity="rest"
		var wall:Dictionary=B.layer_at(w,wild_target,2);hp=int(wall.building.hp)
		check(w.Entities.work(w,rodent,wall,"gnaw") and wall.building.hp==hp-2 and is_equal_approx(float(rodent.energy),99.5),"native environment work damages wall, no fake attack")
		check(not w.Entities.work(w,rodent,wall,"gnaw"),"same active nibble cannot double debit")
		# Controlled near-failure durability; last strike must actually remove
		# the support and collapse the dependent roof.
		wall.building.hp=2;rodent.activity="rest"
		check(w.Entities.work(w,rodent,wall,"gnaw") and B.layer_at(w,wild_target,2).is_empty() and B.layer_at(w,wild_target,0).is_empty() and w.walkable(wild_target),"actual destruction clears collisions and unsupported roof")
	# Rebuild and save with layered room, lit fire, helper actor.
	var snap:Dictionary=g.snapshot()
	var copy=clone(w)
	check(copy!=null and B.indoor(copy,a) and B.type_of(B.layer_at(copy,b,1))=="ECO_BUILD_FLOOR" and B.type_of(B.layer_at(copy,b,2))=="ECO_BUILD_FIRE" and B.type_of(B.layer_at(copy,b,0))=="ECO_BUILD_ROOF","native save roundtrip preserves three distinct layers")
	check(g.apply_snapshot(snap) and B.indoor(g.ecology,a) and B.lit(g.ecology,B.layer_at(g.ecology,b,2)),"formal save roundtrip retains roof room and finite heat")
	root.remove_child(g);g.free();result()
