extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_climate.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:fails.append(label)
	print("ICE ","PASS " if ok else "FAIL ",label)
	return ok
func connected(w,p:Vector2i)->Dictionary:
	return Macro.Reach.water_routes(w,p,{},w.water_cells.size())
func run():
	var id:="-5,-4";var at:=78*1440
	var w:=S.create_at_epoch(id,at*96)
	if not ck(w!=null and C.air_temperature(w)<-1,"real subzero region"):quit(1);return
	var uid:="";var body:Dictionary={}
	for r in w.Entities.Basins.rows(w):
		if r.environment.water_medium!="fresh" or r.environment.basin_cells.size()<60:continue
		for k in r.environment.basin_cells:
			var p:=w.pos(w.water_cells[k])
			if w.Entities.water_depth(w,p)<2:continue
			uid=w.spawn("POLIWAG",p,"MALE",false,[],true)
			if uid!="":body=r;break
		if uid!="":break
	if not ck(uid!="","real aquatic resident spawned in freshwater"):quit(1);return
	var a:Dictionary=w.animals[uid];var origin:=w.pos(a.cell);var before:=connected(w,origin);var stock:int=body.stock
	var moved:=false
	for d in w.DIRS:
		var q:Vector2i=origin+d
		if not w.Entities.liquid_at(w,q):continue
		if w.Motor.queue_ground(w,a,q,"swim"):moved=true;break
	# If the original motor owns a walking/swimming job, its real goal
	# must survive ice creation without a frozen endpoint.
	var goal:=w.pos(a.rt_walk.goal) if a.has("rt_walk") else origin
	print("ICE_FIXTURE ",JSON.stringify({"uid":uid,"origin":a.cell,"goal":w.xy(goal),"job":a.get("rt_walk",{}),"moved":moved,"basin":body.id,"wet":before.size()}))
	C.freeze_hourly(w)
	var frozen:Dictionary=body.environment.get("frozen",{})
	ck(not frozen.is_empty(),"occupied basin still acquires natural ice")
	ck(moved and w.Entities.liquid_at(w,origin) and w.Entities.liquid_at(w,goal),"actual body and pending movement remain liquid")
	var remaining:=connected(w,origin);var all:=true
	for p in before:
		if w.Entities.liquid_at(w,p) and not remaining.has(p):all=false;break
	ck(all and remaining.size()<before.size(),"remaining liquid component is not severed")
	ck(int(body.stock)==stock,"ice phase retains exact water mass")
	var snap:Dictionary=w.snapshot();var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))
	ck(restored!=null and restored.animals.has(uid),"occupied frozen basin restores native identity")
	var ledger:=Macro.Ledger.new(JSON.parse_string(JSON.stringify(snap)),id)
	ledger.minute+=60;ledger.Entities.thaw(ledger);C.freeze_hourly(ledger)
	ck(ledger.Entities.liquid_at(ledger,origin),"dormant region shares protected ice rules")
	var later:=connected(ledger,origin);var ok:=true
	for p in before:
		if ledger.Entities.liquid_at(ledger,p) and not later.has(p):ok=false;break
	ck(ok,"dormant ice preserves water connectivity")
	print("ICE_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"frozen":frozen.size(),"wet_before":before.size(),"wet_after":remaining.size(),"stock":stock}))
	quit(0 if fails.is_empty() else 1)
