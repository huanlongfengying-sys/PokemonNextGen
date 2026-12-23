extends RefCounted
## Data-only demographic kernel. It owns group pressure and basal rates,
## never geometry, items, attacks or births. Native event owners settle
## the resulting demands against the authoritative individual records.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")

static func rates(species:String,factor:float)->Dictionary:
	return profile_rates(Profiles.declaration(species),factor,species)
static func profile_rates(p:Dictionary,factor:float,species:String="")->Dictionary:
	return {"species":species,"hunger":Profiles.Size.hunger_step(p),"thirst":float(p.get("thirst_rate",0.22))*factor,"energy":float(p.get("activity_energy_rate",0.24))}

static func steps_until(value:float,rate:float,limit:float)->int:
	if value>=limit:return 0
	if rate<=0:return 2147483647
	return maxi(1,ceili((limit-value)/rate))

# Stage age is physiological elapsed time, not a behavior polling interval.
# Round only to the world's existing five-minute biological clock.
static func stage_due_minute(now:int,stage_age:int,required:int)->int:
	return now+maxi(0,ceili(float(required-stage_age)/5.0))*5

# An adult cannot begin a new mating transaction before every immutable
# fertility gate has cleared. This is an earliest *permission*, not a birth
# forecast; condition, nearby partner, venue and RNG remain native events.
static func adult_courtship_earliest(now:int,a:Dictionary,post_hatch_age:int,maturity:int,cycle:int)->int:
	var due:int=maxi(now,maxi(int(a.get("breed_attempt_until",0)),int(a.get("courtship_retry",0))))
	due=maxi(due,now+maxi(0,maturity-post_hatch_age))
	if int(a.get("last_breed",-1))>=0:due=maxi(due,int(a.last_breed)+cycle)
	return due

# Only choose members that can pay for at least the cheapest remaining
# native active-habitat job (migration: 2 minutes; supply: 5 minutes).
# Keeps dictionary insertion order. The ledger may only DEBIT budgets until
# these two passes finish; it cannot make a rejected member newly eligible.
# No action or deadline is executed here, and no RNG is read.
static func paid_work_ids(budgets:Dictionary,min_minutes:int=2)->Array:
	var ids:Array=[]
	for uid in budgets:
		if int(budgets[uid])>=min_minutes:ids.append(uid)
	return ids

static func plan(animals:Dictionary,groups:Dictionary,factor:float)->Dictionary:
	var result:Dictionary={"rates":{},"groups":{},"members":{},"quiet":{},"population":0}
	for key in groups:
		var g:Dictionary=groups[key];var ids:Array=g.get("ids",[])
		var row:Dictionary={"count":0,"hunger":0.0,"thirst":0.0,"energy":0.0,"next_need_steps":2147483647,"hunger_growth":0.0,"thirst_growth":0.0,"quiet_count":0}
		for uid in ids:
			var a:Dictionary=animals.get(uid,{})
			if a.is_empty() or not a.alive or a.is_egg or a.hp<=0:continue
			var species:String=a.species_id
			if not result.rates.has(species):result.rates[species]=rates(species,factor)
			var rate:Dictionary=result.rates[species]
			var until:=mini(steps_until(float(a.hunger),rate.hunger,30.0),steps_until(float(a.thirst),rate.thirst,40.0))
			row.count+=1;row.hunger+=float(a.hunger);row.thirst+=float(a.thirst);row.energy+=float(a.energy)
			row.hunger_growth+=float(rate.hunger);row.thirst_growth+=float(rate.thirst)
			row.next_need_steps=mini(int(row.next_need_steps),until)
			result.members[uid]=species;result.population+=1
			if quiet_record(a,until):result.quiet[uid]=true;row.quiet_count+=1
		result.groups[key]=row
	return result

static func quiet_record(a:Dictionary,until:int=2)->bool:
	var p:=Profiles.get_profile(a)
	return until>1 and p.get("prey_tag","")=="" and p.get("life_stage","")=="adult" and not Profiles.aquatic_resident(a) and not Profiles.air_support(a) and a.get("activity","") in ["rest","sleep","idle"] and float(a.get("hunger",100))<30 and float(a.get("thirst",100))<40 and float(a.get("energy",0))>=25 and float(a.get("sleep_pressure",100))<65 and a.get("target","")=="" and not a.get("forage_search",{}).has("goal")

static func actor_rates(a:Dictionary,rate:Dictionary)->Dictionary:
	if not a.get("human_mind",{}).has("family_expectation"):return rate
	var r:=rate.duplicate()
	r.hunger=float(r.hunger)*1.15;r.thirst=float(r.thirst)*1.10
	return r

static func basal(a:Dictionary,rate:Dictionary,energy_factor:float,ticks:int=1)->void:
	rate=actor_rates(a,rate)
	var n:=float(ticks)
	a.hunger=minf(100.0,float(a.hunger)+float(rate.hunger)*n)
	a.thirst=minf(100.0,float(a.thirst)+float(rate.thirst)*n)
	a.energy=clampf(float(a.energy)-float(rate.energy)*energy_factor*n,0.0,100.0)

## Select the exact nearest stocked rows with a bounded result buffer.
## The caller supplies the real pool and rechecks stock at consumption.
static func nearest(rows:Array,limit:int,fast_full:bool=true)->Array:
	var out:Array=[]
	if limit<=0:return out
	# A full candidate ordering is not a bounded top-k selection. Keep
	# ties stable by original ordinal, without copying or mutating rows.
	if fast_full and rows.size()>=24 and limit>=rows.size():
		var order:=range(rows.size())
		order.sort_custom(func(i,j):
			var a:Dictionary=rows[i];var b:Dictionary=rows[j]
			if a.distance!=b.distance:return a.distance<b.distance
			if a.id!=b.id:return a.id<b.id
			return i<j)
		out.resize(order.size())
		for i in range(order.size()):out[i]=rows[order[i]]
		return out
	for row in rows:
		var at:=out.size()
		while at>0 and (row.distance<out[at-1].distance or (row.distance==out[at-1].distance and row.id<out[at-1].id)):at-=1
		if at>=limit:continue
		out.insert(at,row)
		if out.size()>limit:out.pop_back()
	return out
