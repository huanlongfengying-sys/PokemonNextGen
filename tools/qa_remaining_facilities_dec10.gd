extends "res://tools/qa_building_components_dec10.gd"
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const NEW_TYPES=["RAILING","HATCH","CELLAR","DRAWBRIDGE","RETAINING_WALL","SLUICE","AWNING","VENT","CHIMNEY","BATH","TOILET","CLOTH_RACK","TRASH_BIN","FRIDGE","PLANTER","ANIMAL_SHED","NEST_BOX","PERCH","CLIMB_FRAME","HIVE_BOX","FERMENTER","FILTER"]
func make(g,id:String)->bool:
	g.player_survival.energy=100.0
	var before:Dictionary=E.counts(g.ecology).duplicate()
	var r:Dictionary=E.RECIPES[id]
	return E.complete(g.ecology,g.player_equipment,g.player_survival,id).ok and int(E.counts(g.ecology).get(r.out,0))==int(before.get(r.out,0))+int(r.quantity) and r["in"].keys().all(func(k):return int(E.counts(g.ecology).get(k,0))==int(before.get(k,0))-int(r["in"][k]))
func adjacent_install(g,k:String,target:Vector2i)->Dictionary:
	var w=g.ecology
	for d in w.DIRS:
		if stand(g,target+d):
			var r:=install(g,k,target,target+d)
			if not r.is_empty():return r
	return {}
