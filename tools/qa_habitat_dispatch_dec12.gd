extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
func _initialize():call_deferred("run")
func run():
 if "--admission-member-source" in OS.get_cmdline_user_args():admission_member_source();return
 if "--active-paid-workset" in OS.get_cmdline_user_args():active_paid_workset();return
 if "--habitat-shared-workset" in OS.get_cmdline_user_args():shared_workset();return
 if "--task-proof" in OS.get_cmdline_user_args():task_proof();return
 var id:="7,5"
 var a:=S.create_at_epoch(id,360*96)
 if a==null:quit(2);return
 if "--dense" in OS.get_cmdline_user_args():
  a=S.model(S.Atlas.ANCHOR);a.setup();id=S.Atlas.ANCHOR
  a.totals.population_density_full=true
  if not a.KantoTrialMap.install_founders(a) or a.animals.size()!=296:quit(2);return
 var baseline:Dictionary=JSON.parse_string(JSON.stringify(a.snapshot()))
 a=S.restore_native(id,baseline)
 var b:=S.restore_native(id,baseline)
 if b==null:quit(2);return
 for w in [a,b]:
  w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
  O.admit(w)
 b.habitat_dispatch_enabled=false
 var equal:=true;var mismatch:=[]
 var ta:=0;var tb:=0;var schedule_ok:=true;var hourly_ok:=true;var group_rows_ok:=true
 for i in range(16):
  var t:=Time.get_ticks_usec();a.tick();ta+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();b.tick();tb+=Time.get_ticks_usec()-t
  var scheduled:Dictionary={}
  var calendar:Dictionary=a.task_calendar.lane("habitat")
  for due in calendar.buckets:
   for key in calendar.buckets[due]:
    if scheduled.has(key) or not a.habitat_groups.has(key) or int(a.habitat_groups[key].due)!=int(due):schedule_ok=false
    scheduled[key]=true
  if scheduled.size()!=a.habitat_groups.size():schedule_ok=false
  var times:Array=calendar.buckets.keys();times.sort()
  if times!=calendar.times or calendar.members.size()!=scheduled.size():schedule_ok=false
  var hourly:Dictionary={}
  for key in a.habitat_groups:
   var g:Dictionary=a.habitat_groups[key]
   if O.Macro.Tribes.POLICY.has(O.Macro.Tribes.family({"species_id":g.species})) or g.has("quiet_until") and not g.has("lifecycle_due") and bool(g.get("pair_possible",true)) and not O.Profiles.bird({"species_id":g.species}) and not O.Profiles.rodent({"species_id":g.species}):hourly[key]=true
  if hourly!=a.habitat_hourly_groups:hourly_ok=false
  if a.habitat_group_rows.size()!=a.habitat_groups.size():group_rows_ok=false
  for key in a.habitat_groups:
   var g:Dictionary=a.habitat_groups[key]
   var sector:String=O.Macro.key(g.anchor)
   var cave:String="";var basin:String=""
   if key.begins_with("cave:"):cave=key.substr(5,key.rfind(":")-5)
   else:basin=key.substr(sector.length()+1,key.rfind(":")-sector.length()-1)
   var row:Dictionary={"sector":sector,"basin":basin,"pool":sector+":"+basin if cave=="" else "cave:"+cave,"species":g.species,"cave":cave}
   if a.habitat_group_rows.get(key,{})!=row:group_rows_ok=false
  var x:=JSON.stringify(a.snapshot(),"",true);var y:=JSON.stringify(b.snapshot(),"",true)
  if x!=y:
   # Canonical JSON numeric roundtrip normalizes native int/float fields.
   var xx:Dictionary=JSON.parse_string(x);var yy:Dictionary=JSON.parse_string(y)
   if xx!=yy:
    equal=false;mismatch.append([i,xx.keys().filter(func(k):return xx[k]!=yy.get(k))])
    if mismatch.size()==1:
     print("FIRST_EVENT_DIFF ",JSON.stringify(xx.events.filter(func(e):return e not in yy.events).slice(0,3))," VS ",JSON.stringify(yy.events.filter(func(e):return e not in xx.events).slice(0,3)))
 print("HABITAT_DISPATCH ",JSON.stringify({"equal":equal,"schedule_ok":schedule_ok,"hourly_index_ok":hourly_ok,"group_rows_ok":group_rows_ok,"mismatch":mismatch,"skips":a.habitat_dispatch_skips,"reference_scans":b.habitat_dispatch_scans,"actual_scans":a.habitat_dispatch_scans,"group_visits":[b.habitat_deadline_visits,a.habitat_deadline_visits],"reference_ms":tb/1000.0,"actual_ms":ta/1000.0,"population":a.total_population(),"restore":S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))!=null}))
 quit(0 if equal and schedule_ok and hourly_ok and group_rows_ok and a.habitat_dispatch_skips>0 and a.habitat_dispatch_scans<b.habitat_dispatch_scans else 1)

