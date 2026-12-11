extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_food_search.gd")
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:fails.append(label)
	print("REPLAN ","PASS " if ok else "FAIL ",label)
	return ok
func run():
	var id:="8,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	var a:Dictionary={}
	for b in w.animals.values():
		if b.species_id=="VENONAT" and b.gender=="FEMALE":a=b;break
	if not ck(not a.is_empty() and w.resources.has("tree:0200"),"same original female and tree present"):quit(1);return
	var tree:Dictionary=w.resources["tree:0200"];var q:=w.pos(tree.cell);var here:=Vector2i(147,31)
	print("REPLAN_FIXTURE ",JSON.stringify({"tree":tree.cell,"body":a.cell,"diet":w.Profiles.get_profile(a).diet,"stock":tree.stock}))
	if not ck(q==Vector2i(146,31) and w.walkable(here) and w.SpatialMotion.landing_clear(w,a,here),"original real tree and death pose geometry"):quit(1);return
	a.cell=w.xy(here);a.hunger=85.0;a.thirst=25.0;a.energy=90.0;a.target=tree.id;a.activity="crawl"
	w.motion_grid.clear()
	var old_hp:float=a.hp;var old_hunger:float=a.hunger
	F.watch_progress(w,a);w.minute+=15
	ck(F.watch_progress(w,a) and a.target=="" and F.rejected(w,a,tree.id,q),"actual 15-minute stalled navigation rejects original source contact")
	ck(a.hp==old_hp and a.hunger==old_hunger,"failure handler grants no survival credit")
	var candidate:Dictionary=w.nearest(a,"tree")
	ck(candidate.is_empty() or candidate.id!=tree.id or candidate.goal!=q,"actual nearest selection excludes failed contact")
	# Other approaches to the same source are initially allowed.
	var alternative:=Vector2i(145,31)
	ck(not F.rejected(w,a,tree.id,alternative),"different contact initially remains available")
	F.reject(w,a,tree.id,alternative,"fixture_second_contact")
	F.reject(w,a,tree.id,Vector2i(146,30),"fixture_third_contact")
	ck(F.rejected(w,a,tree.id,Vector2i(146,32)),"three failed contacts quarantine source")
	candidate=w.nearest(a,"tree")
	ck(candidate.is_empty() or candidate.id!=tree.id,"resource selection changes after repeated failures")
	var snap:Dictionary=w.snapshot();var saved:=S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))
	ck(saved!=null and F.rejected(saved,saved.animals[a.uid],tree.id,q),"failure memory survives actual native save restore")
	var forged:Dictionary=snap.duplicate(true);forged.animals[a.uid].forage_search.failures[0].count=999
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(forged)))==null,"forged failure memory rejected")
	var uid:String=a.uid
	w.set_meta("regional_migration_enabled",false)
	var start:=S.clock(w);var gain:=false;var seen:Dictionary={}
	while S.clock(w)<start+120*96:
		while not S.advance_native_toward(w,mini(start+120*96,S.clock(w)+480),0):pass
		if not w.animals.has(uid):break
		a=w.animals[uid]
		if w.events.any(func(e):return e.uid==uid and e.minute>=375 and e.kind in ["eat_leaf","eat_seed","nectar","absorb_fruit","berry_eaten","graze","meat_eaten"] and float(e.data.get("amount",0))>0):gain=true;break
		for e in w.events:
			if e.uid==uid and e.kind=="survival_contact_rejected":seen[str(e.minute)+str(e.data)]=true
	ck(gain and w.pos(a.cell)!=here,"real native AI leaves original position and obtains finite food after blocked source rejection")
	print("REPLAN_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"hunger":a.hunger,"hp":a.hp,"cell":a.cell,"target":a.target,"rejections":seen.size()}))
	quit(0 if fails.is_empty() else 1)
