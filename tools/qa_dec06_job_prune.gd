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
 var checks:=0;var old_us:=0;var new_us:=0;var yes:=0;var no:=0
 var ids:Array=w.animals.keys();ids.sort()
 for i in range(0,ids.size(),3):
  var a:Dictionary=w.animals[ids[i]]
  var trees:=w.indexed_resource_ids("tree",w.pos(a.cell),16)
  var query:Dictionary={"uid":a.uid}
  for rid in trees.slice(0,8):
   var r:Dictionary=w.resources[rid]
   for slot in range(w.Entities.tree_slots(r)):
    w.set_meta("exact_job_prune",false)
    var t:=Time.get_ticks_usec()
    var old:bool=w.SpatialMotion.branch_load_clear(w,a,r,slot) and not w.Courtship.tree_reserved(w,rid,a.uid)
    old_us+=Time.get_ticks_usec()-t
    w.set_meta("exact_job_prune",true);t=Time.get_ticks_usec()
    var next:bool=w.SpatialMotion.branch_load_clear(w,a,r,slot,0.0,query) and not w.Courtship.tree_reserved(w,rid,a.uid,query)
    new_us+=Time.get_ticks_usec()-t
    if old!=next:print("BRANCH_DIFF ",a.uid," ",rid," ",slot);quit(1);return
    checks+=1;yes+=int(next);no+=int(not next)
 print("BRANCH_EXACT checks=",checks," yes=",yes," no=",no," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 if checks<300 or yes==0 or no==0:quit(1);return
 var x:=S.restore_native(id,initial,known);var y:=S.restore_native(id,initial,known)
 if x==null or y==null:quit(1);return
 x.set_meta("exact_shared_admission",false);x.set_meta("exact_job_prune",false)
 old_us=0;new_us=0
 for i in range(12):
  x.perf_times.clear();y.perf_times.clear();x.perf_collect=true;y.perf_collect=true
  var t:=Time.get_ticks_usec();x.advance_realtime(4.0);old_us+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();y.advance_realtime(4.0);new_us+=Time.get_ticks_usec()-t
  if not equal(x,y,str(i)) or x.rt_subtick!=y.rt_subtick:quit(1);return
  print("COMBINED_PAIR ",i," minute=",y.minute," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 print("COMBINED_EXACT steps=2880 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 quit(0)