# The ONLY difference is the per-admission member source. The baseline
# repeats native full-registry loops for child families, branch occupancy
# and cave exclusions. Both branches still call the exact same adoption,
# wake, cohort, epoch, reproduction and reindex owners at the same time.
# Full snapshots/receipts and every live membership/calendar table must
# remain bit-for-bit identical after far, near and far ownership transitions.
func admission_member_source():
 var id:="7,5";var dense:bool="--dense" in OS.get_cmdline_user_args()
 var seed:=S.create_at_epoch(id,360*96)
 if seed==null:quit(2);return
 if dense:
  seed=S.model(S.Atlas.ANCHOR);seed.setup();id=S.Atlas.ANCHOR
  seed.totals.population_density_full=true
  if not seed.KantoTrialMap.install_founders(seed) or seed.animals.size()!=296:quit(2);return
 var state:Dictionary=JSON.parse_string(JSON.stringify(seed.snapshot()))
 var a:=S.restore_native(id,state.duplicate(true))
 var b:=S.restore_native(id,state.duplicate(true))
 if a==null or b==null:quit(2);return
 for w in [a,b]:
  w.set_meta("habitat_owner_enabled",true)
  w.set_meta("lod_motion_focus",Vector2i(-1,-1))
 a.set_meta("habitat_admission_member_source",true)
 b.set_meta("habitat_admission_member_source",false)
 O.admit(a);O.admit(b)
 var initially_archived:int=a.habitat_records.size()
 var equal:=true;var failure_step:=-1;var different:Array=[]
 var steps:int=12 if dense else 48
 var wakes:int=0;var reentries:int=0;var admissions_before_return:int=0
 var focus:Vector2i=Vector2i(-1,-1)
 if not a.habitat_records.is_empty():
  var candidates:Array=a.habitat_records.keys();candidates.sort()
  focus=a.pos(a.habitat_records[candidates[0]].cell)
 for i in range(steps):
  if i==4 and focus.x>=0:
   for w in [a,b]:
    w.set_meta("lod_motion_focus",focus)
    w.cohort_focus_changed()
   wakes=a.habitat_wakes
  if i==8 and focus.x>=0:
   admissions_before_return=a.habitat_admissions
   for w in [a,b]:
    w.set_meta("lod_motion_focus",Vector2i(-1,-1))
    w.cohort_focus_changed()
   reentries=a.habitat_admissions-admissions_before_return
  if a.habitat_member_keys!=b.habitat_member_keys or a.habitat_groups!=b.habitat_groups or a.habitat_pending_wake!=b.habitat_pending_wake:
   equal=false;failure_step=i;different=["immediate_membership"];break
  a.tick();b.tick()
  var sa:Dictionary=JSON.parse_string(JSON.stringify(a.snapshot()))
  var sb:Dictionary=JSON.parse_string(JSON.stringify(b.snapshot()))
  if sa!=sb:
   equal=false;failure_step=i
   different=sa.keys().filter(func(k):return sa[k]!=sb.get(k))
   break
  var ca:Dictionary=a.task_calendar.lane("habitat")
  var cb:Dictionary=b.task_calendar.lane("habitat")
  if a.habitat_member_keys!=b.habitat_member_keys or a.habitat_groups!=b.habitat_groups or a.habitat_group_rows!=b.habitat_group_rows or a.habitat_hourly_groups!=b.habitat_hourly_groups or a.habitat_pending_wake!=b.habitat_pending_wake or ca.times!=cb.times or ca.members!=cb.members or ca.buckets!=cb.buckets:
   equal=false;failure_step=i;different=["ownership_or_calendar"];break
  if a.rng.state!=b.rng.state or a.habitat_admissions!=b.habitat_admissions or a.habitat_wakes!=b.habitat_wakes or a.habitat_births!=b.habitat_births or a.habitat_meals!=b.habitat_meals or a.habitat_drinks!=b.habitat_drinks:
   equal=false;failure_step=i;different=["rng_or_transactions"];break
 print("HABITAT_ADMISSION_MEMBER_SOURCE ",JSON.stringify({"exact":equal,"initial_archive":initially_archived,"wake_count":wakes,"reentry_admissions":reentries,"steps":steps,"dense":dense,"failure_step":failure_step,"different":different}))
 quit(0 if equal and initially_archived>0 and (focus.x<0 or wakes>0 and reentries>0) else 1)

