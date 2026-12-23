extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Avatar=preload("res://runtime/ecology/ecology_native_avatar.gd")
const Identity=preload("res://runtime/ecology/ecology_player_identity.gd")
const Skill=preload("res://runtime/ecology/ecology_human_skill.gd")
const Survival=preload("res://runtime/ecology/ecology_player_survival.gd")
const Equipment=preload("res://runtime/ecology/ecology_player_equipment.gd")
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
var deadline:int
func _initialize():call_deferred("run")
const CONTINUATION="res://qa_reports/adventure_natural_resume.json"
const CITY_CONTINUATION="res://qa_reports/pewter_city_resume.json"
const Transfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
func verify_continuation(saved:Dictionary)->bool:
 var visited:Array=saved.dormant.keys();visited.append(saved.region);visited.sort()
 var envelope:Dictionary={"version":3,"seed":Session.Atlas.SEED,"active":saved.region,"dormant":saved.dormant,"visited":visited,"epoch":0}
 return saved.state.animals.has(saved.uid) and Session.validate_envelope(envelope,saved.state)
func run():
 if "--verify-adventure" in OS.get_cmdline_user_args():
  var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(CONTINUATION))
  var ok:bool=saved is Dictionary and verify_continuation(saved)
  print("ADVENTURE_ENVELOPE_VALID ",ok)
  quit(0 if ok else 1);return
 if "--continue-city" in OS.get_cmdline_user_args():
  var path:String=CITY_CONTINUATION if FileAccess.file_exists(CITY_CONTINUATION) else CONTINUATION
  var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
  if not saved is Dictionary or not verify_continuation(saved):print("CITY_SOURCE_INVALID");quit(2);return
  var w=Session.restore_native(saved.region,saved.state,Session.known_ids(saved.state,saved.dormant))
  if w==null or not w.animals.has(saved.uid):quit(2);return
  if path==CITY_CONTINUATION and w.animals[saved.uid].alive:print("CITY_DEATH_PROOF_INVALID");quit(2);return
  observe_critical_city(w,saved.uid,saved.dormant,true);return
 if "--observe-critical-city" in OS.get_cmdline_user_args():
  var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(CONTINUATION))
  if not saved is Dictionary:quit(2);return
  var w=Session.restore_native(saved.region,saved.state,Session.known_ids(saved.state,saved.dormant))
  if w==null or not w.animals.has(saved.uid):quit(2);return
  observe_critical_city(w,saved.uid);return
 if "--continue-adventure" in OS.get_cmdline_user_args():
  if not FileAccess.file_exists(CONTINUATION):print("CONTINUATION_MISSING");quit(2);return
  var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(CONTINUATION))
  if not saved is Dictionary:quit(2);return
  var region:String=saved.region
  var w=Session.restore_native(region,saved.state,Session.known_ids(saved.state,saved.dormant))
  if w==null or not w.animals.has(saved.uid):print("CONTINUE_RESTORE_FAILED");quit(2);return
  if not w.animals[saved.uid].alive or w.Vitals.critical(w.animals[saved.uid],w):
   print("ADVENTURE_CRITICAL_OR_DEAD_NO_JOURNEY");quit(2);return
  journey(w,saved.uid,saved.dormant)
  return
 deadline=Time.get_ticks_msec()+85000
 # Exact new-world initializer used by the formal scene, no save access.
 var w=W.new()
 w.set_meta("region_id",Session.Atlas.ANCHOR);w.set_meta("regional_migration_enabled",true)
 w.configure_kanto_test_profile(true)
 w.formal_predation_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true
 w.bird_family_enabled=true;w.caves_enabled=true;w.environment_enabled=true;w.rodent_family_enabled=true
 w.setup()
 if not w.KantoTrialMap.install_founders(w):print("START_FAIL founders");quit(1);return
 var at:Vector2i=w.HumanNPC.Adventure.opening_cell(w)
 if at.x<0:print("START_FAIL no safe habitat");quit(1);return
 var uid:=Avatar.import_legacy(w,at,2,"",Identity.fresh(w),Skill.fresh(),Survival.fresh(),Equipment.fresh(),Brain.fresh())
 if uid=="":print("START_FAIL avatar");quit(1);return
 var hero:Dictionary=w.animals[uid]
 w.set_meta("direct_control_uid",uid)
 w.player_obstacle=at
 var who:String=w.Trainer.PLAYER
 var initial:int=w.Trainer.bag(w,who).quantity("POKEBALL")
 var start_clock:=Session.clock(w)
 print("NORMAL_START ",uid," at ",at," clock ",start_clock," party ",w.Trainer.team(w,who)," bag ",w.trainers[who].bag," wild ",w.animals.size()-1)
 var moves:=0;var throws:=0;var seen:Dictionary={};var attempted:Dictionary={}
 var goal:=Vector2i(-1,-1);var visited:Dictionary={}
 var start_energy:float=hero.energy
 while Time.get_ticks_msec()<deadline and hero.alive and hero.hp>0 and w.Trainer.team(w,who).is_empty() and throws<initial and moves<100:
  if w.biology_pending():
   w.advance_realtime(0.0,5000,240);continue
  if hero.has("rt_walk") or hero.has("rt_space") or hero.has("rt_air"):
   w.advance_realtime(w.Motor.DT*120,7000,120);continue
  var here:Vector2i=w.pos(hero.cell);w.player_obstacle=here;visited[here]=int(visited.get(here,0))+1
  var options:Array=[]
  var perception=w.Birds.Life.Perception
  for p in perception.candidates(w,hero,320.0):
   if p.species_id=="HUMAN" or p.custody!="wild" or p.is_egg or attempted.get(p.uid,0)>=2 or not p.alive or p.hp<=0:continue
   if not perception.direct(w,hero,p,320.0):continue
   seen[p.uid]=true
   if w.Trainer.capture_reason(w,who,here,p)=="":
    options.append({"uid":p.uid,"p":w.pos(p.cell),"d":w.distance(here,w.pos(p.cell)),"throw":true})
   elif not w.Profiles.aquatic_resident(p):
    options.append({"uid":p.uid,"p":w.pos(p.cell),"d":w.distance(here,w.pos(p.cell)),"throw":false})
  options.sort_custom(func(x,y):return x.throw if x.throw!=y.throw else x.d<y.d if x.d!=y.d else x.uid<y.uid)
  var did:=false
  for opt in options.slice(0,6):
   if opt.throw:
    var token:Dictionary=w.Trainer.begin_throw(w,who,here,opt.uid,"POKEBALL")
    if not token.ok:continue
    throws+=1;attempted[opt.uid]=int(attempted.get(opt.uid,0))+1
    # Incremental real paid projectile flight, the same public token,
    # sweep and settlement as the scene. All world clocks keep advancing.
    for k in range(6):w.advance_realtime(w.Motor.DT,0,1)
    w.Trainer.refresh_throw_aim(w,token)
    var point:Vector2=token.origin;var result:Dictionary={}
    for k in range(120):
     while w.biology_pending():w.advance_biology()
     var q:Vector2=point.move_toward(token.aim,180.0*w.Motor.DT)
     var hit:Dictionary=w.Trainer.ball_contact(w,token,point,q)
     if not hit.is_empty():
      result=w.Trainer.settle_throw(w,token,hit.uid==token.uid);break
     point=q
     if point.distance_to(token.aim)<0.01:result=w.Trainer.settle_throw(w,token,false);break
     w.advance_realtime(w.Motor.DT,0,1)
    if result.is_empty():result=w.Trainer.settle_throw(w,token,false)
    print("NATURAL_THROW ",opt.uid," ",result," clock ",Session.clock(w)," bag ",w.Trainer.bag(w,who).quantity("POKEBALL"))
    did=true;break
   var target:Vector2i=opt.p
   for d in w.DIRS:
    var q:Vector2i=target+d*2
    if not w.walkable(q) or q==here:continue
    var path:Array=w.route(here,q,false,w.ground_blockers(uid))
    if not path.is_empty() and w.Motor.queue_ground(w,hero,path[0],"crawl"):
     moves+=1;did=true;break
   if did:break
  if not did:
   if goal.x<0 or w.distance(here,goal)<=1:
    # Ordinary player chooses a visible local habitat, not hidden UID.
    var plants:Array=[]
    for id in w.indexed_resource_ids("grass",here,12):
     var q:Vector2i=w.pos(w.resources[id].cell)
     if w.distance(here,q)>=4 and w.distance(here,q)<=12 and not seen.has(id) and not visited.has(q):plants.append(q)
    plants.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
    goal=plants[0] if not plants.is_empty() else here+Vector2i(0,4)
    visited[goal]=1
   var path:Array=w.route(here,goal,false,w.ground_blockers(uid))
   if not path.is_empty() and w.Motor.queue_ground(w,hero,path[0],"crawl"):
    moves+=1
   else:
    seen[w.resource_at(goal)]=true;goal=Vector2i(-1,-1)
    w.advance_realtime(w.Motor.DT*120,7000,120)
  w.advance_realtime(w.Motor.DT*60,7000,60)
 while w.biology_pending():w.advance_biology()
 var team:Array=w.Trainer.team(w,who)
 print("NATURAL_RESULT ",JSON.stringify({"minute":w.minute,"clock":Session.clock(w),"initial_clock":start_clock,"moves":moves,"throws":throws,"starter_balls":initial,"remaining_balls":w.Trainer.bag(w,who).quantity("POKEBALL"),"team":team,"energy_before":start_energy,"energy_after":hero.energy,"seen":seen.size(),"badges":w.HumanNPC.Adventure.progress(hero).get("badges",{}).size()}))
 if team.is_empty():quit(2);return
 var saved:Dictionary=w.snapshot()
 var restored=Session.restore_native(Session.Atlas.ANCHOR,JSON.parse_string(JSON.stringify(saved)))
 print("NATURAL_RESTORE ",restored!=null and restored.Trainer.team(restored,who)==team)
 var valid:bool=restored!=null and restored.Trainer.team(restored,who)==team and initial-w.Trainer.bag(w,who).quantity("POKEBALL")==throws and Session.clock(w)>start_clock
 if not valid:quit(1);return
 if "--journey" not in OS.get_cmdline_user_args() and "--continue-adventure" not in OS.get_cmdline_user_args():quit(0);return
 # Continue the exact captured original, not a seeded party or supplies.
 w=restored;hero=w.animals[uid];w.set_meta("direct_control_uid",uid);w.set_meta("native_player_uid",uid)
 w.player_obstacle=w.pos(hero.cell)
 deadline=Time.get_ticks_msec()+65000
 var start_supply_clock:int=Session.clock(w)
 var start_cell:Vector2i=w.pos(hero.cell)
 var old_stock:Dictionary=w.Trainer.bag(w,who).snapshot()
 var old_energy:float=hero.energy
 var supply_actions:int=0
 var got_food:bool=false
 var released:bool=false
 var member:String=team[0]
 while Time.get_ticks_msec()<deadline and hero.alive and hero.hp>0 and supply_actions<60:
  if w.biology_pending():
   w.advance_realtime(0.0,5000,240);continue
  if hero.has("rt_walk") or hero.has("rt_space") or hero.has("rt_air"):
   w.advance_realtime(w.Motor.DT*120,7000,120);continue
  w.player_obstacle=w.pos(hero.cell)
  var reserve:Dictionary=w.HumanNPC.Brain.food_budget(w,hero,w.Trainer.bag(w,who).snapshot(),Equipment.GOODS)
  got_food=reserve.food>0.0
  if got_food and not released:
   released=w.Trainer.release_actor(w,who,w.pos(hero.cell),member)
   if released:w.Trainer.set_mode(w,who,member,"follow")
  if got_food and released and w.pos(hero.cell)!=start_cell:break
  if not got_food:
   if not w.HumanNPC.food_within(w,hero,48,true,20.0):
    print("NATURAL_SUPPLY_NO_REACHABLE_FOOD ",hero.cell," clock ",Session.clock(w));break
   supply_actions+=1
  elif released:
   for dir in w.DIRS:
    var q:Vector2i=w.pos(hero.cell)+dir
    if w.walkable(q) and w.Motor.queue_ground(w,hero,q,"crawl"):break
  w.advance_realtime(w.Motor.DT*120,7000,120)
 while w.biology_pending():w.advance_biology()
 var bag:Dictionary=w.Trainer.bag(w,who).snapshot()
 var receipts:Array=w.recent_events("berry_picked_up").filter(func(e):return e.uid==who)
 print("NATURAL_SUPPLY ",JSON.stringify({"clock":Session.clock(w),"before":start_supply_clock,"from":w.xy(start_cell),"to":hero.cell,"energy_before":old_energy,"energy_after":hero.energy,"actions":supply_actions,"before_bag":old_stock,"bag":bag,"pickup_receipts":receipts,"released":released,"member":member,"member_pos":w.animals[member].cell,"member_mode":w.animals[member].get("trainer_mode","")}))
 var ok:bool=got_food and released and not receipts.is_empty() and Session.clock(w)>start_supply_clock and w.pos(hero.cell)!=start_cell
 var reload=Session.restore_native(Session.Atlas.ANCHOR,JSON.parse_string(JSON.stringify(w.snapshot())))
 ok=ok and reload!=null and reload.Trainer.team(reload,who)==team and reload.Trainer.bag(reload,who).snapshot()==bag
 print("NATURAL_SUPPLY_RESTORE ",ok)
 if ok and "--continue-adventure" in OS.get_cmdline_user_args():
  journey(reload,uid,{})
  return
 quit(0 if ok else 2)

