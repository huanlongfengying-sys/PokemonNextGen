extends SceneTree
var checks:=0
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:fails.append(label)
func rendered(d)->Image:
 await process_frame;await RenderingServer.frame_post_draw
 return d.buffer.get_texture().get_image()
func visible(d)->Dictionary:
 var out:Dictionary={}
 for id in d.proxies:
  var row:Dictionary=d.proxies[id]
  if d.proxy_visible(row) or row.get("solar_cast",false):out[id]=[row.get("signature"),d.proxy_visible(row),row.get("solar_cast",false)]
 return out
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 g.orbit_set_pose(0.0,0.74)
 for i in range(8):await process_frame
 g.set_process(false);g.set_physics_process(false)
 var d=g.native_orbit_depth
 var state:Dictionary=g.ecology.snapshot()
 var pairs:=0;var mismatch:=0;var pixels:=0;var bad:=0
 var results:Dictionary={};var before:=Time.get_ticks_usec()
 for mode in ["reference","resident"]:
  d.retain_static_terrain=mode=="resident"
  var start_creations:int=d.static_creations
  var start_reentries:int=d.static_reentries
  var duration:=0
  var rows:Array=[]
  for i in range(20):
   var yaw:=float(i%10)*TAU/10.0
   var t:=Time.get_ticks_usec()
   g.orbit_set_pose(yaw,0.74)
   d.sync(g.region_surface_nodes,g.trainer_ball_flight)
   duration+=Time.get_ticks_usec()-t
   var v:=visible(d);var im:=await rendered(d)
   if mode=="reference":rows.append([v,im])
   else:
    if v!=results.reference.rows[i][0]:mismatch+=1
    var old:Image=results.reference.rows[i][1]
    for y in range(0,im.get_height(),8):
     for x in range(0,im.get_width(),8):
      var a:=im.get_pixel(x,y);var b:=old.get_pixel(x,y)
      pixels+=1
      if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)+absf(a.a-b.a)>0.12:bad+=1
    pairs+=1
  results[mode]={"rows":rows,"ms":duration/20000.0,"creations":d.static_creations-start_creations,"reentries":d.static_reentries-start_reentries,"proxies":d.proxies.size()}
 var a:Dictionary=results.reference.duplicate();a.erase("rows")
 var b:Dictionary=results.resident.duplicate();b.erase("rows")
 print("TERRAIN_RESIDENCY ",JSON.stringify({"reference":a,"resident":b,"visible_mismatch":mismatch,"pixel_delta":float(bad)/maxi(1,pixels),"pairs":pairs}))
 ck(mismatch==0 and float(bad)/maxi(1,pixels)<0.01,"same visible geometry and GPU pixels")
 ck(g.ecology.snapshot()==state,"presentation leaves actual simulation unchanged")
 ck(b.creations<=a.creations and b.reentries>0,"static terrain returns using existing GPU owner")
 print("TERRAIN_RESIDENT_RESULT ",checks," failures=",fails)
 root.remove_child(g);g.free();quit(0 if fails.is_empty() else 1)