# Strict native reference: identical world, RNG, event calendar and
# paid transactions. The only difference is iterating all budget keys
# versus omitting keys whose remaining minutes are below both action
# thresholds. No biological event or dispatch interval is deferred.
func active_paid_workset():
 var admissible:=true;var combinations:=0
 for x in range(13):
  for y in range(13):
   for z in range(13):
    var initial:Dictionary={"a":x,"b":y,"c":z}
    var planned:Array=O.Kernel.paid_work_ids(initial,2)
    var original:Array=initial.keys()
    var expected:Array=original.filter(func(uid):return int(initial[uid])>=2)
    if planned!=expected:admissible=false
    # Native late supply can only debit minutes. A subsequent egg
    # clearance can also only debit them. Then migration requires >=2.
    var old:Dictionary=initial.duplicate()
    var actual:Dictionary=initial.duplicate()
    var old_receipts:Array=[];var new_receipts:Array=[]
    for uid in original:
     if int(old[uid])>=5:old_receipts.append("supply:"+uid);old[uid]=int(old[uid])-3
    for uid in planned:
     if int(actual[uid])>=5:new_receipts.append("supply:"+uid);actual[uid]=int(actual[uid])-3
    for uid in original:
     if int(old[uid])>=5:old_receipts.append("yield:"+uid);old[uid]=int(old[uid])-5
    for uid in planned:
     if int(actual[uid])>=5:new_receipts.append("yield:"+uid);actual[uid]=int(actual[uid])-5
    for uid in original:
     if int(old[uid])>=2:old_receipts.append("migrate:"+uid)
    for uid in planned:
     if int(actual[uid])>=2:new_receipts.append("migrate:"+uid)
    if old!=actual or old_receipts!=new_receipts:admissible=false
    combinations+=1
 if not admissible:print("ACTIVE_PAID_WORKSET_STATIC_MISMATCH");quit(1);return
 var id:="7,5"
 var source:=S.create_at_epoch(id,360*96)
 if source==null:quit(2);return
 var dense:bool="--dense" in OS.get_cmdline_user_args()
 if dense:
  source=S.model(S.Atlas.ANCHOR);source.setup();id=S.Atlas.ANCHOR
  source.totals.population_density_full=true
  if not source.KantoTrialMap.install_founders(source) or source.animals.size()!=296:quit(2);return
 var baseline:Dictionary=JSON.parse_string(JSON.stringify(source.snapshot()))
 var a:=S.restore_native(id,baseline.duplicate(true))
 var b:=S.restore_native(id,baseline.duplicate(true))
 if a==null or b==null:quit(2);return
 for w in [a,b]:
  w.set_meta("habitat_owner_enabled",true)
  w.set_meta("lod_motion_focus",Vector2i(-1,-1))
 O.admit(a);O.admit(b)
 var staged:Array=a.habitat_records.keys();staged.sort()
 var active:int=0
 # Exercise real native food, water, migration and recovery with the
 # actual ecology actors/resources, not synthetic receipts in either world.
 for uid in staged:
  var actor:Dictionary=a.habitat_records[uid]
  if not actor.alive or actor.is_egg or actor.hp<=0 or not O.Profiles.stage(actor,"adult") or actor.species_id=="HUMAN":continue
  var peer:Dictionary=b.habitat_records.get(uid,{})
  if peer.is_empty():continue
  var hunger:float=59.0+float(active%4)*5.0
  var thirst:float=52.0+float(active%3)*7.0
  for resident in [actor,peer]:
   resident.hunger=hunger
   resident.thirst=thirst
   resident.energy=85.0
  active+=1
  if active>=24:break
 var same:=true;var calendar_same:=true;var rng_same:=true
 var failure_step:=-1;var different:Array=[]
 var first_events:int=a.habitat_group_events
 var ticks:int=12 if dense else 48
 for i in range(ticks):
  a.tick();b.tick()
  var sa:Dictionary=JSON.parse_string(JSON.stringify(a.snapshot()))
  var sb:Dictionary=JSON.parse_string(JSON.stringify(b.snapshot()))
  if sa!=sb:
   same=false;failure_step=i
   different=sa.keys().filter(func(key):return sa[key]!=sb.get(key))
   break
  var ca:Dictionary=a.task_calendar.lane("habitat")
  var cb:Dictionary=b.task_calendar.lane("habitat")
  if a.habitat_groups!=b.habitat_groups or ca.times!=cb.times or ca.members!=cb.members or ca.buckets!=cb.buckets:
   calendar_same=false;failure_step=i;break
  if a.rng.state!=b.rng.state or a.habitat_meals!=b.habitat_meals or a.habitat_drinks!=b.habitat_drinks or a.habitat_births!=b.habitat_births or a.habitat_group_events!=b.habitat_group_events:
   rng_same=false;failure_step=i;break
 print("HABITAT_ACTIVE_PAID_WORKSET_REPLAY ",JSON.stringify({"boundary_combinations":combinations,"subset_exact":admissible,"native_snapshot_exact":same,"calendar_exact":calendar_same,"rng_transactions_exact":rng_same,"stressed_adults":active,"group_events":a.habitat_group_events-first_events,"ticks":ticks,"dense":dense,"failure_step":failure_step,"different_keys":different}))
 quit(0 if admissible and same and calendar_same and rng_same and active>0 and a.habitat_group_events>first_events else 1)

