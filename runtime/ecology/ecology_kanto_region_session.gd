extends RefCounted
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const Gen=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
const SnapshotCohorts=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Migration=preload("res://runtime/ecology/ecology_kanto_migration.gd")
static func departure(s:Dictionary,w:W=null)->Dictionary:
 for a in s.animals.values():
  if not Migration.departure_hint(a,int(s.minute)):continue
  if w!=null and (not w.animals.has(a.uid) or not Migration.ready(w,w.animals[a.uid])):continue
  return {"uid":a.uid,"target":a.region_journey.to,"species":a.species_id}
 return {}
const REMOTE_BATCH_STEPS:=480*24
static func remote_goal(base:int,now:int)->int:
 return mini(now,base+REMOTE_BATCH_STEPS)
# A transfer cannot replace ordinary ecological catch-up. Only submit a
# bounded two-region transaction once the lagging owner has caught up.
static func transfer_lagging(from:String,to:String,source_clock:int,dest_clock:int,destination_exists:bool)->String:
 if not destination_exists or absi(source_clock-dest_clock)<=REMOTE_BATCH_STEPS:return ""
 return from if source_clock<dest_clock else to

## The regional envelope contains only inactive native snapshots. The
## currently visible native model is still the single active authority.
static func model(id:String,modern:bool=true,planned:bool=true,revised:bool=true)->W:
 var w:=W.new();w.configure_kanto_test_profile(true)
 w.set_meta("region_id",id);w.set_meta("regional_migration_enabled",true)
 w.formal_predation_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true
 w.bird_family_enabled=true;w.caves_enabled=true;w.environment_enabled=true;w.rodent_family_enabled=true
 var size:=Atlas.dimensions(id);w.map_width=size.x;w.map_height=size.y
 if id!=Atlas.ANCHOR:w.set_meta("regional_climate",Atlas.tile(id,Atlas.SEED,modern,planned,revised))
 return w
static func clock(w)->int:return int(w.minute/5)*int(w.realtime_clock_steps())+int(w.rt_subtick)
static func snapshot_clock(s:Dictionary)->int:
 return int(s.get("minute",-5)/5)*480+int(s.get("rt_subtick",-1))
static func create(id:String,minute:int,subtick:int)->W:
 if not Atlas.valid_id(id) or id==Atlas.ANCHOR:return null
 var w:=model(id);var spec:Dictionary=w.get_meta("regional_climate")
 w.setup(int(spec.seed))
 if not w.initialized:return null
 w.minute=minute;w.rt_subtick=subtick
 w.next_uid=Atlas.initial_uid(id)
 if not Gen.founders(w,spec):return null
 preload("res://runtime/ecology/ecology_world_legacy.gd").install_relic(w)
 return upgrade_rivers(w)
static func restore_native(id:String,s:Variant,known:Dictionary={})->W:
 if not s is Dictionary or s.get("test_profile","")!="kanto_large_v3" or not Atlas.valid_namespace(id,s) or not s.get("totals",{}).get("kanto_founders_installed",false):return null
 var w:=model(id,s.get("totals",{}).get(Atlas.GEOGRAPHY,false),s.get("totals",{}).get(Atlas.PlanGeo.VERSION,false),s.get("totals",{}).get(Atlas.PlanGeo.COAST_REVISION,false));w.set_meta("regional_known_ids",known)
 if not w.restore(s):return null
 return w
static func upgrade_rivers(w:W,player:Vector2i=Vector2i(-100,-100))->W:
 var id:String=w.get_meta("region_id","")
 var migrated:Dictionary=preload("res://runtime/ecology/ecology_river_migration.gd").candidate(w,player)
 if migrated.is_empty():
  preload("res://runtime/ecology/ecology_kanto_urban.gd").populate(w,player)
  return w
 var replacement:=restore_native(id,migrated,w.get_meta("regional_known_ids",{}))
 if replacement==null:
  push_warning("Conservative river migration rejected by native restore; original retained: "+id)
  preload("res://runtime/ecology/ecology_kanto_urban.gd").populate(w,player)
  return w
 preload("res://runtime/ecology/ecology_kanto_urban.gd").populate(replacement,player)
 return replacement
