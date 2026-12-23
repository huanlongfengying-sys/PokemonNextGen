extends "res://tools/qa_building_components_dec10.gd"
const RS=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func native_restore(w)->bool:
	return RS.restore_native(str(w.get_meta("region_id","0,0")),w.snapshot(),w.get_meta("regional_known_ids",{}))!=null
func run()->void:
	if "--remote-incident" in OS.get_cmdline_user_args():await remote_incident_route();return
	if "--ore-route" in OS.get_cmdline_user_args():await ore_route();return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	T.register(w,T.PLAYER,10)
	if not g.native_avatar.active():g.native_avatar.activate(g)
	check(g.native_avatar.active(),"native player body")
	check(native_restore(w),"initial native snapshot reload")
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_BUILD_ELECTRONICS","ECO_BUILD_GENERATOR","ECO_BUILD_WIRE","ECO_BUILD_BALL_PRESS","ECO_BUILD_RADIO","ECO_BUILD_SENSOR","ECO_BUILD_RESEARCH_LAB","ECO_BUILD_TELEPORTER"]:
		bag.add(id,4)
	for id in ["ECO_CHARCOAL","REDAPRICORN","BLUEAPRICORN","BLACKAPRICORN","ECO_RAW_METAL","ECO_REFINED_METAL"]:bag.add(id,20)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var p:=site(g)
	check(p.x>=0,"legal native construction site")
	if p.x<0:result();return
	var rows:Dictionary={}
	for row in [["GENERATOR",Vector2i(0,0),Vector2i(0,1)],["BALL_PRESS",Vector2i(1,0),Vector2i(1,1)],["RADIO",Vector2i(2,0),Vector2i(2,1)],["SENSOR",Vector2i(3,0),Vector2i(3,1)],["RESEARCH_LAB",Vector2i(0,2),Vector2i(0,1)],["GENERATOR",Vector2i(1,2),Vector2i(1,1)],["TELEPORTER",Vector2i(2,2),Vector2i(2,1)],["GENERATOR",Vector2i(2,3),Vector2i(1,3)],["TELEPORTER",Vector2i(3,3),Vector2i(3,2)]]:
		var r:=install(g,row[0],p+row[1],p+row[2])
		check(not r.is_empty(),"paid formal building "+str(row[0])+str(row[1]))
		if not r.is_empty():rows[str(row[1])]=r
	if rows.size()!=9:result();return
	check(native_restore(w),"after build snapshot")
	var press:Dictionary=rows[str(Vector2i(1,0))]
	var radio:Dictionary=rows[str(Vector2i(2,0))]
	var sensor:Dictionary=rows[str(Vector2i(3,0))]
	var lab:Dictionary=rows[str(Vector2i(0,2))]
	var tp:Dictionary=rows[str(Vector2i(2,2))]
	var dst:Dictionary=rows[str(Vector2i(3,3))]
	check(stand(g,p+Vector2i(1,1)),"stand at ball press")
	for id in ["REDAPRICORN","BLUEAPRICORN","BLACKAPRICORN","ECO_RAW_METAL","ECO_REFINED_METAL"]:
		check(B.transfer(w,press,g.cell,id,3,true),"real finite deposit "+id)
	var initial:Dictionary=press.building.storage.duplicate()
	check(not B.automatic_craft(w,press) and press.building.storage==initial,"unpowered press cannot convert")
	check(B.radio_report(w,radio).is_empty(),"unpowered radio no reports")
	check(B.radio_incidents(w,radio).is_empty() and B.radio_incidents_from_snapshot(w.snapshot(),Vector2i(w.map_width,w.map_height)).is_empty(),"unpowered stations cannot issue incident bulletins")
	check(B.teleport_options(w,tp).is_empty(),"unpowered teleporter no links")
	for v in [Vector2i(0,0),Vector2i(1,2),Vector2i(2,3)]:
		var gen:Dictionary=rows[str(v)]
		var at:Vector2i=p+v+Vector2i.DOWN if v==Vector2i.ZERO else p+Vector2i(1,1) if v==Vector2i(1,2) else p+Vector2i(1,3)
		check(stand(g,at) and g.building_action(gen,"fuel"),"real generator fuel")
	w.minute+=60;B.facility_hourly(w)
	var cycle:int=w.minute
	check(press.building.get("production_job",{}).get("due",-1)==cycle+10 and press.building.storage==initial,"paid power starts actual ten-minute job without consuming or minting")
	check(stand(g,p+Vector2i(1,1)) and not B.transfer(w,press,g.cell,"REDAPRICORN",3,false),"in-flight ingredient reservation prevents withdrawal")
	w.minute=cycle+5;B.advance_jobs(w)
	check(press.building.storage==initial and press.building.has("production_job"),"no output before completion")
	var mid:Dictionary=w.snapshot()
	var region:String=w.get_meta("region_id","0,0")
	var restored=RS.restore_native(region,JSON.parse_string(JSON.stringify(mid)),w.get_meta("regional_known_ids",{}))
	check(restored!=null,"in-flight job survives JSON native restore")
	var ledger=RS.SnapshotCohorts.Ledger.new(mid.duplicate(true),region)
	ledger.minute=cycle+20;B.advance_jobs(ledger)
	var remote_events:Array=ledger.events.filter(func(e):return e.kind=="building_automatic_craft" and e.data.id==press.id)
	check(ledger.resources[press.id].building.storage.get("POKEBALL",0)==1 and remote_events.size()==1 and remote_events[0].minute==cycle+10,"detached catch-up completes once at exact due time, not catch-up time")
	if restored!=null:
		restored.tick()
		check(restored.minute==cycle+10 and restored.resources[press.id].building.storage==ledger.resources[press.id].building.storage and not restored.resources[press.id].building.has("production_job"),"normal native ecology tick and detached owner share completion")
	var cut=RS.restore_native(region,mid.duplicate(true),w.get_meta("regional_known_ids",{}))
	if cut!=null:
		var cp:Dictionary=cut.resources[press.id]
		B.power_invalidate(cut,cp)
		cut.minute=cycle+10;B.advance_jobs(cut)
		check(cp.building.storage==initial and not cp.building.has("production_job"),"actual power network invalidation cancels job without loss or phantom output")
	else:check(false,"interruption fixture restore")
	var corrupt:Dictionary=mid.duplicate(true)
	corrupt.resources[press.id].building.production_job.due=cycle+5
	check(RS.restore_native(region,corrupt,w.get_meta("regional_known_ids",{}))==null,"forged early deadline rejected")
	w.minute=cycle+10;B.advance_jobs(w)
	check(press.building.storage.get("POKEBALL",0)==1 and press.building.storage.REDAPRICORN==2 and press.building.storage.ECO_RAW_METAL==2 and not press.building.has("production_job"),"exact ten-minute automatic ball conversion")
	var settled:Dictionary=press.building.storage.duplicate()
	B.advance_jobs(w)
	check(not B.automatic_craft(w,press) and press.building.storage==settled,"same cycle and deadline cannot duplicate production")
	var accounts=preload("res://runtime/ecology/ecology_enterprise_accounts.gd")
	var first:Dictionary=accounts.report(w,press.id)
	check(first.get("production",{}).get("cycles",0)==1,"first real production accounted")
	check(first.get("production",{}).get("inputs",{})=={"REDAPRICORN":1,"ECO_RAW_METAL":1},"exact consumed ingredients accounted")
	check(first.get("production",{}).get("outputs",{})=={"POKEBALL":1},"actual output accounted, no sale")
	check(stand(g,p+Vector2i(1,1)) and g.building_action(press,"configure:1"),"select great ball recipe")
	w.minute=cycle+60;B.facility_hourly(w);cycle=w.minute
	check(press.building.get("production_job",{}).get("due",-1)==cycle+15 and not press.building.storage.has("GREATBALL"),"great ball starts fifteen-minute job")
	w.minute=cycle+15;B.advance_jobs(w)
	check(press.building.storage.get("GREATBALL",0)==1 and press.building.storage.BLUEAPRICORN==2 and press.building.storage.ECO_REFINED_METAL==2,"great ball real recipe")
	check(stand(g,p+Vector2i(1,1)) and g.building_action(press,"configure:2"),"select ultra ball recipe")
	w.minute=cycle+60;B.facility_hourly(w);cycle=w.minute
	check(press.building.get("production_job",{}).get("due",-1)==cycle+25 and not press.building.storage.has("ULTRABALL"),"ultra ball starts twenty-five-minute job")
	w.minute=cycle+25;B.advance_jobs(w)
	check(press.building.storage.get("ULTRABALL",0)==1 and press.building.storage.BLACKAPRICORN==2 and press.building.storage.get("ECO_REFINED_METAL",0)==0,"ultra ball exact recipe")
	check(B.transfer(w,press,g.cell,"ULTRABALL",1,false),"take actual produced ball")
	check(native_restore(w),"after factory snapshot")
	var json_factory:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	check(RS.restore_native(str(w.get_meta("region_id","0,0")),json_factory,w.get_meta("regional_known_ids",{}))!=null,"native JSON factory snapshot reload")
	var report_production:Dictionary=accounts.report(w,press.id).get("production",{})
	check(report_production.get("cycles",0)==3 and report_production.get("outputs",{})=={"POKEBALL":1,"GREATBALL":1,"ULTRABALL":1},"three real production batches accumulated")
	var fake_events:Array=w.events.duplicate(true)
	var repeated:Dictionary=w.recent_events("building_automatic_craft").back().duplicate(true)
	fake_events.append(repeated)
	var fake_totals:Dictionary=w.totals.duplicate(true);accounts.record(fake_totals,repeated)
	check(not accounts.valid(fake_totals,fake_events),"duplicate cycle cannot validate")
	fake_events=w.events.duplicate(true)
	for event in fake_events:
		if event.kind=="building_automatic_craft":
			event.data.after[event.data.item]=999;break
	check(not accounts.valid(w.totals,fake_events),"forged production balance rejected")
	fake_events=JSON.parse_string(JSON.stringify(w.events))
	for event in fake_events:
		if event.kind=="building_automatic_craft":
			var ingredient:String=event.data.inputs.keys()[0]
			event.data.inputs[ingredient]=float(event.data.inputs[ingredient])+0.5;break
	check(not accounts.valid(w.totals,fake_events),"fractional forged recipe input rejected")
	fake_events=w.events.duplicate(true)
	for event in fake_events:
		if event.kind=="building_automatic_craft":
			event.data.started+=5;break
	check(not accounts.valid(w.totals,fake_events),"forged elapsed production receipt rejected")
	if "--production-deadline-proof" in OS.get_cmdline_user_args():
		print("PRODUCTION_DEADLINE_PROOF ",JSON.stringify({"cycles":report_production.cycles,"outputs":report_production.outputs,"queue":w.task_calendar.lane("production").times}))
		result();return
	var report:=B.radio_report(w,radio)
	check(report.any(func(row):return row.id==sensor.id and row.has("signal") and row.signal==B.signal_value(w,sensor)),"radio reads actual sensor")
	check(stand(g,p+Vector2i(2,1)) and g.building_action(radio,"radio_report"),"formal radio action")
	var before_bulletin:Dictionary=w.snapshot()
	var bulletin:Dictionary=B.radio_incidents(w,radio)
	check(not bulletin.is_empty() and bulletin==B.radio_incidents_from_snapshot(before_bulletin,Vector2i(w.map_width,w.map_height)),"same powered checkpoint and live bulletin")
	check(g.building_action(radio,"radio_incidents") and before_bulletin==w.snapshot(),"formal incident action is read-only")
	# Actual terrain and finite mineral receipt, using the original paid
	# excavation path in the separate archaeology QA. Here the bulletin
	# navigation reads an existing physical relic storage transaction.
	var L=w.LegacyWorld
	var relic:Dictionary={}
	for resource in w.resources.values():
		if resource.get("building",{}).get("builder","")==L.CACHE_BUILDER and not resource.building.storage.is_empty():
			relic=resource;break
	if relic.is_empty():
		w.totals.erase(L.CACHE_KEY)
		relic=w.resources.get(L.install_relic(w,true),{})
	check(not relic.is_empty(),"physical relic site for bulletin route")
	if not relic.is_empty():
		var location:Vector2i=w.pos(relic.cell);var prize:String=relic.building.storage.keys()[0]
		# Stand only for the isolated starting fixture. The approach itself
		# uses the production navigation/motor and physical storage contact.
		var start:=Vector2i(-1,-1)
		for d in w.DIRS:
			for distance in [3,4,5]:
				var q:Vector2i=location+d*distance
				if stand(g,q) and w.LegacyWorld.relic_clue(w,g.cell).get("id","")==relic.id:
					start=q;break
			if start.x>=0:break
		check(start.x>=0,"visible finite relic clue from outside interaction reach")
		var route_ok:=false;var collected:=false
		if start.x>=0:
			g.input_enabled=true
			check(not g.field_site_action("field_relic","nonexistent"),"forged clue denied")
			check(g.field_site_action("field_relic",relic.id),"field clue uses actual resource intent")
			g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
			var start_clock:int=w.minute
			var deadline:=Time.get_ticks_msec()+15000
			while Time.get_ticks_msec()<deadline:
				await process_frame
				if is_instance_valid(g.storage_view) and g.storage_view.visible:
					route_ok=true;break
				if g.player_intent.is_empty() and not g.busy:break
			g.ecology_clock_enabled=false;g.simulation_finish()
			check(route_ok and g.cell!=start and B.near(w,relic,g.cell),"actual player arrival and storage panel")
			check(w.minute>=start_clock and T.bag(w,T.PLAYER).quantity(prize)==0,"arrival mints no relic")
			if route_ok:
				var qty:int=int(relic.building.storage.get(prize,0))
				g.queue_storage(relic.id,prize,1,false);g.pump_build()
				collected=T.bag(w,T.PLAYER).quantity(prize)==1 and int(relic.building.storage.get(prize,0))==qty-1
				var after_loot:Dictionary=w.snapshot()
				g.queue_storage(relic.id,prize,1,false);g.pump_build()
				check(T.bag(w,T.PLAYER).quantity(prize)==1 and w.snapshot()==after_loot,"repeat extraction rejected without state debit")
				check(not g.field_site_action("field_relic",relic.id),"depleted relic clue rejected")
			g.close_player_panels();g.player_nav_cancel();g.input_enabled=false
		check(collected,"actual arrived player takes finite relic through formal storage queue")
		check(stand(g,p+Vector2i(2,1)),"return to powered radio")
		var tag:String="investigate_incident:relic_recovered:%d:%d:%d"%[w.minute,location.x,location.y]
		var before_route:Dictionary=w.snapshot()
		check(not g.building_action(radio,"investigate_incident:relic_recovered:%d:-1:-1"%w.minute),"reject forged incident")
		check(g.building_action(radio,tag) and g.player_nav_goal.x>=0 and w.distance(g.player_nav_goal,location)<=2,"actual existing navigation to recorded site")
		check(w.snapshot()==before_route,"navigation request does not mint rewards or alter ecology")
		g.player_nav_cancel()
	# Real existing research primitive, from native human physical study.
	check(stand(g,p+Vector2i(0,1)),"stand at research target")
	var a:Dictionary=g.native_avatar.body(g)
	a.energy=100.0;g.native_avatar.publish(g)
	var P=w.Realtime.Program
	check(P.configure(w,a,P.Human.basic(P,"hand")),"native research configuration")
	var energy:float=a.energy
	check(g.building_action(lab,"practice_skill") and a.energy<energy and int(a.get("skill_research",{}).get("hits",0))==1,"powered target records real paid contact")
	var receipt:Dictionary=w.events.filter(func(e):return e.kind=="skill_target_contact")[-1].data
	check(receipt.target_type=="ECO_BUILD_RESEARCH_LAB" and P.valid_target_receipt(a,receipt),"actual target-type capacity receipt")
	var fake:Dictionary=receipt.duplicate(true);fake.target_type="ECO_BUILD_WALL"
	check(not P.valid_target_receipt(a,fake),"non-training facility cannot certify practice")
	fake.target_type="ECO_BUILD_TRAINING_TARGET"
	check(not P.valid_target_receipt(a,fake),"original target cannot certify above its own durability")
	check(native_restore(w),"after research snapshot")
	check(stand(g,p+Vector2i(2,1)),"stand at actual teleporter")
	a=g.native_avatar.body(g);a.energy=100.0;g.native_avatar.publish(g)
	check(dst.id in B.teleport_options(w,tp),"powered paired destination")
	var before:Vector2i=g.cell;var pre:float=a.energy
	check(g.building_action(tp,"service:travel:"+dst.id),"formal teleport transaction")
	check(g.cell!=before and g.cell==w.pos(a.cell) and w.distance(g.cell,w.pos(dst.cell))==1 and a.energy<pre,"canonical body and scene position agree")
	check(not g.building_action(dst,"service:travel:"+tp.id),"same cycle return denied")
	check(B.texture("teleport_pad")!=null and B.texture("radio_terminal")!=null,"real donor technology assets")
	if DisplayServer.get_name()!="headless":
		await capture_day(g,"advanced_tech_gpu_dec13")
	check(native_restore(w),"complete native snapshot reload")
	result()

