extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.wild_scoped_worker_enabled=true
 root.add_child(g);await process_frame
 g.orbit_set_pose(0.0,0.74)
 for i in range(8):await process_frame
 var source=g.ecology
 var target:String=S.Atlas.neighbor(g.region_active,Vector2i.RIGHT)
 var next:=S.create_at_epoch(target,S.clock(source))
 if next==null:quit(2);return
 var uid:=""
 for y in range(8,source.map_height-8):
  var q:=Vector2i(source.map_width-1,y)
  if not source.walkable(q):continue
  var candidate:String=source.spawn("RATTATA",q,"MALE",false,[],true)
  if candidate=="":continue
  var a:Dictionary=source.animals[candidate]
  if not M.at_edge(source,a,q,Vector2i.RIGHT):continue
  if M.arrival(next,a,Vector2i.RIGHT,float(y)/(source.map_height-1)).x<0:continue
  a.region_journey={"from":g.region_active,"to":target,"goal":source.xy(q),"started":source.minute,"until":source.minute+360}
  source.event("regional_migration_started",candidate,a.region_journey)
  if M.ready(source,a):uid=candidate;break
 ck(uid!="","real native migrant at lawful physical border")
 if uid=="":root.remove_child(g);g.free();quit(1);return
 var view_id:int=g.ecology_view.get_instance_id()
 var terrain_id:int=g.ecology_view.orbit_mesh.get_instance_id()
 var depth_id:int=g.native_orbit_depth.get_instance_id() if is_instance_valid(g.native_orbit_depth) else 0
 var avatar:String=g.native_avatar.uid
 var original_bag:Dictionary=source.trainers.get(source.Trainer.PLAYER,{}).get("bag",{}).duplicate(true)
 var terrain_cells:int=g.ecology_view.terrain_cells_written
 var old_model:int=source.get_instance_id()
 var old_start:=Time.get_ticks_usec()
 var old:Dictionary=g.RegionTransfer.prepare(source,next,g.region_active,target,"wild",uid,Vector2i.ZERO,g.cell,g.region_known_ids())
 print("REFERENCE_TRANSACTION_MS ",(Time.get_ticks_usec()-old_start)/1000.0)
 ck(old.ok,"detached reference transaction admitted")
 # Warm the actual single worker and compare both negotiated transports
 # against exactly the same staged native transaction.
 g.set_process(false);g.set_physics_process(false)
 var staged:Dictionary=g.RegionTransfer.stage_scoped(source,next,g.region_active,target,uid,g.region_known_ids())
 ck(staged.ok,"candidate snapshot staged for transport comparison")
 if not staged.ok:root.remove_child(g);g.free();quit(1);return
 var job:Dictionary={"kind":"scoped_validate","from":g.region_active,"id":target,"uid":uid,"goal":S.clock(source),"active":g.region_active}
 job.merge(staged)
 var worker=g.region_worker;var I=worker.IPC
 var sizes:Dictionary={};var timings:Dictionary={}
 for binary in [false,true]:
  var t:=Time.get_ticks_usec();var raw:PackedByteArray=I.encode_value(job,binary)
  var encoded:PackedByteArray=raw.compress(FileAccess.COMPRESSION_GZIP)
  var uncompressed:PackedByteArray=encoded.decompress_dynamic(I.MAX_BYTES,FileAccess.COMPRESSION_GZIP)
  var decoded:Dictionary=I.decode_value(uncompressed)
  timings[str(binary)]=Time.get_ticks_usec()-t;sizes[str(binary)]=[raw.size(),encoded.size()]
  ck(decoded==job if binary else decoded==JSON.parse_string(JSON.stringify(job)),"exact codec roundtrip "+str(binary))
 print("CODEC_AB ",JSON.stringify({"sizes":sizes,"roundtrip_us":timings}))
 var warmup:Dictionary={"kind":"discover","id":target,"prior":"","epoch":S.clock(source),"base":S.clock(source),"goal":S.clock(source),"known":g.region_known_ids()}
 ck(worker.start(warmup),"real isolated worker starts")
 var warm_begin:=Time.get_ticks_usec();var warm_result:Dictionary={}
 while warm_result.is_empty() and Time.get_ticks_usec()-warm_begin<60000000:
  warm_result=worker.poll();await process_frame
 ck(warm_result.get("ok",false) and worker.warm() and worker.binary_peer,"worker warm and negotiated binary codec")
 var results:Dictionary={};var latency:Dictionary={}
 for binary in [false,true]:
  worker.binary_enabled=binary;var t:=Time.get_ticks_usec();var receipt:Dictionary={}
  ck(worker.start(job),"warm validation start "+str(binary))
  while receipt.is_empty() and Time.get_ticks_usec()-t<30000000:
   receipt=worker.poll();await process_frame
  latency[str(binary)]=(Time.get_ticks_usec()-t)/1000.0;results[str(binary)]=receipt
  ck(receipt.get("ok",false) and receipt.get("validated",false),"warm validation accepts "+str(binary))
 # The durable payload is gzip JSON, not a byte-level codec contract.
 # Compare every decoded field, including full snapshots and metadata.
 for mode in results:
  for region in results[mode].get("rows",{}):
   results[mode].rows[region].snapshot=S.decode(results[mode].rows[region].snapshot)
 ck(results["false"]==results["true"],"identical complete decoded validated receipts for both transports")
 print("WARM_CODEC_AB ",JSON.stringify(latency)," worker_launches ",worker.launches)
 worker.binary_enabled=true
 var stamp:=Time.get_ticks_usec()
 g.region_wild_pending={"uid":uid,"id":target,"from":g.region_active,"source":source,"model":next,"goal":S.clock(source)}
 g.busy=true;g.pump_wild_transition()
 var stage_ms:=float(Time.get_ticks_usec()-stamp)/1000.0
 ck(g.region_wild_pending.has("scoped_stage") and source.animals.has(uid) and not next.animals.has(uid),"worker candidate staged without changing live ownership")
 var peak_us:=0;var frames:=0
 while not g.region_wild_pending.is_empty() and Time.get_ticks_usec()-stamp<30000000:
  var tick:=Time.get_ticks_usec();g.pump_wild_transition();peak_us=maxi(peak_us,Time.get_ticks_usec()-tick)
  if is_instance_valid(g.ecology_view):g.ecology_view.embedded_visual_tick(0.0)
  g.sync_native_orbit_depth()
  await process_frame
  frames+=1
 ck(g.wild_scoped_worker_commits==1 and frames>0,"isolated worker validated and committed on main owner")
 print("WILD_TRANSACTION_MS ",(Time.get_ticks_usec()-stamp)/1000.0," stage_ms ",stage_ms," pump_peak_ms ",peak_us/1000.0," rendered_frames ",frames)
 var destination:Variant=S.decode(g.region_dormant.get(target,""))
 ck(destination is Dictionary and destination.get("animals",{}).has(uid) and not g.ecology.animals.has(uid),"committed actual unique migration")
 ck(g.wild_scoped_commits==1 and g.wild_scene_reloads==0 and g.ecology.get_instance_id()==old_model,"same actual world owner, no reload")
 ck(destination==JSON.parse_string(JSON.stringify(next.snapshot())),"published validated snapshot exactly matches live destination")
 var expected_ids:Dictionary={}
 for rows in [destination.animals,destination.get("population_retired",{}),destination.get("trainers",{})]:
  for id in rows:expected_ids[id]=true
 ck(g.region_identity_cache.get(target,{})==expected_ids and g.region_identity_source.get(target,"")==g.region_dormant[target],"identity cache primed from exact published snapshot")
 if old.ok and destination is Dictionary:
  var reference:Dictionary=JSON.parse_string(JSON.stringify(old.destination.snapshot().animals[uid]))
  var result:Dictionary=destination.animals[uid]
  print("ACTOR_DIFF ",JSON.stringify(result.keys().filter(func(k):return result[k]!=reference.get(k)))," missing ",JSON.stringify(reference.keys().filter(func(k):return not result.has(k))))
  ck(result==reference,"same migrated individual as full original transaction")
  ck(g.ecology.regional_history[uid]==old.source.regional_history[uid],"identical historical departure witness")
 ck(g.ecology_view.get_instance_id()==view_id and g.ecology_view.orbit_mesh.get_instance_id()==terrain_id and g.ecology_view.terrain_cells_written==terrain_cells,"same map, terrain, no regenerated cells")
 ck(g.native_avatar.active() and g.native_avatar.uid==avatar and g.native_avatar.world_ref.get_ref()==g.ecology,"native player controller reattached")
 ck(g.ecology.trainers.get(g.ecology.Trainer.PLAYER,{}).get("bag",{})==original_bag,"player inventory unchanged")
 await process_frame
 ck(not is_instance_valid(g.native_orbit_depth) or depth_id==g.native_orbit_depth.get_instance_id(),"GPU depth owner retained")
 var saved:Dictionary=g.snapshot()
 ck(S.validate_envelope(saved.regional_world,saved.ecology),"full regional ownership validation")
 print("WILD_REBIND_RESULT ",checks," failures=",failures)
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)

