extends RefCounted
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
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
 if a.get("species_id","")=="HUMAN" and not a.get("player_avatar",false):
  a.human_mind.home={};a.human_mind.erase("crops");a.human_mind.aim="";a.human_mind.erase("personal_work")
  # A roaming trainer keeps the vocation, not a fictitious occupied
  # workplace. The actual gym staff are excluded from this migration.
  if a.human_mind.get("occupation",{}).get("role","")=="trainer":
   a.human_mind.occupation={"region":str(w.get_meta("region_id")),"role":"trainer","door":[-1,-1]}
  w.HumanNPC.Brain.remember(a.human_mind,"market_arrival",true,str(w.get_meta("region_id")),w.minute)
 if a.has("trainer_anchor"):a.trainer_anchor=a.cell.duplicate()
static func transfer_actor(s,d,id:String,source_id:String,dest_id:String,mode:String,at:Vector2i,route:String="")->void:
 var a:Dictionary=s.animals[id]
 var from_cell:Array=a.cell.duplicate()
 var residue:int=int(a.get("digestive_residue",0))
 if residue>0:
  s.totals.residue_migrated_out=int(s.totals.get("residue_migrated_out",0))+residue
  d.totals.residue_migrated_in=int(d.totals.get("residue_migrated_in",0))+residue
 var departure_serial:int=int(s.totals.get("battle_serial",0))
 s.regional_history[id]={"actor":a.duplicate(true),"to":dest_id,"minute":s.minute,"serial":departure_serial}
 if route!="":s.regional_history[id].route=route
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
 if route!="":a.regional_arrival.route=route;detail.route=route
 s.event("regional_transfer_out",id,detail);d.event("regional_transfer_in",id,detail)
 d.Relations.remember(a,{"kind":"regional_transfer_in","minute":d.minute,"data":detail})
 if mode=="trainer" and route=="" and d.Trainer.owned(a,d.Trainer.PLAYER) and not d.Trainer.stored(a):Partner.earned(d,a,d.Trainer.PLAYER,"travel",source_id+" → "+dest_id,dest_id,4320)
# This transaction is limited to a single ordinary resident. Sensitive
# jobs, groups, active fields and parked records retain the detached path.
static func scoped_ready(w,id:String)->bool:
 if w.animals.get(id,{}).get("species_id","")=="HUMAN":return false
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
static func candidate_scoped(s,d,source_id:String,dest_id:String,uid:String,known:Dictionary={},batch:bool=false,static_s:Dictionary={},static_d:Dictionary={})->Dictionary:
 if s.biology_pending() or d.biology_pending() or S.clock(s)!=S.clock(d) or s.get_meta("region_id","")!=source_id or d.get_meta("region_id","")!=dest_id or A.neighbor(source_id,M.delta(source_id,dest_id))!=dest_id:return {"ok":false,"reason":"scope"}
 if not s.animals.has(uid) or not M.ready(s,s.animals[uid]) or s.animals[uid].region_journey.to!=dest_id:return {"ok":false,"reason":"scope"}
 var moving:Array=[uid]
 if batch:
  var candidates:Array=s.animals.keys();candidates.sort()
  for other in candidates:
   if other==uid:continue
   var a:Dictionary=s.animals[other]
   if a.get("region_journey",{}).get("to","")==dest_id and M.ready(s,a):moving.append(other)
   if moving.size()>=16:break
 # Reject the whole scoped path before mutating if any member needs the
 # original detached transaction. Preserve the reference wave semantics.
 for id in moving:
  if not scoped_ready(s,id) or not scoped_ready(d,id) or d.animals.has(id) or d.population_retired.has(id):return {"ok":false,"reason":"scope"}
 var ids:Dictionary=known.duplicate()
 for w in [s,d]:
  for source in [w.animals,w.habitat_records,w.population_retired,w.trainers]:
   for id in source:ids[id]=true
 var before_s:=checkpoint(s);var before_d:=checkpoint(d)
 var tx:Dictionary={"ok":true,"source":s,"destination":d,"uids":[],"in_place":true,"before_s":before_s,"before_d":before_d,"known":ids}
 var delta:=M.delta(source_id,dest_id)
 for id in moving:
  var a:Dictionary=s.animals[id]
  var along:float=float(a.cell[1])/maxf(1.0,s.map_height-1) if delta.x!=0 else float(a.cell[0])/maxf(1.0,s.map_width-1)
  var medium:String=s.Entities.Basins.medium(s,s.pos(a.cell)) if s.Profiles.aquatic_resident(a) else "marine"
  var at:=M.arrival(d,a,delta,along,medium) if d.PopulationLimit.room(d,a.species_id) else Vector2i(-1,-1)
  if at.x<0:
   if batch and id!=uid:continue
   rollback_candidate(tx);return {"ok":false,"reason":"scope"}
  # Only changed actors are copied, never the unchanged terrain or residents.
  s.animals[id]=a.duplicate(true)
  transfer_actor(s,d,id,source_id,dest_id,"wild",at)
  tx.uids.append(id)
 s.motion_grid.clear();d.motion_grid.clear();s.motion_index_cache={};d.motion_index_cache={}
 # One exact snapshot/validation per region for an entire accepted wave.
 tx.source_snapshot=s.snapshot(static_s);tx.destination_snapshot=d.snapshot(static_d)
 return tx
