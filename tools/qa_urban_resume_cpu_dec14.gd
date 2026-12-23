extends "res://tools/qa_urban_life_speed_dec14.gd"
# Read-only short headless scene continuation; never writes the soak file.
func economy_trace(w):
 var rows:Array=[];var seen:Dictionary={};var retired_ids:Array=[];var duplicate_ids:Array=[]
 var canonical:Dictionary=w.snapshot()
 for source in ["animals","population_retired"]:
  for uid in canonical.get(source,{}):
   if seen.has(uid):duplicate_ids.append(uid)
   seen[uid]=true
   var a:Dictionary=canonical[source][uid]
   if source=="population_retired":retired_ids.append(uid)
   if a.species_id!="HUMAN":continue
   var who:String=w.HumanNPC.owner(a)
   var b:Dictionary=canonical.trainers.get(who,{})
   var mind:Dictionary=a.get("human_mind",{})
   rows.append({"uid":uid,"owner":source,"active":w.animals.has(uid),"parked":w.habitat_records.has(uid),"alive":a.alive,"cell":a.cell,"occupation":mind.get("occupation",{}),"bag":b.get("bag",{}),"money":int(b.get("money",0)),"memories":mind.get("memories",[]),"aim":mind.get("aim",""),"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"hp":a.hp})
 var B=w.Entities.Buildings;var facilities:Array=[];var currency:=0
 for trainer in canonical.trainers.values():currency+=int(trainer.get("money",0))
 for r in canonical.resources.values():
  if not B.is_building(r):continue
  var kind:String=B.type_of(r);var role:String=B.power_role(r)
  if role not in ["source","battery","load"] and kind not in ["ECO_BUILD_SMELTER","ECO_BUILD_BENCH","ECO_BUILD_SHELF","ECO_BUILD_DRY_RACK","ECO_BUILD_TROUGH"]:continue
  var b:Dictionary=r.building
  facilities.append({"uid":r.id,"cell":r.cell,"type":kind,"role":role,"builder":b.get("builder",""),"fuel_until":b.get("fuel_until",0),"charge":b.get("charge",0),"powered":B.power_active(w,r),"storage":b.get("storage",{}),"account":canonical.totals.get("enterprise_accounts_v1",{}).get(r.id,{})})
 print("CPU_ECONOMY ",JSON.stringify({"minute":w.minute,"residents":rows,"counts":counts(w),"retired_ids":retired_ids,"duplicate_ids":duplicate_ids,"trainer_currency":currency,"facilities":facilities}))
func run():
 var prior:Variant=JSON.parse_string(FileAccess.get_file_as_string(SOAK_PATH))
 if not prior is Dictionary or not prior.get("snapshot") is Dictionary:quit(2);return
 if "--city-boundary" in OS.get_cmdline_user_args():city_boundary(prior.snapshot);return
 if "--surface-owner-proof" in OS.get_cmdline_user_args():surface_owner_proof(prior.snapshot);return
 if "--supply-owner-proof" in OS.get_cmdline_user_args():supply_owner_proof(prior.snapshot);return
 if "--resident-slice-proof" in OS.get_cmdline_user_args():resident_slice_proof(prior.snapshot);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
 root.add_child(g);await process_frame
 var dense:bool="--dense" in OS.get_cmdline_user_args()
 var restored:bool=preload("res://tools/qa_formal_dense_fixture.gd").prepare(g) if dense else g.apply_snapshot(prior.snapshot)
 print("CPU_RESUME ",restored," expected_steps=",prior.steps)
 if not restored:root.remove_child(g);g.free();quit(1);return
 if not dense and fixed(g.ecology)-int(prior.origin)!=int(prior.steps):root.remove_child(g);g.free();quit(1);return
 var full_active:bool="--all-active" in OS.get_cmdline_user_args()
 if full_active:
  # Large actual camera coverage forces all original native bodies into
  # the detailed owner. No new actors, suppressed needs or fake time.
  g.camera.zoom=Vector2(0.025,0.025)
  g.ecology.configure_cohort_policy(g.cell,g.ecology.map_width+g.ecology.map_height,"",true,false)
  g.ecology.HabitatOwner.wake_groups(g.ecology,g.ecology.habitat_groups.keys())
  if g.ecology.animals.values().filter(func(a):return a.alive).size()!=297 or not g.ecology.habitat_records.is_empty():
   print("FULL_ACTIVE_FIXTURE_FAIL ",counts(g.ecology));root.remove_child(g);g.free();quit(1);return
  print("FULL_ACTIVE_FIXTURE ",counts(g.ecology))
 var avatar:Dictionary=g.native_avatar.body(g)
 g.auto_player.reset(g,not avatar.is_empty() and avatar.get("alive",false) and avatar.get("hp",0)>0)
 var trace:bool="--economy-trace" in OS.get_cmdline_user_args()
 if trace:economy_trace(g.ecology)
 var passed:=true
 var sample_usec:=60000000 if "--60s-sample" in OS.get_cmdline_user_args() else 30000000 if "--30s-sample" in OS.get_cmdline_user_args() else 6000000 if "--long-sample" in OS.get_cmdline_user_args() else 2000000
 var economy_only:bool="--economy-180" in OS.get_cmdline_user_args() or "--economy-360" in OS.get_cmdline_user_args()
 var target:int=fixed(g.ecology)+(360 if "--economy-360" in OS.get_cmdline_user_args() else 180)*96
 for speed in ([10.0] if economy_only or "--10-only" in OS.get_cmdline_user_args() else [3.0,5.0,10.0]):
  g.set_ecology_speed(speed);g.ecology.perf_collect=true;g.ecology.perf_times.clear();g.ecology_clock_enabled=true;g.ecology.set_meta("detailed_city_perf","--city-profile" in OS.get_cmdline_user_args());g.ecology.set_meta("detailed_perf","--city-detail" in OS.get_cmdline_user_args())
  var start:=Time.get_ticks_usec();var last:=start;var first:=fixed(g.ecology);var frames:Array=[]
  while (fixed(g.ecology)<target if economy_only else Time.get_ticks_usec()-start<sample_usec):
   await process_frame
   var now:=Time.get_ticks_usec();frames.append(float(now-last)/1000.0);last=now
  g.ecology_clock_enabled=false;g.simulation_finish()
  if trace:economy_trace(g.ecology)
  var elapsed:=float(Time.get_ticks_usec()-start)/1000000.0
  var actual:float=float(fixed(g.ecology)-first)*float(g.ecology.Motor.DT)/elapsed
  frames.sort()
  print("CPU_SHORT_SPEED ",JSON.stringify({"requested":speed,"actual":actual,"seconds":elapsed,"steps":fixed(g.ecology)-first,"p95_ms":frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)],"max_ms":frames.back(),"counts":counts(g.ecology)}))
  var phases:Array=[]
  for k in g.ecology.perf_times:phases.append({"phase":k,"ms":float(g.ecology.perf_times[k])/1000.0})
  phases.sort_custom(func(x,y):return x.ms>y.ms)
  print("CPU_PHASES ",speed," ",JSON.stringify(phases.slice(0,12)))
  print("CITY_ROUTE_OWNER ",JSON.stringify({"surface_builds":g.ecology.surface_path_builds,"surface_cells":g.ecology.surface_path_cells}))

  passed=passed and actual>=speed*0.95 and (not full_active or g.ecology.habitat_records.is_empty())
 var snap:Dictionary=JSON.parse_string(JSON.stringify(g.snapshot()))
 var valid:bool=Session.validate_envelope(snap.regional_world,snap.ecology) and g.apply_snapshot(snap)
 print("CPU_SHORT_RESULT ",JSON.stringify({"speed_pass":passed,"restored":valid,"checkpoint_written":false,"dense":dense,"full_active":full_active}))
 root.remove_child(g);g.free();quit(0 if passed and valid else 1)

