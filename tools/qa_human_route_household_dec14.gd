extends "res://tools/qa_world_market_dec13.gd"
func actor(w,p:Vector2i)->Dictionary:
 var uid:String=w.spawn("HUMAN",p,"MALE",false,[],true)
 if uid=="":return {}
 var a:Dictionary=w.animals[uid]
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0;a.social=0.0
 return a
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native actual region"):done();return
 w.minute=600
 var at:=Vector2i(-1,-1);var goal:=Vector2i(-1,-1)
 for y in range(5,80):
  for x in range(5,75):
   var p:=Vector2i(x,y)
   var q:=p+Vector2i(5,0)
   if not w.walkable(p) or not w.walkable(q) or not w.SpatialMotion.player_clear(w,p,p) or not w.SpatialMotion.player_clear(w,q,q):continue
   if w.animals.values().any(func(a):return w.distance(p,w.pos(a.cell))<8):continue
   var route:Array=w.route(p,q,false,{})
   if route.size()!=5:continue
   if route.any(func(t):return not w.SpatialMotion.player_clear(w,t,t)):continue
   at=p;goal=q;break
  if at.x>=0:break
 if not ck(at.x>=0,"five real contiguous navigable edges"):done();return
 var a:=actor(w,at)
 if not ck(not a.is_empty(),"real human traveller"):done();return
 var start_energy:float=a.energy
 if not ck(w.HumanNPC.move_to(w,a,goal),"native human queues actual route"):done();return
 ck(a.rt_walk.has("human_goal") and w.pos(a.rt_walk.human_goal)==goal,"serialized goal belongs to original motor")
 var mid:Dictionary=w.snapshot()
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(mid)))
 if not ck(restored!=null,"native restore accepts active human path"):done();return
 var ra:Dictionary=restored.animals[a.uid]
 for i in range(1800):
  if not a.has("rt_walk"):break
  w.Motor.advance_walk(w,a,1)
 for i in range(1800):
  if not ra.has("rt_walk"):break
  restored.Motor.advance_walk(restored,ra,1)
 ck(w.pos(a.cell)==goal and not a.has("rt_walk") and a.energy<start_energy,"five edges use swept motor and real energy without a biology wait")
 ck(restored.pos(ra.cell)==goal and is_equal_approx(ra.energy,a.energy),"restore reconstructs same path and paid movement")
 ck(w.minute==600 and restored.minute==600,"no fabricated ecology minutes")
 var sites:Array=[]
 for y in range(5,80):
  for x in range(5,80):
   var p:=Vector2i(x,y);var row:Array=[p,p+Vector2i.RIGHT,p+Vector2i.DOWN]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(v):return w.distance(q,w.pos(v.cell))<3)):
    sites=row;break
  if not sites.is_empty():break
 if not ck(sites.size()==3,"three actual household and stranger locations"):done();return
 var donor:=actor(w,sites[0]);var kin:=actor(w,sites[1]);var stranger:=actor(w,sites[2])
 if not ck(not donor.is_empty() and not kin.is_empty() and not stranger.is_empty(),"actual three independent humans"):done();return
 for pair in [[donor,kin],[kin,donor]]:
  pair[0].human_mind.home={"region":region,"cell":donor.cell.duplicate()}
  pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 stock(w,donor,{"ECO_DRIED_FRUIT":4})
 var who:=Settlement.owner(donor);var kid:=Settlement.owner(kin);var outsider:=Settlement.owner(stranger)
 var state:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(state,region)
 var budgets:Dictionary={donor.uid:5,kin.uid:4,stranger.uid:0}
 Macro.human_farm_work(state,ledger,budgets)
 ck(state.trainers[who].bag.get("ECO_DRIED_FRUIT",0)==4 and state.trainers[kid].bag.is_empty(),"remote housemate without five minutes cannot receive")
 budgets[donor.uid]=5;budgets[kin.uid]=5
 state.animals[donor.uid].human_due=w.minute;state.animals[kin.uid].human_due=w.minute
 Macro.human_farm_work(state,ledger,budgets)
 ck(state.trainers[who].bag.get("ECO_DRIED_FRUIT",0)==3 and state.trainers[kid].bag.get("ECO_DRIED_FRUIT",0)==1 and budgets[donor.uid]==0 and budgets[kin.uid]==0,"remote provisioning transfers one real meal and charges both budgets")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"remote household supply reload")
 w.player_obstacle=sites[0]
 var supply:=Settlement.household_provision(w,donor)
 ck(supply.get("recipient","")==kin.uid and w.Trainer.bag(w,who).quantity("ECO_DRIED_FRUIT")==3 and w.Trainer.bag(w,kid).quantity("ECO_DRIED_FRUIT")==1,"near household provisions actual hungry-future pantry")
 ck(w.Trainer.bag(w,outsider).quantity("ECO_DRIED_FRUIT")==0,"unrelated resident receives no free stock")
 w.minute+=5;donor.human_due=w.minute;kin.human_due=w.minute
 ck(not Settlement.household_provision(w,donor).is_empty() and w.Trainer.bag(w,who).quantity("ECO_DRIED_FRUIT")==2,"household gives only finite surplus")
 w.minute+=5;donor.human_due=w.minute;kin.human_due=w.minute
 ck(Settlement.household_provision(w,donor).is_empty(),"two reserve meals cannot be drained")
 ck(w.Trainer.money(w,who)==0 and w.Trainer.money(w,kid)==0,"no fake wages")
 # Merchant's actual promised stock cannot be consumed by automated trade.
 w.Trainer.register(w,w.Trainer.PLAYER,0)
 donor.human_mind.occupation={"region":region,"role":"merchant","door":donor.cell.duplicate()}
 stock(w,donor,{"ECO_WOOD":4});stock(w,stranger,{"ECO_FIBER":10})
 # Finite opening cash for the two independent purchases. No money is
 # added after the first exchange starts.
 var opening:int=2*w.Trainer.trade_price(w,"ECO_WOOD",true)
 w.trainers[outsider].money=opening
 var N=w.HumanNPC
 if not ck(N.request_procurement(w,sites[1],donor.uid,"ECO_WOOD",3),"player orders real merchant stock"):done();return
 ck(N.procurement_work(w,donor),"order ready receipt on actual pickup")
 ck(not N.procurement_work(w,donor),"ready order does not spend repeated labor")
 ck(Settlement.exchange_stock(w,stranger,donor,"ECO_WOOD",4),"only uncommitted surplus may be sold")
 ck(w.Trainer.bag(w,who).quantity("ECO_WOOD")==3 and w.Trainer.bag(w,outsider).quantity("ECO_WOOD")==1,"three ordered items protected")
 ck(not Settlement.exchange_stock(w,stranger,donor,"ECO_WOOD",1),"automatic trade cannot take reserved order")
 ck(N.cancel_procurement(w,sites[1],donor.uid) and Settlement.committed_stock(donor,"ECO_WOOD")==0,"cancellation releases reservation")
 ck(Settlement.exchange_stock(w,stranger,donor,"ECO_WOOD",1) and w.Trainer.bag(w,who).quantity("ECO_WOOD")==2,"released stock can be sold for real cash")
 ck(w.Trainer.money(w,who)+w.Trainer.money(w,outsider)==opening,"opening cash conserved over both paid sales")
 ck(w.Trainer.valid_money(w,w.trainers,w.animals,w.events),"original currency and transfer validator")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"all original actors and household/merchant changes persist")
 done()
