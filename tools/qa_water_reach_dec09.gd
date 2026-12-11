extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var checks:=0
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:fails.append(label)
 print("WATER_ROUTE ","PASS " if ok else "FAIL ",label)
func run():
 for id in ["7,4","7,5"]:
  var w:=S.create_at_epoch(id,16000*96)
  if w==null:quit(2);return
  var here:=Vector2i(107,143) if id=="7,4" else Vector2i(120,34)
  var uid:=""
  for x in range(-3,4):
   for y in range(-3,4):
    var q:=here+Vector2i(x,y)
    if not w.inside(q) or not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
    uid=w.spawn("PIDGEY",q,"MALE",false,[],true)
    if uid!="":break
   if uid!="":break
  if uid=="":ck(false,id+" legal native fixture");continue
  var a:Dictionary=w.animals[uid]
  a.hunger=15.0;a.thirst=75.0;a.energy=95.0;a.activity="rest"
  var snap:=w.snapshot();var l:=M.Ledger.new(snap,id);var rec:Dictionary=snap.animals[uid];var idx:=M.index(snap)
  var field:=M.freshwater_field(snap,l,idx);var start:=l.pos(rec.cell);var steps:int=field.dist.get(start,-1)
  ck(steps>48,id+" real path beyond old search radius")
  var before:int=snap.totals.get("water_drunk",0)
  var energy:float=rec.energy;var thirst:float=rec.thirst
  var moved:=M.seek_supply(snap,l,rec,idx,20)
  ck(moved and l.last_supply_water and l.last_supply_minutes>0 and l.last_supply_minutes<=20 and rec.energy<energy and rec.thirst==thirst and snap.totals.get("water_drunk",0)==before,id+" paid approach does not create intake")
  print("WATER_ROUTE_DIAG ",id," ",start," steps ",steps," after ",rec.cell)
  for k in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled"]:w.set_meta(k,true)
  w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.cohort_focus_changed();O.admit(w)
  var drank:=false;var moved_regionally:=false;var record:Dictionary={}
  for n in range(144):
   w.tick()
   record=w.habitat_records.get(uid,w.animals.get(uid,{}))
   if record.is_empty() or not record.alive:break
   for e in w.events:
    if e.uid!=uid:continue
    if e.kind=="regional_migration_started":moved_regionally=true
    if e.kind in ["remote_cohort_drink","remote_habitat_drink"]:drank=true
   if drank:break
  print("WATER_OWNER_DIAG ",id," ",JSON.stringify({"uid":uid,"cell":record.get("cell"),"alive":record.get("alive"),"thirst":record.get("thirst"),"drank":drank,"migration":moved_regionally,"minute":w.minute}))
  ck(drank and record.alive and record.thirst<95 and not moved_regionally,id+" native habitat owner reaches finite freshwater without starting a border loop")
  ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,id+" native restore")
 print("WATER_ROUTE_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
 quit(0 if fails.is_empty() else 1)
