extends SceneTree
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Urban=preload("res://runtime/ecology/ecology_kanto_urban.gd")
const Services=preload("res://runtime/ecology/ecology_kanto_services.gd")
const SOAK_PATH="res://qa_reports/urban_soak_checkpoint_dec14.json"
const DAY_STEPS=1440*96

func _initialize()->void:call_deferred("run")
func fixed(w)->int:return int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)
func find_city()->String:
 var chosen:="";var best:=-1
 for y in range(10):
  for x in range(9):
   var id:=Session.Atlas.key(Vector2i(x,y))
   if not Session.Atlas.PlanGeo.enabled(id):continue
   var rows:Array=Services.local(id)
   var homes:int=rows.filter(func(r):return r.use=="\u4f4f\u5b85").size()
   var jobs:int=rows.filter(func(r):return Urban.JOBS.has(r.use)).size()
   var score:int=homes*3+jobs*4
   if homes>0 and jobs>1 and score>best:
    chosen=id;best=score
 print("CITY_LOAD_REGION ",chosen," planned score=",best)
 return chosen
func counts(w)->Dictionary:
 var live:=0;var humans:=0;var wild:=0;var powered:=0;var roles:Dictionary={};var structures:=0
 var records:Dictionary=w.snapshot().animals
 for a in records.values():
  if not a.alive:continue
  live+=1
  if a.species_id=="HUMAN":
   humans+=1
   var role:String=a.human_mind.get("occupation",{}).get("role","resident")
   roles[role]=int(roles.get(role,0))+1
  else:wild+=1
 for r in w.resources.values():
  if r.kind!="structure":continue
  structures+=1
  if w.Entities.Buildings.power_active(w,r):powered+=1
 return {"alive":live,"humans":humans,"wild":wild,"roles":roles,"structures":structures,"powered":powered,"active_alive":w.animals.values().filter(func(a):return a.alive).size(),"parked_records":w.habitat_records.size()}
func boundary_smoke()->void:
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(SOAK_PATH))
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
 root.add_child(g);await process_frame
 if not g.apply_snapshot(doc.snapshot):root.remove_child(g);g.free();quit(2);return
 var w=g.ecology;var before:int=fixed(w);var guard:=0
 while not w.biology_pending() and guard<1200:
  w.advance_realtime(w.Motor.DT,1,1);guard+=1
 var pending:bool=w.biology_pending();var at:int=fixed(w)
 var snapshot:Dictionary=g.snapshot()
 var committed:bool=not w.biology_pending() and fixed(w)==at
 var valid:bool=Session.validate_envelope(snapshot.regional_world,snapshot.ecology) and g.apply_snapshot(snapshot)
 print("COMMITTED_SNAPSHOT_SMOKE ",JSON.stringify({"pending_before":pending,"committed_after":committed,"valid_restore":valid,"steps":at-before,"checkpoint_written":false}))
 root.remove_child(g);g.free();quit(0 if pending and committed and valid and at>before else 1)
