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
	ck(S.restore_native(from,S.decode(S.encode(a.snapshot())),{})!=null,"untouched source region generation restores")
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
	ck(S.restore_native(from,S.decode(S.encode(before_a)),known)!=null,"source independently reloads before worker")
	ck(S.restore_native(to,S.decode(S.encode(before_b)),known)!=null,"destination independently reloads before worker")
	var worker:=Worker.new();var t:=Time.get_ticks_usec()
	var job:Dictionary={"kind":"remote_transfer","from":from,"id":to,"uid":wave[0],"source_prior":S.encode(before_a),"prior":S.encode(before_b),"epoch":0,"goal":0,"known":known}
	if not worker.start(job):quit(2);return
	var result:Dictionary={}
	while result.is_empty() and Time.get_ticks_usec()-t<120000000:
		result=worker.poll();await process_frame;OS.delay_msec(4)
	worker.shutdown()
	ck(result.get("ok",false) and result.get("accepted",false),"production worker commits native migration transaction")
	if not result.get("accepted",false):print("WAVE_ERROR ",result);quit(1);return
	ck(S.transfer_lagging(from,to,0,S.REMOTE_BATCH_STEPS+1,true)==from,"lagging source is advanced separately")
	ck(S.transfer_lagging(from,to,S.REMOTE_BATCH_STEPS+1,0,true)==to,"lagging destination is advanced separately")
	ck(S.transfer_lagging(from,to,S.REMOTE_BATCH_STEPS,0,true)=="" and S.transfer_lagging(from,to,S.REMOTE_BATCH_STEPS+1,0,false)=="","bounded or unborn destinations are not deferred")
	var oversized:=job.duplicate(true);oversized.goal=S.REMOTE_BATCH_STEPS+1
	var rejector:=Worker.new();var reject_start:=Time.get_ticks_usec();var rejected:Dictionary={}
	if rejector.start(oversized):
		while rejected.is_empty() and Time.get_ticks_usec()-reject_start<120000000:
			rejected=rejector.poll();await process_frame;OS.delay_msec(4)
	rejector.shutdown()
	ck(rejected.get("error","")=="transfer_catchup_range" and not rejected.has("source") and not rejected.has("destination"),"oversized native worker transfer rejects without publication")
	var moved:Array=result.get("uids",[])
	ck(moved.size()==3 and wave.all(func(uid):return uid in moved),"all three eligible migrants share one two-region transaction")
	var sa:Dictionary=S.decode(result.source.snapshot);var sb:Dictionary=S.decode(result.destination.snapshot)
	ck(wave.all(func(uid):return not sa.animals.has(uid) and sb.animals.has(uid) and sb.animals[uid].personal_id==origins[uid]),"single owner and immutable individual identity for every migrant")
	ck(wave.all(func(uid):return sa.regional_history.has(uid) and sb.animals[uid].get("regional_arrival",{}).get("from","")==from),"native source history and destination receipt for every migrant")
	var positions:Dictionary={}
	for uid in wave:positions[str(sb.animals[uid].cell)]=true
	ck(positions.size()==3,"all arrivals have distinct legal physical locations")
	ck(S.identity_directory({from:sa,to:sb}).get("ok",false),"joint native identity directory and residue conservation")
	ck(S.restore_native(from,sa,known)!=null and S.restore_native(to,sb,known)!=null,"both native regions validate after batch")
	ck(a.animals.size()==before_a.animals.size() and b.animals.size()==before_b.animals.size(),"original models remain untouched until publication")
	print("MIGRATION_WAVE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"moved":moved.size(),"wall_ms":(Time.get_ticks_usec()-t)/1000.0}))
	quit(0 if failures.is_empty() else 1)
