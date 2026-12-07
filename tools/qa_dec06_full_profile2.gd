extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var candidates:=Save.new(Save.FORMAL_PATH).candidates()
 if candidates.is_empty():quit(1);return
 var state:Dictionary=candidates[0].state
 var w:=S.restore_native(state.regional_world.active,state.ecology,S.known_ids(state.ecology,state.regional_world.dormant))
 if w==null or not w.PopulationLimit.reactivate(w).ok:quit(1);return
 var ids:Array=w.animals.keys();ids.sort()
 var times:Dictionary={};var counts:Dictionary={}
 for i in range(0,ids.size(),5):
  var a:Dictionary=w.animals[ids[i]]
  if not w.visible_body(a):continue
  var t:=Time.get_ticks_usec()
  var mask:=w.SpatialMotion.ground_mask(w,a)
  times["mask"]=int(times.get("mask",0))+Time.get_ticks_usec()-t
  counts["mask"]=int(counts.get("mask",0))+1
  for kind in ["water","flower","seed","tree","grass"]:
   t=Time.get_ticks_usec()
   var result:=w.nearest(a,kind,true)
   times[kind]=int(times.get(kind,0))+Time.get_ticks_usec()-t
   counts[kind]=int(counts.get(kind,0))+1
 print("FULL_PROFILE masks_queries ",JSON.stringify({"times_us":times,"counts":counts,"resources":w.resources.size(),"trees":w.resource_kind_index.get("tree",[]).size(),"banks":w.banks.size()}))
 w.perf_collect=true
 for i in range(3):
  w.perf_times.clear()
  var t:=Time.get_ticks_usec()
  w.tick()
  print("FULL_PROFILE_BIO ",i," ms=",(Time.get_ticks_usec()-t)/1000.0," ",JSON.stringify(w.perf_times))
 quit(0)