func run():
 if "--commit-boundary-smoke" in OS.get_cmdline_user_args():await boundary_smoke();return
 if "--dead-world-smoke" in OS.get_cmdline_user_args():
  await dead_world_smoke();return
 var observe_new:bool="--observe-new" in OS.get_cmdline_user_args()
 if observe_new and not "--read-only-continuation" in OS.get_cmdline_user_args():quit(2);return
 if DisplayServer.get_name()=="headless" and not observe_new:quit(2);return
 # Resume the authoritative checkpoint directly. Do not rebuild an unrelated
 # fresh city and rerun input fixtures before continuing a valid world.
 if not observe_new and "--soak-day" in OS.get_cmdline_user_args() and FileAccess.file_exists(SOAK_PATH):
  var resumed=load("res://runtime/formal_ecology.tscn").instantiate()
  resumed.autosave_enabled=false;resumed.ecology_clock_enabled=false;resumed.input_enabled=false
  root.add_child(resumed);await process_frame
  while is_instance_valid(resumed):
   await soak_day(resumed)
  return
 var region:=find_city()
 if region=="":quit(2);return
 var w=Session.create(region,600,0)
 if w==null:quit(2);return
 var base:=counts(w)
 print("CITY_LOAD_INITIAL ",JSON.stringify(base))
 if base.humans<6 or base.wild<1 or base.structures<20:print("CITY_LOAD_TOO_SMALL");quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
 root.add_child(g)
 for i in range(8):await process_frame
 var anchor:Dictionary=g.ecology.snapshot()
 # Fixture starts without a native avatar. Move its single player ledger
 # to the actual visited city, and retain the mandatory anchor envelope.
 if anchor.animals.values().any(func(a):return a.get("player_avatar",false)):print("CITY_LOAD_UNEXPECTED_AVATAR");quit(2);return
 if anchor.get("trainers",{}).has("trainer:player"):
  w.trainers["trainer:player"]=anchor.trainers["trainer:player"].duplicate(true)
  anchor.trainers.erase("trainer:player")
 if not Session.validate_native(Session.Atlas.ANCHOR,anchor,{}):print("CITY_LOAD_ANCHOR_INVALID");quit(2);return
 g.region_dormant={Session.Atlas.ANCHOR:Session.encode(anchor)}
 g.region_visited={Session.Atlas.ANCHOR:true,region:true}
 g.region_epoch=Session.snapshot_clock(anchor)
 g.ecology=w;g.region_active=region
 var site:=Vector2i(-1,-1)
 for a in w.animals.values():
  if a.species_id!="HUMAN":continue
  for d in w.DIRS:
   var p:Vector2i=w.pos(a.cell)+d*3
   if w.walkable(p) and w.SpatialMotion.player_clear(w,p,p):site=p;break
  if site.x>=0:break
 if site.x<0 or not g.load_map(w.region_id(site),site,2) or not g.native_avatar.activate(g):
  print("CITY_SPEED_SETUP_FAIL");root.remove_child(g);g.free();quit(2);return
 g.native_avatar.sync_control(g)
 g.auto_player.reset(g,true)
 # OS/manual input must not cancel autonomous execution in an isolated
 # input-disabled scene. Exercise the actual input and physics boundary.
 Input.action_press("ui_right")
 var input_guard:bool=g.player_manual_direction()==Vector2.ZERO
 g._physics_process(0.0)
 Input.action_release("ui_right")
 input_guard=input_guard and g.auto_player.enabled
 print("CITY_INPUT_GUARD ",input_guard)
 if not input_guard:root.remove_child(g);g.free();quit(2);return
 g.ecology_view.view_profile_enabled=true
 for i in range(8):await process_frame
 if "--recover-probe" in OS.get_cmdline_user_args():
  recover_probe(g);return
 if observe_new or "--soak-day" in OS.get_cmdline_user_args():
  await soak_day(g)
  return
 var passed:=true
 for speed in [3.0,5.0,10.0]:
  g.ecology_view.view_profile_max.clear()
  g.set_ecology_speed(speed);g.ecology_clock_enabled=true
  var start:=Time.get_ticks_usec();var last:=start;var first:=fixed(g.ecology);var frames:Array=[];var peak:=0;var max_debt:=0.0;var start_minute:int=g.ecology.minute
  while Time.get_ticks_usec()-start<(60000000 if speed==10.0 else 30000000):
   await process_frame
   var now:=Time.get_ticks_usec()
   frames.append(float(now-last)/1000.0);last=now
   peak=maxi(peak,g.ecology_view.actors.size())
   if not g.simulation_owner.active():max_debt=maxf(max_debt,g.ecology.rt_fraction)
  g.ecology_clock_enabled=false
  g.simulation_finish();w=g.ecology
  frames.sort()
  var elapsed:=float(last-start)/1000000.0
  var actual:float=float(fixed(w)-first)*float(w.Motor.DT)/elapsed
  var p95:float=frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)]
  var row:Dictionary={"requested":speed,"actual":actual,"fps":frames.size()/elapsed,"p95_ms":p95,"max_ms":frames.back(),"counts":counts(w),"peak_visible":peak,"minute":w.minute,"elapsed_ecological_minutes":w.minute-start_minute,"seconds":elapsed,"debt":w.rt_fraction,"autopilot":g.auto_player.enabled}
  row.max_debt=max_debt;row.view_profile_max=g.ecology_view.view_profile_max.duplicate(true)
  print("CITY_LOAD_SPEED ",JSON.stringify(row))
  passed=passed and actual>=speed*0.95 and p95<=33.3
 # A real independent JSON reload, no official save writes.
 var state:Dictionary=g.snapshot()
 var parsed:Dictionary=JSON.parse_string(JSON.stringify(state))
 print("CITY_LOAD_NATIVE_VALID ",Session.validate_native(g.region_active,parsed.ecology,{})," ENVELOPE ",Session.validate_envelope(parsed.regional_world,parsed.ecology))
 var restored:bool=g.apply_snapshot(parsed)
 print("CITY_LOAD_RESTORE ",restored)
 root.remove_child(g);g.free();quit(0 if passed and restored else 1)

