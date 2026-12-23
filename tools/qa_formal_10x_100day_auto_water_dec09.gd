extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_tribes.gd")
const P=preload("res://runtime/ecology/ecology_profiles.gd")
const XP=preload("res://runtime/ecology/ecology_experience.gd")
const OUT="res://.motion-unification/formal-10x-100day-auto-water-dec09/"
const DAYS:=100
var output_dir:=OUT
var switch_smoke:=false
var smoke_stage:=0
var smoke_clock:=0
const DAY_STEPS:=1440*96
# Tiny read-only view for the existing influence formula; not a simulator.
class RegionView extends RefCounted:
 var minute:int
 func pos(p:Array)->Vector2i:return Vector2i(int(p[0]),int(p[1]))
 func distance(p:Vector2i,q:Vector2i)->int:return absi(p.x-q.x)+absi(p.y-q.y)
var game:Node
var first:int
var mixed_speed:=false
var speed_changes:=0
var previous_target:=10.0
var previous_clock:=0
var ten_clock_steps:=0
var ten_wall_usec:=0
var last:int
var base:int
var frames:=0
var long_frames:=0
var slow_frames:=0
var worst:=0.0
var hist:=PackedInt64Array()
var window_start:int
var window_clock:int
var min_window:=INF
var windows:=0
var max_debt:=0.0
var previous_day:=0
var checkpoints:Dictionary={}
var all_identity:=true
var daily:FileAccess
var known_deaths:Dictionary={}
var previous_levels:Dictionary={}
var observed_increments:=0
var observed_max_level:=0
var historical_chiefs:Dictionary={}
var historical_dominants:Dictionary={}
var daily_severe:=0
var daily_observed:=0
var total_severe:=0
var total_observed:=0
var observed_ms:=0.0
var player_min_hp:=100.0
var player_max_thirst:=0.0
var player_max_hunger:=0.0
var player_critical_hours:=0
var player_observed_hours:=0
var player_auto_lost:=false
var sampled_lag_fail_days:=0
var worst_daily_lag:=0.0
func _initialize():call_deferred("run")
func write_json(name:String,data:Dictionary)->void:
 var f:=FileAccess.open(output_dir+name,FileAccess.WRITE)
 if f!=null:f.store_string(JSON.stringify(data));f.close()
func bump(d:Dictionary,k:String,n:int=1)->void:d[k]=int(d.get(k,0))+n
func percentile(q:float)->int:
 var want:=ceili(float(frames)*q);var n:=0
 for i in range(hist.size()):
  n+=hist[i]
  if n>=want:return i
 return hist.size()-1
func sample_speed(now:int,clock:int)->Dictionary:
 var sec:=maxf(0.001,float(ten_wall_usec)/1000000.0)
 return {"target":10.0,"actual":float(ten_clock_steps)/60.0/sec,"mixed_speed":mixed_speed,"speed_changes":speed_changes,"overall_actual":float(clock-base)/60.0/maxf(0.001,float(now-first)/1000000.0),"wall_seconds":sec,"fps":float(frames)/sec,"p95_ms_upper":percentile(0.95),"p99_ms_upper":percentile(0.99),"max_ms":worst,"over100":slow_frames,"over500":long_frames,"max_debt_seconds":max_debt,"debt_seconds":game.ecology.rt_fraction,"min_60s_rate":min_window if windows>0 else null,"windows":windows,"observer_ms":observed_ms}
