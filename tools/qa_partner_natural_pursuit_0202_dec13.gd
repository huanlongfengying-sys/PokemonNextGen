extends "res://tools/qa_partner_handover_gpu_dec12.gd"
# Independent production scene, no actors spawned or relocated by the test.
func open_field(g)->bool:
 var until:=Time.get_ticks_msec()+3500
 while g.busy and Time.get_ticks_msec()<until:await process_frame
 if g.busy:return false
 if g.trainer_menu!=null and g.trainer_menu.visible:g.trainer_menu.hide();await process_frame
 key(root,KEY_F);await process_frame
 until=Time.get_ticks_msec()+3500
 while Time.get_ticks_msec()<until and (not is_instance_valid(g.trainer_menu) or not g.trainer_menu.visible):await process_frame
 return is_instance_valid(g.trainer_menu) and g.trainer_menu.visible
func select_menu(g,index:int)->bool:
 var menu:PopupMenu=g.trainer_menu
 var item:int=menu.get_item_index(index)
 if item<0:return false
 # Use the actual PopupMenu row rectangle, not a signal or action callback.
 var rect:Rect2=menu.get_item_rect(item) if menu.has_method("get_item_rect") else Rect2(0,6+item*29,menu.size.x,29)
 var local:=rect.get_center()
 mouse(root,Vector2(menu.position)+local,MOUSE_BUTTON_LEFT);await process_frame
 if menu.visible:mouse(menu,local,MOUSE_BUTTON_LEFT);await process_frame
 return not menu.visible
func wait_walk(g,deadline:int)->void:
 while Time.get_ticks_msec()<deadline and (g.player_nav_goal.x>=0 or g.busy or not g.player_intent.is_empty() or g.trainer_ball_flight!=null):await process_frame
func slow_down(g)->bool:
 if g.player_speed_button.get_selected_id()==1:return true
 if is_instance_valid(g.trainer_menu) and g.trainer_menu.visible:g.trainer_menu.hide()
 mouse(root,g.player_speed_button.get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
 var menu:PopupMenu=g.player_speed_button.get_popup()
 if not menu.visible:return false
 var local:=Vector2(menu.size.x*0.5,17)
 mouse(root,Vector2(menu.position)+local,MOUSE_BUTTON_LEFT);await process_frame
 if menu.visible:mouse(menu,local,MOUSE_BUTTON_LEFT);await process_frame
 return g.player_speed_button.get_selected_id()==1
func walk(g,dest:Vector2i)->bool:
 var w=g.ecology;var route:Array[Vector2i]=g.player_nav_route(dest)
 if route.is_empty():return false
 var waypoint:=Vector2i(-1,-1);var screen:=Vector2.ZERO
 for i in range(mini(9,route.size())-1,-1,-1):
  var p:Vector2i=route[i]
  if not w.walkable(p) or w.resource_at(p)!="":continue
  for off in [Vector2(16,16),Vector2(8,24),Vector2(24,24),Vector2(8,8),Vector2(24,8)]:
   var local:Vector2=g.OrbitProjection.project_cell(w,p,off)
   var test:Vector2=g.actor_layer.get_global_transform_with_canvas()*local
   if not root.get_visible_rect().has_point(test) or g.orbit_pick(local)!=p:continue
   if is_instance_valid(g.native_orbit_depth) and g.native_orbit_depth.active:
    var hit:Dictionary=g.native_orbit_depth.pick(test)
    if hit.has("actor") or hit.has("resource"):continue
   waypoint=p;screen=test;break
  if waypoint.x>=0:break
 if waypoint.x<0:return false
 var before:Vector2i=g.cell
 if g.trainer_menu.visible:g.trainer_menu.hide()
 mouse(root,screen,MOUSE_BUTTON_RIGHT);await process_frame
 if g.trainer_menu.visible:g.trainer_menu.hide();await process_frame
 await wait_walk(g,Time.get_ticks_msec()+9000)
 print("NATURAL_ROUTE ",before," -> ",g.cell," target=",waypoint)
 return before!=g.cell
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
 root.add_child(g);await process_frame
 var w=g.ecology
 print("NATURAL_PURSUE_STARTED ",g.cell," minute=",w.minute)
 var stop:=Time.get_ticks_msec()+100000
 # Broad exploration transect independent of hidden actor locations.
 var goals:Array=[Vector2i(28,12),Vector2i(42,12),Vector2i(54,18),Vector2i(50,6),Vector2i(36,5),Vector2i(36,26),Vector2i(20,25)]
 var captured:="";var seen:="";var observation:=false;var explored:=0;var slowed:=await slow_down(g)
 print("PLAYER_INITIAL_SPEED ",slowed)
 while Time.get_ticks_msec()<stop:
  if not await open_field(g):
   print("FIELD_NOT_OPEN ",g.cell," busy=",g.busy," lease=",g.simulation_owner.active());continue
  var best:=-1;var action:=-1
  for i in range(g.fieldwork.rows.size()):
   var r:Dictionary=g.fieldwork.rows[i]
   if r.kind in ["shiny","talented"] or r.get("rare_mark",false):best=i;break
  if best>=0:
   var r:Dictionary=g.fieldwork.rows[best]
   print("NATURAL_LEAD ",JSON.stringify(r))
   if not r.get("stale",false) and r.kind in ["shiny","talented"]:
    seen=r.id
    if r.get("observed",false):observation=true
    if observation and not slowed:
     slowed=await slow_down(g)
     print("PLAYER_SPEED_SELECTION ",slowed)
     if slowed:continue
   for i in range(g.trainer_menu_rows.size()):
    var item:Dictionary=g.trainer_menu_rows[i]
    if item.value!=str(best):continue
    if item.kind=="field" and action<0:action=i
    if item.kind=="field_approach" and r.get("observed",false) and r.distance>3:action=i;break
    if item.kind=="field_stray_ball" and r.get("observed",false):action=i;break
   if action>=0:
    await shot("partner_pursuit_natural_lead_0202_dec13")
    if not await select_menu(g,action):g.trainer_menu.hide();break
    await wait_walk(g,Time.get_ticks_msec()+12000)
    print("NATURAL_OUTCOME ",g.ecology_view.interaction_notice," ",g.cell)
    if seen!="" and w.animals.has(seen) and w.animals[seen].get("trainer_id","")==T.PLAYER:
     captured=seen;await shot("partner_pursuit_natural_owned_0202_dec13");break
    if g.ecology_view.interaction_notice.contains("经验+"):observation=true
    # Stale point reached: continue the transect rather than farming the same row.
    if r.get("stale",false) and w.distance(g.cell,r.p)<=2:pass
    else:continue
  if explored>=goals.size():break
  var dest:Vector2i=goals[explored]
  if not w.inside(dest) or w.distance(g.cell,dest)<=3:explored+=1;continue
  if not await walk(g,dest):explored+=1
  if g.trainer_menu.visible:g.trainer_menu.hide();await process_frame
 print("NATURAL_PURSUE_RESULT ",JSON.stringify({"seen":seen,"observed":observation,"captured":captured,"cell":g.cell,"minute":w.minute,"traces":g.fieldwork.pursuit}))
 await shot("partner_pursuit_natural_end_0202_dec13")
 g.queue_free();await process_frame;quit(0 if captured!="" else 1)
