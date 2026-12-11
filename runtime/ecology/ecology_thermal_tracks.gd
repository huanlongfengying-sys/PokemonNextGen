extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## Thermal exposure, real movement tracks and underwater visibility.
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
static func physiology(a:Dictionary)->Dictionary:
	return Profiles.get_profile(a).thermal
static func insect(a:Dictionary)->bool:
	return float(physiology(a).ambient_weight)==1.0
static func optimum(a:Dictionary)->float:
	return float(physiology(a).optimum)
static func ambient(w,a:Dictionary)->float:
	var t:=Climate.air_temperature(w)
	if a.has("underground"): return lerpf(21.0,float(Climate.daily(w).temperature),0.20)+minf(15.0,float(w.AmbientTransport.node_amount(w,w.AmbientTransport.cave_key(w,a.underground.cave,w.pos(a.underground.cell)),"heat"))/60.0)
	var p:Vector3=w.Motor.point3(w,a)
	var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	if p.z<=16.0:t=w.Entities.Buildings.local_temperature(w,cell,t)
	var extra:=minf(15.0,float(w.AmbientTransport.amount(w,cell,"heat"))/60.0)
	if w.water_cells.has(w.key(cell)) and p.z<=0 and (Profiles.aquatic_resident(a) or p.z<0 or not w.Entities.Buildings.water_support(w,cell,w.resources)): return (lerpf(17.0,float(Climate.daily(w).temperature),0.35) if not w.Entities.frozen_at(w,cell) else 2.0)+extra
	var r:Dictionary=w.resources.get(w.resource_at(cell),{})
	if r.get("kind")=="sand": t+=4.0 if t>20 else -2.0
	if r.get("kind")=="lava" and int(r.get("stock",0))>0 and p.z<=16.0:t+=minf(45.0,float(r.stock))
	if r.get("kind")=="vent" and int(r.get("stock",0))>0 and p.z<=16.0:t+=minf(30.0,float(r.stock))
	if r.get("kind")=="spring" and int(r.environment.variant)==1 and r.stock>0 and p.z<=16.0:t=maxf(t,38.0)
	if r.get("kind") in ["mud","litter","humus"]: t=lerpf(t,20.0,0.4)
	if a.attached!="" or w.Defense.concealed(w,a): t=lerpf(t,22.0,0.45)
	return t+minf(15.0,float(w.AmbientTransport.node_amount(w,w.AmbientTransport.air_key(w,cell),"heat"))/60.0) if p.z>16.0 else t+extra
static func valid(a:Dictionary)->bool:
	if not a.has("body_temperature"): return true
	var v:Variant=a.body_temperature
	return (v is int or v is float) and is_finite(float(v)) and v>=0 and v<=55
static func tick(w,a:Dictionary)->void:
	if not w.environment_enabled or not a.alive: return
	var ideal:=optimum(a); var air:=ambient(w,a)
	var traits:=physiology(a)
	var target:=lerpf(ideal,air,float(traits.ambient_weight))
	if a.activity in ["crawl","fly","swim","lunge","race_run","race_fly"]: target+=1.0
	a.body_temperature=snappedf(clampf(lerpf(float(a.get("body_temperature",ideal)),target,float(traits.exchange)),0.0,55.0),0.001)
	var deviation:=absf(float(a.body_temperature)-ideal)
	var limit:=float(traits.tolerance)
	if deviation>limit:
		NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-0.1))
		a.stress=minf(100.0,float(a.stress)+0.1)
		if deviation>limit+7: Vitals.harm(w,a,0.1)
static func speed(a:Dictionary,profile:Dictionary={})->float:
	if not a.has("body_temperature"): return 1.0
	var thermal:Dictionary=profile.get("thermal",{}) if not profile.is_empty() else physiology(a)
	var d:=absf(float(a.body_temperature)-float(thermal.optimum))
	return clampf(1.0-maxf(0.0,d-float(thermal.speed_deadband))*0.025,0.55,1.0)
static func submerged(w,a:Dictionary)->bool:
	if not w.environment_enabled or a.get("rt_space",{}).get("action")!="water_dive": return false
	var p:Vector3=w.Motor.point3(w,a)
	var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	return p.z<=-4.0 and w.Entities.water_depth(w,cell)>=2 and w.Entities.liquid_at(w,cell)
static func track(w,a:Dictionary,r:Dictionary)->void:
	if r.get("kind") not in ["mud","sand","litter"] or a.is_egg or not a.alive or a.has("underground") or a.attached!="" or w.Profiles.airborne(a): return
	r.environment.track={"species":a.species_id,"direction":int(a.direction),"minute":w.minute}
static func track_valid(w,r:Dictionary,now:int)->bool:
	if not r.get("environment") is Dictionary: return false
	if not r.get("environment",{}).has("track"): return true
	var t:Variant=r.environment.track
	return t is Dictionary and r.kind in ["mud","sand","litter"] and w.Profiles.supports_species(t.get("species","")) and w.Combat.integral(t.get("direction")) and int(t.direction) in [2,4,6,8] and w.Combat.integral(t.get("minute")) and t.minute>=0 and t.minute<=now
static func track_lifetime(r:Dictionary)->int:
	return 180 if r.kind=="mud" else 90 if r.kind=="sand" else 60
static func track_asset(species:String)->String:
	return "envtrack_"+species.to_lower()
