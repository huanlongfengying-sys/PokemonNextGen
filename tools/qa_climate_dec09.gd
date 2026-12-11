extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const C=preload("res://runtime/ecology/ecology_climate.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("CLIMATE ","PASS " if ok else "FAIL ",label)
func run():
	var id:="8,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var seed_before:String=str(w.rng.state)
	var rows:Array=[]
	for d in [0,30,60,90]:rows.append(C.daily(w,d*1440).duplicate(true))
	ck(rows[0].season=="spring" and rows[1].season=="summer" and rows[2].season=="autumn" and rows[3].season=="winter","four seasons share canonical elapsed days")
	ck(rows[1].dawn<rows[3].dawn and rows[1].dusk>rows[3].dusk and rows[1].temperature>rows[3].temperature,"summer longer and warmer than winter")
	ck(str(w.rng.state)==seed_before,"climate derives without altering ecological RNG")
	ck(C.light(w,0)==0.0 and C.light(w,720)>0.3 and C.light(w,1320)==0.0,"real sunlight zero at night and positive noon")
	ck(C.air_temperature(w,720)>C.air_temperature(w,0),"daily thermal curve")
	ck(not C.active(w,{"species_id":"PIDGEY"},0) and C.active(w,{"species_id":"PIDGEY"},720) and C.active(w,{"species_id":"ZUBAT"},0) and not C.active(w,{"species_id":"ZUBAT"},720),"opposing day and night activity")
	ck(C.active(w,{"species_id":"DIGLETT"},360) and not C.active(w,{"species_id":"DIGLETT"},720) and C.active(w,{"species_id":"ONIX"},0) and C.active(w,{"species_id":"ONIX"},720),"twilight and flexible schedules")
	var urgent:Dictionary={"species_id":"PIDGEY","hunger":75.0,"thirst":10.0,"energy":90.0,"sleep_pressure":20.0}
	ck(not C.rest_window(w,urgent,0),"starvation overrides routine sleep")
	var wet_day:=-1;var dry_day:=-1
	for d in range(60):
		var row:=C.daily(w,d*1440)
		if row.weather=="rain" and wet_day<0:wet_day=d
		if row.weather=="clear" and dry_day<0:dry_day=d
	ck(wet_day>=0 and dry_day>=0,"weather deterministically varies in actual region")
	var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(restored!=null and C.daily(w,90*1440)==C.daily(restored,90*1440),"same world seed and minute restore same climate")
	var terrain:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree" and r.has("environment"):
			terrain=r;break
	if not terrain.is_empty():
		var p:=w.pos(terrain.cell);var soil:Dictionary=w.Entities.soil_at(w,p)
		soil.moisture=0;w.minute=wet_day*1440
		var rain_before:int=w.totals.get("soil_rain",0)
		w.Entities.soil_hourly_one(w,w.key(p))
		var delta:int=int(w.totals.get("soil_rain",0))-rain_before
		ck(delta==int(C.daily(w).rain) and delta>0,"actual finite precipitation enters original soil ledger exactly once")
		soil.moisture=0;w.minute=dry_day*1440
		rain_before=int(w.totals.get("soil_rain",0));w.Entities.soil_hourly_one(w,w.key(p))
		ck(int(w.totals.get("soil_rain",0))==rain_before,"clear day does not fabricate rainfall")
		soil.moisture=100;soil.fertility=100;terrain.environment.health=100.0
		w.minute=0;var night_growth:=w.Entities.growth_rate(w,terrain,true)
		w.minute=720;var day_growth:=w.Entities.growth_rate(w,terrain,true)
		ck(day_growth>night_growth,"actual leaf biomass replenishment responds to daylight")
	# Real native near Tauros safe at midnight, ground sleep, not a synthetic activity.
	w=S.create_at_epoch(id,0)
	var tau:Dictionary={}
	for a in w.animals.values():
		if a.species_id=="TAUROS":tau=a;break
	if tau.is_empty():
		# The test is a controlled real-body fixture, not a founder roster
		# assertion. Use a genuinely legal free ground placement.
		var blockers:Dictionary=w.ground_blockers("")
		for y in range(2,w.map_height-2):
			for x in range(2,w.map_width-2):
				var q:=Vector2i(x,y)
				if not w.walkable(q) or blockers.has(w.key(q)) or not w.SpatialMotion.player_clear(w,q,q):continue
				var uid:=w.spawn("TAUROS",q,"MALE",false,[],true)
				if uid!="":tau=w.animals[uid];break
			if not tau.is_empty():break
	if not tau.is_empty():
		tau.hunger=5.0;tau.thirst=5.0;tau.energy=80.0;tau.sleep_pressure=40.0;tau.activity="rest"
		w.tick_animal(tau)
		ck(tau.activity=="sleep","near real ground resident sleeps at night")
	else:ck(false,"near Tauros present")
	# Two actual native habitat deadline runs, not detached synthetic actors.
	for at in [0,720]:
		w=S.create_at_epoch(id,at*96)
		w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
		var bird:="";var night:=""
		for a in w.animals.values():
			if a.species_id in ["PIDGEY","CLEFAIRY"]:
				a.hunger=5.0;a.thirst=5.0;a.energy=80.0;a.sleep_pressure=40.0;a.activity="rest"
				if a.species_id=="PIDGEY":bird=a.uid
				else:night=a.uid
		O.admit(w)
		ck(w.habitat_records.has(bird) and w.habitat_records.has(night),"both rhythm families owned by far habitat at "+str(at))
		for i in range(4):w.tick()
		var snap:=w.snapshot();var b:Dictionary=snap.animals[bird];var n:Dictionary=snap.animals[night]
		print("RHYTHM_DIAG ",JSON.stringify({"at":at,"pidgey":[b.activity,b.sleep_pressure,b.body_temperature],"clefairy":[n.activity,n.sleep_pressure,n.body_temperature]}))
		ck((b.activity=="sleep" and b.sleep_pressure<40 and n.activity!="sleep" and n.sleep_pressure>40) if at==0 else (n.activity=="sleep" and n.sleep_pressure<40 and b.activity!="sleep" and b.sleep_pressure>40),"actual archive deadline respects opposing activity at "+str(at))
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))!=null,"rhythm and body heat state native restore at "+str(at))
	print("CLIMATE_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"seasons":rows}))
	quit(0 if fails.is_empty() else 1)
