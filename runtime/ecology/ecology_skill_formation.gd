extends RefCounted
## A finite, attached energy volume. Spin is an internal angular velocity,
## not a change of the travel heading. No independent resource ownership.
static func compile(p:Variant)->Dictionary:
	if not p is Dictionary or not p.keys().all(func(k):return k in ["compression","spin","release","shear"]) or p.size()<2:return {}
	for k in ["compression","spin"]:
		var v:Variant=p.get(k)
		if not (v is int or v is float) or not is_finite(float(v)) or v!=floorf(float(v)):return {}
	if p.compression<25 or p.compression>100 or int(p.compression)%5!=0 or p.spin<0 or p.spin>1800 or int(p.spin)%100!=0:return {}
	var out:Dictionary={"compression":int(p.compression),"spin":int(p.spin)}
	if p.has("release"):
		var v:Variant=p.release
		if not (v is int or v is float) or not is_finite(float(v)) or v!=floorf(float(v)) or v<1 or v>12:return {}
		out.release=int(v)
	if p.has("shear"):
		var sh:Variant=p.shear
		if not (sh is int or sh is float) or not is_finite(float(sh)) or sh!=floorf(float(sh)) or sh<0 or sh>100 or int(sh)%5!=0 or (sh>0 and out.spin==0):return {}
		if sh>0:out.shear=int(sh)
	return out
static func allowed(p:Dictionary)->bool:
	return str(p.get("base","")).begins_with("CAPABILITY_PART_") and p.get("carrier")=="part_contact" and p.keys().all(func(k):return k in ["base","carrier","mix","formation","output","condition","vm","payload","delivery","multi"]) and p.get("formation",{}) is Dictionary
static func world(p:Dictionary)->bool:
	return p.has("formation") and p.get("delivery",{}) is Dictionary and p.get("delivery",{}).get("world",false)==true
static func release_tick(p:Dictionary)->int:
	return int(p.get("formation",{}).get("release",0))
static func life(p:Dictionary)->int:
	return 60 if release_tick(p)>0 else 12
static func radius(p:Dictionary)->float:
	if not p.has("formation"):return 4.0
	return clampf(12.0*sqrt(float(p.get("output",100))*float(p.get("formation_share",100))/10000.0)*float(p.formation.compression)/100.0,3.0,24.0)
static func shape(p:Dictionary)->String:
	return "attached:"+str(roundi(radius(p)*100.0)) if p.has("formation") else "line"
static func spin_fraction(p:Dictionary)->float:
	return float(p.get("formation",{}).get("spin",0))/1800.0
## Two equal-inertia radial cells. Exact solution of viscous angular
## momentum exchange d(omega1-omega2)/dt=-k*(omega1-omega2).
## Initial RMS is the paid spin setting; dissipation never creates energy.
static func flow(p:Dictionary,age:int)->Dictionary:
	var spin:=float(p.get("formation",{}).get("spin",0))
	var shear:=float(p.get("formation",{}).get("shear",0))/100.0
	var mean:=spin/sqrt(1.0+shear*shear)
	var delta:=mean*shear
	var t:=float(maxi(0,age))/60.0
	var decay:=exp(-3.0*t)
	var offset:=delta*decay
	var phase_delta:=delta*(1.0-decay)/3.0*TAU/60.0
	var mean_phase:=mean*t*TAU/60.0
	return {"core":mean+offset,"shell":mean-offset,"core_phase":mean_phase+phase_delta,"shell_phase":mean_phase-phase_delta,"retained":(mean*mean+offset*offset)/maxf(1.0,spin*spin) if spin>0.0 else 1.0}
static func power_factor(p:Dictionary,age:int=0)->float:
	if not p.has("formation"):return 1.0
	# Concentrating a fixed budget trades coverage for local intensity.
	# A rotating portion is reserved for transfer to recoil, not extra HP.
	return sqrt(100.0/float(p.formation.compression))*(1.0-0.25*spin_fraction(p))*(1.0-0.25*spin_fraction(p)*(1.0-float(flow(p,age).retained))) if p.formation.has("shear") else sqrt(100.0/float(p.formation.compression))*(1.0-0.25*spin_fraction(p))
static func impulse_factor(p:Dictionary,age:int=0)->float:
	return float(flow(p,age).shell)/1800.0 if p.get("formation",{}).has("shear") else spin_fraction(p)
static func phase(p:Dictionary,tick:int)->float:
	return fmod(float(flow(p,tick).shell_phase),TAU) if p.get("formation",{}).has("shear") else fmod(float(tick)*float(p.get("formation",{}).get("spin",0))*TAU/3600.0,TAU)
