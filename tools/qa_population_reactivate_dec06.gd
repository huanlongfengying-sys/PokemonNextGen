extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var candidates:=Save.new(Save.FORMAL_PATH).candidates()
 if candidates.is_empty():quit(1);return
 var state:Dictionary=candidates[0].state
 var meta:Dictionary=state.regional_world
 var known:=S.known_ids(state.ecology,meta.dormant)
 var states:Dictionary={meta.active:state.ecology}
 for id in meta.dormant:states[id]=S.decode(meta.dormant[id])
 var count:=0;var population:=0;var relocated:=0
 for id in states:
  var source:Dictionary=states[id]
  var w:=S.restore_native(id,source,known)
  if w==null:print("SOURCE_FAIL ",id);quit(1);return
  var archived:Dictionary=w.population_retired.duplicate(true)
  var before:=w.snapshot()
  var result:Dictionary=w.PopulationLimit.reactivate(w)
  if not result.ok:print("REACTIVATE_FAIL ",id," ",result);quit(1);return
  var after:=w.snapshot()
  if w.animals.size()!=before.animals.size()+archived.size() or w.next_uid!=int(before.next_uid) or w.resources!=before.resources or w.minute!=int(before.minute) or w.population_retired.size()!=0:
   print("CONSERVATION_FAIL ",id);quit(1);return
  for uid in archived:
   for field in ["uid","personal_id","species_id","level","age","hp","hunger","thirst","iv","ev","relationships","parents","digestive_residue","move_memory","skill_clock"]:
    if archived[uid].get(field)!=w.animals[uid].get(field):print("IDENTITY_FAIL ",id," ",uid," ",field);quit(1);return
  if not S.validate_native(id,after,known):print("RESTORE_FAIL ",id," count=",archived.size());quit(1);return
  states[id]=after
  count+=int(result.restored);population+=w.animals.size();relocated+=int(result.relocated)
  print("REACTIVATE_REGION ",id," restored=",result.restored," population=",w.animals.size())
 var directory:=S.identity_directory(states)
 if not directory.get("ok",false):print("DIRECTORY_FAIL");quit(1);return
 print("REACTIVATE_ALL revision=",candidates[0].revision," regions=",states.size()," restored=",count," population=",population," relocated=",relocated)
 quit(0)
