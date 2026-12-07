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
 var before:=w.snapshot()
 var ids:Array=w.animals.keys();ids.sort()
 var old:Array=[];var new:Array=[]
 var t:=Time.get_ticks_usec()
 w.set_meta("exact_leisure_score_order",false)
 for uid in ids:
  var a:Dictionary=w.animals[uid]
  if w.Leisure.eligible(a):old.append([uid,w.Leisure.select_mode(w,a)])
 var old_ms:float=(Time.get_ticks_usec()-t)/1000.0
 t=Time.get_ticks_usec()
 w.set_meta("exact_leisure_score_order",true)
 for uid in ids:
  var a:Dictionary=w.animals[uid]
  if w.Leisure.eligible(a):new.append([uid,w.Leisure.select_mode(w,a)])
 var new_ms:float=(Time.get_ticks_usec()-t)/1000.0
 if old!=new or w.snapshot()!=before:
  for i in range(mini(old.size(),new.size())):
   if old[i]!=new[i]:print("SCORE_DIFF ",old[i]," ",new[i])
  quit(1);return
 print("LEISURE_SCORE_EXACT queries=",old.size()," old_ms=",old_ms," new_ms=",new_ms)
 quit(0)
