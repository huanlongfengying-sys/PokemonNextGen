extends RefCounted
## Adapt the existing save queue's single-owner Thread pattern to framed local socket IO.
## No simulation is executed in this thread: the child has its own engine,
## autoloads and caches. Only the main thread commits a completed result.
const MAX_BYTES:=64000000
const TIMEOUT_USEC:=45000000
const IPC=preload("res://runtime/ecology/ecology_region_ipc.gd")
var worker:Thread
var guard:=Mutex.new()
var child_pid:=0
var cancelled:=false
var started_usec:=0
var timeout_usec:=TIMEOUT_USEC
var connection:StreamPeerTCP
var launches:=0
var completed_jobs:=0
var last_pid:=0
var binary_enabled:=false # Opt-in until both transport paths prove identical durable receipts.
var binary_peer:=false
func warm()->bool:return worker==null and child_pid>0 and OS.is_process_running(child_pid) and connection!=null
func active()->bool:return worker!=null
func available()->bool:
	return OS.get_name() in ["Windows","Linux","macOS"] and FileAccess.file_exists("res://project.godot")
func start(job:Dictionary)->bool:
	if worker!=null or not available():return false
	guard.lock();cancelled=false;guard.unlock()
	worker=Thread.new();started_usec=Time.get_ticks_usec()
	timeout_usec=120000000 if job.get("kind","") in ["remote_transfer","travel_prepare"] else TIMEOUT_USEC
	var executable:=OS.get_executable_path()
	var project:=ProjectSettings.globalize_path("res://")
	var err:=worker.start(_run.bind(executable,project,job.duplicate()),Thread.PRIORITY_LOW)
	if err!=OK:worker=null;return false
	return true
func _run(executable:String,project:String,job:Dictionary)->Dictionary:
	# Keep one native process and one authenticated socket across all jobs.
	# Windows pipe writes cannot safely carry large snapshots.
	var pid:int=child_pid
	if connection==null or not OS.is_process_running(pid) or connection.poll()!=OK or connection.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
		_close_connection()
		var server:=TCPServer.new()
		if server.listen(0,"127.0.0.1")!=OK:return {"ok":false,"error":"local_listen"}
		var token:=Crypto.new().generate_random_bytes(32).hex_encode()
		pid=OS.create_process(executable,PackedStringArray(["--headless","--path",project,"--script","res://runtime/ecology/ecology_region_worker_main.gd","--","region-ipc",str(server.get_local_port()),token]),false)
		if pid<=0:server.stop();return {"ok":false,"error":"local_launch"}
		launches+=1
		guard.lock();child_pid=pid;var stop:=cancelled;guard.unlock()
		var deadline:=Time.get_ticks_usec()+15000000
		while not stop and Time.get_ticks_usec()<deadline and OS.is_process_running(pid):
			if server.is_connection_available():
				var candidate:=server.take_connection()
				var hello:Dictionary=IPC.receive(candidate,mini(deadline,Time.get_ticks_usec()+2000000)) if candidate!=null else {}
				if hello.get("token","")==token:
					connection=candidate;binary_peer=hello.get("codec","")=="NGV1";break
				if candidate!=null:candidate.disconnect_from_host()
			guard.lock();stop=cancelled;guard.unlock()
			OS.delay_msec(2)
		server.stop()
		if connection==null:
			_close_connection()
			return {"ok":false,"error":"local_handshake"}
	guard.lock();var stop:=cancelled;guard.unlock()
	if stop:
		_close_connection()
		return {"ok":false,"error":"cancelled"}
	var result:Dictionary={"ok":false,"error":"local_write"}
	var binary:bool=binary_enabled and binary_peer
	if binary:job["_binary_ipc"]=true
	if IPC.send(connection,job,mini(started_usec+timeout_usec,Time.get_ticks_usec()+15000000),binary):
		result=IPC.receive(connection,started_usec+timeout_usec)
		if result.is_empty():result={"ok":false,"error":"local_response"}
	if result.get("ok",false):
		completed_jobs+=1;last_pid=pid
	else:_close_connection()
	return result
func _close_connection()->void:
	binary_peer=false
	if connection!=null:connection.disconnect_from_host();connection=null
	guard.lock();var pid:=child_pid;child_pid=0;guard.unlock()
	if pid>0 and OS.is_process_running(pid):OS.kill(pid)
func poll()->Dictionary:
	if worker==null:return {}
	if worker.is_alive():
		if Time.get_ticks_usec()-started_usec>timeout_usec:cancel()
		return {}
	var result:Variant=worker.wait_to_finish();worker=null
	return result if result is Dictionary else {"ok":false,"error":"invalid_response"}
func cancel()->void:
	guard.lock();cancelled=true;var pid:=child_pid;guard.unlock()
	if pid>0 and OS.is_process_running(pid):OS.kill(pid)
func shutdown()->void:
	cancel()
	if worker!=null:worker.wait_to_finish();worker=null
	_close_connection()
