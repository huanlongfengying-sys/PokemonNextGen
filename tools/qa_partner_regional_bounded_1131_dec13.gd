extends "res://tools/qa_partner_regional_continue_dec13.gd"
# QA orchestration only: bounded resident native models; same native clock,
# migration transaction and full checkpoint validation as the parent tool.
var states:Dictionary={}
var metrics:Dictionary={}
func all_states()->Dictionary:return states
func remember_model(id:String,w)->void:
 states[id]=w.snapshot()
 for table in [w.animals,w.habitat_records,w.population_retired,w.trainers]:known.merge(table,false)
 worlds={id:w};metrics[id]=super.sample();worlds.clear()
func aggregate()->Dictionary:
 var result:=super.sample();result.regions=states.size()
 for item in metrics.values():
  for key in ["living","eggs","births","hatches","deaths","hidden","rare","shiny","rare_parents","founder_rare_alive","pending_dead","pending_live","expired_live","due_eggs","overdue_eggs","born_living","born_hidden","born_rare","born_dead","rare_dead","hidden_dead","migration_expiries_retained"]:result[key]+=item[key]
  for key in ["max_level","egg_max_age"]:result[key]=maxi(result[key],item[key])
  result.egg_min_remaining=mini(result.egg_min_remaining,item.egg_min_remaining)
  for cause in item.death_causes:result.death_causes[cause]=int(result.death_causes.get(cause,0))+int(item.death_causes[cause])
 return result
func migrate_pair(id:String,uid:String)->bool:
 var w:=S.restore_native(id,states[id],known)
 if w==null:return false
 if not w.animals.has(uid) or not T.M.ready(w,w.animals[uid]):return true
 var target:String=w.animals[uid].region_journey.to
 var dest= S.restore_native(target,states[target],known) if states.has(target) else first_region(target)
 if dest==null:return false
 setup(w);setup(dest)
 for a in dest.animals.values():known[a.uid]=true
 var tx:=T.prepare_scoped(w,dest,id,target,uid,known,true)
 if not tx.ok:tx=T.prepare(w,dest,id,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known,true)
 if not tx.ok:tx=T.prepare(w,dest,id,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known)
 if not tx.ok:
  var reason:String=tx.get("reason","unknown")
  rejected[reason]=int(rejected.get(reason,0))+1
  print("BOUNDED_REJECT ",id," ",target," ",uid," ",reason)
  if reason in ["native_history_or_ownership","preflight_restore"]:return false
  w.animals[uid].erase("region_journey");w.animals[uid].last_region_move=w.minute
  remember_model(id,w);remember_model(target,dest);return true
 transfers+=tx.uids.size()
 remember_model(id,tx.source);remember_model(target,tx.destination)
 print("BOUNDED_TRANSFER ",id," -> ",target," ",tx.uids)
 return true
func run()->void:
 input_path="res://qa_reports/partner_regional_continued_1110_dec13.json"
 output_path="res://qa_reports/partner_regional_bounded_1131_dec13.json"
 var cp:Variant=JSON.parse_string(FileAccess.get_file_as_string(input_path))
 if not cp is Dictionary:quit(2);return
 states=cp.states;var directory:=S.identity_directory(states)
 if not directory.get("ok",false):quit(2);return
 known=directory.known;base=int(cp.base);clock=int(cp.clock)+480;days=cp.daily;first=cp.first;transfers=int(cp.transfers);rejected=cp.rejected;expired=int(cp.expired)
 cp={};directory={}
 var ids:=states.keys();var pending:Dictionary={};var n:=0
 for id in ids:
  var w:=S.restore_native(id,states[id],known)
  if w==null:print("BOUNDED_LOAD_FAILED ",id);quit(2);return
  setup(w)
  while not S.advance_remote_toward(w,clock,0,2):pass
  var candidates:Array=[]
  for a in w.animals.values():
   if a.has("region_journey") and T.M.ready(w,a):candidates.append(a.uid)
  pending[id]=candidates;remember_model(id,w);w=null;n+=1
  if n%10==0:print("BOUNDED_ADVANCED ",n,"/",ids.size());await process_frame
 for id in ids:
  for uid in pending[id]:
   if not migrate_pair(id,uid):quit(2);return
  await process_frame
 var row:=aggregate();var ok:=save()
 print("BOUNDED_PROGRESS ",JSON.stringify(row.merged({"checkpoint_restore":ok,"elapsed_minutes":int((clock-base)/96)})))
 quit(0 if ok else 2)