# Real saved city A/B: use the same committed state and ordinary clock,
# never write either result back to the official checkpoint.
func city_boundary(snap:Dictionary):
 var worlds:Array=[]
 for i in range(2):
  var w=Session.restore_native(snap.regional_world.active,snap.ecology.duplicate(true))
  if w==null:quit(2);return
  w.set_meta("native_player_uid",snap.native_player_uid)
  w.player_obstacle=w.pos(snap.cell)
  w.configure_cohort_policy(w.player_obstacle,32,"",true,true)
  var compare_water:bool="--surface-water-ab" in OS.get_cmdline_user_args()
  var compare_route:bool="--ground-route-ab" in OS.get_cmdline_user_args()
  w.set_meta("exact_sparse_surface_route",compare_water or compare_route or i==1);w.set_meta("exact_human_route_context",compare_water or compare_route or i==1);w.set_meta("exact_surface_water_exceptions",not compare_water or compare_route or i==1)
  w.set_meta("exact_query_ground_route",not compare_route or i==1)
  w.perf_collect=true;w.set_meta("detailed_city_perf",true);w.set_meta("detailed_perf","--city-detail" in OS.get_cmdline_user_args())
  worlds.append(w)
 var a=worlds[0];var b=worlds[1]
 var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
 var checked:=0;var wet:=0;var dry:=0;var mismatch:=0;var proofs:=0
 var area:=Rect2i(0,0,a.map_width,a.map_height)
 for actor in a.animals.values():
  if actor.species_id!="HUMAN" or not actor.alive:continue
  var origin:Vector2i=a.pos(actor.cell)
  var blocked:Dictionary=a.ground_blockers(actor.uid);blocked[a.key(origin)]=true
  var grids:Array=[]
  for i in range(2):
   var w=worlds[i];var grid:AStarGrid2D=w.Entities.Heightfield.GroundGrid.new()
   grid.region=area;grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;grid.update()
   grid.stride=w.map_width;grid.heights=w.Entities.Heightfield.grid(w)
   reach.populate_surface_grid(w,w.animals[actor.uid],grid,origin,blocked,area)
   grids.append(grid)
  for y in range(area.size.y):
   for x in range(area.size.x):
    var p:=Vector2i(x,y);checked+=1
    if a.water_cells.has(a.key(p)):wet+=1
    else:dry+=1
    if grids[0].is_point_solid(p)!=grids[1].is_point_solid(p) or grids[0].get_point_weight_scale(p)!=grids[1].get_point_weight_scale(p):mismatch+=1
  proofs+=1
 print("CITY_GRID_PROOF ",JSON.stringify({"actors":proofs,"cells":checked,"wet":wet,"dry":dry,"mismatch":mismatch}))
 if mismatch!=0 or proofs==0:quit(1);return
 var times:Array=[[],[]];var human:Array=[[],[]];var exact:=true
 var initial_queries:Array=[a.path_queries,b.path_queries]
 for step in range(3):
  for i in ([0,1] if step%2==0 else [1,0]):
   var w=worlds[i];var stamp:=Time.get_ticks_usec();w.perf_times.clear()
   var before:int=Session.clock(w)
   w.advance_realtime(8.0,0,240);w.advance_realtime(0.0,0,240)
   if w.biology_pending():w.advance_biology()
   times[i].append((Time.get_ticks_usec()-stamp)/1000.0);human[i].append(float(w.perf_times.get("bio_tail_humans",0))/1000.0)
   if i==1 and "--city-detail" in OS.get_cmdline_user_args():print("CITY_DETAIL ",step," ",JSON.stringify(w.perf_times))
   if Session.clock(w)-before!=480:exact=false
  var x:Dictionary=a.snapshot();var y:Dictionary=b.snapshot()
  if x!=y:
   for key in x:
    if x[key]!=y.get(key):print("CITY_DIFF ",step," ",key)
   exact=false;break
  print("CITY_BOUNDARY_PAIR ",step," minute=",a.minute," baseline_ms=",times[0].back()," candidate_ms=",times[1].back())
 print("CITY_BOUNDARY_RESULT ",JSON.stringify({"exact":exact,"reference_ms":times[0],"candidate_ms":times[1],"reference_human_ms":human[0],"candidate_human_ms":human[1],"checkpoint_written":false}))
 print("CITY_ROUTE_COUNTS ",[a.path_queries-initial_queries[0],b.path_queries-initial_queries[1]])
 # Exercise real support and freeze predicates on an isolated world,
 # after the saved-state comparison. No fixture mutations enter that proof.
 var exceptions_ok:=true
 if "--surface-water-ab" in OS.get_cmdline_user_args():exceptions_ok=surface_exceptions(b,reach)
 quit(0 if exact and times[0].size()==3 and exceptions_ok else 1)

