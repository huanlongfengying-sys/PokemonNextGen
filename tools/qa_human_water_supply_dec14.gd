extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="7,5";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 w.minute=600
 var at:=Vector2i(-1,-1);var spot:=Vector2i(-1,-1);var B=w.Entities.Buildings
 for y in range(5,w.map_height-5):
  for x in range(5,w.map_width-5):
   var q:=Vector2i(x,y)
   if not w.walkable(q) or w.resource_at(q)!="" or not w.SpatialMotion.player_clear(w,q,q):continue
   for d in w.DIRS:
    var p:Vector2i=q+d
    if B.safe_cell(w,p,"ECO_BUILD_BARREL") and B.layer_at(w,p,0).is_empty() and not w.Entities.soil_at(w,p).is_empty():at=q;spot=p;break
   if at.x>=0:break
  if at.x>=0:break
 if not ck(at.x>=0,"real physical household site"):done();return
 var uid:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 if not ck(uid!="","real resident"):done();return
 var a:Dictionary=w.animals[uid];a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 a.human_mind.home={"region":region,"cell":a.cell.duplicate()}
 var who:=Settlement.owner(a)
 stock(w,a,{"ECO_BUILD_BARREL":1,"ECO_CANTEEN_FULL":1})
 ck(B.place(w,a,"ECO_BUILD_BARREL",spot,at,false,who),"original paid barrel placement")
 var r:Dictionary=B.layer_at(w,spot,2)
 if not ck(not r.is_empty(),"real household reservoir"):done();return
 var saved:=w.snapshot()
 ck(w.HumanNPC.household_water_work(w,a,4)==0 and r.building.water==0,"no unpaid labor")
 ck(w.HumanNPC.household_water_work(w,a,5)==5 and r.building.water==5,"actual canteen delivery")
 ck(w.Trainer.bag(w,who).quantity("ECO_CANTEEN")==1 and w.Trainer.bag(w,who).quantity("ECO_CANTEEN_FULL")==0,"container and finite water conserved")
 a.thirst=40.0
 ck(B.operate(w,a,r,at,"water_drink",who) and r.building.water==0 and a.thirst==0,"resident drinks real delivered water")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native delivery persists")
 # The second resident must share the original reservoir, not generate
 # another building or duplicate the water container.
 var peer_site:=Vector2i(-1,-1)
 for d in w.DIRS:
  var q:Vector2i=spot+d
  if q!=at and w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q):peer_site=q;break
 if not ck(peer_site.x>=0,"legal second household resident site"):done();return
 var peer_uid:String=w.spawn("HUMAN",peer_site,"FEMALE",false,[],true)
 if not ck(peer_uid!="","second actual resident"):done();return
 var peer:Dictionary=w.animals[peer_uid]
 peer.age=2880;peer.stage_age=2880;peer.energy=100.0;peer.hunger=0.0;peer.thirst=0.0;peer.stress=0.0;peer.sleep_pressure=0.0
 peer.human_mind.home=a.human_mind.home.duplicate(true)
 for pair in [[a,peer],[peer,a]]:pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 stock(w,peer,{"ECO_CANTEEN_FULL":1})
 ck(Settlement.same_household(w,a,peer),"established same-household bond")
 var peer_owner:=Settlement.owner(peer)
 ck(w.HumanNPC.household_water_work(w,peer,4)==0 and r.building.water==0,"shared reservoir requires paid labor")
 ck(w.HumanNPC.household_water_work(w,peer,5)==5 and r.building.water==5,"co-resident fills original partner-owned reservoir")
 ck(w.Trainer.bag(w,peer_owner).quantity("ECO_CANTEEN")==1 and w.Trainer.bag(w,peer_owner).quantity("ECO_CANTEEN_FULL")==0,"shared water preserves physical container")
 a.thirst=40.0
 ck(B.operate(w,a,r,at,"water_drink",who) and r.building.water==0,"original owner drinks actual co-resident delivery")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"shared reservoir survives native reload")
 var ledger=Macro.Ledger.new(saved,region)
 ck(ledger.load_identity(),"remote identity")
 var b:Dictionary=saved.animals[uid];var budget:Dictionary={uid:5}
 Macro.human_farm_work(saved,ledger,budget)
 ck(budget[uid]==0 and saved.resources[r.id].building.water==5 and saved.trainers[who].bag.get("ECO_CANTEEN",0)==1,"remote same actual water and labor")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(saved)))!=null,"remote delivery restores")
 # A distinct actual rain collector, purchased from finite fixture stock.
 w.minute=660;a.thirst=0.0;a.energy=100.0
 stock(w,a,{"ECO_BUILD_RAIN_COLLECTOR":1})
 # Remove the original empty barrel through its native demolition
 # transaction only, then allow the resident to construct its own source.
 for i in range(5):
  if not B.live(w,r):break
  B.operate(w,a,r,at,"demolish",who)
 if not ck(not B.live(w,r),"old empty barrel legally removed"):done();return
 a.energy=100.0
 var built:=false
 for i in range(30):
  if a.has("rt_walk"):
   for k in range(200):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:
   w.HumanNPC.household_water_work(w,a,5)
  if w.Trainer.bag(w,who).quantity("ECO_BUILD_RAIN_COLLECTOR")==0:built=true;break
 ck(built,"resident installs existing collector item")
 var collector:Dictionary={}
 for q in w.resources.values():
  if q.kind=="structure" and B.type_of(q)=="ECO_BUILD_RAIN_COLLECTOR" and q.building.builder==who:collector=q;break
 ck(not collector.is_empty() and B.layer_at(w,w.pos(collector.cell),0).is_empty() and collector.building.water==0,"exposed real collector starts empty")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"collector and original inventory restore")
 # Detached shoreline collection must debit the original natural source,
 # rather than just passing the household delivery portion of the cycle.
 var shore:=Vector2i(-1,-1);var source:=Vector2i(-1,-1)
 for q in w.banks:
  if not w.SpatialMotion.player_clear(w,q,q):continue
  for d in w.DIRS:
   var p:Vector2i=q+d
   if w.Entities.potable_at(w,p) and w.Entities.Basins.at(w,p).stock>=5:shore=q;source=p;break
  if shore.x>=0:break
 if not ck(shore.x>=0,"actual potable shore fixture"):done();return
 var carrier:String=w.spawn("HUMAN",shore,"MALE",false,[],true)
 if not ck(carrier!="","actual shore worker"):done();return
 var c:Dictionary=w.animals[carrier];c.age=2880;c.energy=100.0;c.hunger=0.0;c.thirst=0.0
 stock(w,c,{"ECO_CANTEEN":1})
 var detached:=w.snapshot();var remote=Macro.Ledger.new(detached,region)
 ck(remote.load_identity(),"shore ledger identity")
 var rc:Dictionary=remote.animals[carrier];var water_before:int=0
 for q in remote.resources.values():
  if q.kind in ["water","spring"]:water_before+=int(q.stock)
 ck(remote.HumanNPC.water_source(remote,rc,true,true),"remote actual natural filling")
 var water_after:int=0
 for q in remote.resources.values():
  if q.kind in ["water","spring"]:water_after+=int(q.stock)
 ck(water_before-water_after==5 and remote.Trainer.bag(remote,Settlement.owner(rc)).quantity("ECO_CANTEEN_FULL")==1,"remote finite source debit and filled canteen")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(detached)))!=null,"remote natural fill restores")
 # Use the actual paid recipe at a distant supply site, without moving
 # or issuing any construction kit before the necessary labor budget.
 var distant:=Vector2i(-1,-1)
 for y in range(5,w.map_height-5):
  for x in range(5,w.map_width-5):
   var p:=Vector2i(x,y)
   if w.distance(shore,p)<25 or not w.walkable(p) or w.resource_at(p)!="":continue
   if w.indexed_resource_ids("structure",p,8).any(func(id):return w.distance(p,w.pos(w.resources[id].cell))<=8):continue
   distant=p;break
  if distant.x>=0:break
 if not ck(distant.x>=0,"actual distant household destination"):done();return
 rc.human_mind.home={"region":region,"cell":w.xy(distant)}
 rc.hunger=0.0;rc.thirst=0.0;rc.energy=100.0;rc.sleep_pressure=0.0
 stock(remote,rc,{"ECO_CANTEEN_FULL":1,"ECO_PLANK":4,"ECO_CLOTH":3,"ORANBERRY":5})
 var bag_before:Dictionary=remote.Trainer.bag(remote,Settlement.owner(rc)).snapshot()
 var site_before:Array=rc.cell.duplicate()
 ck(remote.HumanNPC.household_water_work(remote,rc,5)==0 and remote.Trainer.bag(remote,Settlement.owner(rc)).snapshot()==bag_before,"insufficient time cannot issue collector kit")
 ck(remote.HumanNPC.household_water_work(remote,rc,20)==20 and rc.cell==site_before,"actual collector crafted at supply site before commute")
 var built_bag=remote.Trainer.bag(remote,Settlement.owner(rc))
 ck(built_bag.quantity("ECO_BUILD_RAIN_COLLECTOR")==1 and built_bag.quantity("ECO_PLANK")==0 and built_bag.quantity("ECO_CLOTH")==0,"portable kit debits exact real inputs")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(detached)))!=null,"prepared supply kit and real inventory persist")
 stock(remote,rc,{"ECO_CANTEEN_FULL":1,"SITRUSBERRY":1})
 rc.energy=100.0;rc.hunger=0.0;rc.thirst=0.0
 var before_ration:Dictionary=remote.Trainer.bag(remote,Settlement.owner(rc)).snapshot()
 ck(remote.HumanNPC.pantry_craft(remote,rc,4)==0 and remote.Trainer.bag(remote,Settlement.owner(rc)).snapshot()==before_ration,"ration preparation requires actual work budget")
 ck(remote.HumanNPC.pantry_craft(remote,rc,5)==5,"ordinary remote resident prepares existing nutritious drink")
 var ration=remote.Trainer.bag(remote,Settlement.owner(rc))
 ck(ration.quantity("ECO_FRUIT_DRINK")==int(before_ration.get("ECO_FRUIT_DRINK",0))+1 and ration.quantity("SITRUSBERRY")==int(before_ration.get("SITRUSBERRY",0))-1 and ration.quantity("ECO_CANTEEN_FULL")==int(before_ration.get("ECO_CANTEEN_FULL",0))-1,"existing ingredients exactly debited")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(detached)))!=null,"prepared ration survives native reload")
 done()