static func validate_native(id:String,s:Variant,known:Dictionary)->bool:
 if not s is Dictionary or s.get("test_profile","")!="kanto_large_v3" or not Atlas.valid_namespace(id,s) or not s.get("totals",{}).get("kanto_founders_installed",false):return false
 var w:=model(id,s.get("totals",{}).get(Atlas.GEOGRAPHY,false),s.get("totals",{}).get(Atlas.PlanGeo.VERSION,false),s.get("totals",{}).get(Atlas.PlanGeo.COAST_REVISION,false));w.set_meta("regional_known_ids",known)
 return w.restore(s,false)
# Internal, synchronous live-to-live transaction proof. This is not a
# save/load certificate: files and remote IPC always use the full validator.
# The static terrain is not modified by the transfer primitive. Compare the
# actual immutable before-image, including all static ledger inputs, then
# run the native actor, dependency, history, inventory and conservation checks.
static func transfer_static_proof(w:W)->Dictionary:
 if not w.initialized or not w.expanded_formal_kanto or not w.has_meta("region_id") or w.biology_pending():return {}
 return {"region":w.get_meta("region_id"),"minute":w.minute,"resources":w.resources.duplicate(true),"soil":w.soil.duplicate(true),"water_cells":w.water_cells.duplicate(true),"caves":w.caves.duplicate(true),"totals":w.totals.duplicate(true)}
static func unchanged_transfer_static(id:String,s:Dictionary,prior:Dictionary)->bool:
 if prior.is_empty() or prior.get("region")!=id or prior.get("minute")!=s.get("minute") or int(s.get("schema",0))!=4:return false
 for k in ["resources","soil","water_cells","caves"]:
  if not prior.has(k) or prior[k]!=s.get(k,{}):return false
 var a:Dictionary=prior.totals.duplicate();var b:Dictionary=s.totals.duplicate()
 # The exact two transfer accounting entries and history serial are the
 # only totals this primitive is allowed to change. They are still checked
 # by the affected dynamic validators below.
 for k in ["residue_migrated_in","residue_migrated_out","battle_serial"]:
  a.erase(k);b.erase(k)
 return a==b
static func validate_transfer_delta(id:String,s:Dictionary,known:Dictionary,prior:Dictionary)->bool:
 if not unchanged_transfer_static(id,s,prior):return validate_native(id,s,known)
 if s.get("test_profile","")!="kanto_large_v3" or not Atlas.valid_namespace(id,s) or not s.get("totals",{}).get("kanto_founders_installed",false):return false
 var w:=model(id,s.get("totals",{}).get(Atlas.GEOGRAPHY,false),s.get("totals",{}).get(Atlas.PlanGeo.VERSION,false),s.get("totals",{}).get(Atlas.PlanGeo.COAST_REVISION,false));w.set_meta("regional_known_ids",known)
 return w.restore(s,false,true)
static func _envelope_failure(reason:String)->bool:
 if "--restore-diagnostics" in OS.get_cmdline_user_args():print("REGION_RESTORE_REJECT ",reason)
 return false

