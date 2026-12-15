extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const Worker=preload("res://runtime/ecology/ecology_region_worker.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("REMOTE_MIGRATION ","PASS " if ok else "FAIL ",label)
func run():
	var from:="7,5";var w:=S.create_at_epoch(from,0)
	if w==null:quit(2);return
	var s:Dictionary=w.snapshot();var uid:=preload("res://tools/qa_habitat_migration_dec09.gd").migration_founder(w,s)
	if uid=="":quit(2);return
	# Native KO and actual corpse. The fixture only changes current health
	# and hunger; no new population, meat, food, or water is injected.
	var original:Dictionary=s.duplicate(true);var a:Dictionary=s.animals[uid];a.hunger=100.0;a.thirst=10.0;a.hp=1;a.hp_residual=-0.99
	var old_deaths:int=s.totals.deaths;var old_mass:int=s.totals.get("meat_generated_g",0);var original_hash:=JSON.stringify(s).sha256_text()
	var ko:=C.advance(s,C.clock(s)+480,from)
	ck(ko.get("ok",false) and ko.snapshot.animals[uid].alive and ko.snapshot.animals[uid].hp==0 and ko.snapshot.animals[uid].get("ko_danger_since",-1)==5 and JSON.stringify(s).sha256_text()==original_hash,"real KO with five-minute start and immutable prior")
	if not ko.get("ok",false):print("KO_DIAG ",ko);quit(1);return
	var almost:=C.advance(ko.snapshot,C.clock(ko.snapshot)+5*480,from)
	ck(almost.get("ok",false) and almost.snapshot.animals[uid].alive and almost.snapshot.animals[uid].hp==0,"no death before original thirty-minute danger interval")
	if not almost.get("ok",false):quit(1);return
	var died:=C.advance(almost.snapshot,C.clock(almost.snapshot)+480,from)
	ck(died.get("ok",false) and not died.snapshot.animals[uid].alive and died.snapshot.animals[uid].death_minute==35 and died.snapshot.totals.deaths==old_deaths+1,"native KO danger expires at exact time")
	if not died.get("ok",false):print("DEATH_DIAG ",died);quit(1);return
	var corpse:Dictionary=died.snapshot.animals[uid];var meat:Dictionary=corpse.get("meat",{})
	ck(not meat.is_empty() and meat.cause=="starvation" and int(died.snapshot.totals.meat_generated_g)-old_mass==int(meat.initial_g),"death creates exactly native carcass mass")
	ck(S.restore_native(from,JSON.parse_string(JSON.stringify(died.snapshot)))!=null,"death, residue and corpse restore in native world")
	var recovery:Dictionary=original.duplicate(true);a=recovery.animals[uid];a.hp=0;a.hp_residual=0.0;a.hunger=5.0;a.thirst=5.0;a.activity="knockdown";a.ko_recover_at=30
	var rec:=C.advance(recovery,C.clock(recovery)+6*480,from)
	ck(rec.get("ok",false) and rec.snapshot.animals[uid].hp>0 and rec.snapshot.animals[uid].alive and not rec.snapshot.animals[uid].has("ko_recover_at"),"noncritical KO recovers only at native due time")
	# Same real terrain, native founder identity. Use a legal in-memory
	# pressure fixture close to a boundary, not a fabricated departure.
	s=original.duplicate(true);var ledger:=C.Ledger.new(s,from);a=s.animals[uid];var start:=Vector2i(-1,-1)
	for side in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
		for v in range(16,mini(ledger.map_width,ledger.map_height)-16,3):
			var edge:=M.edge_cell(ledger,a,side,v);var q:Vector2i=edge-side*12
			if not ledger.walkable(q) or not C.stage_site(ledger,a,q,true):continue
			var test:=C.Reach.distances(ledger,q,20,{})
			if test.has(edge) and C.stage_site(ledger,a,edge,true):start=q;break
		if start.x>=0:break
	ck(start.x>=0,"real reachable border approach fixture")
	if start.x<0:quit(1);return
	a.cell=ledger.xy(start);a.erase("rt_position");a.hunger=85.0;a.thirst=5.0;a.energy=90.0
	# Query-local reuse must reproduce the original exact per-edge context,
	# including projection and second-order neighbouring bodies.
	var all_rows:=C.Space.sweep_context(ledger,a)
	var prepared:=C.Space.prepare_local_context(all_rows)
	var old_us:=0;var new_us:=0
	var parity:=true;var edges:=0
	for q in C.Reach.distances(ledger,start,8,{}):
		var fp:=Vector3(q.x*32.0,q.y*32.0,0.0)
		for dir in ledger.DIRS:
			var tp:=fp+Vector3(dir.x*32.0,dir.y*32.0,0.0)
			var base_context:=C.Space.sweep_context(ledger,a,fp,tp)
			var tick:=Time.get_ticks_usec()
			var reused:=C.Space.local_context(a,fp,tp,all_rows)
			old_us+=Time.get_ticks_usec()-tick
			tick=Time.get_ticks_usec()
			var indexed:=C.Space.local_context(a,fp,tp,all_rows,prepared)
			new_us+=Time.get_ticks_usec()-tick
			parity=parity and indexed==reused
			parity=parity and base_context==reused
			if edges%11==0:parity=parity and C.Space.permits(ledger,a,fp,tp)==C.Space.permits(ledger,a,fp,tp,reused)
			edges+=1
	ck(parity and edges>0,"unchanged-body migration sweep exact across "+str(edges)+" edges")
	print("SWEEP_PREPARED ",edges," reference_us=",old_us," prepared_us=",new_us)
	var identity:int=a.personal_id;var old_energy:float=a.energy;var old_steps:int=s.totals.steps
	var frozen:=JSON.stringify(s).sha256_text();ck(not C.migrate(s,ledger,a,1) and JSON.stringify(s).sha256_text()==frozen,"insufficient time cannot start movement")
	ledger.minute=10;s.minute=10
	var began:=C.migrate(s,ledger,a,10)
	ck(began and a.has("region_journey") and not M.ready(ledger,a) and ledger.distance(start,ledger.pos(a.cell))<=5 and a.energy<old_energy,"bounded first leg, no instant boundary arrival")
	if not began:print("MIGRATE_DIAG ",a.cell);quit(1);return
	var target:String=a.region_journey.to
	for i in range(8):
		if M.ready(ledger,a):break
		# Separate elapsed movement intervals in this isolated geometry fixture.
		ledger.minute+=10;s.minute=ledger.minute
		C.migrate(s,ledger,a,10)
	ck(M.ready(ledger,a) and int(s.totals.steps)>old_steps and a.personal_id==identity,"coarse journey reaches native exact departure edge")
	if not M.ready(ledger,a):print("NOT_READY ",a.region_journey," ",a.cell);quit(1);return
	var destination:=S.create_at_epoch(target,C.clock(s))
	if destination==null:quit(2);return
	var known:Dictionary={}
	for id in s.animals:known[id]=true
	for id in destination.animals:known[id]=true
	var native:=S.restore_native(from,JSON.parse_string(JSON.stringify(s)),known)
	ck(native!=null and M.ready(native,native.animals[uid]),"native restore recognizes same legal departure")
	if native==null:quit(1);return
	var worker:=Worker.new();var t:=Time.get_ticks_usec();var result:Dictionary={}
	if not worker.start({"kind":"remote_transfer","from":from,"id":target,"uid":uid,"source_prior":S.encode(s),"prior":S.encode(destination.snapshot()),"epoch":0,"dest_epoch":C.clock(s),"goal":C.clock(s),"known":known}):quit(2);return
	while result.is_empty() and Time.get_ticks_usec()-t<90000000:
		result=worker.poll();await process_frame;OS.delay_msec(4)
	worker.shutdown()
	ck(result.get("ok",false) and result.get("accepted",false),"real background transfer accepts cohort departure")
	if result.get("accepted",false):
		var sa:Dictionary=S.decode(result.source.snapshot);var sb:Dictionary=S.decode(result.destination.snapshot)
		ck(not sa.animals.has(uid) and sb.animals.has(uid) and sb.animals[uid].personal_id==identity and sa.regional_history.has(uid),"one living owner, same identity and migration history")
		var before:Dictionary=JSON.parse_string(JSON.stringify(s.animals[uid]))
		var after:Dictionary=sb.animals[uid]
		var stable_fields:=["uid","personal_id","species_id","iv","ev","nature","stat_nature","birth_aptitude","birth_acclimation","size_value","alive","hp","hp_residual","custody","trainer_id","held_item","relationships","digestive_residue"]
		var changed_fields:Array=[]
		for field in stable_fields:
			if before.has(field)!=after.has(field) or before.get(field)!=after.get(field):changed_fields.append(field)
		ck(changed_fields.is_empty(),"cross-region unchanged identity/genetics/ownership/vitality "+str(changed_fields))
		ck(sa.regional_history[uid].actor==before,"source history retains exact canonical departure actor")
		ck(after.memories.any(func(e):return e.kind=="regional_transfer_in" and e.data.from==from and e.data.to==target),"destination records actual journey memory")
		ck(S.identity_directory({from:sa,target:sb}).get("ok",false) and S.restore_native(from,sa,known)!=null and S.restore_native(target,sb,known)!=null,"joint ownership and native restoration")
	else:print("TRANSFER_DIAG ",result.get("reason",result.get("error","unknown")))
	print("REMOTE_MIGRATION_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"target":target,"steps":int(s.totals.steps)-old_steps,"corpse_g":meat.get("initial_g",0),"transfer_ms":float(Time.get_ticks_usec()-t)/1000.0}))
	quit(0 if failures.is_empty() else 1)
