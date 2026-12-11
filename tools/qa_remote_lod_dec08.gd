extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("REMOTE_LOD ","PASS " if ok else "FAIL ",label)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var uid:="";var dest:=Vector2i(-1,-1)
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a):continue
		for d in w.DIRS:
			if w.Motor.queue_ground(w,a,w.pos(a.cell)+d,"crawl"):uid=a.uid;dest=w.pos(a.rt_walk.goal);break
		if uid!="":break
	if uid=="":quit(2);return
	var a:Dictionary=w.animals[uid];var p:Vector2=w.Motor.point(a);var e:float=a.energy
	var start:=S.clock(w);var goal:=start+5
	while not S.advance_remote_toward(w,goal,0,2):pass
	ck(S.clock(w)==goal and w.Motor.point(a)==p and a.rt_walk.get("lod_wait",0)==5,"real dormant scheduler accrues five elapsed ticks")
	var data:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var copy:=S.restore_native(id,data)
	ck(copy!=null,"remote partial interval restores with identity intact")
	if copy==null:quit(1);return
	goal=start+120
	while not S.advance_remote_toward(w,goal,0,2):pass
	while not S.advance_remote_toward(copy,goal,0,2):pass
	ck(S.clock(w)==goal and S.clock(copy)==goal,"actual remote clock reaches requested boundary")
	ck(w.lod_motion_updates>0 and w.Motor.point(a).distance_to(p)>0.0 and a.energy<e,"remote ordinary movement actually executes and pays cost")
	ck(w.pos(a.cell)==dest,"remote resident arrives at admitted adjacent cell")
	ck(JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(copy.snapshot())),"",true),"same remote policy deterministic after reload")
	var prior_ids:=w.animals.keys();var births:int=w.totals.births;var deaths:int=w.totals.deaths;goal=start+480
	while not S.advance_remote_toward(w,goal,0,2):pass
	ck(S.clock(w)==goal and w.minute==5 and not w.biology_pending(),"biology advances exactly once at its original boundary")
	ck(prior_ids.all(func(x):return w.animals.has(x) or w.population_retired.has(x)),"no resident identity disappears on remote update")
	ck(w.animals.size()>=prior_ids.size()-int(w.totals.deaths)+deaths and int(w.totals.births)>=births,"population receipts remain bounded")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells) and w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute) and w.Materials.valid_balance(w,w.animals,w.caves,w.totals),"native water meat and material ledgers conserved")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"full native regional snapshot can reenter")
	print("REMOTE_LOD_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"region":id,"clock":S.clock(w),"population":w.animals.size(),"updates":w.lod_motion_updates,"waits":w.lod_motion_waits}))
	quit(0 if failures.is_empty() else 1)
