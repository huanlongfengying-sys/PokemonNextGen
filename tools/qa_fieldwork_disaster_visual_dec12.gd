extends "res://tools/qa_building_components_dec10.gd"
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
func run()->void:
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 g.simulation_finish()
 var w=g.ecology;var v=g.ecology_view
 g.orbit_set_pose(0.0,0.74)
 for i in range(4):await process_frame
 var r:Dictionary={}
 for candidate in w.resources.values():
  if candidate.kind not in ["grass","shrub","flower","tree"] or candidate.stock<12 or candidate.get("environment",{}).get("health",0)<=0:continue
  if w.distance(g.cell,w.pos(candidate.cell))>6:continue
  if not v.effect_visible(v.feet(w.pos(candidate.cell))-Vector2(0,12),32):continue
  r=candidate;break
 check(not r.is_empty(),"real visible vegetation")
 if r.is_empty():root.remove_child(g);g.free();result();return
 var p:Vector2i=w.pos(r.cell);var day:=-1
 for n in range(120):
  if w.Climate.daily(w,n*1440).weather=="clear":day=n;break
 check(day>=0,"dry natural climate date")
 w.minute=day*1440+720;w.Entities.soil_at(w,p).moisture=10
 check(w.AmbientTransport.ignite(w,p,720),"actual finite fuel ignition")
 var key:String="fire:"+w.key(p)
 v.bind_presentation_world(w);v.sync_field_views()
 check(v.field_views.has(key),"real shared field renderer owns fire")
 if not v.field_views.has(key):root.remove_child(g);g.free();result();return
 var s:Sprite2D=v.field_views[key]
 check(s.texture!=null and s.visible and s.get_meta("depth_point")==Vector3(p.x*32,p.y*32,0),"real local atlas frame and depth")
 for i in range(4):await process_frame
 await RenderingServer.frame_post_draw
 var im:Image=g.get_viewport().get_texture().get_image()
 check(not im.is_empty() and im.get_size().x>0,"actual GPU frame captured")
 im.save_png("res://qa_reports/fieldwork_disaster_fire_visual_dec12.png")
 g.orbit_set_pose(0.6,0.74)
 for i in range(4):await process_frame
 v.bind_presentation_world(w);v.sync_field_views()
 check(v.field_views.has(key) and v.field_views[key].texture!=null,"fire remains rendered after rotation")
 var prior:Dictionary=w.ambient_energy.duplicate(true)
 w.ambient_energy.clear();w.ambient_minute=-1
 v.sync_field_views()
 check(not v.field_views.has(key),"extinguished fire sprite retired")
 w.ambient_energy=prior;w.ambient_minute=w.minute
 root.remove_child(g);g.free();result()