# The same production scene is resumed from one isolated QA checkpoint.
# No official journal read/write; no artificial clock or accelerated skip.
func dead_world_smoke()->void:
 # Read-only real dead-world evidence, not a fabricated death or a new save.
 var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/pewter_city_resume.json"))
 if not doc is Dictionary or not doc.get("state") is Dictionary:quit(2);return
 var hero:Dictionary=doc.state.animals.get(doc.uid,{})
 if hero.is_empty() or hero.alive or hero.hp>0:quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
 root.add_child(g);await process_frame
 var cell:=Vector2i(int(hero.cell[0]),int(hero.cell[1]))
 var visited:Array=doc.dormant.keys();visited.append(doc.region);visited.sort()
 var envelope:Dictionary={"version":3,"seed":Session.Atlas.SEED,"active":doc.region,"dormant":doc.dormant,"visited":visited,"epoch":0}
 var state:Dictionary={"schema":2,"map":g.ecology.region_id(cell),"cell":hero.cell,"direction":hero.direction,"ecology_space_mode":g.snapshot().ecology_space_mode,"ecology":doc.state,"native_player_uid":doc.uid,"regional_world":envelope}
 if not Session.validate_envelope(envelope,doc.state) or not g.apply_snapshot(state):
  print("DEAD_WORLD_SMOKE_RESTORE_FAIL");root.remove_child(g);g.free();quit(2);return
 await soak_day(g,true)

