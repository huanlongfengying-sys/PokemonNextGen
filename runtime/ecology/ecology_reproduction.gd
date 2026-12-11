extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const Rules=preload("res://runtime/ecology/ecology_kanto_rules.gd")
const DAY:=1440
# [minimum clutch, maximum clutch, interval days, incubation days,
#  adult maturity days, conception probability]
const FAST_INSECTS=[6,12,1.5,0.5,1.0,0.90]
const FAST_FISH=[8,16,2.5,1.0,2.0,0.85]
const SMALL_PREY=[4,8,2.5,1.0,2.0,0.82]
const BIRDS=[3,5,4.0,1.0,3.0,0.75]
const COMMON=[2,4,5.0,2.0,3.0,0.70]
const MEDIUM_HUNTER=[2,3,8.0,2.0,5.0,0.62]
const LARGE_HUNTER=[1,2,12.0,3.0,7.0,0.52]
const RARE=[1,2,20.0,4.0,10.0,0.42]
const NONE=[0,0,30.0,4.0,10.0,0.0]
static func policy(a:Dictionary)->Array:
	var p:=Profiles.get_profile(a)
	var f:String=p.get("tribe_family","")
	if "Undiscovered" in p.get("native_egg_groups",[]):return NONE
	if f in ["caterpie","weedle"]:return FAST_INSECTS
	if f in ["magikarp"]:return FAST_FISH
	if f in ["rattata","spearow","sandshrew"]:return SMALL_PREY
	if f in ["dratini","lapras","snorlax","aerodactyl","omanyte","kabuto","chansey","kangaskhan","eevee","tauros","porygon","ditto"]:return RARE
	if p.get("body","")=="bird":return BIRDS
	if p.get("meat_diet","")=="carnivore":return LARGE_HUNTER if float(p.get("native_weight_hg",0))>=400 else MEDIUM_HUNTER
	if p.get("body","")=="aquatic":return FAST_FISH if float(p.get("native_weight_hg",0))<200 else COMMON
	return COMMON
static func incubation(a:Dictionary)->int:
	# Old eggs retain their saved clock. Only newly laid eggs opt in.
	return int(a.get("incubation_minutes",Profiles.get_profile(a).get("birth_minutes",DAY)))
static func ready_age(a:Dictionary)->int:
	return roundi(float(policy(a)[4])*DAY)
static func initialize_founder(a:Dictionary)->void:
	if not Profiles.stage(a,"adult") or a.is_egg or not a.parents.is_empty():return
	a.age=ready_age(a)
	a.stage_age=a.age
static func interval(a:Dictionary)->int:
	return roundi(float(policy(a)[2])*DAY)
## Biology alone determines reproductive readiness. Venue, mate, actual
## time and placement are the responsibility of the respective executor.
static func ready(w,a:Dictionary)->bool:
	if not Profiles.biological_mobile(a) or a.has("projection") or Injury.needs_rest(a) or not Profiles.stage(a,"adult"):return false
	var rules:=policy(a)
	if float(rules[5])<=0 or Profiles.Size.post_hatch_age(a)<roundi(float(rules[4])*DAY) or w.minute<int(a.get("breed_attempt_until",0)):return false
	if int(a.last_breed)>=0 and w.minute-int(a.last_breed)<roundi(float(rules[2])*DAY):return false
	return a.hunger<40 and a.thirst<48 and Vitals.percent(a)>=80 and a.energy>52 and a.sleep_pressure<65
static func kinship(a:Dictionary,b:Dictionary)->float:
	# Only biological pedigree, never adoption, affects genetic risk.
	if a.uid in b.parents or b.uid in a.parents:return 0.25
	for p in a.parents:
		if p in b.parents:return 0.25 if a.parents.size()==2 and b.parents.size()==2 and a.parents.all(func(id):return id in b.parents) else 0.125
	return 0.0
# Ditto's partner supplies the offspring family. The same parent owns
# the family-specific fertility and clutch investment in either order.
static func birth_parent(a:Dictionary,b:Dictionary)->Dictionary:
	if a.species_id=="DITTO" and b.species_id!="DITTO":return b
	if b.species_id=="DITTO" and a.species_id!="DITTO":return a
	if a.gender=="FEMALE" and b.gender!="FEMALE":return a
	if b.gender=="FEMALE" and a.gender!="FEMALE":return b
	return a if str(a.uid)<str(b.uid) else b