func sample_records(id:String,s:Dictionary,row:Dictionary)->void:
 var view:=RegionView.new();view.minute=int(s.minute);view.set_meta("region_id",id)
 var species:Dictionary={};var levels:Dictionary={};var families:Dictionary={};var eggs:=0;var live:=0;var severe:=0
 var leaders:Array=[];var dominants:Array=[];var stock:Dictionary={};var ripe:=0;var fruit:=0;var nuts:Dictionary={};var nut_plants:Dictionary={};var loose_nuts:Dictionary={}
 for e in s.get("events",[]):
  if e.kind=="death" and not known_deaths.has(e.uid):known_deaths[e.uid]=str(e.data.get("cause","unknown"))
 for a in s.animals.values():
  if not a.alive:
   if not known_deaths.has(a.uid):
    for e in a.get("memories",[]):
     if e.get("kind")=="death":known_deaths[a.uid]=str(e.get("data",{}).get("cause","unknown"));break
   continue
  if a.is_egg:eggs+=1;continue
  live+=1;severe+=int(a.hunger>=95 or a.thirst>=95)
  bump(species,a.species_id);bump(families,str(P.get_profile(a).get("tribe_family",a.species_id)));bump(levels,str(a.level))
  observed_max_level=maxi(observed_max_level,int(a.level))
  if previous_levels.has(a.uid):observed_increments+=maxi(0,int(a.level)-int(previous_levels[a.uid]))
  previous_levels[a.uid]=a.level
  if a.has("strategic_self"):
   var inf:Dictionary=T.Strategy.influence(view,a)
   if inf.active:
    historical_dominants[a.uid]=true
    dominants.append({"uid":a.uid,"species":a.species_id,"level":a.level,"region":id,"evidence":inf,"center":a.strategic_self.center,"cave":a.strategic_self.get("cave","")})
 for g in s.get("tribes",{}).values():
  var a:Dictionary=s.animals.get(g.get("leader",""),{})
  if a.is_empty() or not a.alive:continue
  historical_chiefs[a.uid]=true
  leaders.append({"uid":a.uid,"species":a.species_id,"level":a.level,"region":id,"members":g.members.size(),"territory":g.get("territory",[]),"goal":g.get("strategy",{}).get("goal","")})
 for r in s.resources.values():
  bump(stock,r.kind,int(r.stock))
  var crop:String=game.ecology.Entities.Berries.id_of(r)
  if game.ecology.Entities.Berries.apricorn(crop):
   if game.ecology.Entities.Berries.is_plant(r) and r.environment.health>0:
    bump(nut_plants,crop);bump(nuts,crop,int(r.environment.products.fruit))
   elif r.kind=="berry":bump(loose_nuts,crop,int(r.stock))
  elif r.kind in ["tree","shrub"]:
   var f:int=r.get("environment",{}).get("products",{}).get("fruit",0)
   if game.ecology.Entities.Berries.wild_food(crop):ripe+=f
   elif not game.ecology.Entities.Berries.known(crop):fruit+=f
 row.living+=live;row.eggs+=eggs;row.deaths+=int(s.totals.get("deaths",0));row.births+=int(s.totals.get("births",0));row.exp+=int(s.totals.get("exp_earned",0));row.tribes+=s.get("tribes",{}).size()
 row.severe_snapshot+=severe;row.leaders.append_array(leaders);row.dominants.append_array(dominants)
 for k in species:bump(row.species,k,species[k])
 for k in families:bump(row.families,k,families[k])
 for k in levels:bump(row.levels,k,levels[k])
 row.regions[id]={"clock":S.snapshot_clock(s),"lag_minutes":float(row.clock-S.snapshot_clock(s))/96.0,"living":live,"eggs":eggs,"species":species,"stock":stock,"ripe_berries":ripe,"ordinary_fruit":fruit,"apricorn_plants":nut_plants,"ripe_apricorns":nuts,"loose_apricorns":loose_nuts,"severe_living":severe,"tribes":s.get("tribes",{}).size(),"leaders":leaders.size(),"dominants":dominants.size()}
func sample_hour(w)->void:
 player_observed_hours+=1
 player_min_hp=minf(player_min_hp,float(game.player_survival.hp))
 player_critical_hours+=int(game.player_survival.hunger>=95 or game.player_survival.thirst>=95)
 player_auto_lost=player_auto_lost or not game.auto_player.enabled
 # Active + archived actual records; no remote catch-up forced by observer.
 for table in [w.animals,w.habitat_records]:
  for a in table.values():
   if a.alive and not a.is_egg:
    total_observed+=1;daily_observed+=1
    if a.hunger>=95 or a.thirst>=95:total_severe+=1;daily_severe+=1
