extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const U=preload("res://runtime/ecology/ecology_kanto_urban.gd")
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
   var site:String=A.Layout.site_at(A.point(id))
   var spec:Dictionary=A.Layout.SITES[site]
   if spec.kind not in ["settlement","facility"] and A.Layout.markers(A.point(id)).is_empty():continue
   var w=S.create(id,0,0)
   var errors:Array=[]
   if w==null:
    print("URBAN_ROW ",JSON.stringify({"id":id,"errors":["create"]}));failed+=1;checked+=1;continue
   var B=w.Entities.Buildings
   var rooms:Array=w.totals.get(U.VERSION,[])
   var marks:Dictionary=w.totals.get("kanto_landmarks_v1",{})
   var pieces:=0;var powered:=0;var room_count:=0;var services:Dictionary={};var styles:Dictionary={};var roof_tiles:=0;var pitched:=0;var max_area:=0;var landmark_areas:Dictionary={}
   var demands:=preload("res://runtime/ecology/ecology_kanto_services.gd").local(id)
   var actual:Array=rooms.map(func(row):return [row.use,row.landmark])
   var expected:Array=demands.map(func(row):return [row.use,row.landmark])
   if actual!=expected:errors.append("unfulfilled site plan "+str(expected)+" actual "+str(actual))
   var road_index:Dictionary=w.get_meta("planned_road_index",{})
   var landscape:Dictionary=w.totals.get("kanto_landscape_v1",{})
   var landscape_counts:Dictionary={}
   for group in ["lamps","gardens","power","fountains","facades","cables"]:
    for rid in landscape.get(group,[]):
     var rec:Dictionary=w.resources.get(rid,{})
     if rec.is_empty():errors.append("missing landscape resource");continue
     var p:Vector2i=w.pos(rec.cell);var typ:String=B.type_of(rec)
     landscape_counts[typ]=int(landscape_counts.get(typ,0))+1
     if (road_index.has(p) and group!="cables") or not B.valid(w,rec,w.minute) or B.texture(B.art(rec,w.minute))==null:errors.append("invalid landscape")
     if group in ["lamps","fountains","facades","cables"]:
      var component:Dictionary=B.connected(w,rec,B.power_connected)
      if not component.keys().any(func(id):return B.power_role(w.resources[id])=="source") or not component.keys().any(func(id):return B.power_role(w.resources[id])=="battery"):errors.append("unpowered landscape topology")
   if not rooms.is_empty() and landscape.get("lamps",[]).is_empty():errors.append("missing district lighting")
   var road_block:=0
   for p in road_index:
    if not w.walkable(p):road_block+=1
   if road_block:errors.append("road obstruction")
   var T=preload("res://runtime/ecology/ecology_kanto_transport.gd")
   var exits:=T.exits(id)
   var road_reach:Dictionary={}
   if not rooms.is_empty() and not exits.is_empty():
    var start:Vector2i=T.edge(w,A.point(exits[0])-A.point(id))
    var q:Array=[start];road_reach[start]=true;var head:=0
    while head<q.size():
     var at:Vector2i=q[head];head+=1
     for d in w.DIRS:
      var peer:Vector2i=at+d
      if road_index.has(peer) and not road_reach.has(peer) and w.walkable(peer) and w.Entities.Heightfield.edge_allowed(w,at,peer):road_reach[peer]=true;q.append(peer)
    for peer in exits:
     var at:Vector2i=T.edge(w,A.point(peer)-A.point(id))
     if not road_reach.has(at):errors.append("disconnected public road")
    for room in rooms:
     if not road_reach.has(w.pos(room.front)):errors.append("facility disconnected from public road")

   for row in rooms:
    var r:=Rect2i(row.rect[0],row.rect[1],row.rect[2],row.rect[3])
    max_area=maxi(max_area,r.get_area());styles[row.get("style","")]=true
    if row.landmark!="":landmark_areas[row.landmark]=r.get_area()
    var door:Vector2i=w.pos(row.door);var entry:Vector2i=w.pos(row.entry);var front:Vector2i=w.pos(row.front)
    var gate:Dictionary=B.layer_at(w,door,2)
    if not B.gate(B.type_of(gate)):errors.append("door")
    if not w.walkable(front) or not w.walkable(entry):errors.append("road approach")
    var walk:=0
    for yy in range(r.position.y,r.end.y):
     for xx in range(r.position.x,r.end.x):
      var p:=Vector2i(xx,yy)
      if w.water_cells.has(w.key(p)):errors.append("flooded room")
      var rt:Dictionary=B.layer_at(w,p,0)
      if rt.is_empty():errors.append("missing eave")
      else:
       roof_tiles+=1
       var rise:Array=rt.building.get("roof_rise",[0,0,0,0])
       if rise.any(func(n):return n>0):pitched+=1
       if not B.valid(w,rt,w.minute) or B.texture(B.art(rt,w.minute))==null:errors.append("roof finish")
       for d in [Vector2i.RIGHT,Vector2i.DOWN]:
        var peer:Vector2i=p+d
        if not r.has_point(peer):continue
        var other:Dictionary=B.layer_at(w,peer,0)
        if other.is_empty():continue
        var next_rise:Array=other.building.get("roof_rise",[0,0,0,0])
        if (d.x!=0 and (rise[1]!=next_rise[0] or rise[2]!=next_rise[3])) or (d.y!=0 and (rise[3]!=next_rise[0] or rise[2]!=next_rise[1])):errors.append("roof seam")
      if not B.layer_at(w,p,1).is_empty():pieces+=1
      else:errors.append("missing floor")
      if r.grow(-1).has_point(p):
       if not B.roof_supported(w,p) or B.layer_at(w,p,0).is_empty():errors.append("unsupported roof")
       if w.walkable(p):walk+=1
    if walk<maxi(7,ceili(float(r.grow(-1).get_area())*0.45)):errors.append("cramped room")
    if r.get_area()>81:errors.append("oversized building")
    for name in U.TYPES[row.use].items:
     var t:String="ECO_BUILD_"+name
     if B.TYPES.has(t) and row.devices.count(t)<U.TYPES[row.use].items.count(name):errors.append("missing equipment "+t)
    # Verify each solid device can actually be reached from the entrance.
    var inside:Vector2i=door+entry-front
    var reachable:Dictionary={inside:true};var queue:Array=[inside];var qi:=0
    while qi<queue.size():
     var at:Vector2i=queue[qi];qi+=1
     for d in w.DIRS:
      var peer:Vector2i=at+d
      if r.grow(-1).has_point(peer) and not reachable.has(peer) and w.walkable(peer):reachable[peer]=true;queue.append(peer)
    if reachable.size()!=walk:errors.append("disconnected aisle")
    for yy in range(r.position.y+1,r.end.y-1):
     for xx in range(r.position.x+1,r.end.x-1):
      var q:=Vector2i(xx,yy);var device:Dictionary=B.layer_at(w,q,2)
      if not device.is_empty() and not reachable.has(q) and not w.DIRS.any(func(d):return reachable.has(q+d)):errors.append("inaccessible device")
    if not B.rooms(w).has(r.get_center()):errors.append("unsealed room")
    else:room_count+=1
    for t in row.devices:services[t]=int(services.get(t,0))+1
    if U.TYPES[row.use].get("power",false):
     var start:Dictionary={}
     for yy in range(r.position.y,r.end.y):
      for xx in range(r.position.x,r.end.x):
       var p:=Vector2i(xx,yy)
       var e:Dictionary=B.layer_at(w,p,2)
       if B.type_of(e)=="ECO_BUILD_SOLAR_PANEL":start=e
     if start.is_empty():errors.append("missing power")
     else:
      var nodes:Dictionary=B.connected(w,start,B.power_connected)
      if nodes.size()<2:errors.append("unconnected power")
      else:powered+=1
   for mark in A.Layout.markers(A.point(id)):
    if U.LANDMARK_USES.has(mark) and not rooms.any(func(row):return row.landmark==mark):errors.append("missing building landmark "+mark)
    if mark in U.NATURAL_MARKS and mark not in ["safari","viridian_forest"]:
     if not marks.has(mark) or not w.caves.has(marks[mark].cave):errors.append("missing native cave "+mark)
   var snap:Dictionary=w.snapshot()
   var restored=S.restore_native(id,snap)
   if restored==null:errors.append("reload")
   elif restored.totals.get(U.VERSION,[])!=rooms:errors.append("urban metadata changed")
   print("URBAN_ROW ",JSON.stringify({"id":id,"rooms":rooms.size(),"enclosed":room_count,"floor":pieces,"powered":powered,"services":services,"styles":styles.keys(),"roof_tiles":roof_tiles,"pitched":pitched,"max_area":max_area,"landmark_areas":landmark_areas,"uses":rooms.map(func(row):return row.use),"plots":w.totals.get("kanto_parcels_v1",[]).size(),"road_block":road_block,"landscape":landscape_counts,"landmarks":rooms.filter(func(row):return row.landmark!="").map(func(row):return row.landmark),"caves":marks,"errors":errors}))
   failed+=int(not errors.is_empty());checked+=1
   restored=null;w=null;snap.clear()
   await process_frame
 print("URBAN_BATCH ",JSON.stringify({"batch":batch,"regions":checked,"failed":failed}))
 quit(0 if failed==0 else 1)
