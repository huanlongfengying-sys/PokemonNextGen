extends "res://tools/qa_player_retail_payroll_dec14.gd"
const Accounts=preload("res://runtime/ecology/ecology_enterprise_accounts.gd")
func run():
 if "--direct-stock" in OS.get_cmdline_user_args():
  await direct_stock();return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var N=w.HumanNPC;var Bld=w.Entities.Buildings
 var p:=site(g)
 check(p.x>=0,"native site")
 if p.x<0:root.remove_child(g);g.free();result();return
 var bag=T.bag(w,T.PLAYER);bag.add("ECO_BUILD_SHELF",1);w.trainers[T.PLAYER].bag=bag.snapshot()
 p+=Vector2i.RIGHT*3
 check(place(g,"ECO_BUILD_SHELF",p,p+Vector2i.DOWN),"native shelf")
 var shelf:Dictionary=Bld.layer_at(w,p,2)
 if shelf.is_empty():root.remove_child(g);g.free();result();return
 w.minute=600;g.native_avatar.publish(g)
 var seller:=resident(w,g.cell)
 check(not seller.is_empty(),"native supplier")
 if seller.is_empty():root.remove_child(g);g.free();result();return
 var who:String=N.owner(seller);var item:="ECO_COOKED_FRUIT"
 var price:int=T.trade_price(w,item,true);var bid:int=T.trade_price(w,item,false)
 check(price>0 and bid>0,"canonical prices")
 var stock=T.bag(w,who);stock.add(item,3);w.trainers[who].bag=stock.snapshot()
 w.trainers[T.PLAYER].money=price*3
 var start:int=T.money(w,T.PLAYER);var before:Dictionary=w.trainers[T.PLAYER].bag.duplicate(true)
 check(not N.enterprise_purchase_quote(w,g.cell,seller.uid,{},item,2).ok,"missing facility rejected")
 g.open_trade(seller.uid)
 var v=g.trade_view
 check(is_instance_valid(v) and v.purchase_site.item_count>0,"native adjacent procurement UI")
 if not is_instance_valid(v):root.remove_child(g);g.free();result();return
 for i in range(v.want.item_count):
  if v.want.get_item_metadata(i)==item:v.want.select(i);break
 for i in range(v.purchase_site.item_count):
  if v.purchase_site.get_item_metadata(i)==shelf.id:v.purchase_site.select(i);break
 v.amount.value=2;v.refresh_quote()
 check(not v.purchase_button.disabled,"valid physical purchase quote")
 v.purchase_button.pressed.emit()
 check(shelf.building.storage.get(item,0)==2 and T.bag(w,who).quantity(item)==1,"actual purchased stock delivered")
 check(T.money(w,T.PLAYER)==start-2*price and T.money(w,who)==2*price and w.trainers[T.PLAYER].bag==before,"exact money and carried bag conservation")
 var a:=Accounts.report(w,shelf.id)
 check(a.purchases==1 and a.purchased==2 and a.cash_out==2*price,"permanent purchase accounts")
 check(not N.enterprise_purchase_quote(w,g.cell,seller.uid,shelf,item,2).ok,"insufficient funds or stock rejects repeat")
 g.close_player_panels()
 check(g.building_action(shelf,"configure:1"),"native retail configuration")
 var buyer:Dictionary=seller
 var to:String=who
 if not Bld.near(w,shelf,w.pos(buyer.cell)):
  var moved:=false
  for d in w.DIRS:
   var q:Vector2i=w.pos(shelf.cell)+d
   if q==g.cell or not w.walkable(q):continue
   if N.move_to(w,buyer,q,5):
    for i in range(6000):
     if not buyer.has("rt_walk"):break
     w.Motor.advance_walk(w,buyer)
    if Bld.near(w,shelf,w.pos(buyer.cell)):moved=true;break
  check(moved,"native customer walks to shelf")
 buyer.hunger=65.0
 check(Bld.near(w,shelf,w.pos(buyer.cell)),"native customer physical contact")
 check(N.retail_sale(w,buyer,shelf,item),"actual shelf sale")
 a=Accounts.report(w,shelf.id)
 check(a.sales==1 and a.sold==1 and a.cash_in==bid and a.cash_out==2*price,"cashflow distinguishes receipts and expenses")
 check(T.money(w,T.PLAYER)+T.money(w,who)==start and T.valid_money(w,w.trainers,w.animals,w.events),"original wallet valid, no new currency")
 check(not N.retail_sale(w,buyer,shelf,item,2),"insufficient shelf stock rejects repeat")
 var bad:Dictionary=w.totals.duplicate(true);bad[Accounts.KEY][shelf.id].cash_out=0
 check(not Accounts.valid(bad,w.events),"missing expense rejected")
 var forged:Array=w.events.duplicate(true)
 var duplicated:Dictionary=w.recent_events("retail_sale").back().duplicate(true)
 forged.append(duplicated)
 var double_totals:Dictionary=w.totals.duplicate(true);Accounts.record(double_totals,duplicated)
 check(not Accounts.valid(double_totals,forged),"duplicate accounting without a second payment rejected")
 check(g.building_action(shelf,"storage"),"native accounts UI")
 if is_instance_valid(g.storage_view):
  g.storage_view.refresh(true)
  check(g.storage_view.accounts.text.contains(str(2*price)) and g.storage_view.accounts.text.contains(str(bid)),"actual cash in and out visible")
  if DisplayServer.get_name()!="headless":await capture("enterprise_accounts_dec14")
 g.close_player_panels()
 check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"native money and accounting reload")
 w=g.ecology
 check(Accounts.report(w,shelf.id)==a,"full accounting restored")
 # Deliberately roll only the historical presentation ring; no clock skip.
 for i in range(510):w.event("qa_ring_rollover","",{"i":i})
 check(Accounts.report(w,shelf.id)==a and Accounts.valid(w.totals,w.events),"accounts survive receipt ring eviction")
 check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"native reload after event ring rollover")
 check(Accounts.report(g.ecology,shelf.id)==a,"persisted cashflow remains exact")
 root.remove_child(g);g.free();result()

