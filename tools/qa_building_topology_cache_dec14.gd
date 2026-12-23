extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native world"):done();return
 var B=w.Entities.Buildings;var at:=Vector2i(-1,-1)
 for y in range(8,w.map_height-8):
  for x in range(8,w.map_width-8):
   var q:=Vector2i(x,y);var good:=true
   for i in range(3):
    for j in range(2):
     var p:=q+Vector2i(i,j)
     if not w.walkable(p) or w.resource_at(p)!="" or not w.SpatialMotion.player_clear(w,p,p):good=false;break
    if not good:break
   if good:at=q;break
  if at.x>=0:break
 if not ck(at.x>=0,"actual connected construction site"):done();return
 w.minute=600
 var uid:String=w.spawn("HUMAN",at+Vector2i.DOWN,"MALE",false,[],true)
 if not ck(uid!="","native technician"):done();return
 var a:Dictionary=w.animals[uid];a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0
 var who:=Settlement.owner(a)
 stock(w,a,{"ECO_BUILD_GENERATOR":1,"ECO_BUILD_SWITCH":1,"ECO_BUILD_ELECTRONICS":1,"ECO_CHARCOAL":2})
 for i in range(3):
  var p:=at+Vector2i(i,1)
  for tick in range(30):
   if w.pos(a.cell)==p:break
   if a.has("rt_walk"):
    for k in range(100):
     if not a.has("rt_walk"):break
     w.Motor.advance_walk(w,a,2)
   else:w.HumanNPC.move_to(w,a,p)
  var item:String=["ECO_BUILD_GENERATOR","ECO_BUILD_SWITCH","ECO_BUILD_ELECTRONICS"][i]
  ck(w.pos(a.cell)==p and B.place(w,a,item,at+Vector2i(i,0),p,false,who),"paid actual component "+str(i))
 var source:Dictionary=B.layer_at(w,at,2);var switch:Dictionary=B.layer_at(w,at+Vector2i.RIGHT,2);var load:Dictionary=B.layer_at(w,at+Vector2i(2,0),2)
 if not ck(not source.is_empty() and not switch.is_empty() and not load.is_empty(),"actual components"):done();return
 var paths:Dictionary=B.power_network(w,source);var rooms:Dictionary=B.rooms(w);var revision:int=B.topology_epoch(w)
 ck(paths.has(load.id),"closed switch cached actual connected load")
 var members:Dictionary=B.power_component(w,source)
 ck(is_same(members,B.power_component(w,load)) and members.size()==B.connected(w,load,B.power_connected).size() and members.keys().all(func(id):return B.connected(w,load,B.power_connected).has(id)),"all consumers share one actual component membership")
 var reverse:Dictionary=B.power_network(w,load)
 ck(reverse==B.connected(w,load,B.power_connected) and int(reverse[load.id])==0 and reverse[source.id]==paths[load.id],"nearest-source rooted distances stay exact")
 w._rebuild_geometry()
 ck(B.topology_epoch(w)==revision and is_same(B.rooms(w),rooms) and is_same(B.power_network(w,source),paths),"nonstructural rebuild keeps exact immutable topology")
 # Open and close with existing building operation, not fabricated power.
 var sw_at:=at+Vector2i(1,1)
 for tick in range(30):
  if w.pos(a.cell)==sw_at:break
  if a.has("rt_walk"):
   for k in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:w.HumanNPC.move_to(w,a,sw_at)
 ck(w.pos(a.cell)==sw_at and B.operate(w,a,switch,sw_at,"power_toggle",who),"native switch opened")
 ck(not B.power_network(w,source).has(load.id) and B.topology_epoch(w)>revision,"switch invalidates cached paths without geometry rebuild")
 ck(not B.power_component(w,source).has(load.id) and not B.power_component(w,load).has(source.id),"both disconnected component views invalidate together")
 ck(B.operate(w,a,switch,sw_at,"power_toggle",who) and B.power_network(w,source).has(load.id),"reconnected path actually recalculated")
 var ledger=Macro.Ledger.new(w.snapshot(),region)
 ck(ledger.load_identity(),"detached identity")
 ck(ledger.Entities.Buildings.power_network(ledger,ledger.resources[source.id]).has(load.id),"detached component matches canonical topology")
 ck(ledger.Entities.Buildings.power_component(ledger,ledger.resources[source.id]).has(load.id) and is_same(ledger.Entities.Buildings.power_component(ledger,ledger.resources[source.id]),ledger.Entities.Buildings.power_component(ledger,ledger.resources[load.id])),"detached owner shares one actual component")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native switched grid restores")
 done()