func near_kind(g,k:String,kind:String,radius:int=1)->Dictionary:
	var w=g.ecology
	for id in w.resource_kind_index.get(kind,[]):
		var source:Dictionary=w.resources[id]
		if source.stock<=0:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(source.cell)+d*radius
			if not B.safe_cell(w,q,"ECO_BUILD_"+k):continue
			var r:=adjacent_install(g,k,q)
			if not r.is_empty():return {"r":r,"source":source}
	return {}
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_STONE","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_QUARTZ","ECO_CORD","ECO_CHARCOAL","ECO_CLOTH","ECO_FIBER","ECO_SOIL","ECO_CLAY","ECO_CANTEEN_FULL","ORANBERRY","PECHABERRY"]:bag.add(id,150)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in NEW_TYPES:
		var id:String="ECO_BUILD_"+str(k)
		check(B.TYPES.has(id) and B.texture(B.TYPES[id].art)!=null and g.PlayerUI.item_icon(id)!=null,"art "+str(k))
		check(make(g,"build_"+str(k).to_lower()),"paid "+str(k))
	var p:=site(g)
	check(p.x>=0,"first clear site")
	if p.x<0:result();return
	var rail:=install(g,"RAILING",p,p+Vector2i.DOWN)
	check(not rail.is_empty() and not w.walkable(p),"railing blocks physical bodies")
	var wall:=install(g,"RETAINING_WALL",p+Vector2i.RIGHT,p+Vector2i(1,1))
	check(not wall.is_empty() and B.supporting_wall(w,p+Vector2i.RIGHT),"retaining wall supports structure")
	var soil:Dictionary=w.Entities.soil_at(w,p+Vector2i(1,1))
	soil.disturbed=10;w.Entities.soil_hourly_one(w,w.key(p+Vector2i(1,1)))
	check(soil.disturbed==8,"retaining wall stabilizes actual soil")
	var shade:=install(g,"AWNING",p+Vector2i(1,1),p+Vector2i(1,1))
	check(not shade.is_empty() and B.daylight_factor(w,p+Vector2i(1,1))==0.35 and not B.indoor(w,p+Vector2i(1,1)),"awning shades without sealing room")
	var vent:=install(g,"VENT",p+Vector2i(2,0),p+Vector2i(2,1))
	var chimney:=install(g,"CHIMNEY",p+Vector2i(2,1),p+Vector2i(2,1))
	check(not vent.is_empty() and B.boundary(w,p+Vector2i(2,0)) and not chimney.is_empty() and B.roof_cover(B.type_of(chimney)),"vent and chimney structural support")
	var q:=site(g)
	check(q.x>=0,"second clear site")
	if q.x<0:result();return
	var bath:=install(g,"BATH",q,q+Vector2i.DOWN)
	var toilet:=install(g,"TOILET",q+Vector2i.RIGHT,q+Vector2i(1,1))
	var rack:=install(g,"CLOTH_RACK",q+Vector2i(2,0),q+Vector2i(2,1))
	var bin:=install(g,"TRASH_BIN",q+Vector2i(3,0),q+Vector2i(3,1))
	var ferment:=install(g,"FERMENTER",q+Vector2i(0,2),q+Vector2i(0,1))
	check([bath,toilet,rack,bin,ferment].all(func(r):return not r.is_empty()),"life facility placements")
	if [bath,toilet,rack,bin,ferment].any(func(r):return r.is_empty()):result();return
	check(make(g,"ferment_fruit"),"finite fermentation recipe")
	check(stand(g,q+Vector2i(2,1)) and B.transfer(w,rack,g.cell,"ECO_CLOTH",2,true) and not B.transfer(w,rack,g.cell,"ECO_STONE",1,true),"textile storage restriction")
	check(stand(g,q+Vector2i.DOWN) and B.operate(w,g.player_survival,bath,g.cell,"water_store") and B.operate(w,g.player_survival,bath,g.cell,"water_store"),"hygiene water funded")
	var a:Dictionary=g.native_avatar.body(g)
	a.cleanliness=20.0
	check(B.operate(w,g.player_survival,bath,g.cell,"bathe") and a.cleanliness==60.0 and B.network_water(w,bath)==5,"bath consumes water and cleans body")
	w.Waste.intake(w,a,"seed",4.0)
	var residue:int=a.get("digestive_residue",0)
	check(residue>0 and stand(g,q+Vector2i(1,1)) and B.operate(w,g.player_survival,toilet,g.cell,"toilet") and not a.has("digestive_residue") and B.network_water(w,bath)==3,"toilet transfers real digestive residue")
	check(stand(g,q+Vector2i(3,1)) and B.transfer(w,bin,g.cell,"ORANBERRY",4,true) and B.transfer(w,bin,g.cell,"ECO_FIBER",6,true),"organic bin deposits")
	w.minute=360;B.facility_hourly(w)
	check(bin.building.storage.get("ECO_COMPOST",0)==1 and bin.building.storage.get("ORANBERRY",0)==2 and bin.building.storage.get("ECO_FIBER",0)==3,"actual compost conversion")
	var z:=site(g)
	check(z.x>=0,"third clear site")
	if z.x<0:result();return
	for key in ["build_generator","build_chest","build_tank","build_tank"]:
		check(make(g,key),"extra kit "+key)
	var fridge:=install(g,"FRIDGE",z,z+Vector2i.DOWN)
	var gen:=install(g,"GENERATOR",z+Vector2i.RIGHT,z+Vector2i(1,1))
	var chest:=install(g,"CHEST",z+Vector2i(3,0),z+Vector2i(3,1))
	check(not fridge.is_empty() and not gen.is_empty() and not chest.is_empty(),"cold storage and reference chest")
	if not fridge.is_empty() and not gen.is_empty() and not chest.is_empty():
		check(stand(g,z+Vector2i.DOWN) and B.transfer(w,fridge,g.cell,"ORANBERRY",10,true),"cold food deposit")
		check(stand(g,z+Vector2i(3,1)) and B.transfer(w,chest,g.cell,"ORANBERRY",10,true),"room temperature food deposit")
		w.minute=1380
		check(stand(g,z+Vector2i(1,1)) and B.operate(w,g.player_survival,gen,g.cell,"fuel"),"cold storage fuel")
		w.minute=1440;B.facility_hourly(w)
		check(B.power_active(w,fridge) and fridge.building.storage.get("ORANBERRY",0)==10 and chest.building.storage.get("ORANBERRY",0)==9,"powered fridge prevents same daily spoilage")
	var f:=site(g)
	check(f.x>=0,"fourth clear site")
	if f.x<0:result();return
	var tank:=install(g,"TANK",f,f+Vector2i.DOWN)
	var sluice:=install(g,"SLUICE",f+Vector2i.RIGHT,f+Vector2i(1,1))
	var other:=install(g,"TANK",f+Vector2i(2,0),f+Vector2i(2,1))
	check(not tank.is_empty() and not sluice.is_empty() and not other.is_empty(),"sluice real reservoirs")
	if not tank.is_empty() and not sluice.is_empty() and not other.is_empty():
		check(stand(g,f+Vector2i.DOWN) and B.operate(w,g.player_survival,tank,g.cell,"water_store") and B.network_water(w,other)==0,"closed sluice isolates stock")
		check(stand(g,f+Vector2i(1,1)) and B.operate(w,g.player_survival,sluice,g.cell,"door") and B.network_water(w,other)==5,"open sluice routes real stock")
	var shed:=install(g,"ANIMAL_SHED",f+Vector2i(0,2),f+Vector2i(0,1))
	var perch:=install(g,"PERCH",f+Vector2i(1,2),f+Vector2i(1,1))
	var frame:=install(g,"CLIMB_FRAME",f+Vector2i(2,2),f+Vector2i(2,1))
	check(not shed.is_empty() and not perch.is_empty() and not frame.is_empty(),"physical habitat structures")
	if not shed.is_empty():
		var animal:=actor(w,f+Vector2i(0,3),10,"THUNDERSHOCK")
		if not animal.is_empty():
			animal.energy=40
			for step in range(8):
				if animal.energy>40:break
				if not B.animal_rest(w,animal,"sleep"):break
				for tick in range(6000):
					if not animal.has("rt_walk") and not animal.has("rt_space"):break
					if animal.has("rt_walk"):w.Motor.advance_walk(w,animal)
					if animal.has("rt_space"):w.Motor.advance_space(w,animal)
			check(animal.energy>40 and animal.activity=="sleep","real animal navigates to shelter and rests")
		else:check(false,"real shelter actor spawned")
	check(not frame.is_empty() and B.access_mode(w,a,frame)=="ladder","climbing capability native")
	var planted:Dictionary={}
	for id in w.resource_kind_index.get("tree",[]):
		var tree:Dictionary=w.resources[id]
		for d in w.DIRS:
			var point:Vector2i=w.pos(tree.cell)+d*2
			if not B.safe_cell(w,point,"ECO_BUILD_PLANTER"):continue
			var s:Dictionary=w.Entities.soil_at(w,point)
			if s.moisture<25 or s.fertility<20 or s.compaction>60:continue
			var planter:=adjacent_install(g,"PLANTER",point)
			if planter.is_empty():continue
			var before:int=E.counts(w).get("ORANBERRY",0)
			check(w.Entities.Berries.plant_selected(w,"ORANBERRY",g.cell,point,T.PLAYER) and E.counts(w).get("ORANBERRY",0)==before-1,"native planted berry in constructed planter")
			planted=w.resources.get(w.resource_at(point),{})
			break
		if not planted.is_empty():break
	check(w.Entities.Berries.is_plant(planted),"native plant is authoritative")
	var nb:=near_kind(g,"NEST_BOX","tree")
	check(not nb.is_empty(),"nest box next to living tree")
	if not nb.is_empty():
		var nest:Dictionary=nb.r;var tree:Dictionary=nb.source
		var materials:int=tree.get("nest",{}).get("materials",0)
		check(B.transfer(w,nest,g.cell,"ECO_FIBER",2,true),"nest fiber deposited")
		w.minute+=360;B.facility_hourly(w)
		check(int(tree.get("nest",{}).get("materials",0))==materials+1 and nest.building.storage.get("ECO_FIBER",0)==1,"existing nursery funded by nest box")
	var hive:=near_kind(g,"HIVE_BOX","flower")
	check(not hive.is_empty(),"beehive next to real flower")
	if not hive.is_empty():
		var b:Dictionary=hive.r;var nectar:int=0
		for id in w.resource_kind_index.get("flower",[]):nectar+=int(w.resources[id].stock)
		w.minute+=360;B.facility_hourly(w)
		var after:=0
		for id in w.resource_kind_index.get("flower",[]):after+=int(w.resources[id].stock)
		check(b.building.storage.get("ECO_HONEY",0)==1 and nectar-after==2,"bee box honey debits finite flower stock")
	var draw:Dictionary={};var filter:Dictionary={};var water:=Vector2i(-1,-1)
	for k in w.water_cells:
		var wet:Vector2i=w.pos(w.water_cells[k])
		if w.Entities.water_depth(w,wet)!=1:continue
		if draw.is_empty() and B.safe_cell(w,wet,"ECO_BUILD_DRAWBRIDGE"):draw=adjacent_install(g,"DRAWBRIDGE",wet)
		if filter.is_empty():
			for d in w.DIRS:
				var shore:Vector2i=wet+d
				if not B.safe_cell(w,shore,"ECO_BUILD_FILTER"):continue
				filter=adjacent_install(g,"FILTER",shore)
				if not filter.is_empty():water=wet;break
		if not draw.is_empty() and not filter.is_empty():break
	check(not draw.is_empty() and not filter.is_empty(),"real shore bridge and filter sites")
	if not draw.is_empty():
		var at:Vector2i=w.pos(draw.cell)
		check(not B.water_support(w,at,w.resources),"raised bridge blocks crossing")
		for d in w.DIRS:
			if stand(g,at+d):break
		check(B.operate(w,g.player_survival,draw,g.cell,"door") and B.water_support(w,at,w.resources) and w.walkable(at),"lowered bridge restores crossing")
	if not filter.is_empty():
		for d in w.DIRS:
			if stand(g,w.pos(filter.cell)+d):break
		var before:int=E.counts(w).get("ECO_CHARCOAL",0)
		# Isolated environmental input fixture, not a paid combat release.
		# Keep the real filter/material transaction; restore only injected
		# ambient state before the full canonical save acceptance.
		var ambient_before:Dictionary=w.ambient_energy.duplicate(true)
		var ambient_stamp:int=w.ambient_minute
		var totals_before:Dictionary=w.totals.duplicate(true)
		w.AmbientTransport.absorb(w,{"kind":"contaminate_water","energy":80,"cell":w.xy(water)})
		var solute:int=w.AmbientTransport.amount(w,water,"solute")
		check(B.operate(w,g.player_survival,filter,g.cell,"filter") and w.AmbientTransport.amount(w,water,"solute")==solute-30 and E.counts(w).get("ECO_CHARCOAL",0)==before-1,"actual filter solute and fuel conservation")
		check(int(w.totals.get("ambient_solute_sink",0))-int(totals_before.get("ambient_solute_sink",0))==30,"filter records exact ambient sink")
		w.ambient_energy=ambient_before;w.ambient_minute=ambient_stamp
		for key in w.totals.keys():
			if str(key).begins_with("ambient_"):
				if totals_before.has(key):w.totals[key]=totals_before[key]
				else:w.totals.erase(key)
	var hatch:Dictionary={}
	for c in w.caves.values():
		if c.portals.filter(func(e):return e.open).size()<2:continue
		for entry in c.portals:
			var at:Vector2i=w.pos(entry.surface)
			if not B.safe_cell(w,at,"ECO_BUILD_HATCH"):continue
			hatch=adjacent_install(g,"HATCH",at)
			if not hatch.is_empty():break
		if not hatch.is_empty():break
	check(not hatch.is_empty(),"hatch installed on genuine multi-exit portal")
	if not hatch.is_empty():
		var link:=B.portal_link(w,w.pos(hatch.cell))
		check(B.operate(w,g.player_survival,hatch,g.cell,"door") and not link.entry.open and not w.walkable(w.pos(hatch.cell)),"hatch closes native portal")
		check(B.operate(w,g.player_survival,hatch,g.cell,"door") and link.entry.open and w.walkable(w.pos(hatch.cell)),"hatch reopens native portal")
	var csite:=site(g)
	var cellar:=adjacent_install(g,"CELLAR",csite) if csite.x>=0 else {}
	check(not cellar.is_empty(),"cellar construction creates underground floor")
	if not cellar.is_empty():
		var link:=B.portal_link(w,w.pos(cellar.cell))
		check(not link.is_empty() and link.cave.tiles.size()>20,"native subterranean geometry")
		check(stand(g,w.pos(cellar.cell)) and g.mountain_portal() and g.is_cave_map(g.map_id),"actual player enters cellar")
		check(g.mountain_portal() and not g.is_cave_map(g.map_id),"actual player exits cellar")
	await capture_day(g,"remaining_facilities_dec10")
	check(clone(w)!=null,"canonical restore")
	root.remove_child(g);g.free();result()