# Read-only observations are made only at actual ownership return. A
# continuously leased render loop otherwise misses all intermediate vitals.
func observe_soak_commit(g,observed:Dictionary,origin:int,force:bool=false)->void:
 var w=g.ecology
 if w==null or g.simulation_owner.active() or w.biology_pending():return
 var step:int=fixed(w)
 if not force and step<=int(observed.last_step):return
 observed.last_step=step
 # Consume the actual bounded receipt ring in order, using identity of
 # its last consumed entry. An overwritten unseen prefix is a gap, not
 # a synthetic successful conservation proof. No historical replay.
 var ring:Array=w.events
 var world_id:int=w.get_instance_id()
 if int(observed.event_world)!=world_id:
  if int(observed.event_world)!=0:observed.event_gaps+=1
  observed.event_world=world_id
  observed.last_event=ring.back() if not ring.is_empty() else null
 elif not ring.is_empty() and not is_same(observed.last_event,ring.back()):
  var cursor:int=ring.size()-1
  while cursor>=0 and not is_same(ring[cursor],observed.last_event):cursor-=1
  if cursor<0 and observed.last_event!=null:observed.event_gaps+=1
  for i in range(cursor+1,ring.size()):
   var event:Dictionary=ring[i]
   var kind:String=event.kind
   observed.event_totals[kind]=int(observed.event_totals.get(kind,0))+1
   if kind=="human_task_receipt" and event.data.get("ok",false):
    var task:String=str(event.data.get("task","")).get_slice(":",0)
    var by_actor:Dictionary=observed.tasks.get(event.uid,{})
    by_actor[task]=int(by_actor.get(task,0))+1
    observed.tasks[event.uid]=by_actor
   if kind in ["human_career_change","human_settled","trainer_series_round","trainer_credential_earned","human_payroll_inherited","human_child_provision","human_business_closed","human_facility_sale","trainer_contest_finished","trainer_series_finished","regional_departure","regional_arrival","regional_migration_started","partner_training_gain","human_birth","human_hired","human_wallet_succession","human_facility_succession","human_household_joined","commercial_supply","enterprise_purchase","settlement_trade","human_employment_paid","trainer_trade","building_automatic_craft"]:
    print("CITY_SOCIAL_EVENT ",JSON.stringify([g.region_active,event.minute,event.uid,kind,event.data]))
   if kind=="building_power_settled":
    var data:Dictionary=event.data
    var residual:int=int(data.generated)+int(data.stored_before)-int(data.consumed)-int(data.stored_after)-int(data.spill)
    observed.power_checks+=1
    if residual!=0:observed.power_imbalances+=1
  observed.last_event=ring.back()
 var a:Dictionary=g.native_avatar.body(g)
 var alive:bool=not a.is_empty() and a.alive and a.hp>0 and g.auto_player.enabled
 observed.survived=bool(observed.survived) and alive
 if not a.is_empty():
  observed.samples+=1
  observed.hp=minf(float(observed.hp),w.Vitals.percent(a))
  observed.hunger=maxf(float(observed.hunger),float(a.hunger))
  observed.thirst=maxf(float(observed.thirst),float(a.thirst))
 if step<int(observed.next_economy) and not force:return
 observed.next_economy=step+DAY_STEPS/4
 var B=w.Entities.Buildings;var supplies:Dictionary={};var power:Array=[];var residents:Array=[]
 for table in [w.animals,w.habitat_records]:
  for uid in table:
   var body:Dictionary=table[uid]
   if body.species_id!="HUMAN" or not body.alive:continue
   var who:String=w.HumanNPC.owner(body);var registry:Dictionary=w.trainers.get(who,{})
   residents.append({"uid":uid,"hunger":body.hunger,"thirst":body.thirst,"energy":body.energy,"hp":body.hp,"cell":body.cell,"role":body.get("human_mind",{}).get("occupation",{}).get("role","resident"),"money":registry.get("money",0),"bag":registry.get("bag",{})})
 for id in w.resource_kind_index.get("structure",[]):
  var r:Dictionary=w.resources.get(id,{})
  if not B.live(w,r):continue
  var b:Dictionary=r.building;var role:String=B.power_role(r)
  for item in b.get("storage",{}):supplies[item]=int(supplies.get(item,0))+int(b.storage[item])
  if role in ["source","battery","load"]:
   power.append({"id":id,"type":B.type_of(r),"role":role,"requested":B.power_requested(w,r),"powered":B.power_active(w,r),"charge":b.get("charge",0),"fuel_until":b.get("fuel_until",0),"power_at":b.get("power_at",0)})
 var receipts:Dictionary={}
 for event in w.events:
  if event.kind in ["building_power_settled","building_automatic_craft","building_water_flow","human_task_receipt","egg_laid","death","regional_departure"]:
   receipts[event.kind]=int(receipts.get(event.kind,0))+1
 print("CITY_SOAK_COMMITTED_ECONOMY ",JSON.stringify({"step":step,"days":float(step-origin)/DAY_STEPS,"minute":w.minute,"counts":counts(w),"residents":residents,"power":power,"stored_items":supplies,"ring_receipts":receipts,"observed_event_totals":observed.event_totals,"event_gaps":observed.event_gaps,"power_receipt_checks":observed.power_checks,"power_imbalances":observed.power_imbalances,"player_samples":observed.samples,"player_survived":observed.survived}))