# The initial fixture may choose an actual native region containing a rare
# deposit. All later movement and extraction use the formal player owner.
func ore_route()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	if not g.native_avatar.active():g.native_avatar.activate(g)
	var chosen:Dictionary={};var start:=Vector2i(-1,-1)
	var with_partner:bool="--ore-partner" in OS.get_cmdline_user_args()
	for r in w.resources.values():
		if with_partner and int(r.get("stock",0))<=8:continue
		if w.LegacyWorld.inclusion(w,r)=="" or not w.LegacyWorld.nearest_resource(w,w.pos(r.cell),["ore"],1,func(row):return row.id==r.id).has("id"):continue
		if not g.Survival.safe_work(w,r):continue
		for d in w.DIRS:
			for distance in [3,4,5]:
				var q:Vector2i=w.pos(r.cell)+d*distance
				if not w.inside(q) or not w.walkable(q):continue
				if w.LegacyWorld.local_clue(w,q).get("id","")!=r.id:continue
				if stand(g,q):chosen=r;start=q;break
			if not chosen.is_empty():break
		if not chosen.is_empty():break
	print("ORE_ROUTE_REGION ",g.region_active," native ore ",w.resource_kind_index.get("ore",[]).size())
	check(not chosen.is_empty(),"natural visible rare deposit beyond work distance")
	if chosen.is_empty():result();return
	var original:int=chosen.stock;var rare:String=w.LegacyWorld.inclusion(w,chosen)
	var material:String=g.Survival.material_item(w,chosen)
	var initial_bag:Dictionary=T.bag(w,T.PLAYER).snapshot()
	var body:Dictionary=g.native_avatar.body(g);var energy:float=body.energy
	g.input_enabled=true
	check(not g.field_site_action("field_ore","forged"),"forged ore denied")
	check(g.field_site_action("field_ore",chosen.id),"native mining approach requested")
	g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
	var deadline:=Time.get_ticks_msec()+18000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if int(chosen.stock)<original or (g.player_intent.is_empty() and not g.busy):break
	g.ecology_clock_enabled=false;g.simulation_finish()
	check(g.cell!=start and w.distance(g.cell,w.pos(chosen.cell))<=1 and int(chosen.stock)<original,"actual arrival and finite paid mining")
	check(body.energy<energy,"actual walking and mining cost energy")
	var witness:Dictionary={};var witness_energy:=0.0;var P=preload("res://runtime/ecology/ecology_partner.gd")
	if with_partner:
		var at:Vector2i=g.cell;var pos:Vector2i=w.pos(chosen.cell)
		# Setup only: one owned companion in real legal contact at the site.
		# No grant of company experience; the actual last mining transaction owns it.
		for d in w.DIRS:
			var q:Vector2i=at+d*2
			if not w.inside(q) or not w.walkable(q) or w.distance(q,pos)>4:continue
			var uid:String=w.spawn("CATERPIE",q,"FEMALE",false,[],true)
			if uid=="":continue
			witness=w.animals[uid];T.bind(w,witness,T.PLAYER,"POKEBALL",false)
			witness_energy=float(witness.energy);break
		check(not witness.is_empty() and P.count(witness,T.PLAYER,"company")==0,"owned nearby companion fixture, no experience grant")
	var prior_stock:int=chosen.stock
	while int(chosen.stock)>0:
		if not g.field_site_action("field_ore",chosen.id):break
		if int(chosen.stock)>=prior_stock:break
		prior_stock=chosen.stock
	var bag=T.bag(w,T.PLAYER)
	check(chosen.stock==0 and bag.quantity(rare)==int(initial_bag.get(rare,0))+1,"finite rare extraction via same player intent")
	check(bag.quantity(material)==int(initial_bag.get(material,0))+original-1,"rare and ordinary units conserved")
	if with_partner:
		check(not witness.is_empty() and P.count(witness,T.PLAYER,"company")==1 and witness.energy<=witness_energy-2.99 and w.recent_events("partner_shared_observation").any(func(e):return e.uid==witness.uid and e.data.target==chosen.id),"actual rare extraction rewards perceptive companion once with paid energy")
	var final_state:Dictionary=w.snapshot()
	check(not g.field_site_action("field_ore",chosen.id) and w.snapshot()==final_state,"depleted clue no repeat receipt")
	check(w.LegacyWorld.nearby_history(w,g.cell).any(func(e):return e.kind=="treasure_extracted" and e.item==rare),"persistent site history")
	var witness_uid:String=str(witness.get("uid",""))
	check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"formal native save recovery")
	if with_partner:check(witness_uid!="" and g.ecology.animals.has(witness_uid) and P.count(g.ecology.animals[witness_uid],T.PLAYER,"company")==1,"same companion and mining experience survive formal restore")
	g.queue_free();result()

