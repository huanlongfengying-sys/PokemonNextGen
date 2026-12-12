extends RefCounted
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
## Transaction on detached native models. Failed admission preserves both
## live worlds and all history; it never copies an individual into two maps.
static func localize(w,a:Dictionary,from:String,at:Vector2i)->void:
 for e in a.memories:
  if e.kind in ["competition_warning","competition_warned","competition_yielded"] and not e.data.has("region"):e.data.region=from
 for k in ["rt_position","rt_walk","rt_space","rt_air","space_destination","space_route_goal","space_rejected_goal","space_goal_retry","space_rejected_tree","space_tree_retry","space_ground_reject","space_ground_retry","forage_search","ecology_home","bird_home","bird_detail","bird_survey","bird_warn","bird_avoid","bird_fledge","region_journey"]:
  a.erase(k)
 a.cell=w.xy(at);a.target="";a.activity="rest";a.last_flower=""
 if w.Entities.surface_swimming(w,a,at):a.activity="swim"
 a.last_region_move=w.minute
 if a.has("trainer_anchor"):a.trainer_anchor=a.cell.duplicate()
static func transfer_actor(s,d,id:String,source_id:String,dest_id:String,mode:String,at:Vector2i)->void:
 var a:Dictionary=s.animals[id]
 var from_cell:Array=a.cell.duplicate()
 var residue:int=int(a.get("digestive_residue",0))
 if residue>0:
  s.totals.residue_migrated_out=int(s.totals.get("residue_migrated_out",0))+residue
  d.totals.residue_migrated_in=int(d.totals.get("residue_migrated_in",0))+residue
 var departure_serial:int=int(s.totals.get("battle_serial",0))
 s.regional_history[id]={"actor":a.duplicate(true),"to":dest_id,"minute":s.minute,"serial":departure_serial}
 # No live field or dependent job can be transferred through a historical row.
 s.animals.erase(id);s.space_segments.erase(id);s.journey_paths.erase(id)
 localize(d,a,source_id,at)
 d.regional_history.erase(id)
 d.animals[id]=a
 # A later migrant must see all earlier arrivals in the same wave.
 d.motion_grid.clear();d.motion_index_cache={}
 d.next_uid=A.next_after(dest_id,d.next_uid,int(id.get_slice(":",2)))
 d.totals.battle_serial=maxi(int(d.totals.get("battle_serial",0)),int(s.totals.get("battle_serial",0)))
 var arrival_serial:int=int(d.totals.get("battle_serial",0))
 a.regional_arrival={"from":source_id,"minute":d.minute,"serial":arrival_serial}
 var detail:Dictionary={"from":source_id,"to":dest_id,"from_cell":from_cell,"to_cell":d.xy(at),"mode":mode,"residue":residue,"departure_serial":departure_serial,"arrival_serial":arrival_serial,"hunger":float(a.hunger),"thirst":float(a.thirst)}
 s.event("regional_transfer_out",id,detail);d.event("regional_transfer_in",id,detail)
 d.Relations.remember(a,{"kind":"regional_transfer_in","minute":d.minute,"data":detail})
# This transaction is limited to a single ordinary resident. Sensitive
# jobs, groups, active fields and parked records retain the detached path.
static func scoped_ready(w,id:String)->bool:
 if w.habitat_member_keys.has(id) or w.habitat_records.has(id) or w.cohort_clock_members.has(id) or w.persistent_parked.has(id) or w.coherent_members.has(id) or w.space_segments.has(id) or w.Tribes.group_of(w,id)!="":return false
 if not w.get_signal_connection_list("ecology_receipt").is_empty() or w.motion_event_tracking:return false
 if not w.world_fields.is_empty() or not w.field_runners.is_empty() or not w.field_requests.is_empty():return false
 return true
static func checkpoint(w)->Dictionary:
 # Shallow containers preserve registry order and existing actor identities.
 return {"actors":w.animals.duplicate(),"history":w.regional_history.duplicate(),"events":w.events.duplicate(),"totals":w.totals.duplicate(),"next_uid":w.next_uid,"paths":w.journey_paths.duplicate()}
static func rollback(w,prior:Dictionary)->void:
 w.animals.clear();w.animals.merge(prior.actors,true)
 w.regional_history.clear();w.regional_history.merge(prior.history,true)
 w.journey_paths.clear();w.journey_paths.merge(prior.paths,true)
 w.events.assign(prior.events);w.totals.clear();w.totals.merge(prior.totals,true);w.next_uid=prior.next_uid
 w.recent_event_index_size=-1;w.motion_grid.clear();w.motion_index_cache={}
