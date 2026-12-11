extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
## Normalized needs. Celsius body temperature is owned by Thermal, not the 0–100 needs.
## Waste and environmental infection own their actual material and injury state. Mood/safety are derived.
const NEEDS: Array[String]=["hunger","thirst","energy","reserve","entertainment","social","sleep_pressure","cleanliness","stress"]
## Explicit capability boundary: these are dependencies, not inactive fake bars.
const PENDING_MECHANISMS:Dictionary={"fear":"actual_threat_detection","curiosity":"exploration_and_discovery","boredom":"activity_variety_and_satiation","interests":"activity_preferences","lifespan":"species_lifecycle_calibration","hostility":"conflict_and_social_memory","group_identity":"group_membership","mate_identity":"consensual_species_breeding_behavior"}
const PERSONALITY:Dictionary={"LONELY":-0.25,"BASHFUL":-0.18,"QUIET":-0.20,"TIMID":-0.15,"JOLLY":0.20,"HASTY":0.12,"NAIVE":0.12,"GENTLE":0.10}

static func defaults(a:Dictionary)->void:
	if not a.has("sleep_pressure"): a.sleep_pressure=10.0
	if not a.has("cleanliness"): a.cleanliness=90.0
	if not a.has("stress"): a.stress=0.0
	if not a.has("groom_minutes"): a.groom_minutes=0

static func validate(a:Dictionary)->bool:
	for k in NEEDS:
		var v:Variant=a.get(k)
		if not (v is int or v is float) or not is_finite(float(v)) or v<0 or v>100: return false
	var g:Variant=a.get("groom_minutes")
	return (g is int or g is float) and g==floor(float(g)) and g>=0 and g<=10

static func mobile(a:Dictionary)->bool:
	return Profiles.mobile(a)

static func sociability(a:Dictionary)->float:
	# A game-design preference, not an official effect of Pokemon natures.
	return clampf(0.5+float(PERSONALITY.get(a.nature,0.0)),0.0,1.0)

static func safety(a:Dictionary)->float:
	# Real shelter and health, no fabricated threat system.
	var defense:Dictionary=a.get("defense",{})
	var threat_penalty:=0.0 if defense.is_empty() else 8.0 if defense.get("phase")=="hidden" else 24.0
	return clampf(65.0+(20.0 if a.attached!="" or a.has("underground") else 0.0)-maxf(0.0,60.0-Vitals.percent(a))*0.8-Injury.pain(a)*0.15-threat_penalty,0,100)

static func mood(a:Dictionary)->float:
	var biological:float=(100.0-float(a.hunger)+100.0-float(a.thirst)+float(a.energy)+float(Vitals.percent(a))+float(a.cleanliness))/5.0
	if a.is_egg: return biological
	if Profiles.stage(a,"pupa"): return clampf(float(Vitals.percent(a))*0.40+float(a.reserve)*0.35+safety(a)*0.25-float(a.stress)*0.25,0,100)
	return clampf(biological*0.55+float(a.entertainment)*0.15+float(a.social)*0.10+safety(a)*0.20-float(a.stress)*0.25,0,100)

static func before_action(a:Dictionary,factor:float=1.0)->void:
	if not Profiles.biological_mobile(a): return
	if a.activity=="sleep": a.sleep_pressure=maxf(0,float(a.sleep_pressure)-1.6)
	else: a.sleep_pressure=minf(100,float(a.sleep_pressure)+0.16*factor)
	# Physical activity soiling is modest; rain/water bathing await the water system.
	a.cleanliness=maxf(0,float(a.cleanliness)-(0.20 if a.activity in ["crawl","fly","play_crawl","play_flight","seek_play"] else 0.06)*factor)
	var distress:bool=a.hunger>=75 or a.thirst>=75 or Vitals.percent(a)<60 or a.sleep_pressure>=85
	a.stress=clampf(float(a.stress)+(0.55 if distress else -0.25),0,100)

static func groom(w,a:Dictionary)->bool:
	if not mobile(a) or a.cleanliness>=85: a.groom_minutes=0; return false
	if a.cleanliness>55 and int(a.groom_minutes)==0: return false
	if a.hunger>=45 or a.thirst>=60 or a.energy<45 or a.sleep_pressure>=75: a.groom_minutes=0; return false
	# Grooming is a self-directed physical activity, no fictitious water use.
	a.activity="groom"; a.groom_minutes=int(a.groom_minutes)+5; a.cleanliness=minf(100,float(a.cleanliness)+12.0); NutritionSize.pay_energy(a,maxf(0,float(a.energy)-0.6))
	if a.groom_minutes>=15 or a.cleanliness>=85:
		w.event("groom_completed",a.uid,{"minutes":a.groom_minutes,"cleanliness":a.cleanliness}); a.groom_minutes=0
	return true

static func normalize(a:Dictionary)->void:
	for k in NEEDS: a[k]=snappedf(float(a[k]),0.001)
