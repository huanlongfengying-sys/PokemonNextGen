extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const Channels=preload("res://runtime/ecology/ecology_water_channels.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
## A migration is an ordinary physical journey to an adjacent boundary.
## The region coordinator alone commits the cross-map ownership transfer.
static func portable(w,a:Dictionary)->bool:
 # A human's independent trainer bag must move atomically with the actor.
 # Keep it local until the regional transfer owner supports that bundle.
 if a.get("species_id","")=="HUMAN":return false
 if not w.Profiles.mobile(a) or a.get("custody","")!="wild" or not w.Profiles.stage(a,"adult") or a.hp<=0 or not w.Trainer.quiet(w,a) or w.Defense.active(a):return false
 if a.has("bird_home") and w.Birds.dependent(a):return false
 var records:Array=w.animals.values()
 if "habitat_records" in w:records.append_array(w.habitat_records.values())
 if "detailed_records" in w:records.append_array(w.detailed_records.values())
 for other in records:
  # Free-spawning aquatic species have no nest attendance obligation.
  # Eggs remain where laid; they are not carried or made invulnerable.
  if other.alive and a.uid in other.get("parents",[]) and (w.Birds.dependent(other) or w.Rodents.dependent(other) or (other.is_egg and not w.Profiles.aquatic_resident(a))):return false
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
static func wet_edge(w,a:Dictionary,p:Vector2i,d:Vector2i,medium:String)->bool:
 # The center of a large body stops inland. The entire center-to-border
 # route must still be liquid and compatible, not just its final tile.
 if not at_edge(w,a,p,d):return false
 for i in range(edge_margin(w,a,d)+1):
  var q:=p+d*i
  if not w.Entities.liquid_at(w,q) or w.Entities.Basins.medium(w,q)!=medium or not w.Entities.Basins.supports(w,a,q):return false
 return true
static func valid(w,a:Dictionary,now:int)->bool:
 if a.has("last_region_move") and (not w.Combat.integral(a.last_region_move) or a.last_region_move<0 or a.last_region_move>now):return false
 if not a.has("region_journey"):return true
 var j:Variant=a.region_journey
 if not w.has_meta("region_id") or not j is Dictionary or j.size()!=5 or j.get("from")!=w.get_meta("region_id") or not Atlas.valid_id(j.get("to")) or a.get("custody")!="wild":return false
 var d:=delta(j.from,j.to)
 if absi(d.x)+absi(d.y)!=1 or not j.get("goal") is Array or j.goal.size()!=2 or not j.goal.all(func(v):return w.Combat.integral(v)) or not at_edge(w,a,w.pos(j.goal),d):return false
 return w.Combat.integral(j.get("started")) and w.Combat.integral(j.get("until")) and j.started>=0 and j.started<=now and j.until==j.started+360
# A seasonal journey is a rare existing movement transaction, not a
# population teleport. Warmth is compared to the actual destination atlas.
static func seasonal_due(w,a:Dictionary)->bool:
 if not w.has_meta("region_id") or a.has("underground") or w.Profiles.aquatic_resident(a) or not w.Profiles.stage(a,"adult") or not w.Profiles.mobile(a) or a.get("custody","")!="wild" or a.energy<55:return false
 var row:=Climate.daily(w);var t:int=posmod(int(w.minute),1440)
 if float(row.seasonal)>-0.45 or t<int(row.dawn) or t>=int(row.dawn)+60 or int(a.get("last_region_move",-10080))+4320>w.minute:return false
 var profile:Dictionary=w.Profiles.get_profile(a).get("thermal",{})
 return not profile.is_empty() and float(profile.ambient_weight)>=0.65 and (float(profile.optimum)-float(row.temperature))*float(profile.ambient_weight)>float(profile.tolerance)*0.8
static func climate_advantage(w,a:Dictionary,to:String)->float:
 if not Atlas.valid_id(to):return 0.0
 var row:=Climate.daily(w)
 if float(row.seasonal)>-0.45:return 0.0
 var p:Dictionary=w.Profiles.get_profile(a).get("thermal",{})
 if p.is_empty() or float(p.ambient_weight)<0.65:return 0.0
 var current:float=float(row.temperature)
 var spec:=Atlas.tile(to);var target:float=Climate.day_data(spec,int(spec.seed),int(w.minute/1440)).temperature
 var ideal:float=p.optimum
 return absf(ideal-current)-absf(ideal-target)
# The last actual regional receipt is geographic memory, not a population
# cap. An unexamined arrival strip is not evidence that an entire region
# is depleted. Use the existing 12-cell local food search scale.
const ARRIVAL_SURVEY_RADIUS:=12
const RECENT_REGION_MINUTES:=1440
static func entry_depth(w,a:Dictionary,q:Vector2i)->int:
 var arrival:Dictionary=a.get("regional_arrival",{})
 var current:String=w.get_meta("region_id","")
 if arrival.is_empty() or not Atlas.valid_id(current) or not Atlas.valid_id(arrival.get("from")):return ARRIVAL_SURVEY_RADIUS
 var d:=delta(arrival.from,current)
 var edge:=edge_cell(w,a,-d,q.y if d.x!=0 else q.x)
 return maxi(0,(q.x-edge.x)*d.x+(q.y-edge.y)*d.y)
static func needs_arrival_survey(w,a:Dictionary)->bool:
 var arrival:Dictionary=a.get("regional_arrival",{})
 return not arrival.is_empty() and w.minute-int(arrival.minute)<RECENT_REGION_MINUTES and entry_depth(w,a,w.pos(a.cell))<ARRIVAL_SURVEY_RADIUS and (a.hunger>=70 or a.thirst>=75)
static func return_penalty(w,a:Dictionary,to:String)->float:
 # Prior departures are receipts of unmet personal needs, not omniscient
 # claims about present regional resources. Decay the evidence over two days.
 var penalty:=0.0
 for m in a.get("memories",[]):
  if m.get("kind")!="regional_transfer_in" or m.get("data",{}).get("from","")!=to:continue
  var elapsed:int=w.minute-int(m.minute)
  if elapsed>=2880 or elapsed<0:continue
  var data:Dictionary=m.data
  var unmet:=maxf(float(data.get("hunger",70.0)) if a.hunger>=70 else 0.0,float(data.get("thirst",75.0)) if a.thirst>=75 else 0.0)
  penalty=maxf(penalty,maxf(0.0,unmet-45.0)*1.5*(1.0-float(elapsed)/2880.0))
 return penalty
static func reverse_edge(w,a:Dictionary,to:String)->bool:
 return needs_arrival_survey(w,a) and a.get("regional_arrival",{}).get("from","")==to
static func survey_candidates(w,a:Dictionary,dist:Dictionary)->Array:
 var here:Vector2i=w.pos(a.cell);var current:=entry_depth(w,a,here);var rows:Array=[]
 for q in dist:
  var steps:int=w.distance(here,q)
  if steps<2 or steps>ARRIVAL_SURVEY_RADIUS or entry_depth(w,a,q)<=current:continue
  rows.append({"goal":q,"score":float(entry_depth(w,a,q))*4.0-float(steps)})
 rows.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else str(x.goal)<str(y.goal))
 return rows
