extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const Store=preload("res://runtime/realtime_save.gd")
var checks:=0
var failed:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failed.append(label)
	print("GROWTH ", "PASS " if ok else "FAIL ",label)
func run():
	var w:=S.model(S.Atlas.ANCHOR);w.setup()
	var caves:Array=w.caves.values().filter(func(c):return c.kind=="mountain" and c.get("large_gallery_v1",false))
	if caves.is_empty():quit(1);return
	var c:Dictionary=caves[0]
	var e:Dictionary=c.portals[0]
	var id:=w.spawn("GEODUDE",C.pos(e.surface),"MALE",false,[],true)
	ck(id!="","native Geodude on portal")
	if id=="":quit(1);return
	var a:Dictionary=w.animals[id]
	a.size_value=0.0;a.hunger=5.0;a.thirst=0.0;a.energy=95.0
	ck(C.enter(w,a,c.id,0),"real cave entry")
	if not a.has("underground"):quit(1);return
	# A controlled mature cave geometry, NOT an official save. Native
	# carve creates the already existing floor; the wall at x=47 stays solid.
	for y in range(1,35):
		for x in range(1,47):
			var p:=Vector2i(x,y)
			if C.tile(c,p).is_empty():C.carve(c,p,"hall",160)
	var before:int=c.tiles.size()
	ck(before>1500,"fixture exceeds previous 1500 floor limit")
	var goal:=Vector2i(46,15)
	C.request_move(w,a,goal)
	for i in range(15000):
		if not a.underground.has("motion"):break
		C.advance(w,a)
	ck(C.pos(a.underground.cell)==goal,"physically reaches far boundary via native motion")
	if C.pos(a.underground.cell)!=goal:quit(1);return
	var target:=goal+Vector2i.RIGHT
	var energy:float=a.energy
	ck(C.wall_contact(c,a,goal,target),"solid edge is an eligible wall")
	for i in range(6):
		if not C.tile(c,target).is_empty():break
		w.minute+=5
		C.excavate(w,a,c.id,target)
		if i==0:ck(c.tiles.size()==before and C.pos(c.size)==Vector2i(48,36),"partial work creates no new space")
	ck(C.pos(c.size)==Vector2i(64,36) and c.tiles.size()==before+1 and a.energy<energy,"paid boundary dig extends geometry by one chunk and opens one tile")
	ck(int(c.mineral_generated)==C.ROCK_UNITS and int(C.tile(c,target).get("mineral",0))==C.ROCK_UNITS,"exact finite mineral from the single opened rock")
	C.request_move(w,a,target)
	for i in range(480):
		if not a.underground.has("motion"):break
		C.advance(w,a)
	ck(C.pos(a.underground.cell)==target,"new tile is physically walkable")
	var restored:=S.model(S.Atlas.ANCHOR)
	ck(restored.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"expanded >1500 tile cave native restore")
	restored=null
	w=null
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if not rows.is_empty():
		var s:Dictionary=rows[0].state
		var saved:=S.restore_native(s.regional_world.active,s.ecology,S.known_ids(s.ecology,s.regional_world.dormant))
		ck(saved!=null,"read-only native restore current official revision "+str(rows[0].get("revision")))
		if saved!=null:ck(saved.animals.size()==s.ecology.animals.size(),"official identities retained")
	print("GROWTH_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