static func validate_envelope(meta:Variant,active:Dictionary,derived:Variant=null,materialize_dormant:bool=false,stream_mode:int=-1)->bool:
 if not meta is Dictionary or not W.Combat.integral(meta.get("version")) or int(meta.version) not in [1,2,3] or meta.get("seed")!=Atlas.SEED or not Atlas.valid_id(meta.get("active")) or not meta.get("dormant") is Dictionary:return _envelope_failure("86: if not meta is Dictionary or not W.Combat.integral(meta.get(\"version\")) or int(meta.version) not in [1,2,3] or meta.get(\"seed\")!=Atlas.SEED or not Atlas.valid_id(meta.get(\"active\")) or not meta.get(\"d")
 if meta.version==1 and meta.size()!=4:return _envelope_failure("87: if meta.version==1 and meta.size()!=4:")
 if meta.version>=2:
  if meta.size()!=6 or not W.Combat.integral(meta.get("epoch")) or meta.epoch<0 or meta.epoch>snapshot_clock(active) or not meta.get("visited") is Array:return _envelope_failure("89: if meta.size()!=6 or not W.Combat.integral(meta.get(\"epoch\")) or meta.epoch<0 or meta.epoch>snapshot_clock(active) or not meta.get(\"visited\") is Array:")
  var seen:Dictionary={}
  for k in meta.visited:
   if not Atlas.valid_id(k) or (meta.version<3 and not Atlas.legacy_id(k)) or seen.has(k) or (k!=meta.active and not meta.dormant.has(k)):return _envelope_failure("92: if not Atlas.valid_id(k) or (meta.version<3 and not Atlas.legacy_id(k)) or seen.has(k) or (k!=meta.active and not meta.dormant.has(k)):")
   seen[k]=true
  if not seen.has(meta.active) or not seen.has(Atlas.ANCHOR):return _envelope_failure("94: if not seen.has(meta.active) or not seen.has(Atlas.ANCHOR):")
 var id:String=meta.active
 if not Atlas.valid_namespace(id,active) or meta.dormant.has(id) or (meta.version<3 and (not Atlas.legacy_id(id) or meta.dormant.size()>=Atlas.WIDTH*Atlas.HEIGHT)):return _envelope_failure("96: if not Atlas.valid_namespace(id,active) or meta.dormant.has(id) or (meta.version<3 and (not Atlas.legacy_id(id) or meta.dormant.size()>=Atlas.WIDTH*Atlas.HEIGHT)):")
 if id!=Atlas.ANCHOR and not meta.dormant.has(Atlas.ANCHOR):return _envelope_failure("97: if id!=Atlas.ANCHOR and not meta.dormant.has(Atlas.ANCHOR):")
 # High-memory loads retain their single-decode fast path. Under
 # pressure, keep only the exact identity proof fields of dormant maps.
 # All native validators still run, and the compressed original is
 # decoded again one region at a time. No cache is trusted from disk.
 var available:int=int(OS.get_memory_info().get("free",0))
 var streaming:bool=stream_mode==1 or (stream_mode<0 and meta.dormant.size()>=8 and available>0 and available<3758096384)
 var states:Dictionary={id:active}
 for k in meta.dormant:
  var value:Variant=meta.dormant[k]
  if not Atlas.valid_id(k) or (meta.version<3 and not Atlas.legacy_id(k)) or not value is String or value.length()>64000000:return _envelope_failure("107: if not Atlas.valid_id(k) or (meta.version<3 and not Atlas.legacy_id(k)) or not value is String or value.length()>64000000:")
  var saved:Variant=decode(value)
  if not saved is Dictionary or snapshot_clock(saved)>snapshot_clock(active) or (meta.version>=2 and snapshot_clock(saved)<int(meta.epoch)) or not saved.get("trainers",{}) is Dictionary or saved.get("trainers",{}).has("trainer:player"):return _envelope_failure("109: if not saved is Dictionary or snapshot_clock(saved)>snapshot_clock(active) or (meta.version>=2 and snapshot_clock(saved)<int(meta.epoch)) or not saved.get(\"trainers\",{}) is Dictionary or saved.get(\"tr")
  if streaming:
   var compact:=compact_directory_state(saved)
   if compact.is_empty():return _envelope_failure("112: if compact.is_empty():")
   states[k]=compact
  else:states[k]=saved
 var directory:=identity_directory(states)
 if not directory.get("ok",false):return _envelope_failure("116: if not directory.get(\"ok\",false):")
 var ids_to_validate:Array=states.keys()
 var indexes:Dictionary={}
 var active_model:W
 for k in ids_to_validate:
  var saved:Variant=decode(meta.dormant[k]) if streaming and k!=id else states[k]
  if not saved is Dictionary:return _envelope_failure("122: if not saved is Dictionary:")
  if k!=id and not materialize_dormant:
   if not validate_native(k,saved,directory.known):return _envelope_failure("124: if not validate_native(k,saved,directory.known):")
  else:
   var restored:=restore_native(k,saved,directory.known)
   if restored==null:return _envelope_failure("127: if restored==null:")
   if derived is Dictionary and k==id:active_model=restored
   restored=null
  if derived is Dictionary and k!=id:
   var identities:Dictionary={}
   var pending_departure:=departure(saved)
   for uid in saved.animals:
    identities[uid]=true
   for trainer in saved.get("trainers",{}):identities[trainer]=true
   for uid in saved.get("population_retired",{}):identities[uid]=true
   indexes[k]={"snapshot":meta.dormant[k],"identities":identities,"departure":pending_departure,"clock":snapshot_clock(saved)}
  states.erase(k)
  saved=null
 if derived is Dictionary:
  derived["model"]=active_model
  derived["indexes"]=indexes
 return true

