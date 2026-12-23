extends "res://tools/qa_world_market_dec13.gd"
func run():
 if "--funded-native-prep" in OS.get_cmdline_user_args():funded_native_prep();return
 if "--funded-industry" in OS.get_cmdline_user_args() or "--funded-material" in OS.get_cmdline_user_args():funded_industry();return
 if "--funded-trace" in OS.get_cmdline_user_args():funded_trace();return
 var region:="1,9";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"actual native city with public utilities"):done();return
 var N=w.HumanNPC;var B=w.Entities.Buildings;var T=w.Trainer
 var worker:Dictionary={}
 for a in w.animals.values():
  if a.alive and a.species_id=="HUMAN" and a.human_mind.get("occupation",{}).get("role","")=="medical":
   worker=a;break
 if not ck(not worker.is_empty(),"real medical worker from city founding"):done();return
 var job:Dictionary=worker.human_mind.occupation;var room:Dictionary={}
 for row in w.totals.kanto_urban_v1:
  if w.pos(row.door)==w.pos(job.door):room=row;break
 if not ck(not room.is_empty(),"original medical workplace"):done();return
 var rect:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3]))
 var load_site:Dictionary={}
 for r in w.resources.values():
  if r.kind=="structure" and rect.has_point(w.pos(r.cell)) and B.TYPES[B.type_of(r)].get("service","")=="heal":
   load_site=r;break
 if not ck(not load_site.is_empty() and B.connected(w,load_site,B.power_connected).size()>1,"actual public healer and connected electrical nodes"):done();return
 worker.energy=100.0;worker.hunger=0.0;worker.thirst=0.0;worker.stress=0.0;worker.sleep_pressure=0.0
 var who:=Settlement.owner(worker)
 stock(w,worker,{"ECO_BUILD_GENERATOR":1,"ECO_CHARCOAL":4,"ECO_METAL_PLATE":1})
 # Choose real daylight deficit, not edited generation/charge.
 var found:=false
 for minute in range(420,1081,60):
  w.minute=minute
  if not Settlement.eligible(w,worker):continue
  var plan:=Settlement.power_plan(w,worker,load_site,B.station_catalog(w,w.pos(worker.cell),24),Settlement.inventory(w,worker))
  if plan.kind=="place_power":found=true;break
 if not ck(found,"real solar network insufficient at eligible work time"):done();return
 print("PUBLIC_GRID_INITIAL ",w.minute," ",worker.cell," ",room.door," ",load_site.cell," ",B.connected(w,load_site,B.power_connected))
 if "--assembly-ready" in OS.get_cmdline_user_args():
  # Independent controlled recipe fixture; no grant to the ongoing city.
  var carried=T.bag(w,who);carried.remove("ECO_BUILD_GENERATOR",carried.quantity("ECO_BUILD_GENERATOR"));w.trainers[who].bag=carried.snapshot()
  stock(w,worker,{"ECO_REFINED_METAL":6,"ECO_RAW_METAL":8,"ECO_PLANK":2})
  var state:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(state,region)
  if not ck(ledger.load_identity(),"native funded assembly ledger"):done();return
  var actor:Dictionary=state.animals[worker.uid];var bag_before:Dictionary=state.trainers[who].bag.duplicate(true)
  ck(N.utility_work(ledger,actor,4,{},true)==0 and state.trainers[who].bag==bag_before,"unpaid generator assembly denied")
  for i in range(12):
   var budget:Dictionary={actor.uid:5}
   var spent:int=N.continue_personal_craft(ledger,actor,5) if actor.human_mind.has("personal_work") else N.utility_work(ledger,actor,5,budget,true)
   if spent<=0:break
   ledger.minute+=5;state.minute=ledger.minute
   if int(state.trainers[who].bag.get("ECO_BUILD_GENERATOR",0))==1:break
  ck(int(state.trainers[who].bag.get("ECO_BUILD_GENERATOR",0))==1,"funded original generator assembled by paid labor")
  ck(int(state.trainers[who].bag.get("ECO_REFINED_METAL",0))==0 and int(state.trainers[who].bag.get("ECO_RAW_METAL",0))==0 and int(state.trainers[who].bag.get("ECO_PLANK",0))==0,"original recipe exactly consumed")
  ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"native assembled generator and costs restore")
  done();return
 var initial:int=T.bag(w,who).quantity("ECO_BUILD_GENERATOR")
 var gen:Dictionary={}
 for i in range(100):
  if worker.has("rt_walk"):
   for tick in range(160):
    if not worker.has("rt_walk"):break
    w.Motor.advance_walk(w,worker,2)
   continue
  for id in B.connected(w,load_site,B.power_connected):
   if B.type_of(w.resources[id])=="ECO_BUILD_GENERATOR":
    gen=w.resources[id];break
  if not gen.is_empty():break
  var n:int=N.utility_work(w,worker)
  if i<10:print("PUBLIC_GRID_STEP ",i," labor=",n," cell=",worker.cell," walk=",worker.get("rt_walk",{}))
 if not ck(not gen.is_empty() and T.bag(w,who).quantity("ECO_BUILD_GENERATOR")==initial-1 and B.near(w,gen,w.pos(worker.cell)),"worker physically installs paid connected generator for public service"):done();return
 ck(not B.power_active(w,load_site) and not B.lit(w,gen),"placement alone cannot create power")
 var state:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(state,region);var budget:Dictionary={worker.uid:4}
 Macro.human_farm_work(state,ledger,budget)
 ck(int(state.trainers[who].bag.get("ECO_CHARCOAL",0))==4 and not B.lit(ledger,state.resources[gen.id]),"remote insufficient paid labor cannot fuel")
 budget[worker.uid]=5
 Macro.human_farm_work(state,ledger,budget)
 ck(budget[worker.uid]==0 and state.trainers[who].bag.get("ECO_CHARCOAL",0)==2 and B.lit(ledger,state.resources[gen.id]),"remote utility worker uses existing budget and pays real fuel")
 ledger.minute+=60;state.minute=ledger.minute;B.power_hourly(ledger)
 ck(B.power_active(ledger,state.resources[load_site.id]),"remote connected generator actually powers original public healer")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"remote power and worker inventory restore natively")
 var before:float=worker.energy
 var reserved:Dictionary=w.snapshot()
 var busy=Macro.Ledger.new(reserved,region)
 if not ck(busy.load_identity(),"reserved fuel snapshot loads"):done();return
 var person:Dictionary=reserved.animals[worker.uid]
 person.human_mind.procurement={"item":"ECO_CHARCOAL","quantity":3,"region":region}
 var machine:Dictionary=reserved.resources[gen.id]
 var plan:Dictionary=Settlement.power_plan(busy,person,reserved.resources[load_site.id],B.station_catalog(busy,busy.pos(person.cell),24),Settlement.inventory(busy,person))
 ck(plan.kind not in ["power_fuel","ready"] and T.bag(busy,who).quantity("ECO_CHARCOAL")==4,"planner excludes reserved fuel without mutating inventory")
 var deficit:Dictionary=Settlement.next_step(busy,person,"ECO_CHARCOAL",{},24,2)
 ck(deficit.kind!="ready","recursive planner excludes promised cargo")
 ck(not B.operate(busy,person,machine,busy.pos(person.cell),"fuel",who) and T.bag(busy,who).quantity("ECO_CHARCOAL")==4 and not B.lit(busy,machine),"fuel cannot consume promised cargo")
 person.human_mind.erase("procurement")
 ck(B.operate(busy,person,machine,busy.pos(person.cell),"fuel",who) and T.bag(busy,who).quantity("ECO_CHARCOAL")==2 and B.lit(busy,machine),"released cargo is usable by the same machine")
 ck(N.utility_work(w,worker)>0 and T.bag(w,who).quantity("ECO_CHARCOAL")==2 and B.lit(w,gen) and worker.energy<before,"near worker pays fuel and real labor energy")
 w.minute+=60;B.power_hourly(w)
 ck(B.power_active(w,load_site),"near identical original power settlement")
 ck(N.utility_work(w,worker)==0 and T.bag(w,who).quantity("ECO_CHARCOAL")==2,"healthy powered workplace does not repeat fuel")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native public power expansion survives same UID restore")
 # A live generator with less than one hour of fuel must acquire its
 # next batch using the existing recipe/collection planner.
 w.minute=int(gen.building.fuel_until)-30
 var old_until:int=gen.building.fuel_until
 var b=T.bag(w,who);b.remove("ECO_CHARCOAL",b.quantity("ECO_CHARCOAL"));w.trainers[who].bag=b.snapshot()
 var next:=Settlement.power_plan(w,worker,load_site,B.station_catalog(w,w.pos(worker.cell),24),Settlement.inventory(w,worker))
 ck(next.kind in ["collect","craft","fuel","place"] and B.lit(w,gen),"live fuel reserve planning before expiry")
 ck(gen.building.fuel_until==old_until and T.bag(w,who).quantity("ECO_CHARCOAL")==0,"planning grants no fuel or extended generation")
 print("FUEL_RESERVE_PLAN ",next)
 done()