static func prepare_scoped(s,d,source_id:String,dest_id:String,uid:String,known:Dictionary={})->Dictionary:
 if s.biology_pending() or d.biology_pending() or S.clock(s)!=S.clock(d) or s.get_meta("region_id","")!=source_id or d.get_meta("region_id","")!=dest_id or A.neighbor(source_id,M.delta(source_id,dest_id))!=dest_id:return {"ok":false,"reason":"scope"}
 if not s.animals.has(uid) or not M.ready(s,s.animals[uid]) or s.animals[uid].region_journey.to!=dest_id or not scoped_ready(s,uid) or not scoped_ready(d,uid) or d.animals.has(uid) or d.population_retired.has(uid):return {"ok":false,"reason":"scope"}
 var a:Dictionary=s.animals[uid]
 var delta:=M.delta(source_id,dest_id)
 var along:float=float(a.cell[1])/maxf(1.0,s.map_height-1) if delta.x!=0 else float(a.cell[0])/maxf(1.0,s.map_width-1)
 var medium:String=s.Entities.Basins.medium(s,s.pos(a.cell)) if s.Profiles.aquatic_resident(a) else "marine"
 var at:=M.arrival(d,a,delta,along,medium)
 if at.x<0 or not d.PopulationLimit.room(d,a.species_id):return {"ok":false,"reason":"scope"}
 var ids:Dictionary=known.duplicate()
 for w in [s,d]:
  for source in [w.animals,w.habitat_records,w.population_retired,w.trainers]:
   for id in source:ids[id]=true
 var before_s:=checkpoint(s);var before_d:=checkpoint(d)
 # The unchanged residents, maps and indexes are never copied or restored.
 # Only the migrating actor is copied to preserve a reversible original.
 s.animals[uid]=a.duplicate(true)
 transfer_actor(s,d,uid,source_id,dest_id,"wild",at)
 s.motion_grid.clear();d.motion_grid.clear();s.motion_index_cache={};d.motion_index_cache={}
 # Keep complete native validation, but use validation-only mode: no
 # second materialization, topology install or replacement of live state.
 var source_snapshot:Dictionary=s.snapshot()
 var destination_snapshot:Dictionary=d.snapshot()
 var ok:=S.validate_native(source_id,source_snapshot,ids) and S.validate_native(dest_id,destination_snapshot,ids)
 if not ok:
  rollback(s,before_s);rollback(d,before_d)
  return {"ok":false,"reason":"scope_validation"}
 s.set_meta("regional_known_ids",ids);d.set_meta("regional_known_ids",ids)
 s.cohort_travel_reconcile_token.clear();d.cohort_travel_reconcile_token.clear()
 s.habitat_focus_token.clear();d.habitat_focus_token.clear()
 return {"ok":true,"source":s,"destination":d,"uids":[uid],"in_place":true,"source_snapshot":source_snapshot,"destination_snapshot":destination_snapshot}
