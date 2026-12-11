extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const C=preload("res://runtime/ecology/ecology_climate.gd")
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
			var id:=A.key(Vector2i(x,y));var r:=A.tile(id)
			if id==A.ANCHOR or float(r.temperature)-5.0>=16.4:continue
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var to:=A.neighbor(id,d)
				if to==A.ANCHOR or to=="" or float(A.tile(to).temperature)-float(r.temperature)<1.0:continue
				source=id;target=to;direction=d;break
			if source!="":break
		if source!="":break
	if not ck(source!="","actual adjacent atlas region with colder seasonal climate"):quit(1);return
	var at:=90*1440+450
	var w:=S.create_at_epoch(source,at*96)
	if not ck(w!=null,"real native winter region"):quit(1);return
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
	snap.rng_state=str(l.rng.state)
	ck(S.restore_native(source,JSON.parse_string(JSON.stringify(snap)))!=null,"seasonal journey preserves canonical identity and restore")
	print("SEASONAL_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
	quit(0 if fails.is_empty() else 1)