func soak_day(g,readonly_dead:bool=false)->void:
 var origin:int=fixed(g.ecology);var previous_steps:=0;var history:Array=[]
 if not readonly_dead and "--observe-new" not in OS.get_cmdline_user_args() and FileAccess.file_exists(SOAK_PATH):
  var prior:Variant=JSON.parse_string(FileAccess.get_file_as_string(SOAK_PATH))
  if not prior is Dictionary or not prior.get("history") is Array or not prior.get("snapshot") is Dictionary or not g.apply_snapshot(prior.snapshot):
   print("CITY_SOAK_CHECKPOINT_INVALID");root.remove_child(g);g.free();quit(2);return
  origin=int(prior.origin);previous_steps=int(prior.steps);history=prior.history.duplicate(true)
  if fixed(g.ecology)-origin!=previous_steps:
   print("CITY_SOAK_CLOCK_INVALID");root.remove_child(g);g.free();quit(2);return
  if previous_steps>=DAY_STEPS*100:
   print("CITY_SOAK_ALREADY_100_DAYS");root.remove_child(g);g.free();quit(0);return
 var base:int=fixed(g.ecology);var goal:int=origin+mini(100,previous_steps/DAY_STEPS+1)*DAY_STEPS
 var read_only:bool="--read-only-continuation" in OS.get_cmdline_user_args()
 var segment:bool="--soak-segment" in OS.get_cmdline_user_args()
 if read_only and not segment and not readonly_dead and "--read-only-full-day" in OS.get_cmdline_user_args():goal=mini(origin+100*DAY_STEPS,base+DAY_STEPS)
 for arg in OS.get_cmdline_user_args():
  if not arg.begins_with("--read-only-days="):continue
  var requested:String=arg.get_slice("=",1)
  if not read_only or segment or readonly_dead or not requested.is_valid_float() or not is_finite(requested.to_float()) or requested.to_float()<=0 or requested.to_float()>100:
   print("CITY_SOAK_READ_ONLY_DAYS_INVALID");root.remove_child(g);g.free();quit(2);return
  goal=mini(origin+100*DAY_STEPS,base+roundi(requested.to_float()*DAY_STEPS))
 var day_goal:int=goal
 if segment:goal=mini(goal,base+DAY_STEPS/4)
 if readonly_dead:goal=base+2400
 var original_avatar:Dictionary=g.native_avatar.body(g)
 var initial_player_ok:bool=not original_avatar.is_empty() and original_avatar.alive and original_avatar.hp>0
 var original_uid:String=g.native_avatar.uid
 g.auto_player.reset(g,initial_player_ok);g.set_ecology_speed(10.0);g.frame_profile_enabled=true;g.ecology.perf_collect=true;g.ecology_view.view_profile_enabled=true;g.ecology_clock_enabled=true
 var start:=Time.get_ticks_usec();var last:=start;var last_report:=start;var frames:Array=[];var min_health:=100.0;var max_hunger:=0.0;var max_thirst:=0.0;var max_debt:=0.0
 print("CITY_SOAK_START ",JSON.stringify({"origin":origin,"base":base,"goal":goal,"days":float(previous_steps)/DAY_STEPS,"region":g.region_active,"counts":counts(g.ecology),"autosave":g.autosave_enabled}))
 var spikes:Array=[];var leased_frames:=0;var vital_samples:=0
 var require_survival:bool="--require-player-survival" in OS.get_cmdline_user_args()
 var survival_reported:=not initial_player_ok
 var last_progress_step:int=base;var last_progress_usec:=start
 var next_probe:int=base+DAY_STEPS/4
 var last_lease_report:=start
 var fixed_dt:float=g.ecology.Motor.DT
 var observed:Dictionary={"last_step":-1,"next_economy":base,"samples":0,"hp":100.0,"hunger":0.0,"thirst":0.0,"survived":initial_player_ok,"tasks":{},"event_world":0,"last_event":null,"event_totals":{},"event_gaps":0,"power_checks":0,"power_imbalances":0}
 g.simulation_commit_observer=func():observe_soak_commit(g,observed,origin)
 observe_soak_commit(g,observed,origin)
 while true:
  await process_frame
  var now:=Time.get_ticks_usec();var ms:=float(now-last)/1000.0;frames.append(ms);last=now
  if ms>=100.0:
   var spike_step:int=g.simulation_published_clock if g.simulation_owner.active() else fixed(g.ecology)
   spikes.append({"ms":ms,"step":spike_step,"stages":g.frame_profile.duplicate(true),"leased":g.simulation_owner.active()})
   spikes.sort_custom(func(a,b):return a.ms>b.ms)
   if spikes.size()>10:spikes.pop_back()
  if g.simulation_owner.active():
   leased_frames+=1
   # Only immutable lease-boundary receipts; never read the active model.
   var published:int=maxi(base,g.simulation_published_clock)
   max_debt=maxf(max_debt,g.simulation_peak_recorded_debt)
   if published>last_progress_step:
    last_progress_step=published;last_progress_usec=now
   if now-last_lease_report>=15000000:
    print("CITY_SOAK_LEASE_PROGRESS ",JSON.stringify({"steps":published-origin,"days":float(published-origin)/DAY_STEPS,"actual":float(published-base)*fixed_dt/(float(now-start)/1000000.0),"leased_frames":leased_frames,"published_debt":g.simulation_published_debt}))
    last_lease_report=now
   if require_survival and not observed.survived:break
   if published>=goal:break
   if now-last_progress_usec>=60000000:
    print("CITY_SOAK_LEASE_STALLED ",published);break
   continue
  observe_soak_commit(g,observed,origin)
  max_debt=maxf(max_debt,g.ecology.rt_fraction)
  if "--restore-diagnostics" in OS.get_cmdline_user_args() and fixed(g.ecology)>=next_probe and fixed(g.ecology)<goal:
   g.ecology_clock_enabled=false;g.simulation_finish()
   var probe:Dictionary=JSON.parse_string(JSON.stringify(g.snapshot()))
   var valid:bool=Session.validate_envelope(probe.regional_world,probe.ecology)
   print("CITY_SOAK_PROBE ",fixed(g.ecology)," valid=",valid)
   if not valid:
    if not read_only:
     var file:=FileAccess.open("res://qa_reports/urban_soak_invalid_probe_dec14.json",FileAccess.WRITE)
     if file!=null:file.store_string(JSON.stringify(probe));file.close()
    break
   next_probe+=DAY_STEPS/4
   g.ecology_clock_enabled=true
  if fixed(g.ecology)>=goal:break
  if fixed(g.ecology)>last_progress_step:
   last_progress_step=fixed(g.ecology);last_progress_usec=now
  elif now-last_progress_usec>=60000000:
   print("CITY_SOAK_STALLED ",last_progress_step);break
  if now-last_report>=15000000:
   var a:Dictionary=g.native_avatar.body(g)
   var player_ok:bool=not a.is_empty() and a.alive and a.hp>0 and g.auto_player.enabled
   if not player_ok and not survival_reported:
    survival_reported=true
    print("CITY_SOAK_PLAYER_SURVIVAL_FAIL ",JSON.stringify({"body_missing":a.is_empty(),"alive":a.get("alive",false),"hp":a.get("hp",0),"autopilot":g.auto_player.enabled,"step":fixed(g.ecology)}))
   if require_survival and not player_ok:break
   if not a.is_empty():
    vital_samples+=1;min_health=minf(min_health,g.ecology.Vitals.percent(a));max_hunger=maxf(max_hunger,float(a.hunger));max_thirst=maxf(max_thirst,float(a.thirst))
   print("CITY_SOAK_PROGRESS ",JSON.stringify({"steps":fixed(g.ecology)-origin,"days":float(fixed(g.ecology)-origin)/DAY_STEPS,"actual":float(fixed(g.ecology)-base)*g.ecology.Motor.DT/(float(now-start)/1000000.0),"alive":a.get("alive",false),"hp":a.get("hp",0),"hunger":a.get("hunger",null),"thirst":a.get("thirst",null),"region":g.region_active}))
   last_report=now
 g.ecology_clock_enabled=false;g.simulation_finish()
 # Measure the committed boundary, including any final sliced biological work.
 var pending_at_stop:bool=g.ecology.biology_pending()
 if pending_at_stop:g.ecology.advance_biology()
 observe_soak_commit(g,observed,origin,true)
 g.simulation_commit_observer=Callable()
 vital_samples=int(observed.samples);min_health=float(observed.hp);max_hunger=float(observed.hunger);max_thirst=float(observed.thirst)
 survival_reported=survival_reported or not bool(observed.survived)
 var end:int=fixed(g.ecology);var elapsed:=float(Time.get_ticks_usec()-start)/1000000.0
 frames.sort()
 var a:Dictionary=g.native_avatar.body(g)
 var row:Dictionary={"start":base,"end":end,"steps":end-origin,"days":float(end-origin)/DAY_STEPS,"actual":float(end-base)*g.ecology.Motor.DT/maxf(0.001,elapsed),"fps":frames.size()/maxf(0.001,elapsed),"p95_ms":frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)] if not frames.is_empty() else 0,"max_ms":frames.back() if not frames.is_empty() else 0,"max_debt":max_debt,"min_sampled_hp":min_health,"max_sampled_hunger":max_hunger,"max_sampled_thirst":max_thirst,"region":g.region_active,"counts":counts(g.ecology),"alive":not a.is_empty() and a.alive and a.hp>0,"reached_goal":end>=goal}
 row.vital_samples=vital_samples
 row.actor_tasks=observed.tasks
 row.observed_event_totals=observed.event_totals;row.event_gaps=observed.event_gaps;row.power_receipt_checks=observed.power_checks;row.power_imbalances=observed.power_imbalances
 if vital_samples==0:
  row.min_sampled_hp=null;row.max_sampled_hunger=null;row.max_sampled_thirst=null
 row.goal=goal;row.suffix_days=float(end-base)/DAY_STEPS
 row.view_profile_max=g.ecology_view.view_profile_max.duplicate(true)
 row.spikes=spikes;row.leased_frames=leased_frames;row.simulation_profile=g.ecology.perf_times.duplicate(true)
 var state:Dictionary=JSON.parse_string(JSON.stringify(g.snapshot()))
 var autopilot_at_finish:bool=g.auto_player.enabled
 var restored:bool=g.apply_snapshot(state)
 if restored:
  var after:Dictionary=JSON.parse_string(JSON.stringify(g.ecology.snapshot()))
  row.assets_match=after.trainers==state.ecology.trainers and after.totals.get("enterprise_accounts_v1",{})==state.ecology.totals.get("enterprise_accounts_v1",{})
  row.clock_match=fixed(g.ecology)==end
  restored=row.assets_match and row.clock_match
 row.restored=restored
 row.pending_at_stop=pending_at_stop;row.committed_boundary=not g.ecology.biology_pending()
 row.segment=segment;row.completed_day=end>=day_goal
 row.player_survival_passed=row.alive and not survival_reported and autopilot_at_finish
 row.ecology_segment_passed=restored and row.reached_goal and row.actual>=9.5 and row.p95_ms<=33.3
 row.strict_frame_passed=row.actual>=9.8 and row.fps>=60.0 and row.p95_ms<=16.667 and row.max_ms<100.0
 row.segment_passed=row.ecology_segment_passed and (not require_survival or row.player_survival_passed)
 row.passed=row.segment_passed and row.completed_day and base==day_goal-DAY_STEPS
 row.checkpoint_written=false
 if readonly_dead:
  var final_body:Dictionary=g.native_avatar.body(g)
  var same_dead:bool=g.native_avatar.uid==original_uid and not final_body.is_empty() and not final_body.alive and final_body.hp<=0
  var continuity:bool=restored and row.reached_goal and end>base and same_dead and not row.player_survival_passed
  print("DEAD_WORLD_SMOKE_RESULT ",JSON.stringify({"continuity_passed":continuity,"same_dead_uid":same_dead,"steps":end-base,"restored":restored,"player_survival_passed":row.player_survival_passed,"actual":row.actual,"checkpoint_written":false}))
  root.remove_child(g);g.free();quit(0 if continuity else 1);return
 if read_only:
  # Resume the real protected checkpoint, but never replace it or create
  # another persisted world. The receipt describes this in-memory suffix.
  print("CITY_SOAK_READ_ONLY_RESULT ",JSON.stringify(row))
  root.remove_child(g);g.free();quit(0 if row.segment_passed else 1);return
 if end>base:
  # Only valid native restores advance the ecology checkpoint. In explicit player survival mode keep a failed avatar separate.
  var path:=SOAK_PATH if restored and (not require_survival or row.player_survival_passed) else "res://qa_reports/urban_soak_failed_dec14.json"
  row.checkpoint_written=true
  history.append(row)
  var f:=FileAccess.open(path+".pending",FileAccess.WRITE)
  if f!=null:
   f.store_string(JSON.stringify({"origin":origin,"steps":end-origin,"history":history,"snapshot":state}));f.close()
   var err:=DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".pending"),ProjectSettings.globalize_path(path))
   if err!=OK:
    row.checkpoint_written=false;row.passed=false;row.write_error=err
  else:row.checkpoint_written=false;row.passed=false;row.write_error=FileAccess.get_open_error()
 if not restored:
  print("CITY_SOAK_RESTORE_DIAGNOSTIC ",JSON.stringify({"saved_region":state.regional_world.active,"saved_cell":state.cell,"native_uid":state.native_player_uid,"active_native":Session.validate_native(state.regional_world.active,state.ecology,{}),"envelope":Session.validate_envelope(state.regional_world,state.ecology)}))
 print("CITY_SOAK_RESULT ",JSON.stringify(row))
 if "--until-100" in OS.get_cmdline_user_args() and restored and row.checkpoint_written and row.reached_goal and row.committed_boundary and row.power_imbalances==0 and row.steps<100*DAY_STEPS and (not require_survival or row.player_survival_passed):
  await process_frame
  return
 root.remove_child(g);g.free();quit(0 if row.segment_passed and row.checkpoint_written else 1)

