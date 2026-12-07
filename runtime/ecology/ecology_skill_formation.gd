extends RefCounted
## A finite, attached energy volume. Spin is an internal angular velocity,
## not a change of the travel heading. No independent resource ownership.
static func compile(p:Variant)->Dictionary:
	if not p is Dictionary or not p.keys().all(func(k):return k in ["compression","spin","release"]) or p.size()<2:return {}
	for k in ["compression","spin"]:
		var v:Variant=p.get(k)
		if not (v is int or v is float) or not is_finite(float(v)) or v!=floorf(float(v)):return {}
	if p.compression<25 or p.compression>100 or int(p.compression)%5!=0 or p.spin<0 or p.spin>1800 or int(p.spin)%100!=0:return {}
	var out:Dictionary={"compression":int(p.compression),"spin":int(p.spin)}
	if p.has("release"):
		var v:Variant=p.release
		if not (v is int or v is float) or not is_finite(float(v)) or v!=floorf(float(v)) or v<1 or v>12:return {}
		out.release=int(v)
	return out
static func allowed(p:Dictionary)->bool:
	return str(p.get("base","")).begins_with("CAPABILITY_PART_") and p.get("carrier")=="part_contact" and p.keys().all(func(k):return k in ["base","carrier","mix","formation","output","condition","vm","payload"]) and p.get("formation",{}) is Dictionary and (not p.get("formation",{}).has("release") or not p.has("vm"))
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
static func power_factor(p:Dictionary)->float:
	if not p.has("formation"):return 1.0
	# Concentrating a fixed budget trades coverage for local intensity.
	# A rotating portion is reserved for transfer to recoil, not extra HP.
	return sqrt(100.0/float(p.formation.compression))*(1.0-0.25*spin_fraction(p))
static func impulse_factor(p:Dictionary)->float:
	return spin_fraction(p)
static func phase(p:Dictionary,tick:int)->float:
	return fmod(float(tick)*float(p.get("formation",{}).get("spin",0))*TAU/3600.0,TAU)
