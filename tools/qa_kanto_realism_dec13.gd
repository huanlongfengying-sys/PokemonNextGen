extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const T=preload("res://runtime/ecology/ecology_kanto_transport.gd")
const P=preload("res://runtime/ecology/ecology_kanto_parcels.gd")
func _initialize():call_deferred("run")
func run():
 var args:=OS.get_cmdline_user_args()
 var batch:=int(args[0]) if args.size()>0 else 0
 var count:=int(args[1]) if args.size()>1 else 1
 var fail:=0;var checked:=0
 for y in range(10):
  for x in range(9):
   var id:=A.key(Vector2i(x,y))
   if not A.PlanGeo.enabled(id) or (y*9+x)%count!=batch:continue
   var w=S.create(id,0,0)
   var errors:Array=[]
   if w==null:
    print("REALISM_ROW ",JSON.stringify({"id":id,"errors":["create"]}));fail+=1;checked+=1;continue
   var H=w.Entities.Heightfield;var B=w.Entities.Buildings
   var heights:PackedByteArray=H.grid(w)
   var roads:Dictionary=w.get_meta("planned_road_index",{})
   var lots:Array=w.totals.get(P.VERSION,[])
   var spec:Dictionary=A.Layout.SITES[A.Layout.site_at(A.point(id))]
   var land:=0;var sea:=0;var max_height:=0;var bridges:=0;var area:=0
   for v in heights:max_height=maxi(max_height,v)
   land=w.map_width*w.map_height-w.water_cells.size()
   for v in w.get_meta("surface_height_cache").sea_cells:sea+=1
   if not w.totals.get(A.PlanGeo.COAST_REVISION,false):errors.append("coast version")
   var road_block:=0
   for p in roads:
    if not w.walkable(p):road_block+=1
    if B.type_of(B.layer_at(w,p,1))==T.BRIDGE:bridges+=1
   if road_block:errors.append("road obstruction")
   if spec.kind in ["settlement","facility"] and lots.is_empty():errors.append("no usable parcels")
   for lot in lots:
    var r:=P.rect_of(lot);area+=r.get_area()
    var front:Vector2i=w.pos(lot.front);var entry:Vector2i=w.pos(lot.entrance)
    if not roads.has(front) or not r.has_point(entry) or w.distance(front,entry)!=1 or not H.edge_allowed(w,front,entry):errors.append("frontage")
    var ok:=true
    for yy in range(r.position.y,r.end.y):
     for xx in range(r.position.x,r.end.x):
      var p:=Vector2i(xx,yy)
      if w.water_cells.has(w.key(p)) or roads.has(p) or H.height(w,p)!=lot.level or not w.walkable(p) or w.Caves.near_portal(w,p,2):
       if ok:print("PARCEL_FAULT ",id," ",p," wet=",w.water_cells.has(w.key(p))," road=",roads.has(p)," height=",H.height(w,p)," level=",lot.level," resource=",w.resource_at(p)," portal=",w.Caves.near_portal(w,p,2))
       ok=false
    if not ok:errors.append("parcel terrain")
   if area>land*0.25:errors.append("excessive land reserve")
   var edges:Dictionary={}
   for d in w.DIRS:
    var peer:=A.neighbor(id,d);var vals:Array=[];var dry:=0;var wet:=0
    for i in range(w.map_height if d.x!=0 else w.map_width):
     var p:=Vector2i(0 if d.x<0 else w.map_width-1,i) if d.x!=0 else Vector2i(i,0 if d.y<0 else w.map_height-1)
     var water:bool=w.water_cells.has(w.key(p))
     vals.append([H.height(w,p),int(water)])
     if not water:dry+=1
     if w.Entities.Basins.medium(w,p)=="marine" and w.Entities.liquid_at(w,p) and w.Entities.liquid_at(w,p-d):wet+=1
    edges[peer]={"hash":JSON.stringify(vals).sha256_text(),"dry":dry,"marine":wet}
   if not w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells):errors.append("water")
   var snap:Dictionary=w.snapshot()
   var restored=S.restore_native(id,snap)
   if restored==null:errors.append("restore")
   elif restored.totals.get(P.VERSION,[])!=lots or H.grid(restored)!=heights:errors.append("restore changed geography")
   print("REALISM_ROW ",JSON.stringify({"id":id,"site":spec.label,"kind":spec.kind,"land":land,"sea":sea,"max_height":max_height,"lots":lots.size(),"parcel_area":area,"road_block":road_block,"roads":roads.size(),"bridges":bridges,"animals":w.animals.size(),"edges":edges,"errors":errors}))
   fail+=int(not errors.is_empty());checked+=1
   restored=null;w=null;snap.clear()
   await process_frame
 print("REALISM_BATCH ",JSON.stringify({"batch":batch,"regions":checked,"failed":fail}))
 quit(0 if fail==0 else 1)
