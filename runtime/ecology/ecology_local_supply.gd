extends RefCounted
## Statistical local habitat supply owner. The original source, individual
## nutrition, waste, learning and energy ledgers remain authoritative.
## A bounded round trip is accounted in the ecological interval, not a
## physical movement job. No body is relocated or given fictitious contact.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Size=Profiles.Size
const Kernel=preload("res://runtime/ecology/ecology_cohort_kernel.gd")
const Berries=preload("res://runtime/ecology/ecology_berries.gd")

static func queue(w,h:Dictionary,kind:String,ids:Array)->void:
	if not h.has("allocation_queues"):h.allocation_queues={}
	if h.allocation_queues.has(kind):return
	var sections:Dictionary={}
	for id in ids:
		var r:Dictionary=w.resources.get(id,{})
		if r.is_empty():continue
		var p:Vector2i=w.pos(r.cell);var s:=Vector2i(p.x/4,p.y/4)
		if not sections.has(s):sections[s]=[]
		sections[s].append(id)
	h.allocation_queues[kind]=sections

static func nearby(w,h:Dictionary,kind:String,ids:Array,here:Vector2i,range_cells:int)->Array:
	if not h.has("allocation_queues") or not h.allocation_queues.has(kind):queue(w,h,kind,ids)
	var sections:Dictionary=h.allocation_queues[kind];var result:Array=[]
	var lo:=here-Vector2i.ONE*(range_cells+1);var hi:=here+Vector2i.ONE*(range_cells+1)
	for y in range(maxi(0,lo.y)/4,hi.y/4+1):
		for x in range(maxi(0,lo.x)/4,hi.x/4+1):result.append_array(sections.get(Vector2i(x,y),[]))
	return result

static func segment(w,a:Dictionary,from:Vector2i,to:Vector2i,shape:Array)->bool:
	if from==to:return w.walkable(to)
	var d:=Vector2i(signi(to.x-from.x),signi(to.y-from.y));var p:=from
	while p!=to:
		p+=d
		if not w.walkable(p) or p==w.player_obstacle or p==w.player_previous:return false
	return w.SpatialMotion.solid_clear(w,a,Vector3(from.x*32.0,from.y*32.0,0.0),Vector3(to.x*32.0,to.y*32.0,0.0),shape)

static func path_ok(w,a:Dictionary,from:Vector2i,to:Vector2i,shape:Array)->bool:
	var p:=Vector2i(to.x,from.y);var q:=Vector2i(from.x,to.y)
	return (segment(w,a,from,p,shape) and segment(w,a,p,to,shape)) or (segment(w,a,from,q,shape) and segment(w,a,q,to,shape))

static func food_row(w,a:Dictionary,r:Dictionary,kind:String,p:Dictionary)->Dictionary:
	var e:Dictionary=r.get("environment",{});var n:int=r.stock;var per:=8.0;var berry:=""
	if kind=="fruit":
		if int(a.get("special_food_minute",-1))==w.minute:return {}
		if r.kind=="berry" or Berries.is_plant(r):
			berry=Berries.id_of(r)
			if not Berries.wild_food(berry):return {}
			per=float(Berries.rows()[berry].nutrition)
			if r.kind!="berry":n=int(e.products.fruit)
		else:
			if e.get("last_work",-1)==w.minute:return {}
			n=int(e.get("products",{}).get("fruit",0));per=10.0 if p.diet=="seed" else 16.0
	elif kind in ["grass","tree"]:per=3.0
	if r.has("environment") and e.get("health",0)<=0:return {}
	if kind=="grass" and (not Profiles.capability(a,"grazes") or e.get("health",0)<15 or e.get("last_work",-1)==w.minute):return {}
	if kind=="tree" and (not Profiles.capability(a,"climb") or not r.occupants.is_empty()):return {}
	return {"stock":n,"per":per,"berry":berry} if n>0 else {}

