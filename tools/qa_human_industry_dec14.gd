extends "res://tools/qa_world_market_dec13.gd"
func run():
 if "--partial-craft" in OS.get_cmdline_user_args():partial_craft();return
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native industrial region"):done();return
 var B=w.Entities.Buildings;var E=w.HumanNPC.E
 var site:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y);var row:Array=[p,p+Vector2i.RIGHT,p+Vector2i.DOWN,p+Vector2i(1,1)]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q)):
    site=row;break
  if not site.is_empty():break
 if not ck(site.size()==4,"physical clear workshop site"):done();return
 w.minute=600
 var uid:String=w.spawn("HUMAN",site[2],"MALE",false,[],true)
 if not ck(uid!="","actual resident worker"):done();return
 var a:Dictionary=w.animals[uid];a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 var who:=Settlement.owner(a)
 var residual:="--residual" in OS.get_cmdline_user_args()
 var thermal:=residual or "--partner-heat" in OS.get_cmdline_user_args()
 if thermal or "--partner-power" in OS.get_cmdline_user_args():
  var shore:Array=[]
  for p in w.banks:
   for d in w.DIRS:
    if not w.Entities.liquid_at(w,p+d):continue
    var side:=Vector2i(-d.y,d.x)
    var row:Array=[p,p+d+side,p+side,p+d+side*2,p+side*2]
    if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q)):
     shore=row;break
   if not shore.is_empty():break
  if not ck(not shore.is_empty(),"natural shore with workshop frontage"):done();return
  var kit:="ECO_BUILD_STOVE" if thermal else "ECO_BUILD_BATTERY"
  stock(w,a,{kit:1,"ECO_WOOD":4} if thermal else {kit:1,"ECO_BUILD_BALL_PRESS":1})
  a.cell=w.xy(shore[4])
  if not thermal and not ck(B.place(w,a,"ECO_BUILD_BALL_PRESS",shore[3],shore[4],false,who),"real workshop load"):done();return
  a.cell=w.xy(shore[2])
  if not ck(B.place(w,a,kit,shore[1],shore[2],false,who),"shore equipment"):done();return
  Session.configure_remote_habitat(w)
  if not ck(w.habitat_records.has(uid) and not w.animals.has(uid),"worker begins in coarse habitat"):done();return
  var pet:String=w.spawn("CATERPIE",shore[0],"MALE",false,[],true)
  if not ck(pet!="","partner body"):done();return
  var p:Dictionary=w.animals[pet]
  w.Trainer.bind(w,p,who,"POKEBALL",false,false)
  p.activity="rest";p.energy=100.0;p.hunger=0.0;p.thirst=0.0
  p.relationships[uid]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":w.minute}
  var unit=w.individual.unit(p)
  unit.learn_move("EMBER" if thermal else "THUNDERSHOCK");unit.learn_move("SHADOWBALL");p.merge(unit.state,true)
  Session.configure_remote_habitat(w)
  if not ck(w.animals.has(uid) and w.animals.has(pet) and not w.habitat_records.has(uid) and not w.habitat_records.has(pet),"detached skill users stay with physical executor"):done();return
  var cell:Dictionary=B.layer_at(w,shore[1],2)
  var before:int=w.SkillWork.Stamina.units(p)
  if thermal:
   var plan:=Settlement.next_step(w,a,"ECO_CHARCOAL",{},3)
   var port:String=B.thermal_port(w,shore[1])
   if not ck(plan.get("heat_site","")==cell.id,"fuel shortage identifies real stove"):done();return
   if not residual:
    var heat:int=w.AmbientTransport.node_amount(w,port,"heat")
    ck(w.HumanNPC.supply_step(w,a,plan,5)==5 and w.SkillWork.Stamina.units(p)<before and w.AmbientTransport.node_amount(w,port,"heat")>heat,"paid partner heat reaches station")
    ck(not B.lit(w,cell) and E.counts(w,who).ECO_WOOD==4,"partial heat cannot ignite or take ingredients")
    ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"thermal transfer reloads")
    done();return
   # Start one unit below a full cycle across the two thermal nodes.
   var source:Vector2i=shore[0]+(shore[1]-shore[2])
   var water:String=w.key(source)
   var cost:int=3*w.AmbientTransport.FUEL_HEAT
   var stored:int=w.AmbientTransport.node_amount(w,port,"heat")+w.AmbientTransport.node_amount(w,water,"heat")
   w.AmbientTransport.absorb(w,{"kind":"quench","cell":w.xy(source),"energy":2*cost-stored-1})
   var prior:int=w.SkillWork.Stamina.units(p)
   ck(w.HumanNPC.supply_step(w,a,plan,4)==0 and w.SkillWork.Stamina.units(p)==prior,"short budget denies release")
   var duration:int=w.HumanNPC.supply_step(w,a,plan,5)
   ck(duration==5 and w.SkillWork.Stamina.units(p)<prior and B.usable_heat(w,cell)==cost,"paid release completes heat requirement")
   var ignite:=Settlement.next_step(w,a,"ECO_CHARCOAL",{},3)
   var total:int=w.AmbientTransport.node_amount(w,port,"heat")
   ck(ignite.get("external_heat",false) and w.HumanNPC.supply_step(w,a,ignite,5)==5 and B.lit(w,cell) and total-w.AmbientTransport.node_amount(w,port,"heat")==cost and E.counts(w,who).ECO_WOOD==4,"stove pays one complete cycle without burning recipe stock")
   done();return
  var ok:bool=w.HumanNPC.industry_work(w,a)==5
  ck(ok and cell.building.charge>0 and w.SkillWork.Stamina.units(p)<before,"willing partner charges workshop battery")
  ck(ok and int(w.totals.get("ambient_charge_sink",0))==int(cell.building.charge)*12,"actual conversion paid")
  ck(ok and Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"workshop and payment restore")
  done();return
 if "--decision" in OS.get_cmdline_user_args():
  var brain=w.HumanNPC.Brain
  for row in w.HumanNPC.S.MineralCatalog.ROWS.values():
   ck("ore" in w.HumanNPC.S.material_sources(row.item),"catalog source "+row.item)
  ck(not w.HumanNPC.native_goal(a,w.trainers),"ordinary resident eligible for coarse work")
  stock(w,a,{"POKEBALL":1})
  Session.configure_remote_habitat(w)
  ck(w.HumanNPC.native_goal(a,w.trainers) and w.animals.has(uid) and not w.habitat_records.has(uid),"recruitment retains physical owner")
  for role in ["resident","merchant","medical","industry","trainer"]:
   a.human_mind.occupation={"region":region,"role":role,"door":[-1,-1]}
   ck(Settlement.commercial_reserve(w,a,"POKEBALL")==1 and not w.HumanNPC.supply_work(w,a,{},{}),"no speculative stock or shop rights for "+role)
  for ore in ["ECO_RAW_STONE","ECO_LIMESTONE","ECO_BASALT"]:
   var step:Dictionary=brain.next_step("ECO_STONE",1,{ore:3},{},E.RECIPES,E.GOODS,B.TYPES)
   ck(step.kind=="craft" and E.RECIPES[step.recipe]["in"].has(ore),"funded "+ore)
  ck(brain.next_step("ECO_STONE",1,{},{},E.RECIPES,E.GOODS,B.TYPES).kind=="collect","direct material fallback")
  w.HumanNPC.wait_for_change(w,a)
  ck(a.human_due>w.minute+60 and w.HumanNPC.valid(w,a,w.trainers,w.minute),"long idle deadline is valid")
  w.HumanNPC.notify_change(w,"human_storage_transfer",uid,{"owner":who})
  ck(a.human_due==w.minute+5 and not a.human_mind.has("idle_review"),"inventory interrupts sleep")
  done();return
 if "--heat" in OS.get_cmdline_user_args():
  var fire:="ECO_BUILD_FIRE"
  var stove:="ECO_BUILD_STOVE"
  stock(w,a,{fire:1,stove:1,"ECO_WOOD":6})
  if not ck(B.place(w,a,fire,site[0],site[2],false,who) and B.place(w,a,stove,site[3],site[2],false,who),"two real heat providers"):done();return
  var far=Macro.Ledger.new(w.snapshot(),region)
  if not ck(far.load_identity(),"heat ledger"):done();return
  for world in [w,far]:
   var actor:Dictionary=world.animals[uid]
   var r:Dictionary=B.layer_at(world,site[3],2)
   var port:String=B.thermal_port(world,site[3])
   var heat:int=3*world.AmbientTransport.FUEL_HEAT
   world.AmbientTransport.add_node(world,port,"heat",heat)
   var plan:=Settlement.next_step(world,actor,"ECO_CHARCOAL",{},3)
   ck(plan.kind=="fuel" and plan.get("uid","")==r.id and plan.get("external_heat",false),"select residual over cold original")
   world.AmbientTransport.add_node(world,port,"heat",-heat)
   ck(world.HumanNPC.supply_step(world,actor,plan,5)==0 and E.counts(world,who).ECO_WOOD==6,"stale heat cannot consume recipe stock")
   world.AmbientTransport.add_node(world,port,"heat",heat)
   ck(world.HumanNPC.supply_step(world,actor,plan,5)==5 and B.lit(world,r) and world.AmbientTransport.node_amount(world,port,"heat")==0,"exact heat consumed once")
   ck(world.HumanNPC.supply_step(world,actor,plan,5)==0 and B.lit(world,r) and E.counts(world,who).ECO_WOOD==6,"duplicate ignition cannot extinguish")
  done();return
 if "--energy" in OS.get_cmdline_user_args():
  var N=w.HumanNPC
  stock(w,a,{"ECO_BUILD_BATTERY":1,"ECO_BUILD_GENERATOR":1,"ECO_BUILD_ELECTRONICS":1,"ECO_CHARCOAL":2})
  a.cell=w.xy(site[3])
  if not ck(B.place(w,a,"ECO_BUILD_BATTERY",site[1],site[3],false,who),"place physical buffer"):done();return
  a.cell=w.xy(site[2])
  if not ck(B.place(w,a,"ECO_BUILD_GENERATOR",site[0],site[2],false,who) and B.place(w,a,"ECO_BUILD_ELECTRONICS",site[3],site[2],false,who),"wire source and workshop"):done();return
  var far=Macro.Ledger.new(w.snapshot(),region)
  if not ck(far.load_identity(),"remote energy catalog"):done();return
  for world in [w,far]:
   var body:Dictionary=world.animals[uid]
   var cell:Dictionary=B.layer_at(world,site[1],2)
   var gen:Dictionary=B.layer_at(world,site[0],2)
   var machine:Dictionary=B.layer_at(world,site[3],2)
   var stock_before:Dictionary=E.counts(world,who)
   var cost:int=B.TYPES[B.type_of(machine)].demand
   var charge:int=cost*int(B.TYPES[B.type_of(cell)].ambient_capture.ratio)
   world.AmbientTransport.add(world,site[1],"charge",charge)
   ck(B.capture_ambient(world,cell)==cost and B.capture_ambient(world,cell)==0,"finite residual converted once")
   ck(Settlement.power_plan(world,body,machine,{},stock_before).kind=="power_wait" and N.industry_work(world,body,5)==0 and not B.lit(world,gen),"stored energy defers both fuel paths")
   world.minute+=60
   B.power_hourly(world)
   ck(B.power_active(world,machine) and cell.building.charge==0 and E.counts(world,who)==stock_before,"actual battery powers workshop without charcoal")
   var step:=Settlement.power_plan(world,body,machine,{},stock_before)
   gen.building.builder="trainer:player"
   ck(step.kind=="power_fuel" and not N.power_step(world,body,step) and E.counts(world,who)==stock_before,"changed ownership invalidates pending action")
   gen.building.builder=who
   ck(N.industry_work(world,body,5)==5 and B.lit(world,gen) and not E.counts(world,who).has("ECO_CHARCOAL"),"exhaustion triggers paid fallback")
   var output:int=B.source_output(world,gen,world.minute,world.minute+30)
   ck(output==int(B.TYPES[B.type_of(gen)].generate)/2,"partial interval pays only elapsed output")
  done();return
 if "--upkeep" in OS.get_cmdline_user_args():
  var N=w.HumanNPC
  var kit:="ECO_BUILD_SOLAR_PANEL"
  stock(w,a,{kit:1,"ECO_RAW_METAL":2})
  a.human_mind.erase("occupation")
  if not ck(B.place(w,a,kit,site[0],site[2],false,who),"paid ambient source"):done();return
  var panel:Dictionary=B.layer_at(w,site[0],2)
  ck(N.industry_sites(w,a).is_empty(),"no fuel job for healthy ambient source")
  panel.building.hp=20
  var far=Macro.Ledger.new(w.snapshot(),region)
  if not ck(far.load_identity(),"remote catalog"):done();return
  for world in [w,far]:
   var worker:Dictionary=world.animals[uid]
   var r:Dictionary=world.resources[panel.id]
   var labor:Dictionary={uid:5}
   var before:float=worker.energy
   ck(N.industry_work(world,worker,4)==0 and r.building.hp==20,"short labor cannot repair")
   r.building.builder="trainer:public_works"
   ck(N.industry_sites(world,worker).is_empty(),"unowned station excluded")
   r.building.builder=who
   var spent:int=N.choose_work(world,worker,5,labor if world==far else null,false)
   if world==far:N.settle_work(world,labor,worker,spent,5)
   ck(spent==5 and r.building.hp==50 and worker.energy<before and E.counts(world,who).ECO_RAW_METAL==1,"unassigned owner selects paid repair")
   ck(N.industry_sites(world,worker).is_empty(),"repair ends at restored service threshold")
  ck(a.energy==far.animals[uid].energy and E.counts(w,who)==E.counts(far,who),"same energy and materials")
  done();return
 if "--kits" in OS.get_cmdline_user_args():
  var N=w.HumanNPC
  var kit:="ECO_BUILD_STOVE"
  var goal:="ECO_BUILD_FIRE"
  stock(w,a,{kit:1,"ECO_WOOD":6})
  var step:=Settlement.next_step(w,a,"ECO_CHARCOAL",{},16,1,{}, {})
  ck(step.kind=="place" and step.item==kit,"recursive plan uses carried heat station")
  ck(Settlement.next_step(w,a,goal,{},16,1,{},{}).kind!="ready","exact inventory goal remains exact")
  ck(N.Brain.station_kit(goal,{kit:1},B.TYPES,{kit:1})==goal,"reserve exact vacancy")
  a.human_mind.procurement={"item":kit,"quantity":1,"region":region}
  ck(Settlement.next_step(w,a,"ECO_CHARCOAL",{},16,1,{},{}).get("item","")!=kit and N.supply_step(w,a,step,5)==0,"reserved kit cannot be planned or spent")
  a.human_mind.erase("procurement")
  var p:Vector2i=site[0]
  var civic=Macro.Ledger.new(w.snapshot(),region)
  if not ck(civic.load_identity(),"public kit catalog"):done();return
  var worker:Dictionary=civic.animals[uid]
  var center:Vector2i=site[2]
  var room:Dictionary={"door":civic.xy(center+2*Vector2i.DOWN),"rect":[center.x-2,center.y-2,5,5],"devices":[goal]}
  civic.totals.kanto_urban_v1=[room]
  worker.human_mind.occupation={"role":"medical","door":room.door,"region":region}
  ck(N.utility_work(civic,worker,5)==5 and not E.counts(civic,who).has(kit),"public replacement spends real alternative")
  var survey:Dictionary={}
  N.survey_workplace(civic,room,center,survey)
  ck(survey.missing.is_empty() and N.utility_work(civic,worker,5)==0,"new public title covers vacancy once")
  var task:="lost:"+goal+":"+str(p.x)+":"+str(p.y)
  N.Brain.remember(a.human_mind,task,false,region,w.minute)
  var far=Macro.Ledger.new(w.snapshot(),region)
  if not ck(far.load_identity(),"detached kit catalog"):done();return
  for world in [w,far]:
   var body:Dictionary=world.animals[uid]
   ck(N.maintenance(world,body,E.counts(world,who),5,null)==5,"rebuild using paid equivalent")
   var built:Dictionary=B.layer_at(world,p,2)
   ck(B.type_of(built)==kit and built.building.builder==who and not E.counts(world,who).has(kit),"kit spent once with real ownership")
   ck(not body.human_mind.memories.any(func(m):return m.task==task),"close fulfilled loss")
   var fuel:=Settlement.next_step(world,body,"ECO_CHARCOAL",{},3)
   ck(fuel.kind=="fuel" and fuel.uid==built.id and N.supply_step(world,body,fuel,5)==5 and E.counts(world,who).ECO_WOOD==4,"fuel actual substitute once")
  ck(E.counts(w,who)==E.counts(far,who) and a.energy==far.animals[uid].energy,"near and far material and labor match")
  done();return
 if "--sale" in OS.get_cmdline_user_args():
  stock(w,a,{"ECO_BUILD_BALL_PRESS":1})
  if not ck(B.place(w,a,"ECO_BUILD_BALL_PRESS",site[0],site[2],false,who),"place idle factory"):done();return
  var plant:Dictionary=B.layer_at(w,site[0],2)
  var recipe:Dictionary=E.RECIPES[B.setting(plant).recipe]
  w.minute+=2880
  var peer:String=w.spawn("HUMAN",site[1],"MALE",false,[],true)
  var b:Dictionary=w.animals[peer]
  b.age=2880;b.stage_age=2880;b.energy=100.0;b.hunger=0.0;b.thirst=0.0;b.stress=0.0;b.sleep_pressure=0.0
  for pair in [[a,b],[b,a]]:pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
  a.human_mind.aim="GREATBALL"
  b.human_due=w.minute+60;b.human_mind.idle_review=b.human_due
  stock(w,b,{"BLUEAPRICORN":1,"ECO_REFINED_METAL":1})
  var work:Dictionary={peer:5}
  ck(not w.HumanNPC.sell_idle(w,a,plant,recipe,work,{}) and plant.building.builder==who and work[peer]==5,"cannot spend first batch as payment")
  stock(w,b,{"ECO_REFINED_METAL":90})
  var buyer:=Settlement.owner(b)
  var total:int=E.counts(w,buyer).ECO_REFINED_METAL
  var state:Dictionary=w.snapshot()
  var far=Macro.Ledger.new(state,region)
  if not ck(far.load_identity(),"load detached catalog"):done();return
  var remote_work:Dictionary={peer:5}
  ck(not w.HumanNPC.sell_idle(w,a,plant,recipe,work,{"deliveries":{},"reserved":{plant.id:{"ECO_WOOD":1}}}) and plant.building.builder==who,"reserved payroll prevents title transfer")
  stock(far,far.animals[uid],{"BLUEAPRICORN":1,"ECO_REFINED_METAL":1})
  far.animals[peer].human_mind.aim="GREATBALL"
  ck(not w.HumanNPC.sell_idle(far,far.animals[uid],far.resources[plant.id],recipe,remote_work,{}) and remote_work[peer]==5,"owner can repurpose before selling")
  far=Macro.Ledger.new(w.snapshot(),region)
  if not far.load_identity():done();return
  ck(w.HumanNPC.sell_idle(far,far.animals[uid],far.resources[plant.id],recipe,remote_work,{}) and far.resources[plant.id].building.builder==buyer and remote_work[peer]==0,"same sale in detached ledger")
  ck(w.HumanNPC.sell_idle(w,a,plant,recipe,work,{}) and plant.building.builder==buyer,"buy for alternative recipe")
  var paid:int=E.counts(w,who).get("ECO_REFINED_METAL",0)
  ck(paid>0 and total-paid==E.counts(w,buyer).get("ECO_REFINED_METAL",0) and total>paid,"conserve payment and next batch")
  ck(work[peer]==0 and b.human_due==w.minute+5 and not b.human_mind.has("idle_review"),"charge idle buyer once")
  ck(not w.HumanNPC.sell_idle(w,a,plant,recipe,work,{}),"seller cannot resell")
  ck(E.counts(far,buyer)==E.counts(w,buyer) and E.counts(far,who)==E.counts(w,who),"near and far settle identical stock")
  w.minute+=5
  ck(w.HumanNPC.industry_work(w,b)==5 and B.setting(plant).recipe=="legacy_greatball","buyer actually reconfigures machine")
  var reload=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
  ck(reload!=null and reload.resources[plant.id].building.builder==buyer and E.counts(reload,buyer)==E.counts(w,buyer),"title and payment survive reload")
  done();return
 stock(w,a,{"ECO_BUILD_ELECTRONICS":1,"ECO_BUILD_GENERATOR":1,"ECO_CHARCOAL":2,"ECO_WIRE":2,"ECO_INSULATOR":1,"ECO_METAL_PLATE":1})
 ck(B.place(w,a,"ECO_BUILD_ELECTRONICS",site[0],site[2],false,who),"native physical workshop placement")
 var workshop:Dictionary=B.layer_at(w,site[0],2)
 if not ck(not workshop.is_empty(),"original station identity"):done();return
 var step:=Settlement.next_step(w,a,"ECO_CIRCUIT")
 ck(step.kind=="place_power" and step.anchor==workshop.id,"planner identifies actual unpowered workshop")
 ck(not E.complete(w,a.human_equipment,a,"circuit",false,who,w.pos(a.cell)).ok,"no free powered production")
 # Use the same actual actor movement and placement entry as NPC executor.
 var moved:=false
 for attempt in range(80):
  if a.has("rt_walk"):
   for tick in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:
   step=Settlement.next_step(w,a,"ECO_CIRCUIT")
   if step.kind!="place_power":break
   w.HumanNPC.power_step(w,a,step)
  moved=true
 var sources:Array=[]
 for id in B.connected(w,workshop,B.power_connected):
  if B.power_role(w.resources[id])=="source":sources.append(w.resources[id])
 if not ck(sources.size()==1 and moved and w.Trainer.bag(w,who).quantity("ECO_BUILD_GENERATOR")==0,"worker actually places connected generator from real bag"):done();return
 var gen:Dictionary=sources[0]
 for attempt in range(80):
  step=Settlement.next_step(w,a,"ECO_CIRCUIT")
  if step.kind!="power_fuel":break
  if a.has("rt_walk"):
   for tick in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:w.HumanNPC.power_step(w,a,step)
 ck(B.lit(w,gen) and w.Trainer.bag(w,who).quantity("ECO_CHARCOAL")==0,"real fuel consumed in connected source")
 ck(Settlement.next_step(w,a,"ECO_CIRCUIT").kind=="power_wait" and not B.power_active(w,workshop),"planner waits for hourly native electricity")
 w.minute+=60;B.power_hourly(w)
 ck(B.power_active(w,workshop) and Settlement.next_step(w,a,"ECO_CIRCUIT").kind=="craft","finite generated electricity enables original recipe")
 # The observer must not occupy the same physical cell as the worker.
 var view:=Vector2i(-1,-1)
 for y in range(3,10):
  for x in range(3,10):
   var q:=Vector2i(x,y)
   if w.distance(q,w.pos(a.cell))>=4 and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):view=q;break
  if view.x>=0:break
 w.player_obstacle=view;a.human_due=w.minute
 for attempt in range(80):
  if not a.human_job.is_empty():break
  if a.has("rt_walk"):
   for tick in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:
   a.human_due=w.minute
   w.HumanNPC.execute(w,a,"ECO_CIRCUIT")
 ck(not a.human_job.is_empty() and a.human_job.get("recipe","")=="circuit","ordinary NPC starts paid electronic work")
 if not a.human_job.is_empty():
  var due:int=a.human_job.due;var job:Dictionary=a.human_job.duplicate(true);var held:Dictionary=w.Trainer.bag(w,who).snapshot()
  ck(w.task_calendar.lane("human_work").members.get(a.uid,-1)==due,"real craft owns exactly one due index")
  var inflight=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
  ck(inflight!=null and inflight.task_calendar.lane("human_work").members.get(a.uid,-1)==due,"in-flight native job rebuilds exact calendar on restore")
  if inflight!=null:
   var interrupted:Dictionary=inflight.animals[a.uid]
   var interrupted_bag:Dictionary=inflight.Trainer.bag(inflight,who).snapshot()
   inflight.HumanNPC.advance(inflight,{}, {a.uid:true})
   ck(interrupted.human_job.is_empty() and not inflight.task_calendar.lane("human_work").members.has(a.uid) and inflight.Trainer.bag(inflight,who).snapshot()==interrupted_bag,"interruption cancels due task without input or output debit")
  if due>w.minute+5:w.minute=due-5
  var ready:Dictionary={a.uid:true};w.HumanNPC.advance(w,ready,{a.uid:true})
  ck(ready.is_empty() and a.human_job==job and w.Trainer.bag(w,who).snapshot()==held,"incomplete production consumes no inputs and never enters new work planning")
  w.minute=due;ready={a.uid:true};w.HumanNPC.advance(w,ready,{a.uid:true})
  var complete:Dictionary=w.Trainer.bag(w,who).snapshot()
  w.HumanNPC.advance(w,{a.uid:true},{})
  ck(ready.is_empty() and a.human_job.is_empty() and w.Trainer.bag(w,who).snapshot()==complete,"due task completes once without same-minute new production")
  ck(not w.task_calendar.lane("human_work").members.has(a.uid),"completed work has no orphan deadline")
 ck(w.Trainer.bag(w,who).quantity("ECO_CIRCUIT")==2 and w.Trainer.bag(w,who).quantity("ECO_WIRE")==0 and w.Trainer.bag(w,who).quantity("ECO_INSULATOR")==0 and w.Trainer.bag(w,who).quantity("ECO_METAL_PLATE")==0,"actual native electronic production conserves input")
 var state:Dictionary=w.snapshot()
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))
 ck(restored!=null and restored.Trainer.bag(restored,who).quantity("ECO_CIRCUIT")==2 and B.power_active(restored,restored.resources[workshop.id]),"native reload preserves powered workshop and finished goods")
 # A genuine seven-resident group unlocks the next physical industry.
 var group_people:Array=[a]
 for radius in range(4,7):
  if group_people.size()>=7:break
  for y in range(-radius,radius+1):
   if group_people.size()>=7:break
   for x in range(-radius,radius+1):
    if absi(x)+absi(y)!=radius:continue
    var q:Vector2i=w.pos(a.cell)+Vector2i(x,y)
    if not w.walkable(q) or w.resource_at(q)!="" or q==w.player_obstacle or not w.SpatialMotion.player_clear(w,q,q):continue
    var id:String=w.spawn("HUMAN",q,"MALE",false,[],true)
    if id=="":continue
    var person:Dictionary=w.animals[id]
    person.age=2880;person.stage_age=2880;person.energy=100.0;person.hunger=0.0;person.thirst=0.0;person.stress=0.0;person.sleep_pressure=0.0
    group_people.append(person)
    if group_people.size()>=7:break
 if not ck(group_people.size()==7,"seven actual local residents"):done();return
 for person in group_people.slice(1):
  for pair in [[person,a],[a,person]]:
   pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 var group:String=w.Tribes.create(w,a,group_people[1])
 if not ck(group!="","real industrial settlement"):done();return
 for person in group_people.slice(2):ck(w.Tribes.admit(w,group,person),"native member admission")
 var g:Dictionary=w.tribes[group]
 g.leader=a.uid;g.leader_since=w.minute;g.territory=a.cell.duplicate()
 ck(w.Tribes.Diplomacy.prioritize(w,a,"ECO_BUILD_BALL_PRESS"),"actual leader chooses unlocked industry")
 stock(w,a,{"ECO_METAL_PLATE":4,"ECO_MOTOR":1,"ECO_GEAR":2,"ECO_CHIP":1})
 a.human_due=w.minute;a.energy=95.0;a.hunger=0.0;a.thirst=0.0
 if "--wake" in OS.get_cmdline_user_args():
  var job:Dictionary=Settlement.plan(w,g,[uid])
  if not ck(job.get("worker")==uid,"existing public project assigned"):done();return
  var supplier:Dictionary=group_people[1]
  var other:Dictionary=group_people[2]
  for world in [w,Macro.Ledger.new(w.snapshot(),region)]:
   if not world.has_method("advance_realtime") and not ck(world.load_identity(),"remote identities"):done();return
   var worker:Dictionary=world.animals[uid]
   var observer:Dictionary=world.animals[other.uid]
   world.HumanNPC.wait_for_change(world,worker)
   world.HumanNPC.wait_for_change(world,observer)
   var prior:int=observer.human_due
   world.HumanNPC.notify_change(world,"human_material_collected","",{"owner":Settlement.owner(supplier),"item":"ECO_GEAR"})
   ck(worker.human_due==world.minute+5 and not worker.human_mind.has("idle_review"),"project worker wakes on member supply")
   ck(observer.human_due==prior and observer.human_mind.has("idle_review"),"unrelated group member sleeps")
  done();return
 var snapshot:Dictionary=w.snapshot()
 var remote=Macro.Ledger.new(snapshot,region)
 var finished:=false
 for minute in [700,720,740,760]:
  remote.minute=minute;snapshot.minute=minute
  if minute%60==0:B.power_hourly(remote)
  var work:Dictionary={uid:20}
  Macro.human_settlement_work(snapshot,remote,work)
  if minute==700:
   var partial:Dictionary=snapshot.tribes[group].get("human_work",{})
   ck(partial.get("goal","")=="ECO_BUILD_BALL_PRESS" and partial.get("progress",0)==20 and snapshot.trainers[who].bag.get("ECO_CIRCUIT",0)==2 and work[uid]==0,"dormant industrial partial labor and intact inputs")
   ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(snapshot)))!=null,"partial powered industrial work natively reloads")
  if snapshot.trainers[who].bag.get("ECO_BUILD_BALL_PRESS",0)==1:
   finished=true
   ck(snapshot.trainers[who].bag.get("ECO_CIRCUIT",0)==0 and snapshot.trainers[who].bag.get("ECO_CHIP",0)==0 and snapshot.trainers[who].bag.get("ECO_METAL_PLATE",0)==0,"actual dormant full machine recipe consumes components")
   break
 ck(finished,"dormant industrial production completes original ball press")
 var copy=Session.restore_native(region,JSON.parse_string(JSON.stringify(snapshot)))
 ck(copy!=null and copy.Trainer.bag(copy,who).quantity("ECO_BUILD_BALL_PRESS")==1,"completed native machine stock persists")
 if not finished:done();return
 # Actual dormant placement of the finished machine beside the native grid.
 var press:Dictionary={}
 for minute in range(760,900,20):
  remote.minute=minute;snapshot.minute=minute
  if minute%60==0:B.power_hourly(remote)
  var work:Dictionary={uid:20}
  Macro.human_settlement_work(snapshot,remote,work)
  for r in snapshot.resources.values():
   if B.type_of(r)=="ECO_BUILD_BALL_PRESS" and r.building.get("builder","")==who:press=r;break
  if not press.is_empty():break
 if not ck(not press.is_empty() and snapshot.trainers[who].bag.get("ECO_BUILD_BALL_PRESS",0)==0,"dormant worker places actual finished machine"):done();return
 ck(B.connected(remote,press,B.power_connected).has(workshop.id),"placed assembler joins actual electrical component")
 var rr=Session.restore_native(region,JSON.parse_string(JSON.stringify(snapshot)))
 if not ck(rr!=null,"placed machine reloads natively"):done();return
 var actor:Dictionary=rr.animals[uid];var box:Dictionary=rr.resources[press.id]
 var gen2:Dictionary=rr.resources[gen.id]
 # Give only actual finite raw supplies; machine must get them via its own
 # worker, then the original hourly assembler spends both inputs.
 stock(rr,actor,{"ECO_CHARCOAL":2,"REDAPRICORN":1,"ECO_RAW_METAL":1})
 actor.energy=98.0;actor.hunger=0.0;actor.thirst=0.0
 rr.minute=maxi(rr.minute,780)
 var saw_supply:=false;var saw_output:=false
 # Advance the real ecological deadline by five minutes, not by a full
 # hour on every pending movement. Native power owner settles hourly.
 for attempt in range(100):
  if box.building.storage.get("POKEBALL",0)==1:saw_output=true
  if actor.has("rt_walk"):
   for tick in range(100):
    if not actor.has("rt_walk"):break
    rr.Motor.advance_walk(rr,actor,2)
  else:rr.HumanNPC.industry_work(rr,actor)
  var stored:Dictionary=box.building.storage
  if stored.get("REDAPRICORN",0)==1 and stored.get("ECO_RAW_METAL",0)==1:saw_supply=true
  if stored.get("POKEBALL",0)==1:saw_output=true
  if rr.Trainer.bag(rr,who).quantity("POKEBALL")>0:break
  rr.minute+=5
  if rr.minute%60==0:B.facility_hourly(rr)
 ck(saw_supply,"resident supplies configured machine with actual fruit and metal")
 ck(saw_output and rr.recent_events("building_automatic_craft").any(func(e):return e.data.id==box.id),"native powered machine produces real ball")
 ck(rr.Trainer.bag(rr,who).quantity("POKEBALL")==1 and rr.Trainer.bag(rr,who).quantity("REDAPRICORN")==0 and rr.Trainer.bag(rr,who).quantity("ECO_RAW_METAL")==0 and box.building.storage.get("POKEBALL",0)==0,"owner retrieves output and inputs conserved")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(rr.snapshot())))!=null,"finished automatic industry persists")
 done()

