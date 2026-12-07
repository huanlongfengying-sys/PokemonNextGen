extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var c:=Save.new(Save.FORMAL_PATH).candidates()
 if c.is_empty():quit(1);return
 var state:Dictionary=c[0].state
 var w:=S.restore_native(state.regional_world.active,state.ecology,S.known_ids(state.ecology,state.regional_world.dormant))
 if w==null or not w.PopulationLimit.reactivate(w).ok:quit(1);return
 w.perf_collect=true;w.set_meta("detailed_perf",true)
 print("DETAIL_POP ",w.animals.size())
 for i in range(3):
  w.perf_times.clear();var t:=Time.get_ticks_usec()
  w.tick()
  print("DETAIL_BIO ",i," elapsed=",(Time.get_ticks_usec()-t)/1000.0," ",JSON.stringify(w.perf_times))
 for i in range(4):
  w.perf_times.clear();var t:=Time.get_ticks_usec()
  w.advance_realtime(4.0)
  print("DETAIL_MOTOR ",i," elapsed=",(Time.get_ticks_usec()-t)/1000.0," ",JSON.stringify(w.perf_times))
 quit(0)