# One current continuation, written only after a native round-trip. No
# player save, world seed modification, artificial supplies or clock jumps.
func checkpoint(w,uid:String,dormant:Dictionary,path:String=CONTINUATION)->bool:
 while w.biology_pending():w.advance_biology()
 var state:Dictionary=w.snapshot()
 var region:String=w.get_meta("region_id")
 var known:=Session.known_ids(state,dormant)
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(state)),known)
 if restored==null or not restored.animals.has(uid):return false
 var states:Dictionary={region:state}
 for k in dormant:states[k]=Session.decode(dormant[k])
 if not Session.identity_directory(states).get("ok",false):return false
 var pending:String=path+".tmp"
 var f=FileAccess.open(pending,FileAccess.WRITE)
 if f==null:return false
 f.store_string(JSON.stringify({"region":region,"uid":uid,"state":state,"dormant":dormant}))
 f.flush();f.close()
 var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(pending))
 if not parsed is Dictionary or not verify_continuation(parsed):
  DirAccess.remove_absolute(pending);return false
 if DirAccess.rename_absolute(pending,path)!=OK:
  DirAccess.remove_absolute(pending);return false
 print("ADVENTURE_CHECKPOINT ",region," clock ",Session.clock(w)," party ",w.Trainer.team(w,w.Trainer.PLAYER)," cell ",w.animals[uid].cell)
 return true

