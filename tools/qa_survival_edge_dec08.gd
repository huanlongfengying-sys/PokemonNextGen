extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
func _initialize():call_deferred("run")
func run():
 var rows:=Store.new(Store.FORMAL_PATH).candidates()
 if rows.is_empty():quit(1);return
 var s:Dictionary=rows[0].state
 var w:=S.restore_native(s.regional_world.active,s.ecology,S.known_ids(s.ecology,s.regional_world.dormant))
 if w==null:quit(1);return
 for a in w.animals.values():
  if not a.alive or a.hunger<95 or w.pos(a.cell).y!=0:continue
  var p:Vector3=w.Motor.point3(w,a);var full:Vector3=w.SpatialMotion.volume(a)
  var q:=p+Vector3(0,32,0)
  print("EDGE_DIAG ",a.species_id," ",a.uid," full=",full," at=",p," full_step=",w.SpatialMotion.solid_clear(w,a,p,q)," partial=",w.SpatialMotion.solid_clear(w,a,p,p+Vector3(0,0.5,0))," goal=",a.get("region_journey",{})," action=",a.activity)
 quit(0)