# Controlled native two-region fixture: build and fuel actual radio
# components, then create a historical receipt by real finite extraction.
# After setup the player walks through the production boundary owner.
func remote_incident_route()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	if not g.native_avatar.active():g.native_avatar.activate(g)
	var hero:Dictionary=g.native_avatar.body(g)
	var uid:String=hero.uid
	var from:String=g.region_active
	var delta:=Vector2i.RIGHT
	var target:String=RS.Atlas.neighbor(from,delta)
	var next:=RS.create_at_epoch(target,RS.clock(w))
	check(next!=null,"native neighbor fixture")
	if next==null:result();return
	var edge:=Vector2i(-1,-1);var start:=Vector2i(-1,-1);var radio_at:=Vector2i(-1,-1);var gen_at:=Vector2i(-1,-1)
	for y in range(8,w.map_height-8):
		var q:Vector2i=w.RegionalMigration.edge_cell(w,hero,delta,y)
		if not w.walkable(q) or next.RegionalMigration.arrival(next,hero,delta,float(y)/(w.map_height-1)).x<0:continue
		var p:Vector2i=q-Vector2i(2,0)
		if not B.safe_cell(w,p+Vector2i.UP,"ECO_BUILD_RADIO") or not B.safe_cell(w,p+Vector2i.UP+Vector2i.LEFT,"ECO_BUILD_GENERATOR"):continue
		if stand(g,p):
			edge=q;start=p;radio_at=p+Vector2i.UP;gen_at=radio_at+Vector2i.LEFT;break
	check(start.x>=0,"legal radio site near admitted departure")
	if start.x<0:result();return
	var bag=T.bag(w,T.PLAYER)
	for item in ["ECO_BUILD_RADIO","ECO_BUILD_GENERATOR"]:bag.add(item,1)
	bag.add("ECO_CHARCOAL",8);w.trainers[T.PLAYER].bag=bag.snapshot()
	var local_gen:=install(g,"GENERATOR",gen_at,gen_at+Vector2i.DOWN)
	var radio:=install(g,"RADIO",radio_at,start)
	check(not radio.is_empty() and not local_gen.is_empty(),"actual local radio and generator")
	if radio.is_empty() or local_gen.is_empty():result();return
	check(stand(g,gen_at+Vector2i.DOWN) and g.building_action(local_gen,"fuel"),"paid local fuel")
	# A remote builder is a fixture owner, never the actual player UID.
	var owner:="trainer:qa_radio_builder"
	T.register(next,owner)
	var rb=T.bag(next,owner)
	for item in ["ECO_BUILD_RADIO","ECO_BUILD_GENERATOR"]:rb.add(item,1)
	rb.add("ECO_CHARCOAL",8);next.trainers[owner].bag=rb.snapshot()
	var site:=Vector2i(-1,-1)
	for y in range(8,next.map_height-8):
		for x in range(3,mini(24,next.map_width-3)):
			var q:=Vector2i(x,y)
			if next.walkable(q) and B.safe_cell(next,q+Vector2i.UP,"ECO_BUILD_RADIO") and B.safe_cell(next,q+Vector2i.UP+Vector2i.LEFT,"ECO_BUILD_GENERATOR") and next.walkable(q+Vector2i.LEFT):
				site=q;break
		if site.x>=0:break
	check(site.x>=0,"legal remote radio site")
	if site.x<0:result();return
	var needs:Dictionary=g.Survival.fresh()
	check(B.place(next,needs,"ECO_BUILD_RADIO",site+Vector2i.UP,site,false,owner),"paid remote radio")
	check(B.place(next,needs,"ECO_BUILD_GENERATOR",site+Vector2i.UP+Vector2i.LEFT,site+Vector2i.LEFT,false,owner),"paid remote generator")
	var rr:Dictionary=B.layer_at(next,site+Vector2i.UP,B.layer("ECO_BUILD_RADIO"))
	var rg:Dictionary=B.layer_at(next,site+Vector2i.UP+Vector2i.LEFT,B.layer("ECO_BUILD_GENERATOR"))
	if rr.is_empty() or rg.is_empty():result();return
	check(B.operate(next,needs,rg,site+Vector2i.LEFT,"fuel",owner),"paid remote fuel")
	var relic:Dictionary={}
	for r in next.resources.values():
		if r.get("building",{}).get("builder","")==next.LegacyWorld.CACHE_BUILDER and not r.building.storage.is_empty():relic=r;break
	if relic.is_empty():
		next.totals.erase(next.LegacyWorld.CACHE_KEY)
		relic=next.resources.get(next.LegacyWorld.install_relic(next,true),{})
	check(not relic.is_empty(),"real finite remote relic")
	if relic.is_empty():result();return
	var at:Vector2i=next.pos(relic.cell)
	var prize:String=relic.building.storage.keys()[0]
	var paid:=false
	for d in next.DIRS:
		if next.walkable(at+d) and B.transfer(next,relic,at+d,prize,1,false,owner):paid=true;break
	check(paid and relic.building.storage.is_empty(),"native historical receipt from paid storage transfer")
	if not paid:result();return
	# Settle the first real powered hour in both isolated models.
	w.minute+=60;next.minute=w.minute
	B.facility_hourly(w);B.facility_hourly(next)
	check(B.power_active(w,radio) and B.power_active(next,rr),"real powered local and remote receiver")
	var report:Dictionary=B.radio_incidents_from_snapshot(next.snapshot(),Vector2i(next.map_width,next.map_height))
	check(report.get("rows",[]).any(func(row):return row.kind=="relic_recovered" and next.pos(row.cell)==at),"remote report derives actual receipt")
	var saved:=RS.encode(next.snapshot())
	g.region_dormant[target]=saved;g.region_clock_cache[target]=RS.clock(next)
	g.region_epoch=RS.clock(w);g.region_visited[from]=true
	g.region_async_enabled=false
	g.region_travel_worker_enabled=false
	check(stand(g,start),"player at local radio")
	var before:Dictionary=T.bag(w,T.PLAYER).snapshot()
	check(not g.building_action(radio,"investigate_remote:99,99"),"reject invented distant target")
	g.input_enabled=true
	check(g.building_action(radio,"investigate_remote:"+target),"formal neighboring incident route")
	check(g.player_nav_goal.x>=0 and g.player_regional_incident.get("region","")==target,"actual boundary navigation selected")
	check(T.bag(w,T.PLAYER).snapshot()==before and g.region_dormant[target]==saved,"planning does not move inventory or checkpoint")
	g.set_ecology_speed(3.0);g.ecology_clock_enabled=true
	var deadline:=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<deadline and g.region_active==from:
		await process_frame
		if g.player_nav_goal.x<0 and not g.busy and g.region_pending.is_empty():break
	print("REMOTE_BORDER ",JSON.stringify({"region":g.region_active,"cell":g.ecology.xy(g.cell),"goal":g.ecology.xy(g.player_nav_goal),"intent":g.player_regional_incident,"busy":g.busy,"pending":g.region_pending.get("phase",""),"notice":g.ecology_view.interaction_notice,"body":g.native_avatar.body(g).get("rt_position"),"quiet":g.ecology.Trainer.quiet(g.ecology,g.native_avatar.body(g)),"grid":g.orbit_grid_intent,"clock":RS.clock(g.ecology)}))
	check(g.region_active==target,"physical player walks and crosses actual border")
	if g.region_active==target:
		var arrived:=false
		check(g.native_avatar.uid==uid and g.region_dormant.has(from),"same UID and prior region persisted")
		check(g.player_nav_goal.x>=0 and g.ecology.distance(g.player_nav_goal,at)<=2,"real destination route after transfer")
		var last:=Time.get_ticks_msec()+60000
		while Time.get_ticks_msec()<last:
			await process_frame
			if g.player_nav_goal.x<0 and not g.busy:
				arrived=g.ecology.distance(g.cell,at)<=2;break
		check(arrived,"actual arrival at historical site")
		check(T.bag(g.ecology,T.PLAYER).quantity(prize)==0,"no invented prize for historical arrival")
		check(g.ecology.resources.get(relic.id,{}).get("building",{}).get("storage",{}).is_empty(),"depleted site stays depleted")
		g.ecology_clock_enabled=false;g.simulation_finish()
		var local=g.ecology
		var discoveries:Array=local.LegacyWorld.study_sites(local,g.cell)
		check(not discoveries.is_empty(),"actual remnant offers new research after arrival")
		if not discoveries.is_empty():
			var token:String=discoveries[0].id
			var old_practice:int=g.fieldwork.state.practice[0]
			var old_energy:float=g.native_avatar.body(g).energy
			var inventory:Dictionary=T.bag(local,T.PLAYER).snapshot()
			check(not g.field_study("invented|0|site"),"forged study denied")
			check(g.field_study(token),"paid real site study through formal action")
			check(g.fieldwork.state.practice[0]==old_practice+1 and is_equal_approx(g.native_avatar.body(g).energy,old_energy-4.0),"existing tracking practice and actual energy debit")
			check(T.bag(local,T.PLAYER).snapshot()==inventory,"site research mints no inventory")
			check(not g.field_study(token),"same physical historical receipt cannot be studied twice")
			var journal:Dictionary=g.snapshot()
			check(g.apply_snapshot(journal),"native study restore")
			check(g.fieldwork.state.practice[0]==old_practice+1 and not g.field_study(token),"research persists and no reload duplicate")

	g.ecology_clock_enabled=false;g.simulation_finish()
	var envelope:Dictionary=g.snapshot()
	check(RS.validate_envelope(envelope.regional_world,envelope.ecology) and g.apply_snapshot(envelope),"native cross-region identity and history restore")
	print("REMOTE_INCIDENT_RESULT ",g.region_active," ",g.cell," ",at)
	result()
