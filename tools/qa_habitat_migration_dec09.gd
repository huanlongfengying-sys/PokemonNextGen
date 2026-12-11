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
	var s:Dictionary=w.snapshot();var uid:=""
	for a in s.animals.values():
		if a.species_id=="KANGASKHAN" and a.hp>0:uid=a.uid;break
	if uid=="":
		for a in s.animals.values():
			if not a.alive or a.is_egg or a.hp<=0 or a.has("underground") or a.attached!="" or w.Profiles.aquatic_resident(a) or not w.Profiles.mobile(a):continue
			if a.species_id in ["RATTATA","NIDORANfE","NIDORANmA","PONYTA","SANDSHREW","CUBONE"]:uid=a.uid;break
	if uid=="":print("MIGRATION_FIXTURE no eligible native founder");quit(2);return
	print("MIGRATION_FIXTURE ",s.animals[uid].species_id)
	# Same real terrain, native founder identity. Use a legal in-memory
	# pressure fixture close to a boundary, not a fabricated departure.
	var ledger:=C.Ledger.new(s,from);var a:Dictionary=s.animals[uid];var start:=Vector2i(-1,-1)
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
	var departure:Dictionary=a.region_journey.duplicate(true)
	# Restore the original actual start of the committed legal journey.
	a.cell=ledger.xy(start);a.erase("rt_position");a.energy=95.0;a.hunger=90.0;a.thirst=5.0
	departure.started=int(s.minute);departure.until=int(s.minute)+360;a.region_journey=departure
	# Natural stock case: do not force migration when actual intake solves
	# the original hunger pressure. Observe real cancellation receipts.
	var supplied:=S.restore_native(from,JSON.parse_string(JSON.stringify(s)))
	if supplied==null:quit(1);return
	S.configure_remote_habitat(supplied)
	for i in range(24):
		supplied.tick()
		if supplied.events.any(func(e):return e.uid==uid and e.kind=="regional_migration_reconsidered"):break
	var relief:Dictionary=supplied.snapshot().animals[uid]
	var canceled:bool=supplied.events.any(func(e):return e.uid==uid and e.kind=="regional_migration_reconsidered")
	var fed:bool=supplied.events.any(func(e):return e.uid==uid and e.kind=="remote_cohort_meal")
	print("MIGRATION_RELIEF ",JSON.stringify({"canceled":canceled,"fed":fed,"hunger":relief.hunger,"journey":relief.get("region_journey",{})}))
	ck(canceled and fed and not relief.has("region_journey"),"real food cancels unnecessary migration")
	supplied=null
	# Explicit shortage fixture only. Keep terrain, original identity, time,
	# geometry and travel cost. No invented food or forced migration arrival.
	for r in s.resources.values():
		# Only sources that this grazer can actually consume. Do not disturb
		# the independent aquatic resource conservation ledger or tree geometry.
		if r.kind=="grass":r.stock=0
		if r.kind=="berry":r.stock=0
		if r.get("environment",{}).get("products",{}).has("fruit"):
			r.environment.products.fruit=0
			if r.environment.has("fruit_hours"):r.environment.fruit_hours=0
		if C.Berries.is_plant(r):
			r.environment.berry_progress=0;r.environment.berry_wet_hours=0
	var native:=S.restore_native(from,JSON.parse_string(JSON.stringify(s)))
	ck(native!=null,"native committed migration state restores")
	if native==null:quit(1);return
	var O=load("res://runtime/ecology/ecology_habitat_owner.gd")
	native.set_meta("habitat_owner_enabled",true);native.set_meta("lod_motion_focus",Vector2i(-1,-1));native.set_meta("regional_migration_enabled",true)
	O.admit(native)
	ck(native.habitat_records.has(uid) and not native.animals.has(uid),"in-flight distant migrant archived, not realtime body")
	if not native.habitat_records.has(uid):quit(1);return
	# Genuine pressure at each interval; retain original native cancellation
	# when food meets the shortage. No endpoint or movement receipt injected.
	for i in range(24):
		if native.animals.has(uid):break
		native.tick()
	var after:Dictionary=native.snapshot()
	var moved:bool=after.animals[uid].cell!=ledger.xy(start)
	print("MIGRATION_SHORTAGE ",JSON.stringify({"hunger":after.animals[uid].hunger,"journey":after.animals[uid].get("region_journey",{}),"cell":after.animals[uid].cell,"events":native.events.filter(func(e):return e.uid==uid).slice(-12)}))
	var travelled:bool=native.events.any(func(e):return e.uid==uid and e.kind=="remote_migration_progress")
	ck(moved and travelled,"actual paid habitat migration advances from origin")
	ck(native.animals.has(uid) and M.ready(native,native.animals[uid]),"only actual native departure materializes migrant")
	ck(after.animals[uid].personal_id==identity and S.restore_native(from,JSON.parse_string(JSON.stringify(after)))!=null,"migration identity and canonical restore")
	print("HABITAT_MIGRATION_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"target":target,"cell":after.animals[uid].cell,"active":native.animals.has(uid)}))
	quit(0 if failures.is_empty() else 1)
