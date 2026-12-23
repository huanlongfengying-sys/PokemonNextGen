extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
var fails:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,name_:String)->bool:
 checks+=1
 if not ok:fails.append(name_)
 print("PASS " if ok else "FAIL ",name_)
 return ok
func finish():
 print("REALISM_TRANSIT_RESULT ",JSON.stringify({"checks":checks,"failures":fails}))
 quit(0 if fails.is_empty() else 1)
func stand(g,p:Vector2i)->bool:
 var w=g.ecology
 var a:Dictionary=g.native_avatar.body(g)
 if not w.walkable(p):return false
 var old:Vector2i=w.player_obstacle;w.player_obstacle=Vector2i(-1,-1)
 var ok:bool=w.SpatialMotion.landing_clear(w,a,p)
 w.player_obstacle=old
 if not ok:return false
 a.cell=w.xy(p);a.erase("rt_position");a.erase("rt_walk");a.erase("rt_space")
 w.motion_grid.clear();w.motion_index_cache={}
 g.native_avatar.sync_view(g)
 return g.cell==p
func wait_travel(g)->void:
 for i in range(3600):
  if g.region_pending.is_empty():return
  await process_frame
func run():
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.legacy_avatar_fixture=true
 root.add_child(game)
 for i in range(8):await process_frame
 if not ck(game.region_active==A.ANCHOR and game.native_avatar.activate(game),"original anchor native body"):finish();return
 var source=game.ecology
 var a:Dictionary=game.native_avatar.body(game);var uid:String=a.uid
 var before_height:=H.grid(source);var before_water:Dictionary=source.water_cells.duplicate(true)
 var before_resources:Dictionary=source.resources.duplicate(true)
 var target:=S.create("4,3",source.minute,source.rt_subtick)
 if not ck(target!=null,"actual revised adjacent region"):finish();return
 var found:=false
 for i in range(source.map_height):
  var p:=M.edge_cell(source,a,Vector2i.RIGHT,i)
  var arrival:=M.arrival(target,a,Vector2i.RIGHT,float(i)/maxf(1.0,source.map_height-1))
  if arrival.x>=0 and stand(game,p):found=true;break
 if not ck(found,"legal shared old-new crossing without terrain replacement"):finish();return
 target=null
 var before_snapshot:Dictionary=source.snapshot()
 before_water=before_snapshot.water_cells
 before_resources=before_snapshot.resources
 game.region_travel_worker_enabled=false
 if not ck(game.request_step(6,false),"native edge travel admitted"):finish();return
 await wait_travel(game)
 if not ck(game.region_active=="4,3" and game.native_avatar.uid==uid,"native old-to-new scene publication"):finish();return
 var old:Dictionary=S.decode(game.region_dormant[A.ANCHOR])
 var norm_water:=JSON.stringify(old.water_cells,"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(before_water)),"",true)
 var norm_resources:=JSON.stringify(old.resources,"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(before_resources)),"",true)
 print("OLD_COMPARE ",norm_water," ",norm_resources," ",old.water_cells.size(),"/",before_water.size()," ",old.resources.size(),"/",before_resources.size())
 if not norm_resources:
  for k in before_resources:
   if JSON.stringify(old.resources.get(k),"",true)!=JSON.stringify(JSON.parse_string(JSON.stringify(before_resources[k])),"",true):
    print("RESOURCE_DIFF ",k," before=",JSON.stringify(before_resources[k])," after=",JSON.stringify(old.resources.get(k)));break
 ck(norm_water and norm_resources,"old terrain and resource tables preserved")
 ck(not old.animals.has(uid) and game.ecology.animals.has(uid),"unique native identity")
 var r=game.ecology
 var actor:Dictionary=game.native_avatar.body(game)
 var back_found:=false
 for i in range(r.map_height):
  var p:=M.edge_cell(r,actor,Vector2i.LEFT,i)
  var arrival:=M.arrival(source,actor,Vector2i.LEFT,float(i)/maxf(1.0,r.map_height-1))
  if arrival.x>=0 and stand(game,p):back_found=true;break
 if not ck(back_found,"legal return exit"):finish();return
 if not ck(game.request_step(4,false),"return request"):finish();return
 await wait_travel(game)
 var same_water:=JSON.stringify(JSON.parse_string(JSON.stringify(game.ecology.water_cells)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(before_water)),"",true)
 print("RETURN_COMPARE ",game.region_active," ",game.native_avatar.uid==uid," height=",H.grid(game.ecology)==before_height," water=",same_water," clock=",S.clock(game.ecology)," ",game.ecology_view.interaction_notice)
 ck(game.region_active==A.ANCHOR and game.native_avatar.uid==uid and H.grid(game.ecology)==before_height and same_water,"native return preserves old height and water")
 var snap:Dictionary=game.snapshot()
 ck(S.validate_envelope(snap.regional_world,snap.ecology),"complete world envelope validates")
 root.remove_child(game);game.free()
 # Existing v1 coast retains its old generator, including the old land seam.
 var v1:=S.model("0,9",true,true,false)
 v1.setup(int(v1.get_meta("regional_climate").seed));v1.next_uid=A.initial_uid("0,9")
 if not ck(v1.initialized and S.Gen.founders(v1,v1.get_meta("regional_climate")),"legacy v1 coastal fixture"):finish();return
 var saved:Dictionary=v1.snapshot();var old_h:=H.grid(v1)
 var restored=S.restore_native("0,9",saved)
 ck(restored!=null and not restored.totals.get(A.PlanGeo.COAST_REVISION,false) and H.grid(restored)==old_h and restored.water_cells==v1.water_cells,"old v1 geography unchanged on reload")
 finish()