## Shared habitat admission plan. A species group decides which resource
## classes are needed once; each successful debit is attributed to a UID.
## Source queues are ordered once per group, not ranked again for every
## hungry resident. Current stocks and actual contact bounds are rechecked.
static func plan(w,row:Dictionary,ids_by_kind:Dictionary)->Dictionary:
	var out:Dictionary={"food":{},"water":{},"food_need":0.0,"water_need":0.0,"food_delivered":0.0,"water_delivered":0.0,"queues":{},"minute":w.minute}
	var sample:Dictionary={};var rate:Dictionary=row.rate
	for uid in row.ids:
		if not w.animals.has(uid) or not w.live_archive_state.members.has(uid):continue
		var a:Dictionary=w.animals[uid]
		if not a.alive or a.hp<=0:continue
		var hunger:=minf(100.0,float(a.hunger)+float(rate.hunger));var thirst:=minf(100.0,float(a.thirst)+float(rate.thirst))
		if hunger>=30 and (row.due or hunger>=65):
			out.food[uid]=hunger;out.food_need+=hunger
			if sample.is_empty() or int(sample.get("special_food_minute",-1))==w.minute:sample=a
		if thirst>=45 and (row.due or thirst>=58):out.water[uid]=thirst;out.water_need+=thirst
	if sample.is_empty():return out
	var center:Vector2i=row.habitat.center;var p:=Profiles.get_profile(sample)
	if not out.food.is_empty():
		for kind in ids_by_kind:
			var choices:Array=[]
			for rid in ids_by_kind[kind]:
				var r:Dictionary=w.resources.get(rid,{})
				if r.is_empty():continue
				var f:=food_row(w,sample,r,kind,p)
				if f.is_empty():continue
				choices.append({"id":rid,"score":float(f.stock)*float(f.per)/(1.0+0.10*w.distance(center,w.pos(r.cell)))})
			choices.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.id<y.id)
			var rank:Dictionary={};var ordered:Array=[]
			for entry in choices:rank[entry.id]=ordered.size();ordered.append(entry.id)
			out.queues[kind]={"ids":ordered,"rank":rank}
	w.set_meta("cohort_supply_plans",int(w.get_meta("cohort_supply_plans",0))+1)
	return out