func direct_stock():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var N=w.HumanNPC;var Bld=w.Entities.Buildings
 var p:=site(g)
 check(p.x>=0,"legal commercial plot")
 if p.x<0:root.remove_child(g);g.free();result();return
 var bag=T.bag(w,T.PLAYER);bag.add("ECO_BUILD_SHELF",1);bag.add("ECO_BUILD_BALL_PRESS",1);bag.add("ECO_DRIED_FRUIT",2)
 var item:="ECO_COOKED_FRUIT";bag.add(item,bag.capacity(item)-bag.quantity(item));w.trainers[T.PLAYER].bag=bag.snapshot()
 check(place(g,"ECO_BUILD_SHELF",p,p+Vector2i.DOWN) and place(g,"ECO_BUILD_BALL_PRESS",p+Vector2i.RIGHT*2,p+Vector2i(2,1)),"actual shelf and employer facility")
 var shelf:Dictionary=Bld.layer_at(w,p,2);var press:Dictionary=Bld.layer_at(w,p+Vector2i.RIGHT*2,2)
 if shelf.is_empty() or press.is_empty():root.remove_child(g);g.free();result();return
 w.minute=600;g.native_avatar.publish(g)
 check(stand(g,p+Vector2i(2,1)) and Bld.transfer(w,press,g.cell,"ECO_DRIED_FRUIT",2,true),"finite wage stock")
 check(stand(g,p+Vector2i(1,0)),"shared physical interaction cell")
 var seller:=resident(w,g.cell);var worker:=resident(w,g.cell)
 check(not seller.is_empty() and not worker.is_empty(),"two real residents")
 if seller.is_empty() or worker.is_empty():root.remove_child(g);g.free();result();return
 var who:String=N.owner(seller);var price:int=T.trade_price(w,item,true);var bid:int=T.trade_price(w,item,false)
 var stock=T.bag(w,who);stock.add(item,3);w.trainers[who].bag=stock.snapshot()
 w.trainers[T.PLAYER].money=price*2;w.trainers[who].money=0
 var opening:int=T.money(w,T.PLAYER);var carry:Dictionary=w.trainers[T.PLAYER].bag.duplicate(true)
 check(not T.trade_quote(w,g.cell,seller.uid,item,2,"",0).ok,"full carried stack rejects ordinary purchase")
 check(N.hire_supplier(w,g.cell,worker.uid,press.id,2),"actual wage reservation")
 check(not Accounts.facility_trade_quote(w,g.cell,seller.uid,press,"ECO_DRIED_FRUIT",1,false).ok,"reserved payroll cannot be sold")
 check(not Accounts.facility_trade_quote(w,g.cell+Vector2i(8,0),seller.uid,shelf,item,2,true).ok,"nonadjacent facility rejected")
 check(not Accounts.facility_trade_quote(w,g.cell,seller.uid,shelf.duplicate(true),item,2,true).ok,"forged facility rejected")
 var events_before:int=w.events.size();var q:Dictionary=Accounts.facility_trade_quote(w,g.cell,seller.uid,shelf,item,2,true)
 check(q.ok and w.trainers[T.PLAYER].bag==carry and shelf.building.storage.is_empty() and T.money(w,T.PLAYER)==opening and w.events.size()==events_before,"quote leaves actual inventories, wallet and journal unchanged")
 g.open_trade(seller.uid);await process_frame
 var v=g.trade_view
 check(is_instance_valid(v) and v.visible,"native trade dialog")
 if not is_instance_valid(v):root.remove_child(g);g.free();result();return
 for i in range(v.want.item_count):
  if v.want.get_item_metadata(i)==item:v.want.select(i);break
 for i in range(v.purchase_site.item_count):
  if v.purchase_site.get_item_metadata(i)==shelf.id:v.purchase_site.select(i);break
 v.refresh_sale_items();v.amount.value=2;v.refresh_quote()
 check(v.exchange_button.disabled and not v.purchase_button.disabled,"full backpack permits direct warehouse purchase only")
 g.live_save_dirty=false;v.purchase_button.pressed.emit()
 check(g.live_save_dirty,"actual warehouse purchase marks normal save dirty")
 check(shelf.building.storage.get(item,0)==2 and T.bag(w,who).quantity(item)==1 and w.trainers[T.PLAYER].bag==carry,"physical warehouse purchase conserves both inventories")
 check(T.money(w,T.PLAYER)==0 and T.money(w,who)==opening,"exact initial payment")
 check(not Accounts.facility_trade(w,g.cell,seller.uid,shelf,item,1,true).ok and shelf.building.storage.get(item,0)==2,"unfunded repeat purchase denied")
 for i in range(v.sale_item.item_count):
  if v.sale_item.get_item_metadata(i)==item:v.sale_item.select(i);break
 v.sale_qty.value=1;v.refresh_quote()
 check(not v.sale_button.disabled,"native warehouse sale available")
 g.live_save_dirty=false;v.sale_button.pressed.emit()
 check(g.live_save_dirty,"actual warehouse sale marks normal save dirty")
 check(shelf.building.storage.get(item,0)==1 and T.bag(w,who).quantity(item)==2 and w.trainers[T.PLAYER].bag==carry,"actual direct sale conserves stock and carried stack")
 check(T.money(w,T.PLAYER)==bid and T.money(w,who)==opening-bid,"direct sale pays real existing wallet")
 check(not Accounts.facility_trade(w,g.cell,seller.uid,shelf,item,2,false).ok and shelf.building.storage.get(item,0)==1,"oversale rejected atomically")
 var a:=Accounts.report(w,shelf.id)
 check(a.purchases==1 and a.purchased==2 and a.sales==1 and a.sold==1 and a.cash_in==bid and a.cash_out==opening,"one permanent facility account for both transactions")
 check(T.valid_money(w,w.trainers,w.animals,w.events) and Accounts.valid(w.totals,w.events),"original money and receipt proofs valid")
 check(N.reserved_wages(w,press)==2 and press.building.storage.get("ECO_DRIED_FRUIT",0)==2,"payroll untouched")
 g.close_player_panels()
 check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"native warehouse trade reload")
 w=g.ecology
 check(Accounts.report(w,shelf.id)==a and w.resources[shelf.id].building.storage.get(item,0)==1 and T.money(w,T.PLAYER)==bid and w.trainers[T.PLAYER].bag==carry,"actual income, stock and full carried stack persist")
 root.remove_child(g);g.free();result()
