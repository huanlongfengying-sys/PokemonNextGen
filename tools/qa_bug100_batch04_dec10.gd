extends "res://tools/qa_components24_dec10.gd"
const H=preload("res://runtime/ecology/ecology_human_npc.gd")
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
func mark(id:int,ok:bool,msg:String)->void:
	check(ok,"BUG%03d "%id+msg)
func resident(w,p:Vector2i)->Dictionary:
	var uid:String=w.spawn("HUMAN",p,"MALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	a.hunger=0.0;a.thirst=0.0;a.energy=100.0;a.sleep_pressure=0.0;a.activity="observe"
	return a
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CORD","ECO_FIBER","ECO_WOOD","ECO_CHARCOAL","ECO_QUARTZ","ECO_CLOTH"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	w.minute=(int(w.minute/1440)+1)*1440+720
	check(craft(g,"CUTTER_MOUNT"),"paid alias mount")
	var p:=site(g)
	var a:=resident(w,p+Vector2i.LEFT)
	var mount:Dictionary={}
	if not a.is_empty():
		var q:Vector2i=w.pos(a.cell)
		for d in w.DIRS:
			if B.safe_cell(w,q+d,"ECO_BUILD_CUTTER_MOUNT") and stand(g,q+d*2):
				mount=install(g,"CUTTER_MOUNT",q+d,q+d*2)
				if not mount.is_empty():p=q+d;break
	var b:=resident(w,p+Vector2i.RIGHT)
	check(not mount.is_empty() and not a.is_empty() and not b.is_empty(),"resident and station setup")
	if mount.is_empty() or a.is_empty() or b.is_empty():result();return
	var inventory=T.bag(w,H.owner(a))
	inventory.add("ECO_WOOD",3)
	w.trainers[H.owner(a)].bag=inventory.snapshot()
	check(H.ready(w,a) and B.near(w,mount,w.pos(a.cell)),"resident physically ready")
	var known:Dictionary=H.stations(w,a)
	a.human_job={"recipe":"cut_plank","cell":a.cell.duplicate(),"started":w.minute-5,"due":w.minute,"station":mount.id}
	H.finish(w,a)
	mark(29,known.has("ECO_BUILD_CUTTING_TABLE") and T.bag(w,H.owner(a)).quantity("ECO_PLANK")==1,"alternate station recognized and actual craft completes")
	var found:Dictionary={}
	for r in w.resources.values():
		if r.kind=="ore" and r.stock>0 and S.material_item(w,r) in ["ECO_QUARTZ","ECO_CLAY","ECO_LIMESTONE","ECO_BASALT"] and S.safe_work(w,r):
			found=r;break
	check(not found.is_empty(),"natural alternate mineral exists")
	if not found.is_empty():
		var proxy:=a.duplicate(true);proxy.cell=found.cell.duplicate()
		var candidates: Array=H.target_resource(w,proxy,S.material_item(w,found),24)
		mark(30,candidates.any(func(x):return x.uid==found.id),"natural mineral included in NPC collection candidates")
	var far:=Vector2i(-1,-1)
	for dx in range(-32,33):
		for dy in range(-32,33):
			var q:=p+Vector2i(dx,dy)
			if w.inside(q) and w.distance(q,p)>24 and w.indexed_resource_ids("structure",q,24).has(mount.id):far=q;break
		if far.x>=0:break
	check(far.x>=0,"broad bucket beyond station radius exists")
	if far.x>=0:
		var proxy:=a.duplicate(true);proxy.cell=w.xy(far)
		mark(31,not H.stations(w,proxy).has("ECO_BUILD_CUTTER_MOUNT"),"exact station search radius")
	b.human_job={"recipe":"cut_plank","cell":b.cell.duplicate(),"started":w.minute,"due":w.minute+5,"station":mount.id}
	check(H.station_busy(w,a,mount.id),"living reservation honored")
	w.die(b,"age")
	mark(32,not H.station_busy(w,a,mount.id),"dead resident cannot hold station")
	var probe:=a.duplicate(true)
	probe.human_job={"recipe":"kiln_charcoal","cell":a.cell.duplicate(),"started":w.minute,"due":w.minute+20}
	mark(33,not H.valid(w,probe,w.trainers,w.minute),"required station and fuel missing from saved job rejected")
	var mind:Dictionary=a.human_mind.duplicate(true)
	mind.memories.append({"task":"project:test","ok":false,"region":"local","minute":-0.5})
	mark(34,not Brain.valid(mind),"invalid fractional negative memory timestamp rejected")
	var next:=Brain.next_step("ECO_PLANK",2,{"ECO_WOOD":3,"ECO_PLANK":1},{},E.RECIPES,E.GOODS,B.TYPES)
	mark(35,next.get("kind")=="craft" and next.get("recipe")=="plank","ready portable recipe preferred to building unnecessary station")
	result()



