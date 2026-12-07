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
static func tier(a:Dictionary)->int:
	var q:=percentile(a)
	for i in range(7):
		if q<QUANTILES[i+1]: return i
	return 6
static func scale(a:Dictionary)->float:
	var q:=percentile(a); var i:=tier(a)
	return lerpf(SCALES[i],SCALES[i+1],(q-QUANTILES[i])/(QUANTILES[i+1]-QUANTILES[i]))
static func geometry_scale(a:Dictionary)->float:
	var p:Variant=a.get("body_shape",{})
	var v:Variant=p.get("factor",100) if p is Dictionary else 100
	return scale(a)*clampf(float(v),70.0,100.0)/100.0 if (v is int or v is float) and is_finite(float(v)) else scale(a)
static func label(a:Dictionary)->String: return LABELS[tier(a)]
static func mass_ratio(a:Dictionary,profile:Dictionary={}) -> float:
	return pow(scale(a),float(profile.get("mass_exponent",3.0)))*float(profile.get("density_ratio",1.0))
static func demand(a:Dictionary,profile:Dictionary={}) -> float:
	# Normalized hunger/thirst are fractions of a body-dependent intake budget.
	# The 3/4 mass exponent is an ecological tuning model, not a dex statistic.
	return pow(mass_ratio(a,profile),0.75)
static func meal(a:Dictionary,nominal:int,profile:Dictionary={}) -> int:
	return maxi(1,roundi(nominal*demand(a,profile)))
static func satiation(a:Dictionary,amount:int,per_unit:float,profile:Dictionary={}) -> float:
	return amount*per_unit/demand(a,profile)
static func inertia(a:Dictionary,profile:Dictionary={}) -> float:
	return mass_ratio(a,profile)/maxf(0.01,scale(a)*scale(a))
static func impulse_response(a:Dictionary,impulse:float,profile:Dictionary={}) -> float:
	return impulse/maxf(0.01,mass_ratio(a,profile))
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
