extends RefCounted
## Temporary one-wild-resident-per-evolution-family density mode.
const FAMILY_LIMIT:=1
static func family(w,a:Dictionary)->String:
 var p:Dictionary=w.Profiles.get_profile(a)
 var k:String=p.get("tribe_family","")
 return k if k!="" else str(a.get("species_id",""))
static func wild(a:Dictionary)->bool:
 return a.alive and a.get("custody","wild")=="wild" and not a.has("trainer_id")
static func room(w,species:String)->bool:
 if not w.has_meta("region_id") or w.totals.get("population_density_full",false):return true
 var key:=family(w,{"species_id":species})
 for a in w.animals.values():
  if wild(a) and family(w,a)==key:return false
 return true
static func merit(a:Dictionary)->float:
 return (100000000.0 if a.get("shiny",false) else 0.0)+(10000000.0 if str(a.get("nickname",""))!="" else 0.0)+(1000000.0 if not a.is_egg else 0.0)+float(a.get("level",0))*10000.0+float(a.get("exp",0))*0.01+float(a.get("age",0))*0.001+float(a.get("relationships",{}).size())
static func selected(w)->Dictionary:
 var keep:Dictionary={}
 var ids:Array=w.animals.keys();ids.sort()
 for uid in ids:
  var a:Dictionary=w.animals[uid]
  if not wild(a):continue
  var key:=family(w,a)
  if not keep.has(key) or merit(a)>merit(w.animals[keep[key]]):keep[key]=uid
 return keep
static func retire(w)->Dictionary:
 var keep:=selected(w)
 var removed:Dictionary={}
 for uid in w.animals:
  var a:Dictionary=w.animals[uid]
  if wild(a) and keep[family(w,a)]!=uid:removed[uid]=true
 if removed.is_empty():return {"ok":true,"removed":0,"families":keep.size()}
 for sid in w.duels.keys():
  if w.duels[sid].ids.any(func(uid):return removed.has(uid)):w.Combat.finish(w,sid,"cancelled")
 for a in w.animals.values():
  var retire_actor:bool=removed.has(a.uid)
  if retire_actor or removed.has(a.get("play_partner","")):w.Social.cancel(w,a)
  if retire_actor or removed.has(a.get("courtship",{}).get("partner","")):w.Courtship.cancel(w,a,"population_limit")
  if retire_actor:w.Leisure.remove(w,a,"population_limit")
  if retire_actor or removed.has(a.get("defense",{}).get("source","")):w.Defense.clear(w,a,"population_limit")
  if retire_actor or removed.has(a.get("bird_hunt",{}).get("prey","")):w.Birds.end_hunt(w,a,"population_limit")
  for field in ["bird_warn","bird_avoid","bird_fledge","rodent_visit","burrow_pair","bird_detail","bird_survey"]:
   if not a.has(field):continue
   var row:Variant=a[field]
   if retire_actor or (row is Dictionary and row.values().any(func(v):return v is String and removed.has(v))):a.erase(field)
 for uid in removed:
  var a:Dictionary=w.animals[uid]
  w.Tribes.leave(w,uid,"population_limit")
  w.Materials.lose(w,a,"population_limit")
  w.Birds.lose_carry(w,a)
  if a.has("meat_carry"):w.Meat.release(w,a.meat_carry);a.erase("meat_carry")
  if a.has("cave_food"):
   var ledger:String="cave_"+str(a.cave_food.kind)+"_lost"
   w.totals[ledger]=int(w.totals.get(ledger,0))+int(a.cave_food.amount);a.erase("cave_food")
  w.Nests.release_egg(w,a)
  w.detach(a)
  w.Motor.cancel_navigation(a)
  w.space_segments.erase(uid);w.journey_paths.erase(uid)
  w.population_retired[uid]=a.duplicate(true)
  w.event("population_retired",uid,{"family":family(w,a),"reason":"temporary_density_limit"})
 for c in w.caves.values():
  if removed.has(c.get("owner","")):c.owner=""
  if removed.has(c.get("dig",{}).get("uid","")):c.dig={}
 for uid in removed:w.animals.erase(uid)
 w.motion_grid.clear();w.motion_index_cache={}
 return {"ok":true,"removed":removed.size(),"families":keep.size()}

