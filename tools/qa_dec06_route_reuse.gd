extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var candidates:=Save.new(Save.FORMAL_PATH).candidates()
 if candidates.is_empty():quit(1);return
 var state:Dictionary=candidates[0].state
 var known:=S.known_ids(state.ecology,state.regional_world.dormant)
 var id:String=state.regional_world.active
 var w:=S.restore_native(id,state.ecology,known)
 if w==null or not w.PopulationLimit.reactivate(w).ok:quit(1);return
 var initial:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
 var x:=S.restore_native(id,initial,known);var y:=S.restore_native(id,initial,known)
 if x==null or y==null:quit(1);return
 x.set_meta("exact_immediate_route_reuse",false);x.set_meta("exact_leisure_start_reuse",false)
 var old_us:=0;var new_us:=0
 for i in range(8):
  var t:=Time.get_ticks_usec();x.tick();old_us+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();y.tick();new_us+=Time.get_ticks_usec()-t
  if x.snapshot()!=y.snapshot():
   var xx:=x.snapshot();var yy:=y.snapshot()
   for k in xx:
    if xx[k]!=yy.get(k):
     print("BIO_DIFF ",i," ",k)
     if k=="animals":
      for uid in xx.animals:
       if xx.animals[uid]!=yy.animals.get(uid):
        for f in xx.animals[uid]:
         if xx.animals[uid][f]!=yy.animals[uid].get(f):print("ACTOR ",uid," ",f," ",xx.animals[uid][f]," ",yy.animals[uid].get(f))
        break
   quit(1);return
  print("ROUTE_PAIR ",i," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," reuses=",y.immediate_route_reuses)
 print("ROUTE_EXACT ticks=8 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," reuses=",y.immediate_route_reuses)
 quit(0 if y.immediate_route_reuses>0 else 1)
