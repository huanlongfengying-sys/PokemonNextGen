extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_kanto_floors.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,name_:String)->bool:
 checks+=1
 if not ok:failures.append(name_)
 print("PASS " if ok else "FAIL ",name_)
 return ok
func done():
 print("TOWER_GPU_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func shot(g,name_:String)->bool:
 g.camera.reset_smoothing();g.refresh_climate_visual()
 for i in range(8):await process_frame
 if DisplayServer.get_name()=="headless":return true
 await RenderingServer.frame_post_draw
 return root.get_texture().get_image().save_png("res://qa_reports/"+name_+".png")==OK
func travel(g,at:Vector2i)->bool:
 var w=g.ecology
 var a:Dictionary=g.native_avatar.body(g)
 if w.pos(a.underground.cell)==at:return true
 w.Caves.request_move(w,a,at)
 for i in range(12000):
  if not a.underground.has("motion"):break
  w.Caves.advance(w,a)
 g.native_avatar.sync_view(g)
 return w.pos(a.underground.cell)==at and not a.underground.has("motion")
func walk_ground(g,at:Vector2i)->bool:
 var w=g.ecology
 var a:Dictionary=g.native_avatar.body(g)
 if g.cell==at:return true
 var path:Array=w.route(g.cell,at,false,w.ground_blockers(a.uid))
 if path.is_empty():return false
 if path[0]==g.cell:path.pop_front()
 for q in path:
  var d:Vector2i=q-g.cell
  if not g.request_step(6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8,false):return false
  for j in range(300):
   w.advance_realtime(w.Motor.DT);g.native_avatar.sync_view(g)
   if not g.native_avatar.moving:break
  if g.cell!=q:return false
 return g.cell==at
func run():
 var w=S.create("6,4",720,0)
 if not ck(w!=null,"actual Saffron City model"):done();return
 var tower:Dictionary=w.totals[F.KEY].silph
 var anchor:Vector2i=w.pos(tower.anchor)
 var top_level:int=tower.count
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
 root.add_child(g)
 for i in range(8):await process_frame
 var anchor_model=g.ecology
 if not ck(anchor_model!=null,"native dormant anchor fixture"):done();return
 var anchor_state:Dictionary=anchor_model.snapshot()
 anchor_state.get("trainers",{}).erase("trainer:player")
 g.region_dormant={S.Atlas.ANCHOR:S.encode(anchor_state)};g.region_visited={S.Atlas.ANCHOR:true,"6,4":true};g.region_epoch=0
 anchor_model=null
 g.ecology=w;g.region_active="6,4"
 var row:Dictionary={}
 for r in w.totals.kanto_urban_v1:
  if r.landmark=="silph":row=r;break
 var entry:Vector2i=w.pos(row.front)
 if not ck(g.load_map(w.region_id(entry),entry,6) and g.native_avatar.activate(g),"real avatar at building approach"):done();return
 g.native_avatar.sync_control(g)
 g.orbit_capture(true);g.orbit_set_pose(0.35,0.74)
 ck(await shot(g,"kanto_compact_silph_exterior_dec13"),"GPU compact two-storey exterior")
 g.orbit_capture(false)
 var a:Dictionary=g.native_avatar.body(g)
 var uid:String=a.uid;var personal:Variant=a.personal_id
 var door:Vector2i=w.pos(row.door)
 var inward:Vector2i=w.pos(row.entry)-entry
 var outside:=door-inward
 if not ck(walk_ground(g,outside),"real walk from street to tower entrance"):done();return
 var gate:Dictionary=B.layer_at(w,door,2)
 if not ck(g.building_action(gate,"door") and w.walkable(door),"real tower door opens"):done();return
 if not ck(walk_ground(g,anchor),"real walk from door to ground staircase"):done();return
 var roof:Dictionary=B.layer_at(w,w.pos(tower.anchor),0)
 ck(F.height_for(w,roof)==0 and g.ecology_view.get_meta("tower_cutaway","")=="silph","ground interior hides upper facade")
 ck(await shot(g,"kanto_compact_silph_1f_dec13"),"GPU ground floor cutaway")
 var before:float=a.energy
 if not ck(g.mountain_portal() and a.get("underground",{}).get("cave","")==tower.ids[0],"formal interaction ascends 1F to 2F"):done();return
 ck(await shot(g,"kanto_compact_silph_2f_dec13"),"GPU second floor")
 var offsite:Vector2i=w.pos(a.underground.cell)+Vector2i.UP
 if not ck(travel(g,offsite),"native player moves on floor"):done();return
 var current:String=a.underground.cave
 g.mountain_portal()
 ck(a.underground.cave==current,"off-stair interaction cannot ascend")
 for level in range(2,top_level):
  var c:Dictionary=w.caves[a.underground.cave]
  if not ck(travel(g,w.pos(c.interior.up)),"walk to upward stairs "+str(level)):done();return
  if not ck(g.mountain_portal() and w.caves[a.underground.cave].interior.level==level+1 and g.native_avatar.uid==uid,"formal stair ascends "+str(level+1)):done();return
  if level==5:ck(await shot(g,"kanto_compact_silph_6f_dec13"),"GPU middle floor")
 ck(await shot(g,"kanto_compact_silph_top_dec13"),"GPU top floor")
 var top:Dictionary=w.snapshot()
 var loaded=S.restore_native("6,4",top)
 ck(loaded!=null and loaded.animals[uid].personal_id==personal and loaded.caves[loaded.animals[uid].underground.cave].interior.level==top_level,"native save reload on top floor")
 var envelope:Dictionary=g.snapshot()
 ck(S.validate_envelope(envelope.regional_world,envelope.ecology),"complete regional save with upper-floor player")
 if not ck(g.apply_snapshot(envelope) and g.native_avatar.uid==uid,"formal reload at top floor"):done();return
 w=g.ecology;a=g.native_avatar.body(g)
 ck(w.caves[a.underground.cave].interior.level==top_level and g.cell==w.pos(a.underground.cell),"reloaded scene remains on top floor")
 for level in range(top_level,2,-1):
  var c:Dictionary=w.caves[a.underground.cave]
  if not ck(travel(g,w.pos(c.interior.down)),"walk to descending stairs "+str(level)):done();return
  if not ck(g.mountain_portal() and w.caves[a.underground.cave].interior.level==level-1,"formal stair descends "+str(level-1)):done();return
 var c:Dictionary=w.caves[a.underground.cave]
 ck(travel(g,w.pos(c.interior.down)),"walk to final staircase")
 ck(g.mountain_portal() and not a.has("underground") and g.cell==anchor and a.personal_id==personal,"formal returns to original 1F and same identity")
 ck(a.energy<before,"native stairs and floor walking consume energy")
 ck(S.restore_native("6,4",w.snapshot())!=null,"final native save reload")
 root.remove_child(g);g.free();done()