# These are precisely the fields consumed by Atlas.valid_namespace and
# identity_directory. Native state/ledger validation always reads the
# original decoded snapshot, never this compact proof.
static func compact_actor_identity(a:Variant)->Dictionary:
 if not a is Dictionary or a.is_empty():return {}
 var out:Dictionary={"personal_id":a.get("personal_id")}
 if a.has("size_value"):out.size_value=a.size_value
 if a.has("birth_acclimation"):out.birth_acclimation=a.birth_acclimation
 return out
static func compact_directory_state(s:Dictionary)->Dictionary:
 for field in ["animals","population_retired","trainers","totals","regional_history"]:
  if not s.get(field,{}) is Dictionary:return {}
 if not s.has("animals") or not s.has("totals"):return {}
 var result:Dictionary={"next_uid":s.get("next_uid",0),"animals":{},"population_retired":{},"trainers":{},"regional_history":{},"totals":{"residue_migrated_in":s.totals.get("residue_migrated_in",0),"residue_migrated_out":s.totals.get("residue_migrated_out",0)}}
 for field in ["animals","population_retired"]:
  for uid in s.get(field,{}):
   var actor:Variant=s[field][uid]
   if not actor is Dictionary:return {}
   result[field][uid]=compact_actor_identity(actor)
 for uid in s.get("trainers",{}):result.trainers[uid]=true
 for uid in s.get("regional_history",{}):
  var proof:Variant=s.regional_history[uid]
  if not proof is Dictionary or not proof.get("actor") is Dictionary:return {}
  result.regional_history[uid]={"actor":compact_actor_identity(proof.actor)}
 return result

static func encode(s:Dictionary)->String:
 var raw:=JSON.stringify(s).to_utf8_buffer()
 return "g:"+Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))
static func decode(s:Variant)->Variant:
 if not s is String:return null
 if not s.begins_with("g:"):return JSON.parse_string(s)
 var compressed:=Marshalls.base64_to_raw(s.substr(2))
 if compressed.is_empty():return null
 var raw:=compressed.decompress_dynamic(64000000,FileAccess.COMPRESSION_GZIP)
 if raw.is_empty():return null
 return JSON.parse_string(raw.get_string_from_utf8())
static func identity_directory(states:Dictionary)->Dictionary:
 var known:Dictionary={};var owners:Dictionary={};var residue_in:=0;var residue_out:=0
 for id in states:
  var s:Variant=states[id]
  if not s is Dictionary or not Atlas.valid_namespace(id,s) or not s.get("trainers",{}) is Dictionary:return {}
  for uid in s.animals:
   if owners.has(uid):return {}
   owners[uid]=id;known[uid]=true
  for uid in s.get("population_retired",{}):
   if owners.has(uid):return {}
   owners[uid]=id;known[uid]=true
  for trainer in s.get("trainers",{}):
   if owners.has(trainer):return {}
   owners[trainer]=id;known[trainer]=true
  residue_in+=int(s.totals.get("residue_migrated_in",0));residue_out+=int(s.totals.get("residue_migrated_out",0))
 if residue_in!=residue_out:return {}
 for uid in owners:
  if not uid.begins_with("wild:caterpie:"):continue
  var origin:=Atlas.uid_origin(uid)
  if not states.has(origin) or int(uid.get_slice(":",2))>=int(states[origin].next_uid):return {}
 # A historical proof may only refer to an actual, globally unique
 # individual, not create a second owner or invent a missing actor.
 for id in states:
  var archive:Variant=states[id].get("regional_history",{})
  if not archive is Dictionary:return {}
  for uid in archive:
   if not owners.has(uid) or owners[uid]==id or not archive[uid] is Dictionary or not archive[uid].get("actor") is Dictionary:return {}
   var old:Dictionary=archive[uid].actor
   var current:Dictionary=states[owners[uid]].animals.get(uid,states[owners[uid]].get("population_retired",{}).get(uid,{}))
   if current.is_empty() or old.get("personal_id")!=current.get("personal_id") or not W.Profiles.Size.valid(old) or not W.Profiles.Size.valid(current) or JSON.stringify(old.get("size_value",0.5))!=JSON.stringify(current.get("size_value",0.5)):return {}
   # Innate thermal variants are fixed at birth. The historical witness
   # and live owner must agree even when only compact identities are loaded.
   if JSON.stringify(old.get("birth_acclimation",{}),"",true)!=JSON.stringify(current.get("birth_acclimation",{}),"",true):return {}
 return {"ok":true,"known":known,"owners":owners}
