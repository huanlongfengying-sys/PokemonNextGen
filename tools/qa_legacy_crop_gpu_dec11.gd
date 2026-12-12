extends "res://tools/qa_formal_buildings_dec09.gd"
const Crop=preload("res://runtime/ecology/ecology_berries.gd")
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology
 T.register(w,T.PLAYER,10)
 var bag=T.bag(w,T.PLAYER);bag.add("APRIPLUM_SEED");w.trainers[T.PLAYER].bag=bag.snapshot()
 var p:=Vector2i(-1,-1)
 var origin:Vector2i=g.cell
 for radius in range(2,18):
  for y in range(-radius,radius+1):
   for x in range(-radius,radius+1):
    if maxi(absi(x),absi(y))!=radius:continue
    var q:=origin+Vector2i(x,y)
    if not Crop.can_plant(w,"APRIPLUM_SEED",q):continue
    for d in w.DIRS:
     var at:Vector2i=q+d
     if w.walkable(at) and w.resource_at(at)=="" and stand(g,at):p=q;break
    if p.x>=0:break
   if p.x>=0:break
  if p.x>=0:break
 check(p.x>=0,"actual reachable formal planting site")
 if p.x<0:g.free();result();return
 g.player_bag_toggle();await process_frame
 var v=g.player_bag_view;v.set_pocket(2)
 var found:=-1
 for i in range(v.list.item_count):
  if v.list.get_item_metadata(i)=="APRIPLUM_SEED":found=i;break
 check(found>=0,"new seed appears in native bag with art")
 if found<0:g.free();result();return
 v.list.select(found);v.list.item_selected.emit(found)
 check(v.plant_action.visible and v.item_art.texture!=null,"seed offers real planting command")
 await capture("legacy_crop_seed_gpu_dec11")
 v.plant_action.pressed.emit()
 check(g.build_mode=="sow:APRIPLUM_SEED" and g.build_preview.texture!=null,"formal seed placement preview")
 g.queue_build(p);g.pump_build();g.cancel_build()
 var r:Dictionary=w.resources.get("shrub:berry_%d_%d"%[p.x,p.y],{})
 check(Crop.is_plant(r) and Crop.id_of(r)=="APRIPLUM" and T.bag(w,T.PLAYER).quantity("APRIPLUM_SEED")==0,"formal sow debits actual seed")
 if r.is_empty():g.free();result();return
 var soil:Dictionary=w.Entities.soil_at(w,p);soil.moisture=80;soil.fertility=80
 for i in range(48):Crop.hourly(w,r,soil)
 var stock:int=r.environment.products.fruit
 g.refresh_building()
 await process_frame
 check(stock>0 and g.ecology_view.plants.has(r.id),"mature tree rendered in formal scene")
 await capture("legacy_crop_ripe_gpu_dec11")
 # Formal 2D/2.5D menu uses projected coordinates. Same resource command
 # and transaction owner as all other physical crops.
 var sprite:Sprite2D=g.ecology_view.plants[r.id]
 var screen:Vector2=sprite.get_global_transform_with_canvas()*Vector2.ZERO
 var depth=g.native_orbit_depth
 if is_instance_valid(depth) and depth.active:
  var selected:=false
  for row in depth.proxies.values():
   if row.source!=sprite or not row.has("vertices"):continue
   for j in range(0,row.vertices.size(),3):
    var a3:Vector3=depth.pick_vertex(row.vertices[j],row.projected,row)
    var b3:Vector3=depth.pick_vertex(row.vertices[j+1],row.projected,row)
    var c3:Vector3=depth.pick_vertex(row.vertices[j+2],row.projected,row)
    for u in range(1,9):
     for v2 in range(1,9-u):
      var q:Vector3=a3+(b3-a3)*float(u)/9.0+(c3-a3)*float(v2)/9.0
      var click:Vector2=depth.transform_to_screen*Vector2(q.x,q.y)
      if depth.pick(click).get("resource","")==r.id:
       screen=click;selected=true;break
     if selected:break
    if selected:break
   if selected:break
  print("CROP_GPU_DEPTH_PICK ",selected," screen ",screen," source ",r.id," actual ",depth.pick(screen))
 var opened:bool=g.player_resource_menu(screen)
 var i:int=g.trainer_menu_rows.find_custom(func(row):return row.value=="resource_harvest")
 print("CROP_MENU_DIAG ",opened," target ",g.trainer_menu_target," intended ",r.id," rows ",g.trainer_menu_rows)
 check(opened and i>=0,"actual right-click crop harvest menu")
 if opened and i>=0:
  g.trainer_menu.id_pressed.emit(i);g.trainer_menu.hide();g.player_intent_tick(0.0)
  await process_frame
  check(r.environment.products.fruit<stock,"formal harvest produces finite pile")
 else:check(false,"formal harvest produces finite pile")
 g.free();result()

