extends "res://tools/qa_formal_buildings_dec09.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const F=preload("res://runtime/ecology/ecology_surface_flow.gd")
const RS=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func clear(w,p:Vector2i)->bool:
	return w.Entities.Next.basic_site(w,p) and not w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<=1)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var N=w.Entities.Next
	check(w.initialized and w.totals.get("natural_entities_dec10",false),"actual formal scene")
	if not w.initialized:result();return
	for art in ["env17_bone","env17_dead_tree","env17_icicle","env9_coral","env9_fungus","env17_mud"]:
		check(g.ecology_view.texture(art)!=null,"local original asset "+art)
	# Native sludge body produces residual material through the actual
	# digestive ledger, not a granted poison object.
	var slime_pos:=Vector2i(-1,-1)
	var origin:Vector2i=g.cell
	for radius in range(2,30):
		for yy in range(-radius,radius+1):
			for xx in range(-radius,radius+1):
				if maxi(absi(xx),absi(yy))!=radius:continue
				var q:=origin+Vector2i(xx,yy)
				if clear(w,q) and clear(w,q+Vector2i.DOWN) and clear(w,q+Vector2i(3,0)) and H.height(w,q)==H.height(w,q+Vector2i.DOWN) and w.region_id(q)==w.region_id(q+Vector2i.DOWN):
					slime_pos=q;break
			if slime_pos.x>=0:break
		if slime_pos.x>=0:break
	check(slime_pos.x>=0,"clear sludge fixture")
	if slime_pos.x>=0:
		var sid:String=w.spawn("GRIMER",slime_pos,"MALE",false,[],true)
		check(sid!="","sludge body spawned")
		if sid!="":
			var sludge:Dictionary=w.animals[sid]
			w.Entities.soil_at(w,slime_pos).moisture=80
			w.Waste.intake(w,sludge,"meat",20.0)
			var residue:int=sludge.get("digestive_residue",0)
			check(residue>=100 and w.Waste.deposit(w,sludge,true) and N.slime_at(w,slime_pos)>=8 and not sludge.has("digestive_residue"),"digestive residue becomes real wet solute")
			check(w.Waste.valid(w.animals,w.soil,w.totals,true),"digestive/slime conservation")
			check(w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,true,w.ambient_minute,w.minute,w.events,w.resources,w.caves),"ambient slime receipt conservation")
			sludge.cell=w.xy(slime_pos+Vector2i(3,0));w.motion_grid.clear();w.motion_index_cache={};w._rebuild_geometry()
			check(stand(g,slime_pos+Vector2i.DOWN) and g.activate_native_avatar(),"native avatar approaches slime")
			g.input_enabled=true
			var player:Dictionary=g.player_native_actor();player.energy=100.0;player.cleanliness=100.0;g.native_avatar.publish(g)
			print("SLIME_ROUTE ",H.height(w,slime_pos)," ",H.height(w,g.cell)," clear ",w.Motor.clear(w,player,w.Motor.point(player),Vector2(slime_pos)*32.0)," pending ",w.biology_pending()," busy ",g.busy," segment ",w.space_segments.get(player.uid,{}))
			var moved:=finish_step(g,8)
			print("SLIME_RESULT ",moved," at ",g.cell," expected ",slime_pos," clean ",player.cleanliness," factor ",N.speed_factor(w,player)," units ",N.slime_at(w,slime_pos))
			check(moved and g.cell==slime_pos and player.cleanliness<100.0 and N.speed_factor(w,player)==0.45,"physical wet slime adhesion and resistance")
			await capture("nature_final_slime_day")
	var bank:=Vector2i(-1,-1);var erode:=Vector2i(-1,-1);var cliff:=Vector2i(-1,-1)
	for y in range(4,w.map_height-4):
		for x in range(4,w.map_width-4):
			var p:=Vector2i(x,y)
			if not clear(w,p):continue
			if bank.x<0 and H.height(w,p)<H.MAX_HEIGHT and w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d))):bank=p
			if erode.x<0 and H.height(w,p)>=H.STEP:erode=p
			if cliff.x<0 and w.DIRS.any(func(d):return H.height(w,p+d)-H.height(w,p)>H.MAX_WALK_RISE):cliff=p
			if bank.x>=0 and erode.x>=0 and cliff.x>=0:break
		if bank.x>=0 and erode.x>=0 and cliff.x>=0:break
	check(bank.x>=0 and erode.x>=0 and cliff.x>=0,"natural bank and cliff geometry")
	if bank.x<0 or erode.x<0 or cliff.x<0:result();return
	H.erosion_work(w,erode,H.EROSION_WORK)
	check(H.commit_erosion(w)>0,"actual source eroded")
	# Deliberately select a clear bank from the natural map for a controlled
	# deposition. Stock is paid out of the actual erosion receipt.
	var sediment:Dictionary=N.insert(w,"sediment",bank,"",0)
	var paid:int=int(w.totals.get("surface_sediment",0))-int(w.totals.get("surface_sediment_deposited",0))
	sediment.stock=H.STEP;sediment.environment.health=100.0;N.log_flow(w,"sediment","grown",H.STEP);w.totals.surface_sediment_deposited=H.STEP
	check(paid>=H.STEP and H.build_sandbar(w,sediment) and sediment.stock==0 and w.totals.surface_sediment_raised==H.STEP,"paid sediment raises actual terrain")
	check(H.valid_edits(w,w.totals) and N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"signed height and sediment conservation")
	# Capture a physically real cold cliff and finite soil-fed ice column.
	var ice:Dictionary=N.insert(w,"puddle",cliff,"",0)
	var soil:Dictionary=w.Entities.soil_at(w,cliff);soil.moisture=96
	var cold:Dictionary=w.Entities.Climate.daily(w).duplicate(true);cold.temperature=-20.0
	w.set_meta("climate_day_cache",cold)
	N.basic_hourly(w,ice,soil);N.basic_hourly(w,ice,soil)
	check(N.ice_column(w,ice) and ice.stock==4 and soil.moisture==92,"cold cliff grows paid ice")
	check(not F.parcel_step(w,ice) and ice.stock==4,"ice does not flow")
	var uid:String=w.spawn("RATTATA",cliff,"MALE",false,[],true)
	check(uid!="","actual body beneath ice")
	var a:Dictionary=w.animals.get(uid,{})
	var hp:float=w.Vitals.percent(a) if not a.is_empty() else 0.0
	cold.temperature=25.0;w.set_meta("climate_day_cache",cold)
	check(N.ice_column_tick(w,ice,soil) and not N.ice_column(w,ice) and ice.stock==4 and not a.is_empty() and w.Vitals.percent(a)<hp,"thaw breaks ice, contact damage, water retained")
	var tree:Dictionary={}
	for id in w.resource_kind_index.get("tree",[]):
		var r:Dictionary=w.resources[id]
		if r.environment.health>0 and w.Entities.free_tree(w,r):tree=r;break
	check(not tree.is_empty(),"natural tree available")
	if not tree.is_empty():
		var ground:Dictionary=w.Entities.soil_at(w,w.pos(tree.cell))
		ground.moisture=0;ground.fertility=0;tree.environment.health=0.25
		w.minute=720
		w.Entities.plant_hourly_one(w,tree)
		check(tree.environment.get("natural_dead",false) and tree.environment.health==0.0 and tree.stock==0 and w.Entities.solid(tree) and w.Entities.art(tree)=="env17_dead_tree","naturally dead standing tree keeps wood and collision")
		var wood:int=tree.environment.products.wood
		w.minute=1440;w.Entities.plant_hourly_one(w,tree)
		check(tree.environment.products.wood==wood-1 and ground.fertility==1,"decayed wood becomes soil fertility")
	# A living silk-capable native actor physically next to a web host.
	var web:Dictionary={};var stand_at:=Vector2i(-1,-1)
	for id in w.resource_kind_index.get("web",[]):
		var r:Dictionary=w.resources[id]
		for d:Vector2i in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			var host:Dictionary=w.resources.get(r.host,{})
			if host.get("environment",{}).get("health",0)>0 and clear(w,q) and w.distance(q,w.pos(host.cell))<=2:web=r;stand_at=q;break
		if not web.is_empty():break
	check(not web.is_empty(),"native web and adjacent producer site")
	if not web.is_empty():
		var spider:String=w.spawn("CATERPIE",stand_at,"FEMALE",false,[],true)
		if spider!="":
			var bug:Dictionary=w.animals[spider];bug.energy=90.0;bug.hunger=10.0;bug.thirst=10.0
			if web.stock>0:N.debit_material(w,web,"fiber",1)
			web.environment.last_work=-1;var old:int=web.stock
			var spun:bool=N.spin_web(w,bug)
			print("WEB_RESULT ",spun," stock ",old," -> ",web.stock," energy ",bug.energy," hunger ",bug.hunger)
			check(spun and web.stock==old+1 and bug.energy<=85.0 and bug.hunger>=13.0,"native silk production pays body needs and restores web")
			check(not N.spin_web(w,bug),"no duplicate web work at same minute")
		else:check(false,"silk producer spawn")
	# Real death and decay, including original UID and finite body mass.
	if not a.is_empty():
		w.die(a,"age")
		w.minute+=w.Meat.LIFE_MINUTES
		w.Meat.decay(w)
		check(a.get("body_remains",{}).get("kind")=="bone" and int(a.body_remains.stock_g)>0 and a.body_remains.initial_g+a.meat.initial_g<=a.meat.source_weight_g,"organic skeleton bounded by original body mass")
		check(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"meat and skeleton ownership")
		T.register(w,T.PLAYER,10)
		var n:int=w.Meat.collect_material(w,a,cliff,"",T.PLAYER)
		check(n>0 and T.bag(w,T.PLAYER).quantity("ECO_RAW_BONE")==n and w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"actual bone inventory and UID ledger")
	# Existing cave water input and expired stored seed supply.
	var cave:Dictionary={}
	for c in w.caves.values():
		if c.kind!="mountain":continue
		w.Caves.seep(w,c)
		if int(c.get("seep_stock",0))>0:cave=c;break
	check(not cave.is_empty(),"real mountain seep source")
	if not cave.is_empty():
		var seeds:Dictionary={}
		for r in w.resources.values():
			if r.kind=="seed" and r.stock>0:seeds=r;break
		if not seeds.is_empty():seeds.stock-=1
		else:
			# A seed is an actual carried item. Use the original producer
			# and its finite inventory instead of fabricating a cache.
			for r in w.resources.values():
				if r.kind in ["tree","shrub","flower"] and int(r.environment.products.seed)>0:seeds=r;r.environment.products.seed-=1;break
		if seeds.is_empty():
			var portal:Vector2i=w.pos(cave.portals[0].surface)
			var dead:String=w.spawn("RATTATA",portal,"MALE",false,[],true)
			if dead!="":
				var resident:Dictionary=w.animals[dead]
				if w.Caves.enter(w,resident,cave.id,0):
					w.die(resident,"age");w.minute+=w.Meat.LIFE_MINUTES
					w.Meat.decay(w)
					check(int(cave.get("fungus_input",0))>0,"actual cave carrion becomes fungal substrate")
					w.minute=ceili(float(w.minute)/360.0)*360
					var seep:int=cave.seep_stock;var feed:int=cave.fungus_nutrient
					N.cave_fungus_hour(w,cave)
					check(cave.fungus_nutrient==feed-1 and cave.seep_stock==seep-1 and cave.tiles.values().any(func(t):return int(t.get("fungus",0))==1),"fungal colony grows from carrion and real seep")
					check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"cave fungus stock conservation")
					seeds={"carrion":true}
		check(not seeds.is_empty(),"finite expired food source")
		if not seeds.is_empty() and not seeds.has("carrion"):
			w.minute=ceili(float(w.minute)/360.0)*360
			cave.cache.append({"kind":"seed","amount":1,"expires":w.minute});w.totals.cave_seed_collected=int(w.totals.get("cave_seed_collected",0))+1
			var seep:int=cave.seep_stock
			N.cave_fungus_hour(w,cave)
			check(cave.get("fungus_input",0)==1 and cave.seep_stock==seep-1 and cave.tiles.values().any(func(t):return int(t.get("fungus",0))==1),"fungus grows from spoiled seed and real seep water")
			check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"cave fungus stock conservation")
	# Check genuine coastal generator, not an injected reef appearance.
	var coast:=RS.model("7,5");coast.setup()
	var reefs:Array=coast.resources.values().filter(func(r):return r.kind=="aquatic" and int(r.environment.variant)==2)
	check(not reefs.is_empty(),"actual coastal map generates coral colonies")
	var grown:=false
	for r in reefs:
		if r.stock<=0:continue
		r.stock-=1;coast.Entities.More.log_flow(coast,"aquatic","used",1)
		if coast.Entities.More.grow_microfauna(coast,r):grown=true;break
	check(grown,"coral grows by paid existing trophic conversion")
	check(coast.Entities.More.valid(coast,coast.resources,coast.water_cells,coast.totals,true,coast.soil),"coastal resource conservation")
	coast=null
	print("FINAL_CHECKS ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