func report(day:int,clock:int)->bool:
 var start_us:=Time.get_ticks_usec()
 var w=game.ecology
 var active:Dictionary=w.snapshot()
 var row:Dictionary={"day":day,"clock":clock,"living":0,"eggs":0,"deaths":0,"births":0,"exp":0,"tribes":0,"leaders":[],"dominants":[],"species":{},"families":{},"levels":{},"regions":{},"severe_snapshot":0}
 var compact:Dictionary={game.region_active:S.compact_directory_state(active)}
 sample_records(game.region_active,active,row)
 for id in game.region_dormant:
  var s:Variant=S.decode(game.region_dormant[id])
  if not s is Dictionary:print("FORMAL10_BLOCKER invalid dormant ",id);return false
  compact[id]=S.compact_directory_state(s)
  sample_records(id,s,row)
  s=null
 # Measure committed remote lag, not synthetic catch-up. The bound is the
 # production distance-based dispatch interval plus one 120-minute batch.
 var lag_ok:=true;var lag_max:=0.0;var lag_limits:Dictionary={}
 for id in row.regions:
  var lag:float=row.regions[id].lag_minutes
  var limit:float=0.0 if id==game.region_active else float(S.remote_due_steps(game.region_active,id)+S.REMOTE_BATCH_STEPS)/96.0
  lag_limits[id]=limit;lag_max=maxf(lag_max,lag)
  if lag<0.0 or lag>limit:lag_ok=false
 worst_daily_lag=maxf(worst_daily_lag,lag_max)
 if not lag_ok:sampled_lag_fail_days+=1
 row["remote_lag_pass"]=lag_ok;row["remote_lag_limits_minutes"]=lag_limits;row["max_remote_lag_minutes"]=lag_max
 var directory:=S.identity_directory(compact)
 var ok:bool=directory.get("ok",false) and active.animals.size()==w.total_population()
 if day in [1,10,30,60,100]:
  var envelope:Dictionary={"version":3,"seed":S.Atlas.SEED,"active":game.region_active,"dormant":game.region_dormant.duplicate(),"epoch":game.region_epoch,"visited":game.region_visited.keys()}
  # Streaming native verification keeps only one decoded dormant map at a time.
  checkpoints[str(day)]=ok and S.validate_envelope(envelope,JSON.parse_string(JSON.stringify(active)),null,false,1)
  ok=ok and checkpoints[str(day)]
 all_identity=all_identity and ok
 var causes:Dictionary={}
 for cause in known_deaths.values():bump(causes,cause)
 row.merge({"identity_ok":ok,"restore_checkpoints":checkpoints.duplicate(),"death_causes_observed":causes,"max_level_ever":observed_max_level,"observed_level_increments":observed_increments,"historical_chiefs":historical_chiefs.size(),"historical_dominants":historical_dominants.size(),"active_hourly_severe":daily_severe,"active_hourly_observed":daily_observed,"active_total_severe":total_severe,"active_total_observed":total_observed,"remote_commits":game.region_background_commits,"remote_failures":game.region_background_failures,"remote_transfers":game.region_remote_transfers,"remote_rejections":game.region_remote_rejections,"active_records":w.animals.size(),"archived_records":w.habitat_records.size(),"host_memory":OS.get_memory_info()})
 observed_ms+=float(Time.get_ticks_usec()-start_us)/1000.0
 row["player"]={"needs":game.player_survival.duplicate(),"auto":game.auto_player.enabled,"status":game.auto_player.status,"min_hp":player_min_hp,"max_thirst":player_max_thirst,"max_hunger":player_max_hunger,"critical_hours":player_critical_hours,"observed_hours":player_observed_hours,"auto_lost":player_auto_lost,"bag":game.ecology.trainers.get(game.ecology.Trainer.PLAYER,{}).get("bag",{}),"cell":game.ecology.xy(game.cell),"map":game.map_id}
 row.performance=sample_speed(Time.get_ticks_usec(),clock)
 daily.store_line(JSON.stringify(row));daily.flush()
 write_json("latest.json",row)
 print("FORMAL10_DAY ",JSON.stringify({"day":day,"living":row.living,"eggs":row.eggs,"chiefs":row.leaders.size(),"dominants":row.dominants.size(),"max_level":row.max_level_ever,"actual":row.performance.actual,"regions":row.regions.size(),"identity":ok}))
 daily_severe=0;daily_observed=0
 return ok
