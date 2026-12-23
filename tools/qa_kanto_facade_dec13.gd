extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const L=preload("res://runtime/ecology/ecology_kanto_landscape.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
var checks:=0
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String)->bool:
 checks+=1
 if not ok:fails.append(msg)
 print("PASS " if ok else "FAIL ",msg)
 return ok
func finish():
 print("FACADE_RESULT ",JSON.stringify({"checks":checks,"failures":fails}))
 quit(0 if fails.is_empty() else 1)
func shot(g,name_:String)->void:
 g.camera.reset_smoothing();g.refresh_climate_visual()
 for i in range(16):await process_frame
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  ck(root.get_texture().get_image().save_png("res://qa_reports/"+name_+".png")==OK,"GPU "+name_)
func find(w,kind:String)->Dictionary:
 for id in w.totals[L.VERSION].facades:
  var r:Dictionary=w.resources[id]
  if B.type_of(r)==kind:return r
 return {}
func run():
 var w=S.create("3,5",0,0)
 if not ck(w!=null,"actual Celadon City"):finish();return
 var window:=find(w,"ECO_BUILD_LIT_WINDOW")
 var door:=find(w,"ECO_BUILD_ENTRY_LAMP")
 if not ck(not window.is_empty() and not door.is_empty(),"actual store window and door fixture"):finish();return
 var at:Vector2i=w.pos(window.cell)
 ck(B.solid(window) and B.TYPES[B.type_of(window)].support and B.TYPES[B.type_of(window)].daylight>0,"window keeps physical support and daylight")
 var nodes:=B.connected(w,window,B.power_connected)
 var batteries:Array=[]
 for id in nodes:
  if B.power_role(w.resources[id])=="battery":batteries.append(w.resources[id])
 ck(not batteries.is_empty() and nodes.keys().any(func(id):return B.power_role(w.resources[id])=="source"),"window on real finite grid")
 for h in range(1,13):
  w.minute=h*60;B.power_hourly(w)
 ck(not B.visual_lit(w,window) and B.art(window,w.minute)==window.building.finish,"daylight window unlit")
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
 root.add_child(g)
 for i in range(8):await process_frame
 g.ecology=w;g.region_active="3,5"
 var pos:=Vector2i(-1,-1)
 for d in w.DIRS:
  if w.walkable(at+d) and not B.indoor(w,at+d):pos=at+d;break
 if not ck(pos.x>=0 and g.load_map(w.region_id(pos),pos,6) and g.native_avatar.activate(g),"actual store frontage"):finish();return
 g.native_avatar.sync_control(g)
 await shot(g,"kanto_facade_day_dec13")
 for h in range(13,23):
  w.minute=h*60;B.power_hourly(w)
 ck(B.visual_lit(w,window) and B.art(window,w.minute)==window.building.finish+"_lit","paid window texture at night")
 ck(B.visual_lit(w,door),"actual door light on")
 await shot(g,"kanto_facade_night_dec13")
 var sprite:Sprite2D=g.ecology_view.plants.get(window.id)
 ck(sprite!=null and sprite.texture==B.texture(B.art(window,w.minute)),"automatic visible window art refresh")
 var light:PointLight2D=sprite.get_parent().get_node_or_null("CampfireLight") if sprite!=null else null
 ck(light!=null and light.enabled,"actual window light")
 g.orbit_capture(true);g.orbit_set_pose(0.3,0.74)
 await shot(g,"kanto_facade_orbit_dec13")
 for id in w.resource_kind_index.get("structure",[]):
  var r:Dictionary=w.resources[id]
  if B.power_role(r)=="battery":r.building.charge=0
 if not batteries.is_empty():batteries[0].building.charge=1
 w.minute=1380;B.power_hourly(w)
 ck(not B.visual_lit(w,window),"brownout sheds decorative window before street safety")
 w.minute=1440;B.power_hourly(w)
 await shot(g,"kanto_facade_blackout_dec13")
 ck(not B.visual_lit(w,door) and not B.visual_lit(w,window) and light!=null and not light.enabled,"real blackout and visible refresh")
 ck(S.restore_native("3,5",w.snapshot())!=null,"native facade reload")
 root.remove_child(g);g.free();w=null
 var port=S.create("5,7",0,0)
 if not ck(port!=null,"actual port district"):finish();return
 var beacon:=find(port,"ECO_BUILD_PORT_BEACON")
 if not ck(not beacon.is_empty(),"actual port safety beacon"):finish();return
 var component:=B.connected(port,beacon,B.power_connected)
 ck(component.keys().any(func(id):return B.power_role(port.resources[id])=="source"),"port beacon on shared solar network")
 for h in range(1,23):
  port.minute=h*60;B.power_hourly(port)
 ck(B.visual_lit(port,beacon),"actual port beacon lights at night")
 ck(S.restore_native("5,7",port.snapshot())!=null,"native port reload")
 finish()
