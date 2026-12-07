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
 var initial:=JSON.parse_string(JSON.stringify(w.snapshot())) as Dictionary
 var old_us:=0;var new_us:=0;var checked:=0;var cache_classes:=0
 w.bio_stage=14
 for a in w.animals.values():
  w.set_meta("exact_biology_solid_mask",false)
  var t:=Time.get_ticks_usec()
  var old:=w.SpatialMotion.ground_mask(w,a)
  old_us+=Time.get_ticks_usec()-t
  w.set_meta("exact_biology_solid_mask",true);t=Time.get_ticks_usec()
  var new:=w.SpatialMotion.ground_mask(w,a)
  new_us+=Time.get_ticks_usec()-t
  if old!=new:print("MASK_DIFF ",a.uid," old=",old.size()," new=",new.size());quit(1);return
  var bounds:=Rect2i(w.pos(a.cell)-Vector2i(8,8),Vector2i(17,17))
  w.set_meta("exact_biology_solid_mask",false)
  old=w.SpatialMotion.ground_mask(w,a,true,bounds)
  w.set_meta("exact_biology_solid_mask",true)
  if old!=w.SpatialMotion.ground_mask(w,a,true,bounds):print("BOUNDED_MASK_DIFF ",a.uid);quit(1);return
  checked+=1
 cache_classes=w.biological_solid_mask_cache.masks.size()
 print("MASK_EXACT actors=",checked," classes=",cache_classes," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 # Real topology mutation must invalidate derived cache.
 var r:Dictionary=w.resources[w.resource_kind_index.tree[0]]
 r.environment.health=0.0;w._rebuild_geometry()
 if not w.biological_solid_mask_cache.is_empty():print("INVALIDATE_FAIL");quit(1);return
 var a:Dictionary=w.animals.values()[0]
 w.set_meta("exact_biology_solid_mask",false)
 var old:=w.SpatialMotion.ground_mask(w,a)
 w.set_meta("exact_biology_solid_mask",true)
 if old!=w.SpatialMotion.ground_mask(w,a):print("MUTATION_MASK_DIFF");quit(1);return
 var x:=S.restore_native(id,initial,known);var y:=S.restore_native(id,initial,known)
 if x==null or y==null:quit(1);return
 x.set_meta("exact_biology_solid_mask",false);x.set_meta("exact_branch_search_context",false)
 x.perf_collect=true;y.perf_collect=true
 old_us=0;new_us=0
 for i in range(6):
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
  print("BIO_PAIR ",i," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 print("BIO_EXACT ticks=6 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 quit(0)
