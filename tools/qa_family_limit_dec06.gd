extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var store:=Store.new(Store.FORMAL_PATH)
 var rows:=store.candidates()
 if rows.is_empty():print("NO_SAVE");quit(1);return
 var candidate:Dictionary=rows[0]
 var state:Dictionary=candidate.state.duplicate(true)
 var meta:Dictionary=state.regional_world
 var known:=S.known_ids(state.ecology,meta.dormant)
 var ids:Array=[meta.active];ids.append_array(meta.dormant.keys())
 if OS.get_environment("FAMILY_QA_ACTIVE_ONLY")=="1":ids=[meta.active]
 var old_total:=0;var new_total:=0;var archived_total:=0
 for id in ids:
  var raw:Variant=state.ecology if id==meta.active else S.decode(meta.dormant[id])
  var w:=S.restore_native(id,raw,known)
  if w==null:print("ORIGINAL_RESTORE_FAIL ",id);quit(1);return
  var before:=w.animals.size();var trainers:=w.trainers.duplicate(true)
  var protected:Dictionary={}
  for uid in w.animals:
   if w.animals[uid].get("custody","wild")!="wild":protected[uid]=w.animals[uid].duplicate(true)
  var result:=w.PopulationLimit.retire(w)
  var snap:=w.snapshot()
  var after:=S.restore_native(id,snap,known)
  if after==null:print("REDUCED_RESTORE_FAIL ",id," ",result);quit(1);return
  var wild_count:=0
  for a in after.animals.values():
   if after.PopulationLimit.wild(a):wild_count+=1
  if wild_count!=after.PopulationLimit.selected(after).values().reduce(func(n,ids):return n+ids.size(),0) or after.trainers!=trainers or not protected.keys().all(func(uid):return after.animals.has(uid)) or before!=after.animals.size()+int(result.removed):
   print("INVARIANT_FAIL ",id);quit(1);return
  old_total+=before;new_total+=after.animals.size();archived_total+=int(result.removed)
  print("FAMILY_PASS ",id," ",before," -> ",after.animals.size()," wild_families=",wild_count," archived=",result.removed)
  if id==meta.active:state.ecology=snap
  else:meta.dormant[id]=S.encode(snap)
  w=null;after=null
 if not S.validate_envelope(meta,state.ecology):print("GLOBAL_RESTORE_FAIL");quit(1);return
 print("FAMILY_VALIDATED revision=",candidate.revision," regions=",ids.size()," before=",old_total," after=",new_total," retired=",archived_total)
 if OS.get_environment("FAMILY_COMMIT")=="1":
  if ids.size()!=1+meta.dormant.size():print("PARTIAL_COMMIT_REFUSED");quit(1);return
  # No alternate active save. Refuse concurrent edits, preserve original
  # bytes, and use the official alternating-slot transaction.
  var latest:=store.candidates()
  if latest.is_empty() or latest[0].revision!=candidate.revision or latest[0].state!=candidate.state:print("CONCURRENT_SAVE_REFUSED");quit(1);return
  var backup:=store.preserve_originals()
  if not backup.ok:print("BACKUP_FAIL");quit(1);return
  store.adopt(candidate)
  if not store.commit(state):print("COMMIT_FAIL");quit(1);return
  print("FAMILY_COMMITTED revision=",store.revision," slot=",store.active_slot," backups=",backup.files.keys())
 quit(0)
