extends RefCounted
## Virgin-map public works. The native height field, resource ledger and
## GroundGrid own every physical crossing. No additional simulation clock.
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const VERSION="kanto_transport_v1"
const BRIDGE="ECO_BUILD_PUBLIC_BRIDGE"
const BUILDER="trainer:public_works"
static func reserved(w,p:Vector2i)->bool:
 return w.get_meta("planned_road_index",{}).has(p)
static func exits(id:String)->Array:
 var out:Array=[]
 for n in Atlas.Layout.ROUTES:
  if int(n) in [19,20,21]:continue
  var chain:Array=Atlas.Layout.ROUTES[n]
  for i in range(1,chain.size()):
   if chain[i-1]==id and not chain[i] in out:out.append(chain[i])
   if chain[i]==id and not chain[i-1] in out:out.append(chain[i-1])
 # Districts share one public road network. These connectors are
 # geographic links, not per-city construction algorithms.
 var site:=Atlas.Layout.site_at(Atlas.point(id))
 if site!="" and site!="seafoam":
  var spec:Dictionary=Atlas.Layout.SITES[site]
  if spec.kind in ["settlement","facility","cave","dungeon","wilderness"]:
   for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
    var peer:=Atlas.neighbor(id,d)
    if Atlas.PlanGeo.enabled(peer) and peer in spec.cells and not peer in out:out.append(peer)
 for pair in [["1,1","2,1"],["2,2","3,2"],["3,2","4,2"],["4,2","5,2"],["5,2","6,2"],["4,2","4,3"],["4,3","4,4"],["4,4","4,5"],["6,2","7,2"],["7,2","7,3"],["7,2","8,2"],["7,6","7,7"],["7,7","7,8"]]:
  if id==pair[0] and not pair[1] in out:out.append(pair[1])
  if id==pair[1] and not pair[0] in out:out.append(pair[0])
 out.sort();return out
static func edge(w,d:Vector2i)->Vector2i:
 var length:int=w.map_height if d.x!=0 else w.map_width
 var mid:=roundi(float(length-1)*0.5)
 for offset in range(length):
  for sign_ in [1,-1]:
   var i:=mid+offset*int(sign_)
   if i<0 or i>=length:continue
   var p:=Vector2i(0 if d.x<0 else w.map_width-1,i) if d.x!=0 else Vector2i(i,0 if d.y<0 else w.map_height-1)
   if not w.water_cells.has(w.key(p)):return p
 return Vector2i(-1,-1)
static func install(w)->void:
 if not w.totals.get(Atlas.PlanGeo.VERSION,false) or w.totals.has(VERSION):return
 var id:String=w.get_meta("region_id")
 var peers:=exits(id)
 if peers.is_empty():w.totals[VERSION]=[];w.set_meta("planned_road_index",{});return
 var H=w.Entities.Heightfield
 var B=w.Entities.Buildings
 var original:Dictionary=w.get_meta("planned_road_index",{})
 var cached:Dictionary=w.get_meta("surface_height_cache")
 var sea:Dictionary={}
 for i:int in cached.get("sea_cells",[]):sea[i]=true
 var grid:AStarGrid2D=H.GroundGrid.new()
 grid.region=Rect2i(0,0,w.map_width,w.map_height)
 grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;grid.update()
 grid.stride=w.map_width;grid.heights=H.grid(w)
 var endpoints:Dictionary={};var road:Dictionary={};var crossings:Dictionary={}
 for y in range(w.map_height):
  for x in range(w.map_width):
   var p:=Vector2i(x,y)
   if sea.has(y*w.map_width+x) or w.Caves.near_portal(w,p,2):
    grid.set_point_solid(p);continue
   if w.water_cells.has(w.key(p)):grid.set_point_weight_scale(p,12.0)
   elif original.has(p):grid.set_point_weight_scale(p,1.0)
   else:grid.set_point_weight_scale(p,2.0)
 for peer in peers:
  var p:=edge(w,Atlas.point(peer)-Atlas.point(id))
  if p.x>=0 and not grid.is_point_solid(p):endpoints[peer]=p
 var hub:=Vector2i(-1,-1);var best:=INF
 var mid:=Vector2i(w.map_width/2,w.map_height/2)
 for y in range(w.map_height):
  for x in range(w.map_width):
   var p:=Vector2i(x,y)
   if grid.is_point_solid(p) or w.water_cells.has(w.key(p)):continue
   var score:=p.distance_squared_to(mid)
   if score<best:best=score;hub=p
 var missing:Array=[]
 for peer in peers:
  if not endpoints.has(peer) or hub.x<0:missing.append(peer);continue
  var path:=grid.get_id_path(endpoints[peer],hub)
  if path.is_empty() or not H.path_allowed(w,path):missing.append(peer);continue
  var run:=0;var longest:=0
  for p in path:
   run=run+1 if w.water_cells.has(w.key(p)) else 0
   longest=maxi(longest,run)
  if longest>24:missing.append(peer);continue
  for p in path:
   road[p]=true
   if w.water_cells.has(w.key(p)):crossings[p]=true
 # Expand the road shoulder only on dry, locally walkable ground.
 for p in road.keys():
  for d in w.DIRS:
   var q:Vector2i=p+d
   if not w.inside(q) or grid.is_point_solid(q) or w.water_cells.has(w.key(q)) or not H.edge_allowed(w,p,q):continue
   road[q]=true
 # Bridges are actual native building rows, not water deletion or a
 # different collision owner. Generated before producers/animals.
 for p in crossings:
  var key:String=B.placement_id(w,p,BRIDGE)
  w.add_resource(key,"structure",p,1)
  w.resources[key].erase("environment")
  w.resources[key].building={"type":BRIDGE,"hp":int(B.TYPES[BRIDGE].hp),"open":false,"fuel_until":0,"storage":{},"builder":BUILDER}
 var indices:Array=[]
 for p in road:indices.append(p.y*w.map_width+p.x)
 indices.sort()
 w.totals[VERSION]=indices
 w.set_meta("planned_road_index",road)
 w.set_meta("planned_transport_missing",missing)
 if not crossings.is_empty():w._rebuild_geometry()
