extends "res://tools/qa_building_components_dec10.gd"
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const KINDS=["MILL","PRESS","MIXER","KILN","DRY_RACK","CONVEYOR","MIRROR","NOTICE_BOARD","DRINK_TROUGH","IRRIGATION","SPRINKLER","FEED_TROUGH","CUTTING_TABLE","LOOM"]
func craft(g,id:String)->bool:
	g.player_survival.energy=100.0
	return E.complete(g.ecology,g.player_equipment,g.player_survival,id).ok
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_STONE","ECO_RAW_METAL","ECO_WOOD","ECO_CORD","ECO_CLAY","ECO_QUARTZ","ECO_CANTEEN_FULL","ECO_RAW_STONE","ECO_FIBER","ORANBERRY","PECHABERRY","SITRUSBERRY"]:bag.add(id,80)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in KINDS:
		var id:String="ECO_BUILD_"+str(k)
		check(B.TYPES.has(id) and B.texture(B.TYPES[id].art)!=null and g.PlayerUI.item_icon(id)!=null,"art "+str(k))
		check(craft(g,"build_"+str(k).to_lower()),"paid "+str(k))
	var p:=site(g)
	check(p.x>=0,"clear construction site")
	if p.x<0:result();return
	var mill:=install(g,"MILL",p,p+Vector2i.DOWN)
	check(not mill.is_empty() and craft(g,"mill_stone"),"mill conversion")
	var press:=install(g,"PRESS",p+Vector2i.RIGHT,p+Vector2i(1,1))
	check(not press.is_empty() and craft(g,"press_juice"),"press conversion")
	var mixer:=install(g,"MIXER",p+Vector2i(2,0),p+Vector2i(2,1))
	check(not mixer.is_empty() and craft(g,"mix_salad"),"mixer conversion")
	var kiln:=install(g,"KILN",p+Vector2i(3,0),p+Vector2i(3,1))
	check(not kiln.is_empty() and not craft(g,"kiln_charcoal"),"cold kiln rejected")
	if not kiln.is_empty():
		check(B.operate(w,g.player_survival,kiln,g.cell,"fuel") and craft(g,"kiln_charcoal"),"lit kiln conversion")
	var rack:=install(g,"DRY_RACK",p+Vector2i(0,2),p+Vector2i(0,1))
	check(not rack.is_empty(),"rack placed")
	if not rack.is_empty():
		w.minute=0
		check(not craft(g,"rack_dry"),"night drying rejected")
		for day in range(30):
			w.minute=day*1440+780
			if w.Climate.sunbathe(w):break
		check(w.Climate.sunbathe(w) and craft(g,"rack_dry"),"dry daytime production")
	var mirror:=install(g,"MIRROR",p+Vector2i(1,2),p+Vector2i(1,1))
	check(not mirror.is_empty() and menu(g,mirror,"resource_build_inspect_facility"),"mirror right-click")
	var board:=install(g,"NOTICE_BOARD",p+Vector2i(2,2),p+Vector2i(2,1))
	check(not board.is_empty() and menu(g,board,"resource_build_inspect_facility"),"board right-click")
	var q:=site(g)
	check(q.x>=0,"second clear site")
	if q.x<0:result();return
	check(craft(g,"build_chest") and craft(g,"build_chest"),"two storage kits")
	var src:=install(g,"CHEST",q,q+Vector2i.DOWN)
	var belt:=install(g,"CONVEYOR",q+Vector2i.RIGHT,q+Vector2i(1,1))
	var dst:=install(g,"CHEST",q+Vector2i(2,0),q+Vector2i(2,1))
	check(not src.is_empty() and not belt.is_empty() and not dst.is_empty(),"actual logistics structures")
	if not src.is_empty() and not belt.is_empty() and not dst.is_empty():
		check(stand(g,q+Vector2i.DOWN) and B.transfer(w,src,g.cell,"ECO_WOOD",2,true),"load actual material")
		w.minute+=60;B.facility_hourly(w)
		check(src.building.storage.get("ECO_WOOD",0)==1 and belt.building.storage.get("ECO_WOOD",0)==1 and dst.building.storage.is_empty(),"one hop only")
		var snap:Dictionary=w.snapshot()
		var remote:=Macro.Ledger.new(snap,Macro.Atlas.ANCHOR)
		remote.minute+=60;B.facility_hourly(remote)
		w.minute+=60;B.facility_hourly(w)
		check(dst.building.storage.get("ECO_WOOD",0)==1 and belt.building.storage.get("ECO_WOOD",0)==1 and src.building.storage.is_empty(),"delivery conservative")
		check(snap.resources[dst.id].building.storage==dst.building.storage,"remote logistics matches")
	var tank:=install(g,"DRINK_TROUGH",q+Vector2i(0,2),q+Vector2i(0,1))
	var channel:=install(g,"IRRIGATION",q+Vector2i(1,2),q+Vector2i(1,1))
	var spray:=install(g,"SPRINKLER",q+Vector2i(2,2),q+Vector2i(2,1))
	var feed:=install(g,"FEED_TROUGH",q+Vector2i(3,0),q+Vector2i(3,1))
	check(not tank.is_empty() and not channel.is_empty() and not spray.is_empty() and not feed.is_empty(),"water and feed facilities placed")
	if not tank.is_empty() and not channel.is_empty() and not spray.is_empty():
		check(stand(g,q+Vector2i(0,1)) and B.operate(w,g.player_survival,tank,g.cell,"water_store"),"finite trough deposit")
		check(B.network_water(w,spray)==5,"sprinkler connected")
		var soil:Dictionary=w.Entities.soil_at(w,q+Vector2i(2,3))
		if not soil.is_empty():soil.moisture=0
		w.minute+=60;B.facility_hourly(w)
		check(B.network_water(w,tank)<5,"irrigation debits real water")
	if not feed.is_empty():
		check(stand(g,q+Vector2i(3,1)) and B.transfer(w,feed,g.cell,"ORANBERRY",2,true),"feed stock deposit")
		check(not B.transfer(w,feed,g.cell,"ECO_STONE",1,true),"inedible input rejected")
		var a:=actor(w,q+Vector2i(4,0),10,"THUNDERSHOCK")
		if not a.is_empty():
			a.hunger=60
			for step in range(6):
				if a.hunger<60:break
				if not B.animal_supply(w,a,false):break
				for tick in range(6000):
					if not a.has("rt_walk") and not a.has("rt_space"):break
					if a.has("rt_walk"):w.Motor.advance_walk(w,a)
					if a.has("rt_space"):w.Motor.advance_space(w,a)
			check(a.hunger<60 and feed.building.storage.get("ORANBERRY",0)==1,"real Pokemon feeding after approach")
		else:check(false,"native consumer spawned")
	var work:=site(g)
	check(work.x>=0,"third clear site")
	if work.x>=0:
		var cut:=install(g,"CUTTING_TABLE",work,work+Vector2i.DOWN)
		check(not cut.is_empty() and craft(g,"cut_plank"),"cutting station makes planks")
		var loom:=install(g,"LOOM",work+Vector2i.RIGHT,work+Vector2i(1,1))
		check(not loom.is_empty() and craft(g,"loom_cloth"),"loom converts actual fiber")
	await capture_day(g,"facilities_dec10")
	check(clone(w)!=null,"canonical restore")
	root.remove_child(g);g.free();result()

