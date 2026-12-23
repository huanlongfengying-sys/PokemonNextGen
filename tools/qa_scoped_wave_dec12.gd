extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const Worker=preload("res://runtime/ecology/ecology_region_worker.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("MIGRATION_WAVE ","PASS " if ok else "FAIL ",label)
func run():
	var from:="8,3";var to:=S.Atlas.neighbor(from,Vector2i.RIGHT)
	var a:=S.create_at_epoch(from,0);var b:=S.create_at_epoch(to,0)
	if a==null or b==null:quit(2);return
	var wave:Array=[];var origins:Dictionary={}
	var probe:Dictionary={"uid":"__wave_probe","species_id":"RATTATA","is_egg":false,"size_value":0.5,"alive":true,"attached":""}
	for y in range(20,a.map_height-20,3):
		var p:=M.edge_cell(a,probe,Vector2i.RIGHT,y)
		if not a.SpatialMotion.landing_clear(a,probe,p):continue
		var uid:=a.spawn("RATTATA",p,"MALE",false,[],true)
		if uid=="":continue
		var actor:Dictionary=a.animals[uid]
		var journey:=M.choose(a,actor)
		if journey.get("to","")!=to or a.pos(journey.goal)!=p:continue
		actor.region_journey=journey
		if not M.ready(a,actor):continue
		wave.append(uid);origins[uid]=actor.personal_id
		if wave.size()==3:break
	ck(wave.size()==3,"three independent actual legal boundary departures")
	if wave.size()!=3:quit(1);return
	var before_a:Dictionary=a.snapshot();var before_b:Dictionary=b.snapshot()
	var known:Dictionary={}
	for w in [a,b]:
		for uid in w.animals:known[uid]=true
	var t:=Time.get_ticks_usec()
	var reference:=T.prepare(a,b,from,to,"wild",wave[0],Vector2i.ZERO,Vector2i.ZERO,known,true)
	ck(reference.get("ok",false),"original detached wave reference")
	var a_id:int=a.get_instance_id();var b_id:int=b.get_instance_id()
	var proof:=S.transfer_static_proof(b)
	var result:=T.prepare_scoped(a,b,from,to,wave[0],known,true)
	ck(result.get("ok",false) and result.get("in_place",false),"incremental live wave transaction")
	if not result.get("ok",false):print("WAVE_ERROR ",result);quit(1);return
	ck(result.get("static_delta",false),"unchanged static terrain proof accepted")
	var moved:Array=result.get("uids",[])
	ck(moved.size()==3 and wave.all(func(uid):return uid in moved),"all three eligible migrants share one two-region transaction")
	var sa:Dictionary=result.source_snapshot;var sb:Dictionary=result.destination_snapshot
	ck(wave.all(func(uid):return not sa.animals.has(uid) and sb.animals.has(uid) and sb.animals[uid].personal_id==origins[uid]),"single owner and immutable individual identity for every migrant")
	ck(wave.all(func(uid):return sa.regional_history.has(uid) and sb.animals[uid].get("regional_arrival",{}).get("from","")==from),"native source history and destination receipt for every migrant")
	var positions:Dictionary={}
	for uid in wave:positions[str(sb.animals[uid].cell)]=true
	ck(positions.size()==3,"all arrivals have distinct legal physical locations")
	ck(S.identity_directory({from:sa,to:sb}).get("ok",false),"joint native identity directory and residue conservation")
	ck(S.restore_native(from,sa,known)!=null and S.restore_native(to,sb,known)!=null,"both native regions validate after batch")
	ck(a.get_instance_id()==a_id and b.get_instance_id()==b_id,"both authoritative models preserved")
	ck(reference.get("ok",false) and sa==reference.source.snapshot() and sb==reference.destination.snapshot(),"exact whole-state equivalence to detached reference")
	var invalid:Dictionary=sb.duplicate(true)
	invalid.animals[wave[0]].hp=-1
	ck(not S.validate_transfer_delta(to,invalid,known,proof),"delta rejects invalid migrated actor")
	invalid=sb.duplicate(true)
	invalid.totals.residue_migrated_in=int(invalid.totals.get("residue_migrated_in",0))+1
	ck(not S.validate_transfer_delta(to,invalid,known,proof),"delta rejects broken residue conservation")
	invalid=sb.duplicate(true)
	var resource_id:Variant=invalid.resources.keys()[0]
	invalid.resources[resource_id].stock=-1
	ck(not S.unchanged_transfer_static(to,invalid,proof) and not S.validate_transfer_delta(to,invalid,known,proof),"changed static terrain requires full validation and rejects corruption")
	print("MIGRATION_WAVE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"moved":moved.size(),"wall_ms":(Time.get_ticks_usec()-t)/1000.0}))
	quit(0 if failures.is_empty() else 1)
