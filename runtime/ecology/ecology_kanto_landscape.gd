extends RefCounted
## Compact streetscape. All objects are native structures; no extra clock,
## no placement outside an already reserved plot, no fictional electricity.
const VERSION="kanto_landscape_v1"
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const P=preload("res://runtime/ecology/ecology_kanto_parcels.gd")
static func vacant(w,lot:Rect2i,box:Rect2i,p:Vector2i)->bool:
 var B=w.Entities.Buildings
 return lot.has_point(p) and not box.has_point(p) and not w.water_cells.has(w.key(p)) and not w.get_meta("planned_road_index",{}).has(p) and B.layer_from(w.resources,p,2).is_empty() and B.layer_from(w.resources,p,1).is_empty() and not w.Caves.near_portal(w,p,2)
static func install(w,rows:Array,lots:Array,add:Callable)->void:
 if w.totals.has(VERSION):return
 var site:=A.Layout.site_at(A.point(w.get_meta("region_id","")))
 var cool:=site in ["cerulean","lavender","saffron","vermilion","power","cape"]
 var kind:="ECO_BUILD_STREETLIGHT_COOL" if cool else "ECO_BUILD_STREETLIGHT"
 var result:={"lamps":[],"gardens":[],"power":[],"fountains":[],"facades":[],"cables":[]}
 var fountain_use:String={"cerulean":"医疗","saffron":"西尔佛","celadon":"商场"}.get(site,"")
 var order:=rows.duplicate()
 order.sort_custom(func(a,b):
  var priority=["港口","商场","商业","医疗","研究所","西尔佛","联盟","道馆"]
  var x:int=0 if a.use==fountain_use else priority.find(a.use)+1 if a.use in priority else 20
  var y:int=0 if b.use==fountain_use else priority.find(b.use)+1 if b.use in priority else 20
  return x<y)
 for row in order:
  var entry:Vector2i=w.pos(row.entry)
  var box:=Rect2i(row.rect[0],row.rect[1],row.rect[2],row.rect[3])
  var lot:=Rect2i()
  for item in lots:
   if P.rect_of(item).has_point(entry):lot=P.rect_of(item);break
  if lot.size==Vector2i.ZERO:continue
  var candidates:Array[Vector2i]=[]
  for y in range(lot.position.y,lot.end.y):
   for x in range(lot.position.x,lot.end.x):
    var p:=Vector2i(x,y)
    if vacant(w,lot,box,p):candidates.append(p)
  candidates.sort_custom(func(a,b):return a.distance_squared_to(entry)<b.distance_squared_to(entry))
  # One shared solar circuit per developed regional district, two lamps
  # where a four-cell strip is legal. The batteries start empty.
  if result.lamps.is_empty():
   var done:=false
   for p in candidates:
    if p.distance_to(entry)>5.0:continue
    for d in w.DIRS:
     var q:Vector2i=p+d;var s:Vector2i=q+d;var t:Vector2i=s+d
     if not vacant(w,lot,box,q) or not vacant(w,lot,box,s):continue
     var lamp:String=add.call(w,p,kind)
     var battery:String=add.call(w,q,"ECO_BUILD_BATTERY")
     var solar:String=add.call(w,s,"ECO_BUILD_SOLAR_PANEL")
     if lamp=="" or battery=="" or solar=="":continue
     result.lamps.append(lamp);result.power.append_array([battery,solar])
     if vacant(w,lot,box,t):
      var second:String=add.call(w,t,kind)
      if second!="":result.lamps.append(second)
     done=true;break
    if done:break
  # One small landmark basin in each of three city centres; only a
  # real adjacent electric component is allowed to drive its pump.
  if row.use==fountain_use and result.fountains.is_empty():
   for p in candidates:
    if not vacant(w,lot,box,p):continue
    if not w.DIRS.any(func(d):return w.Entities.Buildings.power_connected(w.Entities.Buildings.layer_from(w.resources,p+d,2))):continue
    var fountain:String=add.call(w,p,"ECO_BUILD_FOUNTAIN")
    if fountain!="":
     w.Entities.soil_at(w,p);result.fountains.append(fountain);break
  var types:Array=["ECO_BUILD_FLOWERBED"]
  if row.use!="住宅":types.append("ECO_BUILD_GARDEN_BENCH")
  if row.landmark=="pokemon_tower":types.append("ECO_BUILD_MEMORIAL")
  for type in types:
   for p in candidates:
    if not vacant(w,lot,box,p):continue
    var id:String=add.call(w,p,type)
    if id!="":result.gardens.append(id);break
 # Second pass sees every existing circuit; no new solar panel is needed.
 for row in order:
  if row.use=="住宅":continue
  connect_facade(w,row,result,add)
 w.totals[VERSION]=result
