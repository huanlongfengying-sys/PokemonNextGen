extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
 checks+=1
 if not ok:fails.append(label)
 print("ROOT ","PASS " if ok else "FAIL ",label)
 return ok
func run():
 for id in ["8,4","9,5","7,5"]:
  var w:=S.create_at_epoch(id,720*96)
  if w==null:quit(2);return
  var a:Dictionary={};var source:Dictionary={}
  for r in w.resources.values():
   if not M.Berries.is_plant(r) or not M.Berries.wild_food(M.Berries.id_of(r)) or r.environment.products.fruit<1:continue
   var p:=w.pos(r.cell)
   for d in w.DIRS:
    var q:Vector2i=p+d*3
    if not w.walkable(q) or w.resource_at(q)!="":continue
    var uid:=w.spawn("EXEGGCUTE",q,"FEMALE",false,[],true)
    if uid!="":a=w.animals[uid];source=r;break
   if not a.is_empty():break
  if not ck(not a.is_empty(),id+" real native berry habitat"):continue
  var uid:String=a.uid;var here:=w.pos(a.cell)
  w.Entities.soil_at(w,here).fertility=0;a.hunger=82.0;a.thirst=20.0;a.energy=95.0;a.activity="rest"
  ck(w.Profiles.mobile(a) and w.Motor.locomotion_speed(w,a,"crawl")>0,id+" mobile adult, original body")
  var baseline:Dictionary=w.snapshot();var snap:Dictionary=baseline.duplicate(true);var l:=M.Ledger.new(snap,id);var rec:Dictionary=snap.animals[uid]
  var nutrient:int=snap.totals.get("root_nutrients",0)
  ck(not M.root_intake(snap,l,rec,20) and l.last_supply_minutes==0 and rec.hunger==82 and snap.totals.get("root_nutrients",0)==nutrient,id+" depleted roots cannot invent nutrition")
  var idx:=M.index(snap);var original:int=snap.resources[source.id].environment.products.fruit
  ck(M.eat(snap,rec,{},idx,l,source.id,true) and rec.hunger<82 and snap.resources[source.id].environment.products.fruit<original,id+" finite berry fallback debits original source")
  ck(S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))!=null,id+" fallback transaction restores")
  w.set_meta("regional_migration_enabled",false)
  var start:=S.clock(w)
  for i in range(48):
   while not S.advance_native_toward(w,start+(i+1)*480,0):pass
   if not a.alive or a.hunger<70:break
  ck(a.alive and a.hunger<70 and w.pos(a.cell)!=here,id+" near native AI moves and obtains food after exhausted roots")
  print("ROOT_NEAR ",id," ",JSON.stringify({"cell":a.cell,"start":w.xy(here),"hunger":a.hunger}))
  w=S.restore_native(id,JSON.parse_string(JSON.stringify(baseline)))
  if w==null:ck(false,id+" independent fixture restore");continue
  a=w.animals[uid]
  for k in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled"]:w.set_meta(k,true)
  w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.cohort_focus_changed();O.admit(w)
  var fed:=false
  for i in range(48):
   w.tick()
   a=w.habitat_records.get(uid,w.animals.get(uid,{}))
   if a.is_empty() or not a.alive:break
   for e in w.events:
    if e.uid==uid and e.minute>720 and e.kind=="remote_cohort_meal":fed=true;break
   if fed:break
  ck(fed and a.alive and a.hunger<82 and w.habitat_records.has(uid),id+" actual archived owner obtains fallback food")
  ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,id+" archived owner native restore")
  print("ROOT_FAR ",id," ",JSON.stringify({"cell":a.cell,"hunger":a.hunger,"fed":fed}))
 print("ROOT_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
 quit(0 if fails.is_empty() else 1)