# Compare the original nine per-group sector collections with the shared
# phase-local UID source, including mutations AFTER the first index build.
# A native movement that changes sectors must be excluded by both paths:
# the historical index already had fixed source-sector membership.
func original_hunters(s:Dictionary,idx:Dictionary,anchor:Vector2i)->Array:
 var rows:Array=[]
 for dy in range(-1,2):
  for dx in range(-1,2):
   for a in O.Macro.habitat_candidates(s,idx,O.Macro.key(anchor+Vector2i(dx,dy))):
    if a.alive and a.hp>0 and not a.is_egg and O.Profiles.hunts(a):rows.append(a.uid)
 return rows

func neighborhood_proof()->bool:
 var anchor:=Vector2i(4,4)
 var size:int=O.Macro.SECTOR
 var center:=anchor*size+Vector2i(5,7)
 var s:Dictionary={"animals":{}}
 s.animals["bird"]={"uid":"bird","species_id":"PIDGEOT","cell":[center.x,center.y],"alive":true,"hp":18,"is_egg":false}
 s.animals["neutral"]={"uid":"neutral","species_id":"SNORLAX","cell":[center.x+3,center.y],"alive":true,"hp":18,"is_egg":false}
 s.animals["edge"]={"uid":"edge","species_id":"ARBOK","cell":[center.x-size,center.y],"alive":true,"hp":18,"is_egg":false}
 s.animals["away"]={"uid":"away","species_id":"ARBOK","cell":[center.x+size*3,center.y],"alive":true,"hp":18,"is_egg":false}
 var idx:Dictionary={}
 for step in range(6):
  var expected:Array=original_hunters(s,idx,anchor)
  var actual:Array=O.Macro.habitat_neighborhood_hunters(s,idx,anchor).map(func(a):return a.uid)
  if expected!=actual:
   print("HABITAT_THREAT_SOURCE_DIFF ",JSON.stringify({"step":step,"reference":expected,"actual":actual}))
   return false
  if step==0:s.animals.neutral.species_id="ARBOK" # New hunter in existing source bucket.
  elif step==1:s.animals.bird.alive=false
  elif step==2:s.animals.edge.cell=[center.x+size,center.y] # Moves out of original source bucket.
  elif step==3:
   s.animals.bird.alive=true
   s.animals.bird.is_egg=true
  elif step==4:s.animals["arrived"]={"uid":"arrived","species_id":"ARBOK","cell":[center.x,center.y],"alive":true,"hp":18,"is_egg":false} # Later admission excluded by original fixed index.
 return true

