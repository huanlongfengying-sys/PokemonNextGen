extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var fails:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("CAVE_CONSTRUCTION ","PASS " if ok else "FAIL ",label)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var uid:=""
	for y in range(2,w.map_height-2):
		if uid!="":break
		for x in range(2,w.map_width-2):
			var p:=Vector2i(x,y)
			if not w.Rodents.legal_dig_site(w,p):continue
			uid=w.spawn("RATTATA",p,"FEMALE",false,[],true)
			if uid!="":break
	ck(uid!="","actual legal surface site for native burrow")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid];a.hunger=2.0;a.thirst=2.0;a.energy=100.0
	for i in range(6):
		w.minute+=5;w.Rodents.dig_surface(w,a)
	ck(a.has("underground") and w.caves[a.underground.cave].owner==uid,"native paid work creates original burrow")
	if not a.has("underground"):quit(1);return
	var c:Dictionary=w.caves[a.underground.cave];var n:int=c.excavated
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(w)
	ck(w.habitat_records.has(uid),"native construction owner transferred to cave cohort")
	for i in range(16):
		w.tick()
		if int(c.excavated)>n:break
	ck(int(c.excavated)>n and w.events.any(func(e):return e.uid==uid and e.kind=="remote_cave_group_work"),"actual paid remote cave construction expands original floor")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"excavation owner, topology and work restore")
	# Separate finite material cargo fixture in an existing actual storage room.
	w=S.create_at_epoch(id,0);c={}
	for q in w.caves.values():
		if q.kind=="burrow" and q.tiles.values().any(func(t):return t.room=="storage"):c=q;break
	if c.is_empty():quit(2);return
	uid=""
	for d in [Vector2i.ZERO]+Array(w.DIRS):
		var q:Vector2i=w.pos(c.portals[0].surface)+d
		if w.walkable(q):uid=w.spawn("RATTATA",q,"FEMALE",false,[],true)
		if uid!="":break
	if uid=="":quit(2);return
	a=w.animals[uid];a.hunger=4.0;a.thirst=4.0;a.energy=98.0
	var source:Dictionary={}
	for r in w.resources.values():
		if int(r.get("environment",{}).get("products",{}).get("branch",0))>0 and w.Materials.capacity(w,a,"branch")>=1:source=r;break
	var site:=Vector2i(-1,-1)
	for k in c.tiles:
		var q:=C.Caves.point(k)
		if c.tiles[k].room=="storage" and C.Caves.floor_clear(c,a,Vector2(q)*32.0) and not C.Caves.path(c,q,w.pos(c.portals[0].inside),C.Caves.required_width(a)).is_empty():site=q;break
	ck(not source.is_empty() and site.x>=0,"real finite branch stock and legal storage position")
	if source.is_empty() or site.x<0:quit(1);return
	# Set up a conserved, existing physical cargo, not a fake completion.
	source.environment.products.branch-=1;w.totals.material_branch_picked=int(w.totals.get("material_branch_picked",0))+1
	a.cell=c.portals[0].surface.duplicate();a.erase("rt_position");a.underground={"cave":c.id,"cell":w.xy(site),"entry":0,"since":w.minute,"intent":"shelter"};a.burrow_home=c.id
	a.material_carry={"kind":"branch","amount":1,"source":source.id,"picked":w.minute}
	var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(restored!=null,"native conserved carried material fixture")
	if restored==null:quit(1);return
	w=restored;c=w.caves[c.id]
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(w)
	ck(w.habitat_records.has(uid),"material carrier archived while transaction remains intact")
	var prior:int=c.get("materials",{}).get("branch",0)
	for i in range(4):w.tick()
	ck(int(c.get("materials",{}).get("branch",0))==prior+1 and not w.habitat_records[uid].has("material_carry"),"existing native store receives original finite packet exactly once")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"material balance native restore")
	print("CAVE_CONSTRUCTION_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
	quit(0 if fails.is_empty() else 1)