## Bounded native topology extension. Never tunnel under water or buildings,
## and do not reserve another parcel. The existing hourly ledger is the owner.
static func cable_route(w,start:Vector2i)->Dictionary:
 var B=w.Entities.Buildings
 var H=w.Entities.Heightfield
 var q:Array=[start];var prev:Dictionary={start:start};var cost:Dictionary={start:0};var i:=0
 while i<q.size():
  var p:Vector2i=q[i];i+=1
  for d in w.DIRS:
   var at:Vector2i=p+d
   if not w.inside(at) or prev.has(at) or w.water_cells.has(w.key(at)) or not H.edge_allowed(w,p,at):continue
   var row:Dictionary=B.layer_from(w.resources,at,2)
   if B.power_connected(row):
    var path:Array=[]
    var current:=p
    while current!=start:path.push_front(current);current=prev[current]
    return {"path":path,"endpoint":row.id}
   if int(cost[p])>=18 or not row.is_empty() or w.Caves.near_portal(w,at,2):continue
   # Empty ground or existing paving only; preserve all natural objects.
   var raw:Dictionary=w.resources.get(w.resource_at(at),{})
   if not raw.is_empty() and not B.is_building(raw):continue
   prev[at]=p;cost[at]=int(cost[p])+1;q.append(at)
 return {}
static func connect_facade(w,row:Dictionary,result:Dictionary,add:Callable)->void:
 var B=w.Entities.Buildings
 var door:Vector2i=w.pos(row.door);var entry:Vector2i=w.pos(row.entry);var front:Vector2i=w.pos(row.front)
 var d:=entry-front;var axis:=Vector2i(-d.y,d.x)
 var box:=Rect2i(row.rect[0],row.rect[1],row.rect[2],row.rect[3])
 var lamp_type:="ECO_BUILD_PORT_BEACON" if row.use=="港口" else "ECO_BUILD_ENTRY_LAMP"
 var targets:Array=[]
 for p in [door-d+axis,door-d-axis,entry+axis,entry-axis]:
  if w.inside(p) and not box.has_point(p) and not w.water_cells.has(w.key(p)) and not w.get_meta("planned_road_index",{}).has(p) and B.layer_from(w.resources,p,2).is_empty():
   targets.append(p)
 var best:Dictionary={};var target:=Vector2i(-1,-1)
 for p in targets:
  var route:=cable_route(w,p)
  if not route.is_empty() and (best.is_empty() or route.path.size()<best.path.size()):best=route;target=p
 if not best.is_empty():
  var id:String=add.call(w,target,lamp_type)
  if id!="":
   result.facades.append(id);lay_cable(w,best.path,result,add)
 if row.use not in ["商业","商场"]:return
 # A real window remains a load-bearing, solid, daylight-transmitting
 # structure. Its existing finish is preserved; no separate wall overlay.
 best={};target=Vector2i(-1,-1)
 for p in [door+axis,door-axis,door+axis*2,door-axis*2,door+axis*3,door-axis*3]:
  var old:Dictionary=B.layer_from(w.resources,p,2)
  if B.type_of(old)!="ECO_BUILD_WINDOW":continue
  var route:=cable_route(w,p)
  if not route.is_empty() and (best.is_empty() or route.path.size()<best.path.size()):best=route;target=p
 if best.is_empty():return
 var window:Dictionary=B.layer_from(w.resources,target,2)
 window.building.type="ECO_BUILD_LIT_WINDOW"
 window.building.power_at=w.minute;window.building.powered_until=0
 result.facades.append(window.id);lay_cable(w,best.path,result,add)
static func lay_cable(w,path:Array,result:Dictionary,add:Callable)->void:
 for p in path:
  var id:String=add.call(w,p,"ECO_BUILD_BURIED_CABLE")
  if id!="":result.cables.append(id)