static func feed(w,a:Dictionary,h:Dictionary,kind:String,ids:Array,group:Dictionary={})->bool:
	if not w.Defense.grounded(a) or Profiles.aquatic_resident(a) or a.energy<18 or a.hunger<30:return false
	if w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.001:return false
	var p:=Profiles.get_profile(a);var here:Vector2i=w.pos(a.cell)
	var speed:float=w.Motor.locomotion_speed(w,a,"crawl",p)
	# Travel there and back within the actual preceding biological interval.
	var radius:=clampi(floori(speed*float(w.realtime_clock_steps())*w.Motor.DT/64.0),0,8)
	var choices:Array=[]
	var queue_row:Dictionary=group.get("queues",{}).get(kind,{})
	var candidates:Array=nearby(w,h,kind,ids,here,radius)
	if not group.is_empty():
		if not group.food.has(a.uid) or queue_row.is_empty():return false
		candidates=candidates.filter(func(id):return queue_row.rank.has(id))
		candidates.sort_custom(func(x,y):return int(queue_row.rank[x])<int(queue_row.rank[y]))
	var demand:=Size.food_demand(a,p) if group.is_empty() else NAN
	for id in candidates:
		var r:Dictionary=w.resources.get(id,{})
		if r.is_empty():continue
		var d:int=w.distance(here,w.pos(r.cell))
		if d>radius+1:continue
		var f:=food_row(w,a,r,kind,p)
		if f.is_empty():continue
		if group.is_empty():
			var gain:=Size.food_gain(a,int(f.stock),float(f.per),p,demand)
			f.distance=-gain/(1.0+0.15*float(d))
		else:f.distance=float(queue_row.rank[id])
		f.id=id;choices.append(f)
		if not group.is_empty() and choices.size()>=6:break
	if choices.is_empty():return false
	var shape:Array=w.SpatialMotion.cached_shape(w,a)
	for row in Kernel.nearest(choices,6):
		var r:Dictionary=w.resources[row.id];var source:Vector2i=w.pos(r.cell)
		var sites:Array=[source] if kind!="tree" else []
		for d in w.DIRS:sites.append(source+d)
		sites.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		for q in sites:
			var d:int=w.distance(here,q)
			if d>radius or not w.walkable(q) or not path_ok(w,a,here,q,shape):continue
			if kind=="grass" and not w.Entities.graze_contact(w,a,r,Vector2(q)*32.0):continue
			var vertical:float=0.0
			if kind=="tree":
				var fits:=false
				for slot in range(w.Entities.tree_slots(r)):
					if not w.SpatialMotion.branch_load_clear(w,a,r,slot):continue
					var branch:Vector3=w.SpatialMotion.branch_position(w,r,slot)
					var climb_speed:float=w.Motor.locomotion_speed(w,a,"climb",p)
					var climb_distance:float=branch.distance_to(Vector3(q.x*32.0,q.y*32.0,0.0))
					if 2.0*(float(d)*32.0/maxf(1.0,speed)+climb_distance/maxf(1.0,climb_speed))>float(w.realtime_clock_steps())*w.Motor.DT:continue
					vertical=climb_distance/32.0*2.0;fits=true;break
				if not fits:continue
			var cost:float=(float(d)*2.0+vertical)*0.16*Size.inertia(a,p)*w.movement_energy_factor()+(0.5 if kind=="grass" else 0.0)
			var n:=mini(int(row.stock),Size.food_meal(a,float(row.per),p));var old:float=a.hunger
			if n<=0 or a.energy<cost+8 or minf(old,Size.food_satiation(a,n,float(row.per),p))<=cost*Size.EXERTION_HUNGER:continue
			Size.pay_energy(a,maxf(0.0,float(a.energy)-cost))
			if kind=="fruit":
				if row.berry!="":
					if r.kind=="berry":
						r.stock-=n;var plant:Dictionary=w.resources.get(r.get("source",""),{})
						if Berries.is_plant(plant):plant.environment.products.seed=mini(12,int(plant.environment.products.seed)+n)
					else:
						r.environment.products.fruit-=n;r.environment.products.seed=mini(12,int(r.environment.products.seed)+n)
						w.totals.berry_harvested=int(w.totals.get("berry_harvested",0))+n
						if r.environment.products.fruit==0:r.environment.berry_progress=2*int(Berries.rows()[row.berry].stage_hours);r.environment.berry_wet_hours=0
					Berries.nutrition(w,a,row.berry,n)
				else:
					r.environment.products.fruit-=n;r.environment.products.seed=mini(12,int(r.environment.products.seed)+n);r.environment.last_work=w.minute
					w.totals.fruit_eaten=int(w.totals.get("fruit_eaten",0))+n;a.hunger=maxf(0.0,float(a.hunger)-Size.food_satiation(a,n,float(row.per),p));a.special_food_minute=w.minute
					w.Experience.nutrition(w,a,"seed",float(n)/Size.demand(a,p))
			else:
				r.stock-=n
				if kind=="seed":w.Birds.eat_seed(w,a,n)
				else:
					var leaf:bool=kind in ["tree","grass"];var counter:String="grass_eaten" if kind=="grass" else "leaf_eaten" if leaf else "nectar_eaten"
					w.totals[counter]=int(w.totals.get(counter,0))+n
					var field:String="leaf_eaten" if leaf else "nectar_eaten";a[field]=int(a.get(field,0))+n
					a.hunger=maxf(0.0,float(a.hunger)-Size.food_satiation(a,n,float(row.per),p))
					if leaf:a.reserve=minf(100.0,float(a.reserve)+Size.satiation(a,n,1.0,p))
					if kind=="grass":r.environment.health=maxf(0.0,float(r.environment.health)-1.0);r.environment.last_work=w.minute
					if kind=="flower" and p.get("pollinates",false):
						if a.pollination_pollen and a.last_flower!=r.id:r.pollinated+=1;w.totals.pollinations+=1
						a.pollination_pollen=true;a.last_flower=r.id
					w.Experience.nutrition(w,a,"leaf" if leaf else "nectar",float(n)/Size.demand(a,p))
			a.activity="rest";a.target="";w.FoodSearch.fulfilled(a)
			w.event("local_cohort_meal",a.uid,{"resource":r.id,"kind":kind,"amount":n,"roundtrip_cells":d*2,"climb_cells":vertical,"energy":cost,"hunger_before":old,"hunger_after":a.hunger})
			w.set_meta("local_cohort_allocations",int(w.get_meta("local_cohort_allocations",0))+1)
			w.remote_cohort_meals+=1
			if not group.is_empty():group.food_delivered+=maxf(0.0,old-float(a.hunger));group.food.erase(a.uid)
			return true
	return false

