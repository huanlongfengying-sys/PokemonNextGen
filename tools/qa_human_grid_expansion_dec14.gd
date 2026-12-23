extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native grid region"):done();return
 var B=w.Entities.Buildings
 var site:Vector2i=Vector2i(-1,-1)
 for y in range(8,70):
  for x in range(8,70):
   var p:=Vector2i(x,y)
   var good:=true
   for i in range(9):
    for j in range(2):
     var q:=p+Vector2i(i,j)
     if not w.walkable(q) or w.resource_at(q)!="" or not w.SpatialMotion.player_clear(w,q,q):good=false;break
    if not good:break
   if good:site=p;break
  if site.x>=0:break
 if not ck(site.x>=0,"actual clear physical industrial strip"):done();return
 w.minute=600
 var id:String=w.spawn("HUMAN",site+Vector2i.DOWN,"MALE",false,[],false)
 if not ck(id!="","native industrial worker"):done();return
 var a:Dictionary=w.animals[id];var who:=Settlement.owner(a)
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 stock(w,a,{"ECO_BUILD_GENERATOR":2,"ECO_BUILD_BALL_PRESS":5,"ECO_BUILD_ELECTRONICS":1,"ECO_CHARCOAL":4,"ECO_WIRE":2,"ECO_INSULATOR":1,"ECO_METAL_PLATE":1})
 for i in range(7):
  var at:=site+Vector2i(i,1)
  for tick in range(30):
   if w.pos(a.cell)==at:break
   if a.has("rt_walk"):
    for k in range(100):
     if not a.has("rt_walk"):break
     w.Motor.advance_walk(w,a,2)
   else:w.HumanNPC.move_to(w,a,at)
  var item:="ECO_BUILD_GENERATOR" if i==0 else "ECO_BUILD_ELECTRONICS" if i==6 else "ECO_BUILD_BALL_PRESS"
  ck(w.pos(a.cell)==at and B.place(w,a,item,site+Vector2i(i,0),at,false,who),"actual installed load/source "+str(i))
  if i==0:ck(B.operate(w,a,B.layer_at(w,site,2),at,"fuel",who),"source consumes finite fuel")
 var station:Dictionary=B.layer_at(w,site+Vector2i(6,0),2)
 if not ck(not station.is_empty(),"native electronic station"):done();return
 w.minute+=60;B.power_hourly(w)
 ck(not B.power_active(w,station),"finite 24-unit source cannot supply 34-unit connected demand")
 var plan:=Settlement.next_step(w,a,"ECO_CIRCUIT")
 ck(plan.kind=="place_power" and B.connected(w,station,B.power_connected).has(plan.anchor),"overload requests an actual connected expansion")
 var existing:int=w.Trainer.bag(w,who).quantity("ECO_BUILD_GENERATOR")
 for attempt in range(60):
  plan=Settlement.next_step(w,a,"ECO_CIRCUIT")
  if plan.kind!="place_power":break
  if a.has("rt_walk"):
   for k in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:w.HumanNPC.power_step(w,a,plan)
 ck(w.Trainer.bag(w,who).quantity("ECO_BUILD_GENERATOR")==existing-1,"actual expansion consumes second generator")
 var count:=0
 for uid in B.connected(w,station,B.power_connected):
  if B.power_role(w.resources[uid])=="source":count+=1
 ck(count==2,"two sources in one actual component")
 for attempt in range(60):
  plan=Settlement.next_step(w,a,"ECO_CIRCUIT")
  if plan.kind!="power_fuel":break
  if a.has("rt_walk"):
   for k in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:w.HumanNPC.power_step(w,a,plan)
 ck(w.Trainer.bag(w,who).quantity("ECO_CHARCOAL")==0 and Settlement.next_step(w,a,"ECO_CIRCUIT").kind=="power_wait","new generation consumes original fuel and awaits settlement")
 w.minute+=60;B.power_hourly(w)
 ck(B.power_active(w,station) and Settlement.next_step(w,a,"ECO_CIRCUIT").kind=="craft","48-unit network actually powers previously starved workbench")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native expanded grid and finite bag persist")
 done()
