extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native grid region"):done();return
 var B=w.Entities.Buildings;var site:=Vector2i(-1,-1)
 for y in range(8,70):
  for x in range(8,70):
   var p:=Vector2i(x,y);var good:=true
   for i in range(4):
    for j in range(2):
     var q:=p+Vector2i(i,j)
     if not w.walkable(q) or w.resource_at(q)!="" or not w.SpatialMotion.player_clear(w,q,q) or not B.layer_at(w,q,0).is_empty():good=false;break
    if not good:break
   if good:site=p;break
  if site.x>=0:break
 if not ck(site.x>=0,"actual exposed connected site"):done();return
 w.minute=720
 var uid:String=w.spawn("HUMAN",site+Vector2i.DOWN,"MALE",false,[],false)
 if not ck(uid!="","native technician"):done();return
 var a:Dictionary=w.animals[uid];a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0
 var who:=Settlement.owner(a)
 stock(w,a,{"ECO_BUILD_SOLAR_PANEL":2,"ECO_BUILD_ELECTRONICS":1,"ECO_BUILD_BALL_PRESS":1})
 ck(B.place(w,a,"ECO_BUILD_SOLAR_PANEL",site,w.pos(a.cell),false,who),"actual first panel installed")
 for i in range(1,3):
  var at:=site+Vector2i(i,1)
  for tick in range(30):
   if w.pos(a.cell)==at:break
   if a.has("rt_walk"):
    for k in range(100):
     if not a.has("rt_walk"):break
     w.Motor.advance_walk(w,a,2)
   else:w.HumanNPC.move_to(w,a,at)
  ck(w.pos(a.cell)==at and B.place(w,a,"ECO_BUILD_ELECTRONICS" if i==2 else "ECO_BUILD_BALL_PRESS",site+Vector2i(i,0),at,false,who),"actual connected demand")
 var station:Dictionary=B.layer_at(w,site+Vector2i(2,0),2)
 if not ck(not station.is_empty(),"real load"):done();return
 # Choose the real daylight interval with an insufficient existing panel.
 var observed:Dictionary={};var plan:Dictionary={}
 for t in range(720,1081,5):
  w.minute=t
  if w.Climate.light(w)<0.4:continue
  plan=Settlement.power_plan(w,a,station,observed,Settlement.inventory(w,a))
  if plan.get("item","")=="ECO_BUILD_SOLAR_PANEL":break
 if not ck(plan.get("kind")=="place_power" and plan.get("item")=="ECO_BUILD_SOLAR_PANEL","daylight insufficient solar grid chooses existing solar item"):done();return
 for i in range(30):
  if w.Trainer.bag(w,who).quantity("ECO_BUILD_SOLAR_PANEL")==0:break
  if a.has("rt_walk"):
   for k in range(200):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:w.HumanNPC.power_step(w,a,plan)
 ck(w.Trainer.bag(w,who).quantity("ECO_BUILD_SOLAR_PANEL")==0,"paid original second solar panel")
 var panels:Array=[]
 for id in B.power_network(w,station):
  if B.type_of(w.resources[id])=="ECO_BUILD_SOLAR_PANEL":panels.append(id)
 ck(panels.size()==2,"same physical network now has two panels")
 ck(panels.all(func(id):return B.layer_at(w,w.pos(w.resources[id].cell),0).is_empty()),"no shaded panel construction")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"expanded solar system restores")
 done()
