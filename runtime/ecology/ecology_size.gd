extends RefCounted
## A single heritable continuous percentile; all dimensions derive from it.
## Missing percentile is the legacy nominal body, not a random reroll.
const MIN_SCALE:=0.6
const MAX_SCALE:=1.6
const QUANTILES=[0.0,0.01,0.05,0.20,0.80,0.95,0.99,1.0]
const SCALES=[0.60,0.75,0.88,0.96,1.04,1.16,1.35,1.60]
const LABELS=["极小","小型","偏小","标准","偏大","大型","极大"]
static func valid(a:Dictionary)->bool:
	if not a.has("size_value"): return true
	var q:Variant=a.size_value
	return (q is int or q is float) and is_finite(float(q)) and q>=0.0 and q<=1.0
static func percentile(a:Dictionary)->float: return float(a.get("size_value",0.5))
static func initial(a:Dictionary)->float:
	var rng:=RandomNumberGenerator.new(); rng.seed=hash(str(a.uid)+":body-size-v1:"+str(int(a.personal_id)))
	return rng.randf()
static func inherit(a:Dictionary,parents:Array)->float:
	# Most offspring reflect a parent's size, with small symmetric variation.
	# A quarter draw from the founder distribution, preventing generational
	# convergence to the centre or permanent loss of rare extremes.
	var rng:=RandomNumberGenerator.new(); rng.seed=hash(str(a.uid)+":body-heredity-v2:"+str(int(a.personal_id)))
	if rng.randf()<0.25: return initial(a)
	var q:=percentile(parents[rng.randi_range(0,1)])+rng.randf_range(-0.08,0.08)
	return -q if q<0.0 else 2.0-q if q>1.0 else q
static func predicted_egg(w,a:Dictionary,b:Dictionary)->Dictionary:
	# Match the actual lay_egg gender draw and spawn personal ID, without
	# consuming the world's RNG or allocating an identity in advance.
	var rng:=RandomNumberGenerator.new(); rng.seed=w.rng.seed; rng.state=w.rng.state
	rng.randi_range(0,1)
	var egg:Dictionary={"uid":"wild:caterpie:%06d"%w.next_uid,"personal_id":rng.randi()}
	egg.size_value=inherit(egg,[a,b]); return egg
static func tier(a:Dictionary)->int:return tier_at(percentile(a))
static func tier_at(q:float)->int:
	for i in range(7):
		if q<QUANTILES[i+1]: return i
	return 6
static func scale(a:Dictionary)->float:
	var q:=percentile(a);var i:=tier_at(q)
	return lerpf(SCALES[i],SCALES[i+1],(q-QUANTILES[i])/(QUANTILES[i+1]-QUANTILES[i]))*preload("res://runtime/ecology/ecology_human_species.gd").growth(a)
static func max_scale(a:Dictionary)->float:
	return float(a.get("dynamax_scale",a.get("body_shape",{}).get("dynamax_scale",1.0)))
static func geometry_scale(a:Dictionary)->float:
	var p:Variant=a.get("body_shape",{})
	var v:Variant=p.get("factor",100) if p is Dictionary else 100
	var factor:=max_scale(a)
	return factor*(scale(a)*clampf(float(v),70.0,180.0)/100.0 if (v is int or v is float) and is_finite(float(v)) else scale(a))
static func geometry_axes(a:Dictionary)->Vector3:
	var s:=geometry_scale(a)
	var axes:Variant=a.get("body_shape",{}).get("axes",[])
	if axes is Array and axes.size()==3:
		return Vector3(clampf(float(axes[0]),70,180),clampf(float(axes[1]),70,180),clampf(float(axes[2]),70,180))*s/100.0
	return Vector3.ONE*s
static func part_scale(a:Dictionary,part:String)->float:
	var row:Array=a.get("body_shape",{}).get("parts",{}).get(part,[1,100])
	return geometry_scale(a)*float(row[1])/100.0
## Load-bearing area of an added actuator. No separate energy/body state.
## The coefficient is an explicit gameplay calibration in kg per nominal
## actuator area, not a claim of real-world aerodynamics.
static func support_capacity(a:Dictionary,part:String,kg_per_area:float)->float:
	var row:Array=a.get("body_shape",{}).get("parts",{}).get(part,[])
	if row.size()!=2:return 0.0
	return float(row[0])*pow(part_scale(a,part),2.0)*kg_per_area
static func label(a:Dictionary)->String: return LABELS[tier(a)]
static func mass_ratio(a:Dictionary,profile:Dictionary={},factor:float=NAN) -> float:
	if is_nan(factor):factor=scale(a)
	return pow(factor,float(profile.get("mass_exponent",3.0)))*float(profile.get("density_ratio",1.0))
static func demand(a:Dictionary,profile:Dictionary={}) -> float:
	# Normalized hunger/thirst are fractions of a body-dependent intake budget.
	# The 3/4 mass exponent is an ecological tuning model, not a dex statistic.
	return pow(mass_ratio(a,profile),0.75)
static func meal(a:Dictionary,nominal:int,profile:Dictionary={}) -> int:
	return maxi(1,roundi(nominal*demand(a,profile)))
