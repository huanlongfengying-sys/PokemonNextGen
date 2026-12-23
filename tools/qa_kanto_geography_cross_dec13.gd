extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const G=A.PlanGeo
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const X=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
const Terrain=preload("res://runtime/ecology/ecology_terrain.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String)->bool:
 checks+=1
 if not ok:failures.append(msg);print("FAIL ",msg)
 else:print("PASS ",msg)
 return ok
func finish():
 print("KANTO_GEOGRAPHY_CROSS_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func run():
 var source=S.create("7,3",0,0)
 var dest=S.create("7,4",0,0)
 if not ck(source!=null and dest!=null,"two actual generated river regions"):finish();return
 var d:=Vector2i.DOWN
 var fraction:=C.border_fraction("7,3",d,true)
 ck(fraction==0.5 and C.border_fraction("7,4",-d,true)==fraction,"same canonical new river mouth")
 var mouth:=C.boundary(source,d,fraction)
 var probe:Dictionary={"uid":"qa_probe","species_id":"MAGIKARP","is_egg":false,"size_value":0.5,"attached":""}
 var goal:=M.edge_cell(source,probe,d,mouth.x)
 var start:=goal-d
 var uid:=source.spawn("MAGIKARP",start,"MALE",false,[],false)
 if not ck(uid!="","actual wild fish at upstream exit"):finish();return
 var fish:Dictionary=source.animals[uid]
 fish.size_value=0.5;fish.hunger=20.0;fish.energy=95.0;fish.thirst=10.0
 var route:=M.choose(source,fish)
 if not ck(route.get("to","")=="7,4","actual native AI finds new watershed route "+str(route)):finish();return
 fish.region_journey=route
 var before:float=fish.energy
 print("DEPARTURE_PRE ",M.portable(source,fish)," ",fish.cell," ",fish.energy," ",source.Profiles.stage(fish,"adult"))
 var ok:=M.tick(source,fish)
 for i in range(360):
  if M.ready(source,fish):break
  source.advance_realtime(source.Motor.DT)
  dest.advance_realtime(dest.Motor.DT)
  if not source.FoodSearch.pending(fish) and fish.has("region_journey") and not M.ready(source,fish):M.tick(source,fish)
 print("DEPARTURE_POST ",ok," ",M.ready(source,fish)," ",fish.cell," ",fish.energy," ",fish.get("region_journey",{})," ",fish.get("rt_walk",{}))
 if not ck(ok and M.ready(source,fish) and fish.energy<before,"actual paid swimming to shared border"):finish();return
 var tx:=X.prepare(source,dest,"7,3","7,4","wild",uid,Vector2i.ZERO,Vector2i.ZERO,{})
 if not ck(tx.get("ok",false),"atomic physical river crossing "+str(tx.get("reason",""))):finish();return
 var a:Dictionary=tx.destination.animals[uid]
 ck(not tx.source.animals.has(uid) and a.personal_id==fish.personal_id and tx.destination.Entities.Basins.medium(tx.destination,tx.destination.pos(a.cell))=="fresh","same unique wild animal on actual freshwater")
 var states:Dictionary={"7,3":tx.source.snapshot(),"7,4":tx.destination.snapshot()}
 var directory:=S.identity_directory(states)
 ck(directory.get("ok",false),"world-wide identity directory")
 ck(S.restore_native("7,3",states["7,3"],directory.get("known",{}))!=null and S.restore_native("7,4",states["7,4"],directory.get("known",{}))!=null,"two native crossing snapshots reload")
 if DisplayServer.get_name()!="headless":
  var game=load("res://runtime/formal_ecology.tscn").instantiate()
  game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.legacy_avatar_fixture=true
  root.add_child(game)
  for i in range(8):await process_frame
  for id in ["7,4","5,0","0,8"]:
   var w=tx.destination if id=="7,4" else S.create(id,0,0)
   if not ck(w!=null,"real visual region "+id):continue
   var target:=Vector2i(w.map_width/2,w.map_height/2)
   if id=="5,0":
    for i in w.get_meta("surface_height_cache").river_cells:
     var p:=Vector2i(i%w.map_width,int(i/w.map_width))
     if Terrain.fall_direction(w,p)!=Vector2i.ZERO:target=p;break
   elif id=="7,4":
    var best:=INF
    for p in w.get_meta("planned_road_index",{}):
     var dist:float=p.distance_squared_to(target)
     if dist<best:best=dist;game.cell=p
    target=game.cell
   var found:=false;var distance:=INF
   for y in range(4,w.map_height-4):
    for x in range(4,w.map_width-4):
     var p:=Vector2i(x,y)
     if not w.walkable(p):continue
     var score:=p.distance_squared_to(target)
     if score<distance and w.SpatialMotion.player_clear(w,p,p):found=true;distance=score;game.cell=p
   if not ck(found,"legal visible location "+id):continue
   var at:Vector2i=game.cell
   game.ecology=w;game.region_active=id;w.minute=720
   if not ck(game.load_map(w.region_id(at),at,6),"formal map load "+id):continue
   game.camera.reset_smoothing();game.refresh_climate_visual()
   for i in range(10):await process_frame
   await RenderingServer.frame_post_draw
   ck(root.get_texture().get_image().save_png("res://qa_reports/kanto_geo_gpu_"+id.replace(",","_")+"_dec13.png")==OK,"GPU terrain screenshot "+id)
  root.remove_child(game);game.free()
 finish()
