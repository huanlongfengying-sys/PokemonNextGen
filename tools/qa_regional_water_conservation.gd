extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures.append(label)
 print("WATER_BALANCE ","PASS " if ok else "FAIL ",label)
func balance(w:S.W)->bool:return w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells)
func run()->void:
 var store:=Store.new(Store.FORMAL_PATH)
 for row in store.candidates():
  var w:=S.restore_native(S.Atlas.ANCHOR,row.state.ecology)
  ck(w!=null and balance(w),"legacy "+str(row.revision))
  w=null
 for id in ["4,3","4,5"]:
  var w:=S.create_at_epoch(id,0)
  ck(w!=null and balance(w),"native regional initial "+id)
  if w==null:continue
  var start:=Time.get_ticks_msec()
  var steps:=0
  for i in range(24):
   var goal:=S.clock(w)+480
   while not S.advance_toward(w,goal,0):pass
   steps+=480
   if not balance(w):
    ck(false,"native water conservation "+id+" minute "+str(w.minute));break
   if Time.get_ticks_msec()-start>35000:break
  ck(balance(w),"natural water balance "+id)
  print("WATER_NATURAL ",id," minute=",w.minute," steps=",steps," population=",w.animals.size()," growth=",w.totals.get("water_growth",0)," drunk=",w.totals.get("water_drunk",0)," soil=",w.totals.get("soil_water_draw",0)," wall_ms=",Time.get_ticks_msec()-start)
  var snap:=w.snapshot()
  ck(S.restore_native(id,S.decode(S.encode(snap)))!=null,"native JSON restore "+id)
  var forged:=snap.duplicate(true)
  var pool:Dictionary=forged.resources["water:pond"]
  pool.stock+=1 if pool.stock<pool.capacity else -1
  ck(S.restore_native(id,forged)==null,"unreceipted stock mutation rejected "+id)
  w=null
 print("WATER_BALANCE_RESULT ",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)