func surface_exceptions(w,reach)->bool:
 var actor:Dictionary={}
 for a in w.animals.values():
  if a.species_id=="HUMAN" and a.alive:actor=a;break
 if actor.is_empty():return false
 var B=w.Entities.Buildings;var points:Array=[]
 for value in w.water_cells.values():
  var p:Vector2i=w.pos(value)
  if not B.water_support(w,p,w.resources) and not w.resources.has(B.id_at(p)) and B.safe_cell(w,p,"ECO_BUILD_PONTOON"):points.append(p)
  if points.size()>=4:break
 if points.size()<4:print("SURFACE_EXCEPTION_NO_SITES");return false
 var supported:Vector2i=points[0]
 var rid:String=B.placement_id(w,supported,"ECO_BUILD_PONTOON")
 w.add_resource(rid,"structure",supported,1)
 w.resources[rid].building=B.initial_state("ECO_BUILD_PONTOON",w.minute,"trainer:public_works")
 w._rebuild_geometry()
 if not B.water_support(w,supported,w.resources):return false
 for i in range(3):
  var p:Vector2i=points[i];var basin:Dictionary=w.Entities.Basins.at(w,p)
  if not basin.environment.has("frozen"):basin.environment.frozen={}
  basin.environment.frozen[w.key(p)]=w.minute+10 if i<2 else w.minute
 var area:=Rect2i(0,0,w.map_width,w.map_height);var origin:Vector2i=w.pos(actor.cell)
 var blocked:Dictionary={w.key(points[3]):true,w.key(origin):true};var grids:Array=[]
 var durations:Array=[]
 for enabled in [false,true]:
  w.set_meta("exact_sparse_surface_route",enabled);w.set_meta("exact_surface_water_exceptions",true)
  var grid:AStarGrid2D=w.Entities.Heightfield.GroundGrid.new();grid.region=area;grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;grid.update()
  var stamp:=Time.get_ticks_usec();reach.populate_surface_grid(w,actor,grid,origin,blocked,area);durations.append(Time.get_ticks_usec()-stamp)
  grids.append(grid)
 var mismatch:=0
 for y in range(area.size.y):
  for x in range(area.size.x):
   var p:=Vector2i(x,y)
   if grids[0].is_point_solid(p)!=grids[1].is_point_solid(p) or grids[0].get_point_weight_scale(p)!=grids[1].get_point_weight_scale(p):mismatch+=1
 var g:AStarGrid2D=grids[1]
 var admitted:bool=not g.is_point_solid(points[0]) and g.get_point_weight_scale(points[0])==1.0 and g.is_point_solid(points[1]) and not g.is_point_solid(points[2]) and g.get_point_weight_scale(points[2])==3.0 and g.is_point_solid(points[3])
 print("SURFACE_EXCEPTION_PROOF ",JSON.stringify({"cells":area.get_area(),"mismatch":mismatch,"support_freeze_expiry_block":admitted,"reference_us":durations[0],"candidate_us":durations[1]}))
 return mismatch==0 and admitted