func paid_throw(w,hero:Dictionary,uid:String)->Dictionary:
 var token:Dictionary=w.Trainer.begin_throw(w,w.Trainer.PLAYER,w.pos(hero.cell),uid,"POKEBALL")
 if not token.ok:return token
 for k in range(6):w.advance_realtime(w.Motor.DT,0,1)
 w.Trainer.refresh_throw_aim(w,token)
 var p:Vector2=token.origin
 for k in range(120):
  while w.biology_pending():w.advance_biology()
  var q:Vector2=p.move_toward(token.aim,180.0*w.Motor.DT)
  var hit:Dictionary=w.Trainer.ball_contact(w,token,p,q)
  if not hit.is_empty():return w.Trainer.settle_throw(w,token,hit.uid==uid)
  p=q
  if p.distance_to(token.aim)<0.01:break
  w.advance_realtime(w.Motor.DT,0,1)
 return w.Trainer.settle_throw(w,token,false)

func journey(w,uid:String,dormant:Dictionary):
 var hero:Dictionary=w.animals[uid]
 var who:String=w.Trainer.PLAYER
 w.set_meta("native_player_uid",uid);w.set_meta("direct_control_uid",uid)
 w.player_obstacle=w.pos(hero.cell)
 var start:int=Session.clock(w)
 var start_region:String=w.get_meta("region_id")
 var start_team:Array=w.Trainer.team(w,who)
 var start_balls:int=w.Trainer.bag(w,who).quantity("POKEBALL")
 var start_energy:float=hero.energy
 var first_cell:Array=hero.cell.duplicate()
 if not checkpoint(w,uid,dormant):print("CONTINUATION_CHECKPOINT_FAILED");quit(2);return
 deadline=Time.get_ticks_msec()+(155000 if "--extended-leg" in OS.get_cmdline_user_args() else 45000 if "--short-leg" in OS.get_cmdline_user_args() else 100000)
 var M=w.RegionalMigration
 var plan:Dictionary=w.HumanNPC.Adventure.travel_target(hero,start_region)
 if plan.is_empty():print("NO_ROAD_DESTINATION ",start_region);quit(2);return
 var target:String=plan.next
 var dir:Vector2i=M.delta(start_region,target)
 print("ADVENTURE_DESTINATION ",plan)
 var local:=target==start_region
 var venue:Dictionary={}
 if local:
  for r in w.totals.get("kanto_urban_v1",[]):
   if r.use in ["道馆","联盟"]:venue=r;break
  if venue.is_empty():print("ADVENTURE_VENUE_ABSENT");quit(2);return
 var goal:=Vector2i(-1,-1)
 var route:Array=[]
 var attempted:Dictionary={}
 var last_block:=Vector2i(-1,-1)
 var resting:bool=hero.energy<45.0
 var last_observed:int=-60
 var next_food_search:int=-1;var next_water_search:int=-1;var next_groom:int=-1
 var badges_before:int=w.HumanNPC.Adventure.progress(hero).get("badges",{}).size()
 var throws:=0;var moves:=0;var crossed:=false;var next_rest:int=-1;var fight_started:=false;var last_trade:int=-1
 while Time.get_ticks_msec()<deadline and hero.alive:
  if w.biology_pending():
   w.advance_realtime(0.0,8000,240);continue
  if hero.hp<=0:
   if w.Vitals.critical(hero,w):
    print("ADVENTURE_CRITICAL_KO ",JSON.stringify({"uid":uid,"infection":hero.get("infection_load",0),"hunger":hero.hunger,"thirst":hero.thirst,"minute":w.minute}));break
   # Ordinary KO still has the same native recovery and danger clock.
   w.advance_realtime(w.Motor.DT*240,8000,240);continue
  if w.HumanNPC.Adventure.progress(hero).get("badges",{}).size()>badges_before:
   print("ADVENTURE_NEW_BADGE ",w.HumanNPC.Adventure.progress(hero));break
  if hero.has("rt_walk") or hero.has("rt_space") or hero.has("rt_air"):
   w.advance_realtime(w.Motor.DT*30,8000,30);continue
  var here:Vector2i=w.pos(hero.cell);w.player_obstacle=here
  # Low-energy safe rest before another ordinary foraging march.
  # Severe needs still take precedence; never recover by changing values.
  if hero.energy<25.0 and hero.hunger<75.0 and hero.thirst<75.0:
   resting=true
   if w.minute>=next_rest:
    w.HumanNPC.rest_here(w,hero,hero.sleep_pressure>=20.0);next_rest=w.minute+5
   w.advance_realtime(w.Motor.DT*240,8000,240);continue
  if hero.thirst>=26.0 and w.minute>=next_water_search:
   next_water_search=w.minute+5
   if w.HumanNPC.water_source(w,hero,false):
    route.clear();w.advance_realtime(w.Motor.DT*30,8000,30);continue
  if hero.hunger>=28.0 and w.minute>=next_food_search:
   next_food_search=w.minute+5
   var food:String=w.HumanNPC.Brain.bag_food(w,w.Trainer.bag(w,who).snapshot(),Equipment.GOODS,false,hero)
   if w.HumanNPC.consume(w,hero,food) or w.HumanNPC.food_source(w,hero):
    route.clear();w.advance_realtime(w.Motor.DT*30,8000,30);continue
  if w.minute>=next_groom and (hero.cleanliness<=55 or int(hero.groom_minutes)>0):
   next_groom=w.minute+5
   if w.Needs.groom(w,hero):
    route.clear();w.advance_realtime(w.Motor.DT*240,8000,240);continue
  if hero.energy<35.0 or hero.sleep_pressure>=60.0 or w.Vitals.percent(hero)<65.0:resting=true
  if resting and hero.energy>=65.0 and hero.sleep_pressure<20.0 and w.Vitals.percent(hero)>=75.0:resting=false
  if resting:
   if w.minute>=next_rest:
    w.HumanNPC.rest_here(w,hero,hero.sleep_pressure>=20.0);next_rest=w.minute+5
   w.advance_realtime(w.Motor.DT*120,8000,120);continue
  # Limit throws to actual encountered visible wild Pokemon. A second
  # companion may be acquired during travel, never injected into the bag.
  if not local and w.Trainer.team(w,who).size()<mini(6,start_team.size()+1) and throws<3 and w.Trainer.bag(w,who).quantity("POKEBALL")>0:
   var p=w.Birds.Life.Perception
   var options:Array=[]
   for a in p.candidates(w,hero,320.0):
    if a.species_id=="HUMAN" or a.custody!="wild" or not a.alive or a.hp<=0 or a.is_egg or attempted.get(a.uid,0)>=2:continue
    if not p.direct(w,hero,a,320.0) or w.Trainer.capture_reason(w,who,here,a)!="":continue
    options.append(a)
   options.sort_custom(func(x,y):return w.distance(here,w.pos(x.cell))<w.distance(here,w.pos(y.cell)))
   if not options.is_empty():
    var a:Dictionary=options[0]
    var result:=paid_throw(w,hero,a.uid)
    if result.get("ok",false):
     attempted[a.uid]=int(attempted.get(a.uid,0))+1;throws+=1
     print("ADVENTURE_THROW ",a.uid," ",result)
     w.advance_realtime(w.Motor.DT*30,8000,30);continue
  if local:
   if w.minute-last_observed>=60:
    last_observed=w.minute
    var jobs:Array=[]
    for npc in w.animals.values():
     if npc.species_id!="HUMAN" or npc.uid==uid or not npc.alive:continue
     var role:String=npc.human_mind.get("occupation",{}).get("role","")
     if role not in ["merchant","trainer","industry"]:continue
     var owner:String=w.HumanNPC.owner(npc)
     jobs.append({"uid":npc.uid,"role":role,"cell":npc.cell,"bag":Equipment.counts(w,owner),"team":w.Trainer.team(w,owner),"last":npc.human_mind.memories.slice(-2),"aim":npc.human_mind.aim,"job":npc.human_job,"energy":npc.energy,"food":npc.hunger,"water":npc.thirst})
    var nuts:Array=[]
    for id in w.indexed_resource_ids("shrub",here,80):
     var r:Dictionary=w.resources[id]
     if w.Entities.Berries.is_plant(r) and w.Entities.Berries.apricorn(w.Entities.Berries.id_of(r)):
      nuts.append({"id":id,"age":r.environment.berry_progress,"fruit":r.environment.products.fruit})
    var stations:Array=[]
    for r in w.resources.values():
     if r.kind=="structure" and w.Entities.Buildings.type_of(r) in ["ECO_BUILD_FIRE","ECO_BUILD_SMELTER","ECO_BUILD_BENCH"]:stations.append({"id":r.id,"cell":r.cell,"item":w.Entities.Buildings.type_of(r),"fuel":r.building.fuel_until})
    print("ADVENTURE_ECONOMY ",JSON.stringify({"minute":w.minute,"jobs":jobs,"nuts":nuts,"stations":stations}))
   var A=w.HumanNPC.Adventure
   var B=w.Entities.Buildings
   var door:Vector2i=w.pos(venue.door)
   # Walk into the actual town before using a public door. The NPC
   # provisioning policy is not a restriction on the player's commands.
   if w.distance(here,door)>32:
    if route.is_empty():
     var obstacles:Dictionary=w.ground_blockers(uid)
     var front:Vector2i=w.pos(venue.front)
     for delta in [Vector2i.ZERO]+w.DIRS:
      var p:Vector2i=front+delta
      if not w.inside(p) or not w.walkable(p):continue
      route=M.Reach.actor_route(w,hero,p,obstacles)
      if not route.is_empty():break
    if not route.is_empty() and w.Motor.queue_ground(w,hero,route[0],"crawl"):
     route.pop_front();moves+=1
    else:
     route.clear()
     if w.distance(here,door)>32 and not w.HumanNPC.food_within(w,hero,48,true,20.0):
      if here!=last_block:print("ADVENTURE_TOWN_PATH_WAIT ",here);last_block=here
    w.advance_realtime(w.Motor.DT*30,8000,30);continue
   var hosts:Array=[]
   for b in w.animals.values():
    if b.uid!=uid and b.alive and b.hp>0 and A.room(w,b)==venue and not A.roster(w,b).is_empty():hosts.append(b)
   hosts.sort_custom(func(x,y):return w.distance(here,w.pos(x.cell))<w.distance(here,w.pos(y.cell)))
   if not A.inside_room(w,hero,venue):
    if not w.HumanNPC.urban_access(w,hero,venue) and here!=last_block:
     print("ADVENTURE_GYM_ACCESS_BLOCKED ",here);last_block=here
   elif not hosts.is_empty():
    var host:Dictionary=hosts[0]
    if A.inside_room(w,host,venue):
     var c:Dictionary=A.active_series(w,hero)
     if not c.is_empty() and c.session!="":w.advance_realtime(w.Motor.DT*60,8000,60);continue
     if w.HumanNPC.contest_start(w,hero,host,"",true):
      fight_started=true;print("ADVENTURE_GYM_BATTLE ",host.uid," ",A.progress(hero))
     elif not w.HumanNPC.prepare_challenge(w,hero,host,false):
      w.HumanNPC.approach_site(w,hero,w.pos(host.cell),24)
   if A.inside_room(w,hero,venue) and A.active_series(w,hero).is_empty():
    # Actual release and training target practice, using the same
    # native building/skill owner as the normal interaction menu.
    var targets:Array=[]
    for id in w.indexed_resource_ids("structure",here,12):
     var r:Dictionary=w.resources[id]
     if B.TYPES.get(B.type_of(r),{}).get("training",false):targets.append(r)
    targets.sort_custom(func(x,y):return w.distance(here,w.pos(x.cell))<w.distance(here,w.pos(y.cell)))
    for member in w.Trainer.team(w,who):
     var p:Dictionary=w.animals[member]
     if not p.alive or p.hp<=0 or w.Profiles.aquatic_resident(p):continue
     if w.Trainer.contained(p):
      if A.inside_room(w,hero,venue) and w.Trainer.release_actor(w,who,here,member):
       w.Trainer.set_mode(w,who,member,"follow")
       print("ADVENTURE_PARTNER_DEPLOY ",member)
       break
     if not targets.is_empty():
      var r:Dictionary=targets[0]
      if not B.near(w,r,here):
       if w.HumanNPC.approach_site(w,hero,w.pos(r.cell),12):break
      else:
       var P=w.Realtime.Program
       var recipe:Dictionary=w.HumanNPC.training_choice(w,p)
       if not recipe.is_empty() and P.configure(w,p,recipe):
        var status:String=P.target_prepare(w,p,r,who,here,w.Trainer.contact(w,who,here,p,6))
        if status=="ready" and B.operate(w,hero,r,here,"team_practice_skill:"+member,who):
         print("ADVENTURE_PRACTICE ",member," ",recipe.base)
         break
        if status=="moving":break
   w.advance_realtime(w.Motor.DT*120,8000,120);continue
  if M.at_edge(w,hero,here,dir):
   # Party recalls use their original range/ownership gate. Follow them
   # toward the player until they can actually be packed for crossing.
   var ready:=true
   for member in w.Trainer.team(w,who):
    var a:Dictionary=w.animals[member]
    if w.Trainer.contained(a):continue
    if not w.Trainer.recall(w,who,here,member):
     w.Trainer.set_mode(w,who,member,"follow");ready=false
   if not ready:w.advance_realtime(w.Motor.DT*60,8000,60);continue
   var next=Session.restore_native(target,Session.decode(dormant[target]),Session.known_ids(w.snapshot(),dormant)) if dormant.has(target) else Session.create_at_epoch(target,Session.clock(w))
   if next==null:print("ADVENTURE_NO_DEST ",target);break
   while Session.clock(next)<Session.clock(w) and Time.get_ticks_msec()<deadline:
    Session.advance_remote_toward(next,Session.clock(w),8000,2)
   if Session.clock(next)!=Session.clock(w):break
   var along:=float(here.y)/maxf(1.0,w.map_height-1) if dir.x!=0 else float(here.x)/maxf(1.0,w.map_width-1)
   var entry:Vector2i=M.arrival(next,hero,dir,along)
   if entry.x<0:print("ADVENTURE_NO_ENTRY");break
   var tx:=Transfer.prepare(w,next,start_region,target,"trainer",uid,entry,here,Session.known_ids(w.snapshot(),dormant))
   if not tx.ok:print("ADVENTURE_TRANSFER_REFUSED ",tx.reason);break
   dormant[start_region]=Session.encode(tx.source.snapshot());dormant.erase(target)
   w=tx.destination;hero=w.animals[uid];crossed=true
   break
  if route.is_empty() or goal.x<0:
   var obstacles:Dictionary=w.ground_blockers(uid)
   for offset in [0,-2,2,-5,5,-9,9,-15,15,-24,24]:
    var q:Vector2i=M.edge_cell(w,hero,dir,(here.y if dir.x!=0 else here.x)+offset)
    if not w.inside(q) or not w.walkable(q):continue
    var candidate:Array=M.Reach.actor_route(w,hero,q,obstacles)
    if not candidate.is_empty():goal=q;route=candidate;break
   if route.is_empty():
    var road=preload("res://runtime/ecology/ecology_kanto_transport.gd")
    var edge:Vector2i=road.edge(w,dir)
    for offset in [0,-1,1,-3,3,-6,6]:
     var q:Vector2i=M.edge_cell(w,hero,dir,(edge.y if dir.x!=0 else edge.x)+offset)
     if not w.inside(q) or not w.walkable(q):continue
     var candidate:Array=M.Reach.actor_route(w,hero,q,obstacles)
     if not candidate.is_empty():goal=q;route=candidate;break
   if route.is_empty():print("ADVENTURE_ROUTE_BLOCKED ",here);break
  if w.Motor.queue_ground(w,hero,route[0],"crawl"):
   route.pop_front();moves+=1
  else:
   route.clear();w.advance_realtime(w.Motor.DT*30,8000,30)
  w.advance_realtime(w.Motor.DT*30,8000,30)
 var done:bool=checkpoint(w,uid,dormant)
 print("ADVENTURE_CONTINUED ",JSON.stringify({"from":start_region,"to":w.get_meta("region_id"),"clock_before":start,"clock_after":Session.clock(w),"start_cell":first_cell,"end_cell":hero.cell,"moves":moves,"crossed":crossed,"throws":throws,"balls_before":start_balls,"balls_after":w.Trainer.bag(w,who).quantity("POKEBALL"),"party_before":start_team,"party_after":w.Trainer.team(w,who),"energy_before":start_energy,"energy_after":hero.energy,"checkpoint":done,"fight_started":fight_started,"badges":w.HumanNPC.Adventure.progress(hero).get("badges",{}).size()}))
 quit(0 if done and (crossed or Session.clock(w)>start and (w.Trainer.team(w,who).size()>start_team.size() or moves>0)) else 2)