static func known_ids(active:Dictionary,dormant:Dictionary)->Dictionary:
 var out:Dictionary={}
 for uid in active.get("animals",{}):out[uid]=true
 for uid in active.get("population_retired",{}):out[uid]=true
 for uid in active.get("trainers",{}):out[uid]=true
 for id in dormant:
  var saved:Variant=decode(dormant[id])
  if not saved is Dictionary:continue
  for uid in saved.animals:out[uid]=true
  for uid in saved.get("population_retired",{}):out[uid]=true
  for uid in saved.get("trainers",{}):out[uid]=true
 return out


static func create_at_epoch(id:String,epoch:int)->W:
 return create(id,int(epoch/480)*5,epoch%480)
# A low-frequency scheduler works on actual native snapshots. A remote
# map is never credited with time it has not simulated.
static func next_remote(active:String,dormant:Dictionary,epoch:int,now:int,cache:Dictionary={})->String:
 var chosen:="";var best:=INF;var here:=Atlas.point(active)
 # Only materialized regions have residents or time debt. Never walk
 # the coordinate plane or instantiate a map just to tick it.
 var ids:=dormant.keys();ids.sort()
 for id in ids:
  if id==active or not Atlas.valid_id(id):continue
  var when:=epoch
  if cache.has(id):when=int(cache[id])
  else:
   var state:Variant=decode(dormant[id])
   if not state is Dictionary:continue
   when=snapshot_clock(state);cache[id]=when
  if when>=now:continue
  var score:=float(when)+minf(0.999,float(here.distance_squared_to(Atlas.point(id)))/1000.0)
  if score<best:best=score;chosen=id
 return chosen

# Rare regional jobs accumulate real clock debt, then catch up to a fixed
# horizon in bounded native transactions. No clock is credited at admission.
static func remote_due_steps(active:String,id:String)->int:
 var d:Vector2i=(Atlas.point(active)-Atlas.point(id)).abs()
 var distance:int=maxi(d.x,d.y)
 return 480*12 if distance<=1 else 480*24 if distance<=3 else 480*48

static func next_remote_due(active:String,dormant:Dictionary,epoch:int,now:int,cache:Dictionary,horizons:Dictionary)->String:
 for id in horizons.keys():
  if id==active or not dormant.has(id) or int(horizons[id])>now or int(cache.get(id,epoch))>=int(horizons[id]):horizons.erase(id)
 var chosen:="";var best:=INF;var here:=Atlas.point(active)
 var ids:=dormant.keys();ids.sort()
 for id in ids:
  if id==active or not Atlas.valid_id(id):continue
  if not cache.has(id):
   var state:Variant=decode(dormant[id])
   if not state is Dictionary:continue
   cache[id]=snapshot_clock(state)
  var base:int=int(cache[id])
  if base>=now:continue
  if not horizons.has(id) and now-base<remote_due_steps(active,id):continue
  var score:=float(base)+minf(0.999,float(here.distance_squared_to(Atlas.point(id)))/1000.0)
  if score<best:best=score;chosen=id
 if chosen!="" and not horizons.has(chosen):horizons[chosen]=now
 return chosen
static func advance_toward(w,goal:int,budget:int)->bool:
 w.set_meta("remote_cohort_enabled",false)
 return advance_native_toward(w,goal,budget)

static func resume_local(w)->void:
 w.set_meta("habitat_owner_enabled",false)
 w.cohort_focus_changed()
 w.set_meta("remote_cohort_enabled",false)
 w.set_meta("lod_event_queue",false)
 w.set_meta("lod_motion_stride",1)
 w.set_meta("lod_motion_focus",Vector2i(-1,-1))