static func probability(a:Dictionary,b:Dictionary)->float:
	if a.has("projection") or b.has("projection"):return 0.0
	var parent:=birth_parent(a,b)
	var base:float=policy(parent)[5]
	if base<=0:return 0.0
	var condition:=clampf(1.0-(float(a.hunger)+float(b.hunger))*0.0025-(float(a.thirst)+float(b.thirst))*0.001,0.55,1.0)
	var fertility:=0.75+0.005*(float(a.get("birth_aptitude",{}).get("fertility",50))+float(b.get("birth_aptitude",{}).get("fertility",50)))*0.5
	return clampf(base*condition*fertility*(1.0-kinship(a,b)*0.8),0.0,0.98)
static func begin(w,a:Dictionary,b:Dictionary,child:String)->int:
	if a.uid==b.uid or not w.animals.has(a.uid) or not w.animals.has(b.uid) or not is_same(w.animals[a.uid],a) or not is_same(w.animals[b.uid],b) or not a.alive or not b.alive or a.is_egg or b.is_egg:return 0
	if not ready(w,a) or not ready(w,b):return 0
	if w.kanto_test_profile:
		# The dormant ledger need not instantiate individual battle state.
		# Use the same cached immutable source as the detailed world.
		var catalog:Dictionary=load("res://runtime/ecology/ecology_individual.gd").source_data("res://runtime/ecology/data/kanto_catalog.json")
		if child not in Rules.offspring_options(catalog,a,b):return 0
	var chance:=probability(a,b)*Climate.fertility_factor(w,a,b)
	var p:=policy({"species_id":child})
	var food_factor:=1.0
	if w.totals.get("world_geography_v3",false) and Profiles.aquatic_resident(a) and Profiles.aquatic_resident(b):
		food_factor=w.RegionalGeneration.water_reproductive_factor(w,child,w.pos(a.cell),(float(p[0])+float(p[1]))*0.5,float(p[3])+float(p[4]))
		chance*=food_factor
	var roll:float=w.rng.randf()
	for parent in [a,b]:parent.breed_attempt_until=w.minute+360
	w.event("breeding_attempt",a.uid,{"partner":b.uid,"species":child,"chance":chance,"roll":roll,"kinship":kinship(a,b),"food_factor":food_factor,"success":roll<chance})
	if roll>=chance:return 0
	if int(p[1])<=0:return 0
	return w.rng.randi_range(int(p[0]),int(p[1]))
static func finish(w,a:Dictionary,b:Dictionary,count:int)->void:
	if count<=0:return
	a.last_breed=w.minute;b.last_breed=w.minute
	# Producing a clutch has real nutritional cost; never give free food.
	var mother:=birth_parent(a,b)
	var father:Dictionary=b if mother.uid==a.uid else a
	mother.hunger=minf(100.0,float(mother.hunger)+10.0+2.5*count)
	father.hunger=minf(100.0,float(father.hunger)+5.0+0.5*count)
	# Real postpartum exertion; no special protection or damage multiplier.
	Profiles.Size.pay_energy(mother,maxf(0.0,float(mother.energy)-8.0-2.0*count))
	w.event("clutch_laid",mother.uid,{"partner":father.uid,"count":count})
static func valid(a:Dictionary)->bool:
	if a.has("cohort_pair"):
		var pair:Variant=a.cohort_pair
		if not pair is Dictionary or pair.size()!=4 or not pair.get("partner") is String or pair.partner=="" or pair.partner==a.get("uid","") or not pair.get("venue") is String or pair.venue=="" :return false
		var paid:Variant=pair.get("progress")
		if not (paid is int or paid is float) or not is_finite(float(paid)) or paid!=floorf(float(paid)) or int(paid) not in [5,10,15]:return false
		var at:Variant=pair.get("last")
		if not (at is int or at is float) or not is_finite(float(at)) or at!=floorf(float(at)) or at<0:return false
	if a.has("incubation_minutes"):
		var v:Variant=a.incubation_minutes
		if not (v is int or v is float) or not is_finite(float(v)) or v!=floorf(float(v)) or v<720 or v>DAY*10:return false
	if a.has("breed_attempt_until"):
		var v:Variant=a.breed_attempt_until
		if not (v is int or v is float) or not is_finite(float(v)) or v!=floorf(float(v)) or v<0:return false
	return true
