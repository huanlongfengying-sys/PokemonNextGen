extends RefCounted
## HP and energy are the only writable vitality balances. The signed residual
## is sub-HP rounding, not another health meter; KO danger is elapsed time.
const Individual=preload("res://runtime/pokemon_individual.gd")
static var species_table:Dictionary={}
const KO_REST_MINUTES:=30
const KO_DANGER_MINUTES:=30
static func maximum(a:Dictionary)->int:
	if species_table.is_empty():
		var data:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/individual_catalog.json"))
		if data is Dictionary: species_table=data.get("tables",{}).get("species",{})
	var s:Dictionary=species_table.get(a.get("species_id",""),{})
	return Individual.hp_for(a,s)
static func percent(a:Dictionary)->float:
	return clampf((float(a.get("hp",0))+float(a.get("hp_residual",0.0)))*100.0/maxi(1,maximum(a)),0.0,100.0)
static func bounded(v:Variant,lo:float,hi:float)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi
static func migrate(a:Dictionary,fresh:bool=false)->bool:
	# Older saves have two balances. Use the lower available capacity, never
	# add them or refill on migration. Preserve sub-point loss and KO.
	if not bounded(a.get("health"),0,100) or not bounded(a.get("energy"),0,100): return false
	var maximum_hp:=maximum(a)
	if maximum_hp<1: return false
	var remaining:=minf(float(a.hp),maximum_hp*float(a.health)/100.0) if a.alive else 0.0
	a.hp=ceili(remaining); a.hp_residual=snappedf(remaining-float(a.hp),0.000001)
	if a.hp_residual<=-1.0: a.hp=maxi(0,int(a.hp)-1); a.hp_residual=0.0
	if int(a.hp)==0: a.status="NONE"; a.status_turns=0; a.hp_residual=0.0
	a.erase("health")
	# Legacy wild enjoyment started at zero independently of activity joy.
	# Existing ecology entertainment is the authoritative active need; the
	# original happiness formula reads its mapped 0..255 value dynamically.
	if not a.has("entertainment"): a.entertainment=75.0 if fresh or int(a.get("enjoyment",0))==0 else float(a.enjoyment)/255.0*100.0
	a.erase("enjoyment")
	return true
static func valid(a:Dictionary,now:int=-1)->bool:
	if a.has("health") or a.has("enjoyment") or a.has("battle_stamina"): return false
	if not bounded(a.get("energy"),0,100) or not bounded(a.get("entertainment"),0,100): return false
	var r:Variant=a.get("hp_residual")
	if not bounded(r,-0.999999,0.0): return false
	var hp:int=int(a.hp); var cap:=maximum(a)
	if cap<1 or hp<0 or hp>cap or float(hp)+float(r)>cap or float(hp)+float(r)<0: return false
	if hp==0 and float(r)!=0.0: return false
	if a.has("ko_recover_at"):
		var deadline:Variant=a.ko_recover_at
		if not Individual.integral(deadline) or deadline<0 or (now>=0 and deadline>now+KO_REST_MINUTES):return false
	if a.has("ko_danger_since"):
		var t:Variant=a.ko_danger_since
		if not a.alive or hp!=0 or not Individual.integral(t) or t<0 or (now>=0 and t>now): return false
	return true
static func change(a:Dictionary,delta:float)->float:
	if not a.alive or a.is_egg or int(a.hp)<=0 or not is_finite(delta): return 0.0
	var cap:=maximum(a)
	if cap<1: return 0.0
	var before:=percent(a)
	var exact:=clampf(float(a.hp)+float(a.get("hp_residual",0.0))+delta*cap/100.0,0.0,float(cap))
	var next:=ceili(exact)
	# Rounding remainder carries small injuries and recovery into the same HP.
	a.hp=next; a.hp_residual=snappedf(exact-next,0.000001)
	if a.hp_residual<=-1.0: a.hp=maxi(0,int(a.hp)-1); a.hp_residual=0.0
	if int(a.hp)==0: a.hp_residual=0.0; a.status="NONE"; a.status_turns=0
	return percent(a)-before