func finish(reason:String,code:int)->void:
 game.ecology_clock_enabled=false
 var clock:int=S.clock(game.ecology)
 var speed:Dictionary=sample_speed(Time.get_ticks_usec(),clock)
 var result:Dictionary={"display":DisplayServer.get_name(),"reason":reason,"days":float(clock-base)/DAY_STEPS,"complete":reason=="100_days","sampled_lag_fail_days":sampled_lag_fail_days,"worst_daily_lag_minutes":worst_daily_lag,"remote_daily_lag_pass":sampled_lag_fail_days==0,"identity_ok":all_identity,"checkpoints":checkpoints,"speed":speed,"performance_pass":DisplayServer.get_name()!="headless" and not mixed_speed and speed.actual>=9.8 and speed.p95_ms_upper<=33.3 and long_frames==0,"active_total_severe":total_severe,"active_total_observed":total_observed}
 result["player"]={"needs":game.player_survival.duplicate(),"auto":game.auto_player.enabled,"min_hp":player_min_hp,"max_thirst":player_max_thirst,"max_hunger":player_max_hunger,"critical_hours":player_critical_hours,"observed_hours":player_observed_hours,"auto_lost":player_auto_lost};write_json("result.json",result);print("FORMAL10_RESULT ",JSON.stringify(result))
 if daily!=null:daily.close()
 root.remove_child(game);game.free()
 quit(code)
