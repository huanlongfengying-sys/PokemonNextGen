extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 var cells:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y);var row:Array=[p,p+Vector2i.RIGHT*2,p+Vector2i.DOWN*2]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q) and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<3)):
    cells=row;break
  if not cells.is_empty():break
 if not ck(cells.size()==3,"legal adjacent supplier merchant consumer plots"):done();return
 w.minute=600
 var people:Array=[]
 for p in cells:
  var uid:String=w.spawn("HUMAN",p,"MALE",false,[],false)
  if not ck(uid!="","actual native resident"):done();return
  var a:Dictionary=w.animals[uid]
  a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
  people.append(a)
 var merchant:Dictionary=people[0];var producer:Dictionary=people[1];var consumer:Dictionary=people[2]
 var T=w.Trainer;var m:=Settlement.owner(merchant);var p:=Settlement.owner(producer);var c:=Settlement.owner(consumer)
 merchant.human_mind.occupation={"region":region,"role":"merchant","door":merchant.cell.duplicate()}
 if "--travel" in OS.get_cmdline_user_args():
  var item:="ECO_CANTEEN_FULL"
  stock(w,merchant,{item:5})
  consumer.thirst=26.0
  var funds:int=T.trade_price(w,item,true)*4
  w.trainers[c].money=funds
  var far=Macro.Ledger.new(w.snapshot(),region)
  if not ck(far.load_identity() and funds>0,"tradable water and valid catalog"):done();return
  var slots:Dictionary={consumer.uid:5,merchant.uid:5}
  for world in [w,far]:
   var buyer:Dictionary=world.animals[consumer.uid]
   var duration:int=world.HumanNPC.prepare_trip(world,buyer,48,5,slots if world==far else null)
   ck(duration==5 and T.bag(world,c).quantity(item)==1 and T.bag(world,m).quantity(item)==4,"traveller buys actual water")
   ck(T.money(world,c)<funds and T.money(world,c)+T.money(world,m)==funds,"seller receives real payment")
   buyer.human_mind.procurement={"item":item,"quantity":1,"region":region}
   ck(preload("res://runtime/ecology/ecology_kanto_migration.gd").travel_stock(world,buyer).water==0,"reserved delivery is not travel water")
  ck(slots[merchant.uid]==0 and T.money(w,m)==T.money(far,m),"remote seller time and same price")
  done();return
 consumer.human_mind.aim="ECO_WOOD"
 var price:int=T.stock_price(T.trade_price(w,"ECO_WOOD",true),6,0)
 stock(w,producer,{"ECO_WOOD":6})
 # Finite starting cash fixture only; no mint during autonomous transactions.
 w.trainers[m].money=price*4
 w.trainers[c].money=price*2
 var total:int=T.money(w,m)+T.money(w,p)+T.money(w,c)
 var initial:Dictionary=w.snapshot()
 var state:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(state,region)
 var budget:Dictionary={merchant.uid:5,producer.uid:0,consumer.uid:0}
 ck(Settlement.commercial_exchange(ledger,state.animals[merchant.uid],budget).is_empty(),"remote seller cannot trade without paid time")
 budget[producer.uid]=5
 Macro.human_farm_work(state,ledger,budget)
 ck(budget[merchant.uid]==0 and budget[producer.uid]==0 and state.trainers[m].bag.get("ECO_WOOD",0)==4 and state.trainers[p].bag.get("ECO_WOOD",0)==2,"dormant merchant acquires actual supplier surplus with both budgets")
 ck(state.trainers[p].money==price*4 and state.trainers[m].money==0,"producer receives actual finite income")
 ledger.minute=660;state.minute=660;budget={consumer.uid:5,merchant.uid:5,producer.uid:0}
 Macro.human_farm_work(state,ledger,budget)
 ck(state.trainers[c].bag.get("ECO_WOOD",0)>0 and state.trainers[m].money>0 and budget[merchant.uid]==0 and budget[consumer.uid]==0,"dormant consumer pays merchant for actual production input")
 ck(state.trainers[m].money+state.trainers[p].money+state.trainers[c].money==total and state.trainers[m].bag.get("ECO_WOOD",0)+state.trainers[p].bag.get("ECO_WOOD",0)+state.trainers[c].bag.get("ECO_WOOD",0)==6,"remote cash and cargo conservation")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"remote commercial network restores native wallets")
 # Replay the actual supplier receipt, keeping the primary trade fixture untouched.
 var resale:Dictionary=state.duplicate(true)
 var shop_world=Macro.Ledger.new(resale,region)
 if not ck(shop_world.load_identity(),"resale catalog"):done();return
 var vendor:Dictionary=resale.animals[producer.uid]
 var source:Dictionary=resale.animals[merchant.uid]
 vendor.human_mind.erase("occupation")
 vendor.human_mind.aim=""
 source.human_due=shop_world.minute
 vendor.human_due=shop_world.minute
 var shifts:Dictionary={vendor.uid:5,source.uid:5}
 stock(shop_world,source,{"ECO_WOOD":1})
 var cash:int=T.money(shop_world,p)
 ck(shop_world.HumanNPC.paid_commercial_work(shop_world,vendor,5,shifts)==0 and T.money(shop_world,p)==cash,"seller declines loss-making restock")
 stock(shop_world,source,{"ECO_WOOD":8})
 var units:int=T.bag(shop_world,m).quantity("ECO_WOOD")
 ck(shop_world.HumanNPC.paid_commercial_work(shop_world,vendor,5,shifts)==5 and shifts[source.uid]==0,"recent sale opens paid replenishment without job title")
 ck(T.bag(shop_world,p).quantity("ECO_WOOD")==3 and T.bag(shop_world,m).quantity("ECO_WOOD")==units-1 and T.money(shop_world,p)<cash and T.money(shop_world,p)+T.money(shop_world,m)+T.money(shop_world,c)==total,"one resale unit and conserved money")
 # Independent near branch: original executor, same initial inventory.
 w.player_obstacle=w.pos(merchant.cell)
 w.HumanNPC.execute(w,merchant)
 ck(T.bag(w,m).quantity("ECO_WOOD")==4 and T.money(w,p)==price*4,"live merchant executes paid restocking")
 w.minute+=60;consumer.human_due=w.minute;merchant.human_due=w.minute
 w.HumanNPC.execute(w,consumer)
 ck(T.bag(w,c).quantity("ECO_WOOD")>0 and T.money(w,m)>0,"live consumer demand buys merchant stock")
 ck(T.money(w,m)+T.money(w,p)+T.money(w,c)==total and T.bag(w,m).quantity("ECO_WOOD")+T.bag(w,p).quantity("ECO_WOOD")+T.bag(w,c).quantity("ECO_WOOD")==6,"near stock and cash conserved")
 ck(T.valid_money(w,w.trainers,w.animals,w.events) and Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native currency receipts survive reload")
 # Facility dependency may request a different material than the
 # resident's personal project. Both parties must have actual time.
 var exact:Dictionary=initial.duplicate(true);var exact_ledger=Macro.Ledger.new(exact,region)
 ck(exact_ledger.load_identity(),"independent facility fixture loads original identity")
 var ec:Dictionary=exact.animals[consumer.uid]
 var em:Dictionary=exact.animals[merchant.uid]
 stock(exact_ledger,em,{"ECO_STONE":5})
 var funds:int=T.trade_price(exact_ledger,"ECO_STONE",true)*2
 exact.trainers[c].money=funds
 var total_before:int=exact.trainers[c].money+exact.trainers[m].money
 var eb:Dictionary={consumer.uid:5,merchant.uid:0}
 ck(exact_ledger.HumanNPC.paid_commercial_work(exact_ledger,ec,5,eb,"ECO_STONE",1)==0,"facility request respects seller budget")
 eb[merchant.uid]=5
 ck(exact_ledger.HumanNPC.paid_commercial_work(exact_ledger,ec,5,eb,"ECO_STONE",1)==5 and eb[merchant.uid]==0 and exact.trainers[c].bag.get("ECO_STONE",0)==1 and exact.trainers[m].bag.get("ECO_STONE",0)==4,"facility demand purchases exact missing input and pays seller time")
 ck(exact.trainers[c].money+exact.trainers[m].money==total_before,"facility purchase conserves original wallets")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(exact)))!=null,"facility purchase restores native wallet")
 var sale:Dictionary=initial.duplicate(true)
 var market=Macro.Ledger.new(sale,region)
 if not ck(market.load_identity(),"finished goods fixture restores identity"):done();return
 var shopper:Dictionary=sale.animals[consumer.uid]
 var shop:Dictionary=sale.animals[merchant.uid]
 stock(market,shop,{"POKEBALL":1})
 var ask:int=T.stock_price(T.trade_price(market,"POKEBALL",true),1,0)
 sale.trainers[c].money=ask
 var opening:int=sale.trainers[m].money
 var time:Dictionary={consumer.uid:5,merchant.uid:5}
 var quotes:Array=[]
 market.HumanNPC.purchase_option(market,shopper,{},"POKEBALL",1,"POKEBALL",{},quotes,time)
 if not ck(quotes.size()==1 and quotes[0].seller==merchant.uid,"one real seller quoted"):done();return
 time[merchant.uid]=0
 var before:Dictionary=sale.trainers.duplicate(true)
 ck(not market.HumanNPC.execute_purchase(market,shopper,quotes[0],time) and before==sale.trainers,"unavailable seller invalidates quote without transfers")
 time[merchant.uid]=5
 var bought:bool=market.HumanNPC.career_supply(market,shopper,["POKEBALL"],1,time)
 ck(bought and time[merchant.uid]==0 and sale.trainers[c].bag.get("POKEBALL",0)==1 and sale.trainers[m].bag.get("POKEBALL",0)==0,"finished product purchased instead of crafting")
 ck(sale.trainers[c].money==0 and sale.trainers[m].money==opening+ask and T.valid_money(market,sale.trainers,sale.animals,sale.events),"finished product price and wallet conservation")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(sale)))!=null,"finished purchase survives reload")
 done()
