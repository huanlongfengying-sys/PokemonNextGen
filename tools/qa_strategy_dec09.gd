extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const T=preload("res://runtime/ecology/ecology_tribes.gd")
const A=T.Strategy
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("STRATEGY ","PASS " if ok else "FAIL ",label)
func condition(a:Dictionary):
	a.age=4320;a.stage_age=4320;a.hunger=0.0;a.thirst=0.0;a.energy=98.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest";a.spar_retry=0
func spawn(w,sp:String,p:Vector2i)->String:
	var uid:String=w.spawn(sp,p,"MALE",false,[],true)
	if uid!="":condition(w.animals[uid])
	return uid
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var center:=Vector2i(-1,-1)
	for y in range(20,100):
		if center.x>=0:break
		for x in range(20,100):
			var p:=Vector2i(x,y)
			if [p,p+Vector2i(2,0),p+Vector2i(3,0),p+Vector2i(8,0),p+Vector2i(10,0),p+Vector2i(11,0)].all(func(q):return w.walkable(q)):
				center=p;break
	if center.x<0:quit(2);return
	var aid:=spawn(w,"RATICATE",center)
	var bid:=spawn(w,"RATTATA",center+Vector2i(2,0))
	var cid:=spawn(w,"RATTATA",center+Vector2i(10,0))
	if "" in [aid,bid,cid]:quit(2);return
	w.minute=1440
	var s:Dictionary=w.snapshot();var l:=M.Ledger.new(s,id);l.load_identity()
	var a:Dictionary=l.animals[aid];var b:Dictionary=l.animals[bid];var c:Dictionary=l.animals[cid]
	ck(a.level<50 and T.group_of(l,aid)=="" and not A.influence(l,a).active,"solitary low level has no automatic title")
	var budget:Dictionary={aid:20,bid:20}
	var before:Array=b.cell.duplicate()
	var stats:Dictionary=l.individual.stats(a).duplicate(true)
	print("FIXTURE ",[a.level,b.level], " strength ",[A.strength(l,a),A.strength(l,b)]," ready ",[A.contest_ready(l,a,budget,true),A.contest_ready(l,b,budget,true)]," encounter ",A.encounter(l,a,b))
	A.contests(l,budget,true,func(x,y):return false)
	ck(not a.has("strategic_self") and b.cell==before,"blocked withdrawal cannot fabricate a victory")
	l.minute+=180;s.minute=l.minute
	condition(a);condition(b);budget={aid:20,bid:20}
	A.contests(l,budget,true,func(x,y):return M.strategic_withdraw(s,l,x,y))
	print("TRACE ",s.events.slice(-6))
	ck(a.get("strategic_self",{}).get("rivals",{}).has(bid) and b.cell!=before and budget[aid]==15 and budget[bid]==15,"actual surface withdrawal pays time and produces evidence")
	ck(not A.influence(l,a).active,"one rival is not regional dominance")
	l.minute+=1440;s.minute=l.minute
	# Controlled second encounter, not an invented production movement.
	a.cell=l.xy(center+Vector2i(8,0));a.erase("rt_position");condition(a);condition(c)
	budget={aid:20,cid:20}
	A.contests(l,budget,true,func(x,y):return M.strategic_withdraw(s,l,x,y))
	ck(A.influence(l,a).active and a.level<50 and T.group_of(l,aid)=="" and l.individual.stats(a)==stats,"independent low-level regional dominance without attribute grant")
	ck(A.valid_actor(a,l.minute),"strategic history validates")
	var decoded:Dictionary=JSON.parse_string(JSON.stringify(a))
	ck(A.valid_actor(decoded,l.minute) and A.influence(l,decoded).active,"strategic history JSON roundtrip")
	if not decoded.has("strategic_self"):print("MISSING_HISTORY");quit(1);return
	decoded.strategic_self.confidence=2
	ck(not A.valid_actor(decoded,l.minute),"invalid confidence rejected")
	a.hunger=80.0
	ck(A.region_goal(l,a)=="recover","urgent survival overrides ambition")
	a.hunger=0.0;l.minute+=4320;s.minute=l.minute
	ck(not A.influence(l,a).active,"unmaintained dominance expires")
	var cave:Dictionary={}
	for row in l.caves.values():
		if row.kind=="burrow":cave=row;break
	if cave.is_empty():quit(2);return
	var pair:Array=[]
	for k in cave.tiles:
		var p:=M.Caves.point(k)
		for d in l.DIRS:
			var q:Vector2i=p+d
			if not M.Caves.floor_clear(cave,a,Vector2(p)*32.0) or not M.Caves.floor_clear(cave,b,Vector2(q)*32.0):continue
			if not M.Caves.river_passable(cave,a,p) or not M.Caves.river_passable(cave,b,q):continue
			if not l.DIRS.any(func(dir):return M.Caves.floor_clear(cave,b,Vector2(q+dir)*32.0) and l.distance(q+dir,p)>1):continue
			pair=[p,q];break
		if not pair.is_empty():break
	ck(pair.size()==2,"actual legal cave geometry")
	if pair.size()!=2:quit(1);return
	for i in range(2):
		var x:Dictionary=[a,b][i]
		x.cell=cave.portals[0].surface.duplicate();x.erase("rt_position");x.underground={"cave":cave.id,"cell":l.xy(pair[i]),"entry":0,"since":l.minute,"intent":"shelter"};condition(x)
	ck(A.eligible(a) and A.same_medium(a,b) and not A.same_medium(a,c),"cave actors eligible, surface and cave isolated")
	budget={aid:20,bid:20};before=b.underground.cell.duplicate()
	A.contests(l,budget,true,func(x,y):return M.strategic_withdraw(s,l,x,y))
	ck(a.get("strategic_self",{}).get("cave","")==cave.id and b.underground.cell!=before,"actual cave retreat and cave-specific memory")
	ck(not A.influence(l,a).active and A.valid_actor(a,l.minute),"surface title does not transfer into cave")
	print("STRATEGY_RESULT ",JSON.stringify({"checks":checks,"failures":fails}))
	quit(0 if fails.is_empty() else 1)
