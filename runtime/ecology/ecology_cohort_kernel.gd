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

static func basal(a:Dictionary,rate:Dictionary,energy_factor:float,ticks:int=1)->void:
	var n:=float(ticks)
	a.hunger=minf(100.0,float(a.hunger)+float(rate.hunger)*n)
	a.thirst=minf(100.0,float(a.thirst)+float(rate.thirst)*n)
	a.energy=clampf(float(a.energy)-float(rate.energy)*energy_factor*n,0.0,100.0)

## Select the exact nearest stocked rows with a bounded result buffer.
## The caller supplies the real pool and rechecks stock at consumption.
static func nearest(rows:Array,limit:int)->Array:
	var out:Array=[]
	if limit<=0:return out
	for row in rows:
		var at:=out.size()
		while at>0 and (row.distance<out[at-1].distance or (row.distance==out[at-1].distance and row.id<out[at-1].id)):at-=1
		if at>=limit:continue
		out.insert(at,row)
		if out.size()>limit:out.pop_back()
	return out