static func rollback_candidate(tx:Dictionary)->void:
 rollback(tx.source,tx.before_s);rollback(tx.destination,tx.before_d)
static func accept_candidate(tx:Dictionary)->Dictionary:
 for w in [tx.source,tx.destination]:
  w.set_meta("regional_known_ids",tx.known)
  w.cohort_travel_reconcile_token.clear();w.habitat_focus_token.clear()
 tx.erase("before_s");tx.erase("before_d");tx.erase("known")
 return tx
# Same executor, on the sole model-owner thread. Encode the dormant
# payload before releasing ownership, never expose a half-published pair.
static func prepare_leased(s,d,source_id:String,dest_id:String,uid:String,known:Dictionary,batch:bool,active_id:String)->Dictionary:
 var tx:=prepare_scoped(s,d,source_id,dest_id,uid,known,batch)
 if not tx.ok:tx=prepare(s,d,source_id,dest_id,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known,batch)
 if batch and not tx.ok:tx=prepare(s,d,source_id,dest_id,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known)
 var packed:Dictionary={}
 if tx.ok:
  for id in [source_id,dest_id]:
   if id==active_id:continue
   var state:Dictionary=tx.get("source_snapshot",{}) if id==source_id else tx.get("destination_snapshot",{})
   if state.is_empty():state=tx.source.snapshot() if id==source_id else tx.destination.snapshot()
   var identities:Dictionary={};var departure:=S.departure(state,tx.source if id==source_id else tx.destination)
   for actor in state.animals.values():
    identities[actor.uid]=true
   for rows in [state.get("population_retired",{}),state.get("trainers",{})]:
    for k in rows:identities[k]=true
   packed[id]={"snapshot":S.encode(state),"clock":S.snapshot_clock(state),"identities":identities,"departure":departure}
 return {"tx":tx,"rows":packed,"source":s,"model":d,"ready":true}
# Restore, catch up and validate the other owner on the same exclusive
# lease. The active model cannot progress past the shared transfer clock.
static func prepare_leased_dormant(active,source_id:String,dest_id:String,uid:String,known:Dictionary,prior:Variant,goal:int,active_id:String)->Dictionary:
 var other_id:=dest_id if source_id==active_id else source_id
 var saved:Variant=S.decode(prior) if prior is String else prior
 var remote:=S.restore_native(other_id,saved,known)
 if remote==null or S.clock(remote)>goal or S.clock(active)!=goal:return {"ready":false}
 var s=active if source_id==active_id else remote
 var d=remote if source_id==active_id else active
 if not s.animals.has(uid) or not M.ready(s,s.animals[uid]):return {"ready":false}
 if not S.advance_toward(active,goal,0):return {"ready":false}
 for i in range(8):
  if S.advance_remote_toward(remote,goal,0,2):break
 if S.clock(remote)!=goal or remote.biology_pending():return {"ready":false}
 var batch:bool=s.animals.values().any(func(a):return a.uid!=uid and a.get("region_journey",{}).get("to","")==dest_id and M.ready(s,a))
 return prepare_leased(s,d,source_id,dest_id,uid,known,batch,active_id)