func funded_industry():
 var region:="1,9";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native city"):done();return
 var N=w.HumanNPC;var B=w.Entities.Buildings;var T=w.Trainer
 var a:Dictionary={}
 for body in w.animals.values():
  if body.alive and body.species_id=="HUMAN" and body.human_mind.get("occupation",{}).get("role","")=="medical":a=body;break
 if not ck(not a.is_empty(),"native medical resident"):done();return
 var who:=Settlement.owner(a)
 var here:=Vector2i(-1,-1)
 for y in range(90,115):
  for x in range(90,150):
   var p:=Vector2i(x,y)
   if w.walkable(p) and w.SpatialMotion.landing_clear(w,a,p) and B.safe_cell(w,p+Vector2i.RIGHT,"ECO_BUILD_FIRE") and B.safe_cell(w,p+Vector2i.LEFT,"ECO_BUILD_SMELTER"):here=p;break
  if here.x>=0:break
 if not ck(here.x>=0,"legal installed production site"):done();return
 w.minute=600;a.cell=w.xy(here);a.energy=100.0;a.hunger=18.0;a.thirst=10.0;a.sleep_pressure=0.0;a.erase("rt_position")
 var scarce:bool="--funded-material" in OS.get_cmdline_user_args()
 stock(w,a,{"ECO_BUILD_FIRE":1,"ECO_BUILD_SMELTER":1,"ECO_WOOD":2 if scarce else 15,"ECO_RAW_METAL":5})
 if not ck(B.place(w,a,"ECO_BUILD_FIRE",here+Vector2i.RIGHT,here,false,who) and B.place(w,a,"ECO_BUILD_SMELTER",here+Vector2i.LEFT,here,false,who),"actual paid private facilities"):done();return
 var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var ledger=Macro.Ledger.new(state,region)
 if not ck(ledger.load_identity(),"canonical remote ledger"):done();return
 var actor:Dictionary=state.animals[a.uid]
 var ordinary:Dictionary=state.duplicate(true)
 var local=Macro.Ledger.new(ordinary,region)
 if not ck(local.load_identity(),"independent worker fixture"):done();return
 var resident:Dictionary=ordinary.animals[a.uid]
 resident.human_mind.erase("occupation")
 resident.human_mind.aim="ECO_REFINED_METAL"
 if scarce:
  for world in [w,local]:
   var worker:Dictionary=world.animals[a.uid]
   var source:Dictionary=N.resource_option(world,worker,"ECO_WOOD",world.map_width+world.map_height)
   ck(not source.is_empty() and source.distance>1 and not source.path.is_empty(),"indexed reachable wood with paid route")
  var slots:Dictionary={resident.uid:5}
  local.human_move=func(body,goal,radius):return Macro.human_paid_move(ordinary,local,body,goal,radius,slots)
  var spent:int=N.funded_industry(local,resident,5,slots)
  local.human_move=Callable()
  ck(spent==5 and slots[resident.uid]==0 and local.pos(resident.cell)!=here and T.bag(local,who).quantity("ECO_WOOD")==2,"unassigned worker spends movement before committing scarce inputs")
 else:
  ck(N.funded_industry(local,resident,5)==5 and T.bag(local,who).quantity("ECO_WOOD")==13,"unassigned worker uses owned station and pays same fuel")
 # Isolated site survey, using the installed fire cell to test declared station equivalence.
 var tile:Vector2i=here+Vector2i.RIGHT
 var fixture:Dictionary=B.layer_at(local,tile,2)
 if not ck(B.type_of(fixture)=="ECO_BUILD_FIRE","physical fixture station present"):done();return
 fixture.building=B.initial_state("ECO_BUILD_STOVE",local.minute,"trainer:public_works")
 var room:Dictionary={"region":region,"door":local.xy(here),"rect":[tile.x,tile.y,1,1],"devices":["ECO_BUILD_FIRE"]}
 local.totals.kanto_urban_v1=[room]
 var survey:Dictionary={}
 N.survey_workplace(local,room,here,survey)
 ck(survey.missing.is_empty(),"operational stove covers a cooking vacancy")
 room.devices.append("ECO_BUILD_STOVE")
 N.survey_workplace(local,room,here,survey)
 ck(survey.missing=={"ECO_BUILD_FIRE":1},"one stove cannot cover two vacancies")
 room.devices.pop_back()
 fixture.building.hp=1
 N.survey_workplace(local,room,here,survey)
 ck(survey.missing=={"ECO_BUILD_FIRE":1},"failed substitute cannot suppress a real vacancy")
 ck(N.funded_industry(ledger,actor,4)==0,"less than one labor slice denied")
 if scarce:
  var initial_fires:Dictionary={}
  for r in state.resources.values():
   if B.type_of(r)=="ECO_BUILD_FIRE":initial_fires[r.id]=int(r.building.fuel_until)
  var sourced:=false
  var moved:=false
  var budgets:Dictionary={actor.uid:5}
  ledger.human_move=func(body,goal,radius):return Macro.human_paid_move(state,ledger,body,goal,radius,budgets)
  for i in range(120):
   budgets[actor.uid]=5
   var before_cell:Vector2i=ledger.pos(actor.cell)
   var work_slice:int=N.funded_industry(ledger,actor,5,budgets)
   if ledger.pos(actor.cell)!=before_cell:
    moved=true
    if int(budgets[actor.uid])!=0:ck(false,"paid five-minute movement consumes its full slice")
   ledger.minute+=5;state.minute=ledger.minute
   if int(state.trainers[who].bag.get("ECO_WOOD",0))>2:sourced=true;break
   if work_slice<=0:
    print("SCARCE_TRACE ",JSON.stringify({"minute":ledger.minute,"cell":actor.cell,"needs":[actor.energy,actor.hunger,actor.thirst],"bag":Settlement.inventory(ledger,actor),"targets":N.target_resource(ledger,actor,"ECO_WOOD",48),"plan":Settlement.next_step(ledger,actor,"ECO_REFINED_METAL",{},48,6)}));break
  ledger.human_move=Callable()
  ck(moved,"actual remote movement with finite paid budget")
  ck(sourced,"scarce wood acquired by actual finite material collection")
  ck(initial_fires.keys().all(func(id):return int(state.resources[id].building.fuel_until)==initial_fires[id]),"no premature ignition before funded charcoal batch")
  ck(int(state.trainers[who].bag.get("ECO_RAW_METAL",0))==5 and int(state.trainers[who].bag.get("ECO_REFINED_METAL",0))==0,"no invented smelt output")
  ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"native replenishment restore")
  done();return
 var work:int=N.funded_industry(ledger,actor,5)
 if not ck(work==5 and int(state.trainers[who].bag.get("ECO_WOOD",0))==13,"eligible resident above old fifteen threshold pays fire fuel"):done();return
 # This isolated fixture supplies elapsed paid time; no stock injections
 # after setup. The ordinary recipe planner chooses each prerequisite.
 for i in range(20):
  ledger.minute+=5;state.minute=ledger.minute
  if actor.human_mind.has("personal_work"):work=N.continue_personal_craft(ledger,actor,5)
  else:work=N.funded_industry(ledger,actor,5)
  if int(state.trainers[who].bag.get("ECO_REFINED_METAL",0))>=2:break
  if work<=0:break
 var bag:Dictionary=state.trainers[who].bag
 ck(int(bag.get("ECO_WOOD",0))==9 and int(bag.get("ECO_CHARCOAL",0))==0 and int(bag.get("ECO_RAW_METAL",0))==2 and int(bag.get("ECO_REFINED_METAL",0))==2,"funded full chain pays wood charcoal raw ore and output")
 ck(actor.energy<100.0 and not actor.human_mind.has("personal_work"),"real labor paid and completed")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"funded industrial chain native restore")
 done()

