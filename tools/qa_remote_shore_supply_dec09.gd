extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var fails:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:fails.append(label)
 print("SHORE_SUPPLY ","PASS " if ok else "FAIL ",label)
func run():
 for id in ["7,5","7,4","3,4"]:
  var w:=S.create_at_epoch(id,720*96)
  if w==null:continue
  var probe:Dictionary={"uid":"qa_shore","species_id":"HORSEA","is_egg":false,"size_value":0.0,"attached":"","alive":true}
  var fruit:Dictionary={};var origin:=Vector2i(-1,-1);var shore:=Vector2i(-1,-1)
  for r in w.resources.values():
   if r.kind not in ["tree","shrub"] or w.Entities.Berries.is_plant(r) or not r.get("environment",{}).get("products",{}).has("fruit"):continue
   var source:Vector2i=w.pos(r.cell)
   for d in w.DIRS:
    var q:Vector2i=source+d
    if not w.Entities.liquid_at(w,q) or not w.Entities.Basins.supports(w,probe,q):continue
    var routes:=M.Reach.water_routes(w,q,{},12,probe)
    for p in routes:
     if w.distance(q,p)<5 or not w.SpatialMotion.landing_clear(w,probe,p):continue
     origin=p;shore=q;fruit=r;break
    if origin.x>=0:break
   if origin.x>=0:break
  if origin.x<0:continue
  var uid:String=w.spawn("HORSEA",origin,"MALE",false,[],true)
  if uid=="":continue
  var a:Dictionary=w.animals[uid];a.hunger=85.0;a.thirst=0.0;a.energy=95.0;a.size_value=0.0
  w.motion_index_cache.clear();w.geometry_shape_cache.erase(uid)
  var s:=w.snapshot()
  s.resources[fruit.id].environment.products.fruit=6 # isolated ripe-fruit fixture only
  # Isolated stock selection fixture: remove other food from consideration,
  # not from production. The existing selected source is never increased.
  var idx:=M.index(s)
  for key in idx.pools:idx.pools[key]=idx.pools[key].filter(func(rid):return rid==fruit.id)
  var l:=M.Ledger.new(s,id);var rec:Dictionary=s.animals[uid]
  var prior:float=rec.hunger;var energy:float=rec.energy;var stock:int=s.resources[fruit.id].environment.products.fruit
  ck(M.seek_supply(s,l,rec,idx,8),"real wet route toward fruit beyond current action budget")
  ck(l.last_supply_minutes>0 and l.last_supply_minutes<=8 and rec.energy<energy and float(rec.hunger)>=prior and int(s.resources[fruit.id].environment.products.fruit)==stock and l.Entities.Basins.supports(l,rec,l.pos(rec.cell)),"bounded paid swim, no premature intake")
  for i in range(6):
   if M.forage_neighbor(s,l,rec,idx,20):break
   if not M.seek_supply(s,l,rec,idx,20):break
  ck(rec.hunger<prior and int(s.resources[fruit.id].environment.products.fruit)<stock and l.Entities.Basins.supports(l,rec,l.pos(rec.cell)),"actual finite shore meal after legal travel")
  s.rng_state=str(l.rng.state)
  ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"native restore")
  print("SHORE_SUPPLY_DIAG ",JSON.stringify({"region":id,"from":w.xy(origin),"shore":w.xy(shore),"to":rec.cell,"hunger":rec.hunger,"stock_before":stock,"stock_after":s.resources[fruit.id].environment.products.fruit}))
  print("SHORE_SUPPLY_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
  quit(0 if fails.is_empty() else 1);return
 print("SHORE_SUPPLY_BLOCKER no legal generated shoreline fixture")
 quit(2)
