extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const G=A.PlanGeo
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const Gen=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
const T=preload("res://runtime/ecology/ecology_terrain.gd")
func _initialize():call_deferred("run")
func run():
 var args:=OS.get_cmdline_user_args()
 var batch:int=int(args[0]) if args.size()>0 else 0
 var count:int=int(args[1]) if args.size()>1 else 1
 var bad:=0;var n:=0
 for y in range(10):
  for x in range(9):
   var id:=A.key(Vector2i(x,y))
   if not G.enabled(id) or (y*9+x)%count!=batch:continue
   var begin:=Time.get_ticks_msec()
   var errors:Array=[];var warnings:Array=[]
   var w=S.create(id,0,0)
   if w==null:
    print("REGION_RESULT ",JSON.stringify({"id":id,"errors":["create"],"ms":Time.get_ticks_msec()-begin}));bad+=1;n+=1;continue
   var h:=H.grid(w)
   var cache:Dictionary=w.get_meta("surface_height_cache")
   var road:Dictionary=w.get_meta("planned_road_index",{})
   var info:=Gen.report(w)
   if not w.totals.get(G.VERSION,false):errors.append("version")
   if not w.Entities.Basins.valid(w,w.resources,w.water_cells,true):errors.append("basin topology")
   if not w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells):errors.append("water conservation")
   if not w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil):errors.append("resources")
   if not Array(cache.get("river_cells",[])).all(func(i):return w.water_cells.has(w.key(Vector2i(i%w.map_width,int(i/w.map_width))))):errors.append("river mask")
   if w.animals.values().any(func(a):return a.species_id=="HUMAN"):errors.append("unexpected human")
   var peak:=0
   for v in h:peak=maxi(peak,v)
   var blocked:=0;var cliffs:=0
   for p in road:
    if not w.walkable(p):blocked+=1
    if w.DIRS.any(func(d):return road.has(p+d) and absi(H.height(w,p)-H.height(w,p+d))>H.MAX_WALK_RISE):cliffs+=1
   if blocked>0:warnings.append("road obstructions")
   if cliffs>0:warnings.append("road steepness")
   var edges:Dictionary={}
   for d in w.DIRS:
    var peer:=A.neighbor(id,d);var vals:Array=[];var free:=0;var wet:=0
    for i in range(w.map_height if d.x!=0 else w.map_width):
     var p:=Vector2i(0 if d.x<0 else w.map_width-1,i) if d.x!=0 else Vector2i(i,0 if d.y<0 else w.map_height-1)
     var water:bool=w.water_cells.has(w.key(p))
     vals.append([H.height(w,p),int(water)])
     if w.walkable(p) and w.walkable(p-d) and absi(H.height(w,p)-H.height(w,p-d))<=H.MAX_WALK_RISE:free+=1
     if water and w.water_cells.has(w.key(p-d)):wet+=1
    edges[peer]={"hash":JSON.stringify(vals).sha256_text(),"land":free,"water":wet}
   var snap:Dictionary=w.snapshot()
   var r=S.restore_native(id,snap)
   if r==null:errors.append("native restore")
   elif H.grid(r)!=h or r.water_cells!=w.water_cells or r.animals.size()!=w.animals.size():errors.append("restore mismatch")
   print("REGION_RESULT ",JSON.stringify({"id":id,"biome":w.get_meta("regional_climate").biome,"actors":w.animals.size(),"peak":peak,"water":info.water_media,"roads":road.size(),"blocked":blocked,"cliffs":cliffs,"edges":edges,"errors":errors,"warnings":warnings,"ms":Time.get_ticks_msec()-begin}))
   bad+=int(not errors.is_empty());n+=1
   r=null;w=null;snap.clear()
   await process_frame
 print("BATCH_RESULT ",JSON.stringify({"batch":batch,"regions":n,"failed":bad}))
 quit(0 if bad==0 else 1)
