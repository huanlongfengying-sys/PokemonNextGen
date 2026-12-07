extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func equal(x,y,step:String)->bool:
 var a:Dictionary=x.snapshot();var b:Dictionary=y.snapshot()
 if a==b:return true
 for k in a:
  if a[k]!=b.get(k):
   print("DIFF ",step," ",k)
   if k=="animals":
    for uid in a.animals:
     if a.animals[uid]!=b.animals.get(uid):
      for f in a.animals[uid]:
       if a.animals[uid][f]!=b.animals.get(uid,{}).get(f):print("ACTOR ",uid," ",f," old=",a.animals[uid][f]," new=",b.animals.get(uid,{}).get(f))
      break
 return false
func run()->void:
 var c:=Save.new(Save.FORMAL_PATH).candidates()
 if c.is_empty():quit(1);return
 var state:Dictionary=c[0].state;var id:String=state.regional_world.active
 var known:=S.known_ids(state.ecology,state.regional_world.dormant)
 var w:=S.restore_native(id,state.ecology,known)
 if w==null or not w.PopulationLimit.reactivate(w).ok:quit(1);return
 var initial:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
 var checks:=0;var old_us:=0;var new_us:=0
 var rng:=RandomNumberGenerator.new();rng.seed=61206
 for a in w.animals.values():
  if not w.visible_body(a):continue
  var ctx:=w.SpatialMotion.admission_view(w,a,true)
  if ctx.is_empty() or ctx.blockers!=w.ground_blockers(a.uid):print("BLOCKER_DIFF ",a.uid);quit(1);return
  var f:=w.Motor.point3(w,a)
  for i in range(4):
   var p:=w.pos(a.cell)+Vector2i(rng.randi_range(-3,3),rng.randi_range(-3,3))
   var t:=Vector3(p.x*32,p.y*32,0 if i%2==0 else f.z)
   w.set_meta("exact_shared_admission",false)
   var stamp:=Time.get_ticks_usec();var old:=w.SpatialMotion.permits(w,a,f,t);old_us+=Time.get_ticks_usec()-stamp
   w.set_meta("exact_shared_admission",true)
   stamp=Time.get_ticks_usec();var next:=w.SpatialMotion.permits(w,a,f,t,ctx);new_us+=Time.get_ticks_usec()-stamp
   if old!=next:print("PERMIT_DIFF ",a.uid," ",f," ",t);quit(1);return
   checks+=1
 print("PERMIT_EXACT checks=",checks," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 var x:=S.restore_native(id,initial,known);var y:=S.restore_native(id,initial,known)
 if x==null or y==null:quit(1);return
 x.set_meta("exact_shared_admission",false)
 old_us=0;new_us=0
 # Real time including biology, battle, flight and actual movement.
 for i in range(12):
  x.perf_times.clear();y.perf_times.clear();x.perf_collect=true;y.perf_collect=true
  var t:=Time.get_ticks_usec();x.advance_realtime(4.0);old_us+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();y.advance_realtime(4.0);new_us+=Time.get_ticks_usec()-t
  if not equal(x,y,str(i)) or x.rt_subtick!=y.rt_subtick:quit(1);return
  print("PAIR ",i," minute=",y.minute," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," old_sections=",JSON.stringify(x.perf_times)," new_sections=",JSON.stringify(y.perf_times))
 print("EXACT steps=2880 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 quit(0)