func recover_probe(g)->void:
 var file:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_failed_dec14.json"))
 var prior:Variant=JSON.parse_string(FileAccess.get_file_as_string(SOAK_PATH))
 if not file is Dictionary or not prior is Dictionary or not file.get("snapshot") is Dictionary or file.origin!=prior.origin or file.steps<=prior.steps or not g.apply_snapshot(file.snapshot):
  print("CITY_RECOVER_REJECT");root.remove_child(g);g.free();quit(1);return
 var expected:int=int(file.steps)
 var before:Array=file.snapshot.ecology.totals.get("world_legacy_v1",[]).duplicate(true)
 var snapshot:Dictionary=JSON.parse_string(JSON.stringify(g.snapshot()))
 var after:Array=snapshot.ecology.totals.get("world_legacy_v1",[])
 var identical:bool=before.size()==after.size() and before.all(func(e):return before.count(e)==after.count(e))
 var valid:bool=identical and fixed(g.ecology)-int(file.origin)==expected and Session.validate_envelope(snapshot.regional_world,snapshot.ecology) and g.apply_snapshot(snapshot)
 if valid:
  var history:Array=prior.history.duplicate(true)
  var row:Dictionary=file.history.back().duplicate(true);row.restored=true;row.passed=false;row.recovered_archive_order=true;history.append(row)
  var f:=FileAccess.open(SOAK_PATH+".pending",FileAccess.WRITE)
  if f!=null:
   f.store_string(JSON.stringify({"origin":file.origin,"steps":expected,"history":history,"snapshot":snapshot}));f.close()
   valid=DirAccess.rename_absolute(ProjectSettings.globalize_path(SOAK_PATH+".pending"),ProjectSettings.globalize_path(SOAK_PATH))==OK
  else:valid=false
 print("CITY_RECOVER_RESULT ",JSON.stringify({"valid":valid,"steps":expected,"archive_rows":after.size(),"all_original_rows":identical,"minute":snapshot.ecology.minute}))
 root.remove_child(g);g.free();quit(0 if valid else 1)
