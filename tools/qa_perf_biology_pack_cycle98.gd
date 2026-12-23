extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not Dense.prepare(game):quit(1);return
	var mixed:bool=not "--quiet" in OS.get_cmdline_user_args()
	var requests:Array=[]
	var w=game.ecology
	if mixed:
		for actor in w.animals.values():
			if not w.Profiles.mobile(actor) or not w.visible_body(actor) or actor.attached!="" or w.Profiles.aquatic_resident(actor):continue
			var p:Vector2i=w.pos(actor.cell);var goals:Array=[]
			for d in w.DIRS:
				if w.walkable(p+d):goals.append(p+d)
			requests.append({"uid":actor.uid,"goals":goals,"activity":"seek_play"})
	var admitted:Array=w.Motor.queue_ground_ordered(w,requests) if mixed else []
	game.set_process(false)
	var base:Dictionary=game.ecology.snapshot();var id:String=game.region_active
	root.remove_child(game);game.free();game=null
	var old=S.restore_native(id,base.duplicate(true))
	var candidate=S.restore_native(id,base.duplicate(true))
	if old==null or candidate==null:print("BIO_PACK_RESTORE_FAIL");quit(1);return
	old.set_meta("biology_packed_admission",false)
	candidate.set_meta("biology_packed_admission",true)
	var old_us:=0;var candidate_us:=0;var peak_uses:=0
	for i in range(32):
		var t:=Time.get_ticks_usec()
		if i%2==0:
			old.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();candidate.advance_realtime(0.5);candidate_us+=Time.get_ticks_usec()-t
		else:
			candidate.advance_realtime(0.5);candidate_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();old.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
		peak_uses=int(candidate.get_meta("biology_packed_admission_uses",0))
		var x:Dictionary=old.snapshot();var y:Dictionary=candidate.snapshot()
		if x!=y or old.rt_subtick!=candidate.rt_subtick:
			for k in x:
				if x[k]!=y.get(k):print("BIO_PACK_DIFF step=",i," key=",k)
			print("BIO_PACK_FAIL uses=",peak_uses)
			quit(1);return
	print("BIO_PACK_EXACT bodies=",base.animals.size()," mixed=",mixed," admitted=",admitted.size()," steps=960 snapshots=32 uses=",peak_uses," old_ms=",old_us/1000.0," candidate_ms=",candidate_us/1000.0)
	quit(0 if peak_uses>0 and (not mixed or admitted.size()>=50) else 1)