# The production amphibious graph shares real geometry/ice receipts and
# never writes its sparse actor overlay to the canonical world.
func surface_owner_proof(snap:Dictionary)->void:
 var w=Session.restore_native(snap.regional_world.active,snap.ecology.duplicate(true))
 if w==null:quit(2);return
 var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
 var actor:Dictionary={}
 for a in w.animals.values():
  if a.species_id=="HUMAN" and a.alive and w.Profiles.capability(a,"surface_swim"):actor=a;break
 if actor.is_empty():print("SURFACE_OWNER_NO_HUMAN");quit(1);return
 var area:=Rect2i(0,0,w.map_width,w.map_height);var origin:Vector2i=w.pos(actor.cell)
 var before:Dictionary=w.snapshot()
 var graph:AStarGrid2D=w.surface_route_graph(actor)
 var ref:AStarGrid2D=w.Entities.Heightfield.GroundGrid.new()
 ref.region=area;ref.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;ref.update()
 ref.stride=w.map_width;ref.heights=w.Entities.Heightfield.grid(w)
 reach.populate_surface_grid(w,actor,ref,Vector2i(-1,-1),{},area)
 var mismatches:=0
 for y in range(area.size.y):
  for x in range(area.size.x):
   var p:=Vector2i(x,y)
   if graph.is_point_solid(p)!=ref.is_point_solid(p) or graph.get_point_weight_scale(p)!=ref.get_point_weight_scale(p):mismatches+=1
 var cases:=0;var route_bad:=0;var routes:=0
 var blocked:Dictionary=w.ground_blockers(actor.uid)
 for d in [Vector2i(4,0),Vector2i(0,6),Vector2i(-8,0),Vector2i(0,-10),Vector2i(12,8),Vector2i(-16,8),Vector2i(16,-10),Vector2i(-16,-10)]:
  var goal:Vector2i=origin+d
  if not area.has_point(goal) or not w.Entities.surface_passable(w,actor,goal):continue
  var legacy:AStarGrid2D=w.Entities.Heightfield.GroundGrid.new()
  legacy.region=area;legacy.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;legacy.update();legacy.stride=w.map_width;legacy.heights=w.Entities.Heightfield.grid(w)
  reach.populate_surface_grid(w,actor,legacy,origin,blocked,area)
  var expected:Array[Vector2i]=legacy.get_id_path(origin,goal) if not legacy.is_point_solid(goal) else []
  if not w.Entities.Heightfield.path_allowed(w,expected):expected.clear()
  if not expected.is_empty():expected.pop_front();routes+=1
  var actual:Array[Vector2i]=reach.surface_route(w,actor,origin,goal,blocked,area,{})
  if actual!=expected:route_bad+=1
  cases+=1
 var unchanged:bool=w.snapshot()==before and w.surface_path_builds==1
 var wet:=Vector2i(-1,-1)
 for p in w.water_cells.values():
  var q:Vector2i=w.pos(p)
  if not w.Entities.Buildings.water_support(w,q,w.resources) and not w.Entities.frozen_at(w,q):wet=q;break
 var ice_ok:=false;var thaw_ok:=false;var local_ok:=false
 if wet.x>=0:
  var basin:Dictionary=w.Entities.Basins.at(w,wet)
  var k:String=w.key(wet)
  if not basin.environment.has("frozen"):basin.environment.frozen={}
  basin.environment.frozen[k]=w.minute+5;w.surface_ice_changed(wet)
  ice_ok=graph.is_point_solid(wet) and w.task_calendar.lane("surface_ice").members.get(k,-1)==w.minute+5
  w.minute+=5;w.surface_route_graph(actor)
  thaw_ok=not graph.is_point_solid(wet) and graph.get_point_weight_scale(wet)==3.0 and not w.task_calendar.lane("surface_ice").members.has(k)
  basin.environment.frozen.erase(k)
  # Real local geometry receipt (no new resource or fake movement).
  var count:int=w.surface_path_cells
  w.refresh_geometry_cells({wet:true})
  local_ok=w.surface_path==graph and w.surface_path_builds==1 and w.surface_path_cells==count+1
 var restored=Session.restore_native(snap.regional_world.active,JSON.parse_string(JSON.stringify(before)))
 var restore_ok:bool=restored!=null
 if restore_ok:
  var copy:AStarGrid2D=restored.surface_route_graph(restored.animals[actor.uid])
  restore_ok=copy.region==graph.region and restored.surface_path_builds==1
 print("SURFACE_OWNER_RESULT ",JSON.stringify({"cells":area.get_area(),"mismatches":mismatches,"cases":cases,"route_bad":route_bad,"real_routes":routes,"unchanged":unchanged,"ice":ice_ok,"expiry":thaw_ok,"local":local_ok,"restore":restore_ok,"builds":w.surface_path_builds,"checkpoint_written":false}))
 quit(0 if mismatches==0 and cases>0 and routes>0 and route_bad==0 and unchanged and ice_ok and thaw_ok and local_ok and restore_ok else 1)