# Read-only trace of the sole real city checkpoint. No grants, moves,
# clock advance or checkpoint writes. Report the actual planner gates.
func funded_trace():
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_checkpoint_dec14.json"))
 var state:Dictionary=doc.snapshot.ecology;var region:String=doc.snapshot.regional_world.active
 var ledger=Macro.Ledger.new(state,region)
 if not ck(ledger.load_identity(),"actual checkpoint ledger"):done();return
 var N=ledger.HumanNPC;var B=ledger.Entities.Buildings
 for a in state.animals.values():
  if not a.alive or a.species_id!="HUMAN" or not a.human_mind.get("occupation",{}).get("role","") in ["medical","merchant"]:continue
  var bag:Dictionary=Settlement.inventory(ledger,a);var here:Vector2i=ledger.pos(a.cell)
  var observed:Dictionary=B.station_catalog(ledger,here,48)
  var step:=Settlement.next_step(ledger,a,"ECO_REFINED_METAL",{},48,3,{},observed)
  var station:String=step.get("station",step.item if step.kind=="fuel" else "")
  var site:Dictionary=ledger.resources.get(observed.get(station,{}).get("uid",""),{})
  print("FUNDED_TRACE ",JSON.stringify({"uid":a.uid,"minute":ledger.minute,"cell":a.cell,"eligible":Settlement.eligible(ledger,a),"needs":[a.hunger,a.thirst,a.energy,a.sleep_pressure],"human_due":a.human_due,"work":a.human_mind.get("personal_work",{}),"bag":bag,"step":step,"site":site.get("id",""),"site_cell":site.get("cell",[]),"station":observed.get("ECO_BUILD_SMELTER",{}),"fire":observed.get("ECO_BUILD_FIRE",{}),"local_step":N.local_utility_step(ledger,a,step,observed,bag,5,48,false),"provision":N.provision_blocked(ledger,a),"travel":N.Brain.travel_deficit(ledger,a,N.Brain.food_budget(ledger,a,bag,N.E.GOODS),ledger.distance(here,ledger.pos(site.cell))) if not site.is_empty() else {}}))
 done()

