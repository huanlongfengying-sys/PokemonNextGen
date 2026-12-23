extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const U=preload("res://runtime/ecology/ecology_kanto_urban.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
const T=preload("res://runtime/ecology/ecology_trainer.gd")
var fails:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
 checks+=1
 if not ok:fails.append(label)
 print("PASS " if ok else "FAIL ",label)
 return ok
func finish():
 print("URBAN_GPU_RESULT ",JSON.stringify({"checks":checks,"failures":fails}))
 quit(0 if fails.is_empty() else 1)
func route(w,start:Vector2i,target:Vector2i,area:Rect2i)->Array:
 var q:Array=[start];var paths:Dictionary={start:[start]};var i:=0
 while i<q.size():
  var p:Vector2i=q[i];i+=1
  if p==target:return paths[p]
  for d in w.DIRS:
   var at:Vector2i=p+d
   if not area.has_point(at) or paths.has(at) or not w.walkable(at) or not w.Entities.Heightfield.edge_allowed(w,p,at):continue
   paths[at]=paths[p]+[at];q.append(at)
 return []
func walk(game,path:Array)->bool:
 for i in range(1,path.size()):
  var d:Vector2i=path[i]-path[i-1]
  if not game.request_step(6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8,false):return false
  for j in range(300):
   game.ecology.advance_realtime(game.ecology.Motor.DT);game.native_avatar.sync_view(game)
   if not game.native_avatar.moving:break
  if game.cell!=path[i]:return false
 return true
func snap(game,file:String)->bool:
 game.camera.reset_smoothing();game.refresh_climate_visual()
 for i in range(10):await process_frame
 if DisplayServer.get_name()=="headless":return true
 await RenderingServer.frame_post_draw
 return root.get_texture().get_image().save_png("res://qa_reports/"+file+".png")==OK
func run():
 var w=S.create("6,1",720,0)
 if not ck(w!=null,"actual Cerulean settlement"):finish();return
 var row:Dictionary={}
 for r in w.totals[U.VERSION]:
  if r.use=="医疗":row=r;break
 if not ck(not row.is_empty(),"actual medical building"):finish();return
 var area:=Rect2i(row.rect[0],row.rect[1],row.rect[2],row.rect[3])
 var door:=w.pos(row.door);var entry:=w.pos(row.entry);var front:=w.pos(row.front);var inward:=entry-front
 var outside:=door-inward;var inside:=door+inward
 var healer:Dictionary={};var pc:Dictionary={}
 for r in w.resources.values():
  if not area.has_point(w.pos(r.cell)):continue
  if B.type_of(r)=="ECO_BUILD_HEAL_MACHINE":healer=r
  if B.type_of(r)=="ECO_BUILD_PC":pc=r
 if not ck(not healer.is_empty() and not pc.is_empty(),"actual healing and PC equipment"):finish();return
 B.power_hourly(w)
 ck(B.power_active(w,healer) and B.power_active(w,pc),"native solar electricity supplies both machines")
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false;game.legacy_avatar_fixture=true
 root.add_child(game)
 for i in range(8):await process_frame
 game.ecology=w;game.region_active="6,1"
 if not ck(game.load_map(w.region_id(outside),outside,6) and game.native_avatar.activate(game),"native player at real hospital entrance"):finish();return
 game.native_avatar.sync_control(game)
 ck(await snap(game,"kanto_landmark_hospital_exterior_dec13"),"GPU building exterior")
 var roof:Dictionary=B.layer_at(w,area.get_center(),0)
 ck(B.art(roof,w.minute)=="city_roof_red" and B.texture(B.art(roof,w.minute))!=null,"original medical roof asset is used")
 var O=preload("res://runtime/ecology/ecology_building_orbit.gd")
 var mesh:Array=O.geometry(w,roof,B.texture(B.art(roof,w.minute)))
 ck(mesh.any(func(face):return face.points.any(func(v):return v.z>48.0)),"actual pitched 2.5D roof mesh")
 game.orbit_capture(true);game.orbit_set_pose(0.35,0.74)
 for i in range(6):await process_frame
 ck(await snap(game,"kanto_landmark_hospital_orbit_dec13"),"GPU 2.5D medical facade and roof")
 game.orbit_capture(false)
 var gate:=B.layer_at(w,door,2)
 ck(not w.walkable(door),"closed door blocks movement")
 if not ck(game.building_action(gate,"door") and w.walkable(door),"formal door interaction opens real collision"):finish();return
 if not ck(walk(game,[outside,door,inside]),"real player walks into hospital"):finish();return
 var dest:=Vector2i(-1,-1);var path:Array=[]
 for d in w.DIRS:
  var q:Vector2i=w.pos(healer.cell)+d
  if not area.grow(-1).has_point(q):continue
  var candidate:=route(w,inside,q,area.grow(-1))
  if not candidate.is_empty():path=candidate;dest=q;break
 if not ck(dest.x>=0 and walk(game,path),"real player reaches healing machine"):finish();return
 var uid:=""
 for d in w.DIRS:
  var p:Vector2i=dest+d
  if not w.walkable(p):continue
  uid=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
  if uid!="":break
 if uid=="":ck(false,"owned native partner fixture");finish();return
 T.bind(w,w.animals[uid],T.PLAYER,"POKEBALL",true,false)
 ck(T.owned(w.animals[uid],T.PLAYER),"owned native partner fixture")
 var a:Dictionary=w.animals[uid]
 a.hp=maxi(1,int(a.hp/2));a.hp_residual=0.0;a.energy=30.0
 var hp:float=w.Vitals.percent(a)
 ck(game.building_action(healer,"service:restore:"+uid) and w.Vitals.percent(a)>hp,"generated hospital actually restores partner")
 ck(not game.building_action(healer,"service:restore:"+uid),"same paid hourly interval cannot repeat")
 ck(await snap(game,"kanto_landmark_hospital_interior_dec13"),"GPU hospital interior")
 ck(S.restore_native("6,1",w.snapshot())!=null,"native city and player reload")
 root.remove_child(game);game.free()
 w=null
 var land=S.create("6,4",720,0)
 if not ck(land!=null,"actual Saffron City"):finish();return
 var landmark:Dictionary={}
 for row_ in land.totals[U.VERSION]:
  if row_.landmark=="silph":landmark=row_;break
 if not ck(not landmark.is_empty() and landmark.rect[2]*landmark.rect[3]>100,"larger Silph landmark footprint"):finish();return
 var view=load("res://runtime/formal_ecology.tscn").instantiate()
 view.autosave_enabled=false;view.ecology_clock_enabled=false;view.input_enabled=false;view.legacy_avatar_fixture=true
 root.add_child(view)
 for i in range(8):await process_frame
 view.ecology=land;view.region_active="6,4"
 var pos:Vector2i=land.pos(landmark.front)
 if not ck(view.load_map(land.region_id(pos),pos,6) and view.native_avatar.activate(view),"native Saffron landmark scene"):finish();return
 view.native_avatar.sync_control(view)
 view.orbit_capture(true);view.orbit_set_pose(0.3,0.74)
 ck(await snap(view,"kanto_landmark_silph_dec13"),"GPU Silph landmark exterior")
 root.remove_child(view);view.free();land=null
 var ice=S.create("2,9",720,0)
 if not ck(ice!=null,"actual Seafoam region"):finish();return
 var rec:Dictionary=ice.totals.get("kanto_landmarks_v1",{}).get("seafoam",{})
 if not ck(not rec.is_empty() and ice.caves.has(rec.cave),"physical ice cave and portal"):finish();return
 ck(ice.Climate.cave_temperature(ice,rec.cave)<6.0 and ice.Climate.cave_temperature(ice,"other")>15.0,"real cold cave microclimate")
 var cv=load("res://runtime/ecology/ecology_cave_view.gd").new()
 root.add_child(cv)
 ck(cv.configure(ice,rec.cave) and cv.ice_cave() and cv.Art.ice_floor()!=null,"actual old donor ice tile selected by native cave view")
 cv.position=Vector2(48,32)
 if DisplayServer.get_name()!="headless":
  for i in range(5):await process_frame
  await RenderingServer.frame_post_draw
  ck(root.get_texture().get_image().save_png("res://qa_reports/kanto_landmark_seafoam_dec13.png")==OK,"GPU ice cave screenshot")
 cv.queue_free()
 ck(S.restore_native("2,9",ice.snapshot())!=null,"ice cave native reload")
 finish()
