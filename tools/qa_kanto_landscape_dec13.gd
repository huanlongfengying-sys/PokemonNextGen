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
 print("LANDSCAPE_RESULT ",JSON.stringify({"checks":checks,"failures":fails}))
 quit(0 if fails.is_empty() else 1)
func shot(g,name_:String)->void:
 g.refresh_climate_visual()
 for id in g.ecology.totals[L.VERSION].lamps+g.ecology.totals[L.VERSION].get("fountains",[]):
  if g.ecology_view.plants.has(id):g.ecology_view.sync_resource_presentation(g.ecology.resources[id],false)
 for i in range(12):await process_frame
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  ck(root.get_texture().get_image().save_png("res://qa_reports/"+name_+".png")==OK,"GPU "+name_)
func run():
 var w=S.create("6,1",0,0)
 if not ck(w!=null,"native city generation"):finish();return
 var plan:Dictionary=w.totals.get(L.VERSION,{})
 if not ck(not plan.get("lamps",[]).is_empty(),"actual street light"):finish();return
 var lamp:Dictionary=w.resources[plan.lamps[0]]
 var battery:Dictionary=w.resources[plan.power[0]]
 var source:Dictionary=w.resources[plan.power[1]]
 ck(B.connected(w,lamp,B.power_connected).has(source.id),"actual electric network")
 ck(B.texture(B.art(lamp,w.minute))!=null,"actual donor light texture")
 if not ck(plan.get("fountains",[]).size()==1,"actual city fountain"):finish();return
 var fountain:Dictionary=w.resources[plan.fountains[0]]
 ck(B.art(fountain,w.minute)=="city_fountain_dry" and not B.power_active(w,fountain),"dry fountain has no flow")
 ck(B.connected(w,fountain,B.power_connected).has(source.id),"fountain shares finite street grid")
 var at:Vector2i=w.pos(lamp.cell)
 for h in range(1,13):
  w.minute=h*60;B.power_hourly(w)
 ck(battery.building.charge>0 and not B.visual_lit(w,lamp),"daytime charges battery and lamp is off")
 # Isolated precipitation injection through the same finite native collector.
 var fp:Vector2i=w.pos(fountain.cell)
 ck(B.rain_capture(w,fp,12)==12 and fountain.building.water==12,"native finite rain collector fills basin")
 ck(B.rain_capture(w,fp,12)==0,"same interval cannot duplicate rain")
 w.minute=780;B.power_hourly(w)
 ck(B.power_active(w,fountain) and B.art(fountain,w.minute)=="city_fountain" and fountain.building.water==12,"wet powered recirculation retains finite reservoir")
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
 root.add_child(g)
 for i in range(8):await process_frame
 g.ecology=w;g.region_active="6,1"
 var pos:=Vector2i(-1,-1)
 for d in w.DIRS:
  if w.walkable(at+d):pos=at+d;break
 if not ck(pos.x>=0 and g.load_map(w.region_id(pos),pos,6) and g.native_avatar.activate(g),"formal city viewpoint"):finish();return
 g.native_avatar.sync_control(g)
 await shot(g,"kanto_landscape_day_dec13")
 var fs:Sprite2D=g.ecology_view.plants.get(fountain.id)
 ck(fs!=null and fs.hframes==4,"GPU original fountain animation frames")
 if fs!=null:
  var first:=fs.frame
  await create_timer(0.25).timeout
  g.ecology_view.update_local_effects()
  ck(fs.frame!=first,"visible fountain frame advances")
 for h in range(14,23):
  w.minute=h*60;B.power_hourly(w)
 ck(B.visual_lit(w,lamp),"night lamp on with paid electricity")
 ck(not B.power_active(w,fountain) and B.art(fountain,w.minute)=="city_fountain_still","night prioritizes lights and stops fountain")
 var stored:=0
 for id in B.connected(w,lamp,B.power_connected):
  var r:Dictionary=w.resources[id]
  if B.power_role(r)=="battery":stored+=int(r.building.charge)
 w.minute=1380;B.power_hourly(w)
 var consumed:=0
 for id in B.connected(w,lamp,B.power_connected):
  var r:Dictionary=w.resources[id]
  if B.power_active(w,r):consumed+=int(B.TYPES[B.type_of(r)].demand)
 var remaining:=0
 for id in B.connected(w,lamp,B.power_connected):
  var r:Dictionary=w.resources[id]
  if B.power_role(r)=="battery":remaining+=int(r.building.charge)
 ck(remaining==stored-consumed,"actual connected nighttime demand is debited")
 ck(B.local_light(w,pos)>w.Climate.light(w),"actual local light field")
 await shot(g,"kanto_landscape_night_dec13")
 var sprite:Sprite2D=g.ecology_view.plants.get(lamp.id)
 var light:PointLight2D=sprite.get_parent().get_node_or_null("CampfireLight") if sprite!=null else null
 ck(light!=null and light.enabled,"visible GPU light enabled")
 g.orbit_capture(true);g.orbit_set_pose(0.3,0.74)
 await shot(g,"kanto_landscape_orbit_dec13")
 # A deliberate isolated battery depletion fixture, then real hourly debit.
 for id in B.connected(w,lamp,B.power_connected):
  var r:Dictionary=w.resources[id]
  if B.power_role(r)=="battery":r.building.charge=0
 w.minute=1440;B.power_hourly(w)
 ck(not B.visual_lit(w,lamp),"no stored or generated power means blackout")
 await shot(g,"kanto_landscape_blackout_dec13")
 ck(light!=null and not light.enabled,"GPU lamp extinguished")
 ck(S.restore_native("6,1",w.snapshot())!=null,"native snapshot reload")
 root.remove_child(g);g.free();finish()
