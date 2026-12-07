extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures.append(label)
 print("WATER_UPGRADE ","PASS " if ok else "FAIL ",label)
func norm(v:Variant)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func run()->void:
 var store:=Store.new(Store.FORMAL_PATH)
 var hashes:Array=[]
 for suffix in [".a",".b"]:hashes.append(FileAccess.get_sha256(Store.FORMAL_PATH+suffix))
 var rows:=store.candidates()
 ck(rows.size()==2,"both original journal slots")
 for row in rows:
  var prior:Dictionary=row.state.ecology
  var w:=S.restore_native(S.Atlas.ANCHOR,prior)
  ck(w!=null,"native legacy restore revision "+str(row.revision))
  if w==null:continue
  var basins:Array=w.Entities.Basins.rows(w);var stock:=0;var cap:=0;var interactions:=0;var products:Dictionary={}
  for b in basins:
   stock+=int(b.stock);cap+=int(b.capacity);interactions+=int(b.get("interactions",0))
   for k in b.environment.products:products[k]=int(products.get(k,0))+int(b.environment.products[k])
  var old:Dictionary=prior.resources["water:pond"]
  ck(stock==old.stock and cap==old.capacity,"stock and capacity exactly conserved")
  ck(interactions==old.get("interactions",0) and norm(products)==norm(old.environment.products),"resource counters conserved")
  ck(basins.size()>1 and w.Entities.Basins.valid(w,w.resources,w.water_cells,true),"actual connected components")
  ck(w.animals.keys().size()==prior.animals.size() and w.animals.keys().all(func(uid):return prior.animals.has(uid)),"all original UIDs retained")
  for uid in w.animals:
   var a:Dictionary=w.animals[uid];var b:Dictionary=prior.animals[uid]
   for k in ["species_id","personal_id","cell","hp","hunger","thirst","energy","moves","iv","ev","exp","age","memories","status"]:
    if norm(a.get(k))!=norm(b.get(k)):failures.append("actor "+uid+" "+k)
  ck(norm(w.events)==norm(prior.events),"historical events not rewritten")
  ck(norm(w.water_cells)==norm(prior.water_cells),"water terrain unchanged")
  var snapshot:=w.snapshot()
  var restored:=S.restore_native(S.Atlas.ANCHOR,S.decode(S.encode(snapshot)))
  ck(restored!=null,"upgraded native JSON restore")
  if restored!=null:ck(norm(restored.snapshot())==norm(snapshot),"upgrade idempotent, no additional resource creation")
  var wet:Dictionary={}
  for a in w.animals.values():
   if w.Profiles.aquatic_resident(a) and a.alive and not a.has("rt_walk") and not a.has("rt_space"):wet=a;break
  ck(not wet.is_empty(),"actual resident available")
  if not wet.is_empty():
   var body:Dictionary=w.Entities.Basins.at(w,w.pos(wet.cell));var old_stock:int=body.stock;var stock_before:Dictionary={}
   for b in basins:stock_before[b.id]=b.stock
   wet.thirst=90;w.drink(wet)
   ck(body.stock<old_stock and wet.thirst<90,"actual resident drinks from local basin")
   ck(basins.all(func(b):return b.id==body.id or b.stock==stock_before[b.id]),"other ponds unaffected")
  print("ANCHOR_WATER_METRICS revision=",row.revision," basins=",basins.size()," stock=",stock," capacity=",cap," actors=",w.animals.size())
  w=null;restored=null
 var index:=0
 for suffix in [".a",".b"]:
  ck(hashes[index]==FileAccess.get_sha256(Store.FORMAL_PATH+suffix),"formal journal untouched "+suffix);index+=1
 print("ANCHOR_WATER_RESULT ",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)
