extends RefCounted
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
## A migration is an ordinary physical journey to an adjacent boundary.
## The region coordinator alone commits the cross-map ownership transfer.
static func portable(w,a:Dictionary)->bool:
 if not w.Profiles.mobile(a) or a.get("custody","")!="wild" or not w.Profiles.stage(a,"adult") or a.hp<=0 or not w.Trainer.quiet(w,a) or w.Defense.active(a):return false
 if a.has("bird_home") and w.Birds.dependent(a):return false
 for other in w.animals.values():
  if other.alive and a.uid in other.get("parents",[]) and (other.is_egg or w.Birds.dependent(other)):return false
 return true
static func delta(from:String,to:String)->Vector2i:return Atlas.point(to)-Atlas.point(from)
static func edge_margin(w,a:Dictionary,d:Vector2i)->int:
 var size:Vector3=w.SpatialMotion.volume(a)
 return maxi(0,ceili(((size.x if d.x!=0 else size.y)-16.0)/32.0))
static func edge_cell(w,a:Dictionary,d:Vector2i,v:int)->Vector2i:
 var margin:=edge_margin(w,a,d)
 return Vector2i(margin if d.x<0 else w.map_width-1-margin,v) if d.x!=0 else Vector2i(v,margin if d.y<0 else w.map_height-1-margin)
static func at_edge(w,a:Dictionary,p:Vector2i,d:Vector2i)->bool:
 return w.inside(p) and p==edge_cell(w,a,d,p.y if d.x!=0 else p.x)
static func valid(w,a:Dictionary,now:int)->bool:
 if a.has("last_region_move") and (not w.Combat.integral(a.last_region_move) or a.last_region_move<0 or a.last_region_move>now):return false
 if not a.has("region_journey"):return true
 var j:Variant=a.region_journey
 if not w.has_meta("region_id") or not j is Dictionary or j.size()!=5 or j.get("from")!=w.get_meta("region_id") or not Atlas.valid_id(j.get("to")) or a.get("custody")!="wild":return false
 var d:=delta(j.from,j.to)
 if absi(d.x)+absi(d.y)!=1 or not j.get("goal") is Array or j.goal.size()!=2 or not j.goal.all(func(v):return w.Combat.integral(v)) or not at_edge(w,a,w.pos(j.goal),d):return false
 return w.Combat.integral(j.get("started")) and w.Combat.integral(j.get("until")) and j.started>=0 and j.started<=now and j.until==j.started+360
static func choose(w,a:Dictionary)->Dictionary:
 var here:Vector2i=w.pos(a.cell);var from:String=w.get_meta("region_id")
 var profile:Dictionary=w.Profiles.get_profile(a);var candidates:Array=[]
 var context:Dictionary={}
 for d in w.DIRS:
  var to:=Atlas.neighbor(from,d)
  if to=="":continue
  var spec:=Atlas.tile(to)
  var along:int=here.y if d.x!=0 else here.x
  for offset in [0,-2,2,-5,5,-9,9]:
   var v:int=along+offset
   var q:=edge_cell(w,a,d,v)
   if not w.inside(q) or w.distance(here,q)>48:continue
   if w.Profiles.aquatic_resident(a):
    if spec.biome!="coast" or not w.Entities.liquid_at(w,q) or w.Entities.Basins.medium(w,q)!="marine":continue
   elif not w.walkable(q):continue
   if q!=here:
    if context.is_empty():context=w.SpatialMotion.landing_search_context(w,a)
    if not w.SpatialMotion.landing_clear(w,a,q,context):continue
   var score:float=float(w.distance(here,q))
   if a.thirst>=65:score-=float(spec.ponds)*0.08
   var diet:String=profile.get("diet","")
   if diet=="tree":score-=float(spec.trees)*0.12
   elif diet=="grass":score-=float(spec.grass)*0.08
   elif diet in ["seed","flower"]:score-=float(spec.flowers)*0.08
   candidates.append({"to":to,"goal":w.xy(q),"score":score})
 if candidates.is_empty():return {}
 candidates.sort_custom(func(a,b):return a.score<b.score)
 var best:Dictionary=candidates[0]
 return {"from":from,"to":best.to,"goal":best.goal,"started":w.minute,"until":w.minute+360}
