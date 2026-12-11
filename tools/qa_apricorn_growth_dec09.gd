extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const B=preload("res://runtime/ecology/ecology_berries.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:fails.append(label)
 print("APR_GROWTH ","PASS " if ok else "FAIL ",label)
func count(s:Dictionary)->int:
 return s.resources.values().filter(func(r):return B.is_plant(r) and B.apricorn(B.id_of(r))).size()
func food_snapshot(s:Dictionary)->Dictionary:
 var out:Dictionary={}
 for r in s.resources.values():
  if not B.apricorn(B.id_of(r)):out[r.id]=[r.stock,r.get("environment",{}).get("products",{}).get("fruit",0)]
 return out
func run():
 var w:=S.create_at_epoch("7,5",0)
 if w==null:quit(2);return
 var s:=w.snapshot()
 ck(count(s)==14 and int(s.totals.get("apricorn_initial_missing",-1))==0,"new regional generator includes 14 plants")
 # Simulated pre-feature saved state: omit only newly installed seedlings
 # and its migration marker, leave all existing ordinary resource stocks.
 for r in s.resources.values():
  if B.is_plant(r) and B.apricorn(B.id_of(r)):s.resources.erase(r.id)
 s.totals.erase("apricorn_entities_v1");s.totals.erase("apricorn_initial_missing")
 var prior:=food_snapshot(s)
 var old:=S.restore_native("7,5",JSON.parse_string(JSON.stringify(s)))
 ck(old!=null,"old snapshot migrates through canonical restore")
 if old==null:quit(1);return
 var updated:=old.snapshot()
 var after:=food_snapshot(updated)
 ck(count(updated)==14 and prior.size()==after.size() and prior.keys().all(func(k):return after.has(k) and float(prior[k][0])==float(after[k][0]) and float(prior[k][1])==float(after[k][1])),"upgrade preserves every non-apricorn resource stock")
 var l:=M.Ledger.new(updated,"7,5")
 var r:Dictionary={}
 for q in updated.resources.values():
  if not B.is_plant(q) or not B.apricorn(B.id_of(q)):continue
  var posi:Vector2i=l.pos(q.cell)
  if l.DIRS.any(func(d):return l.walkable(posi+d) and l.resource_at(posi+d)==""):
   r=q;break
 ck(not r.is_empty(),"legal natural fruit drop site")
 if r.is_empty():quit(1);return
 var soil:Dictionary=l.Entities.soil_at(l,l.pos(r.cell));soil.moisture=80;soil.fertility=80;r.environment.health=100.0
 for i in range(48):B.hourly(l,r,soil)
 ck(r.environment.products.fruit==1,"first finite ripe crop")
 var drop:=""
 for d in l.DIRS:
  drop=B.harvest(l,r,l.pos(r.cell)+d,"",1)
  if drop!="":break
 ck(drop!="" and r.environment.products.fruit==0,"one harvest removes crop")
 if drop=="":quit(1);return
 for i in range(23):B.hourly(l,r,soil)
 ck(r.environment.products.fruit==0,"not ready before 24 suitable regrowth hours")
 B.hourly(l,r,soil);ck(r.environment.products.fruit==1,"24-hour regrowth, no duplicate stock")
 var nut:Dictionary=updated.resources[drop];var p:Vector2i=l.pos(nut.cell)
 var ground:Dictionary=l.Entities.soil_at(l,p);ground.moisture=80;ground.fertility=80;ground.compaction=0
 for d in l.DIRS:
  var q:Vector2i=p+d
  if not l.inside(q):continue
  var g:Dictionary=l.Entities.soil_at(l,q);g.moisture=80;g.fertility=80;g.compaction=0
 var before:=count(updated)
 for i in range(48):B.loose_hourly(l,nut)
 ck(nut.stock==0 and count(updated)==before+1,"real loose nut spent on matching new plant")
 updated.rng_state=str(l.rng.state)
 ck(S.restore_native("7,5",JSON.parse_string(JSON.stringify(updated)))!=null,"detached germination canonical restore")
 print("APR_GROWTH_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
 quit(0 if fails.is_empty() else 1)
