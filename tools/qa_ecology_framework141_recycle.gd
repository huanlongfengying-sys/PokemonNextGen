extends SceneTree
const F=preload("res://runtime/ecology/ecology_skill_framework.gd")
class Host extends RefCounted:
	var field_runners:Dictionary={}
var failures:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func batch(count:int)->bool:
	var ok:=true
	for i in range(count):
		var steps:Array[Callable]=[func():pass,func():pass,func():pass]
		ok=F.execute_effects({},steps) and ok
		var res:=F.contact({},func():return {"amount":1})
		ok=ok and res.get("amount")==1
		var choice:=F.choose({"recipe":{"base":"TACKLE"}},[],func(_when):return true,func(_recipe):return true)
		ok=ok and choice.get("recipe",{}).get("base")=="TACKLE"
		var h:=Host.new()
		F.step_field(h,"x",func():return true)
		var runner:Variant=h.field_runners["x"]
		var wr:WeakRef=weakref(runner); var wa:WeakRef=weakref(runner.agent); var wb:WeakRef=weakref(runner.ability)
		ok=F.step_field(h,"x",func():return true) and ok
		if i%3==0:
			ok=not F.step_field(h,"x",func():return false) and ok
		elif i%3==1: F.reset_fields(h)
		else:
			# Releasing the world without calling reset also must clean up.
			h=null
		runner=null
		ok=ok and wr.get_ref()==null and wa.get_ref()==null and wb.get_ref()==null
	return ok
func run()->void:
	check(batch(200),"warmup creation/finish/cancel/drop")
	await process_frame
	var count0:=int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var resource0:=int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	var orphan0:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var memory0:=OS.get_static_memory_usage()
	var mem:Array=[]
	for i in range(5):
		check(batch(1000),"1000 complete execution/dispatch/selection/runner cycles "+str(i+1))
		await process_frame
		var objects:=int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var resources:=int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		var orphan:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		var memory:=OS.get_static_memory_usage()
		mem.append(memory)
		print("MEMORY_BATCH ",i+1," objects=",objects," resources=",resources," orphan=",orphan," bytes=",memory)
		check(objects==count0 and resources==resource0 and orphan==orphan0,"object/resource/orphan counts return to warmed baseline")
	check(int(mem.back())-int(mem.front())<1048576,"no sustained static memory growth above 1 MiB after warmup")
	print("FRAMEWORK141_STRESS baseline_objects=",count0," resources=",resource0," orphan=",orphan0," bytes=",memory0," samples=",mem," failures=",failures)
	quit(1 if failures else 0)