static func prepare_scoped(s,d,source_id:String,dest_id:String,uid:String,known:Dictionary={},batch:bool=false)->Dictionary:
 # The authoritative live models are the trust boundary. Only this
 # synchronous primitive may reuse unchanged static validation. Staged
 # worker jobs and all persisted journals still get complete validation.
 var proof_s:=S.transfer_static_proof(s);var proof_d:=S.transfer_static_proof(d)
 var tx:=candidate_scoped(s,d,source_id,dest_id,uid,known,batch,proof_s,proof_d)
 if not tx.ok:return tx
 tx.static_delta=S.unchanged_transfer_static(source_id,tx.source_snapshot,proof_s) and S.unchanged_transfer_static(dest_id,tx.destination_snapshot,proof_d)
 if not S.validate_transfer_delta(source_id,tx.source_snapshot,tx.known,proof_s) or not S.validate_transfer_delta(dest_id,tx.destination_snapshot,tx.known,proof_d):
  rollback_candidate(tx)
  return {"ok":false,"reason":"scope_validation"}
 return accept_candidate(tx)
# Prepare then undo the tentative local edit before the asynchronous job.
# Replay only if the complete native candidate still matches the validated
# immutable result. No stale ownership, RNG, ledger or actor can be published.
static func stage_scoped(s,d,source_id:String,dest_id:String,uid:String,known:Dictionary={})->Dictionary:
 var tx:=candidate_scoped(s,d,source_id,dest_id,uid,known)
 if not tx.ok:return tx
 rollback_candidate(tx)
 return {"ok":true,"source_snapshot":tx.source_snapshot,"destination_snapshot":tx.destination_snapshot,"known":tx.known}
static func commit_scoped(s,d,source_id:String,dest_id:String,uid:String,staged:Dictionary)->Dictionary:
 var tx:=candidate_scoped(s,d,source_id,dest_id,uid,staged.known)
 if not tx.ok:return tx
 if tx.source_snapshot!=staged.source_snapshot or tx.destination_snapshot!=staged.destination_snapshot or tx.known!=staged.known:
  rollback_candidate(tx)
  return {"ok":false,"reason":"stale_candidate"}
 return accept_candidate(tx)
