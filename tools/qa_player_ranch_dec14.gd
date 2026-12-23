extends "res://tools/qa_formal_buildings_dec09.gd"
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var N=w.HumanNPC;var Bld=w.Entities.Buildings
 var p:=site(g)
 check(p.x>=0,"real ranch site")
 if p.x<0:root.remove_child(g);g.free();result();return
 var bag=T.bag(w,T.PLAYER)
 for id in {"ECO_BUILD_FEED_TROUGH":1,"ECO_BUILD_CHEST":1,"ECO_DRIED_FRUIT":1}:
  bag.add(id,1)
 w.trainers[T.PLAYER].bag=bag.snapshot()
 check(place(g,"ECO_BUILD_FEED_TROUGH",p,p+Vector2i.DOWN) and place(g,"ECO_BUILD_CHEST",p+Vector2i.RIGHT*2,p+Vector2i(2,1)),"actual player builds feeder and adjacent wage chest")
 var feed:Dictionary=Bld.layer_at(w,p,2);var chest:Dictionary=Bld.layer_at(w,p+Vector2i.RIGHT*2,2)
 if feed.is_empty() or chest.is_empty():root.remove_child(g);g.free();result();return
 w.minute=600;g.native_avatar.publish(g)
 check(Bld.transfer(w,chest,g.cell,"ECO_DRIED_FRUIT",1,true),"player deposits real wage")
 check(stand(g,p+Vector2i(1,2)),"actual customer contact")
 var uid:String=w.spawn("HUMAN",p+Vector2i.RIGHT,"MALE",false,[],false)
 check(uid!="","native ranch worker at common interaction cell")
 if uid=="":root.remove_child(g);g.free();result();return
 var a:Dictionary=w.animals[uid];var who:String=N.owner(a)
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 bag=T.bag(w,who);bag.add("ORANBERRY",6);w.trainers[who].bag=bag.snapshot()
 g.open_trade(uid);await process_frame
 var view=g.trade_view
 check(is_instance_valid(view) and view.visible and view.hire_panel.visible,"shared hiring UI exposes actual feeding facility")
 if not is_instance_valid(view):root.remove_child(g);g.free();result();return
 view.hire_qty.value=1;view.hire_button.pressed.emit()
 check(a.human_mind.get("employment",{}).get("facility","")==feed.id,"same original finite contract points to trough")
 if DisplayServer.get_name()!="headless":await capture("player_ranch_gpu_dec14")
 g.close_player_panels()
 check(N.employment_work(w,a),"real worker delivers food and receives pay")
 check(T.bag(w,who).quantity("ORANBERRY")==2 and T.bag(w,who).quantity("ECO_DRIED_FRUIT")==1,"worker retains reserve and earns only paid wage")
 check(feed.building.storage.get("ORANBERRY",0)==4 and chest.building.storage.get("ECO_DRIED_FRUIT",0)==0,"native food and payroll inventories conserve stock")
 check(not a.human_mind.has("employment") and not N.employment_work(w,a),"finished ranch task cannot duplicate pay")
 var pet:String=""
 for d in w.DIRS:
  var q:Vector2i=p+d
  if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
  pet=w.spawn("CATERPIE",q,"FEMALE",false,[],false)
  if pet!="":break
 check(pet!="","native Pokemon at actual feeding location")
 if pet!="":
  var animal:Dictionary=w.animals[pet]
  T.bind(w,animal,T.PLAYER,"POKEBALL",false,false)
  animal.hunger=70.0;animal.energy=100.0
  print("RANCH_CONTACT ",animal.cell," feed=",feed.cell," point=",w.Motor.point(animal)," ready=",w.SpecialFood.ready(w,animal)," near=",Bld.near(w,feed,w.pos(animal.cell)))
  var before:float=animal.hunger
  check(Bld.feed_from_trough(w,animal,feed) and animal.hunger<before,"owned Pokemon eats actual trough stock")
  check(feed.building.storage.get("ORANBERRY",0)==3,"one original fruit consumed")
 var snap:Dictionary=JSON.parse_string(JSON.stringify(g.snapshot()))
 var accounts=preload("res://runtime/ecology/ecology_enterprise_accounts.gd")
 var ev:Array=snap.ecology.events
 for i in range(ev.size()):
  if ev[i].kind=="human_employment_paid":
   print("RANCH_ACCOUNT_PROOF ",JSON.stringify({"event":ev[i],"prior":ev.slice(maxi(0,i-2),i),"valid_event":accounts.valid_event(ev[i]),"proof":accounts.receipt_proof(ev,i)}))
 print("RANCH_ACCOUNT_TOTALS ",JSON.stringify(snap.ecology.totals.get(accounts.KEY,{}))," valid=",accounts.valid(snap.ecology.totals,ev))
 check(g.apply_snapshot(snap),"ranch business native save reload")
 w=g.ecology
 check(w.resources[feed.id].building.storage.get("ORANBERRY",0)==3 and T.bag(w,who).quantity("ECO_DRIED_FRUIT")==1,"native ranch stock and employee wage persist")
 root.remove_child(g);g.free();result()
