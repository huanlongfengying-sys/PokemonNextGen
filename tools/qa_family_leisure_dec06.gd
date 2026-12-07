extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var store:=Store.new(Store.FORMAL_PATH)
 var rows:=store.candidates()
 if rows.is_empty():quit(1);return
 var state:Dictionary=rows[0].state
 var w:=S.restore_native(state.regional_world.active,state.ecology,S.known_ids(state.ecology,state.regional_world.dormant))
 if w==null:print("LEISURE_RESTORE_FAIL");quit(1);return
 var original:=w.snapshot()
 var count:=0;var old_us:=0;var new_us:=0;var modes:=0
 for a in w.animals.values():
  if not w.Profiles.mobile(a):continue
  var at:=w.pos(a.cell)
  w.set_meta("exact_local_leisure",false)
  var stamp:=Time.get_ticks_usec()
  var old:Array=[w.Leisure.select_mode(w,a),w.Leisure.Tasks.nearest_tree(w,a,at,true),w.Leisure.Games.grass_sites(w,at),w.Leisure.Tasks.tour(w,a,at,"tree",2,"branch_step")]
  old_us+=Time.get_ticks_usec()-stamp
  w.set_meta("exact_local_leisure",true)
  stamp=Time.get_ticks_usec()
  var new:Array=[w.Leisure.select_mode(w,a),w.Leisure.Tasks.nearest_tree(w,a,at,true),w.Leisure.Games.grass_sites(w,at),w.Leisure.Tasks.tour(w,a,at,"tree",2,"branch_step")]
  new_us+=Time.get_ticks_usec()-stamp
  if old!=new:print("LEISURE_DIFF ",a.uid," ",old," ",new);quit(1);return
  if new[0]!="":modes+=1
  count+=1
 print("LEISURE_EXACT revision=",rows[0].revision," actors=",count," checks=",count*4," modes=",modes," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," snapshot_exact=",w.snapshot()==original)
 quit(0 if count>30 and modes>0 and w.snapshot()==original else 1)
