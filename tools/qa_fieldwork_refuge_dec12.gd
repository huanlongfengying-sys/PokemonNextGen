extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_thermal_tracks.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(v:bool,s:String)->bool:
 checks+=1;print("REFUGE ",s," ",v)
 if not v:failures.append(s)
 return v
func done():
 print("REFUGE_RESULT ",JSON.stringify({"checks":checks,"failed":failures}))
 quit(0 if failures.is_empty() else 1)
func move_to(w,a:Dictionary)->void:
 for i in range(1200):
  if a.has("rt_walk"):w.Motor.advance_walk(w,a)
  elif a.has("rt_space"):w.Motor.advance_space(w,a)
  else:break
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var storm:int=w.Climate.storm_minute(w);w.minute=storm
 var location:Dictionary={}
 for c in w.caves.values():
  for i in range(c.portals.size()):
   var e:Dictionary=c.portals[i];var p:Vector2i=w.pos(e.surface)
   if e.get("aquatic",false) or not e.open or float(e.width)<24:continue
   for d in w.DIRS:
    var q:Vector2i=p+d
    if w.inside(q) and w.walkable(q) and w.resource_at(q)=="" and w.Entities.Heightfield.edge_allowed(w,q,p) and w.SpatialMotion.player_clear(w,q,q) and w.SpatialMotion.player_clear(w,p,p):
     location={"id":c.id,"i":i,"spot":q,"p":p};break
   if not location.is_empty():break
  if not location.is_empty():break
 if not ck(not location.is_empty(),"actual open cave mouth"):done();return
 var id:String=w.spawn("CATERPIE",location.spot,"MALE",false,[],true)
 if not ck(id!="","actual exposed actor"):done();return
 var a:Dictionary=w.animals[id]
 a.body_temperature=0.0;a.energy=100.0;a.hunger=20.0;a.thirst=10.0;a.size_value=0.05
 # Native spawning may move the body away from a requested point. Select
 # the fixture using the actual body envelope, not player clearance.
 location={}
 w.motion_grid.clear();w.motion_index_cache={}
 for c in w.caves.values():
  for i in range(c.portals.size()):
   var e:Dictionary=c.portals[i];var p:Vector2i=w.pos(e.surface)
   var r:Dictionary={"kind":"cave","id":c.id,"portal":i}
   if not T.refuge_site_valid(w,a,r,p) or not w.SpatialMotion.landing_clear(w,a,p) or w.Caves.occupied(w,c.id,w.pos(e.inside),id):continue
   for d in w.DIRS:
    var q:Vector2i=p+d
    if not w.inside(q) or not w.SpatialMotion.landing_clear(w,a,q) or not w.Entities.Heightfield.edge_allowed(w,q,p) or not w.Motor.clear(w,a,Vector2(q)*32.0,Vector2(p)*32.0):continue
    location={"id":c.id,"i":i,"spot":q,"p":p};break
   if not location.is_empty():break
  if not location.is_empty():break
 if not ck(not location.is_empty(),"actual actor-sized reachable cave mouth"):done();return
 a.cell=w.xy(location.spot);a.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
 var site:Dictionary={"kind":"cave","id":location.id,"portal":location.i}
 var search:Dictionary={"history":[],"goal":w.xy(location.p),"until":w.minute+90,"refuge":site}
 a.forage_search=search
 w.motion_grid.clear();w.motion_index_cache={}
 ck(T.refuge_site_valid(w,a,site,location.p),"real cave width and mouth checked")
 print("REFUGE_DEBUG ",location," actual ",a.cell," defense ",a.get("defense",{})," width ",w.Caves.required_width(a)," route ",w.route(w.pos(a.cell),location.p,false,w.ground_blockers(a.uid))," pass ",w.SpatialMotion.landing_clear(w,a,location.p))
 var admitted:=T.refuge_progress(w,a)
 ck(admitted and (a.has("rt_walk") or a.has("rt_space")),"existing persistent motor accepts actual refuge")
 ck(a.get("forage_search",{}).has("refuge") and w.FoodSearch.valid(w,a,w.minute),"saved route structure valid")
 var snapshot:Dictionary=w.snapshot()
 var copy:=S.restore_native("7,5",snapshot)
 ck(copy!=null,"active refuge route save restore")
 move_to(w,a)
 ck(a.has("underground") and a.underground.cave==location.id,"actual motor enters cave, not teleport")
 ck(not a.get("forage_search",{}).has("refuge") and not w.recent_events("weather_refuge_reached").is_empty(),"arrival settles and removes active route")
 # Surface ground temperature prediction uses the same thermal expression.
 var spot:Vector2i=location.spot
 var ground:String=w.spawn("RATTATA",spot,"MALE",false,[],true)
 if not ck(ground!="","native surface body"):done();return
 var g:Dictionary=w.animals[ground]
 ck(absf(T.ground_air(w,spot)-T.ambient(w,g))<0.0001,"actual and predicted dry ground temperature exact")
 ck(S.restore_native("7,5",w.snapshot())!=null,"actual refuge arrival survives save")
 # A second isolated subject starts on an actual cold weather day.
 # No synthetic weather event and no injected navigation record.
 var cold:=-1
 for day in range(80,108):
  var climate:Dictionary=w.Climate.daily(w,day*1440)
  if climate.weather in ["rain","storm","snow","blizzard"] and w.Climate.air_temperature(w,day*1440)<12.0:
   cold=day*1440;break
 if cold>w.minute:
  w.minute=cold
  var other:String=w.spawn("CATERPIE",location.spot+Vector2i.DOWN,"MALE",false,[],true)
  if other!="":
   var c:Dictionary=w.animals[other]
   c.body_temperature=0.0;c.energy=100.0;c.hunger=20.0;c.thirst=10.0;c.size_value=0.05
   w.motion_grid.clear();w.motion_index_cache={}
   var selected:=T.choose_refuge(w,c)
   print("REFUGE_AUTO ",selected," ",c.get("forage_search",{}))
   ck(selected and not w.recent_events("weather_escape_started").is_empty(),"real weather choice selects physical refuge")
 done()

