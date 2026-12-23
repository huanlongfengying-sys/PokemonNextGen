extends "res://tools/qa_formal_buildings_dec09.gd"
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var N=w.HumanNPC;var Bld=w.Entities.Buildings
 var alternate:bool="--alt-wage" in OS.get_cmdline_user_args()
 var wage_id: String="ECO_COOKED_FRUIT" if alternate else "ECO_DRIED_FRUIT"
 var wage_rate:int=2 if alternate else 1
 var wage_total:int=2*wage_rate
 var p:=site(g)
 check(p.x>=0,"native industrial building plot")
 if p.x<0:root.remove_child(g);g.free();result();return
 var bag=T.bag(w,T.PLAYER)
 var materials:Dictionary={"ECO_BUILD_BALL_PRESS":1,"ECO_BUILD_GENERATOR":1,"ECO_CHARCOAL":2,wage_id:wage_total}
 for id in materials:bag.add(id,materials[id])
 w.trainers[T.PLAYER].bag=bag.snapshot()
 check(place(g,"ECO_BUILD_BALL_PRESS",p,p+Vector2i.DOWN) and place(g,"ECO_BUILD_GENERATOR",p+Vector2i.RIGHT,p+Vector2i(1,1)),"actual player builds owned connected industry")
 var press:Dictionary=Bld.layer_at(w,p,2);var generator:Dictionary=Bld.layer_at(w,p+Vector2i.RIGHT,2)
 if press.is_empty() or generator.is_empty():root.remove_child(g);g.free();result();return
 w.minute=600;g.native_avatar.publish(g)
 check(Bld.operate(w,g.player_survival,generator,g.cell,"fuel"),"actual player fuel")
 check(stand(g,p+Vector2i.DOWN),"physical player returns to machine")
 check(Bld.transfer(w,press,g.cell,wage_id,wage_total,true),"actual player wage stock in original machine")
 var uid:=""
 for radius in [2,3]:
  for dy in range(-radius,radius+1):
   for dx in range(-radius,radius+1):
    if absi(dx)+absi(dy)!=radius:continue
    var q:Vector2i=g.cell+Vector2i(dx,dy)
    if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
    uid=w.spawn("HUMAN",q,"MALE",false,[],false)
    if uid!="":break
   if uid!="":break
  if uid!="":break
 check(uid!="","native employee body")
 if uid=="":root.remove_child(g);g.free();result();return
 var a:Dictionary=w.animals[uid];var who:String=N.owner(a)
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 bag=T.bag(w,who);bag.add("REDAPRICORN",1);bag.add("ECO_RAW_METAL",1);w.trainers[who].bag=bag.snapshot()
 g.open_trade(uid);await process_frame
 var view=g.trade_view
 check(is_instance_valid(view) and view.visible and view.hire_panel.visible,"native existing trade panel exposes player industry hiring")
 if not is_instance_valid(view):root.remove_child(g);g.free();result();return
 view.hire_qty.value=2
 for i in range(view.hire_wage.item_count):
  if view.hire_wage.get_item_metadata(i)==wage_id:view.hire_wage.select(i);break
 view.hire_rate.value=wage_rate
 view.refresh_wage_status()
 check(not view.hire_button.disabled,"UI actual selected wage and available reserve")
 view.hire_button.pressed.emit()
 check(N.contract_wage(a.human_mind.get("employment",{}))==wage_id and N.contract_rate(a.human_mind.get("employment",{}))==wage_rate,"native contract retains selected wage and quantity")
 check(N.reserved_wages(w,press,"",wage_id)==wage_total and not Bld.transfer(w,press,g.cell,wage_id,1,false),"all promised wage goods reserved")
 check(not N.wage_withdrawal(w,press,wage_id,wage_rate+1,who,a.uid),"wrong authorized wage rate rejected")
 check(a.human_mind.get("employment",{}).get("remaining",0)==2 and T.bag(w,who).quantity(wage_id)==0,"actual UI creates bounded contract without free wage")
 check(not N.hire_supplier(w,g.cell,uid,press.id,1),"one active employee contract")
 if DisplayServer.get_name()!="headless":await capture("player_employment_gpu_dec14")
 g.close_player_panels()
 # Independent copy: exactly the same contract and material, without the player ledger.
 var remote:Dictionary=w.snapshot()
 remote.trainers.erase(T.PLAYER)
 var Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
 var Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
 var ledger=Macro.Ledger.new(remote,g.region_active)
 var budget:Dictionary={uid:0}
 Macro.human_farm_work(remote,ledger,budget)
 check(remote.resources[press.id].building.storage.get(wage_id,0)==wage_total,"no remote labor means no wage")
 for i in range(80):
  if not remote.animals[uid].human_mind.has("employment"):break
  budget[uid]=5
  Macro.human_farm_work(remote,ledger,budget)
  ledger.minute+=5
  remote.minute=ledger.minute
 check(not remote.animals[uid].human_mind.has("employment"),"dormant worker completes same contract")
 check(remote.trainers[who].bag.get(wage_id,0)==wage_total and remote.resources[press.id].building.storage.get(wage_id,0)==0,"remote work conserves original wages")
 check(remote.resources[press.id].building.storage.get("REDAPRICORN",0)==1 and remote.resources[press.id].building.storage.get("ECO_RAW_METAL",0)==1,"remote delivery conserves ingredients")
 for i in range(100):
  if not a.human_mind.has("employment"):break
  if a.has("rt_walk"):
   for tick in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:N.employment_work(w,a)
  w.minute+=5
 check(not a.human_mind.has("employment") and T.bag(w,who).quantity(wage_id)==wage_total and press.building.storage.get(wage_id,0)==0,"two actual supply jobs paid exactly the contracted player items")
 check(press.building.storage.get("REDAPRICORN",0)==1 and press.building.storage.get("ECO_RAW_METAL",0)==1 and T.bag(w,who).quantity("REDAPRICORN")==0 and T.bag(w,who).quantity("ECO_RAW_METAL")==0,"employee inputs transferred once to player machine")
 check(w.recent_events("human_employment_paid").size()==2 and not N.employment_work(w,a),"completed job cannot repeat wage")
 w.minute=ceili(float(w.minute+1)/60.0)*60;Bld.facility_hourly(w)
 check(press.building.storage.get("POKEBALL",0)==1,"actual player owned machine produces finished ball")
 # Test existing player storage/withdraw at physical contact.
 check(stand(g,p+Vector2i.DOWN) and Bld.transfer(w,press,g.cell,"POKEBALL",1,false),"player retrieves actual finished commodity")
 check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"complete industrial business native snapshot reload")
 w=g.ecology
 check(T.bag(w,who).quantity(wage_id)==wage_total and T.bag(w,T.PLAYER).quantity("POKEBALL")>0,"paid employment and finished goods persist")
 root.remove_child(g);g.free();result()