static func survey_native(w,a:Dictionary)->bool:
 if not needs_arrival_survey(w,a):return false
 var here:Vector2i=w.pos(a.cell);var wet:bool=w.Profiles.aquatic_resident(a)
 var blocked:Dictionary=w.ground_blockers(a.uid)
 if not wet:blocked.merge(w.SpatialMotion.ground_mask(w,a,true),true)
 var dist:Dictionary=Reach.water_routes(w,here,blocked,ARRIVAL_SURVEY_RADIUS,a) if wet else Reach.distances(w,here,ARRIVAL_SURVEY_RADIUS,blocked)
 for row in survey_candidates(w,a,dist).slice(0,8):
  if w.FoodSearch.rejected(w,a,"",row.goal):continue
  if w.FoodSearch.navigate_to(w,a,row.goal):
   w.event("regional_arrival_survey",a.uid,{"from":w.xy(here),"goal":w.xy(row.goal),"previous":a.regional_arrival.from});return true
 return false
static func choose(w,a:Dictionary,seasonal:bool=false,allow_reverse:bool=false)->Dictionary:
 var here:Vector2i=w.pos(a.cell);var from:String=w.get_meta("region_id")
 var profile:Dictionary=w.Profiles.get_profile(a);var candidates:Array=[]
 var context:Dictionary={}
 var wet:bool=w.Profiles.aquatic_resident(a)
 var routes:Dictionary=Reach.water_routes(w,here,w.ground_blockers(a.uid),64,a) if wet else {}
 var medium:String=w.Entities.Basins.medium(w,here) if wet else ""
 for d in w.DIRS:
  var to:=Atlas.neighbor(from,d)
  if to=="" or (not allow_reverse and reverse_edge(w,a,to)):continue
  var spec:=Atlas.tile(to,Atlas.SEED,w.totals.get(Atlas.GEOGRAPHY,false))
  var warmth:=climate_advantage(w,a,to) if seasonal else 0.0
  if seasonal and a.hunger<70 and a.thirst<75 and warmth<1.0:continue
  var along:int=here.y if d.x!=0 else here.x
  if wet and medium=="fresh":
   var fraction:=Channels.border_fraction(from,d)
   if fraction<0:continue
   var edge:=Channels.boundary(w,d,fraction)
   along=edge.y if d.x!=0 else edge.x
  elif wet and spec.biome not in ["coast","ocean"]:continue
  for offset in ([0,-1,1] if wet and medium=="fresh" else [0,-2,2,-5,5,-9,9]):
   var v:int=along+offset
   var q:=edge_cell(w,a,d,v)
   if not w.inside(q) or w.distance(here,q)>48:continue
   if wet:
    if not routes.has(q) or not wet_edge(w,a,q,d,medium):continue
   elif not w.Entities.surface_passable(w,a,q):continue
   if q!=here:
    if context.is_empty():context=w.SpatialMotion.landing_search_context(w,a)
    if not w.SpatialMotion.landing_clear(w,a,q,context):continue
   var score:float=(float(Reach.path_from(routes,here,q).size()) if wet else float(w.distance(here,q)))-warmth*3.0+return_penalty(w,a,to)
   if w.Defense.relocation_due(w,a):
    score+=w.Defense.departure_risk(w,a,here,d)+w.Defense.risk_cost(w,a,q)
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
 if a.hunger>=85 and w.FoodSearch.failures(a).size()>=2:return true
 if w.Profiles.aquatic_resident(a):return a.hunger>=70 or (a.thirst>=75 and int(w.Entities.Basins.at(w,w.pos(a.cell)).get("stock",0))<=0)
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
 var rate:float=maxf(0.01,w.Profiles.Size.hunger_step(profile))
 var water_first:bool=a.thirst>=75 and (a.hunger<70 or (95.0-float(a.thirst))/0.22<=(95.0-float(a.hunger))/rate)
 if water_first:
  if w.Profiles.aquatic_resident(a):
   var pond:Dictionary=w.Entities.Basins.at(w,w.pos(a.cell))
   if not pond.is_empty() and pond.stock>0 and w.Entities.Basins.supports(w,a,w.pos(a.cell)):return "water"
  elif not w.nearest(a,"water",true).is_empty():return "water"
 elif a.hunger>=70 and profile.get("diet","") in ["tree","flower","seed","grass"] and not w.Profiles.aquatic_resident(a):
  if not w.nearest(a,str(profile.diet),true).is_empty():return str(profile.diet)
 return ""
