extends RefCounted
## Single writer, immutable snapshots; coalesce only uncommitted revisions.
## The existing double-slot save remains authoritative. Clean shutdown drains.
var store: RefCounted
var worker: Thread
var pending: Dictionary = {}
var in_flight: Dictionary = {}
var failed := false
var submitted := 0
var committed := 0
var last_error := 0

func _init(s:RefCounted) -> void:
	store=s

func enqueue(snapshot:Dictionary) -> void:
	if failed: return
	submitted+=1
	pending={"seq":submitted,"snapshot":snapshot}
	poll()

func _write(job:Dictionary) -> bool:
	return store.commit(job.snapshot)

func poll() -> void:
	if worker!=null:
		if worker.is_alive(): return
		var ok:Variant=worker.wait_to_finish()
		worker=null
		if ok!=true:
			failed=true; return
		committed=int(in_flight.seq); in_flight={}
	if failed or pending.is_empty(): return
	in_flight=pending; pending={}
	worker=Thread.new()
	last_error=worker.start(_write.bind(in_flight))
	if last_error!=OK: worker=null; failed=true

func drain() -> bool:
	while not failed:
		if worker!=null:
			var ok:Variant=worker.wait_to_finish(); worker=null
			if ok!=true: failed=true; break
			committed=int(in_flight.seq); in_flight={}
		if pending.is_empty(): break
		poll()
	return not failed and committed==submitted
