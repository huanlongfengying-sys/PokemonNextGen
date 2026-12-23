extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const C=preload("res://runtime/ecology/ecology_climate.gd")
const Transfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:fails.append(label)
	print("SEASONAL_MIGRATION ","PASS " if ok else "FAIL ",label)
	return ok
func run():
	var source:="";var target:="";var direction:=Vector2i.ZERO
	for y in range(-5,3):
		for x in range(-5,10):
			var id:=A.key(Vector2i(x,y));var r:=A.tile(id,A.SEED,true,true,true)
			var cold:Dictionary=C.day_data(r,int(r.seed),90)
			if id==A.ANCHOR or float(cold.temperature)>=16.4 or r.biome=="ocean":continue
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var to:=A.neighbor(id,d)
				if to==A.ANCHOR or to=="":continue
				var spec:=A.tile(to,A.SEED,true,true,true);var mild:=C.day_data(spec,int(spec.seed),90)
				if spec.biome=="ocean" or float(mild.temperature)-float(cold.temperature)<1.0:continue
				source=id;target=to;direction=d;break
			if source!="":break
		if source!="":break
	if not ck(source!="","actual adjacent atlas region with colder seasonal climate"):quit(1);return
	var spec:=A.tile(source,A.SEED,true,true,true);var at:int=90*1440+int(C.day_data(spec,int(spec.seed),90).dawn)+15
	var w:=S.create_at_epoch(source,at*96)
	if not ck(w!=null,"real native winter region"):quit(1);return
	print("SEASONAL_FIXTURE ",source," -> ",target," biome ",spec.biome)
	var uid:="";var blockers:Dictionary=w.ground_blockers("")
	for ratio in [0.5,0.25,0.75,0.15,0.85]:
		# Atlas.boundary_entry is an arrival edge, hence negative direction.
		var edge:=A.boundary_entry(w,-direction,ratio)
		if edge.x<0:continue
		for n in range(4,12):
			var q:Vector2i=edge-direction*n
			if not w.walkable(q) or blockers.has(w.key(q)) or not w.SpatialMotion.player_clear(w,q,q):continue
			uid=w.spawn("BUTTERFREE",q,"MALE",false,[],true)
			if uid!="":break
		if uid!="":break
	if not ck(uid!="","actual legal cold-sensitive body near border"):quit(1);return
	var a:Dictionary=w.animals[uid];a.hunger=15.0;a.thirst=15.0;a.energy=95.0;a.activity="rest"
	ck(M.seasonal_due(w,a) and M.climate_advantage(w,a,target)>=1.0,"winter triggers migration without food shortage")
	var prev:int=w.minute;w.minute=450
	ck(not M.seasonal_due(w,a),"same animal has no seasonal journey trigger in spring")
	w.minute=prev
	var old:=w.pos(a.cell);var snap:=w.snapshot();var l:=Macro.Ledger.new(snap,source)
	var paid:=0
	for i in range(12):
		l.minute=int(snap.minute)
		var rec:Dictionary=snap.animals[uid]
		if M.ready(l,rec):break
		if Macro.migrate(snap,l,rec,40):paid+=l.last_supply_minutes
		snap.minute+=40
	var rec:Dictionary=snap.animals[uid]
	l.minute=snap.minute
	print("SEASONAL_DIAG ",JSON.stringify({"from":source,"expected":target,"journey":rec.get("region_journey",{}),"old":[old.x,old.y],"now":rec.cell,"paid":paid,"warmth":M.climate_advantage(l,rec,rec.get("region_journey",{}).get("to",""))}))
	ck(rec.has("region_journey") and M.climate_advantage(l,rec,rec.region_journey.to)>=1.0 and w.pos(rec.cell)!=old and paid>0,"remote seasonal migration selects warmer neighbor and pays real movement")
	ck(M.ready(l,rec),"arrives at physical border under canonical migration contract")
	if "--expired-arrival" in OS.get_cmdline_user_args():
		# Arrived migrant remains ready while destination synchronizes past deadline.
		snap.minute=int(rec.region_journey.until)+5;l.minute=snap.minute
		ck(M.ready(l,rec),"completed journey retains transfer readiness after travel deadline")
	snap.rng_state=str(l.rng.state)
	var restored:=S.restore_native(source,JSON.parse_string(JSON.stringify(snap)))
	if not ck(restored!=null,"seasonal journey preserves canonical identity and restore"):quit(1);return
	if not rec.has("region_journey"):quit(1);return
	var dest_id:String=rec.region_journey.to
	var dest:=S.create_at_epoch(dest_id,S.clock(restored))
	if not ck(dest!=null,"real adjacent region generated at same world clock"):quit(1);return
	var tx:=Transfer.prepare(restored,dest,source,dest_id,"wild",uid,Vector2i(-1,-1),Vector2i(-1,-1))
	print("SEASONAL_TRANSFER ",tx.get("ok",false)," ",tx.get("reason",""))
	if not ck(tx.get("ok",false),"real regional transfer admits seasonal migrant"):quit(1);return
	ck(not tx.source.animals.has(uid) and tx.destination.animals.has(uid) and tx.destination.animals[uid].personal_id==a.personal_id,"single ownership and personal identity after migration")
	var ss:Dictionary=JSON.parse_string(JSON.stringify(tx.source.snapshot()))
	var ds:Dictionary=JSON.parse_string(JSON.stringify(tx.destination.snapshot()))
	var directory:=S.identity_directory({source:ss,dest_id:ds})
	ck(directory.get("ok",false) and directory.owners.get(uid,"")==dest_id and S.restore_native(source,ss,directory.known)!=null and S.restore_native(dest_id,ds,directory.known)!=null,"production global identity directory and both native states validate after transfer")
	print("SEASONAL_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
	quit(0 if fails.is_empty() else 1)