static func local_intake(w,a:Dictionary,wide:bool=false)->bool:
 # Search real food when waiting at an exit; never report generic
 # exploration or recovery as a discovered supply.
 if w.expanded_formal_kanto:return w.FoodSearch.nutrition_job(w,a,not wide,false)
 if not w.Profiles.aquatic_resident(a):return w.FoodSearch.nutrition_job(w,a,true)
 if a.thirst>=60 and (a.hunger<45 or w.FoodSearch.water_first(w,a)):
  var old:float=a.thirst;w.drink(a)
  if a.thirst<old:return true
 if a.hunger<45 and not w.Entities.More.water_food_due(w,a):return false
 if a.has("bird_hunt") and w.Birds.hunt_tick(w,a,false):return true
 if w.Meat.forage(w,a) or w.Entities.More.forage_water(w,a):return true
 return w.Profiles.hunts(a) and w.Birds.hunt_tick(w,a,false)
static func tick(w,a:Dictionary)->bool:
 if not w.has_meta("region_id") or not w.get_meta("regional_migration_enabled",false):return false
 # Completed physical departure belongs to the transfer owner, not to
 # another local resource choice while the destination catches up.
 if ready(w,a):
  a.activity="rest";w.Vitals.restore_energy(a,0.45);return true
 # Do not scan every other actor for a healthy individual on every tick.
 if not a.has("region_journey"):
  var seasonal:=seasonal_due(w,a)
  var danger:bool=w.Defense.relocation_due(w,a)
  if int(a.get("last_region_move",-1440))+360>w.minute or a.energy<25 or (a.hunger<70 and a.thirst<75 and not seasonal and not danger) or not w.optional_due(a,60):return false
  if not portable(w,a) or (not seasonal and not danger and not shortage(w,a)):return false
  # A history of unsuccessful searches is not proof that nearby food is
  # still unavailable. Attempt the same real intake owner before leaving.
  if w.expanded_formal_kanto and not seasonal and not danger and local_intake(w,a):return true
  var j:=choose(w,a,seasonal)
  if j.is_empty() and danger:
   # Inland prey can leave a risky patch before an exit is reachable.
   # Use the remembered sighting and normal navigation, never teleport.
   for i in range(a.memories.size()-1,-1,-1):
    var m:Dictionary=a.memories[i]
    if m.kind!="predator_sighted" or m.data.get("region")!=w.get_meta("region_id","") or w.minute-int(m.minute)>=w.Defense.RISK_MEMORY_MINUTES:continue
    var goal:Vector2i=w.Defense.escape_goal(w,a,w.pos(m.data.cell))
    if goal!=w.pos(a.cell) and w.FoodSearch.navigate_to(w,a,goal):return true
    break
  if j.is_empty() and needs_arrival_survey(w,a):
   if survey_native(w,a):return true
   # A truly constrained coastal/cave-border body must not be imprisoned
   # by the survey preference. Only after the legal survey fails may it
   # return, and only for an actual critical need.
   if a.hunger>=95 or a.thirst>=95:j=choose(w,a,seasonal,true)
  if j.is_empty():return false
  a.region_journey=j
  w.event("regional_migration_started",a.uid,j)
  if danger:w.Defense.remember_relocation(w,a,j)
 elif not portable(w,a):return false
 else:
  var edge_wait:bool=w.pos(a.cell)==w.pos(a.region_journey.goal)
  if w.expanded_formal_kanto and (edge_wait or w.optional_due(a,15)):
   var hunger:float=a.hunger;var thirst:float=a.thirst
   if local_intake(w,a,edge_wait and (a.hunger>=85 or a.thirst>=85)):
    if a.hunger>=hunger and a.thirst>=thirst:return true
    if w.Defense.relocation_due(w,a):return true
    var old:Dictionary=a.region_journey
    a.erase("region_journey")
    w.event("regional_migration_reconsidered",a.uid,{"to":old.to,"supply":"local_intake_job"})
    return true
  # A paused migration still owns its destination but cannot bypass the
  # real recovery budget between periodic supply checks.
  if w.expanded_formal_kanto and w.FoodSearch.recover_budget(w,a):return true
  var supply:="" if w.Profiles.aquatic_resident(a) else newly_available_supply(w,a)
  if supply!="" and a.hunger<55 and a.thirst<60 and not w.Defense.relocation_due(w,a):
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
 if w.expanded_formal_kanto and w.FoodSearch.navigate_to(w,a,goal):return true
 if w.Profiles.aquatic_resident(a):
  var here:Vector2i=w.pos(a.cell)
  var route:=Reach.path_from(Reach.water_routes(w,here,w.ground_blockers(a.uid),64,a),here,goal)
  if not route.is_empty():return w.Motor.queue_ground(w,a,route[0],"swim")
 else:
  w.approach(a,{"id":"","goal":goal},"fly" if w.Profiles.flies(a) else "crawl")
  if a.has("rt_space") or a.has("rt_walk") or w.pos(a.cell)==goal:return true
 return false