static func bank_index(w,h:Dictionary)->Dictionary:
	if h.has("cohort_bank_index"):return h.cohort_bank_index
	var sections:Dictionary={}
	for q in w.indexed_banks(h.center,32):
		if w.distance(h.center,q)>40 or not w.walkable(q):continue
		var section:=Vector2i(q.x/4,q.y/4);var ids:Dictionary={}
		for d in w.DIRS:
			if not w.Entities.potable_at(w,q+d):continue
			var id:String=w.Entities.Basins.id_at(w,q+d)
			if id!="":ids[id]=true
		if ids.is_empty():continue
		if not sections.has(section):sections[section]=[]
		sections[section].append({"bank":q,"ids":ids.keys()})
	h.cohort_bank_index=sections
	return sections

static func drink_group(w,a:Dictionary,h:Dictionary,group:Dictionary)->bool:
	if group.is_empty() or not group.water.has(a.uid) or not w.Defense.grounded(a) or a.thirst<45 or a.energy<18:return false
	if w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.001:return false
	var here:Vector2i=w.pos(a.cell);var p:=Profiles.get_profile(a);var choices:Array=[]
	var radius:=clampi(floori(float(w.Motor.locomotion_speed(w,a,"crawl",p))*float(w.realtime_clock_steps())*w.Motor.DT/64.0),0,8)
	if Profiles.aquatic_resident(a):
		if not w.Entities.liquid_at(w,here) or not w.Entities.Basins.supports(w,a,here):return false
		var pond:Dictionary=w.Entities.Basins.at(w,here)
		if not pond.is_empty():choices.append({"id":pond.id,"distance":0,"bank":here})
	else:
		var sections:=bank_index(w,h);var lo:=here-Vector2i.ONE*radius;var hi:=here+Vector2i.ONE*radius
		for y in range(maxi(0,lo.y)/4,hi.y/4+1):
			for x in range(maxi(0,lo.x)/4,hi.x/4+1):
				for bank in sections.get(Vector2i(x,y),[]):
					var d:int=w.distance(here,bank.bank)
					if d>radius:continue
					for rid in bank.ids:
						if w.resources.has(rid) and w.resources[rid].stock>0:choices.append({"id":rid,"distance":d,"bank":bank.bank})
	var shape:Array=w.SpatialMotion.cached_shape(w,a)
	for row in Kernel.nearest(choices,8):
		var r:Dictionary=w.resources[row.id];var q:Vector2i=row.bank
		if r.stock<=0:continue
		if Profiles.aquatic_resident(a) and not w.Entities.liquid_at(w,here):continue
		if not Profiles.aquatic_resident(a):
			if not w.DIRS.any(func(d):return w.Entities.potable_at(w,q+d) and w.Entities.Basins.id_at(w,q+d)==r.id) or not path_ok(w,a,here,q,shape):continue
		var cost:float=float(row.distance)*2.0*0.16*Size.inertia(a,p)*w.movement_energy_factor()
		if a.energy<cost+8:continue
		var n:=mini(int(r.stock),Size.meal(a,5,p));var old:float=a.thirst;var stock:int=r.stock
		if n<=0:continue
		Size.pay_energy(a,maxf(0.0,float(a.energy)-cost));r.stock-=n;w.totals.water_drunk+=n
		a.thirst=maxf(0.0,float(a.thirst)-Size.satiation(a,n,12.0,p));a.activity="rest";a.target="";w.FoodSearch.fulfilled(a,true)
		w.event("local_cohort_drink",a.uid,{"resource":r.id,"amount":n,"bank":w.xy(q),"stock_before":stock,"stock_after":r.stock,"thirst_before":old,"thirst_after":a.thirst,"energy":cost})
		w.Realtime.Program.Energy.environment(w,a,"WATER",n);w.Experience.nutrition(w,a,"water",float(n)/Size.demand(a,p))
		group.water_delivered+=maxf(0.0,old-float(a.thirst));group.water.erase(a.uid)
		w.set_meta("cohort_water_allocations",int(w.get_meta("cohort_water_allocations",0))+1)
		return true
	return false