static func prepare(source,dest,source_id:String,dest_id:String,mode:String,uid:String,entry:Vector2i,player_at:Vector2i,known:Dictionary={},batch:bool=false)->Dictionary:
 if source.biology_pending() or dest.biology_pending() or S.clock(source)!=S.clock(dest) or A.neighbor(source_id,M.delta(source_id,dest_id))!=dest_id:return {"ok":false,"reason":"clock_or_adjacency"}
 # The temporary density cap is a read-only admission gate. At the
 # shared clock a rejected migrant must not trigger two full restores.
 if mode=="wild":
  if not source.animals.has(uid) or not M.ready(source,source.animals[uid]) or source.animals[uid].region_journey.to!=dest_id:return {"ok":false,"reason":"no_physical_departure"}
  if not dest.PopulationLimit.room(dest,source.animals[uid].species_id):return {"ok":false,"reason":"temporary_family_limit"}
 var ids:Dictionary=known.duplicate()
 for row in [source,dest]:
  for id in row.animals:ids[id]=true
  for id in row.population_retired:ids[id]=true
  for id in row.trainers:ids[id]=true
 var s:=S.restore_native(source_id,source.snapshot(),ids);var d:=S.restore_native(dest_id,dest.snapshot(),ids)
 if s==null or d==null:return {"ok":false,"reason":"preflight_restore"}
 var moving:Array=[]
 if mode=="trainer":
  if not s.trainers.has(s.Trainer.PLAYER):return {"ok":true,"source":s,"destination":d,"uids":[]}
  if d.trainers.has(s.Trainer.PLAYER):return {"ok":false,"reason":"duplicate_trainer"}
  if uid!="":
   var avatar:Dictionary=s.animals.get(uid,{})
   if avatar.get("player_avatar",false)!=true or avatar.hp<=0 or not s.Trainer.quiet(s,avatar) or s.Defense.active(avatar) or not avatar.human_job.is_empty() or s.pos(avatar.cell)!=player_at or not M.at_edge(s,avatar,player_at,M.delta(source_id,dest_id)) or avatar.has("rt_position"):return {"ok":false,"reason":"avatar_not_at_boundary"}
   var probe:Dictionary=avatar.duplicate(true);probe.cell=d.xy(entry)
   if not M.at_edge(d,probe,entry,-M.delta(source_id,dest_id)) or not d.SpatialMotion.landing_clear(d,probe,entry):return {"ok":false,"reason":"avatar_arrival_blocked"}
   moving.append(uid)
  for a in s.animals.values():
   if a.get("trainer_id","")!=s.Trainer.PLAYER:continue
   if not a.alive:return {"ok":false,"reason":"local_corpse"}
   if not s.Trainer.contained(a) and not s.Trainer.recall(s,s.Trainer.PLAYER,player_at,a.uid):return {"ok":false,"reason":"party_not_ready"}
   moving.append(a.uid)
  var cash:int=s.Trainer.money(s,s.Trainer.PLAYER)
  s.event("trainer_wallet_depart",s.Trainer.PLAYER,{"region":dest_id,"amount":cash})
  d.trainers[s.Trainer.PLAYER]=s.trainers[s.Trainer.PLAYER];s.trainers.erase(s.Trainer.PLAYER)
  d.event("trainer_wallet_arrive",d.Trainer.PLAYER,{"region":source_id,"amount":cash})
 elif mode=="wild":
  if not s.animals.has(uid) or not M.ready(s,s.animals[uid]) or s.animals[uid].region_journey.to!=dest_id:return {"ok":false,"reason":"no_physical_departure"}
  moving=[uid]
  if batch:
   # One source and destination transaction for the whole ready wave.
   # Include only residents with their own actual compatible departure.
   var candidates:Array=s.animals.keys();candidates.sort()
   for other in candidates:
    if other==uid:continue
    var a:Dictionary=s.animals[other]
    if a.get("region_journey",{}).get("to","")==dest_id and M.ready(s,a):moving.append(other)
    if moving.size()>=16:break
 else:return {"ok":false,"reason":"mode"}
 var transferred:Array=[]
 for id in moving:
  if d.animals.has(id):return {"ok":false,"reason":"duplicate_actor"}
  var a:Dictionary=s.animals[id]
  var from_cell:Array=a.cell.duplicate()
  var at:=entry
  if mode=="wild":
   if not d.PopulationLimit.room(d,a.species_id):
    if batch and id!=uid:continue
    return {"ok":false,"reason":"temporary_family_limit"}
   var delta:=M.delta(source_id,dest_id)
   var along:float=float(from_cell[1])/maxf(1.0,s.map_height-1) if delta.x!=0 else float(from_cell[0])/maxf(1.0,s.map_width-1)
   var medium:String=s.Entities.Basins.medium(s,s.pos(from_cell)) if s.Profiles.aquatic_resident(a) else "marine"
   at=M.arrival(d,a,delta,along,medium)
   if at.x<0:
    if batch and id!=uid:continue
    return {"ok":false,"reason":"no_compatible_arrival"}
   s.Tribes.leave(s,id,"regional_migration")
  elif a.get("player_avatar",false):s.Tribes.leave(s,id,"regional_migration")
  transfer_actor(s,d,id,source_id,dest_id,mode,at)
  transferred.append(id)
 s.motion_grid.clear();d.motion_grid.clear()
 # Full native validators keep their original requirements. Active local
 # battle/food/nest references cannot be abandoned by a migration.
 var ss:=S.restore_native(source_id,s.snapshot(),ids)
 var dd:=S.restore_native(dest_id,d.snapshot(),ids)
 if ss==null or dd==null:return {"ok":false,"reason":"native_history_or_ownership"}
 return {"ok":true,"source":ss,"destination":dd,"uids":transferred}
