extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Persistent consequence of an authoritative hit, never an animation.
## Pain is derived from tissue damage and transient impact; all harm uses HP.
const FIELDS=["impact_pain","wound","bleeding","infection_load"]
const INFECTION_THRESHOLD:=20.0
static func valid(a:Dictionary)->bool:
	for field in FIELDS:
		var value:Variant=a.get(field,0.0)
		if not (value is int or value is float) or not is_finite(float(value)) or value<0 or value>100: return false
	if float(a.get("bleeding",0))>float(a.get("wound",0)): return false
	return true
static func pain(a:Dictionary)->float:
	return clampf(float(a.get("impact_pain",0))+float(a.get("wound",0))*0.6+maxf(0,float(a.get("infection_load",0))-INFECTION_THRESHOLD)*0.4,0,100)
static func infected(a:Dictionary)->bool:
	return float(a.get("infection_load",0))>=INFECTION_THRESHOLD
static func receive(w,a:Dictionary,damage:int,context:Dictionary)->void:
	if damage<=0:return
	var ratio:float=float(damage)/maxf(1.0,float(w.individual.stats(a).HP))
	a.impact_pain=snappedf(minf(100,float(a.get("impact_pain",0))+ratio*18.0),0.001)
	# A real strong bite may bruise or scratch even during controlled play.
	# Minor sparring injuries remain bounded; explicit external trauma is
	# distinct and must come from the authoritative damage interface.
	var trauma:bool=context.get("session","")=="" and context.get("trauma",false)==true
	var spar:bool=context.get("session","")!=""
	var bite:bool=spar and context.get("move","")=="BUGBITE" and ratio>=0.25
	# A substantial real contact impact can also abrade the cuticle. This
	# rule is a local ecological design parameter, not a Pokemon type rule.
	var abrasion:bool=spar and context.get("move","")=="TACKLE" and ratio>=0.24
	if trauma or bite or abrasion:
		var injury:=maxf(1.0,ratio*45.0) if trauma else clampf(ratio*(8.0 if bite else 4.0),1.0,5.0)
		a.wound=snappedf(minf(100,float(a.get("wound",0))+injury),0.001)
		a.bleeding=snappedf(minf(float(a.wound),float(a.get("bleeding",0))+injury*0.35),0.001)
		w.totals.wounds_received=int(w.totals.get("wounds_received",0))+1
		if spar: w.totals.spar_wounds=int(w.totals.get("spar_wounds",0))+1
		w.event("wound_received",a.uid,{"damage":damage,"wound":a.wound,"bleeding":a.bleeding})
static func tick(w,a:Dictionary)->void:
	if not a.alive or a.is_egg: return
	var environmental:float=w.Waste.exposure(w,a)
	if not a.has("impact_pain") and not a.has("wound") and not a.has("infection_load") and environmental<=0.0: return
	if int(a.get("last_injury_tick",-1))>=w.minute: return
	a.last_injury_tick=w.minute
	var resting:bool=a.activity in ["rest","sleep","pupa_rest","knockdown"] or a.hp==0
	var nourished:bool=a.hunger<60 and a.thirst<60
	var old:float=float(a.get("wound",0)); var bleed:float=float(a.get("bleeding",0))
	var infection:float=float(a.get("infection_load",0))
	var was_infected:=infection>=INFECTION_THRESHOLD
	# Contamination accumulates only through a real open wound and poor
	# hygiene. Recovery depends on nutrition, cleanliness and rest.
	var exposure:float=(100.0-float(a.cleanliness))/100.0
	infection+=environmental
	if old>0 and a.cleanliness<55:
		infection+=old*exposure*0.09*(0.65 if resting else 1.0)
	if nourished and a.cleanliness>=55:
		infection-=0.40 if resting else 0.12
	a.infection_load=snappedf(clampf(infection,0,100),0.001)
	if infected(a):
		var infection_loss:=Vitals.harm(w,a,0.025+float(a.infection_load)*0.004)
		w.totals.infection_health_loss=snappedf(float(w.totals.get("infection_health_loss",0))+infection_loss,0.001)
		if not was_infected:
			w.totals.infections=int(w.totals.get("infections",0))+1
			w.event("infection_started",a.uid,{"load":a.infection_load})
	elif was_infected:
		w.totals.infections_resolved=int(w.totals.get("infections_resolved",0))+1
		w.event("infection_resolved",a.uid,{"load":a.infection_load})
	if bleed>0:
		var loss:=Vitals.harm(w,a,bleed*0.035)
		w.totals.injury_health_loss=snappedf(float(w.totals.get("injury_health_loss",0))+loss,0.001)
		a.bleeding=snappedf(maxf(0,bleed-(1.0 if resting else 0.35)),0.001)
		if a.bleeding==0:
			w.totals.bleeding_stopped=int(w.totals.get("bleeding_stopped",0))+1
			w.event("bleeding_stopped",a.uid)
	if old>0 and resting and nourished and float(a.get("bleeding",0))==0 and not infected(a):
		a.wound=snappedf(maxf(0,old-0.5),0.001)
		if a.wound==0:
			w.totals.wounds_healed=int(w.totals.get("wounds_healed",0))+1
			w.event("wound_healed",a.uid)
	a.impact_pain=snappedf(maxf(0,float(a.get("impact_pain",0))-(1.5 if resting else 0.65)),0.001)
static func needs_rest(a:Dictionary)->bool:
	return infected(a) or pain(a)>=45 or float(a.get("bleeding",0))>=4 or float(a.get("wound",0))>=20
