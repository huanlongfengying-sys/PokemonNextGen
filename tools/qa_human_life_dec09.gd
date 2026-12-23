extends "res://tools/qa_formal_rooms_dec09.gd"
const NPC=preload("res://runtime/ecology/ecology_human_npc.gd")
func supplies(w,a:Dictionary,items:Dictionary)->void:
	var who:=NPC.owner(a);var bag=T.bag(w,who)
	for id in items:bag.add(id,items[id])
	w.trainers[who].bag=bag.snapshot()
func calm(w,a:Dictionary)->void:
	a.hunger=8.0;a.thirst=8.0;a.energy=95.0;a.sleep_pressure=0.0
	a.activity="observe";a.human_due=w.minute
	a.human_mind.traits.curiosity=0.30;a.human_mind.traits.sociability=0.30
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	w.minute=720
	var p:=site(g)
	check(p.x>=0 and stand(g,p),"native isolated work area")
	if p.x<0:result();return
	var uid:String=w.spawn("HUMAN",p+Vector2i(2,0),"MALE",false,[],true)
	check(uid!="","native human admitted")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid];var who:=NPC.owner(a)
	calm(w,a)
	supplies(w,a,{"ECO_DRESSING":2,"ECO_CANTEEN_FULL":1,"ECO_RATION":1})
	var own:Dictionary=E.counts(w).duplicate()
	var cap:int=w.Vitals.maximum(a)
	check(not E.use_item(w,a,"ECO_DRESSING",who) and E.counts(w,who).get("ECO_DRESSING")==2,"native full HP cannot consume healing or exceed species cap")
	w.Vitals.change(a,-50.0)
	var hp:float=w.Vitals.percent(a)
	w.tick()
	check(E.counts(w,who).get("ECO_DRESSING")==1 and w.Vitals.percent(a)>hp+11.99 and a.hp<=cap and w.Vitals.valid(a,w.minute),"scheduled medical action heals canonical HP, not a 100-point impostor")
	calm(w,a);a.thirst=65
	w.tick()
	check(E.counts(w,who).get("ECO_CANTEEN_FULL",0)==0 and E.counts(w,who).get("ECO_CANTEEN",0)==1 and a.thirst<27,"scheduled NPC drinks carried water and returns empty canteen")
	calm(w,a);a.hunger=70
	w.tick()
	check(E.counts(w,who).get("ECO_RATION",0)==0 and a.hunger<38,"scheduled NPC chooses prepared food for severe hunger")
	# Isolated fatigue stimulus, then real scheduled recovery and wear.
	calm(w,a);w.Vitals.change(a,100.0)
	supplies(w,a,{"ECO_SLEEPING_BAG":1,"ORANBERRY":4,"POKEBALL":1})
	a.human_equipment.wear["ECO_SLEEPING_BAG"]=E.GOODS.ECO_SLEEPING_BAG.durability
	check(E.equip(w,a.human_equipment,"ECO_SLEEPING_BAG",who),"actual sleeping equipment")
	a.energy=18.0;a.sleep_pressure=70.0
	w.tick()
	check(a.activity=="sleep" and a.energy>18 and a.human_equipment.wear.ECO_SLEEPING_BAG==239 and a.human_mind.rest_mode=="sleep","scheduled recovery uses and wears sleeping bag")
	var prior_energy:float=a.energy
	w.tick()
	check(a.activity=="sleep" and a.energy>prior_energy and a.human_equipment.wear.ECO_SLEEPING_BAG==238,"sleep remains one real action per tick")
	calm(w,a);a.human_mind.rest_mode=""
	var partner_at:Vector2i=w.pos(a.cell)+Vector2i(1,0)
	var partner:String=w.spawn("PIKACHU",partner_at,"MALE",false,[],true)
	check(partner!="","actual native partner candidate")
	if partner!="":
		var b:Dictionary=w.animals[partner]
		b.activity="rest";b.hunger=5.0;b.thirst=5.0;b.energy=95.0
		# Established trust is a controlled admission precondition, not
		# fabricated autonomous relationship-building evidence.
		b.relationships[who]={"affinity":85,"trust":85,"contact_minutes":120,"last_contact":w.minute-60}
		check(NPC.social(w,a) and T.owned(b,who) and b.trainer_mode=="follow" and E.counts(w,who).get("POKEBALL",0)==0,"NPC voluntarily recruits compatible trusted partner with actual ball")
		# Permit the next interaction after the ordinary cooldown in the
		# isolated social fixture; no claim of 60 minutes simulated here.
		a.human_mind.memories=a.human_mind.memories.filter(func(m):return not m.task.begins_with("social:"))
		b.hunger=65.0
		var n:int=E.counts(w,who).get("ORANBERRY",0);var old:float=b.hunger
		check(NPC.social(w,a) and b.hunger<old and E.counts(w,who).get("ORANBERRY",0)==n-1 and E.counts(w)==own,"NPC feeds own partner from independent bag")
	# Native real bank, finite supply; controlled move of fixture viewpoint.
	var bank:=Vector2i(-1,-1);var src:=Vector2i(-1,-1);var view:=Vector2i(-1,-1)
	for q in w.indexed_banks(g.cell,24):
		if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
		for d in w.DIRS:
			var pt:Vector2i=q+d
			if not w.Entities.potable_at(w,pt) or w.Entities.Basins.at(w,pt).get("stock",0)<5:continue
			for dd in w.DIRS:
				var v:Vector2i=q+dd*2
				if w.walkable(v) and w.SpatialMotion.player_clear(w,v,v):bank=q;src=pt;view=v;break
			if bank.x>=0:break
		if bank.x>=0:break
	check(bank.x>=0 and stand(g,view),"real finite potable bank found")
	if bank.x>=0:
		var uid2:String=w.spawn("HUMAN",bank,"FEMALE",false,[],true)
		check(uid2!="","native human at bank")
		if uid2!="":
			var b:Dictionary=w.animals[uid2];calm(w,b)
			supplies(w,b,{"ECO_CANTEEN":1})
			var before:int=w.totals.get("player_water_bottled",0)
			var pool:Dictionary=w.Entities.Basins.at(w,src);var stock:int=pool.stock
			check(NPC.water_source(w,b,true) and E.counts(w,NPC.owner(b)).get("ECO_CANTEEN_FULL",0)==1 and w.totals.get("player_water_bottled",0)==before+5 and pool.stock==stock-5,"native water reserve withdraws exactly five from actual basin")
			check(not E.fill_canteen(w,bank,src,NPC.owner(b)) and pool.stock==stock-5,"no empty container means no duplication")
	# Actual crop plot; choose a clear natural stand with a viable neighboring seed site.
	var farm_at:=Vector2i(-1,-1)
	var farm_view:=Vector2i(-1,-1)
	for radius in range(2,18):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:continue
				var q:Vector2i=g.cell+Vector2i(x,y)
				if not B.safe_cell(w,q):continue
				var viable:=false
				for d in w.DIRS:
					var pt:Vector2i=q+d
					if not B.safe_cell(w,pt) or w.Entities.Berries.root_near(w,pt)=="":continue
					var soil:Dictionary=w.soil.get(w.key(pt),w.Entities.soil_default(w,pt))
					if soil.moisture>=25 and soil.fertility>=20 and soil.compaction<=60:viable=true;break
				if not viable:continue
				for d in w.DIRS:
					var v:Vector2i=q+d*2
					if w.walkable(v) and w.SpatialMotion.player_clear(w,v,v):farm_at=q;farm_view=v;break
				if farm_at.x>=0:break
			if farm_at.x>=0:break
		if farm_at.x>=0:break
	check(farm_at.x>=0 and stand(g,farm_view),"native viable soil plot")
	if farm_at.x>=0:
		var uid3:String=w.spawn("HUMAN",farm_at,"FEMALE",false,[],true)
		check(uid3!="","native farmer admitted")
		if uid3!="":
			var c:Dictionary=w.animals[uid3];var farmer:=NPC.owner(c);calm(w,c)
			supplies(w,c,{"ORANBERRY":8,"ECO_CANTEEN_FULL":1,"ECO_COMPOST":1})
			c.human_mind.home={"region":str(w.get_meta("region_id","local")),"cell":c.cell.duplicate()}
			w.tick()
			var crops:Array=c.human_mind.get("crops",[])
			check(crops.size()==1 and E.counts(w,farmer).get("ORANBERRY",0)==7,"scheduler selects agricultural sowing and spends real berry")
			if crops.size()==1:
				var r:Dictionary=w.resources[crops[0]]
				var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
				check(r.environment.berry_progress==0 and r.environment.products.fruit==0,"seedling cannot bypass maturation")
				# Dry, nutrient-poor ground is an explicit isolated test stimulus.
				soil.moisture=40;soil.fertility=50
				calm(w,c)
				check(NPC.farm(w,c) and soil.moisture==60 and E.counts(w,farmer).get("ECO_CANTEEN_FULL",0)==0 and E.counts(w,farmer).get("ECO_CANTEEN",0)==1,"NPC irrigates own known crop from carried finite water")
				check(NPC.farm(w,c) and soil.fertility==62 and E.counts(w,farmer).get("ECO_COMPOST",0)==0,"NPC applies real compost to native soil")
				check(r.environment.products.fruit==0 and r.environment.berry_progress==0,"tending changes soil only")
			# Legacy progress survives, but the physical-only human policy
			# forbids unlocking an elemental cast by autonomous or manual study.
			calm(w,c);c.human_mind.traits.curiosity=0.60;c.human_mind.talents={"psychic":4};c.human_mind.study_due=w.minute
			c.human_due=w.minute
			var P=w.Realtime.Program
			var recipe:Dictionary=P.compile({"carrier":"ball","mix":{"PSYCHIC":100}})
			check(not P.Capability.permits(c,recipe,w),"untrained native human cannot cast psychic ball")
			# No reserve-filling preemption during the study fixture.
			var bag=T.bag(w,farmer);bag.remove("ECO_CANTEEN");w.trainers[farmer].bag=bag.snapshot()
			w.tick()
			check(c.human_mind.talents.psychic==4 and not P.Capability.permits(c,recipe,w),"scheduler respects physical-only human skills")
			var before_forbidden:float=c.energy
			check(not NPC.train_talent(w,c,"psychic") and c.energy==before_forbidden and c.human_mind.talents.psychic==4,"forbidden study cannot charge energy or grant progress")
	check(E.counts(w)==own,"all NPC survival actions leave player inventory intact")
	var snapshot:Dictionary=g.snapshot()
	check(g.apply_snapshot(snapshot),"full formal save with NPC medicine, water and crop state")
	root.remove_child(g);g.free();result()
