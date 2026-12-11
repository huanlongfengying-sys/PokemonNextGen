extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(v:bool,label:String):
	checks+=1
	if not v:failures.append(label)
	print("LOD ","PASS " if v else "FAIL ",label)
func step(w,n:int):
	w.advance_realtime(maxf(0.000000001,n*w.Motor.DT-w.rt_fraction),0,n)
func run():
	var w:=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.next_uid=S.Atlas.initial_uid("4,3");w.minute=720
	var at:=Vector2i(-1,-1);var goal:=at
	for y in range(10,100):
		for x in range(10,100):
			var q:=Vector2i(x,y)
			if w.walkable(q) and w.walkable(q+Vector2i.RIGHT):at=q;goal=q+Vector2i.RIGHT;break
		if at.x>=0:break
	var uid:String=w.spawn("GROWLITHE",at,"MALE",false,[],true)
	if uid=="":quit(2);return
	var a:Dictionary=w.animals[uid];a.energy=90.0;a.hunger=20.0
	if not w.Motor.queue_ground(w,a,goal,"crawl"):quit(2);return
	w.set_meta("lod_motion_stride",6)
	var p:Vector2=w.Motor.point(a);var e:float=a.energy;var h:float=a.hunger
	step(w,5)
	ck(w.rt_subtick==5 and w.Motor.point(a)==p and a.rt_walk.get("lod_wait",0)==5,"five elapsed ticks wait without fake movement")
	ck(a.energy==e and a.hunger==h,"waiting does not charge unperformed motion")
	var raw:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var copy:=S.model("4,3")
	ck(copy.restore(raw),"pending interval restores through native save validator")
	if failures.size()>0:quit(1);return
	copy.set_meta("lod_motion_stride",6)
	step(w,1);step(copy,1)
	ck(w.rt_subtick==6 and w.lod_motion_updates==1 and w.Motor.point(a).distance_to(p)>0.0,"sixth elapsed tick commits actual swept motion")
	ck(a.energy<e and a.hunger>h,"actual distance costs energy and hunger")
	ck(JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())))==JSON.stringify(JSON.parse_string(JSON.stringify(copy.snapshot()))),"reload continues same coarse interval")
	var before:Vector2=w.Motor.point(a);var ticks:=0
	while a.has("rt_walk") and ticks<240:
		step(w,1);ticks+=1
	ck(w.pos(a.cell)==goal and not a.has("rt_walk"),"original ground arrival callback reaches legal destination")
	ck(w.lod_motion_updates>1 and w.lod_motion_waits>=w.lod_motion_updates*5,"ordinary updates execute at one sixth cadence")
	ck(w.Motor.point(a).distance_to(before)<=32.01,"one adjacent edge, not teleport across map")
	if not w.Motor.queue_ground(w,a,at,"crawl"):quit(2);return
	step(w,3);p=w.Motor.point(a)
	w.set_meta("lod_motion_focus",goal)
	step(w,1)
	ck(not a.rt_walk.has("lod_wait") and w.Motor.point(a).distance_to(p)<=w.Motor.TEST_MAX_PX*w.Motor.DT+0.001,"near-camera transition cannot release a large delayed jump")
	var forged:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));forged.animals[uid].rt_walk.lod_wait=6
	ck(not S.model("4,3").restore(forged),"forged future interval rejected")
	print("LOD_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"coarse_updates":w.lod_motion_updates,"waiting_ticks":w.lod_motion_waits,"edge_ticks":ticks+6}))
	quit(0 if failures.is_empty() else 1)