func partial_craft():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native industrial region"):done();return
 var B=w.Entities.Buildings;var N=w.HumanNPC
 var at:=Vector2i(-1,-1)
 for y in range(8,65):
  for x in range(8,65):
   var p:=Vector2i(x,y)
   if w.walkable(p) and w.walkable(p+Vector2i.RIGHT) and w.resource_at(p)=="" and w.resource_at(p+Vector2i.RIGHT)=="" and w.SpatialMotion.player_clear(w,p,p) and w.SpatialMotion.player_clear(w,p+Vector2i.RIGHT,p+Vector2i.RIGHT):at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"real adjacent production site"):done();return
 w.minute=600
 var uid:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 if not ck(uid!="","actual worker"):done();return
 var a:Dictionary=w.animals[uid];a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 var who:=Settlement.owner(a)
 stock(w,a,{"ECO_BUILD_FIRE":1,"ECO_WOOD":6})
 var here:=w.pos(a.cell)
 if not ck(B.place(w,a,"ECO_BUILD_FIRE",here+Vector2i.RIGHT,here,false,who),"paid fire placement"):done();return
 var fire:Dictionary=B.layer_at(w,here+Vector2i.RIGHT,2)
 if not ck(not fire.is_empty() and B.operate(w,a,fire,here,"fuel",who),"paid fuel"):done();return
 var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var ledger=Macro.Ledger.new(state,region);var remote:Dictionary=state.animals[uid]
 if not ck(ledger.load_identity(),"existing ledger identity loaded"):done();return
 var initial:float=remote.energy
 ck(N.paid_craft(ledger,remote,"charcoal",4)==0,"insufficient labor cannot begin")
 if not ck(N.paid_craft(ledger,remote,"charcoal",5)==5 and remote.human_mind.get("personal_work",{}).get("progress",0)==5 and int(state.trainers[who].bag.get("ECO_WOOD",0))==4 and int(state.trainers[who].bag.get("ECO_CHARCOAL",0))==0,"first paid slice no output or recipe debit"):done();return
 ck(N.continue_personal_craft(ledger,remote,5)==0,"same boundary cannot double count")
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))
 if not ck(restored!=null and restored.animals[uid].human_mind.personal_work.progress==5,"native partial receipt restore"):done();return
 # Reject forged completed progress rather than treating it as paid time.
 var invalid:Dictionary=state.duplicate(true)
 invalid.animals[uid].human_mind.personal_work.progress=30
 ck(Session.restore_native(region,invalid)==null,"forged full progress rejected")
 # The existing native job resumes only the unpaid portion after wake.
 var near_world=Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))
 if not ck(near_world!=null,"separate native wake branch"):done();return
 var near_actor:Dictionary=near_world.animals[uid]
 near_world.minute+=5
 ck(N.continue_personal_craft(near_world,near_actor,-1)==25 and near_actor.human_job.due==near_world.minute+25 and not near_actor.human_mind.has("personal_work"),"native wake resumes only unpaid minutes")
 near_world.minute=int(near_actor.human_job.due)
 N.finish(near_world,near_actor)
 ck(near_actor.human_job.is_empty() and near_world.Trainer.bag(near_world,who).quantity("ECO_CHARCOAL")==2 and near_world.Trainer.bag(near_world,who).quantity("ECO_WOOD")==0,"resumed native job exact one conversion")
 state=JSON.parse_string(JSON.stringify(restored.snapshot()));ledger=Macro.Ledger.new(state,region);remote=state.animals[uid]
 if not ck(ledger.load_identity(),"restored ledger identity loaded"):done();return
 for i in range(5):
  ledger.minute+=5;state.minute=ledger.minute
  ck(N.continue_personal_craft(ledger,remote,5)==5,"next paid slice "+str(i))
 ck(not remote.human_mind.has("personal_work") and int(state.trainers[who].bag.get("ECO_WOOD",0))==0 and int(state.trainers[who].bag.get("ECO_CHARCOAL",0))==2 and remote.energy<initial,"exact full recipe materials and stamina paid once")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"completed production native restore")
 done()