# Exact existing adventure in memory, without saving a failed/dead
# branch over the only surviving original checkpoint. No inventory or
# actor edits. A genuine native death may occur under the original rule.
func observe_critical_city(w,uid:String,dormant:Dictionary={},persist_city:bool=false)->void:
 var hero:Dictionary=w.animals[uid]
 w.set_meta("native_player_uid",uid);w.set_meta("direct_control_uid",uid)
 w.player_obstacle=w.pos(hero.cell)
 var start:int=Session.clock(w);var first:int=w.minute
 var end:int=Time.get_ticks_msec()+(115000 if persist_city else 145000)
 var last:int=-1;var death:bool=not hero.alive
 var trades:Dictionary={}
 print("CRITICAL_CITY_START ",JSON.stringify({"clock":start,"minute":first,"uid":uid,"hp":hero.hp,"alive":hero.alive,"infection":hero.get("infection_load",0),"danger":hero.get("ko_danger_since",-1)}))
 while Time.get_ticks_msec()<end:
  w.advance_realtime(w.Motor.DT*240,8000,240)
  if w.biology_pending():continue
  if not hero.alive and not death:
   death=true
   print("CRITICAL_CITY_NATIVE_DEATH ",JSON.stringify({"uid":uid,"minute":w.minute,"clock":Session.clock(w),"events":w.recent_events("death").filter(func(e):return e.uid==uid)}))
  if death:w.player_obstacle=Vector2i(-1,-1)
  if w.minute-last>=60:
   last=w.minute
   for e in w.recent_events("trainer_trade"):
    if e.data.get("want","") in ["POKEBALL","GREATBALL","ULTRABALL","ECO_DRESSING"]:trades[JSON.stringify(e)]=e
   var workers:Array=[];var sites:Array=[]
   for a in w.animals.values():
    if a.species_id!="HUMAN" or a.get("player_avatar",false):continue
    var who:String=w.HumanNPC.owner(a)
    workers.append({"uid":a.uid,"role":a.human_mind.get("occupation",{}).get("role",""),"alive":a.alive,"cell":a.cell,"energy":a.energy,"infection":a.get("infection_load",0),"bag":w.Trainer.bag(w,who).snapshot(),"team":w.Trainer.team(w,who),"job":a.human_job,"last":a.human_mind.memories.slice(-2)})
   for r in w.resources.values():
    if r.kind=="structure" and w.Entities.Buildings.type_of(r) in ["ECO_BUILD_FIRE","ECO_BUILD_KILN","ECO_BUILD_SMELTER","ECO_BUILD_BENCH"]:sites.append({"cell":r.cell,"type":w.Entities.Buildings.type_of(r),"fuel":r.building.fuel_until})
   print("CRITICAL_CITY_ECONOMY ",JSON.stringify({"minute":w.minute,"workers":workers,"stations":sites}))
 for e in w.recent_events("trainer_trade"):
  if e.data.get("want","") in ["POKEBALL","GREATBALL","ULTRABALL","ECO_DRESSING"]:trades[JSON.stringify(e)]=e
 print("CRITICAL_CITY_TRADE_EVENTS ",JSON.stringify(trades.values()))
 var written:=false
 if persist_city and death and not hero.alive and w.animals.has(uid):
  written=checkpoint(w,uid,dormant,CITY_CONTINUATION)
 print("CRITICAL_CITY_RESULT ",JSON.stringify({"clock_before":start,"clock_after":Session.clock(w),"uid":uid,"alive":hero.alive,"hp":hero.hp,"checkpoint_written":written,"minute":w.minute,"native_death":death}))
 quit(0 if not persist_city or written else 1)
