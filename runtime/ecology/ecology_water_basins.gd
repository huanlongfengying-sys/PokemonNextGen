extends RefCounted
## Terrain cells remain canonical. Each connected component has one real
## resource owner. The derived index is never a separate stock ledger.
static func components(w,water:Dictionary)->Array:
 var seen:Dictionary={};var out:Array=[]
 var keys:=water.keys();keys.sort()
 for key in keys:
  if seen.has(key):continue
  var queue:Array=[w.pos(water[key])];seen[key]=true;var cells:Array=[];var i:=0
  while i<queue.size():
   var p:Vector2i=queue[i];i+=1;cells.append(w.key(p))
   for d in w.DIRS:
    var k:String=w.key(p+d)
    if water.has(k) and not seen.has(k):seen[k]=true;queue.append(p+d)
  cells.sort();out.append(cells)
 return out
static func rows(w,rs:Dictionary={})->Array:
 var source:Dictionary=w.resources if rs.is_empty() else rs
 return source.values().filter(func(r):return r.kind=="water")
static func rebuild(w)->void:
 var index:Dictionary={}
 for row in rows(w):
  for k in row.get("environment",{}).get("basin_cells",[]):index[k]=row.id
 w.set_meta("water_basin_index",index)
static func at(w,p:Vector2i,rs:Dictionary={})->Dictionary:
 var key:String=w.key(p)
 if rs.is_empty():
  var index:Dictionary=w.get_meta("water_basin_index",{})
  if not index.is_empty():return w.resources.get(index.get(key,""),{})
  return w.resources.get("water:pond",{})
 if not rs.get("water:pond",{}).get("environment",{}).has("basin_cells"):return rs.get("water:pond",{})
 # Fast path for validation of a live resource set.
 if is_same(rs,w.resources):return at(w,p)
 for row in rows(w,rs):
  if key in row.get("environment",{}).get("basin_cells",[]):return row
 return {}
static func id_at(w,p:Vector2i)->String:return str(at(w,p).get("id",""))
static func medium(w,p:Vector2i)->String:return str(at(w,p).get("environment",{}).get("water_medium","fresh"))
static func supports(w,a:Dictionary,p:Vector2i,rs:Dictionary={})->bool:
 var body:=at(w,p,rs)
 if not body.get("environment",{}).has("basin_cells"):return true
 if body.environment.get("legacy_aquatic_habitat",false):return true
 return body.environment.water_medium in w.Profiles.get_profile(a).get("water_tolerance",["fresh","marine"])
static func install(w,spec:Dictionary)->bool:
 if w.totals.get("regional_water_v2",false):return true
 var original:Dictionary=w.resources.get("water:pond",{})
 if original.is_empty() or original.stock!=original.capacity or not w.animals.is_empty():return false
 var groups:=components(w,w.water_cells);var old_key:String=w.key(w.pos(original.cell))
 if not w.water_cells.has(old_key):return false
 w.resources.erase(original.id)
 for cells in groups:
  var anchor:String=old_key if old_key in cells else cells[0]
  var rid:="water:pond" if old_key in cells else "water:basin:"+anchor
  var row:Dictionary=original.duplicate(true)
  row.id=rid;row.cell=w.water_cells[anchor].duplicate();row.environment.area=cells.size();row.environment.basin_cells=cells
  var sea:bool=spec.biome=="coast" and cells.any(func(k):return w.pos(w.water_cells[k]).y==w.map_height-1)
  row.environment.water_medium="marine" if sea else "fresh"
  row.capacity=cells.size()*10;row.stock=row.capacity
  w.resources[rid]=row
 rebuild(w)
 for row in w.resources.values():
  if row.kind!="spring":continue
  for d in w.DIRS:
   var q:Vector2i=w.pos(row.cell)+d
   if w.water_cells.has(w.key(q)):row.host=id_at(w,q);break
 w.totals.regional_water_v2=true
 w._rebuild_geometry()
 return true