static func advance_native_toward(w,goal:int,budget:int)->bool:
 var remain:=goal-clock(w)
 if remain<0:return false
 if remain==0 and w.biology_pending():w.advance_biology(budget)
 elif remain>0:w.advance_realtime(maxf(0.000000001,float(remain)*w.Motor.DT-w.rt_fraction),budget,remain)
 return clock(w)==goal and not w.biology_pending()

# Every distinct dormant map is outside the player's detailed world.
# Distance still prioritizes scheduling, not the demographic rules.
static func remote_tier(active:String,id:String)->int:
 return 0 if active==id else 2
# One authoritative habitat clock for both off-camera and detached maps.
# Only ordinary records archive; sensitive actions retain native ownership.
static func configure_remote_habitat(w)->void:
 w.configure_cohort_policy(Vector2i(-1,-1),32,"")

static func advance_remote_toward(w,goal:int,budget:int,tier:int)->bool:
 if tier>=2:
  configure_remote_habitat(w)
  return advance_native_toward(w,goal,budget)
 w.set_meta("lod_motion_stride",6)
 w.set_meta("lod_motion_focus",Vector2i(-1,-1))
 w.set_meta("lod_event_queue",true)
 w.set_meta("remote_cohort_enabled",tier>=2)
 return advance_native_toward(w,goal,budget)

## One-time household migration of the existing native envelope. No file I/O.
static func pair_population(value:Dictionary)->Dictionary:
 var meta:Dictionary=value.get("regional_world",{})
 if meta.is_empty():return {"ok":false,"reason":"missing_envelope"}
 var states:Dictionary={meta.active:value.ecology}
 for id in meta.dormant:states[id]=decode(meta.dormant[id])
 var directory:=identity_directory(states)
 if not directory.get("ok",false):return {"ok":false,"reason":"identity_directory"}
 var result:=value.duplicate(true)
 for id in states:
  var w:=restore_native(id,states[id],directory.known)
  if w==null:return {"ok":false,"region":id,"reason":"source_restore"}
  if w.totals.get("population_density_full",false) or int(w.totals.get("population_pair_version",0))>=w.PopulationLimit.PAIR_VERSION:continue
  var r:Dictionary=w.PopulationLimit.pair_migration(w)
  if not r.ok:return {"ok":false,"region":id,"detail":r}
  var next:=w.snapshot()
  if not validate_native(id,next,directory.known):return {"ok":false,"region":id,"reason":"result_restore"}
  states[id]=next
  if id==meta.active:result.ecology=next
  else:result.regional_world.dormant[id]=encode(next)
  print("PAIR_REGION ",id," ",r," population=",w.animals.size())
 if not identity_directory(states).get("ok",false):return {"ok":false,"reason":"result_directory"}
 return {"ok":true,"state":result}
## All-or-nothing migration of the formal regional envelope. No file I/O.
static func reactivate_population(value:Dictionary)->Dictionary:
 var meta:Dictionary=value.get("regional_world",{})
 if meta.is_empty():return {"ok":false,"reason":"missing_envelope"}
 var states:Dictionary={meta.active:value.ecology}
 for id in meta.dormant:states[id]=decode(meta.dormant[id])
 var directory:=identity_directory(states)
 if not directory.get("ok",false):return {"ok":false,"reason":"identity_directory"}
 var count:=0;var relocated:=0;var population:=0
 var result:=value.duplicate(true)
 for id in states:
  var w:=restore_native(id,states[id],directory.known)
  if w==null:return {"ok":false,"region":id,"reason":"source_restore"}
  var r:Dictionary=w.PopulationLimit.reactivate(w)
  if not r.ok:return {"ok":false,"region":id,"detail":r}
  var next:=w.snapshot()
  if not validate_native(id,next,directory.known):return {"ok":false,"region":id,"reason":"result_restore"}
  count+=int(r.restored);relocated+=int(r.relocated);population+=w.animals.size()
  states[id]=next
  if id==meta.active:result.ecology=next
  else:result.regional_world.dormant[id]=encode(next)
 if not identity_directory(states).get("ok",false):return {"ok":false,"reason":"result_directory"}
 return {"ok":true,"state":result,"restored":count,"relocated":relocated,"population":population}
