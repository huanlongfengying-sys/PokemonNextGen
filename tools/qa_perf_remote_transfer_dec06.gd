extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if game.ecology==null or game.ecology.animals.size()!=296:quit(1);return
	var source:=S.create_at_epoch("5,3",game.region_epoch)
	var dest:=S.create_at_epoch("6,3",game.region_epoch)
	var exit_cell:=S.Atlas.boundary_entry(source,Vector2i.LEFT,0.5)
	var uid:=source.spawn("RATTATA",exit_cell-Vector2i(4,0),"MALE",false,[],true)
	if uid=="":quit(1);return
	var actor:Dictionary=source.animals[uid];var old_cell:=source.pos(actor.cell)
	actor.hunger=80;source.staggered_ticklist_enabled=false
	for row in source.resources.values():
		if row.kind=="seed":row.stock=0
	if not M.tick(source,actor):print("MIGRATION_DECISION_FAIL");quit(1);return
	for i in range(12):
		if M.ready(source,actor):break
		var goal:=S.clock(source)+480
		for j in range(16):
			if S.advance_toward(source,goal,0):break
		if S.clock(source)!=goal:quit(1);return
	if not M.ready(source,actor) or source.pos(actor.cell)==old_cell:print("MIGRATION_TRAVEL_FAIL");quit(1);return
	var goal:=S.clock(source)
	for w in [dest,game.ecology]:
		for i in range(128):
			if S.advance_toward(w,goal,0):break
		if S.clock(w)!=goal:print("MIGRATION_CLOCK_FAIL");quit(1);return
	game.region_dormant["5,3"]=S.encode(source.snapshot());game.region_clock_cache["5,3"]=goal
	game.region_dormant["6,3"]=S.encode(dest.snapshot());game.region_clock_cache["6,3"]=goal
	var expected:=T.prepare(source,dest,"5,3","6,3","wild",uid,Vector2i.ZERO,game.cell,game.region_known_ids())
	if not expected.ok:print("MIGRATION_REFERENCE_FAIL ",expected.reason);quit(1);return
	var t:=Time.get_ticks_usec()
	if not game.start_remote_transition("5,3","6,3",uid):print("MIGRATION_START_FAIL");quit(1);return
	var start_ms:=(Time.get_ticks_usec()-t)/1000.0
	var peak:=0;var frames:=0;var initial_clock:=S.clock(game.ecology)
	while not game.region_wild_pending.is_empty() and Time.get_ticks_usec()-t<130000000:
		var p:=Time.get_ticks_usec();game.pump_wild_transition()
		peak=maxi(peak,Time.get_ticks_usec()-p);frames+=1
		await process_frame
		OS.delay_msec(5)
	var src:Variant=S.decode(game.region_dormant["5,3"]);var dst:Variant=S.decode(game.region_dormant["6,3"])
	var exact:bool=src==JSON.parse_string(JSON.stringify(expected.source.snapshot())) and dst==JSON.parse_string(JSON.stringify(expected.destination.snapshot()))
	var state:Dictionary=game.snapshot()
	var envelope:=S.validate_envelope(state.regional_world,state.ecology)
	var ok:bool=exact and envelope and not game.busy and game.region_remote_transfers==1 and not src.animals.has(uid) and dst.animals.has(uid) and S.clock(game.ecology)==initial_clock and frames>1
	print("REMOTE_TRANSFER_ASYNC exact=",exact," envelope=",envelope," frames=",frames," start_ms=",start_ms," peak_poll_ms=",peak/1000.0," wall_ms=",(Time.get_ticks_usec()-t)/1000.0," commits=",game.region_remote_transfers," failures=",game.region_background_failures," ok=",ok)
	root.remove_child(game);game.free();quit(0 if ok else 1)
