extends "res://tools/qa_legacy_trade_gpu_dec11.gd"
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var N=w.HumanNPC
 var at:Vector2i=g.cell;var uid:=""
 for d in w.DIRS:
  var p:Vector2i=at+d*2
  if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
  uid=w.spawn("HUMAN",p,"MALE",false,[],false)
  if uid!="" and T.trade_owner(w,at,uid)!="":break
  uid=""
 ck(uid!="","actual merchant adjacent to player")
 if uid=="":g.queue_free();await process_frame;quit(1);return
 var a:Dictionary=w.animals[uid];var who:String=N.owner(a)
 var region:String=str(w.get_meta("region_id","local"))
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 a.human_mind.occupation={"region":region,"door":a.cell.duplicate(),"role":"merchant"}
 w.minute=600;a.human_due=w.minute
 var item:=""
 for id in N.procurement_items(w,a):
  if id=="ECO_WOOD" and not N.target_resource(w,a,id,48).is_empty():item=id;break
 ck(item!="","actual finite order source near merchant")
 if item=="":g.queue_free();await process_frame;quit(1);return
 ck(give(w,T.PLAYER,"ECO_FIBER",8),"actual player exchange stock")
 g.open_trade(uid);await process_frame
 var view=g.trade_view
 ck(is_instance_valid(view) and view.visible and view.order_panel.visible,"formal native merchant procurement panel")
 ck(pick(view.order_item,item),"select real material procurement")
 view.order_qty.value=1
 var before:Dictionary=w.trainers.duplicate(true)
 view.order_button.pressed.emit()
 ck(a.human_mind.get("procurement",{}).get("item","")==item and w.trainers==before,"actual UI order without advance payment or free goods")
 ck(not N.request_procurement(w,at,uid,item,1),"one bounded active order")
 g.close_player_panels()
 # Actual source and ordinary paid path; no direct cell mutation.
 for attempt in range(240):
  if T.bag(w,who).quantity(item)>=1:break
  if a.has("rt_walk"):
   for tick in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:N.procurement_work(w,a)
  w.minute+=5
  if a.energy<55:break
 ck(T.bag(w,who).quantity(item)>=1 and w.recent_events("human_material_collected").any(func(e):return e.data.owner==who and e.data.item==item),"actual gathering fulfills requested stock")
 if T.bag(w,who).quantity(item)<1:g.queue_free();await process_frame;quit(1);return
 # Native movement back to player by existing route; player stays put.
 for attempt in range(100):
  if not a.has("rt_walk") and T.trade_owner(w,at,uid)!="" and w.distance(w.pos(a.cell),w.pos(a.human_mind.procurement.pickup))<=1:break
  if a.has("rt_walk"):
   for tick in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:N.procurement_work(w,a)
  w.minute+=5
 ck(T.trade_owner(w,at,uid)!="" and w.distance(w.pos(a.cell),w.pos(a.human_mind.procurement.pickup))<=1,"original order executor returns merchant to real pickup point")
 N.procurement_work(w,a)
 ck(w.recent_events("human_procurement_ready").any(func(e):return e.uid==uid),"actual ready order receipt")
 var snapshot:Dictionary=g.snapshot()
 ck(g.apply_snapshot(JSON.parse_string(JSON.stringify(snapshot))),"native scene saves and restores outstanding order")
 w=g.ecology;N=w.HumanNPC;a=w.animals[uid]
 g.open_trade(uid);await process_frame
 view=g.trade_view
 ck(pick(view.want,item) and pick(view.offer,"ECO_FIBER"),"actual gathered stock now available for purchase")
 view.amount.value=1;view.offered.value=4
 view.refresh_quote()
 ck(not view.exchange_button.disabled,"real price-balanced barter enabled")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://qa_reports/player_procurement_gpu_dec14.png")
 var buyer_before:int=T.bag(w,T.PLAYER).quantity(item)
 var supplier_before:int=T.bag(w,who).quantity(item)
 view.exchange_button.pressed.emit()
 ck(T.bag(w,T.PLAYER).quantity(item)==buyer_before+1 and T.bag(w,who).quantity(item)==supplier_before-1 and not a.human_mind.has("procurement"),"actual trade delivers stock and clears request")
 ck(T.money(w,T.PLAYER)==0 and T.money(w,who)==0 and T.valid_money(w,w.trainers,w.animals,w.events),"no invented currency")
 g.close_player_panels();g.queue_free();await process_frame
 print("PROCUREMENT_RESULT ",JSON.stringify({"checks":count,"failures":fails,"display":DisplayServer.get_name()}))
 quit(0 if fails.is_empty() else 1)
