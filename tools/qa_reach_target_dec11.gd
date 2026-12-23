extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const R=preload("res://runtime/ecology/ecology_local_reach.gd")
const Ref=preload("res://tools/qa_reach_reference_dec11.gd")
func _initialize():call_deferred("run")
func run():
 if "--route-reuse" in OS.get_cmdline_user_args():route_reuse();return
 if "--height-path-proof" in OS.get_cmdline_user_args():height_path_proof();return
 var w:=S.create_at_epoch("7,5",360*96)
 if w==null:quit(2);return
 var l:=O.Macro.Ledger.new(O.ledger_state(w),"7,5",w)
 var snap:Dictionary=w.snapshot()
 var rng:=RandomNumberGenerator.new();rng.seed=1211
 var land:Array=[];var wet:Array=[]
 for p in w.banks:
  if w.walkable(p):land.append(p)
 for p in w.water_cells.values():
  var q:Vector2i=w.pos(p)
  if w.Entities.liquid_at(w,q):wet.append(q)
 if land.is_empty() or wet.is_empty():quit(2);return
 var old_us:=0;var new_us:=0;var full_bad:=0;var path_bad:=0;var goals_checked:=0;var old_cells:=0;var new_cells:=0;var nonempty:=0
 for world in [w,l]:
  for i in range(48):
   var is_wet:=i%4==0
   var origins:=wet if is_wet else land
   var origin:Vector2i=origins[rng.randi_range(0,origins.size()-1)]
   var radius:=48
   var actor:Dictionary={}
   if is_wet and i%8==0:
    for a in w.animals.values():
     if w.Profiles.aquatic_resident(a):actor=a;break
   var start:=Time.get_ticks_usec();var expected:=Ref.search(world,origin,radius,{},is_wet,actor);old_us+=Time.get_ticks_usec()-start
   var full:=R.search(world,origin,radius,{},is_wet,actor)
   if full!=expected or full.keys()!=expected.keys():full_bad+=1
   var goals:Array=[]
   # Actual committed goals, candidate boundary fan, and impossible goals.
   if i%3==0:
    var ids:=expected.keys();goals.append(ids[mini(ids.size()-1,maxi(0,ids.size()/10))])
   elif i%3==1:
    for j in range(-3,4):goals.append(origin+Vector2i(4,j))
   else:
    for j in range(8):goals.append(origin+Vector2i(80,j))
   start=Time.get_ticks_usec();var result:=R.routes_to(world,origin,goals,radius,is_wet,actor);new_us+=Time.get_ticks_usec()-start
   old_cells+=expected.size();new_cells+=result.size()
   for goal in goals:
    var a:=O.Macro.route_to(expected,origin,goal,is_wet);var b:=O.Macro.route_to(result,origin,goal,is_wet)
    if expected.has(goal)!=result.has(goal) or a!=b:path_bad+=1
    if not a.is_empty():nonempty+=1
    goals_checked+=1
 var same:bool=snap==w.snapshot()
 print("TARGET_REACH_RESULT ",JSON.stringify({"full_queries":96,"full_bad":full_bad,"path_bad":path_bad,"goals":goals_checked,"nonempty":nonempty,"old_us":old_us,"new_us":new_us,"old_cells":old_cells,"new_cells":new_cells,"snapshot_same":same}))
 quit(0 if full_bad==0 and path_bad==0 and nonempty>0 and same else 1)


