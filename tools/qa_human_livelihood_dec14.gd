extends "res://tools/qa_world_market_dec13.gd"
func run():
 if "--career" in OS.get_cmdline_user_args():career();return
 if "--health" in OS.get_cmdline_user_args():health();return
 if "--sanitation" in OS.get_cmdline_user_args():sanitation();return
 var region:="6,3";var w=Session.create_at_epoch(region,720*96)
 if not ck(w!=null,"actual residential region"):done();return
 var row:Dictionary={}
 for r in w.totals.get("kanto_urban_v1",[]):
  if r.use=="\u4f4f\u5b85":row=r;break
 if not ck(not row.is_empty(),"actual existing home"):done();return
 var box:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3])).grow(-1)
 var gate:Vector2i=w.pos(row.door);var site:=Vector2i(-1,-1)
 for radius in range(3,9):
  for dy in range(-radius,radius+1):
   for dx in range(-radius,radius+1):
    if absi(dx)+absi(dy)!=radius:continue
    var q:=gate+Vector2i(dx,dy)
    if box.has_point(q) or not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
    if not w.DIRS.any(func(d):return w.walkable(gate+d) and not box.has_point(gate+d) and not w.route(q,gate+d,false,w.ground_blockers("")).is_empty()):continue
    site=q;break
   if site.x>=0:break
  if site.x>=0:break
 if not ck(site.x>=0,"real accessible exterior"):done();return
 var uid:String=w.spawn("HUMAN",site,"FEMALE",false,[],false)
 if not ck(uid!="","native resident"):done();return
 var a:Dictionary=w.animals[uid];var who:=Settlement.owner(a);var N=w.HumanNPC
 a.age=2880;a.stage_age=2880;a.hunger=0.0;a.thirst=0.0;a.energy=100.0;a.sleep_pressure=0.0
 a.human_mind.home={"region":region,"cell":row.entry.duplicate()}
 stock(w,a,{"ECO_COOKED_FRUIT":2,"ECO_CANTEEN_FULL":1})
 var day:Dictionary=w.Climate.daily(w)
 w.minute=int(day.dawn)+60;a.human_due=w.minute
 ck(N.homecoming(w,a,5)==0 and not a.has("rt_walk"),"no unnecessary morning return commute")
 w.minute=int(int(day.dusk)/5)*5-65
 if w.minute%60==0:w.minute-=5
 a.human_due=w.minute
 ck(N.homecoming(w,a,4)==0 and not a.has("rt_walk"),"no unpaid household work")
 # Isolate travel preparation in a native copy, not the live commuter.
 var reserve_world=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
 if not ck(reserve_world!=null,"actual travel reserve fixture restores"):done();return
 var traveller:Dictionary=reserve_world.animals[uid];traveller.energy=50.0
 var reserve:Dictionary=N.Brain.food_budget(reserve_world,traveller,N.E.counts(reserve_world,who),N.E.GOODS)
 var gap:Dictionary=N.Brain.travel_deficit(reserve_world,traveller,reserve,24)
 ck(gap.energy>0.0 and gap.food==0.0 and gap.water==0.0,"route budget distinguishes actual energy deficit")
 ck(N.prepare_trip(reserve_world,traveller,24,4)==0 and traveller.energy==50.0,"unpaid trip preparation cannot restore energy")
 ck(N.prepare_trip(reserve_world,traveller,24,5)==5 and traveller.energy>50.0 and traveller.activity=="rest","paid preparation uses ordinary local rest rather than walking unfunded")
 ck(reserve_world.trainers[who].bag==w.trainers[who].bag,"trip preparation does not fabricate inventory")
 var detached:Dictionary=w.snapshot();var remote=Macro.Ledger.new(detached,region)
 ck(remote.load_identity(),"original detached ledger")
 var ra:Dictionary=detached.animals[uid];var budget:Dictionary={uid:10};var before_bag:Dictionary=w.trainers[who].bag.duplicate(true)
 Macro.human_farm_work(detached,remote,budget)
 ck(budget[uid]<10 and ra.human_due>w.minute and (ra.cell!=a.cell or remote.Entities.Buildings.layer_at(remote,gate,2).building.open),"non-hourly native deadline pays actual remote home work")
 ck(detached.trainers[who].bag==before_bag and not remote.human_move.is_valid(),"no free food or dangling movement callback")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(detached)))!=null,"remote home work restores")
 var moved:=false
 for i in range(40):
  if box.has_point(w.pos(a.cell)) and w.distance(w.pos(a.cell),gate)>1:break
  if not a.has("rt_walk"):moved=N.homecoming(w,a)>0 or moved
  for k in range(400):
   if not a.has("rt_walk"):break
   w.Motor.advance_walk(w,a,2)
 ck(moved and box.has_point(w.pos(a.cell)) and w.distance(w.pos(a.cell),gate)>1,"native resident physically returns through existing door")
 var old_cell:Array=a.cell.duplicate()
 ck(N.homecoming(w,a)==5 and a.cell==old_cell and a.activity=="rest","late resident stays in real home rather than start another commute")
 ck(w.trainers[who].bag==before_bag,"commute does not create or consume inventory without action")
 a.hunger=0.0;a.thirst=35.0;a.energy=90.0
 stock(w,a,{"ECO_FRUIT_DRINK":1})
 var before:int=w.Trainer.bag(w,who).quantity("ECO_FRUIT_DRINK")
 ck(Settlement.carried_supply(w,a,4)==0 and w.Trainer.bag(w,who).quantity("ECO_FRUIT_DRINK")==before,"no unpaid hydration")
 ck(Settlement.carried_supply(w,a,10)==5 and a.thirst==0.0,"remote uses same ordinary thirst threshold")
 a.hunger=85.0;a.thirst=0.0
 var food:int=w.Trainer.bag(w,who).quantity("ECO_COOKED_FRUIT")
 ck(Settlement.carried_supply(w,a,10)==10 and a.hunger<35 and w.Trainer.bag(w,who).quantity("ECO_COOKED_FRUIT")==food-2,"two actual meals use two paid slices")
 # Same five-minute paid action consumes real nutritional units as a
 # meal, rather than one berry per five minutes regardless of body mass.
 stock(w,a,{"ORANBERRY":60})
 a.hunger=60.0;a.thirst=0.0
 var berries_before:int=w.Trainer.bag(w,who).quantity("ORANBERRY")
 var one:float=w.Profiles.Size.food_satiation(a,1,float(w.Entities.Berries.rows()["ORANBERRY"].nutrition),w.Profiles.get_profile(a))
 var taken:int=mini(berries_before,ceili(40.0/one))
 ck(Settlement.carried_supply(w,a,5)==5 and w.Trainer.bag(w,who).quantity("ORANBERRY")==berries_before-taken and absf(float(a.hunger)-maxf(0.0,60.0-taken*one))<0.0001,"one paid meal consumes exact finite original nutrition")
 ck(Settlement.recipe_index(w)==N.Brain.recipe_index(N.E.RECIPES),"shared recipe index exact catalog parity")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native household and actual food consumption restore")
 done()