static func valid(w,rs:Dictionary,water:Dictionary,split:bool)->bool:
 var all:=rows(w,rs)
 if not split:return (all.is_empty() and water.is_empty()) or (all.size()==1 and all[0].id=="water:pond" and not all[0].get("environment",{}).has("basin_cells"))
 var index:Dictionary={};var component_keys:Dictionary={}
 for cells in components(w,water):component_keys[str(cells[0])]=cells
 for row in all:
  var e:Dictionary=row.get("environment",{})
  var cells:Variant=e.get("basin_cells")
  if not cells is Array or cells.is_empty() or e.get("area")!=cells.size() or e.get("water_medium") not in ["fresh","marine"]:return false
  if not component_keys.has(str(cells[0])) or component_keys[str(cells[0])]!=cells:return false
  if w.key(w.pos(row.cell)) not in cells:return false
  if row.id!="water:pond" and row.id!="water:basin:"+str(cells[0]):return false
  if e.has("legacy_aquatic_habitat") and (e.legacy_aquatic_habitat!=true or e.water_medium!="fresh" or w.map_width!=384 or w.map_height!=288 or w.has_meta("regional_climate")):return false
  if e.water_medium=="marine" and not cells.any(func(k):return w.pos(water[k]).y==w.map_height-1):return false
  for k in cells:
   if not water.has(k) or index.has(k):return false
   index[k]=row.id
  for f in ["frozen","contaminated"]:
   if not e.get(f,{}) is Dictionary or not e.get(f,{}).keys().all(func(k):return k in cells):return false
 return index.size()==water.size() and all.size()==component_keys.size() and rs.has("water:pond")
static func shore_id(w,bank:Vector2i)->String:
 for d in w.DIRS:
  if w.Entities.potable_at(w,bank+d):return id_at(w,bank+d)
 return ""
static func bank_matches(w,r:Dictionary,bank:Vector2i)->bool:
 return w.DIRS.any(func(d):return w.Entities.potable_at(w,bank+d) and id_at(w,bank+d)==r.id)


## One-time conserved conversion of the old, already occupied anchor.
## Historical receipts continue to name the original shared water owner.
## Capacity, stock, cumulative goods and interactions are apportioned
## deterministically; cell-local ice/pollution stay at their actual cells.
static func upgrade_anchor(w)->bool:
 if not w.expanded_formal_kanto or w.map_width!=384 or w.map_height!=288 or w.has_meta("regional_climate"):return true
 if w.totals.get("regional_water_v2",false):return true
 var original:Dictionary=w.resources.get("water:pond",{})
 if original.is_empty() or not original.get("environment") is Dictionary or not original.occupants.is_empty():return false
 var groups:=components(w,w.water_cells)
 var total:int=w.water_cells.size();var old_key:String=w.key(w.pos(original.cell))
 if total<=0 or original.capacity!=total*10 or not w.water_cells.has(old_key):return false
 var apportioned:Dictionary={};var index:Dictionary={};var prefix:=0
 for cells in groups:
  var anchor:String=old_key if old_key in cells else cells[0]
  var rid:="water:pond" if old_key in cells else "water:basin:"+anchor
  var row:Dictionary=original.duplicate(true)
  row.id=rid;row.cell=w.water_cells[anchor].duplicate();row.environment.area=cells.size()
  row.environment.basin_cells=cells;row.environment.water_medium="fresh"
  # The original map admitted marine species in fresh water. Retain its
  # historical habitat compatibility instead of killing/relocating founders.
  row.environment.legacy_aquatic_habitat=true
  row.capacity=cells.size()*10
  row.stock=share(int(original.stock),prefix,cells.size(),total)
  for field in ["interactions","pollinated"]:
   if original.has(field):row[field]=share(int(original[field]),prefix,cells.size(),total)
  row.environment.pollen_seen=mini(int(row.pollinated),share(int(original.environment.pollen_seen),prefix,cells.size(),total))
  for good in original.environment.products:
   row.environment.products[good]=share(int(original.environment.products[good]),prefix,cells.size(),total)
  for field in ["frozen","contaminated"]:
   row.environment.erase(field)
   for k in original.environment.get(field,{}):
    if k in cells:
     if not row.environment.has(field):row.environment[field]={}
     row.environment[field][k]=original.environment[field][k]
  for k in cells:index[k]=rid
  apportioned[rid]=row;prefix+=cells.size()
 if prefix!=total or not apportioned.has("water:pond"):return false
 # Read only validation before changing live ownership.
 var combined:Dictionary=w.resources.duplicate()
 combined.erase("water:pond");combined.merge(apportioned,true)
 if not valid(w,combined,w.water_cells,true):return false
 w.resources=combined;w.set_meta("water_basin_index",index)
 for row in w.resources.values():
  if row.kind!="spring":continue
  for d in w.DIRS:
   var k:String=w.key(w.pos(row.cell)+d)
   if index.has(k):row.host=index[k];break
 # Retarget ongoing physical journeys using the original goal/contact,
 # never restart a movement, clear status, change a cell, or rewrite history.
 for a in w.animals.values():
  var target:String=str(a.get("target",""))
  var intent:Dictionary=a.get("space_destination",{})
  var walk:Dictionary=a.get("rt_walk",{});var space:Dictionary=a.get("rt_space",{})
  var journey:Dictionary=walk.get("journey",space.get("journey",{}))
  var goal:Vector2i=w.pos(journey.get("goal",intent.get("goal",space.get("cell",a.cell))))
  if target=="water:pond":
   var rid:=owner_near(w,a,goal,index)
   if rid!="":
    a.target=rid
    if intent.get("resource")=="water:pond":intent.resource=rid
    if journey.get("resource")=="water:pond":journey.resource=rid
    for job in [walk,space]:
     if job.get("resource")=="water:pond":job.resource=rid
 w.totals.regional_water_v2=true
 w._rebuild_geometry()
 return true
