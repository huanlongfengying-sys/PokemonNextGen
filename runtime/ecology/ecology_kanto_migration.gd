extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const Channels=preload("res://runtime/ecology/ecology_water_channels.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const FoodSearch=preload("res://runtime/ecology/ecology_food_search.gd")
## A migration is an ordinary physical journey to an adjacent boundary.
## The region coordinator alone commits the cross-map ownership transfer.
# Travelling trainers retain their original career and actual packed
# companions. A public gym/league employee is not a roaming rival.
static func travelling_trainer(w,a:Dictionary)->bool:
 if a.get("species_id","")!="HUMAN" or a.get("player_avatar",false) or not a.has("human_mind"):return false
 var A=w.HumanNPC.Adventure
 return A.room(w,a).is_empty() and not A.committed(w,a) and not w.Trainer.team(w,w.HumanNPC.owner(a)).is_empty()
# A known rival can only follow an edge actually seen at departure.
# Store the observed region in the existing bounded human memory.
static func observe_rival_departure(w,a:Dictionary,hero:Dictionary,to:String)->bool:
 if not travelling_trainer(w,a) or w.HumanNPC.Adventure.rivalry_score(a,hero)<=0 or not w.Defense.human_visible(w,a,hero):return false
 var from:String=w.get_meta("region_id","")
 if not Atlas.valid_id(to) or not at_edge(w,hero,w.pos(hero.cell),delta(from,to)):return false
 w.HumanNPC.Brain.remember(a.human_mind,"rival_destination:"+to,true,from,w.minute)
 w.event("rival_departure_witnessed",a.uid,{"other":hero.uid,"to":to})
 return true
static func rival_destination(w,a:Dictionary)->String:
 var here:String=w.get_meta("region_id","")
 for i in range(a.human_mind.memories.size()-1,-1,-1):
  var m:Dictionary=a.human_mind.memories[i]
  if w.minute-int(m.minute)>1440:break
  if m.ok and m.region==here and m.task.begins_with("rival_destination:"):
   var to:String=m.task.trim_prefix("rival_destination:")
   if Atlas.valid_id(to) and delta(here,to).length_squared()==1:return to
 return ""
static func packed_party(w,a:Dictionary)->bool:
 var owner:String=w.HumanNPC.owner(a)
 for table in [w.animals,w.get("habitat_records") if "habitat_records" in w else {},w.get("detailed_records") if "detailed_records" in w else {}]:
  for p in table.values():
   if p.get("trainer_id","")!=owner:continue
   if not p.alive or not w.Trainer.contained(p) or p.has("battle_transform") or w.duel_of(p.uid)!="":return false
 return true
static func portable(w,a:Dictionary)->bool:
 if a.get("species_id","")=="HUMAN":
  if a.get("player_avatar",false) or w.Profiles.HumanSpecies.child(a) or a.get("human_mind",{}).has("family_expectation") or not a.get("human_job",{}).is_empty() or a.get("human_mind",{}).has("procurement") or a.get("human_mind",{}).has("employment") or a.get("human_mind",{}).get("aim")!="market_travel":return false
  var owner:String=w.HumanNPC.owner(a)
  if not w.trainers.has(owner):return false
  var group:String=w.Tribes.group_of(w,a.uid)
  if group!="" and w.tribes[group].leader==a.uid:return false
  var traveller:=travelling_trainer(w,a)
  if traveller and not packed_party(w,a):return false
  if w.HumanNPC.Adventure.committed(w,a):return false
  for table in [w.animals,w.get("habitat_records") if "habitat_records" in w else {},w.get("detailed_records") if "detailed_records" in w else {}]:
   if table.values().any(func(other):return (not traveller and other.get("trainer_id","")==owner) or (other.alive and other.get("human_mind",{}).get("family_expectation",{}).get("partner","")==a.uid)):return false
 if not w.Profiles.mobile(a) or a.get("custody","")!="wild" or not w.Profiles.stage(a,"adult") or a.hp<=0 or not w.Trainer.quiet(w,a) or w.Defense.active(a):return false
 if a.has("bird_home") and w.Birds.dependent(a):return false
 var records:Array=w.animals.values()
 if "habitat_records" in w:records.append_array(w.habitat_records.values())
 if "detailed_records" in w:records.append_array(w.detailed_records.values())
 for other in records:
  # Free-spawning aquatic species have no nest attendance obligation.
  # Eggs remain where laid; they are not carried or made invulnerable.
  if other.alive and a.uid in other.get("parents",[]) and (w.Profiles.HumanSpecies.child(other) or w.Birds.dependent(other) or w.Rodents.dependent(other) or (other.is_egg and not w.Profiles.aquatic_resident(a))):return false
 return true
# The witnessed edge is an ordinary journey. Its reason lives in the
# existing bounded memory, not a separate global pursuit scheduler.
static func pursuit_memory(a:Dictionary)->Dictionary:
 var j:Dictionary=a.get("region_journey",{})
 if j.is_empty():return {}
 for i in range(a.memories.size()-1,-1,-1):
  var m:Dictionary=a.memories[i]
  if int(m.minute)<int(j.started):break
  if m.kind in ["revenge_departure","reunion_departure"] and int(m.minute)==int(j.started) and m.data.get("from")==j.from and m.data.get("to")==j.to and m.data.get("goal")==j.goal:return m
 return {}
static func pursuit_abort(w,a:Dictionary,m:Dictionary)->bool:
 if m.is_empty():return false
 var attitude:bool=w.Relations.interaction_attitude(a,m.data.trainer,w.minute)>=0 if m.kind=="revenge_departure" else not w.Experience.former_affection(w,a,m.data.trainer)
 return int(a.region_journey.until)<w.minute or a.hp<=0 or w.Vitals.percent(a)<65.0 or a.energy<25 or a.hunger>=80 or a.thirst>=75 or attitude
static func witnessed_departure(w,a:Dictionary,hero:Dictionary,to:String)->bool:
 var owner:String=w.HumanNPC.owner(hero)
 var reunion:bool=w.Experience.former_affection(w,a,owner)
 if a.has("region_journey") or not a.get("relationships",{}).has(owner) or not w.Defense.human_visible(w,a,hero):return false
 if reunion:
  if not w.Experience.social_available(w,a) or int(a.get("last_region_move",-1440))+360>w.minute:return false
 elif not w.Defense.vengeance(w,a,owner) or not w.Defense.can_confront_human(w,a,hero):return false
 if w.Profiles.aquatic_resident(a) or not portable(w,a):return false
 var from:String=w.get_meta("region_id","");var d:=delta(from,to)
 if not at_edge(w,hero,w.pos(hero.cell),d):return false
 var here:Vector2i=w.pos(a.cell);var target:Vector2i=w.pos(hero.cell)
 var along:int=target.y if d.x!=0 else target.x
 var context:Dictionary={}
 for offset in [0,-1,1,-2,2,-3,3]:
  var q:=edge_cell(w,a,d,along+offset)
  if not w.inside(q) or w.distance(here,q)>w.Defense.HUMAN_SIGHT+3 or not w.Entities.surface_passable(w,a,q):continue
  if q!=here:
   if context.is_empty():context=w.SpatialMotion.landing_search_context(w,a)
   if not w.SpatialMotion.landing_clear(w,a,q,context):continue
  a.region_journey={"from":from,"to":to,"goal":w.xy(q),"started":w.minute,"until":w.minute+360}
  var proof:Dictionary={"trainer":w.HumanNPC.owner(hero),"target":hero.uid,"from":from,"to":to,"goal":w.xy(q),"witness":hero.cell.duplicate()}
  var reason:="reunion_departure" if reunion else "revenge_departure"
  w.Relations.remember(a,{"kind":reason,"minute":w.minute,"data":proof})
  w.FoodSearch.abandon(a)
  w.event("regional_migration_started",a.uid,a.region_journey)
  w.event(reason,a.uid,proof)
  return true
 return false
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
 var spec:=Atlas.tile(to,Atlas.SEED,true,w.totals.get(Atlas.PlanGeo.VERSION,false));var target:float=Climate.day_data(spec,int(spec.seed),int(w.minute/1440)).temperature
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
## Atlas climate/shoreline is a broad habitat preference, not knowledge of
## individual stocked resources in an unexplored region.
static func water_preference(w,a:Dictionary,spec:Dictionary)->float:
 if a.thirst<65:return 0.0
 if w.Profiles.aquatic_resident(a):return 0.0
 var marine:float=float(spec.get("marine_fraction",0.95 if spec.biome=="ocean" else 0.35 if spec.biome=="coast" else 0.0))
 return float(spec.ponds)*0.08-36.0*marine*clampf((float(a.thirst)-65.0)/20.0,0.0,1.0)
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
# Static destinations only. Never inspect a remote actor, store or wallet.
# Retain the first physical exit per reachable service in road-distance order.
static func service_routes(w,region:String)->Array:
 var key:="service_routes_"+region.replace(",","_").replace("-","n")
 if w.has_meta(key):return w.get_meta(key)
 var roads=preload("res://runtime/ecology/ecology_kanto_transport.gd")
 var services=preload("res://runtime/ecology/ecology_kanto_services.gd")
 var queue:Array=[region];var first:Dictionary={};first[region]=""
 var plans:Dictionary={};var routes:Array=[];var cursor:=0
 while cursor<queue.size():
  var id:String=queue[cursor];cursor+=1
  var site:String=Atlas.Layout.site_at(Atlas.point(id))
  if not plans.has(site):plans[site]=services.plan(site)
  for row in plans[site].get(id,[]):
   if row.use in ["\u9053\u9986","\u8054\u76df","\u5546\u4e1a","\u5546\u573a","\u8865\u7ed9"]:
    routes.append({"site":site,"id":id,"exit":first[id],"use":row.use})
  for peer in roads.exits(id):
   if first.has(peer) or not Atlas.valid_id(peer) or delta(id,peer).length_squared()!=1:continue
   first[peer]=peer if id==region else first[id]
   queue.append(peer)
 w.set_meta(key,routes)
 return routes

# Only the seller's own completed trades reveal a destination price.
static func trade_routes(w,a:Dictionary,region:String)->Dictionary:
 var stock:Dictionary=w.HumanNPC.Settlement.inventory(w,a)
 var returns:Dictionary={}
 var seen:Dictionary={}
 for i in range(a.human_mind.memories.size()-1,-1,-1):
  var m:Dictionary=a.human_mind.memories[i]
  if not m.ok or m.region==region or not m.task.begins_with("sold:") or w.minute-int(m.minute)>2880:continue
  var price:Variant=m.get("price",0)
  if not (price is int or price is float) or price<=0 or price>999999999:continue
  var item:String=m.task.trim_prefix("sold:")
  var key:String=m.region+"|"+item
  if seen.has(key):continue
  seen[key]=true
  var units:int=w.HumanNPC.Settlement.commercial_offer(w,a,stock,item)
  if units<=0:continue
  var gain:int=int(price)-w.Trainer.trade_price(w,item,false)
  if gain>0:returns[m.region]=int(returns.get(m.region,0))+gain*units
 return returns

static func seeking_work(w,a:Dictionary)->bool:
 var mind:Dictionary=a.human_mind
 if mind.has("employment") or not a.human_job.is_empty():return false
 var region:String=w.get_meta("region_id","")
 var recent:=-1
 for i in range(mind.memories.size()-1,-1,-1):
  var m:Dictionary=mind.memories[i]
  if m.region!=region or w.minute-int(m.minute)>1440:continue
  if m.task.begins_with("career:"):return false
  if m.task!="no_vacancy":continue
  if recent<0:recent=int(m.minute)
  elif recent-int(m.minute)>=180:return true
 return false

static func travel_exit(w,a:Dictionary)->String:
 var region:String=w.get_meta("region_id","")
 if not Atlas.valid_id(region):return ""
 var touring:=travelling_trainer(w,a)
 if touring:
  var witnessed:=rival_destination(w,a)
  if witnessed!="":return witnessed
 var A=w.HumanNPC.Adventure
 var badges:Dictionary=A.progress(a).get("badges",{}) if touring else {}
 var fallback:=""
 var profits:Dictionary=trade_routes(w,a,region) if not touring else {}
 if not touring and profits.is_empty() and not seeking_work(w,a):return ""
 var best:=""
 var gain:=0.0
 for route in service_routes(w,region):
  if route.exit=="" or reverse_edge(w,a,route.exit):continue
  if touring:
   if route.use=="\u8054\u76df" and badges.size()==A.GYMS.size():return route.exit
   if route.use!="\u9053\u9986" or badges.has(route.site):continue
  elif route.use in ["\u9053\u9986","\u8054\u76df"]:continue
  if profits.has(route.id):
   var value:float=float(profits[route.id])/maxf(1.0,delta(region,route.id).length())
   if value>gain:gain=value;best=route.exit
  if fallback=="":fallback=route.exit
  if not a.human_mind.memories.any(func(m):return m.region==route.id and m.task=="market_arrival" and w.minute-int(m.minute)<2880):
   if profits.is_empty():return route.exit
 return best if best!="" else fallback

static func market_preference(w,a:Dictionary,to:String)->float:
 var site:String=Atlas.Layout.site_at(Atlas.point(to))
 if not travelling_trainer(w,a):
  return 16.0 if Atlas.Layout.SITES.get(site,{}).get("kind","")=="settlement" else 0.0
 var A=w.HumanNPC.Adventure
 var badges:Dictionary=A.progress(a).get("badges",{})
 return 24.0 if (site=="league" and badges.size()==A.GYMS.size()) or (A.GYMS.has(site) and not badges.has(site)) else 0.0

# Pick a real neighboring exit for an inland leg. Public geography can
# guide a journey, but says nothing about living staff or actual inventory.
static func inland_exit(w,a:Dictionary)->String:
 var region:String=w.get_meta("region_id","")
 if not Atlas.valid_id(region):return ""
 var here:Vector2i=w.pos(a.cell)
 var destination:=""
 var best:=INF
 for d in w.DIRS:
  var to:=Atlas.neighbor(region,d)
  if to=="" or reverse_edge(w,a,to):continue
  var q:=edge_cell(w,a,d,here.y if d.x!=0 else here.x)
  var cost:float=w.distance(here,q)-market_preference(w,a,to)+return_penalty(w,a,to)
  if cost<best:best=cost;destination=to
 return destination

static func travel_stock(w,a:Dictionary)->Dictionary:
 var npc=w.HumanNPC
 return npc.Brain.food_budget(w,a,npc.Settlement.free_stock(w,a,npc.E.counts(w,npc.owner(a))),npc.E.GOODS)

static func choose(w,a:Dictionary,seasonal:bool=false,allow_reverse:bool=false)->Dictionary:
 var here:Vector2i=w.pos(a.cell);var from:String=w.get_meta("region_id")
 var profile:Dictionary=w.Profiles.get_profile(a);var candidates:Array=[]
 var context:Dictionary={}
 var wet:bool=w.Profiles.aquatic_resident(a)
 var human:bool=a.get("species_id")=="HUMAN"
 var pursuit_to:String=travel_exit(w,a) if human else ""
 var routes:Dictionary=Reach.water_routes(w,here,w.ground_blockers(a.uid),64,a) if wet else {}
 var medium:String=w.Entities.Basins.medium(w,here) if wet else ""
 for d in w.DIRS:
  var to:=Atlas.neighbor(from,d)
  if to=="" or (not allow_reverse and reverse_edge(w,a,to)) or (pursuit_to!="" and to!=pursuit_to):continue
  var spec:=Atlas.tile(to,Atlas.SEED,w.totals.get(Atlas.GEOGRAPHY,false),w.totals.get(Atlas.PlanGeo.VERSION,false))
  var preference:=market_preference(w,a,to) if human and pursuit_to=="" else 0.0
  var warmth:=climate_advantage(w,a,to) if seasonal else 0.0
  if seasonal and a.hunger<70 and a.thirst<75 and warmth<1.0:continue
  var along:int=here.y if d.x!=0 else here.x
  if wet and medium=="fresh":
   var fraction:=Channels.border_fraction(from,d,w.totals.get(Atlas.PlanGeo.VERSION,false))
   if fraction<0:continue
   var edge:=Channels.boundary(w,d,fraction)
   along=edge.y if d.x!=0 else edge.x
  elif wet and spec.biome not in ["coast","ocean"] and float(spec.get("marine_fraction",0.0))<=0.0:continue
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
   if to==pursuit_to:score-=64.0
   score-=preference+water_preference(w,a,spec)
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
   if not pond.is_empty() and pond.stock>0 and w.SpecialFood.water_compatible(w,a,pond):return "water"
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
# A witnessed edge is useful only while it is remembered. Use the same
# actual distance and travel budget for preparation and admission.
static func market_distance(w,a:Dictionary)->int:
 var p:Vector2i=w.pos(a.cell)
 var to:=travel_exit(w,a)
 if to!="":
  var d:=delta(str(w.get_meta("region_id")),to)
  return w.distance(p,edge_cell(w,a,d,p.y if d.x!=0 else p.x))
 return mini(mini(p.x,p.y),mini(w.map_width-1-p.x,w.map_height-1-p.y))
static func market_due(w,a:Dictionary,respect_due:bool=true,require_provisions:bool=true,allow_inland:bool=false)->bool:
 if a.get("species_id","")!="HUMAN" or a.get("player_avatar",false) or not a.get("alive",false) or a.hp<=0 or a.hunger>=35 or a.thirst>=30 or a.energy<(65.0 if require_provisions else 50.0) or a.sleep_pressure>=50 or Climate.rest_window(w,a):return false
 if a.human_mind.has("personal_work") or a.human_mind.has("family_expectation") or not a.human_job.is_empty():return false
 var touring:=travelling_trainer(w,a)
 if not touring and (not w.HumanNPC.Adventure.room(w,a).is_empty() or w.HumanNPC.Adventure.committed(w,a)):return false
 var witnessed:bool=touring and rival_destination(w,a)!=""
 if not witnessed and a.human_mind.traits.ambition<0.55:return false
 if a.human_mind.has("procurement") or a.human_mind.has("employment") or w.minute-int(a.get("last_region_move",-1440))<(180 if witnessed else 1440) or respect_due and w.minute<int(a.human_due):return false
 if w.Defense.active(a) or w.duel_of(a.uid)!="":return false
 var distance:=market_distance(w,a)
 var seeking:bool=not touring and seeking_work(w,a)
 if distance>48 and not allow_inland:return false
 if require_provisions and not w.HumanNPC.Brain.travel_ready(w,a,travel_stock(w,a),mini(58,distance+10)):return false
 if seeking:return travel_exit(w,a)!="" and w.Trainer.team(w,w.HumanNPC.owner(a)).is_empty()
 var stock:Dictionary=w.HumanNPC.E.counts(w,w.HumanNPC.owner(a))
 if touring:
  var team:Array=w.Trainer.team(w,w.HumanNPC.owner(a))
  return not team.is_empty() and team.all(func(id):return w.animals.get(id,{}).get("hp",0)>0)
 var market=w.HumanNPC.Settlement
 var value:=0
 for item in stock:
  if item not in market.MATERIALS and item not in market.CAREER_SUPPLIES:continue
  value+=market.commercial_offer(w,a,stock,item)*w.Trainer.trade_price(w,item,false)
  if value>=100:return true
 return false
static func market_start(w,a:Dictionary,inland:bool=false)->bool:
 if not market_due(w,a,true,true,inland):return false
 var old:String=a.human_mind.aim
 a.human_mind.aim="market_travel"
 if not portable(w,a):
  a.human_mind.aim=old;return false
 return true
static func tick(w,a:Dictionary)->bool:
 if not w.has_meta("region_id") or not w.get_meta("regional_migration_enabled",false):return false
 var pursuit:=pursuit_memory(a)
 if pursuit_abort(w,a,pursuit):
  a.erase("region_journey");w.FoodSearch.abandon(a);a.last_region_move=w.minute
  w.event("reunion_abandoned" if pursuit.kind=="reunion_departure" else "revenge_abandoned",a.uid,{"to":pursuit.data.to});return false
 if expire(w,a):return false
 if a.get("species_id","")=="HUMAN":
  if a.get("player_avatar",false):return false
  if not a.has("region_journey"):
   if w.minute<int(a.human_due) or not w.HumanNPC.career_due(w,a):return false
   var previous:String=a.human_mind.aim
   if not market_start(w,a):return false
   var offer:=choose(w,a)
   if offer.is_empty():a.human_mind.aim=previous;a.human_mind.career_review=w.minute+60;return false
   # Admission must fund the chosen physical edge, including a detour
   # along a blocked border, not just the theoretical nearest edge.
   if not w.HumanNPC.Brain.travel_ready(w,a,travel_stock(w,a),w.distance(w.pos(a.cell),w.pos(offer.goal))+10):
    a.human_mind.aim=previous;return false
   a.region_journey=offer
   w.event("regional_migration_started",a.uid,offer)
  if a.hunger>=45 or a.thirst>=45 or a.energy<25 or Climate.rest_window(w,a):return false
  if not portable(w,a):return false
  if ready(w,a):a.activity="rest";return true
  return w.FoodSearch.navigate_to(w,a,w.pos(a.region_journey.goal))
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
    if m.kind not in ["predator_sighted","hazard_sighted"] or m.data.get("region")!=w.get_meta("region_id","") or w.minute-int(m.minute)>=w.Defense.RISK_MEMORY_MINUTES:continue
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
  if seasonal or w.Entities.Thermal.weather_risk(w,a):w.event("weather_escape_started",a.uid,{"weather":Climate.daily(w).weather,"cell":a.cell.duplicate(),"goal":j.goal.duplicate(),"to":j.to})
  if danger:w.Defense.remember_relocation(w,a,j)
 elif not portable(w,a):return false
 else:
  var edge_wait:bool=w.pos(a.cell)==w.pos(a.region_journey.goal)
  if pursuit.is_empty() and w.expanded_formal_kanto and (edge_wait or w.optional_due(a,15)):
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
  var supply:="" if not pursuit.is_empty() or w.Profiles.aquatic_resident(a) else newly_available_supply(w,a)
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
static func expire(w,a:Dictionary)->bool:
 var j:Dictionary=a.get("region_journey",{})
 if j.is_empty() or int(j.until)>=w.minute:return false
 var pursuit:=pursuit_memory(a)
 a.erase("region_journey");a.last_region_move=w.minute
 if a.get("species_id","")=="HUMAN" and a.human_mind.aim=="market_travel":a.human_mind.aim=""
 FoodSearch.abandon(a)
 if not pursuit.is_empty():w.event("reunion_abandoned" if pursuit.kind=="reunion_departure" else "revenge_abandoned",a.uid,{"to":pursuit.data.to})
 w.event("regional_migration_expired",a.uid,{"to":j.to,"goal":j.goal,"at":a.cell.duplicate(),"started":j.started})
 return true
## Serialized candidate filter. The native owner still validates geometry,
## medium, and dependencies before any transfer can change ownership.
static func departure_hint(a:Dictionary,minute:int)->bool:
 var j:Dictionary=a.get("region_journey",{})
 if j.is_empty() or not a.get("alive",false) or a.get("hp",0)<=0 or a.get("is_egg",false) or a.get("custody","")!="wild" or a.get("species_id","")=="HUMAN" and (a.get("player_avatar",false) or a.get("human_mind",{}).get("aim")!="market_travel" or not a.get("human_job",{}).is_empty()) or int(j.get("until",-1))<minute or a.cell!=j.get("goal",[]):return false
 if a.get("attached","")!="" or a.get("leisure_id","")!="" or a.get("play_partner","")!="" or not a.get("courtship",{}).is_empty():return false
 for k in ["underground","bird_carry","bird_hunt","material_job","material_carry","cave_food","meat_carry","caught_by","rt_air","rt_space","rt_walk","battle_transform","morph","body_shape"]:
  if a.has(k):return false
 var p:Variant=a.get("rt_position",[])
 if not p.is_empty() and Vector2(float(p[0]),float(p[1])).distance_to(Vector2(float(a.cell[0])*32,float(a.cell[1])*32))>=0.1:return false
 return true
static func ready(w,a:Dictionary)->bool:
 if not a.has("region_journey") or not a.get("alive",false) or a.get("is_egg",false) or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"):return false
 if int(a.region_journey.until)<w.minute:return false
 if pursuit_abort(w,a,pursuit_memory(a)):return false
 var p:Vector2i=w.pos(a.cell);var d:=delta(a.region_journey.from,a.region_journey.to)
 if p!=w.pos(a.region_journey.goal) or not at_edge(w,a,p,d) or w.Motor.point(a).distance_to(Vector2(p*32))>=0.1 or not portable(w,a):return false
 if w.Profiles.aquatic_resident(a):return wet_edge(w,a,p,d,w.Entities.Basins.medium(w,p))
 return true
static func arrival(w,a:Dictionary,d:Vector2i,along:float,medium:String="marine")->Vector2i:
 var extent:int=w.map_height if d.x!=0 else w.map_width
 var base:=clampi(roundi(along*float(extent-1)),0,extent-1)
 var radius_limit:=13
 if w.Profiles.aquatic_resident(a) and medium=="fresh":
  var fraction:=Channels.border_fraction(str(w.get_meta("region_id","")),-d,w.totals.get(Atlas.PlanGeo.VERSION,false))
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