# Actual native city, equal initial state, alternating execution order.
# Existing human-context switch selects the original independent queries.
func supply_owner_proof(snap:Dictionary)->void:
 var worlds:Array=[]
 for i in range(2):
  var w=Session.restore_native(snap.regional_world.active,snap.ecology.duplicate(true))
  if w==null:quit(2);return
  w.set_meta("native_player_uid",snap.native_player_uid)
  w.player_obstacle=w.pos(snap.cell)
  w.configure_cohort_policy(w.player_obstacle,32,"",true,true)
  w.set_meta("exact_human_route_context",i==1)
  w.perf_collect=true;w.set_meta("detailed_city_perf",true)
  w.set_meta("detailed_perf",true)
  worlds.append(w)
 var exact:=true;var steps:=0;var starts:Array=[];var durations:Array=[0,0];var food:Array=[0,0];var masks:Array=[0,0]
 for w in worlds:starts.append(w.path_queries)
 for step in range(18):
  for i in ([0,1] if step%2==0 else [1,0]):
   var w=worlds[i];var stamp:=Time.get_ticks_usec();w.perf_times.clear()
   w.advance_realtime(8.0,0,240);w.advance_realtime(0.0,0,240)
   if w.biology_pending():w.advance_biology()
   durations[i]+=Time.get_ticks_usec()-stamp
   food[i]+=int(w.perf_times.get("human_food_source",0))
   masks[i]+=int(w.perf_times.get("detail_ground_mask",0))
  var x:Dictionary=worlds[0].snapshot();var y:Dictionary=worlds[1].snapshot()
  if x!=y:
   print("SUPPLY_DIFF ",step," ",x.keys().filter(func(k):return x[k]!=y.get(k)))
   exact=false;break
  steps+=1
 var queries:Array=[worlds[0].path_queries-starts[0],worlds[1].path_queries-starts[1]]
 var valid:bool=Session.restore_native(snap.regional_world.active,JSON.parse_string(JSON.stringify(worlds[1].snapshot())))!=null
 print("SUPPLY_OWNER_PROOF ",JSON.stringify({"exact":exact,"boundaries":steps,"elapsed_us":durations,"food_us":food,"mask_us":masks,"route_queries":queries,"restored":valid,"checkpoint_written":false}))
 quit(0 if exact and steps==18 and valid and food[0]>0 else 1)