# No event is delayed or skipped. Both worlds have an identical native
# checkpoint, RNG, calendar and habitat members; only the two redundant
# candidate-enumeration paths differ. Compare EVERY snapshot and receipt.
func shared_workset():
 var spatial_ok:=neighborhood_proof()
 var id:="7,5";var seed:=S.create_at_epoch(id,360*96)
 if seed==null:quit(2);return
 if "--dense" in OS.get_cmdline_user_args():
  seed=S.model(S.Atlas.ANCHOR);seed.setup();id=S.Atlas.ANCHOR
  seed.totals.population_density_full=true
  if not seed.KantoTrialMap.install_founders(seed) or seed.animals.size()!=296:quit(2);return
 var baseline:Dictionary=JSON.parse_string(JSON.stringify(seed.snapshot()))
 var a:=S.restore_native(id,baseline.duplicate(true))
 var b:=S.restore_native(id,baseline.duplicate(true))
 if a==null or b==null:quit(2);return
 for w in [a,b]:
  w.set_meta("habitat_owner_enabled",true)
  w.set_meta("lod_motion_focus",Vector2i(-1,-1))
 # After the recorded independent A/B proof, retain only native deterministic replay.
 O.admit(a);O.admit(b)
 var snapshot_same:=true;var calendar_same:=true;var ledger_same:=true
 var failure_step:=-1;var failure_keys:Array=[]
 var first_events:int=a.habitat_group_events
 var ticks:int=8 if "--dense" in OS.get_cmdline_user_args() else 32
 for i in range(ticks):
  a.tick();b.tick()
  var left:Dictionary=JSON.parse_string(JSON.stringify(a.snapshot()))
  var right:Dictionary=JSON.parse_string(JSON.stringify(b.snapshot()))
  if left!=right:
   snapshot_same=false;failure_step=i
   failure_keys=left.keys().filter(func(k):return left[k]!=right.get(k))
   break
  var lane_a:Dictionary=a.task_calendar.lane("habitat")
  var lane_b:Dictionary=b.task_calendar.lane("habitat")
  if a.habitat_groups!=b.habitat_groups or lane_a.times!=lane_b.times or lane_a.members!=lane_b.members or lane_a.buckets!=lane_b.buckets:
   calendar_same=false;failure_step=i;break
  if a.habitat_births!=b.habitat_births or a.habitat_meals!=b.habitat_meals or a.habitat_drinks!=b.habitat_drinks or a.habitat_group_events!=b.habitat_group_events or a.rng.state!=b.rng.state:
   ledger_same=false;failure_step=i;break
 var observed:int=a.habitat_group_events-first_events
 print("HABITAT_SHARED_WORKSET ",JSON.stringify({"spatial_exact":spatial_ok,"snapshot_exact":snapshot_same,"calendar_exact":calendar_same,"ledger_exact":ledger_same,"group_events":observed,"ticks":ticks,"first_failure_step":failure_step,"failure_keys":failure_keys,"dense":"--dense" in OS.get_cmdline_user_args()}))
 quit(0 if spatial_ok and snapshot_same and calendar_same and ledger_same and observed>0 else 1)

