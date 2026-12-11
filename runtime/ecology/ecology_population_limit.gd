extends RefCounted
## Two initial founders per family, not a lifetime population cap.
const FAMILY_LIMIT:=2
const PAIR_VERSION:=1
static func family(w,a:Dictionary)->String:
 var p:Dictionary=w.Profiles.get_profile(a)
 var k:String=p.get("tribe_family","")
 return k if k!="" else str(a.get("species_id",""))
static func wild(a:Dictionary)->bool:
 return a.alive and a.get("custody","wild")=="wild" and not a.has("trainer_id") and not a.get("player_avatar",false) and not a.has("projection")
static func room(w,species:String)->bool:
 # Compatibility API for callers. Birth admission is owned by regional
 # ecological carrying capacity; migration is owned by actual placement.
 return true
static func founder_slots(w,species:String)->int:
 var key:=family(w,{"species_id":species});var count:=0
 for a in w.animals.values():
  if wild(a) and family(w,a)==key:count+=1
 return maxi(0,FAMILY_LIMIT-count)
static func merit(a:Dictionary)->float:
 return (100000000.0 if a.get("shiny",false) else 0.0)+(10000000.0 if str(a.get("nickname",""))!="" else 0.0)+(1000000.0 if not a.is_egg else 0.0)+float(a.get("level",0))*10000.0+float(a.get("exp",0))*0.01+float(a.get("age",0))*0.001+float(a.get("relationships",{}).size())
# Founder plan order already lists a legal female then male (or legal
# same-sex/genderless alternatives). Keep full-density fixtures intact.
static func founder_rows(w,rows:Array)->Array:
 var result:Array=[];var groups:Dictionary={}
 for row in rows:
  if row.species in w.KantoTrialMap.RETIRED_SPECIES:continue
  var k:=family(w,{"species_id":row.species})
  if not groups.has(k):groups[k]=[]
  groups[k].append(row)
 for k in groups:
  var options:Array=groups[k]
  var first:Dictionary=options[0]
  for row in options:
   if row.gender=="FEMALE":first=row;break
  var second:Dictionary={}
  for row in options:
   if row!=first and row.gender=="MALE":second=row;break
  if second.is_empty():
   for row in options:
    if row!=first:second=row;break
  result.append(first)
  if not second.is_empty():result.append(second)
 return result
static func pair_choice(w,rows:Array)->Array:
 if rows.is_empty():return []
 rows.sort_custom(func(a,b):return merit(a)>merit(b) if merit(a)!=merit(b) else a.uid<b.uid)
 var mother:Dictionary={};var son:Dictionary={}
 for a in rows:
  if a.gender=="FEMALE" and not a.is_egg:
   mother=a;break
 if not mother.is_empty():
  for a in rows:
   if a.uid!=mother.uid and a.gender=="MALE" and mother.uid in a.parents:son=a;break
  if son.is_empty():
   for a in rows:
    if a.uid!=mother.uid and a.gender=="MALE" and not a.is_egg and a.uid not in mother.parents:son=a;break
 if mother.is_empty():mother=rows[0]
 if son.is_empty():
  for a in rows:
   if a.uid!=mother.uid:son=a;break
 return [mother.uid] if son.is_empty() else [mother.uid,son.uid]
static func selected(w)->Dictionary:
 var groups:Dictionary={}
 for a in w.animals.values():
  if not wild(a):continue
  var k:=family(w,a)
  if not groups.has(k):groups[k]=[]
  groups[k].append(a)
 var keep:Dictionary={}
 for k in groups:keep[k]=pair_choice(w,groups[k])
 return keep
static func valid_guardian(w,a:Dictionary,ids:Dictionary)->bool:
 if not a.has("family_guardian"):return true
 var uid:Variant=a.family_guardian
 if not uid is String or uid==a.uid or not ids.has(uid) or a.gender!="MALE":return false
 var guardian:Variant=ids[uid]
 if guardian is Dictionary:
  return guardian.get("gender")=="FEMALE" and family(w,guardian)==family(w,a) and not guardian.get("is_egg",false) and a.uid not in guardian.get("parents",[])
 return true
