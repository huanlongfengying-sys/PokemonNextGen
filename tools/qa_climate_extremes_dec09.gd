extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const C=preload("res://runtime/ecology/ecology_climate.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
	checks+=1
	print("EXTREMES ","PASS " if ok else "FAIL ",label)
	if not ok:fails.append(label)
	return ok
func cold_site()->Dictionary:
	for y in range(-4,3):
		for x in range(-5,12):
			var id:=A.key(Vector2i(x,y));var spec:=A.tile(id)
			if spec.elevation<0.58:continue
			for day in range(75,106):
				var row:=C.day_data(spec,int(spec.seed),day)
				if row.weather in ["snow","blizzard"] and row.temperature<=-3.0:return {"id":id,"day":day}
	return {}
func run():
	var id:="8,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var clear:=-1
	for d in range(80):
		if C.daily(w,d*1440).weather=="clear":clear=d;break
	w.minute=clear*1440+720
	w.AmbientTransport.storm(w)
	ck(w.ambient_energy.is_empty() and int(w.totals.get("ambient_charge_input",0))==0,"clear day cannot generate storm charge")
	w.minute=C.storm_minute(w)
	w.AmbientTransport.storm(w)
	var charge:int=w.totals.get("ambient_charge_input",0)
	ck(C.daily(w).weather=="storm" and charge>0 and not w.ambient_energy.is_empty(),"real storm injects finite existing charge")
	w.AmbientTransport.storm(w)
	ck(int(w.totals.ambient_charge_input)==charge,"same storm pulse cannot be duplicated")
	ck(w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves),"actual charge conservation")
	var site:=cold_site()
	if not ck(not site.is_empty(),"actual atlas contains naturally scheduled cold precipitation"):quit(1);return
	id=site.id;var at:int=site.day*1440
	w=S.create_at_epoch(id,at*96)
	if not ck(w!=null and C.daily(w).weather in ["snow","blizzard"] and C.air_temperature(w)<0,"native winter map with subzero weather"):quit(1);return
	var key:String=w.soil.keys()[0]
	var soil:Dictionary=w.soil[key];soil.moisture=100
	var liquid_before:int=w.totals.get("soil_rain",0)
	w.Entities.soil_hourly_one(w,key)
	var pack:int=soil.get("snowpack",0)
	ck(pack>0 and int(w.totals.soil_snow)==pack and soil.moisture==100 and int(w.totals.get("soil_rain",0))==liquid_before,"snow stores water without instant liquid creation")
	var before:Dictionary=w.snapshot()
	var re:=S.restore_native(id,JSON.parse_string(JSON.stringify(before)))
	ck(re!=null and re.soil[key].get("snowpack",0)==pack,"snowpack persists in canonical native save")
	var forged:Dictionary=before.duplicate(true);forged.soil[key].snowpack+=1
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(forged)))==null,"unbacked snow mass rejected")
	var warm:int=at+1440
	while warm<at+30*1440 and C.air_temperature(w,warm+720)<=0:warm+=1440
	w.minute=warm+720;soil.moisture=10
	w.Entities.soil_hourly_one(w,key)
	var melted:int=w.totals.get("soil_snow_melt",0)
	ck(melted>0 and int(soil.get("snowpack",0))+melted==pack and w.Entities.snow_valid(w,w.soil,w.totals),"snow melt conserves stored water")
	# Real natural hourly ice, no skill-forged frozen cells. Use a second
	# native instance so the thermal clock is never rewound.
	w=S.create_at_epoch(id,at*96)
	var ice:=0;var dry_ok:=true;var water_before:=0
	for r in w.Entities.Basins.rows(w):water_before+=int(r.stock)
	for i in range(8):
		w.minute=at+i*60
		w.Entities.thaw(w);C.freeze_hourly(w)
	for r in w.Entities.Basins.rows(w):
		for k in r.environment.get("frozen",{}):
			var p:=w.pos(w.water_cells[k]);ice+=1
			dry_ok=dry_ok and w.Entities.water_depth(w,p)==1 and not w.Entities.liquid_at(w,p) and r.environment.water_medium=="fresh"
	var water_after:=0
	for r in w.Entities.Basins.rows(w):water_after+=int(r.stock)
	ck(ice>0 and dry_ok and water_before==water_after,"real frozen shore cells retain water mass and are not liquid")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"frozen basin native restore")
	# Compare the exact same cold-exposed real body, one native step
	# against the corresponding coarse step. No artificial HP refill.
	var actor:Dictionary={}
	for a in w.animals.values():
		var t:Dictionary=w.Profiles.get_profile(a).thermal
		if not a.is_egg and a.alive and not a.has("underground") and a.attached=="" and float(t.ambient_weight)>=0.8 and float(t.optimum)>20 and w.Entities.water_depth(w,w.pos(a.cell))==0:
			actor=a;break
	if ck(not actor.is_empty(),"real cold-sensitive exposed founder"):
		actor.body_temperature=0.5;actor.activity="rest"
		var coarse:Dictionary=actor.duplicate(true);var start:float=w.Vitals.percent(actor)
		w.Entities.Thermal.tick(w,actor)
		var damage:=C.coarse_thermal(w,coarse,1)
		w.Vitals.harm(w,coarse,damage)
		ck(w.Vitals.percent(actor)<start and is_equal_approx(w.Vitals.percent(actor),w.Vitals.percent(coarse)),"near and far thermal damage identical for exposed interval")
		var hp:float=w.Vitals.percent(coarse);w.Vitals.recover(w,coarse)
		ck(is_equal_approx(w.Vitals.percent(coarse),hp),"severe thermal exposure cannot be healed by free rest")
	print("EXTREMES_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"region":id,"day":site.day,"snowpack":pack,"melted":melted,"ice":ice,"charge":charge}))
	quit(0 if fails.is_empty() else 1)
