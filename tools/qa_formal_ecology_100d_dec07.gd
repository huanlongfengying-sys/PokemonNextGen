extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const DAYS:=100
var model:Variant
var counts:Dictionary={}
var deaths:Dictionary={}
var meals:Dictionary={}
var initial_families:Dictionary={}
var severe:Dictionary={}
var born:Dictionary={}
var second_generation:=0
var initial:=0
var initial_births:=0
var initial_deaths:=0
var start_minute:=0
var aquatic_meals:Dictionary={}
var aquatic_deaths:Dictionary={}
var start_ms:=0
var invalid:Array=[]
var regional_game:Variant
var migrated_in:=0
var migrated_out:=0
func live_ids(w)->Dictionary:
 var ids:Dictionary={}
 for a in w.animals.values():
  if a.alive:ids[a.uid]=true
 return ids
func regional_step(w):
 var before:=live_ids(w)
 regional_game.pump_region_migration(0.3)
 while not regional_game.region_wild_pending.is_empty():
  regional_game.pump_wild_transition()
 var next=regional_game.ecology
 if next!=w:
  var after:=live_ids(next)
  for uid in before:
   if not after.has(uid):migrated_out+=1
  for uid in after:
   if not before.has(uid):migrated_in+=1
  if w.ecology_receipt.is_connected(receipt):w.ecology_receipt.disconnect(receipt)
  model=next;next.ecology_receipt.connect(receipt)
 regional_game.pump_region_background(0.35)
 return next
func regional_status(w)->Dictionary:
 var lag:=0
 for id in regional_game.region_dormant:
  lag=maxi(lag,S.clock(w)-int(regional_game.region_clock_cache.get(id,regional_game.region_epoch)))
 return {"regions":1+regional_game.region_dormant.size(),"active_in":migrated_in,"active_out":migrated_out,"remote_transfers":regional_game.region_remote_transfers,"rejections":regional_game.region_remote_rejections,"background_commits":regional_game.region_background_commits,"background_failures":regional_game.region_background_failures,"max_clock_lag":lag}
func _initialize()->void:call_deferred("run")
func receipt(e:Dictionary)->void:
 var k:String=e.kind
 if k in ["forage_patrol_started","forage_search_started","home_range_shifted","individual_range_relocated","hunt_contact_started"]:counts[k]=int(counts.get(k,0))+1
 if k in ["egg_laid","hatch","evolution","death","hunt_started","hunt_ended","hunt_kill","meat_eaten","eat_leaf","eat_seed","nectar","drink","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","waste_eaten","feed_chick","fruit_ripened","plant_germinated","breeding_attempt","courtship_completed","competition_warning","tribe_conflict_ended","aquatic_grazed"]:
  counts[k]=int(counts.get(k,0))+1
 var a:Dictionary=model.animals.get(e.uid,{})
 var species:String=a.get("species_id",e.data.get("species","unknown"))
 if k=="aquatic_grazed":
  var food:String=e.data.get("food_kind","unknown")
  aquatic_meals[food]=int(aquatic_meals.get(food,0))+int(e.data.get("amount",0))
 if k=="egg_laid":
  if e.data.get("parents",[]).any(func(uid):return born.has(uid)):second_generation+=1
  born[e.uid]=true
 if k=="death":
  var reason:String=species+":"+str(e.data.get("cause","unknown"))
  deaths[reason]=int(deaths.get(reason,0))+1
  if model.Profiles.aquatic_resident(a):aquatic_deaths[reason]=int(aquatic_deaths.get(reason,0))+1
  print("DEATH100 ",JSON.stringify({"minute":e.minute,"uid":e.uid,"species":species,"cause":e.data.get("cause","unknown"),"hunger":a.get("hunger",0),"thirst":a.get("thirst",0),"activity":a.get("activity","")}))
 if k in ["meat_eaten","eat_leaf","eat_seed","nectar","drink","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","waste_eaten","feed_chick"]:
  var row:Dictionary=meals.get(species,{})
  row[k]=int(row.get(k,0))+1;meals[species]=row
func observe(w)->void:
 for a in w.animals.values():
  if not a.alive or a.is_egg:continue
  var key:String=a.species_id
  var row:Dictionary=severe.get(key,{"hunger_minutes":0,"thirst_minutes":0})
  if a.hunger>=95:row.hunger_minutes+=5
  if a.thirst>=95:row.thirst_minutes+=5
  if row.hunger_minutes>0 or row.thirst_minutes>0:severe[key]=row
