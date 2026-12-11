extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("EVENT_QUEUE ","PASS " if ok else "FAIL ",label)
func norm(w)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)
func advance(w,steps:int):
	w.advance_realtime(maxf(0.000000001,float(steps)*w.Motor.DT-w.rt_fraction),0,steps)
func run():
	var id:="8,3";var a:=S.create_at_epoch(id,0)
	if a==null:quit(2);return
	var movers:=0
	for v in a.animals.values():
		if not a.Profiles.mobile(v) or a.Profiles.aquatic_resident(v):continue
		for d in a.DIRS:
			if a.Motor.queue_ground(a,v,a.pos(v.cell)+d,"crawl"):
				movers+=1;break
		if movers>=12:break
	ck(movers>=8,"actual dormant region has multiple legal moving residents")
	var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
	if b==null:quit(2);return
	for w in [a,b]:w.set_meta("lod_motion_stride",6)
	b.set_meta("lod_event_queue",true)
	var old_us:=0;var new_us:=0
	for n in [5,1,17,41,76,100,240,120,240]:
		var start:=Time.get_ticks_usec();advance(a,n);old_us+=Time.get_ticks_usec()-start
		start=Time.get_ticks_usec();advance(b,n);new_us+=Time.get_ticks_usec()-start
		ck(S.clock(a)==S.clock(b) and norm(a)==norm(b),"paired coarse policy exact after %d steps"%n)
		if not failures.is_empty():
			var aa:=a.snapshot();var bb:=b.snapshot()
			for k in aa:
				if aa[k]!=bb.get(k):print("DIFF ",k)
			break
	ck(b.lod_event_ticks>0 and b.lod_event_spans>0,"actual event deadlines skipped intermediate dispatch")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))!=null,"regional state remains reloadable")
	print("EVENT_QUEUE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"movers":movers,"event_ticks":b.lod_event_ticks,"spans":b.lod_event_spans,"old_ms":old_us/1000.0,"new_ms":new_us/1000.0}))
	quit(0 if failures.is_empty() else 1)