func task_proof():
 var id:="7,5";var w:=S.create_at_epoch(id,360*96)
 if w==null:quit(2);return
 var units:=[0,0];var old_units:=[0,0];var same:=true;var cases:=0;var admitted:=0;var sessions:=0
 for i in range(8):
  var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
  var a:=S.restore_native(id,snap.duplicate(true));var b:=S.restore_native(id,snap.duplicate(true))
  if a==null or b==null:quit(2);return
  var ids:Array=a.animals.keys();ids.sort()
  for uid in ids:a.Leisure.tick_cancel_actor(a,uid)
  for uid in ids:
   var actor:Dictionary=a.animals[uid]
   if a.archived_actor(uid) or a.HumanNPC.Adventure.reserved(a,actor):continue
   if actor.leisure_id!="" or not a.Leisure.eligible(actor) or a.duel_of(uid)!="":continue
   if a.expanded_formal_kanto and a.staggered_ticklist_enabled and actor.entertainment>20 and actor.social>25 and not a.optional_due(actor,15):continue
   admitted+=1;a.Leisure.tick_admit_actor(a,uid,ids)
  var active:Array=a.activities.keys();active.sort();sessions+=active.size()
  for sid in active:a.Leisure.tick_session(a,sid)
  old_units[0]+=ids.size()*2+active.size()+1
  var state:Dictionary={}
  while true:
   units[0]+=1
   if b.Leisure.advance_tick(b,state):break
  if a.snapshot()!=b.snapshot():same=false;print("TASK_LEISURE_DIFF ",i);break
  var handled:Dictionary={}
  for uid in ids:a.Courtship.kanto_existing(a,uid,handled)
  old_units[1]+=ids.size()+1
  if a.minute%30==0:
   for uid in ids:
    var options:Array=a.Courtship.kanto_options(a,uid,ids);old_units[1]+=1
    for row in options:
     old_units[1]+=1
     var actor:Dictionary=a.animals[uid];var peer:Dictionary=a.animals.get(row.id,{})
     if peer.is_empty() or not peer.courtship.is_empty():continue
     var bird:bool=a.Profiles.same_family(actor,peer) and a.Profiles.bird(actor) and a.Profiles.bird(peer) and a.Profiles.get_profile(actor).has("breed") and a.Profiles.get_profile(peer).has("breed")
     if (a.Courtship.plan(a,actor,peer) if bird else a.Courtship.kanto_plan(a,actor,peer)):break
    old_units[1]+=1
  state={}
  while true:
   units[1]+=1
   if b.Courtship.advance_kanto(b,state):break
  if a.snapshot()!=b.snapshot():same=false;print("TASK_COURTSHIP_DIFF ",i);break
  cases+=1;w.tick()
 print("TASK_DISPATCH_PROOF ",JSON.stringify({"cases":cases,"same":same,"reference_units":old_units,"actual_units":units,"admissions":admitted,"sessions":sessions}))
 quit(0 if same and cases==8 and units[0]<old_units[0] and units[1]<old_units[1] else 1)