static func prepare(source,dest,source_id:String,dest_id:String,mode:String,uid:String,entry:Vector2i,player_at:Vector2i,known:Dictionary={},batch:bool=false,portal:Dictionary={})->Dictionary:
 var via:=not portal.is_empty()
 if via and (mode!="trainer" or uid=="" or source_id==dest_id or not A.valid_id(source_id) or not A.valid_id(dest_id)):return {"ok":false,"reason":"portal_scope"}
 if source.biology_pending() or dest.biology_pending() or S.clock(source)!=S.clock(dest) or (not via and A.neighbor(source_id,M.delta(source_id,dest_id))!=dest_id):return {"ok":false,"reason":"clock_or_adjacency"}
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
   if avatar.get("player_avatar",false)!=true or avatar.hp<=0 or not s.Trainer.quiet(s,avatar) or s.Defense.active(avatar) or not avatar.human_job.is_empty() or s.pos(avatar.cell)!=player_at or (not via and not M.at_edge(s,avatar,player_at,M.delta(source_id,dest_id))) or avatar.has("rt_position"):return {"ok":false,"reason":"avatar_not_at_boundary"}
   # Leaving an accepted series must not strand its host or reserves.
   if s.HumanNPC.Adventure.committed(s,avatar):return {"ok":false,"reason":"challenge_in_progress"}
   s.HumanNPC.Adventure.cancel(s,avatar)
   var probe:Dictionary=avatar.duplicate(true);probe.cell=d.xy(entry)
   if via:
    var B=s.Entities.Buildings
    var sr:Dictionary=s.resources.get(portal.get("source",""),{});var dr:Dictionary=d.resources.get(portal.get("destination",""),{})
    if not B.portal_ready(s,sr,s.Trainer.PLAYER) or not B.near(s,sr,player_at) or not B.portal_ready(d,dr,s.Trainer.PLAYER) or B.portal_entry(d,dr,probe)!=entry or avatar.energy<4.0 or B.actor_upper(s,s.Trainer.PLAYER):return {"ok":false,"reason":"portal_not_ready"}
    if not s.Trainer.team(s,s.Trainer.PLAYER).all(func(id):return s.Trainer.contained(s.animals[id])):return {"ok":false,"reason":"party_not_ready"}
    sr.building.work_at=s.minute;dr.building.work_at=d.minute
    s.Profiles.Size.pay_energy(avatar,maxf(0.0,float(avatar.energy)-4.0))
    s.event("regional_portal_used",uid,{"id":sr.id,"region":dest_id,"peer":dr.id})
    d.event("regional_portal_used",uid,{"id":dr.id,"region":source_id,"peer":sr.id})
   elif not M.at_edge(d,probe,entry,-M.delta(source_id,dest_id)) or not d.SpatialMotion.landing_clear(d,probe,entry):return {"ok":false,"reason":"avatar_arrival_blocked"}
   moving.append(uid)
  for a in s.animals.values():
   if a.get("trainer_id","")!=s.Trainer.PLAYER:continue
   if not a.alive:return {"ok":false,"reason":"local_corpse"}
   if not s.Trainer.contained(a) and not s.Trainer.recall(s,s.Trainer.PLAYER,player_at,a.uid):return {"ok":false,"reason":"party_not_ready"}
   moving.append(a.uid)
  var cash:int=s.Trainer.money(s,s.Trainer.PLAYER)
  var debit:Dictionary={"region":dest_id,"amount":cash};var credit:Dictionary={"region":source_id,"amount":cash}
  if via:debit.route="portal";credit.route="portal"
  s.event("trainer_wallet_depart",s.Trainer.PLAYER,debit)
  d.trainers[s.Trainer.PLAYER]=s.trainers[s.Trainer.PLAYER];s.trainers.erase(s.Trainer.PLAYER)
  d.event("trainer_wallet_arrive",d.Trainer.PLAYER,credit)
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
 # A player crossing the boundary is no longer physically present.
 # Clear only transient intruder references on this detached transaction;
 # relationships and memories remain unchanged. Wild migration cannot move
 # humans and therefore needs no extra scan.
 if mode=="trainer" and uid!="":
  var hero:Dictionary=s.animals[uid]
  for resident in s.animals.values():
   if resident.get("species_id")=="HUMAN" and resident.uid!=uid:
    M.observe_rival_departure(s,resident,hero,dest_id)
   if resident.get("defense",{}).get("kind")!="intruder" or resident.defense.source!=uid:
    if not resident.get("partner_story",{}).is_empty() and s.Experience.former_affection(s,resident,s.HumanNPC.owner(hero)):M.witnessed_departure(s,resident,hero,dest_id)
    continue
   # Check actual sight before removing the hero, inside the original
   # detached transaction. Only an already-engaged witness is eligible.
   var witnessed:bool=s.Defense.human_visible(s,resident,hero)
   s.Defense.clear(s,resident,"intruder_departed")
   if witnessed:M.witnessed_departure(s,resident,hero,dest_id)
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
   if a.get("species_id","")=="HUMAN":
    var owner:String=s.HumanNPC.owner(a)
    if not s.trainers.has(owner) or d.trainers.has(owner):return {"ok":false,"reason":"merchant_wallet"}
    var cash:int=s.Trainer.money(s,owner)
    s.event("trainer_wallet_depart",owner,{"region":dest_id,"amount":cash})
    d.trainers[owner]=s.trainers[owner];s.trainers.erase(owner)
    d.event("trainer_wallet_arrive",owner,{"region":source_id,"amount":cash})
    # The wallet and its contained actors move in the same detached
    # transaction. No new Pokemon, money, slot or personal ID.
    for member in s.animals.values().filter(func(p):return p.get("trainer_id","")==owner):
     if not member.alive or not s.Trainer.contained(member) or d.animals.has(member.uid):return {"ok":false,"reason":"npc_party_not_ready"}
     transfer_actor(s,d,member.uid,source_id,dest_id,"trainer",at)
     transferred.append(member.uid)
   s.Tribes.leave(s,id,"regional_migration")
  elif a.get("player_avatar",false):s.Tribes.leave(s,id,"regional_migration")
  transfer_actor(s,d,id,source_id,dest_id,mode,at,"portal" if via else "")
  transferred.append(id)
 s.motion_grid.clear();d.motion_grid.clear()
 # Full native validators keep their original requirements. Active local
 # battle/food/nest references cannot be abandoned by a migration.
 var ss:=S.restore_native(source_id,s.snapshot(),ids)
 var dd:=S.restore_native(dest_id,d.snapshot(),ids)
 if ss==null or dd==null:return {"ok":false,"reason":"native_history_or_ownership"}
 return {"ok":true,"source":ss,"destination":dd,"uids":transferred}
