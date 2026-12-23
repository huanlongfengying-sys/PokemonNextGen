extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_surface_flow.gd")
func _initialize():call_deferred("run")
func route_refresh_proof():
 var w:=S.create_at_epoch("7,5",0)
 if w==null:quit(2);return
 var actor:Dictionary={}
 for a in w.animals.values():
  if not w.Motor.ordinary_space(w,a) or not w.Motor.ground_actor(a) or w.Profiles.flies(a) or w.Profiles.aquatic_resident(a) or a.attached!="":continue
  var p:=w.pos(a.cell)
  for r in w.resources.values():
   if r.kind!="tree" or r.stock<=0 or w.distance(p,w.pos(r.cell))>12 or w.distance(p,w.pos(r.cell))<4:continue
   for d in w.DIRS:
    var goal:=w.pos(r.cell)+d
    if not w.walkable(goal):continue
    w.approach(a,{"id":r.id,"goal":goal,"strict_route":true},"crawl")
    if w.journey_paths.has(a.uid) and a.has("rt_walk") and a.rt_walk.has("journey"):actor=a;break
    if a.has("rt_walk") or a.has("rt_space"):break
   if not actor.is_empty() or a.has("rt_walk") or a.has("rt_space"):break
  if not actor.is_empty():break
 if actor.is_empty():print("ROUTE_REFRESH_NO_FIXTURE");quit(1);return
 var path:Dictionary=w.journey_paths[actor.uid]
 var changed:=false
 if "--structure-route-proof" in OS.get_cmdline_user_args():
  var B=w.Entities.Buildings;var owner:String=w.Trainer.PLAYER
  w.Trainer.register(w,owner,10)
  var bag=w.Trainer.bag(w,owner);bag.add("ECO_BUILD_WALL",1);w.trainers[owner].bag=bag.snapshot()
  var needs:=preload("res://runtime/ecology/ecology_player_survival.gd").fresh()
  for y in range(3,w.map_height-3):
   for x in range(3,w.map_width-3):
    var p:=Vector2i(x,y);var at:=p+Vector2i.DOWN
    if p in path.points or w.distance(p,w.pos(actor.cell))<8 or not w.walkable(at) or not B.safe_cell(w,p,"ECO_BUILD_WALL"):continue
    var count:int=w.structure_geometry_transactions
    if B.place(w,needs,"ECO_BUILD_WALL",p,at):changed=w.structure_geometry_transactions==count+1;break
   if changed:break
 else:
  for r in w.resources.values():
   var p:=w.pos(r.cell)
   if r.kind!="tree" or w.resource_at(p)!=r.id or r.id==path.resource or p in path.points or w.water_cells.has(w.key(p)):continue
   var count:=w.resource_cell_refreshes
   r.environment.health=maxf(1.0,r.environment.health-1.0)
   w.refresh_resource_geometry(r)
   changed=w.resource_cell_refreshes==count+1
   break
 var retained:bool=w.journey_paths.get(actor.uid,{})==path and is_same(w.journey_paths.get(actor.uid,{}),path)
 var hits:=w.path_cursor_hits
 for i in range(480):
  if not actor.has("rt_walk") or w.path_cursor_hits>hits:break
  w.Motor.advance_walk(w,actor,1)
 var continued:=w.path_cursor_hits>hits
 print("ROUTE_REFRESH_PROOF ",JSON.stringify({"local_refresh":changed,"retained":retained,"actual_next_edge":continued}))
 quit(0 if changed and retained and continued else 1)
func cell_refresh_proof():
 var id:="7,5"
 var a:=S.create_at_epoch(id,0)
 var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
 a=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
 if a==null or b==null:quit(2);return
 a.set_meta("exact_resource_cell_refresh",false)
 var selected:Array=[]
 for rid in a.resources:
  var r:Dictionary=a.resources[rid];var p:Vector2i=a.pos(r.cell)
  if a.resource_at(p)==rid and r.kind in ["tree","rock","ore","log","vine","bamboo"] and a.Entities.solid(r) and not a.water_cells.has(a.key(p)):
   selected.append(rid)
  if selected.size()>=24:break
 var times:=[0,0];var ok:=selected.size()>0
 for rid in selected:
  var center:Vector2i=a.pos(a.resources[rid].cell)
  var bounds:=Rect2i(center-Vector2i(3,3),Vector2i(7,7))
  var before_rows:Array=b.solid_candidates(bounds)
  var before_crowns:Array=b.crown_roots(center)
  for i in range(2):
   var w=a if i==0 else b
   var r:Dictionary=w.resources[rid]
   var t:=Time.get_ticks_usec()
   if r.kind in ["tree","rock"]:
    r.environment.health=0.0;w.Entities.finish_break(w,r)
   else:
    r.stock=0;r.environment.health=0.0;w.Entities.refresh_resource_geometry(w,r)
   times[i]+=Time.get_ticks_usec()-t
  if a.banks!=b.banks or a.bank_sections!=b.bank_sections or a.cell_index!=b.cell_index or a.resource_kind_index!=b.resource_kind_index or a.resources!=b.resources or a.totals!=b.totals:
   print("CELL_INDEX_MISMATCH ",rid);ok=false;break
  if a.solid_candidates(bounds)!=b.solid_candidates(bounds) or a.crown_roots(center)!=b.crown_roots(center):
   print("CELL_TOPOLOGY_CACHE_MISMATCH ",rid);ok=false;break
  if before_rows!=b.solid_candidates(bounds) or before_crowns!=b.crown_roots(center):
   print("CELL_TOPOLOGY_MEMBERSHIP_CHANGED ",rid);ok=false;break
 for y in range(a.map_height):
  for x in range(a.map_width):
   var p:=Vector2i(x,y)
   if a.ground_path.is_point_solid(p)!=b.ground_path.is_point_solid(p):ok=false
 print("CELL_REFRESH_PROOF ",JSON.stringify({"same":ok,"cases":selected.size(),"reference_us":times[0],"candidate_us":times[1],"refreshes":b.resource_cell_refreshes,"fallbacks":b.resource_cell_full_fallbacks}))
 quit(0 if ok and b.resource_cell_refreshes>0 else 1)
