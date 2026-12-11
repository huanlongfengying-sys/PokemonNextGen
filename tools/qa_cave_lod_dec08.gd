extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("CAVE_LOD ","PASS " if ok else "FAIL ",label)
func advance(w,n:int):w.advance_realtime(maxf(0.000000001,float(n)*w.Motor.DT-w.rt_fraction),0,n)
func norm(w)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)
func run():
	var w:=S.model(S.Atlas.ANCHOR);w.setup();w.minute=720
	var uid:="";var dest:=Vector2i(-1,-1)
	for c in w.caves.values():
		if c.kind!="mountain":continue
		for i in range(c.portals.size()):
			var p:Vector2i=C.pos(c.portals[i].surface)
			uid=w.spawn("RATTATA",p,"MALE",false,[],true)
			if uid=="":continue
			var a:Dictionary=w.animals[uid]
			if not C.enter(w,a,c.id,i):uid="";continue
			var here:Vector2i=C.pos(a.underground.cell)
			for d in w.DIRS:
				var q:Vector2i=here+d
				if not C.fits(c,q,C.required_width(a)):continue
				C.request_move(w,a,q)
				if a.underground.has("motion"):dest=q;break
			if dest.x>=0:break
			uid=""
		if uid!="":break
	ck(uid!="" and dest.x>=0,"native cave portal and reserved adjacent path")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid];a.energy=90.0;a.hunger=20.0
	w.set_meta("lod_motion_stride",6);w.set_meta("lod_cave_focus","");w.set_meta("lod_event_queue",true)
	var start:Vector2i=C.pos(a.underground.cell);var initial_energy:float=a.energy
	advance(w,5)
	ck(a.underground.motion.get("lod_wait",0)==5 and float(a.underground.motion.progress)==0.0 and a.energy==initial_energy,"offscreen cave waits without premature movement or cost")
	var b:=S.model(S.Atlas.ANCHOR)
	ck(b.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"pending cave interval restores")
	if not failures.is_empty():quit(1);return
	b.set_meta("lod_motion_stride",6);b.set_meta("lod_event_queue",false)
	advance(w,1);advance(b,1)
	ck(float(a.underground.motion.progress)>0.0 and not a.underground.motion.has("lod_wait"),"deadline advances real cave path progress")
	ck(norm(w)==norm(b),"remote event and ordinary coarse cave path identical")
	var loops:=0
	while a.underground.has("motion") and loops<240:
		advance(w,1);advance(b,1);loops+=1
	ck(C.pos(a.underground.cell)==dest and start.distance_to(dest)==1.0 and a.energy<initial_energy,"real adjacent cave arrival with paid movement")
	ck(norm(w)==norm(b),"coarse cave arrival and receipt identical")
	C.request_move(w,a,start)
	ck(a.underground.has("motion"),"return path admitted")
	if not a.underground.has("motion"):quit(1);return
	advance(w,3)
	w.set_meta("lod_cave_focus",a.underground.cave)
	advance(w,1)
	ck(not a.underground.motion.has("lod_wait") and float(a.underground.motion.progress)>0.0,"entering same cave resumes original per-step motion")
	var forged:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));forged.animals[uid].underground.motion.lod_wait=6
	ck(not S.model(S.Atlas.ANCHOR).restore(forged),"invalid future interval rejected")
	ck(S.model(S.Atlas.ANCHOR).restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"real cave snapshot reloads")
	print("CAVE_LOD_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"spans":w.lod_event_spans,"updates":w.lod_motion_updates,"waits":w.lod_motion_waits}))
	quit(0 if failures.is_empty() else 1)