static func guardian_pair(a:Dictionary,b:Dictionary)->bool:
 return a.get("family_guardian","")==b.uid or b.get("family_guardian","")==a.uid
static func connect_households(w)->void:
 for ids in selected(w).values():
  if ids.size()!=2:continue
  var mother:Dictionary=w.animals[ids[0]];var son:Dictionary=w.animals[ids[1]]
  if mother.is_egg or son.is_egg or mother.gender!="FEMALE" or son.gender!="MALE" or son.uid in mother.parents:continue
  if mother.uid in son.parents or guardian_pair(mother,son):continue
  # Existing pedigree is immutable. A newly arranged household is
  # explicit adoption, not a fabricated historical birth or genetic copy.
  if son.has("family_guardian"):continue
  son.family_guardian=mother.uid
  w.event("family_adopted",son.uid,{"guardian":mother.uid})
 w.totals.population_pair_version=PAIR_VERSION
static func pair_migration(w)->Dictionary:
 var groups:Dictionary={}
 for source in [w.animals,w.population_retired]:
  for a in source.values():
   if not wild(a) or (a.is_egg and source==w.population_retired):continue
   var k:=family(w,a)
   if not groups.has(k):groups[k]=[]
   groups[k].append(a)
 var chosen:Dictionary={}
 for k in groups:
  # Only families actually living in this region are expanded; archive
  # only families stay archived rather than silently resurrecting a loss.
  if not groups[k].any(func(a):return w.animals.has(a.uid)):continue
  for uid in pair_choice(w,groups[k]):chosen[uid]=true
 var ids:Array=[]
 for uid in chosen:
  if w.population_retired.has(uid):ids.append(uid)
 var r:=reactivate(w,ids,false)
 if not r.ok:return r
 var reduced:=retire(w)
 if not reduced.ok:return reduced
 # A missing legal counterpart may be created as a new founder only
 # when no compatible archived resident exists. Never rewrite old UIDs.
 var added:=0
 for ids2 in selected(w).values():
  if ids2.size()!=1:continue
  var a:Dictionary=w.animals[ids2[0]]
  if a.is_egg:continue
  var record:Dictionary=w.individual.catalog.get_record("species",a.species_id)
  var gender:="MALE" if a.gender=="FEMALE" else "FEMALE" if a.gender=="MALE" else "GENDERLESS"
  if not w.KantoRules.gender_valid(record,gender):gender=a.gender
  var q:=reactivation_surface(w,a,w.pos(a.cell))
  if q.x<0:continue
  var uid:String=w.spawn(a.species_id,q,gender,false,[],true)
  if uid!="":added+=1
 connect_households(w)
 return {"ok":true,"restored":r.restored,"relocated":r.relocated,"archived":reduced.removed,"added":added}
static func retire(w)->Dictionary:
 var keep:=selected(w)
 var removed:Dictionary={}
 for uid in w.animals:
  var a:Dictionary=w.animals[uid]
  if wild(a) and uid not in keep[family(w,a)]:removed[uid]=true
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
  if not w.Caves.floor_clear(c,a,Vector2(p)*32.0) or w.Caves.occupied(w,id,p,a.uid):continue
  for i in range(c.portals.size()):
   var e:Dictionary=c.portals[i]
   if bool(e.get("aquatic",false))!=w.Profiles.aquatic_resident(a) or not e.open or float(e.width)<width or w.Caves.actor_path(w,c,a,p,w.Caves.pos(e.inside)).is_empty():continue
   u.cell=[p.x,p.y];u.entry=i;u.erase("motion");u.erase("local_point")
   a.cell=e.surface.duplicate();a.underground=u
   return true
 return false
static func reactivate(w,only:Variant=null,full:bool=true)->Dictionary:
 var previous:Dictionary=w.animals.duplicate()
 var ids:Array=w.population_retired.keys() if only==null else only.duplicate();ids.sort()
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
 for uid in ids:w.population_retired.erase(uid)
 if full:w.totals["population_density_full"]=true
 w.motion_grid.clear();w.motion_index_cache={}
 if not ids.is_empty():w.event("population_reactivated","",{"count":ids.size(),"relocated":changes})
 return {"ok":true,"restored":ids.size(),"relocated":relocated}