func resident_slice_proof(snap:Dictionary)->void:
 var a=Session.restore_native(snap.regional_world.active,snap.ecology.duplicate(true))
 var b=Session.restore_native(snap.regional_world.active,snap.ecology.duplicate(true))
 if a==null or b==null:quit(2);return
 for w in [a,b]:
  w.set_meta("native_player_uid",snap.native_player_uid)
  w.player_obstacle=w.pos(snap.cell)
  w.configure_cohort_policy(w.player_obstacle,32,"",true,true)
 var equal:=true;var paused:=0;var snapshots:=0;var max_slice:=0
 for i in range(12):
  a.begin_biology();a.advance_biology()
  b.begin_biology()
  while b.biology_pending():
   b.advance_biology(500)
   max_slice=maxi(max_slice,b.bio_last_slice_usec)
   if b.bio_stage==24:
    paused+=1
    if not b.biology_pending():equal=false
  if a.snapshot()!=b.snapshot():equal=false;print("RESIDENT_SLICE_DIFF ",i);break
  snapshots+=1
 var restored:bool=Session.restore_native(snap.regional_world.active,JSON.parse_string(JSON.stringify(b.snapshot())))!=null
 print("RESIDENT_SLICE_RESULT ",JSON.stringify({"exact":equal,"boundaries":snapshots,"pending_resident_pauses":paused,"max_slice_us":max_slice,"restored":restored,"checkpoint_written":false}))
 quit(0 if equal and paused>0 and snapshots==12 and restored else 1)
