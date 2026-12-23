extends "res://tools/qa_world_market_dec13.gd"
func run():
 var w=Session.create_at_epoch("1,0",0)
 if not ck(w!=null,"native regional world"):done();return
 var sites:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y)
   var row:Array=[p,p+Vector2i.RIGHT,p+Vector2i.DOWN]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(q,w.pos(a.cell))<3)):
    sites=row;break
  if not sites.is_empty():break
 if not ck(sites.size()==3,"three legitimate adjacent human sites"):done();return
 w.minute=600
 var people:Array=[]
 for p in sites:
  var uid:String=w.spawn("HUMAN",p,"MALE",false,[],true)
  if not ck(uid!="","native resident"):done();return
  var a:Dictionary=w.animals[uid]
  a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0;a.social=0.0
  people.append(a)
 var buyer:Dictionary=people[0];var seller:Dictionary=people[1];var poor:Dictionary=people[2]
 var item:="";var payment:="";var quantity:=0
 for id in w.Entities.Berries.rows():
  if not w.Entities.Berries.wild_food(id) or not Settlement.need_gain(w,buyer,id,false):continue
  var ask:int=w.Trainer.stock_price(w.Trainer.trade_price(w,id,true),3,0)
  if ask<=0:continue
  for material in Settlement.MATERIALS:
   for n in range(1,9):
    var bid:int=w.Trainer.stock_price(w.Trainer.trade_price(w,material,false),n+Settlement.material_reserve(material),0)
    if bid>0 and ask==n*bid:
     item=id;payment=material;quantity=n;break
   if item!="":break
  if item!="":break
 if not ck(item!="","actual catalog supplies balanced barter prices"):done();return
 stock(w,buyer,{payment:quantity+Settlement.material_reserve(payment)})
 stock(w,seller,{item:3})
 var own:=Settlement.owner(buyer);var other:=Settlement.owner(seller);var needy:=Settlement.owner(poor)
 var first:Dictionary=w.trainers.duplicate(true)
 poor.hunger=65.0
 ck(Settlement.buy_need(w,poor,false)=="" and w.trainers==first,"unfunded resident cannot get free stock")
 buyer.hunger=65.0;seller.hunger=40.0
 ck(Settlement.buy_need(w,buyer,false)=="" and w.trainers==first,"hungry seller retains its own food")
 seller.hunger=0.0
 # Same initial real bodies and finite inventories on the dormant owner.
 var state:Dictionary=w.snapshot()
 var ledger=Macro.Ledger.new(state,"1,0")
 var dormant_before:Dictionary=state.trainers.duplicate(true)
 var budget:Dictionary={buyer.uid:5,seller.uid:0,poor.uid:5}
 Macro.human_settlement_work(state,ledger,budget)
 ck(state.trainers==dormant_before and budget[buyer.uid]==5,"remote seller without free labor cannot sell")
 budget[seller.uid]=5
 Macro.human_settlement_work(state,ledger,budget)
 ck(budget[buyer.uid]==0 and budget[seller.uid]==0 and budget[poor.uid]==5,"dormant trade uses both existing budgets only")
 ck(state.trainers[other].bag.get(item,0)==2 and state.trainers[other].bag.get(payment,0)==quantity and state.animals[buyer.uid].hunger<65.0,"dormant residents actually barter and consume")
 ck(state.events.any(func(e):return e.kind=="remote_human_need_trade" and e.uid==buyer.uid and e.data.consumed),"same native item consumption recorded in remote scheduler")
 var paid:Dictionary=state.trainers.duplicate(true)
 Macro.human_settlement_work(state,ledger,budget)
 ck(state.trainers==paid,"remote repeat cannot duplicate paid trade")
 ck(Session.restore_native("1,0",JSON.parse_string(JSON.stringify(state)))!=null,"dormant exchange restores as native world")
 w.player_obstacle=sites[0]
 buyer.human_due=w.minute
 seller.human_due=w.minute
 var hunger:float=buyer.hunger
 w.HumanNPC.execute(w,buyer)
 ck(w.Trainer.bag(w,own).quantity(item)==0 and buyer.hunger<hunger,"ordinary hungry NPC buys and actually eats")
 ck(w.Trainer.bag(w,other).quantity(item)==2 and w.Trainer.bag(w,other).quantity(payment)==quantity,"supplier reserve and real payment retained")
 ck(w.Trainer.bag(w,own).quantity(payment)==Settlement.material_reserve(payment),"buyer material reserve remains")
 ck(w.Trainer.money(w,own)==0 and w.Trainer.money(w,other)==0 and w.Trainer.money(w,needy)==0,"no new cash minted")
 ck(w.recent_events("trainer_trade").size()==1 and w.recent_events("human_ate").size()==1,"actual existing trade and meal receipts")
 w.minute+=5
 buyer.hunger=65.0
 var after:Dictionary=w.trainers.duplicate(true)
 ck(Settlement.buy_need(w,buyer,false)=="" and w.trainers==after,"repeat action cannot consume reserve")
 ck(w.Trainer.valid_money(w,w.trainers,w.animals,w.events),"canonical wallet validator")
 var restored=Session.restore_native("1,0",JSON.parse_string(JSON.stringify(w.snapshot())))
 ck(restored!=null,"native JSON reload")
 if restored!=null:
  var conserved:bool=true
  for id in [own,other,needy]:
   for goods in [item,payment]:conserved=conserved and restored.Trainer.bag(restored,id).quantity(goods)==w.Trainer.bag(w,id).quantity(goods)
   conserved=conserved and restored.Trainer.money(restored,id)==w.Trainer.money(w,id)
  ck(conserved and is_equal_approx(float(restored.animals[buyer.uid].hunger),float(buyer.hunger)),"inventory and needs persist")
 done()
