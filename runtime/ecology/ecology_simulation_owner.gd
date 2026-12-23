extends RefCounted
## One authoritative model and one persistent worker. The main thread
## owns it between publications; during a lease ONLY the worker may
## touch it. No scene nodes, live UI, or duplicated mutable simulation.
var thread:Thread
var mutex:=Mutex.new()
var wake:=Semaphore.new()
var request:Dictionary={}
var receipt:Dictionary={}
var stopping:=false
var leased:=false
var jobs:=0
var launches:=0
func active()->bool:return leased
func start(w,budget_usec:int)->bool:
 if w==null:return false
 return submit({"model":w,"budget":budget_usec})
func start_transaction(task:Callable)->bool:
 if not task.is_valid():return false
 return submit({"transaction":task})
func submit(job:Dictionary)->bool:
 if leased:return false
 if thread==null:
  stopping=false;thread=Thread.new()
  if thread.start(_loop)!=OK:thread=null;return false
  launches+=1
 mutex.lock()
 request=job;receipt={};leased=true
 mutex.unlock()
 wake.post()
 return true
func _loop()->void:
 while true:
  wake.wait()
  mutex.lock()
  var stop:=stopping;var job:=request;request={}
  mutex.unlock()
  if stop:return
  if job.has("transaction"):
   var started_task:=Time.get_ticks_usec()
   var payload:Dictionary=job.transaction.call()
   job={}
   mutex.lock();receipt={"kind":"transaction","payload":payload,"flags":0,"steps":0,"elapsed_usec":Time.get_ticks_usec()-started_task};mutex.unlock()
   continue
  var w=job.model
  var before:int=int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)
  var started:=Time.get_ticks_usec()
  var flags:int=w.advance_realtime(0.0,int(job.budget))
  # The reader sees only a fully completed biological transaction.
  while w.biology_pending():
   if w.advance_biology(10000):flags|=1
  var after:int=int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)
  var out:Dictionary={"flags":flags,"steps":after-before,"elapsed_usec":Time.get_ticks_usec()-started}
  w=null;job={}
  mutex.lock();receipt=out;mutex.unlock()
func poll()->Dictionary:
 if not leased:return {}
 mutex.lock();var out:=receipt;receipt={};mutex.unlock()
 if not out.is_empty():leased=false;jobs+=1
 return out
func finish()->Dictionary:
 if not leased:return {}
 while true:
  var out:=poll()
  if not out.is_empty():return out
  OS.delay_usec(250)
 return {}
func shutdown()->void:
 if thread==null:return
 finish()
 mutex.lock();stopping=true;mutex.unlock();wake.post()
 thread.wait_to_finish();thread=null
