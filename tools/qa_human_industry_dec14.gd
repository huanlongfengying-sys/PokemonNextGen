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
  w.minute=int(a.human_job.due);w.HumanNPC.finish(w,a)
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