func report(w,validate:bool)->Dictionary:
 var live:=0;var eggs:=0;var families:Dictionary={};var species:Dictionary={};var stocks:Dictionary={};var fruit:=0;var bounds:=true
 var knowledge:Dictionary={"food":0,"water":0,"prey":0,"scout":0,"reliable_habitat":0}
 for a in w.animals.values():
  if not a.alive:continue
  live+=1;eggs+=int(a.is_egg)
  for kind in ["food","water","prey","scout"]:
   if not w.FoodSearch.recall(w,a,kind).is_empty():knowledge[kind]+=1
  if w.FoodSearch.habitat_evidence(w,a,w.pos(a.cell)):knowledge.reliable_habitat+=1
  var f:String=w.PopulationLimit.family(w,a)
  families[f]=int(families.get(f,0))+1;species[a.species_id]=int(species.get(a.species_id,0))+1
 for r in w.resources.values():
  stocks[r.kind]=int(stocks.get(r.kind,0))+int(r.stock)
  fruit+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
  if r.stock<0 or r.stock>r.capacity:bounds=false
 var lost:Array=[]
 for f in initial_families:
  if not families.has(f):lost.append(f)
 var checks:Dictionary={"bounds":bounds,"population_balance":live==initial+int(w.totals.births)-initial_births-int(w.totals.deaths)+initial_deaths+migrated_in-migrated_out}
 if validate:
  checks.water=w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells)
  checks.meat=w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute)
  var residue_owners:Dictionary=w.animals.duplicate();residue_owners.merge(w.population_retired,false)
  checks.residue=w.Waste.valid(residue_owners,w.soil,w.totals,w.environment_enabled)
  checks.materials=w.Materials.valid_balance(w,w.animals,w.caves,w.totals)
  checks.ambient=w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves)
  for k in checks:
   if not checks[k]:invalid.append({"minute":w.minute,"check":k})
 return {"minute":w.minute,"day":float(w.minute-start_minute)/1440.0,"living":live,"eggs":eggs,"family_count":families.size(),"lost_families":lost,"species":species,"stocks":stocks,"fruit":fruit,"counts":counts,"knowledge":knowledge,"deaths":deaths,"aquatic_meals":aquatic_meals,"aquatic_deaths":aquatic_deaths,"severe":severe,"second_generation_eggs":second_generation,"checks":checks,"regional":regional_status(w),"wall_ms":Time.get_ticks_msec()-start_ms}
func run()->void:
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
 var rows:=Store.new(Store.FORMAL_PATH).candidates()
 if rows.is_empty() or not game.apply_snapshot(rows[0].state):print("ECOLOGY100_OFFICIAL_LOAD_FAIL");quit(2);return
 game.set_process(false);game.region_async_enabled=false;regional_game=game
 var w=game.ecology
 if w==null or not w.initialized or w.animals.is_empty():print("ECOLOGY100_SETUP_FAIL");quit(2);return
 model=w;initial=w.animals.values().filter(func(a):return a.alive).size()
 initial_births=int(w.totals.births);initial_deaths=int(w.totals.deaths);start_minute=w.minute
 var components:int=w.Entities.Basins.components(w,w.water_cells).size()
 if components!=1:print("ECOLOGY100_RIVER_NOT_CONNECTED ",components);quit(2);return
 for a in w.animals.values():
  if a.alive:initial_families[w.PopulationLimit.family(w,a)]=true
 w.ecology_receipt.connect(receipt)
 start_ms=Time.get_ticks_msec();var start:int=w.minute;var goal:int=start+DAYS*1440;var last:=start;var heartbeat:=start_ms
 print("ECOLOGY100_START ",JSON.stringify({"revision":rows[0].revision,"region":game.region_active,"target_days":DAYS,"initial":initial,"families":initial_families.size(),"map":[w.map_width,w.map_height],"water_components":components,"start":start,"target":goal,"remote_span":w.get_meta("remote_event_span",0),"autosave":game.autosave_enabled,"initial_report":report(w,true)}))
 # Fixed production clock and all biology transactions; never jump minutes.
 while w.minute<goal:
  var remain:int=mini(240,w.realtime_clock_steps()-w.rt_subtick)
  w.advance_realtime(maxf(w.Motor.DT,float(remain)*w.Motor.DT-w.rt_fraction),0,remain)
  if w.minute>last and not w.biology_pending():
   observe(w);last=w.minute
   w=regional_step(w)
   if (last-start)%1440==0:print("ECOLOGY100_DAY ",JSON.stringify(report(w,true)))
  if Time.get_ticks_msec()-heartbeat>=10000:
   heartbeat=Time.get_ticks_msec();print("ECOLOGY100_HEARTBEAT ",JSON.stringify(report(w,false)));await process_frame
 while w.biology_pending():w.advance_biology(0)
 var final:=report(w,true)
 final.complete=w.minute==goal and not w.biology_pending()
 final.initial=initial;final.meals=meals;final.invalid=invalid
 final.restore=S.restore_native(game.region_active,JSON.parse_string(JSON.stringify(w.snapshot())),w.get_meta("regional_known_ids",{}))!=null
 print("ECOLOGY100_RESULT ",JSON.stringify(final))
 root.remove_child(game);game.free();model=null;regional_game=null
 quit(0 if final.complete and final.restore and invalid.is_empty() and final.lost_families.is_empty() and severe.is_empty() and second_generation>0 and final.regional.background_failures==0 and final.regional.max_clock_lag==0 else 1)