# A fully funded generator must reach the same real pre-work nutrition
# owner instead of being rejected by the planner's duplicate horizon.
func funded_native_prep():
 var region:="1,9";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"actual native city"):done();return
 var N=w.HumanNPC;var B=w.Entities.Buildings;var T=w.Trainer
 var a:Dictionary={}
 for body in w.animals.values():
  if body.alive and body.species_id=="HUMAN" and body.human_mind.get("occupation",{}).get("role","")=="medical":a=body;break
 if not ck(not a.is_empty(),"native utility resident"):done();return
 w.minute=720;a.activity="observe";a.energy=100.0;a.hunger=34.9;a.thirst=6.0;a.sleep_pressure=0.0
 var who:=Settlement.owner(a)
 stock(w,a,{"ECO_REFINED_METAL":6,"ECO_RAW_METAL":8,"ECO_PLANK":2,"ECO_COOKED_FRUIT":1})
 var bag:Dictionary=Settlement.inventory(w,a);var step:Dictionary={"kind":"craft","recipe":"build_generator","station":"","item":"ECO_BUILD_GENERATOR"}
 var observed:Dictionary=B.station_catalog(w,w.pos(a.cell),24)
 ck(not N.work_horizon(w,a,N.craft_duration(w,a,"build_generator")) and N.local_utility_step(w,a,step,observed,bag,-1),"funded native craft reaches shared nutrition preparation despite near hunger deadline")
 var meal_before:int=T.bag(w,who).quantity("ECO_COOKED_FRUIT");var hunger:float=a.hunger
 var work:int=N.supply_step(w,a,step)
 print("FUNDED_NATIVE_PREP ",JSON.stringify({"work":work,"before":hunger,"after":a.hunger,"food_before":meal_before,"food_after":T.bag(w,who).quantity("ECO_COOKED_FRUIT"),"job":a.human_job}))
 ck(work==5 and a.hunger<hunger and T.bag(w,who).quantity("ECO_COOKED_FRUIT")==meal_before-1 and a.human_job.is_empty(),"actual food paid before craft; no premature job or output")
 ck(T.bag(w,who).quantity("ECO_REFINED_METAL")==6 and T.bag(w,who).quantity("ECO_RAW_METAL")==8 and T.bag(w,who).quantity("ECO_BUILD_GENERATOR")==0,"funded materials untouched during preparation")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native preparation restores canonical state")
 done()
