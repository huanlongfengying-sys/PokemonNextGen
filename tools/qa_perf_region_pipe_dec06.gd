extends SceneTree
const Worker=preload("res://runtime/ecology/ecology_region_worker.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var worker:=Worker.new()
	var prior:=""
	var known:Dictionary={}
	for i in range(296):known["wild:caterpie:%06d"%(i+1)]=true
	for i in range(3):
		var id:="3,2" if i<2 else "2,3"
		if i==2:prior=""
		var base:=480 if i==1 else 0
		if not worker.start({"id":id,"prior":prior,"epoch":0,"base":base,"goal":base+480,"known":known}):print("PIPE_START_FAIL");worker.shutdown();quit(1);return
		var t:=Time.get_ticks_usec();var result:Dictionary={}
		while result.is_empty() and Time.get_ticks_usec()-t<55000000:
			result=worker.poll()
			await process_frame
			OS.delay_msec(5)
		if not result.get("ok",false):print("PIPE_FAIL ",i," ",result);worker.shutdown();quit(1);return
		prior=result.snapshot
		print("PIPE_PASS job=",i," pid=",result.pid," reused=",result.reused_model," clock=",result.clock," wall_ms=",(Time.get_ticks_usec()-t)/1000.0)
		if result.reused_model!=(i==1) or result.clock!=base+480:worker.shutdown();quit(1);return
	var pid:=worker.last_pid
	var ok:=worker.launches==1 and worker.completed_jobs==3
	worker.shutdown()
	print("PIPE_DONE launches=",worker.launches," jobs=",worker.completed_jobs," terminated=",not OS.is_process_running(pid))
	quit(0 if ok and not OS.is_process_running(pid) else 1)
