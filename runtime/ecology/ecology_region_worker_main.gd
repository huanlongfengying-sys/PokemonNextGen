extends SceneTree
## Isolated native region simulation. No scene, save journal, or player
## object is opened. Reuse the engine for successive framed pipe jobs.
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Transfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const IPC=preload("res://runtime/ecology/ecology_region_ipc.gd")
const MAX_BYTES:=64000000
var cached_world:S.W
var cached_id:=""
var cached_snapshot:=""
var cached_known:Dictionary={}
var jobs_completed:=0
func _initialize()->void:call_deferred("run")
func reply(result:Dictionary)->void:
	var encoded:=Marshalls.raw_to_base64(JSON.stringify(result).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	# Godot flushes stderr in all build types; stdout may retain the
	# last partial buffer indefinitely while a persistent process waits.
	printerr("REGION_JOB_RESULT:"+str(encoded.length()))
	printerr(encoded)
func read_exact(count:int)->PackedByteArray:
	var out:=PackedByteArray()
	while out.size()<count:
		var chunk:=OS.read_buffer_from_stdin(mini(2048,count-out.size()))
		if chunk.is_empty():break
		out.append_array(chunk)
	return out
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==3 and args[0]=="region-ipc":
		run_local_socket(int(args[1]),args[2]);quit();return
	while true:
		# Windows stdin may be opened in text mode. A binary length
		# containing CR, LF or Ctrl-Z can corrupt or stall the read.
		var header:=read_exact(10)
		if header.size()!=10:break
		var length_text:=header.get_string_from_ascii()
		if not length_text.is_valid_int():reply({"ok":false,"error":"header"});break
		var count:=int(length_text)
		if count==0:break
		if count>MAX_BYTES:reply({"ok":false,"error":"length"});break
		var payload:=read_exact(count)
		if payload.size()!=count:reply({"ok":false,"error":"payload"});break
		var raw:=Marshalls.base64_to_raw(payload.get_string_from_ascii()).decompress_dynamic(MAX_BYTES,FileAccess.COMPRESSION_GZIP)
		if raw.is_empty():reply({"ok":false,"error":"request_decode"});continue
		reply(execute_job(JSON.parse_string(raw.get_string_from_utf8())))
	quit()
func run_local_socket(port:int,token:String)->void:
	var peer:=StreamPeerTCP.new()
	if port<=0 or port>65535 or token.length()!=64 or peer.connect_to_host("127.0.0.1",port)!=OK:return
	var deadline:=Time.get_ticks_usec()+10000000
	while peer.get_status()==StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_usec()<deadline:
		peer.poll();OS.delay_msec(2)
	if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:return
	if not IPC.send(peer,{"token":token},deadline):return
	# A single authenticated stream handles both ordinary region ticks
	# and transactions. Idle expiry is a normal lifecycle event.
	while peer.get_status()==StreamPeerTCP.STATUS_CONNECTED:
		var job:=IPC.receive(peer,Time.get_ticks_usec()+300000000)
		if job.is_empty():break
		var result:=execute_job(job)
		if not IPC.send(peer,result,Time.get_ticks_usec()+15000000):break
	peer.disconnect_from_host()
func execute_job(job:Variant)->Dictionary:
	if job is Dictionary and job.get("kind","")=="discover":
		if not S.Atlas.valid_id(job.get("id")) or job.get("prior")!="" or int(job.get("base",-1))!=int(job.get("goal",-2)) or int(job.goal)<0:return {"ok":false,"error":"discovery_request"}
		cached_world=null;cached_id="";cached_snapshot="";cached_known={}
		var discovered:=S.create_at_epoch(job.id,int(job.goal))
		if discovered==null:return {"ok":false,"error":"discovery_model"}
		var row:=remote_output(discovered)
		row.merge({"ok":true,"id":job.id})
		return row
	if job is Dictionary and job.get("kind","")=="remote_reject":
		if not S.Atlas.valid_id(job.get("from")) or not S.Atlas.valid_id(job.get("id")) or not job.get("source_prior") is String or not job.get("known") is Dictionary:return {"ok":false,"error":"rejection_request"}
		cached_world=null;cached_id="";cached_snapshot="";cached_known={}
		var retained:=remote_model(job.from,job.source_prior,int(job.epoch),job.known)
		if retained==null or S.clock(retained)!=int(job.base) or not retained.animals.has(job.uid):return {"ok":false,"error":"rejection_owner"}
		var actor:Dictionary=retained.animals[job.uid]
		if actor.species_id!=job.species or actor.get("region_journey",{}).get("to")!=job.id or not Transfer.M.ready(retained,actor):
			var unchanged:=remote_output(retained);unchanged.departure={}
			return {"ok":true,"kind":"remote_reject","from":job.from,"id":job.id,"uid":job.uid,"source":unchanged,"rejected":false}
		actor.erase("region_journey");actor.last_region_move=retained.minute
		return {"ok":true,"kind":"remote_reject","from":job.from,"id":job.id,"uid":job.uid,"source":remote_output(retained),"rejected":true}
	if job is Dictionary and job.get("kind","")=="remote_transfer":
		return execute_transfer(job)
	if job is Dictionary and job.get("kind","")=="travel_prepare":
		return prepare_travel(job)
	if not job is Dictionary or not S.Atlas.valid_id(job.get("id")) or not job.get("prior") is String:
		return {"ok":false,"error":"request"}
	var known:Variant=job.get("known",{})
	if not known is Dictionary:return {"ok":false,"error":"known_ids"}
	var id:String=job.id;var base:int=int(job.base);var goal:int=int(job.goal)
	if base<0 or goal<=base or goal-base>S.REMOTE_BATCH_STEPS:return {"ok":false,"error":"clock"}
	var started:=Time.get_ticks_usec()
	var w:S.W
	# Reuse only an exact accepted input. A cancelled or superseded
	# result is never adopted from the worker's private cache.
	var reused:bool=cached_world!=null and cached_id==id and not job.prior.is_empty() and cached_snapshot==job.prior and cached_known==known and S.clock(cached_world)==base
	if reused:w=cached_world
	cached_world=null;cached_id="";cached_snapshot="";cached_known={}
	if not reused:
		if job.prior.is_empty():w=S.create_at_epoch(id,int(job.epoch))
		else:w=S.restore_native(id,S.decode(job.prior),known)
	if w==null or S.clock(w)!=base or w.biology_pending():
		return {"ok":false,"id":id,"error":"restore"}
	var setup_us:=Time.get_ticks_usec()-started
	var spans_before:int=w.remote_event_steps
	for i in range(32):
		if S.advance_remote_toward(w,goal,0,int(job.get("tier",0))):break
	if S.clock(w)!=goal or w.biology_pending():
		return {"ok":false,"id":id,"error":"incomplete_clock"}
	var snapshot:=w.snapshot()
	if S.snapshot_clock(snapshot)!=goal or not S.Atlas.valid_namespace(id,snapshot):
		return {"ok":false,"id":id,"error":"invalid_snapshot"}
	var identities:Dictionary={}
	var departure:Dictionary={}
	for uid in snapshot.animals:
		identities[uid]=true
		var a:Dictionary=snapshot.animals[uid]
		var j:Dictionary=a.get("region_journey",{})
		if departure.is_empty() and not j.is_empty() and a.cell==j.goal and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and j.until>=snapshot.minute:
			departure={"uid":uid,"target":j.to}
	for trainer in snapshot.get("trainers",{}):identities[trainer]=true
	for uid in snapshot.get("population_retired",{}):identities[uid]=true
	cached_world=w;cached_id=id;cached_snapshot=S.encode(snapshot);cached_known=known; jobs_completed+=1
	return {"ok":true,"id":id,"clock":goal,"snapshot":cached_snapshot,"identities":identities,"departure":departure,"setup_us":setup_us,"total_us":Time.get_ticks_usec()-started,"population":w.animals.size(),"pid":OS.get_process_id(),"jobs_completed":jobs_completed,"reused_model":reused,"event_steps":w.remote_event_steps-spans_before}

func remote_model(id:String,prior:String,epoch:int,known:Dictionary)->S.W:
	if prior.is_empty():return S.create_at_epoch(id,epoch)
	return S.restore_native(id,S.decode(prior),known)

func remote_output(w:S.W)->Dictionary:
	var snapshot:=w.snapshot()
	var identities:Dictionary={}
	var departure:Dictionary={}
	for uid in snapshot.animals:
		identities[uid]=true
		var a:Dictionary=snapshot.animals[uid]
		var j:Dictionary=a.get("region_journey",{})
		if departure.is_empty() and not j.is_empty() and a.cell==j.goal and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and j.until>=snapshot.minute:
			departure={"uid":uid,"target":j.to}
	for trainer in snapshot.get("trainers",{}):identities[trainer]=true
	for uid in snapshot.get("population_retired",{}):identities[uid]=true
	return {"snapshot":S.encode(snapshot),"identities":identities,"departure":departure,"clock":S.snapshot_clock(snapshot)}

func execute_transfer(job:Dictionary)->Dictionary:
	if not S.Atlas.valid_id(job.get("from")) or not S.Atlas.valid_id(job.get("id")) or not job.get("source_prior") is String or not job.get("prior") is String or not job.get("known") is Dictionary:
		return {"ok":false,"error":"transfer_request"}
	var from:String=job.from;var target:String=job.id;var uid:String=job.uid;var goal:int=int(job.goal)
	printerr("REGION_TRANSFER_STAGE:restore")
	# One authoritative job at a time. Drop the optional cache before
	# allocating both transactional regions to bound memory.
	cached_world=null;cached_id="";cached_snapshot="";cached_known={}
	var source:=remote_model(from,job.source_prior,int(job.epoch),job.known)
	var dest:=remote_model(target,job.prior,int(job.get("dest_epoch",job.epoch)),job.known)
	if source==null or dest==null or not source.animals.has(uid) or not Transfer.M.ready(source,source.animals[uid]):return {"ok":false,"error":"transfer_restore"}
	printerr("REGION_TRANSFER_STAGE:catchup")
	if goal<maxi(S.clock(source),S.clock(dest)):return {"ok":false,"error":"transfer_clock"}
	# Bound the operation, retaining original snapshots on any failure.
	for w in [source,dest]:
		for i in range(256):
			if S.advance_toward(w,goal,0):break
		if S.clock(w)!=goal or w.biology_pending():return {"ok":false,"error":"transfer_catchup"}
	var tx:=Transfer.prepare(source,dest,from,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),job.known)
	printerr("REGION_TRANSFER_STAGE:prepared")
	if not tx.ok:
		# Same rejection semantics as the main-thread owner: restore the
		# original source, clear just its rejected journey, retain all else.
		var retained:=remote_model(from,job.source_prior,int(job.epoch),job.known)
		if retained==null or not retained.animals.has(uid):return {"ok":false,"error":"transfer_reject_restore"}
		retained.animals[uid].erase("region_journey");retained.animals[uid].last_region_move=retained.minute
		return {"ok":true,"kind":"remote_transfer","from":from,"id":target,"uid":uid,"accepted":false,"source":remote_output(retained),"reason":tx.reason}
	return {"ok":true,"kind":"remote_transfer","from":from,"id":target,"uid":uid,"accepted":true,"source":remote_output(tx.source),"destination":remote_output(tx.destination)}

func prepare_travel(job:Dictionary)->Dictionary:
	if not S.Atlas.valid_id(job.get("id")) or not job.get("prior") is String or not job.get("known") is Dictionary:return {"ok":false,"error":"travel_request"}
	var id:String=job.id
	var goal:int=int(job.get("goal",-1))
	if goal<0:return {"ok":false,"error":"travel_goal"}
	cached_world=null;cached_id="";cached_snapshot="";cached_known={}
	var model:=remote_model(id,job.prior,goal,job.known)
	if model==null or S.clock(model)>goal:return {"ok":false,"error":"travel_restore"}
	# Bounded real catch-up. Publish only a complete biological boundary;
	# the scene may continue a larger debt using its ordinary sliced pump.
	for i in range(16):
		if S.advance_toward(model,goal,0):break
	if model.biology_pending():model.advance_biology(0)
	if model.biology_pending() or S.clock(model)>goal:return {"ok":false,"error":"travel_clock"}
	var snap:=model.snapshot()
	if not S.Atlas.valid_namespace(id,snap):return {"ok":false,"error":"travel_namespace"}
	return {"ok":true,"kind":"travel_prepare","id":id,"goal":goal,"clock":S.clock(model),"snapshot":S.encode(snap)}