static func share(amount:int,prefix:int,count:int,total:int)->int:
 return int((amount*(prefix+count))/total)-int((amount*prefix)/total)
static func owner_near(w,a:Dictionary,p:Vector2i,index:Dictionary)->String:
 if index.has(w.key(p)):return str(index[w.key(p)])
 if not a.get("is_egg",false):
  var site:Dictionary=w.Motor.Contact.water_site(w,a,p,w.water_cells)
  if not site.is_empty():return str(site.water_id)
 for d in w.DIRS:
  if index.has(w.key(p+d)):return str(index[w.key(p+d)])
 return "water:pond"
# Local topology cache: a bank belongs to its adjacent basin(s), not all
# water entities in the entire map. Potability and stock remain live.
static func bank_owners(w,bank:Vector2i)->Array:
 var out:Array=[]
 for d in w.DIRS:
  var p:Vector2i=bank+d
  if not w.water_cells.has(w.key(p)):continue
  var id:=id_at(w,p)
  if id!="" and id not in out:out.append(id)
 return out

## Same existing source/sink counters; no additional stock or baseline ledger.
## Regional capacity is fixed by native terrain (10 units per water cell).
## Springs are separate producers; only transferred flow counts as growth.
static func conserved(w,rs:Dictionary,actors:Dictionary,caves:Dictionary,totals:Dictionary,water:Dictionary)->bool:
 if not totals.get("regional_water_v2",false):return true
 var stock:=0
 for r in rows(w,rs):
  if not w.Combat.integral(r.stock) or r.stock<0 or r.stock>r.capacity:return false
  stock+=int(r.stock)
 for a in actors.values():
  for f in ["bird_carry","cave_food"]:
   var pack:Dictionary=a.get(f,{})
   if pack.get("kind")!="water":continue
   if not w.Combat.integral(pack.get("amount")) or pack.amount<0:return false
   stock+=int(pack.amount)
 for cave in caves.values():
  for pack in cave.get("cache",[]):
   if pack.get("kind")!="water":continue
   if not w.Combat.integral(pack.get("amount")) or pack.amount<0:return false
   stock+=int(pack.amount)
 var expected:=water.size()*10
 for k in ["water_growth","water_drunk","soil_water_draw","bird_water_lost","cave_water_lost"]:
  var n:Variant=totals.get(k,0)
  if not w.Combat.integral(n) or n<0:return false
  expected+=int(n) if k=="water_growth" else -int(n)
 return stock==expected