static func harm(w,a:Dictionary,amount:float)->float:
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid)
	if amount<=0.0 or int(a.hp)<=0: return 0.0
	var loss:float=-change(a,-amount)
	if a.hp==0:
		a.ko_recover_at=w.minute+KO_REST_MINUTES
		a.activity="knockdown"
		w.event("ecology_knockout",a.uid,{"loss_percent":loss})
	return maxf(0,loss)
static func thermal_critical(w,a:Dictionary)->bool:
	if not a.has("body_temperature"):return false
	var t:Dictionary=w.Profiles.get_profile(a).get("thermal",{})
	if t.is_empty():return false
	var dev:=float(a.get("body_temperature",t.optimum))-float(t.optimum)
	return absf(dev)>float(t.tolerance)+w.Combat.Traits.thermal_bonus(a,dev)+7.0
static func recover(w,a:Dictionary)->void:
	if thermal_critical(w,a):return
	if not a.alive or a.is_egg or a.activity not in ["rest","sleep","pupa_rest"]: return
	if float(a.get("bleeding",0))>0.0 or float(a.get("infection_load",0))>=20.0: return
	if a.has("ko_danger_since") or (w.Profiles.stage(a,"pupa") and (a.reserve<=0 or a.attached=="")): return
	if a.hp==0:
		# Moderate hunger must not permanently prevent a nonlethal KO
		# recovery: an unconscious creature cannot go and fetch food.
		# Critical deprivation still blocks revival and owns the death path.
		if critical(a,w): return
		if w.minute<int(a.get("ko_recover_at",w.minute+KO_REST_MINUTES)): return
		a.hp=1; a.hp_residual=0.0; a.erase("ko_danger_since"); a.erase("ko_recover_at")
		w.event("ecology_recovered",a.uid,{"hp":a.hp})
		return
	if a.hunger>=60 or a.thirst>=60: return
	change(a,3.0 if a.activity=="sleep" else 0.5 if a.activity=="pupa_rest" else 2.0)
static func critical(a:Dictionary,w)->bool:
	var hazard:bool=thermal_critical(w,a) or a.hunger>=95 or a.thirst>=95 or (w.Profiles.stage(a,"pupa") and a.reserve<=0) or float(a.get("bleeding",0))>0.0 or float(a.get("infection_load",0))>=20.0
	if w.Profiles.stage(a,"adult"):
		var age:float=float(a[w.Profiles.get_profile(a).get("age_field","age")])
		hazard=hazard or age>=w.Profiles.adult_lifespan_minutes(a)
	return hazard
static func ko_tick(w,a:Dictionary)->void:
	if not a.alive or int(a.hp)>0: a.erase("ko_danger_since"); return
	if not a.has("ko_recover_at"): a.ko_recover_at=w.minute+KO_REST_MINUTES
	if not critical(a,w): a.erase("ko_danger_since"); return
	if not a.has("ko_danger_since"): a.ko_danger_since=w.minute
	if w.minute-int(a.ko_danger_since)>=KO_DANGER_MINUTES:
		var cause:="dehydration" if a.thirst>=95 else "starvation" if a.hunger>=95 or (w.Profiles.stage(a,"pupa") and a.reserve<=0) else "infection" if float(a.get("infection_load",0))>=20 else "bleeding" if float(a.get("bleeding",0))>0 else "thermal_exposure" if thermal_critical(w,a) else "age"
		w.die(a,cause)
static func restore_energy(a:Dictionary,amount:float,sleeping:bool=false)->void:
	if not a.alive or a.is_egg or int(a.hp)<=0 or not is_finite(amount) or amount<=0 or int(a.get("skill_clock",{}).get("delay",0))>0: return
	var factor:=1.0 if sleeping else lerpf(1.0,0.25,clampf(float(a.get("sleep_pressure",0))/100.0,0,1))
	a.energy=minf(100,float(a.energy)+amount*factor)
