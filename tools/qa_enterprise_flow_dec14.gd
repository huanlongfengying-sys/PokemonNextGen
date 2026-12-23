extends "res://tools/qa_player_retail_payroll_dec14.gd"
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var N=w.HumanNPC;var Bld=w.Entities.Buildings
 var p:=site(g)
 check(p.x>=0,"legal industrial logistics site")
 if p.x<0:root.remove_child(g);g.free();result();return
 var bag=T.bag(w,T.PLAYER)
 for pair in [["ECO_BUILD_CHEST",1],["ECO_BUILD_CONVEYOR",2],["ECO_BUILD_BALL_PRESS",1],["ECO_BUILD_SHELF",1],["ECO_BUILD_GENERATOR",1],["ECO_WOOD",4],["ECO_RAW_METAL",3],["REDAPRICORN",3],["ECO_CHARCOAL",6],["ECO_DRIED_FRUIT",2],["ECO_PLANK",4]]:
  bag.add(pair[0],pair[1])
 w.trainers[T.PLAYER].bag=bag.snapshot()
 var rows:Dictionary={}
 for row in [["ECO_BUILD_CHEST",0,0],["ECO_BUILD_CONVEYOR",1,0],["ECO_BUILD_BALL_PRESS",2,0],["ECO_BUILD_CONVEYOR",3,0],["ECO_BUILD_SHELF",4,0],["ECO_BUILD_GENERATOR",2,-1]]:
  var q:=p+Vector2i(row[1],row[2]);var at:=q+Vector2i.DOWN if row[2]==0 else q+Vector2i.RIGHT
  check(place(g,row[0],q,at),"player builds actual "+row[0]+str(q))
  rows[str(Vector2i(row[1],row[2]))]=Bld.layer_at(w,q,2)
 if rows.values().any(func(r):return r.is_empty()):root.remove_child(g);g.free();result();return
 var chest:Dictionary=rows[str(Vector2i(0,0))];var inbelt:Dictionary=rows[str(Vector2i(1,0))]
 var press:Dictionary=rows[str(Vector2i(2,0))];var outbelt:Dictionary=rows[str(Vector2i(3,0))]
 var shelf:Dictionary=rows[str(Vector2i(4,0))];var gen:Dictionary=rows[str(Vector2i(2,-1))]
 w.minute=600;g.native_avatar.publish(g)
 check(stand(g,p+Vector2i.DOWN),"native chest interaction")
 for pair in [["ECO_WOOD",4],["ECO_RAW_METAL",3],["REDAPRICORN",3]]:
  check(Bld.transfer(w,chest,g.cell,pair[0],pair[1],true),"finite input stock "+pair[0])
 check(stand(g,p+Vector2i(2,1)) and Bld.transfer(w,press,g.cell,"ECO_DRIED_FRUIT",2,true),"payroll stock stays in machine")
 check(stand(g,p+Vector2i(4,1)) and g.building_action(shelf,"configure:1") and Bld.transfer(w,shelf,g.cell,"ECO_PLANK",4,true),"real retail operation and initial shelf stock")
 check(stand(g,p+Vector2i(3,-1)) and g.building_action(gen,"fuel"),"native finite generator fuel")
 var initial_fuel:int=T.bag(w,T.PLAYER).quantity("ECO_CHARCOAL")
 for i in range(1,8):
  w.minute=600+60*i
  if i in [4,7]:
   check(g.building_action(gen,"fuel"),"finite periodic refuel")
  Bld.facility_hourly(w)
  print("FLOW_HOUR ",i," powered=",Bld.power_active(w,press)," chest=",chest.building.storage," input=",inbelt.building.storage," press=",press.building.storage," output=",outbelt.building.storage," shelf=",shelf.building.storage)
  if i==1:
   check(inbelt.building.storage.has("ECO_RAW_METAL") and not inbelt.building.storage.has("ECO_WOOD"),"mixed chest chooses actual downstream ingredient")
  check(press.building.storage.get("ECO_DRIED_FRUIT",0)==2,"conveyor cannot steal payroll")
 check(chest.building.storage.get("ECO_WOOD",0)==4 and not press.building.storage.has("ECO_WOOD"),"unrelated stock stays at source")
 check(int(shelf.building.storage.get("POKEBALL",0))>=1,"native powered press output traverses actual conveyor into retail shelf")
 # Two sales require two actual arrivals. Settle the last production
 # interval before opening the shop at minute 1080.
 w.minute=1080
 Bld.facility_hourly(w)
 print("FLOW_RESULT press=",press.building.storage," belt=",outbelt.building.storage," shelf=",shelf.building.storage)
 check(int(shelf.building.storage.get("POKEBALL",0))>=2,"two factory products arrive before both sales")
 var balls:int=0
 for r in [press,outbelt,shelf]:balls+=int(r.building.storage.get("POKEBALL",0))
 var raw:int=0;var fruit:int=0
 for r in [chest,inbelt,press]:
  raw+=int(r.building.storage.get("ECO_RAW_METAL",0));fruit+=int(r.building.storage.get("REDAPRICORN",0))
 check(raw+balls==3 and fruit+balls==3 and T.bag(w,T.PLAYER).quantity("ECO_CHARCOAL")==initial_fuel-4,"raw ingredients, outputs and fuel are conserved")
 # Two real buyers, separate finite opening wallets only; no new money
 # after transactions start. Test full carried stack independently of shelf.
 var buyer:Dictionary={};var trainer:Dictionary={}
 for d in w.DIRS:
  var q:Vector2i=w.pos(shelf.cell)+d
  if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
  var uid:String=w.spawn("HUMAN",q,"FEMALE",false,[],false)
  if uid=="":continue
  var a:Dictionary=w.animals[uid]
  a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
  if buyer.is_empty():buyer=a
  else:trainer=a;break
 check(not buyer.is_empty() and not trainer.is_empty(),"two real customers adjacent to shop")
 if buyer.is_empty() or trainer.is_empty():root.remove_child(g);g.free();result();return
 var who:String=N.owner(buyer);var to:String=N.owner(trainer)
 var plank_price:int=T.trade_price(w,"ECO_PLANK",false);var ball_price:int=T.trade_price(w,"POKEBALL",false)
 w.trainers[who].money=plank_price*2;w.trainers[to].money=ball_price
 # Opening supplies for the barter buyer, kept separate from all factory
 # input accounting and before either buyer starts a transaction.
 var pay_id:="";var pay_n:=0
 for id in ["ECO_RAW_METAL","ECO_WOOD","ECO_FIBER","ECO_STONE"]:
  var ask:int=T.trade_price(w,id,true)
  if ask>0 and ball_price%ask==0 and ball_price/ask<=8:
   pay_id=id;pay_n=ball_price/ask;break
 check(pay_id!="","canonical equal-value material offer")
 if pay_id=="":root.remove_child(g);g.free();result();return
 var payment_bag=T.bag(w,to)
 var reserve:int=N.Settlement.material_reserve(pay_id)
 check(payment_bag.add(pay_id,pay_n+reserve),"finite initial customer material stock")
 w.trainers[to].bag=payment_bag.snapshot()
 buyer.human_mind.aim="ECO_BUILD_FLOOR"
 trainer.human_mind.occupation={"region":str(w.get_meta("region_id","local")),"role":"trainer","door":trainer.cell.duplicate()}
 bag=T.bag(w,T.PLAYER)
 check(bag.add("ECO_PLANK",bag.capacity("ECO_PLANK")-bag.quantity("ECO_PLANK")),"isolated full carried stack")
 w.trainers[T.PLAYER].bag=bag.snapshot()
 var carry:Dictionary=bag.snapshot();var balance:int=T.money(w,T.PLAYER);var shelf_balls:int=shelf.building.storage.get("POKEBALL",0)
 # Daylight after industry test advances clock; original work eligibility
 # is used, and neither buyer receives any artificial new goods.
 buyer.human_due=w.minute;trainer.human_due=w.minute
 if "--archived-customer" in OS.get_cmdline_user_args():
  var supplies=T.bag(w,who)
  check(supplies.add("ECO_COOKED_FRUIT",2) and supplies.add("ECO_CANTEEN_FULL",1),"finite opening buyer reserves")
  w.trainers[who].bag=supplies.snapshot()
  var C=load("res://runtime/ecology/ecology_snapshot_cohorts.gd")
  var state:Dictionary=w.snapshot()
  var ledger=C.Ledger.new(state,str(w.get_meta("region_id","local")))
  check(ledger.load_identity(),"archived buyer identity loaded")
  var budgets:Dictionary={buyer.uid:5}
  C.human_farm_work(state,ledger,budgets)
  check(budgets[buyer.uid]==0,"purchase consumes original five-minute labor")
  check(T.bag(ledger,who).quantity("ECO_PLANK")==2 and state.resources[shelf.id].building.storage.get("ECO_PLANK",0)==2,"archived scheduler buys actual required construction material")
  check(T.money(ledger,who)==0 and T.money(ledger,T.PLAYER)==balance+2*plank_price and state.trainers[T.PLAYER].bag==carry,"cash conserved and carried stack untouched")
  var after:Dictionary=state.resources[shelf.id].building.storage.duplicate()
  C.human_farm_work(state,ledger,budgets)
  check(state.resources[shelf.id].building.storage==after,"exhausted budget cannot buy again")
  check(T.valid_money(ledger,state.trainers,state.animals,state.events),"same wallet validates original receipts")
  var S=load("res://runtime/ecology/ecology_region_session.gd")
  check(S.restore_native(str(w.get_meta("region_id","local")),JSON.parse_string(JSON.stringify(state)))!=null,"archived sale and owner restore")
  root.remove_child(g);g.free();result();return
 check(N.retail_production(w,buyer),"real dependency planner buys missing finished input")
 check(T.bag(w,who).quantity("ECO_PLANK")==2 and shelf.building.storage.get("ECO_PLANK",0)==2 and T.money(w,who)==0,"two plank sale delivers actual materials and debits wallet")
 check(w.trainers[T.PLAYER].bag==carry,"full original carried bag unchanged")
 check(N.retail_production(w,trainer),"trainer buys actual factory ball")
 check(T.bag(w,to).quantity("POKEBALL")==1 and shelf.building.storage.get("POKEBALL",0)==shelf_balls-1 and T.money(w,to)==0,"factory output reaches actual trainer with real payment")
 check(T.money(w,T.PLAYER)==balance+2*plank_price+ball_price and T.valid_money(w,w.trainers,w.animals,w.events),"one original wallet and exact sale receipts")
 check(not N.retail_production(w,buyer),"unfunded customer cannot repeat purchase")
 var opened:=false
 for d in w.DIRS:
  var at:Vector2i=w.pos(shelf.cell)+d
  if stand(g,at) and g.building_action(shelf,"storage"):opened=true;break
 check(opened,"real retail UI")
 if is_instance_valid(g.storage_view):
  g.storage_view.refresh(true)
  check(g.storage_view.accounts.visible and g.storage_view.accounts.text.contains(str(T.money(w,T.PLAYER))),"native shelf accounts expose retained receipt revenue and original wallet")
  check(not N.retail_production(w,trainer),"cash-only setting does not buy unwanted material")
  g.storage_view.operation.select(2);g.storage_view.operation.item_selected.emit(2)
  check(Bld.setting(shelf).get("barter",false),"player explicitly enables exchange through original building UI")
  var cash_before:int=T.money(w,T.PLAYER)
  check(N.retail_production(w,trainer),"cashless trainer purchases factory product with actual surplus material")
  check(T.bag(w,to).quantity("POKEBALL")==2 and T.bag(w,to).quantity(pay_id)==reserve and shelf.building.storage.get(pay_id,0)==pay_n and shelf.building.storage.get("POKEBALL",0)==shelf_balls-2,"exact barter debits both inventories and preserves reserve")
  check(T.money(w,T.PLAYER)==cash_before and T.money(w,to)==0 and w.trainers[T.PLAYER].bag==carry and T.valid_money(w,w.trainers,w.animals,w.events),"barter neither issues currency nor changes carried inventory")
  check(not N.retail_production(w,trainer),"no repeated purchase without genuine demand")
  g.storage_view.refresh(true)
  check(g.storage_view.accounts.text.contains(str(cash_before)),"retained receipt accounting stays consistent after barter")
  if DisplayServer.get_name()!="headless":await capture("enterprise_flow_dec14")
 g.close_player_panels()
 check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"native production, transportation, stock and wallet reload")
 w=g.ecology
 check(w.resources[shelf.id].building.storage.get("POKEBALL",0)==shelf_balls-2 and w.resources[shelf.id].building.storage.get(pay_id,0)==pay_n and T.money(w,T.PLAYER)==balance+2*plank_price+ball_price,"actual sales and logistics persist")
 root.remove_child(g);g.free();result()