# Controlled fixtures of real actors and finite inventories, not a natural
# adventure or an economic population forecast.
func career():
 var w=Session.create_at_epoch("1,0",600*96)
 if not ck(w!=null,"career native world"):done();return
 var sites:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y)
   var row:Array=[p,p+Vector2i.RIGHT,p+Vector2i.DOWN]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(q,w.pos(a.cell))<3)):
    sites=row;break
  if not sites.is_empty():break
 if not ck(sites.size()==3,"legal neighboring sites"):done();return
 var u:String=w.spawn("HUMAN",sites[0],"MALE",false,[],true)
 var v:String=w.spawn("HUMAN",sites[1],"FEMALE",false,[],true)
 if not ck(u!="" and v!="","native buyer and seller"):done();return
 var a:Dictionary=w.animals[u];var b:Dictionary=w.animals[v]
 for pair in [[a,b],[b,a]]:
  var h:Dictionary=pair[0]
  h.age=2880;h.stage_age=2880;h.energy=100.0;h.hunger=0.0;h.thirst=0.0;h.stress=0.0;h.sleep_pressure=0.0;h.social=0.0;h.human_due=w.minute
  h.relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 a.human_mind.occupation={"region":"1,0","role":"trainer","door":[-1,-1]}
 b.human_mind.occupation={"region":"1,0","role":"merchant","door":[-1,-1]}
 var who:=Settlement.owner(a);var seller:=Settlement.owner(b)
 var ask:int=w.Trainer.trade_price(w,"POKEBALL",true)
 var material:="";var count:=0
 for id in Settlement.MATERIALS:
  var bid:int=w.Trainer.trade_price(w,id,false)
  if bid>0 and ask>0 and ask%bid==0 and ask/bid<=8:material=id;count=int(ask/bid);break
 if not ck(material!="" and count>0,"existing price supports exact material barter"):done();return
 stock(w,a,{material:count+Settlement.material_reserve(material)})
 stock(w,b,{"POKEBALL":2})
 var before:Dictionary=w.trainers.duplicate(true)
 var deal:Dictionary=Settlement.commercial_exchange(w,a,null,"POKEBALL",1)
 ck(not deal.is_empty() and deal.seller==v,"merchant-only ball stock sold via shared exchange")
 ck(Settlement.inventory(w,a).get("POKEBALL",0)==1 and Settlement.inventory(w,b).get("POKEBALL",0)==1,"ball supply conserved")
 ck(Settlement.inventory(w,a).get(material,0)==Settlement.material_reserve(material) and Settlement.inventory(w,b).get(material,0)==count,"barter stock conserved")
 ck(w.Trainer.money(w,who)==0 and w.Trainer.money(w,seller)==0,"no cash created")
 ck(Settlement.commercial_offer(w,b,Settlement.inventory(w,b),"POKEBALL")==1 and Settlement.commercial_offer(w,a,Settlement.inventory(w,a),"POKEBALL")==0,"shop last ball sellable and trainer last ball protected")
 var single:Dictionary=Settlement.next_step(w,b,"POKEBALL",{},24,1)
 var restock:Dictionary=Settlement.next_step(w,b,"POKEBALL",{},24,3)
 ck(single.kind=="ready" and restock.kind!="ready","one ball cannot satisfy three-ball demand")
 var N=w.HumanNPC
 ck(N.ball_stock({"POKEBALL":1,"GREATBALL":2,"ULTRABALL":3})==6,"all legal ball types count toward native inventory")
 ck(Settlement.commercial_offer(w,b,{"GREATBALL":2},"GREATBALL")==2 and Settlement.commercial_offer(w,b,{"ULTRABALL":1},"ULTRABALL")==1,"alternative shop ball stock is sellable")
 var alternative:Dictionary=Settlement.next_step(w,b,"GREATBALL",{},48,1)
 ck(alternative.kind!="ready" and alternative.kind!="blocked","blue apricorn ball has an actual production dependency")

 var p_uid:String=w.spawn("CATERPIE",sites[2],"MALE",false,[],true)
 if not ck(p_uid!="","native recovery fixture partner"):done();return
 var p:Dictionary=w.animals[p_uid]
 p.relationships[who]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
 if not ck(w.Trainer.join(w,who,w.pos(a.cell),p_uid),"legal join consumes purchased ball"):done();return
 if not ck(w.Trainer.recall(w,who,w.pos(a.cell),p_uid),"original ball custody"):done();return
 w.Vitals.harm(w,p,100.0)
 ck(p.hp==0 and w.Trainer.contained(p),"controlled KO inside ball")
 var old_bag:Dictionary=Settlement.inventory(w,a)
 ck(w.HumanNPC.recovery_work(w,a),"AI deploys KO without medicine")
 ck(not w.Trainer.contained(p) and p.hp==0 and p.uid==p_uid and p.trainer_id==who,"same KO deployed, no instant healing")
 ck(Settlement.inventory(w,a)==old_bag,"rest deployment creates no medicine")
 ck(Session.restore_native("1,0",JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"career fixture native restore")
 var masonry:Dictionary=N.Brain.next_step("ECO_BUILD_SMELTER",1,{"ECO_STONE":19,"ECO_RAW_METAL":4},{},N.E.RECIPES,N.E.GOODS,w.Entities.Buildings.TYPES,{}, {}, {"ECO_RAW_STONE":true})
 ck(masonry.get("recipe","")=="build_smelter_masonry","available stone route avoids missing corpse material")
 var funded:Dictionary=N.Brain.next_step("ECO_BUILD_SMELTER",1,{"ECO_STONE":24,"ECO_RAW_METAL":8},{},N.E.RECIPES,N.E.GOODS,w.Entities.Buildings.TYPES)
 ck(funded.get("recipe","")=="build_smelter_masonry","fully funded alternate recipe preferred before unavailable inputs")
 var fuel:Dictionary=N.Brain.next_step("ECO_CHARCOAL",2,{"ECO_STONE":5,"ECO_WOOD":45,"ECO_PLANK":2},{},N.E.RECIPES,N.E.GOODS,w.Entities.Buildings.TYPES)
 ck(fuel.get("recipe","")=="build_fire","funded campfire selected ahead of missing kiln inputs")
 var incomplete:Dictionary=N.Brain.next_step("ECO_BUILD_SMELTER",1,{"ECO_STONE":19},{},N.E.RECIPES,N.E.GOODS,w.Entities.Buildings.TYPES,{}, {}, {"ECO_RAW_STONE":true,"ECO_RAW_METAL":true})
 ck(incomplete.kind=="blocked","missing actual metal blocks furnace")
 var step:Dictionary=N.Brain.next_step("GREATBALL",1,{},{"ECO_BUILD_BENCH":{"remaining":999},"ECO_BUILD_SMELTER":{"remaining":999}},N.E.RECIPES,N.E.GOODS,w.Entities.Buildings.TYPES,{}, {}, {"BLUEAPRICORN":true})
 ck(step.kind=="collect" and step.item=="ECO_RAW_METAL","unripe apricorn does not block real metal preparation")
 var price:int=w.Trainer.trade_price(w,"GREATBALL",true)
 var payment: String=""
 var amount:int=0
 for item in Settlement.MATERIALS:
  var bid:int=w.Trainer.trade_price(w,item,false)
  if bid>0 and price%bid==0 and price/bid>8 and price/bid+Settlement.material_reserve(item)<=w.Trainer.Bag.STACK_LIMIT and Settlement.inventory(w,b).get(item,0)==0:
   payment=item;amount=int(price/bid);break
 if ck(payment!="","large exact barter has real catalog price"):
  stock(w,a,{payment:amount+Settlement.material_reserve(payment)})
  stock(w,b,{"GREATBALL":2})
  var old:int=Settlement.inventory(w,a).get(payment,0)
  ck(Settlement.exchange_stock(w,a,b,"GREATBALL",1),"native barter above old eight unit limit")
  ck(Settlement.inventory(w,a).get(payment,0)==old-amount and Settlement.inventory(w,b).get(payment,0)==amount and Settlement.inventory(w,a).get("GREATBALL",0)==1 and Settlement.inventory(w,b).get("GREATBALL",0)==1 and w.Trainer.money(w,who)==0 and w.Trainer.money(w,seller)==0,"large trade conserves balls materials and wallets")
 done()

# Native test world only: no formal save and no injected resources in
# the actual adventure. Exercise the exact paid treatment transaction.
func health():
 var w=Session.create_at_epoch("2,1",600*96)
 if not ck(w!=null,"health native world"):done();return
 var sites:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y)
   if [p,p+Vector2i.RIGHT].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(q,w.pos(a.cell))<3)):
    sites=[p,p+Vector2i.RIGHT];break
  if not sites.is_empty():break
 if not ck(sites.size()==2,"actual neighboring care sites"):done();return
 var u:String=w.spawn("HUMAN",sites[0],"MALE",false,[],true)
 var v:String=w.spawn("HUMAN",sites[1],"FEMALE",false,[],true)
 if not ck(u!="" and v!="","native caregiver and patient"):done();return
 var a:Dictionary=w.animals[u];var b:Dictionary=w.animals[v]
 for h in [a,b]:
  h.age=2880;h.stage_age=2880;h.hunger=0.0;h.thirst=0.0;h.energy=100.0;h.sleep_pressure=0.0
 var baseline:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
 b.cleanliness=30.0;b.infection_load=100.0
 w.Vitals.harm(w,b,100.0);w.Vitals.ko_tick(w,b)
 var due:int=b.ko_recover_at;var danger:int=b.ko_danger_since
 ck(not w.Injury.care(w,a,b),"no supply no treatment")
 stock(w,a,{"ECO_DRESSING":2,"ECO_CANTEEN_FULL":2})
 ck(w.Injury.care(w,a,b),"actual adjacent paid care")
 ck(Settlement.inventory(w,a)=={"ECO_DRESSING":1,"ECO_CANTEEN_FULL":1,"ECO_CANTEEN":1},"consumed dressing water returned flask")
 ck(b.hp==0 and b.alive and b.infection_load==92.0 and b.cleanliness==70.0 and b.ko_recover_at==due and b.ko_danger_since==danger,"bounded care preserves critical KO and death clocks")
 ck(w.Vitals.critical(b,w),"severe infection remains critical")
 ck(w.Injury.care(w,a,b) and b.infection_load==84.0 and b.hp==0,"second treatment has real additional cost and no free revival")
 ck(not w.Injury.care(w,a,b),"exhausted treatment inventory rejects")
 ck(Session.restore_native("2,1",JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"paid medical state native reload")
 # No timer bypass: an untreated still-critical patient dies at the
 # existing deadline, even after two real treatments.
 w.minute=danger+w.Vitals.KO_DANGER_MINUTES
 w.Vitals.ko_tick(w,b)
 ck(not b.alive,"ordinary critical death unchanged")
 # Independent native copy of the healthy fixture, not a resurrected
 # patient or a branch of the actual adventure.
 var fresh=Session.restore_native("2,1",baseline)
 if ck(fresh!=null,"independent healthy native fixture for recoverable case"):
  w=fresh;a=w.animals[u]
  var c:Dictionary=w.animals[v]
  c.age=2880;c.stage_age=2880;c.hunger=0.0;c.thirst=0.0;c.energy=100.0;c.cleanliness=60.0;c.infection_load=27.0
  w.Vitals.harm(w,c,100.0);w.Vitals.ko_tick(w,c)
  var deadline:int=c.ko_recover_at
  stock(w,a,{"ECO_DRESSING":1,"ECO_CANTEEN_FULL":1})
  ck(w.Injury.care(w,a,c),"timely paid care of recoverable critical patient")
  ck(c.hp==0 and c.infection_load==19.0,"paid care removes hazard but not KO")
  w.Vitals.ko_tick(w,c);c.activity="rest"
  w.minute=deadline-5;w.Vitals.recover(w,c)
  ck(c.hp==0 and c.alive,"KO rest duration still applies")
  w.minute=deadline;w.Vitals.ko_tick(w,c);w.Vitals.recover(w,c)
  ck(c.hp==1 and c.alive,"native recovery after actual treatment and rest")
 done()

# Isolated native fixture. Initial contamination is explicitly seeded and
# accounted, never injected into the actual Pewter continuation.
func sanitation():
 var w=Session.create_at_epoch("2,1",600*96)
 if not ck(w!=null,"native sanitation world"):done();return
 var room:Dictionary={}
 for row in w.totals.get("kanto_urban_v1",[]):
  if w.pos(row.door)==Vector2i(100,83):room=row;break
 if not ck(not room.is_empty(),"actual gym geometry"):done();return
 var door:Vector2i=w.pos(room.door)
 var goal:Vector2i=w.pos(room.entry)
 var source:Vector2i=door+(goal-door).sign()*-1
 if not ck(w.walkable(source) and w.SpatialMotion.player_clear(w,source,source),"legal interior floor"):done();return
 var uid:String=w.spawn("HUMAN",source,"MALE",false,[],true)
 if not ck(uid!="","native sanitation worker"):done();return
 var a:Dictionary=w.animals[uid]
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.sleep_pressure=0.0
 var B=w.Entities.Buildings
 var gate:Dictionary=B.layer_at(w,door,2)
 if B.live(w,gate) and not gate.building.open:
  if not ck(B.operate(w,a,gate,source,"door",Settlement.owner(a)),"actual door opened"):done();return
 var dest:Vector2i=w.Waste.sanitation_destination(w,source)
 if not ck(dest==door,"native route through real exit"):done();return
 var src:Dictionary=w.Entities.soil_at(w,source)
 var dst:Dictionary=w.Entities.soil_at(w,dest)
 src.waste_units=int(src.get("waste_units",0))+12500
 w.totals.residue_generated=int(w.totals.get("residue_generated",0))+12500
 var before:int=src.waste_units;var old:int=dst.get("waste_units",0)
 var energy:float=a.energy
 ck(w.Waste.valid(w.animals,w.soil,w.totals,true),"balanced initial contamination")
 ck(w.Waste.sanitation(w,a,source,goal)==0,"reject remote dumping")
 ck(w.Waste.sanitation(w,a,source,dest)==5000,"paid adjacent cleanup")
 ck(src.waste_units==before-5000 and dst.waste_units==old+5000 and a.energy<energy,"exact transfer and labor")
 ck(w.Waste.valid(w.animals,w.soil,w.totals,true),"nutrient ledger conserved")
 var threshold:int=w.Profiles.get_profile(a).metabolism.deposit_threshold
 a.digestive_residue=threshold
 w.totals.residue_generated=int(w.totals.get("residue_generated",0))+threshold
 ck(not w.Waste.deposit(w,a) and a.digestive_residue==threshold,"brief indoor deferral not removal")
 ck(w.Waste.toilet_goal(w,a).get("goal")==goal,"real exterior toilet destination")
 a.digestive_residue=threshold*2
 w.totals.residue_generated=int(w.totals.get("residue_generated",0))+threshold
 ck(w.Waste.deposit(w,a) and not a.has("digestive_residue"),"hard limit still deposits")
 ck(w.Waste.valid(w.animals,w.soil,w.totals,true),"deferred residue conserved")
 ck(Session.restore_native("2,1",JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native sanitation reload")
 done()
