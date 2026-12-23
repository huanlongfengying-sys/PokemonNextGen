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
	# Authoritative resolved carrier, not a species or fixed move list.
	# A compound cast supplies only its damaging leaf, never the aggregate.
	var impact:Dictionary={}
	if spar and ratio>=0.24 and not context.has("world_field"):
		impact=context.get("program",{})
		if impact.is_empty():impact=w.Realtime.Program.native_recipe(w,str(context.get("move","")))
		elif context.has("rt"):impact=w.Realtime.Program.AbilityEffects.impact_recipe(w,impact,context.rt)
	var contact:bool=impact.get("carrier","") in ["body_contact","part_contact"]
	var bite:bool=spar and contact and context.get("move","")=="BUGBITE" and ratio>=0.25
	var abrasion:bool=spar and contact and ratio>=0.24
	if trauma or bite or abrasion:
		var injury:=maxf(1.0,ratio*45.0) if trauma else clampf(ratio*(8.0 if bite else 4.0),1.0,5.0)
		a.wound=snappedf(minf(100,float(a.get("wound",0))+injury),0.001)
		a.bleeding=snappedf(minf(float(a.wound),float(a.get("bleeding",0))+injury*0.35),0.001)
		w.totals.wounds_received=int(w.totals.get("wounds_received",0))+1
		if spar: w.totals.spar_wounds=int(w.totals.get("spar_wounds",0))+1
		w.event("wound_received",a.uid,{"damage":damage,"wound":a.wound,"bleeding":a.bleeding})
# Both natural clotting and active treatment publish this same transition.
static func stop_bleeding(w,a:Dictionary)->bool:
	if float(a.get("bleeding",0))<=0.0:return false
	a.bleeding=0.0
	w.totals.bleeding_stopped=int(w.totals.get("bleeding_stopped",0))+1
	w.event("bleeding_stopped",a.uid)
	return true
# Native first aid for the human body. A caregiver pays an existing
# dressing and five units of carried clean water; the empty flask returns.
# This is bounded game-world nursing, not a free revive or a second HP
# ledger. The original KO/danger clock remains authoritative.
static func care(w,helper:Dictionary,patient:Dictionary)->bool:
	if w.biology_pending() or helper.get("species_id")!="HUMAN" or patient.get("species_id")!="HUMAN" or not helper.get("alive",false) or not patient.get("alive",false) or helper.hp<=0 or helper.energy<2 or helper.is_egg or patient.is_egg:return false
	if not is_same(w.animals.get(helper.uid,{}),helper) or not is_same(w.animals.get(patient.uid,{}),patient):return false
	if w.Trainer.contained(helper) or w.Trainer.contained(patient) or w.duel_of(helper.uid)!="" or w.duel_of(patient.uid)!="":return false
	if helper.has("underground") or patient.has("underground") or helper.has("rt_walk") or helper.has("rt_space") or helper.has("rt_air") or patient.has("rt_walk") or patient.has("rt_space") or patient.has("rt_air"):return false
	if w.distance(w.pos(helper.cell),w.pos(patient.cell))>1:return false
	if helper.uid!=patient.uid and not w.Trainer.physical_contact(w,w.pos(helper.cell),patient,1):return false
	if w.Entities.Buildings.deck_supported(w,helper)!=w.Entities.Buildings.deck_supported(w,patient):return false
	if patient.cleanliness>=85 and float(patient.get("infection_load",0))<10.0 and float(patient.get("bleeding",0))<=0 and float(patient.get("wound",0))<=0:return false
	var owner:String=w.HumanNPC.owner(helper)
	var bag=w.Trainer.bag(w,owner)
	if bag==null or not bag.exchange({"ECO_DRESSING":1,"ECO_CANTEEN_FULL":1},{"ECO_CANTEEN":1}):return false
	w.trainers[owner].bag=bag.snapshot()
	w.Profiles.Size.pay_energy(helper,maxf(0.0,float(helper.energy)-2.0))
	var before:float=float(patient.get("infection_load",0.0))
	patient.cleanliness=minf(100.0,float(patient.cleanliness)+40.0)
	patient.infection_load=maxf(0.0,before-8.0)
	stop_bleeding(w,patient)
	if patient.hp>0:Vitals.change(patient,12.0)
	if helper.uid!=patient.uid:helper.activity="observe";helper.target=""
	w.event("human_paid_care",patient.uid,{"helper":helper.uid,"owner":owner,"infection_before":before,"infection_after":patient.infection_load,"dressing":1,"water":5,"energy":2})
	return true
# Shared voluntary preventive care for NPC and direct player controller.
# The five-minute decision owner admits at most one action each turn.
# A mobile severely ill person can seek the known local public clinic.
# This is a destination query only, not remote treatment or rescue.
static func clinic_site(w,a:Dictionary)->Dictionary:
	if not a.alive or a.hp<=0 or float(a.get("infection_load",0))<50.0 or a.has("underground"):return {}
	var here:Vector2i=w.pos(a.cell);var best:Dictionary={};var distance:=25
	for room in w.totals.get("kanto_urban_v1",[]):
		if room.use!="\u533b\u7597":continue
		var rect:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3])).grow(-1)
		if rect.has_point(here):return {}
		var door:Vector2i=w.pos(room.door);var d:int=w.distance(here,door)
		if d>=distance:continue
		var inward:Vector2i=w.pos(room.entry)-w.pos(room.front)
		var goal:=door+inward*2
		if not rect.has_point(goal) or not w.walkable(goal):continue
		distance=d;best={"room":room,"door":door,"goal":goal}
	return best

static func self_care(w,a:Dictionary)->bool:
	if a.get("species_id","")!="HUMAN" or not a.alive or a.hp<=0 or w.biology_pending() or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.duel_of(a.uid)!="":return false
	if float(a.get("infection_load",0))>=10.0 or float(a.get("bleeding",0))>0:
		if care(w,a,a):return true
	if a.cleanliness<=55 or int(a.groom_minutes)>0:return w.Needs.groom(w,a)
	return false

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
		var remaining:=snappedf(maxf(0,bleed-(1.0 if resting else 0.35)),0.001)
		if remaining==0:stop_bleeding(w,a)
		else:a.bleeding=remaining
	if old>0 and resting and nourished and float(a.get("bleeding",0))==0 and not infected(a):
		a.wound=snappedf(maxf(0,old-0.5),0.001)
		if a.wound==0:
			w.totals.wounds_healed=int(w.totals.get("wounds_healed",0))+1
			w.event("wound_healed",a.uid)
	a.impact_pain=snappedf(maxf(0,float(a.get("impact_pain",0))-(1.5 if resting else 0.65)),0.001)
static func needs_rest(a:Dictionary)->bool:
	return infected(a) or pain(a)>=45 or float(a.get("bleeding",0))>=4 or float(a.get("wound",0))>=20