func run()->void:
 if DisplayServer.get_name()=="headless" and not "--ecology-only" in OS.get_cmdline_user_args():quit(2);return
 game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=true;game.ecology_clock_enabled=false
 root.add_child(game);await process_frame
 if game.ecology==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(game.ecology):quit(2);return
 if not game.habitat_owner_mode_enabled or not game.region_offscreen_enabled:print("FORMAL10_BLOCKER production ownership disabled");quit(2);return
 switch_smoke="--speed-switch-smoke" in OS.get_cmdline_user_args()
 if switch_smoke:
  output_dir="res://.motion-unification/formal-speed-switch-smoke-dec09/"
  DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
 if not switch_smoke:
  output_dir="res://qa_reports/auto100_"+str(OS.get_process_id())+"_"+str(int(Time.get_unix_time_from_system()))+"/"
  DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
 game.orbit_set_pose(0.0,0.74)
 hist.resize(5001);hist.fill(0)
 daily=FileAccess.open(output_dir+"daily.jsonl",FileAccess.WRITE)
 if daily==null:quit(2);return
 base=S.clock(game.ecology)
 first=Time.get_ticks_usec();last=first;window_start=first;window_clock=base;previous_clock=base
 var next_ping:=first;var next_hour:=base+60*96
 var w=game.ecology
 for a in w.animals.values():previous_levels[a.uid]=a.level
 for a in w.habitat_records.values():previous_levels[a.uid]=a.level
 game.auto_button.pressed.emit()
 if not game.auto_player.enabled:print("FORMAL10_BLOCKER autopilot not enabled");quit(2);return
 game.set_ecology_speed(10.0);game.ecology_clock_enabled=true
 print("FORMAL10_START ",JSON.stringify({"display":DisplayServer.get_name(),"pid":OS.get_process_id(),"autopilot":game.auto_player.enabled,"target":10,"days":DAYS,"base_clock":base,"founders":w.total_population(),"region":game.region_active,"autosave":game.autosave_enabled,"native_remote":game.region_offscreen_enabled,"habitat_owner":game.habitat_owner_mode_enabled}))
 var last_probe:=first
 while true:
  await process_frame
  var now:=Time.get_ticks_usec()
  var elapsed_usec:=now-last
  var ms:=float(elapsed_usec)/1000.0;last=now
  if game.simulation_owner.active():
   if (now-last_probe<100000 and game.ecology_time_multiplier==previous_target) or not game.simulation_try_acquire():
    if previous_target==10.0:
     ten_wall_usec+=elapsed_usec
     frames+=1;hist[clampi(ceili(ms),0,5000)]+=1;worst=maxf(worst,ms);slow_frames+=int(ms>100);long_frames+=int(ms>500)
    continue
   last_probe=now
  w=game.ecology
  var clock:int=S.clock(w)
  var target:float=game.ecology_time_multiplier
  if target!=previous_target:
   speed_changes+=1;mixed_speed=true;window_start=now;window_clock=clock
   print("FORMAL10_SPEED_CHANGE ",previous_target," -> ",target)
  if target==10.0 and previous_target==10.0:
   ten_clock_steps+=maxi(0,clock-previous_clock);ten_wall_usec+=elapsed_usec
   frames+=1;hist[clampi(ceili(ms),0,5000)]+=1;worst=maxf(worst,ms);slow_frames+=int(ms>100);long_frames+=int(ms>500)
  previous_target=target;previous_clock=clock
  if switch_smoke:
   if smoke_stage==0 and now-first>=1000000:
    game.player_speed_button.item_selected.emit(game.player_speed_button.get_item_index(1));smoke_stage=1;smoke_clock=clock
   elif smoke_stage==1 and now-first>=3000000:
    if target!=1.0 or clock<=smoke_clock:finish("speed_switch_smoke_failed",1);return
    game.player_speed_button.item_selected.emit(game.player_speed_button.get_item_index(10));smoke_stage=2;smoke_clock=clock
   elif smoke_stage==2 and now-first>=5000000:
    var ok:bool=target==10.0 and clock>smoke_clock and speed_changes==2 and mixed_speed and ten_clock_steps>0
    finish("speed_switch_smoke_pass" if ok else "speed_switch_smoke_failed",0 if ok else 1);return
  max_debt=maxf(max_debt,w.rt_fraction)
  player_min_hp=minf(player_min_hp,float(game.player_survival.hp))
  player_max_thirst=maxf(player_max_thirst,float(game.player_survival.thirst))
  player_max_hunger=maxf(player_max_hunger,float(game.player_survival.hunger))
  player_auto_lost=player_auto_lost or not game.auto_player.enabled
  if clock>=next_hour and not w.biology_pending():
   sample_hour(w);next_hour+=60*96
  if target==10.0 and now-window_start>=60000000:
   min_window=minf(min_window,float(clock-window_clock)/60.0/(float(now-window_start)/1000000.0));windows+=1;window_start=now;window_clock=clock
  if now>=next_ping:
   var mem:Dictionary=OS.get_memory_info()
   var status:Dictionary={"pid":OS.get_process_id(),"target":game.ecology_time_multiplier,"day":float(clock-base)/DAY_STEPS,"clock":clock,"active":w.animals.size(),"archived":w.habitat_records.size(),"regions":game.region_dormant.size()+1,"remote_commits":game.region_background_commits,"remote_failures":game.region_background_failures,"physical_free_bytes":mem.get("free",-1),"performance":sample_speed(now,clock)}
   status["player"]={"needs":game.player_survival.duplicate(),"auto":game.auto_player.enabled,"status":game.auto_player.status,"min_hp":player_min_hp,"max_thirst":player_max_thirst,"max_hunger":player_max_hunger,"critical_hours":player_critical_hours,"observed_hours":player_observed_hours,"auto_lost":player_auto_lost,"cell":w.xy(game.cell),"map":game.map_id}
   write_json("heartbeat.json",status)
   if int(mem.get("free",-1))>0 and int(mem.free)<1610612736:finish("physical_memory_below_1_5GiB",3);return
   next_ping=now+10000000
  var day:=mini(DAYS,int((clock-base)/DAY_STEPS))
  if day>previous_day and not w.biology_pending():
   previous_day=day
   if not report(day,clock):finish("identity_or_restore_failed",1);return
  if previous_day>=DAYS:
   var performance:=sample_speed(now,clock)
   finish("100_days",0 if not mixed_speed and performance.actual>=9.8 and performance.p95_ms_upper<=33.3 and long_frames==0 and total_observed>0 and float(total_severe)<=float(total_observed)*0.01 and sampled_lag_fail_days==0 and game.region_background_failures==0 and not player_auto_lost and player_min_hp>0 and game.auto_player.enabled else 1);return