static func shortage(w,a:Dictionary)->bool:
 if not w.optional_due(a,60):return false
 if a.thirst>=75 and w.nearest(a,"water").is_empty():return true
 if a.hunger<70:return false
 var diet:String=w.Profiles.get_profile(a).get("diet","")
 if diet in ["tree","flower","seed","grass"]:return w.nearest(a,diet).is_empty()
 if diet=="fruit":return w.nearest(a,"shrub").is_empty()
 # Predators migrate only after repeated genuine food search failure.
 return a.get("forage_search",{}).get("history",[]).size()>=3
# A migration is a means of meeting needs, not a higher-priority need.
# Reconsider a committed journey when a real reachable source is discovered.
static func newly_available_supply(w,a:Dictionary)->String:
 if not w.optional_due(a,15):return ""
 var profile:Dictionary=w.Profiles.get_profile(a)
 var rate:float=maxf(0.01,float(profile.hunger_rate))
 var water_first:bool=a.thirst>=75 and (a.hunger<70 or (95.0-float(a.thirst))/0.22<=(95.0-float(a.hunger))/rate)
 if water_first:
  if w.Profiles.aquatic_resident(a):
   var pond:Dictionary=w.Entities.Basins.at(w,w.pos(a.cell))
   if not pond.is_empty() and pond.stock>0 and w.Entities.Basins.supports(w,a,w.pos(a.cell)):return "water"
  elif not w.nearest(a,"water",true).is_empty():return "water"
 elif a.hunger>=70 and profile.get("diet","") in ["tree","flower","seed","grass"] and not w.Profiles.aquatic_resident(a):
  if not w.nearest(a,str(profile.diet),true).is_empty():return str(profile.diet)
 return ""
static func tick(w,a:Dictionary)->bool:
 if not w.has_meta("region_id") or not w.get_meta("regional_migration_enabled",false):return false
 # Do not scan every other actor for a healthy individual on every tick.
 if not a.has("region_journey"):
  if int(a.get("last_region_move",-1440))+360>w.minute or a.energy<25 or (a.hunger<70 and a.thirst<75) or not w.optional_due(a,60):return false
  if not portable(w,a) or not shortage(w,a):return false
  var j:=choose(w,a)
  if j.is_empty():return false
  a.region_journey=j
  w.event("regional_migration_started",a.uid,j)
 elif not portable(w,a):return false
 else:
  var supply:=newly_available_supply(w,a)
  if supply!="":
   var old:Dictionary=a.region_journey
   a.erase("region_journey")
   w.event("regional_migration_reconsidered",a.uid,{"to":old.to,"supply":supply})
   return false
 var j:Dictionary=a.region_journey
 if int(j.until)<w.minute:
  a.erase("region_journey");a.last_region_move=w.minute;return false
 var goal:Vector2i=w.pos(j.goal)
 if w.pos(a.cell)==goal:
  a.activity="rest";w.Vitals.restore_energy(a,0.45);return true
 if w.Profiles.aquatic_resident(a):
  var route:Array=w.Courtship.water_path(w,w.pos(a.cell),goal)
  if not route.is_empty():return w.Motor.queue_ground(w,a,route[0],"swim")
 else:
  w.approach(a,{"id":"","goal":goal},"fly" if w.Profiles.flies(a) else "crawl")
  if a.has("rt_space") or a.has("rt_walk") or w.pos(a.cell)==goal:return true
 return false
static func ready(w,a:Dictionary)->bool:
 return a.has("region_journey") and portable(w,a) and int(a.region_journey.until)>=w.minute and w.pos(a.cell)==w.pos(a.region_journey.goal) and at_edge(w,a,w.pos(a.cell),delta(a.region_journey.from,a.region_journey.to)) and w.Motor.point(a).distance_to(Vector2(w.pos(a.cell)*32))<0.1
static func arrival(w,a:Dictionary,d:Vector2i,along:float)->Vector2i:
 var extent:int=w.map_height if d.x!=0 else w.map_width
 var base:=clampi(roundi(along*float(extent-1)),0,extent-1)
 var context:Dictionary={}
 for radius in range(13):
  for sign in ([1] if radius==0 else [-1,1]):
   var v:int=base+radius*int(sign)
   if v<0 or v>=extent:continue
   var q:=edge_cell(w,a,-d,v)
   if w.Profiles.aquatic_resident(a):
    if not w.Entities.liquid_at(w,q) or not w.Entities.Basins.supports(w,a,q) or w.Entities.Basins.medium(w,q)!="marine":continue
   elif not w.walkable(q):continue
   if context.is_empty():context=w.SpatialMotion.landing_search_context(w,a)
   if w.SpatialMotion.landing_clear(w,a,q,context):return q
 return Vector2i(-1,-1)
