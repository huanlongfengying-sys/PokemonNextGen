extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
var bad:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:bad+=1;print("RIM_FAIL ",label)
func make()->W:
 var w:=W.new(); w.configure_kanto_test_profile(true); w.formal_predation_enabled=true;w.environment_enabled=true;w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;return w
func run()->void:
 var w:=make();w.setup()
 ck(w.KantoTrialMap.install_founders(w),"founders")
 var rng:=RandomNumberGenerator.new();rng.seed=20261206
 var old_rows:=0;var new_rows:=0
 for i in range(128):
  var center:=Vector2i(rng.randi_range(0,w.map_width-1),rng.randi_range(0,w.map_height-1))
  for kind in ["tree","grass","flower","shrub","seed","dust","water","leaf"]:
   for radius in [16,40]:
    w.regional_resource_enabled=false
    var old:=w.indexed_resource_ids(kind,center,radius)
    w.regional_resource_enabled=true
    var new:=w.indexed_resource_ids(kind,center,radius)
    old_rows+=old.size();new_rows+=new.size()
    var expected:Array=[];var actual:Array=[]
    for id in old:
     if w.resources.has(id) and (kind=="water" or w.distance(center,w.pos(w.resources[id].cell))<=radius+4): expected.append(id)
    for id in new:
     if w.resources.has(id) and (kind=="water" or w.distance(center,w.pos(w.resources[id].cell))<=radius+4): actual.append(id)
    expected.sort();actual.sort()
    ck(expected==actual,"regional candidates "+kind)
   w.regional_resource_enabled=false
   var a:Array=w.indexed_banks(center,40).filter(func(v):return w.distance(center,v)<=40)
   w.regional_resource_enabled=true
   var b:Array=w.indexed_banks(center,40).filter(func(v):return w.distance(center,v)<=40)
   ck(a==b,"canonical banks")
 print("RIM_REGION rows_before=",old_rows," rows_after=",new_rows)
 # Exact same source selection on actual founders; no fixture meal.
 var tested:=0
 for actor in w.animals.values():
  if not w.Profiles.mobile(actor):continue
  var diet:String=w.Profiles.get_profile(actor).get("diet","")
  var kind:String=diet if diet in ["tree","grass","flower","seed"] else "water"
  w.regional_resource_enabled=false
  var x:=w.nearest(actor,kind)
  w.regional_resource_enabled=true
  var y:=w.nearest(actor,kind)
  ck(x==y,"resource selection "+actor.uid)
  tested+=1
  if tested>=25:break
 # Drive an actual multi-cell resource trip with collision, time and
 # energy paid. Do not teleport, invent food or create a test save.
 var traveler:Dictionary={};var dest:=Vector2i.ZERO;var start:=Vector2i.ZERO
 for actor in w.animals.values():
  if not w.Profiles.mobile(actor) or w.Profiles.flies(actor) or w.Profiles.aquatic_resident(actor) or actor.attached!="":continue
  if w.Profiles.get_profile(actor).get("diet","") not in ["tree","grass","seed","flower"]:continue
  var kind:String=w.Profiles.get_profile(actor).diet
  var here:=w.pos(actor.cell)
  for id in w.indexed_resource_ids(kind,here,16):
   var r:Dictionary=w.resources[id]
   if w.distance(here,w.pos(r.cell))<5 or w.distance(here,w.pos(r.cell))>10:continue
   for q in w.resource_cells(actor,r,false):
    if w.distance(here,q)<4:continue
    w.approach(actor,{"id":id,"goal":q,"strict_route":true},"crawl")
    if actor.has("rt_walk") and actor.rt_walk.has("journey") and w.journey_paths.has(actor.uid):
     traveler=actor;dest=q;start=here;break
    w.Motor.cancel_navigation(actor)
   if not traveler.is_empty():break
  if not traveler.is_empty():break
 ck(not traveler.is_empty(),"real resource journey queued")
 if not traveler.is_empty():
  var q0:=w.path_queries;var h0:=w.path_cursor_hits;var e0:float=traveler.energy
  for i in range(7):
   w.advance_realtime(1.0)
   if not traveler.has("rt_walk"):break
  print("RIM_JOURNEY uid=",traveler.uid," from=",start," at=",traveler.cell," target=",dest," reuse=",w.path_cursor_hits-h0," replans=",w.path_queries-q0," energy_paid=",e0-traveler.energy)
  ck(w.path_cursor_hits-h0>=1,"real path cursor consumed")
  ck(traveler.energy<e0 and w.pos(traveler.cell)!=start,"physical travel paid")
 print("RIM_PATH_INDEX checks=",checks," failures=",bad," selected=",tested)
 quit(0 if bad==0 and tested>=25 else 1)
