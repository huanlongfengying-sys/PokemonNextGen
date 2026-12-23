extends "res://tools/qa_formal_buildings_dec09.gd"
func resident(w,at:Vector2i,limit:int=3)->Dictionary:
 for radius in range(2,limit+1):
  for dy in range(-radius,radius+1):
   for dx in range(-radius,radius+1):
    if absi(dx)+absi(dy)!=radius:continue
    var q:=at+Vector2i(dx,dy)
    if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
    var uid:String=w.spawn("HUMAN",q,"MALE",false,[],false)
    if uid=="":continue
    var a:Dictionary=w.animals[uid]
    a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
    return a
 return {}
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var N=w.HumanNPC;var Bld=w.Entities.Buildings
 var p:=site(g)
 check(p.x>=0,"legal commercial plot")
 if p.x<0:root.remove_child(g);g.free();result();return
 var bag=T.bag(w,T.PLAYER)
 for id in {"ECO_BUILD_BALL_PRESS":1,"ECO_BUILD_SHELF":1,"ECO_DRIED_FRUIT":5,"ECO_COOKED_FRUIT":3,"ECO_BUILD_CHEST":1}:
  bag.add(id,{"ECO_BUILD_BALL_PRESS":1,"ECO_BUILD_SHELF":1,"ECO_DRIED_FRUIT":5,"ECO_COOKED_FRUIT":3,"ECO_BUILD_CHEST":1}[id])
 w.trainers[T.PLAYER].bag=bag.snapshot()
 check(place(g,"ECO_BUILD_BALL_PRESS",p,p+Vector2i.DOWN),"actual player machine")
 check(place(g,"ECO_BUILD_SHELF",p+Vector2i.RIGHT*3,p+Vector2i(3,1)),"actual player retail shelf")
 check(place(g,"ECO_BUILD_CHEST",p+Vector2i(2,2),p+Vector2i(2,1)),"actual player chest")
 print("RETAIL_SETUP ",p," ",T.bag(w,T.PLAYER).snapshot()," ",g.cell)
 var press:Dictionary=Bld.layer_at(w,p,2);var shelf:Dictionary=Bld.layer_at(w,p+Vector2i.RIGHT*3,2);var chest:Dictionary=Bld.layer_at(w,p+Vector2i(2,2),2)
 if press.is_empty() or shelf.is_empty() or chest.is_empty():root.remove_child(g);g.free();result();return
 w.minute=600;g.native_avatar.publish(g)
 check(stand(g,p+Vector2i.DOWN) and Bld.transfer(w,press,g.cell,"ECO_DRIED_FRUIT",3,true),"three original wage units stored")
 var people:Array=[]
 for i in range(3):
  var a:=resident(w,g.cell)
  if a.is_empty():break
  people.append(a)
 check(people.size()==3,"three independent actual resident bodies")
 if people.size()!=3:root.remove_child(g);g.free();result();return
 var a:Dictionary=people[0];var b:Dictionary=people[1];var c:Dictionary=people[2]
 var hired:Array=[]
 for person in people:
  if T.trade_owner(w,g.cell,person.uid)!="":hired.append(person)
 check(hired.size()==3,"all three can legally meet player")
 if hired.size()!=3:root.remove_child(g);g.free();result();return
 check(N.hire_supplier(w,g.cell,a.uid,press.id,2) and N.hire_supplier(w,g.cell,b.uid,press.id,1),"two independent contracts reserve exactly three wage units")
 check(N.reserved_wages(w,press)==3 and N.employment_wages(w,press)==0 and not N.hire_supplier(w,g.cell,c.uid,press.id,1),"overbooking rejected without changing stock")
 check(not Bld.transfer(w,press,g.cell,"ECO_DRIED_FRUIT",1,false) and not Bld.storage_move(w,press,chest,"ECO_DRIED_FRUIT"),"manual and automatic withdrawals cannot steal reserved wages")
 var original_obstacle:Vector2i=w.player_obstacle
 w.player_obstacle=Vector2i(-1,-1)
 w.configure_cohort_policy(Vector2i(-1,-1),32,"")
 w.HabitatOwner.admit(w)
 check(w.habitat_records.has(a.uid) and w.habitat_records.has(b.uid) and not w.animals.has(a.uid) and not w.animals.has(b.uid),"real habitat owner parks both contracted residents")
 check(N.reserved_wages(w,press)==3 and N.employment_wages(w,press)==0,"parked contracts retain every real reserved wage")
 check(not Bld.storage_move(w,press,chest,"ECO_DRIED_FRUIT"),"parked reservations prevent automatic stock diversion")
 var a_id:String=a.uid;var b_id:String=b.uid;var c_id:String=c.uid
 w.player_obstacle=original_obstacle
 w.configure_cohort_policy(g.cell,32,"")
 w.wake_cohort_actor(a_id);w.wake_cohort_actor(b_id);w.wake_cohort_actor(c_id)
 check(w.animals.has(a_id) and w.animals.has(b_id) and N.reserved_wages(w,press)==3,"native reactivation preserves same contract identities and amounts")
 a=w.animals[a_id];b=w.animals[b_id];c=w.animals[c_id]
 var snap:Dictionary=g.snapshot()
 check(g.apply_snapshot(JSON.parse_string(JSON.stringify(snap))),"active multiemployee reservations survive native scene reload")
 w=g.ecology;N=w.HumanNPC;Bld=w.Entities.Buildings;press=w.resources[press.id];shelf=w.resources[shelf.id];chest=w.resources[chest.id]
 a=w.animals[a.uid];b=w.animals[b.uid];c=w.animals[c.uid]
 check(N.reserved_wages(w,press)==3,"reservation reconstructed solely from original contracts")
 check(N.cancel_employment(w,g.cell,b.uid) and N.reserved_wages(w,press)==2 and Bld.transfer(w,press,g.cell,"ECO_DRIED_FRUIT",1,false),"cancel releases exactly one real wage")
 check(not Bld.transfer(w,press,g.cell,"ECO_DRIED_FRUIT",1,false),"remaining payroll still protected")
 check(N.cancel_employment(w,g.cell,a.uid) and N.reserved_wages(w,press)==0,"all original wages released on cancellation")
 check(Bld.transfer(w,press,g.cell,"ECO_COOKED_FRUIT",2,true),"real second wage stock")
 check(N.hire_supplier(w,g.cell,a.uid,press.id,2) and N.hire_supplier(w,g.cell,b.uid,press.id,1,"ECO_COOKED_FRUIT",2),"independent contracts select distinct food wages")
 check(N.reserved_wages(w,press)==2 and N.reserved_wages(w,press,"","ECO_COOKED_FRUIT")==2 and not N.hire_supplier(w,g.cell,c.uid,press.id,1,"ECO_COOKED_FRUIT",1),"separate wage stock reservation rejects overbooking")
 check(not Bld.transfer(w,press,g.cell,"ECO_COOKED_FRUIT",1,false) and not Bld.storage_move(w,press,chest,"ECO_COOKED_FRUIT"),"alternate wage protected from manual and logistics withdrawals")
 check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"mixed workforce contracts survive native reload")
 w=g.ecology;N=w.HumanNPC;Bld=w.Entities.Buildings;press=w.resources[press.id];shelf=w.resources[shelf.id];chest=w.resources[chest.id]
 a=w.animals[a.uid];b=w.animals[b.uid];c=w.animals[c.uid]
 check(N.reserved_wages(w,press)==2 and N.reserved_wages(w,press,"","ECO_COOKED_FRUIT")==2,"reload retains distinct reserved amounts")
 check(N.cancel_employment(w,g.cell,b.uid) and Bld.transfer(w,press,g.cell,"ECO_COOKED_FRUIT",2,false) and N.reserved_wages(w,press)==2,"only canceled wage type released")
 check(N.cancel_employment(w,g.cell,a.uid),"remaining original contract canceled")
 # Customer starts with a controlled, finite initial wallet. Actual sales
 # below use the same currency validator and no grant during execution.
 check(stand(g,p+Vector2i(3,1)) and Bld.transfer(w,shelf,g.cell,"ECO_COOKED_FRUIT",3,true),"player stocks original shelf")
 check(g.building_action(shelf,"configure:1") and Bld.setting(shelf).get("retail",false),"native facility action opens real retail mode")
 var customer:Dictionary={}
 for d in w.DIRS:
  var q:Vector2i=w.pos(shelf.cell)+d
  if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
  var id:String=w.spawn("HUMAN",q,"FEMALE",false,[],false)
  if id!="":customer=w.animals[id];break
 check(not customer.is_empty(),"actual customer in physical shelf contact")
 if customer.is_empty():root.remove_child(g);g.free();result();return
 customer.age=2880;customer.stage_age=2880;customer.energy=100.0;customer.hunger=65.0;customer.thirst=0.0;customer.stress=0.0;customer.sleep_pressure=0.0
 var who:String=N.owner(customer)
 var price:int=T.trade_price(w,"ECO_COOKED_FRUIT",false)
 w.trainers[who].money=price
 var cash:int=T.money(w,T.PLAYER);var stock_before:Dictionary=w.trainers[T.PLAYER].bag.duplicate(true)
 var hunger:float=customer.hunger
 N.execute(w,customer)
 check(customer.hunger<hunger and T.bag(w,who).quantity("ECO_COOKED_FRUIT")==0,"ordinary hungry resident purchases and consumes shelf food")
 check(shelf.building.storage.get("ECO_COOKED_FRUIT",0)==2 and T.money(w,T.PLAYER)==cash+price and T.money(w,who)==0,"actual player sales revenue and stock conserved")
 check(w.trainers[T.PLAYER].bag==stock_before and T.valid_money(w,w.trainers,w.animals,w.events),"original carried bag unchanged and real wallet journal valid")
 check(not N.retail_sale(w,customer,shelf,"ECO_COOKED_FRUIT") and shelf.building.storage.get("ECO_COOKED_FRUIT",0)==2,"insufficient cash denies repeat sale")
 check(g.building_action(shelf,"storage"),"original storage UI opens")
 if is_instance_valid(g.storage_view):
  g.storage_view.refresh(true)
  if DisplayServer.get_name()!="headless":await capture("player_retail_payroll_gpu_dec14")
 g.close_player_panels()
 check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"actual shelf setting, stock and currency survive native restore")
 w=g.ecology
 check(w.resources[shelf.id].building.storage.get("ECO_COOKED_FRUIT",0)==2 and T.money(w,T.PLAYER)==cash+price,"reloaded sales income and remaining goods")
 root.remove_child(g);g.free();result()