## Restore frozen individuals, never reseed or manufacture biological time.
## Caller owns a detached model; publication is allowed only after full validation.
static func reactivation_surface(w,a:Dictionary,origin:Vector2i)->Vector2i:
 var context:Dictionary=w.SpatialMotion.landing_search_context(w,a)
 for r in range(33):
  for y in range(-r,r+1):
   for x in range(-r,r+1):
    if maxi(absi(x),absi(y))!=r:continue
    var p:=origin+Vector2i(x,y)
    if not w.inside(p):continue
    if w.Profiles.aquatic_resident(a) and not w.Entities.Basins.supports(w,a,p):continue
    if w.SpatialMotion.landing_clear(w,a,p,context):return p
 return Vector2i(-1,-1)
static func reactivation_cave(w,a:Dictionary)->bool:
 var u:Dictionary=a.get("underground",{})
 var id:String=u.get("cave","")
 if not w.caves.has(id):return false
 var c:Dictionary=w.caves[id]
 var width:float=w.Caves.required_width(a)
 var origin:Vector2i=w.Caves.pos(u.cell)
 var cells:Array=c.tiles.keys()
 cells.sort_custom(func(x,y):return origin.distance_squared_to(w.Caves.point(x))<origin.distance_squared_to(w.Caves.point(y)))
 for k in cells:
  var p:Vector2i=w.Caves.point(k)
  if not w.Caves.fits(c,p,width) or w.Caves.occupied(w,id,p,a.uid):continue
  for i in range(c.portals.size()):
   var e:Dictionary=c.portals[i]
   if not e.open or float(e.width)<width or w.Caves.path(c,p,w.Caves.pos(e.inside),width).is_empty():continue
   u.cell=[p.x,p.y];u.entry=i;u.erase("motion");u.erase("local_point")
   a.cell=e.surface.duplicate();a.underground=u
   return true
 return false
static func reactivate(w)->Dictionary:
 var previous:Dictionary=w.animals.duplicate()
 var ids:Array=w.population_retired.keys();ids.sort()
 var relocated:=0
 var changes:Array=[]
 for uid in ids:
  var old:Dictionary=w.population_retired[uid]
  var a:Dictionary=old.duplicate(true)
  if w.animals.has(uid) or not wild(a) or a.is_egg:
   w.animals=previous;return {"ok":false,"uid":uid,"reason":"identity_or_egg"}
  for field in ["rt_walk","rt_space","rt_air","rt_jump","rt_position","space_destination","space_route_goal","space_recent","space_rejected","space_ground_reject","space_ground_retry","forage_search","surface_dig","exit_dig"]:
   a.erase(field)
  if a.has("space_airborne"):a.space_airborne=false
  if a.has("flight_level"):a.flight_level=0
  a.target="";a.activity="rest"
  var origin:=Vector2i(int(a.cell[0]),int(a.cell[1]))
  if not a.has("underground") or not reactivation_cave(w,a):
   a.erase("underground")
   var p:=reactivation_surface(w,a,origin)
   if p.x<0:
    w.animals=previous;return {"ok":false,"uid":uid,"reason":"no_legal_placement"}
   a.cell=[p.x,p.y]
  if w.pos(a.cell)!=w.pos(old.cell) or a.has("underground")!=old.has("underground") or (a.has("underground") and w.Caves.pos(a.underground.cell)!=w.Caves.pos(old.underground.cell)):
   relocated+=1;changes.append({"uid":uid,"from":old.cell,"to":a.cell})
  w.animals[uid]=a
 w.population_retired.clear()
 w.totals["population_density_full"]=true
 w.motion_grid.clear();w.motion_index_cache={}
 if not ids.is_empty():w.event("population_reactivated","",{"count":ids.size(),"relocated":changes})
 return {"ok":true,"restored":ids.size(),"relocated":relocated}