static func ready(w,a:Dictionary)->bool:
 if not a.has("region_journey") or not a.get("alive",false) or a.get("is_egg",false) or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"):return false
 var p:Vector2i=w.pos(a.cell);var d:=delta(a.region_journey.from,a.region_journey.to)
 if p!=w.pos(a.region_journey.goal) or not at_edge(w,a,p,d) or w.Motor.point(a).distance_to(Vector2(p*32))>=0.1 or not portable(w,a):return false
 if w.Profiles.aquatic_resident(a):return wet_edge(w,a,p,d,w.Entities.Basins.medium(w,p))
 return true
static func arrival(w,a:Dictionary,d:Vector2i,along:float,medium:String="marine")->Vector2i:
 var extent:int=w.map_height if d.x!=0 else w.map_width
 var base:=clampi(roundi(along*float(extent-1)),0,extent-1)
 var radius_limit:=13
 if w.Profiles.aquatic_resident(a) and medium=="fresh":
  var fraction:=Channels.border_fraction(str(w.get_meta("region_id","")),-d)
  if fraction<0 or absf(along-fraction)>0.025:return Vector2i(-1,-1)
  base=roundi(fraction*float(extent-1));radius_limit=2
 var context:Dictionary={}
 for radius in range(radius_limit):
  for sign in ([1] if radius==0 else [-1,1]):
   var v:int=base+radius*int(sign)
   if v<0 or v>=extent:continue
   var q:=edge_cell(w,a,-d,v)
   if w.Profiles.aquatic_resident(a):
    if not wet_edge(w,a,q,-d,medium):continue
   elif not w.Entities.surface_passable(w,a,q):continue
   elif w.Profiles.capability(a,"surface_swim") and medium=="swimming":
    if not w.Entities.surface_swimming(w,a,q):continue
    var clear:=true
    for i in range(edge_margin(w,a,-d)+1):
     if not w.Entities.surface_swimming(w,a,q-d*i):clear=false;break
    if not clear:continue
   if context.is_empty():context=w.SpatialMotion.landing_search_context(w,a)
   if w.SpatialMotion.landing_clear(w,a,q,context):return q
 return Vector2i(-1,-1)
