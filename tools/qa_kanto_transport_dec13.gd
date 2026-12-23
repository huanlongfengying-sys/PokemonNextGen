extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const T=preload("res://runtime/ecology/ecology_kanto_transport.gd")
func _initialize():call_deferred("run")
func run():
 var args:=OS.get_cmdline_user_args()
 var batch:=int(args[0]) if args.size()>0 else 0
 var count:=int(args[1]) if args.size()>1 else 1
 var failed:=0;var checked:=0
 for y in range(10):
  for x in range(9):
   var id:=A.key(Vector2i(x,y))
   if not A.PlanGeo.enabled(id) or (y*9+x)%count!=batch:continue
   var start:=Time.get_ticks_msec()
   var w=S.create(id,0,0)
   var bad:Array=[]
   if w==null or not w.initialized:
    failed+=1;checked+=1;print("TRANSPORT_ROW ",JSON.stringify({"id":id,"errors":["create"]}));continue
   var H=w.Entities.Heightfield;var B=w.Entities.Buildings
   H.base_grid(w)
   var roads:Dictionary=w.get_meta("planned_road_index",{})
   var bridge:=0;var blocked:=0
   for p in roads:
    if not w.walkable(p):blocked+=1
    if B.type_of(B.layer_at(w,p,1))==T.BRIDGE:bridge+=1
   if blocked>0:bad.append("blocked roads")
   if not w.totals.has(T.VERSION):bad.append("version")
   var peers:=T.exits(id);var endpoints:Dictionary={};var missing:Array=[]
   for peer in peers:
    var p:=T.edge(w,A.point(peer)-A.point(id))
    if roads.has(p) and w.walkable(p):endpoints[peer]=p
    else:missing.append(peer)
   if not missing.is_empty():bad.append("missing exits")
   var seen:Dictionary={}
   if not endpoints.is_empty():
    var queue:Array=[endpoints.values()[0]]
    seen[queue[0]]=true
    var i:=0
    while i<queue.size():
     var p:Vector2i=queue[i];i+=1
     for d in w.DIRS:
      var q:Vector2i=p+d
      if roads.has(q) and not seen.has(q) and w.walkable(q) and H.edge_allowed(w,p,q):seen[q]=true;queue.append(q)
   if endpoints.values().any(func(p):return not seen.has(p)):bad.append("disconnected exits")
   if not w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells):bad.append("water conservation")
   var snap:Dictionary=w.snapshot()
   var restored=S.restore_native(id,snap)
   if restored==null:bad.append("reload")
   else:
    H.base_grid(restored)
    if restored.get_meta("planned_road_index",{})!=roads or restored.water_cells!=w.water_cells:bad.append("restored network")
   var ends:Dictionary={}
   for peer in endpoints:ends[peer]=w.xy(endpoints[peer])
   print("TRANSPORT_ROW ",JSON.stringify({"id":id,"roads":roads.size(),"bridge":bridge,"blocked":blocked,"missing":missing,"ends":ends,"errors":bad,"ms":Time.get_ticks_msec()-start}))
   failed+=int(not bad.is_empty());checked+=1
   restored=null;w=null;snap.clear()
   await process_frame
 print("TRANSPORT_BATCH ",JSON.stringify({"batch":batch,"checked":checked,"failed":failed}))
 quit(0 if failed==0 else 1)