func route_reuse():
 var w:=S.create_at_epoch("1,9",360*96)
 if w==null:quit(2);return
 var ledger:=O.Macro.Ledger.new(O.ledger_state(w),"1,9",w)
 var snap:Dictionary=w.snapshot();var tested:=0;var bad:=0;var before_us:=0;var after_us:=0;var cached:=0
 var starts:Array=[]
 for a in w.animals.values():
  if a.species_id=="HUMAN":starts.append(w.pos(a.cell))
 for world in [w,ledger]:
  for origin in starts.slice(0,4):
   var query:Dictionary={}
   for x in range(-12,13,3):
    for y in range(-12,13,3):
     var target:Vector2i=origin+Vector2i(x,y)
     if not w.inside(target) or not w.walkable(target) or target==origin:continue
     var t:=Time.get_ticks_usec()
     var reference:=R.routes_to(world,origin,[target],24,false)
     before_us+=Time.get_ticks_usec()-t
     t=Time.get_ticks_usec()
     var current:=R.routes_to(world,origin,[target],24,false,{},query)
     after_us+=Time.get_ticks_usec()-t
     if O.Macro.route_to(reference,origin,target,false)!=O.Macro.route_to(current,origin,target,false) or reference.has(target)!=current.has(target):bad+=1
     tested+=1
   cached+=query.size()
 var same:bool=snap==w.snapshot()
 print("ROUTE_REUSE_RESULT ",JSON.stringify({"tested":tested,"bad":bad,"before_us":before_us,"after_us":after_us,"cached":cached,"same":same}))
 quit(0 if tested>0 and cached>0 and bad==0 and same else 1)

func height_path_proof():
 var w:=S.create_at_epoch("7,5",360*96)
 if w==null:quit(2);return
 var H=w.Entities.Heightfield;var original:Dictionary=w.snapshot();var paths:Array=[]
 var origins:Array=[]
 for a in w.animals.values():
  if a.alive and a.species_id=="HUMAN":origins.append(w.pos(a.cell))
 if origins.is_empty():
  for p in w.banks:
   if w.walkable(p):origins.append(p)
   if origins.size()>=4:break
 for p in origins.slice(0,4):
  for y in range(-24,25,4):
   for x in range(-24,25,4):
    var q:Vector2i=p+Vector2i(x,y)
    if not w.inside(q) or not w.walkable(q) or p==q:continue
    var path:Array=w.route(p,q,false,{})
    if not path.is_empty():paths.append([p]+path)
 # Include real steep and level edges, repeated and boundary samples.
 for y in range(0,w.map_height,5):
  for x in range(0,w.map_width,5):
   var p:=Vector2i(x,y);paths.append([p,p+Vector2i.RIGHT,p+Vector2i(1,1)])
 for y in range(w.map_height-1):
  for x in range(w.map_width-1):
   var p:=Vector2i(x,y)
   if not H.edge_allowed(w,p,p+Vector2i.RIGHT):paths.append([p,p+Vector2i.RIGHT])
   if not H.edge_allowed(w,p,p+Vector2i.DOWN):paths.append([p,p+Vector2i.DOWN])
 paths.append([]);paths.append([Vector2i.ZERO]);paths.append([Vector2i.ZERO,Vector2i.ZERO]);paths.append([Vector2i(-1,0),Vector2i.ZERO])
 var edit_site:=Vector2i(10,10);var edit_neighbor:=edit_site+Vector2i.RIGHT;paths.append([edit_site,edit_neighbor])
 var tested:=0;var bad:=0;var accepted:=0;var rejected:=0;var old_us:=0;var new_us:=0
 for iteration in range(2):
  for path in paths:
   var stamp:=Time.get_ticks_usec();var ref:=true
   for i in range(1,path.size()):
    if not H.edge_allowed(w,path[i-1],path[i]):ref=false;break
   old_us+=Time.get_ticks_usec()-stamp;stamp=Time.get_ticks_usec()
   var current:bool=H.path_allowed(w,path);new_us+=Time.get_ticks_usec()-stamp
   tested+=1;accepted+=int(ref);rejected+=int(not ref);bad+=int(ref!=current)
  # Isolated edit fixture: no altered state is used in save validation.
  if iteration==0:
   w.totals.surface_height_edits={w.key(edit_site):0,w.key(edit_neighbor):80}
 if original.totals.has("surface_height_edits"):w.totals.surface_height_edits=original.totals.surface_height_edits
 else:w.totals.erase("surface_height_edits")
 var same:bool=original==w.snapshot()
 print("HEIGHT_PATH_PROOF ",JSON.stringify({"tested":tested,"bad":bad,"accepted":accepted,"rejected":rejected,"old_us":old_us,"new_us":new_us,"same":same}))
 quit(0 if bad==0 and accepted>0 and rejected>0 and same else 1)
