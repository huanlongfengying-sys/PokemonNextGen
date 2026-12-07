extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 if not S.W.SpatialMotion.native_available() or not ClassDB.class_has_method("NextGenMotionNative","body_ground_mask"):print("NATIVE_METHOD_MISSING");quit(1);return
 var candidates:=Save.new(Save.FORMAL_PATH).candidates()
 if candidates.is_empty():quit(1);return
 var state:Dictionary=candidates[0].state
 var known:=S.known_ids(state.ecology,state.regional_world.dormant)
 var id:String=state.regional_world.active
 var w:=S.restore_native(id,state.ecology,known)
 if w==null or not w.PopulationLimit.reactivate(w).ok:quit(1);return
 var initial:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
 var old_us:=0;var new_us:=0;var checked:=0
 w.bio_stage=14
 for a in w.animals.values():
  w.set_meta("exact_native_body_mask",false)
  var t:=Time.get_ticks_usec()
  var old:=w.SpatialMotion.ground_mask(w,a)
  old_us+=Time.get_ticks_usec()-t
  w.set_meta("exact_native_body_mask",true);t=Time.get_ticks_usec()
  var native:Variant=w.SpatialMotion.native_body_ground_mask(w,a,Rect2i(),{})
  if not native is Dictionary:print("NATIVE_FALLBACK ",a.uid);quit(1);return
  var new:=w.SpatialMotion.ground_mask(w,a)
  new_us+=Time.get_ticks_usec()-t
  if old!=new:
   print("NATIVE_MASK_DIFF ",a.uid," old=",old.size()," new=",new.size()," old_only=",old.keys().filter(func(k):return not new.has(k)).slice(0,20)," new_only=",new.keys().filter(func(k):return not old.has(k)).slice(0,20))
   quit(1);return
  var bounds:=Rect2i(w.pos(a.cell)-Vector2i(8,8),Vector2i(17,17))
  w.set_meta("exact_native_body_mask",false);old=w.SpatialMotion.ground_mask(w,a,true,bounds)
  w.set_meta("exact_native_body_mask",true)
  if old!=w.SpatialMotion.ground_mask(w,a,true,bounds):print("NATIVE_BOUNDED_DIFF ",a.uid);quit(1);return
  checked+=1
 print("NATIVE_MASK_EXACT actors=",checked," old_ms=",old_us/1000.0," new_ms_double_call=",new_us/1000.0)
 var x:=S.restore_native(id,initial,known);var y:=S.restore_native(id,initial,known)
 if x==null or y==null:quit(1);return
 x.set_meta("exact_native_body_mask",false);x.set_meta("exact_lazy_resource_mask",false)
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
  print("NATIVE_BIO_PAIR ",i," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 print("NATIVE_BIO_EXACT ticks=6 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 quit(0)