func more_hourly_proof():
 var id:="7,5"
 var a:=S.create_at_epoch(id,0)
 var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
 a=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
 if a==null or b==null:quit(2);return
 a.set_meta("exact_more_hourly_hosts",false)
 var times:=[0,0];var slices:=0;var max_slice:=0;var ok:=true
 for i in range(12):
  a.minute=360*(i+1);b.minute=a.minute
  var t:=Time.get_ticks_usec();a.Entities.More.hourly(a);times[0]+=Time.get_ticks_usec()-t
  var state:Dictionary={}
  while true:
   t=Time.get_ticks_usec();var done:bool=b.Entities.More.advance_hourly(b,state);var elapsed:=Time.get_ticks_usec()-t
   times[1]+=elapsed;max_slice=maxi(max_slice,elapsed);slices+=1
   if done:break
  if a.resources!=b.resources or a.soil!=b.soil or a.totals!=b.totals or a.events!=b.events or a.banks!=b.banks or a.cell_index!=b.cell_index:
   print("MORE_HOURLY_MISMATCH ",i);ok=false;break
 print("MORE_HOURLY_PROOF ",JSON.stringify({"same":ok,"hours":12,"slices":slices,"max_slice_us":max_slice,"reference_us":times[0],"candidate_us":times[1]}))
 quit(0 if ok and slices>12 else 1)
func cell_insert_proof():
 var id:="7,5"
 var a:=S.create_at_epoch(id,0)
 var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
 a=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
 if a==null or b==null:quit(2);return
 a.set_meta("exact_resource_cell_refresh",false)
 var points:Array=[];var shore:=0
 # Exercise both the ordinary dry site and a real navigable shore.
 for p in a.banks:
  if a.resource_at(p)=="" and not a.Entities.Heightfield.reserved_public(a,p):
   points.append(p);shore+=1
  if shore>=8:break
 for y in range(3,a.map_height-3):
  for x in range(3,a.map_width-3):
   var p:=Vector2i(x,y)
   if points.size()<16 and not points.has(p) and a.walkable(p) and a.resource_at(p)=="" and not a.Entities.Heightfield.reserved_public(a,p):points.append(p)
  if points.size()>=16:break
 var times:=[0,0];var ok:=points.size()==16 and shore>0
 for index in range(points.size()):
  for i in range(2):
   var w=a if i==0 else b
   var rid:="qa:insert:"+str(index)
   w.add_resource(rid,"tree",points[index],12)
   var r:Dictionary=w.resources[rid]
   r.environment.age=0;r.environment.size=0.5;r.environment.health=60.0;r.environment.geometry_age=0;r.stock=0
   var t:=Time.get_ticks_usec();w.Entities.refresh_resource_geometry(w,r);times[i]+=Time.get_ticks_usec()-t
  if a.banks!=b.banks or a.bank_sections!=b.bank_sections or a.cell_index!=b.cell_index or a.resource_kind_index!=b.resource_kind_index or a.resource_sections!=b.resource_sections or a.growth_buckets!=b.growth_buckets or a.resources!=b.resources or a.totals!=b.totals:
   print("CELL_INSERT_MISMATCH ",index);ok=false;break
 for y in range(a.map_height):
  for x in range(a.map_width):
   var p:=Vector2i(x,y)
   if a.ground_path.is_point_solid(p)!=b.ground_path.is_point_solid(p):ok=false
 print("CELL_INSERT_PROOF ",JSON.stringify({"same":ok,"sites":points.size(),"shore":shore,"reference_us":times[0],"candidate_us":times[1],"refreshes":b.resource_cell_refreshes,"fallbacks":b.resource_cell_full_fallbacks}))
 quit(0 if ok and b.resource_cell_refreshes==points.size() else 1)
func run():
 if "--route-refresh-proof" in OS.get_cmdline_user_args() or "--structure-route-proof" in OS.get_cmdline_user_args():route_refresh_proof();return
 if "--cell-insert-proof" in OS.get_cmdline_user_args():cell_insert_proof();return
 if "--more-hourly-proof" in OS.get_cmdline_user_args():more_hourly_proof();return
 if "--cell-refresh-proof" in OS.get_cmdline_user_args():cell_refresh_proof();return
 var id:String="7,5"
 var a:=S.create_at_epoch(id,0)
 if a==null:quit(2);return
 var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
 if b==null:quit(2);return
 # Normalize both to the identical serialized baseline.
 a=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
 a.set_meta("exact_hourly_host_index",false);a.set_meta("exact_basin_samples",false)
 b.set_meta("exact_hourly_host_index",true);b.set_meta("exact_basin_samples",true)
 var ta:=0;var tb:=0;var ok:=true
 for i in range(6):
  var at:=360*(i+1)
  a.minute=at;b.minute=at
  var t:=Time.get_ticks_usec()
  a.Entities.Next.hourly(a);ta+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec()
  b.Entities.Next.hourly(b);tb+=Time.get_ticks_usec()-t
  if a.resources!=b.resources or a.soil!=b.soil or a.totals!=b.totals or a.caves!=b.caves or a.events!=b.events:
   print("MISMATCH ",i);ok=false;break
 print("HOURLY_INDEX_AB ",JSON.stringify({"same":ok,"reference_us":ta,"candidate_us":tb,"resources":b.resources.size(),"hours":6}))
 quit(0 if ok else 1)