static func satiation(a:Dictionary,amount:int,per_unit:float,profile:Dictionary={}) -> float:
	return amount*per_unit/demand(a,profile)
# Food units are nutritional units, not a literal whole berry or kilogram.
# 6 kg reference animal, 25 seed units per 40 hunger at nominal size.
const DAILY_MEALS:=2.5
const MEAL_HUNGER:=40.0
const FOOD_UNIT_FACTOR:=0.20
const EXERTION_HUNGER:=0.35
static func post_hatch_age(a:Dictionary)->int:
	return maxi(0,int(a.get("age",0))-int(a.get("incubation_minutes",0))) if not a.get("parents",[]).is_empty() else maxi(0,int(a.get("age",0)))
static func food_demand(a:Dictionary,profile:Dictionary={}) -> float:
	var kg:=maxf(0.1,float(profile.get("native_weight_hg",60))/10.0)
	var appetite:=1.75 if a.get("species_id","")=="SNORLAX" else 1.0
	# The inherited size percentile describes adult potential. Species with
	# no distinct juvenile form still hatch with a smaller metabolic load.
	# Existing age and incubation clocks determine maturation; no new state,
	# independent feeding multiplier or grant of food to newborns.
	var maturity:=1.0
	if profile.get("life_stage","")=="adult" and not a.get("parents",[]).is_empty() and a.has("incubation_minutes"):
		var incubation:=maxi(1,int(a.incubation_minutes))
		var elapsed:=post_hatch_age(a)
		maturity=lerpf(0.12,1.0,clampf(float(elapsed)/float(incubation*2),0.0,1.0))
	return pow(kg*maturity/6.0,0.75)*demand(a,profile)*appetite
static func food_satiation(a:Dictionary,amount:float,per_unit:float,profile:Dictionary={},budget:float=NAN) -> float:
	if is_nan(budget):budget=food_demand(a,profile)
	return amount*per_unit*FOOD_UNIT_FACTOR/budget
static func food_meal(a:Dictionary,per_unit:float,profile:Dictionary={},budget:float=NAN) -> int:
	if is_nan(budget):budget=food_demand(a,profile)
	return maxi(1,ceili(minf(MEAL_HUNGER,float(a.get("hunger",MEAL_HUNGER)))*budget/maxf(0.01,per_unit*FOOD_UNIT_FACTOR)))
# Ranking and actual intake share the exact same meal/satiation primitives.
static func food_gain(a:Dictionary,stock:int,per_unit:float,profile:Dictionary={},budget:float=NAN)->float:
	if is_nan(budget):budget=food_demand(a,profile)
	return food_satiation(a,mini(stock,food_meal(a,per_unit,profile,budget)),per_unit,profile,budget)
static func daily_food(a:Dictionary,profile:Dictionary,per_unit:float)->float:
	return DAILY_MEALS*MEAL_HUNGER*food_demand(a,profile)/maxf(0.01,per_unit*FOOD_UNIT_FACTOR)
static func hunger_step(profile:Dictionary)->float:
	return DAILY_MEALS*MEAL_HUNGER/288.0 if float(profile.get("hunger_rate",0))>0 else 0.0
static func pay_energy(a:Dictionary,next:float)->void:
	# Canonical precision prevents a JSON roundtrip from changing the next
	# fixed-step metabolism result by binary floating-point roundoff.
	var canonical_next:=float(roundi(next*1000000000.0))/1000000000.0
	var spent:=maxf(0.0,float(a.energy)-canonical_next)
	a.energy=canonical_next
	if a.has("hunger") and not a.get("is_egg",false):
		a.hunger=float(roundi(minf(100.0,float(a.hunger)+spent*EXERTION_HUNGER)*1000000000.0))/1000000000.0
static func inertia(a:Dictionary,profile:Dictionary={}) -> float:
	var factor:=scale(a)*max_scale(a)
	return mass_ratio(a,profile,factor)/maxf(0.01,factor*factor)
static func impulse_response(a:Dictionary,impulse:float,profile:Dictionary={}) -> float:
	return impulse/maxf(0.01,mass_ratio(a,profile,scale(a)*max_scale(a)))
static func mass_kg(w,a:Dictionary)->float:
	return float(measurements(a,w.individual.species(a),w.Profiles.get_profile(a)).weight)
static func carry_capacity(w,a:Dictionary)->float:
	if not w.Profiles.mobile(a): return 0.0
	var profile:Dictionary=w.Profiles.get_profile(a)
	return float(w.individual.stats(a).ATTACK)*pow(scale(a),2.0)*float(profile.get("carry_kg_per_attack",0.025))
static func measurements(a:Dictionary,species:Dictionary,profile:Dictionary)->Dictionary:
	var factor:=scale(a)
	# Egg dimensions are their own species profile, not the adult dex height.
	var height:float=float(profile.get("egg_height_m",0.12)) if a.is_egg else float(species.height)/10.0
	var mass:float=float(profile.get("egg_weight_kg",0.25)) if a.is_egg else float(species.weight)/10.0
	return {"height":height*factor,"weight":mass*mass_ratio(a,profile),"scale":factor,"tier":label(a)}
