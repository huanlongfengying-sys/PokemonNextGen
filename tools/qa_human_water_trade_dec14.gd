extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 var sites:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y);var row:Array=[p,p+Vector2i.RIGHT]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(q,w.pos(a.cell))<3)):
    sites=row;break
  if not sites.is_empty():break
 if not ck(sites.size()==2,"native adjacent sites"):done();return
 w.minute=600
 var people:Array=[]
 for p in sites:
  var uid:String=w.spawn("HUMAN",p,"MALE",false,[],true)
  if not ck(uid!="","native resident"):done();return
  var a:Dictionary=w.animals[uid]
  a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
  people.append(a)
 var a:Dictionary=people[0];var b:Dictionary=people[1]
 var own:=Settlement.owner(a);var seller:=Settlement.owner(b)
 var E=w.HumanNPC.E
 ck(w.Trainer.trade_price(w,"ECO_FRUIT_DRINK",true)==80 and w.Trainer.trade_price(w,"ECO_CANTEEN_FULL",true)==50,"local finite prices for processed drink and water")
 stock(w,a,{"ECO_WOOD":10})
 stock(w,b,{"ECO_CANTEEN_FULL":3,"SITRUSBERRY":3})
 for i in range(3):
  ck(E.complete(w,b.human_equipment,b,"fruit_drink",false,seller,w.pos(b.cell)).ok,"actual crafted drink uses one water and fruit")
 ck(w.Trainer.bag(w,seller).quantity("ECO_FRUIT_DRINK")==3 and w.Trainer.bag(w,seller).quantity("ECO_CANTEEN_FULL")==0 and w.Trainer.bag(w,seller).quantity("SITRUSBERRY")==0,"finite recipe stock conserved")
 a.thirst=65.0;b.thirst=0.0;b.energy=90.0
 var cap:int=w.Trainer.bag(w,own).capacity("ECO_CANTEEN")
 stock(w,a,{"ECO_CANTEEN":cap})
 var before:Dictionary=w.trainers.duplicate(true)
 ck(Settlement.buy_need(w,a,true)=="" and w.trainers==before,"no buy if container return cannot fit")
 var bag=w.Trainer.bag(w,own);bag.remove("ECO_CANTEEN",cap);w.trainers[own].bag=bag.snapshot()
 var state:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(state,region)
 var budget:Dictionary={a.uid:5,b.uid:5}
 Macro.human_settlement_work(state,ledger,budget)
 ck(budget[a.uid]==0 and budget[b.uid]==0,"dormant beverage transaction uses both work budgets")
 ck(state.animals[a.uid].thirst<30 and state.trainers[own].bag.get("ECO_CANTEEN",0)==1 and state.trainers[own].bag.get("ECO_FRUIT_DRINK",0)==0,"dormant actual hydration and returned container")
 ck(state.trainers[seller].bag.get("ECO_FRUIT_DRINK",0)==2 and state.trainers[seller].bag.get("ECO_WOOD",0)==8,"dormant payment and reserve")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"dormant water exchange restores")
 w.player_obstacle=sites[0]
 w.HumanNPC.execute(w,a)
 ck(a.thirst<30 and w.Trainer.bag(w,own).quantity("ECO_CANTEEN")==1 and w.Trainer.bag(w,own).quantity("ECO_FRUIT_DRINK")==0,"near resident buys drinks and keeps empty bottle")
 ck(w.Trainer.bag(w,seller).quantity("ECO_FRUIT_DRINK")==2 and w.Trainer.bag(w,seller).quantity("ECO_WOOD")==8 and w.Trainer.bag(w,own).quantity("ECO_WOOD")==2,"finite drink and barter conservation")
 ck(w.recent_events("trainer_trade").size()==1 and w.recent_events("human_used_item").any(func(e):return e.data.item=="ECO_FRUIT_DRINK" and e.data.returned=="ECO_CANTEEN"),"actual native drink and trade receipts")
 ck(w.Trainer.valid_money(w,w.trainers,w.animals,w.events),"single wallet ledger valid")
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
 ck(restored!=null and restored.Trainer.bag(restored,own).quantity("ECO_CANTEEN")==1,"native reload keeps returned bottle")
 done()
