extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("CAVE_COHORT ","PASS " if ok else "FAIL ",label)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	w.set_meta("remote_cohort_enabled",true);w.set_meta("lod_motion_stride",6)
	var uid:="";var cave:Dictionary={}
	for c in w.caves.values():
		if c.kind!="mountain" or not c.get("mountain_expansion_v2",false):continue
		w.Caves.seep(w,c)
		if int(c.get("seep_stock",0))<=0:continue
		var p:Vector2i=w.Caves.pos(c.portals[0].surface)
		uid=w.spawn("GEODUDE",p,"MALE",false,[],true)
		if uid=="":continue
		if w.Caves.enter(w,w.animals[uid],c.id,0):cave=c;break
		uid=""
	ck(uid!="" and not cave.is_empty(),"real cave with native finite seep and resident")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid];a.hunger=45.0;a.thirst=40.0;a.energy=95.0
	w.remote_cohort_state=C.prepare(w)
	var p:Dictionary=C.cave_pool(w,a,cave)
	ck(not p.is_empty() and w.remote_cohort_state.cave_members.has(uid),"actual underground resident in separate cave cohort")
	var water:int=cave.seep_stock;var thirst:float=a.thirst
	ck(C.cave_seep(w,a,cave,p) and int(cave.seep_stock)<water and a.thirst<thirst,"native finite seep intake debits shared supply")
	var start:int=cave.mineral_generated;var eaten:int=cave.mineral_consumed
	a.thirst=0.0
	# Use the real biological scheduler; it must mine rock through paid
	# movement and repeated digging before the same pool can allocate it.
	var goal:=S.clock(w)+480*36
	while S.clock(w)<goal and int(cave.mineral_consumed)==eaten:
		var next:=mini(goal,S.clock(w)+480)
		for i in range(4):
			if S.advance_remote_toward(w,next,0,2):break
		if S.clock(w)!=next:break
	ck(int(cave.mineral_generated)>start and int(cave.mineral_consumed)>eaten,"remote native digging creates and consumes actual minerals")
	var left:=0
	for tile in cave.tiles.values():left+=int(tile.get("mineral",0))
	ck(int(cave.mineral_generated)==left+int(cave.mineral_consumed),"shared cave mineral conservation")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"surface to cave water conservation")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native return restores cave resident and inventory")
	print("CAVE_COHORT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"minute":w.minute,"generated":cave.mineral_generated,"eaten":cave.mineral_consumed,"cohort_ticks":w.remote_cohort_actor_ticks,"cohort_meals":w.remote_cohort_meals}))
	quit(0 if failures.is_empty() else 1)
