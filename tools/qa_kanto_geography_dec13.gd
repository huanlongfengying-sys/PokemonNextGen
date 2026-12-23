extends SceneTree
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const G=A.PlanGeo
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Gen=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
var checks:=0
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String):
 checks+=1
 if not ok:fails.append(msg);print("FAIL ",msg)
func run():
 var detail:=A.noise(A.SEED+9923,2.6)
 var seams:=0;var river_seams:=0;var road_seams:=0;var ocean_seams:=0
 for y in range(10):
  for x in range(9):
   var id:=A.key(Vector2i(x,y))
   if not G.enabled(id):continue
   var spec:=A.tile(id,A.SEED,true,true)
   ck(spec.get(G.VERSION,false) and spec.biome==A.planned_location(id).planned_biome,"planned ecology "+id)
   var r:=G.segments(id,true);var roads:=G.segments(id,false)
   for d in [Vector2i.RIGHT,Vector2i.DOWN]:
    var peer:=A.neighbor(id,d)
    if not G.enabled(peer):continue
    var rr:=G.segments(peer,true);var rd:=G.segments(peer,false)
    var valid:=true
    for i in range(145):
     var q:=Vector2(x,y)+Vector2(d)*0.5+Vector2(d.y,d.x)*(float(i)/144.0-0.5)
     var a:=G.sample(q,detail.get_noise_2dv(q),r,roads)
     var b:=G.sample(q,detail.get_noise_2dv(q),rr,rd)
     valid=valid and a.is_equal_approx(b)
     river_seams+=int(a.z==2.0 and b.z==2.0 and a.y==0.0)
     road_seams+=int(a.z==1.0 and b.z==1.0)
     ocean_seams+=int(a.y==1.0 and b.y==1.0)
    ck(valid,"shared field "+id+" to "+peer);seams+=1
 for chain in G.RIVERS:
  for i in range(1,chain.size()):
   var a:Array=chain[i-1];var b:Array=chain[i]
   ck(a[2]>=b[2] and absi(a[0]-b[0])+absi(a[1]-b[1])==1,"downhill connected watershed "+str(a)+" to "+str(b))
 ck(river_seams>0 and road_seams>0 and ocean_seams>0,"land water and corridors share borders")
 print("SEAMS ",seams," river samples ",river_seams," roads ",road_seams," marine ",ocean_seams)
 var wanted:=OS.get_cmdline_user_args()
 if wanted.is_empty():wanted=["5,0","7,3","7,4","7,9","0,8"]
 var previous:Dictionary={};var falls:=0;var road_tiles:=0
 for id in wanted:
  var w=S.create(id,0,0)
  ck(w!=null and w.initialized,"native founder region "+id)
  if w==null or not w.initialized:continue
  var spec:Dictionary=w.get_meta("regional_climate")
  var heights:=H.grid(w)
  var cached:Dictionary=w.get_meta("surface_height_cache")
  ck(w.totals.get(G.VERSION,false),"stored generator version "+id)
  ck(Array(cached.get("river_cells",[])).all(func(i):return w.water_cells.has(w.key(Vector2i(i%w.map_width,int(i/w.map_width))))),"physical river mask "+id)
  ck(w.Entities.Basins.valid(w,w.resources,w.water_cells,true) and w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"canonical water ownership "+id)
  ck(w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil),"native resources "+id)
  var stats:=Gen.report(w)
  var T=preload("res://runtime/ecology/ecology_terrain.gd")
  for i in cached.get("river_cells",[]):
   var p:=Vector2i(i%w.map_width,int(i/w.map_width))
   if T.fall_direction(w,p)!=Vector2i.ZERO:falls+=1
  for p in w.get_meta("planned_road_index",{}):
   if T.ground_spec(w,p,true,true,true,heights)[0]==T.ROAD_SOURCE:road_tiles+=1
  var peak:=0
  for h in heights:peak=maxi(peak,h)
  print("REGION ",id," ",spec.biome," max height ",peak," water ",stats.water_media," actors ",w.animals.size()," trees ",stats.counts.get("tree",0)," river ",cached.get("river_cells",[]).size()," road ",cached.get("road_cells",[]).size())
  var snap:Dictionary=w.snapshot()
  var restored=S.restore_native(id,snap)
  ck(restored!=null,"native reload "+id)
  if restored!=null:ck(H.grid(restored)==heights and restored.water_cells==w.water_cells and restored.animals.size()==w.animals.size(),"same saved terrain and ownership "+id)
  # Record only one edge row for each direction, not another full model.
  var edge:Dictionary={}
  for d in w.DIRS:
   var values:Array=[]
   for i in range(w.map_height if d.x!=0 else w.map_width):
    var p:=Vector2i(0 if d.x<0 else w.map_width-1,i) if d.x!=0 else Vector2i(i,0 if d.y<0 else w.map_height-1)
    values.append([H.height(w,p),w.water_cells.has(w.key(p))])
   edge[d]=values
   var peer:=A.neighbor(id,d)
   if previous.has(peer):ck(previous[peer][-d]==values,"actual native seam "+id+" "+peer)
  previous[id]=edge
  w=null;restored=null
  await process_frame
 ck(falls>0,"native waterfall from upstream height drop")
 ck(road_tiles>0,"native road texture uses shared terrain selector")
 print("NATIVE FALLS ",falls," ROAD TILES ",road_tiles)
 var old=S.model("7,3",true,false)
 old.setup(int(A.tile("7,3").seed));old.next_uid=A.initial_uid("7,3")
 ck(old.initialized and not old.totals.get(G.VERSION,false) and Gen.founders(old,A.tile("7,3")),"original v3 geography fixture")
 if old.initialized and old.totals.get("kanto_founders_installed",false):
  var old_heights:=H.grid(old);var old_water:Dictionary=old.water_cells.duplicate()
  var restored=S.restore_native("7,3",old.snapshot())
  ck(restored!=null and not restored.totals.get(G.VERSION,false) and H.grid(restored)==old_heights and restored.water_cells==old_water,"original v3 save remains unchanged")
 print("KANTO_GEOGRAPHY_RESULT ",JSON.stringify({"checks":checks,"failures":fails}))
 quit(0 if fails.is_empty() else 1)
