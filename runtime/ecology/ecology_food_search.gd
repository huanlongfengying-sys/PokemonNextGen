extends RefCounted
## Bounded information-gathering goal, using the existing donor BFS and
## physical navigation. A failed search never grants food, HP or energy.
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const RADIUS:=8
const HISTORY:=8
const TIMEOUT:=90
const MEMORY_LIMIT:=12
const FAILURE_LIMIT:=16
static func failures(a:Dictionary)->Array:
	return a.get("forage_search",{}).get("failures",[])
static func rejected(w,a:Dictionary,id:String,p:Vector2i)->bool:
	var count:=0
	for row in failures(a):
		if int(row.until)<=w.minute:continue
		if w.pos(row.cell)==p and (row.resource=="" or id=="" or row.resource==id):return true
		if id!="" and row.resource==id:count+=int(row.count)
	return count>=3
# One exact read-only query index. Never persists beyond candidate selection.
static func rejection_index(w,a:Dictionary)->Dictionary:
	var cells:Dictionary={};var counts:Dictionary={}
	for row in failures(a):
		if int(row.until)<=w.minute:continue
		var p:Vector2i=w.pos(row.cell);var id:String=row.resource
		if not cells.has(p):cells[p]={}
		cells[p][id]=true
		if id!="":counts[id]=int(counts.get(id,0))+int(row.count)
	return {"cells":cells,"counts":counts}
static func indexed_rejected(index:Dictionary,id:String,p:Vector2i)->bool:
	var rows:Dictionary=index.cells.get(p,{})
	return (not rows.is_empty() and (id=="" or rows.has("") or rows.has(id))) or (id!="" and int(index.counts.get(id,0))>=3)
static func reject(w,a:Dictionary,id:String,p:Vector2i,reason:String)->void:
	if not w.inside(p) or not a.get("alive",false):return
	if not a.has("forage_search"):a.forage_search={"history":[]}
	var s:Dictionary=a.forage_search
	var rows:Array=failures(a).filter(func(r):return w.minute-int(r.last)<1440)
	var count:=1
	for row in rows:
		if row.resource==id and w.pos(row.cell)==p:
			count=mini(8,int(row.count)+1);rows.erase(row);break
	rows.push_front({"resource":id,"cell":w.xy(p),"last":w.minute,"until":w.minute+mini(720,90*count),"count":count})
	s.failures=rows.slice(0,FAILURE_LIMIT)
	w.event("survival_contact_rejected",a.uid,{"resource":id,"cell":w.xy(p),"reason":reason,"count":count})
static func fail_contact(w,a:Dictionary,id:String,p:Vector2i,reason:String)->void:
	reject(w,a,id,p,reason);abandon(a)
	a.target="";w.journey_paths.erase(a.uid);w.SpatialMotion.release(a)
	a.activity="search_failed"
const MEMORY_AGE:={"water":10080,"food":2880,"prey":1440,"scout":720}

static func valid_cell(w,p:Variant)->bool:
	return p is Array and p.size()==2 and w.Combat.integral(p[0]) and w.Combat.integral(p[1]) and w.inside(w.pos(p))

static func valid(w,a:Dictionary,now:int)->bool:
	if not a.has("forage_search"): return true
	var s:Variant=a.forage_search
	if not s is Dictionary or not s.get("history") is Array or s.history.size()>HISTORY: return false
	if not s.history.all(func(p):return valid_cell(w,p)): return false
	if s.keys().any(func(k):return k not in ["history","goal","until","memory","patrol","failures","resource","refuge"]):return false
	if s.has("memory"):
		if not s.memory is Array or s.memory.size()>MEMORY_LIMIT:return false
		for m in s.memory:
			if not m is Dictionary or m.size()!=4 or not MEMORY_AGE.has(m.get("kind")) or not valid_cell(w,m.get("cell")) or not w.Combat.integral(m.get("last")) or m.last<0 or m.last>now or not w.Combat.integral(m.get("visits")) or m.visits<1 or m.visits>8:return false
	if s.has("failures"):
		if not s.failures is Array or s.failures.size()>FAILURE_LIMIT:return false
		for row in s.failures:
			if not row is Dictionary or row.size()!=5 or not row.get("resource") is String or row.resource.length()>256 or not valid_cell(w,row.get("cell")):return false
			if not w.Combat.integral(row.get("last")) or row.last<0 or row.last>now or not w.Combat.integral(row.get("until")) or row.until<row.last or row.until>row.last+720 or not w.Combat.integral(row.get("count")) or row.count<1 or row.count>8:return false
	if s.has("resource") and (not s.has("goal") or not s.resource is String or s.resource.is_empty() or s.resource.length()>256):return false
	if s.has("refuge"):
		var r:Variant=s.refuge
		if not s.has("goal") or not r is Dictionary or r.get("kind") not in ["cave","ground"] or not r.get("id") is String or r.id.is_empty() or r.id.length()>256 or not w.Combat.integral(r.get("portal")) or r.portal< -1 or s.get("patrol",false) or s.has("resource"):return false
		if (r.kind=="cave")!=(r.portal>=0):return false
	if not s.has("goal"):return not s.has("until") and not s.has("patrol")
	return valid_cell(w,s.goal) and w.Combat.integral(s.get("until")) and s.until>=0 and s.until<=now+TIMEOUT and (not s.has("patrol") or s.patrol==true)

static func abandon(a:Dictionary)->void:
	# An already paid physical edge may finish, but must not continue a
	# cancelled expedition or retain a dangling serialized goal.
	for field in ["rt_walk","rt_space"]:
		if a.has(field):a[field].erase("forage_goal")
	if not a.has("forage_search"): return
	var s:Dictionary=a.forage_search
	if s.has("goal"):
		if not s.get("patrol",false) and not s.has("refuge"):
			if s.goal in s.history:s.history.erase(s.goal)
			s.history.append(s.goal.duplicate())
			if s.history.size()>HISTORY: s.history.pop_front()
		s.erase("goal"); s.erase("until");s.erase("patrol");s.erase("resource");s.erase("refuge")
static func fulfilled(a:Dictionary,water:bool=false)->void:
	# An actual meal/drink is not a failed expedition. Do not accumulate
	# false migration evidence at a productive feeding location.
	for field in ["rt_walk","rt_space"]:
		if a.has(field):a[field].erase("forage_goal")
	if not a.has("forage_search"):return
	var s:Dictionary=a.forage_search
	s.erase("goal");s.erase("until");s.erase("patrol");s.erase("resource");s.erase("refuge")
	if (water and a.hunger<70) or (not water and a.thirst<75):s.history.clear()
static func travel_radius(w,a:Dictionary,scouting:bool=false)->int:
	var wet:bool=w.Profiles.aquatic_resident(a);var flying:bool=w.Profiles.flies(a)
	var mode:="fly" if flying else "crawl"
	var speed:float=w.Motor.locomotion_speed(w,a,mode)*(0.45 if wet else 1.0)
	var cost:float=(0.38 if wet else 0.16)*w.Profiles.Size.inertia(a,w.Profiles.get_profile(a))*w.movement_energy_factor()
	var hunter:bool=w.Profiles.hunts(a) and w.Entities.More.water_diet(w,a).is_empty()
	var reserve:float=65.0 if scouting else w.Birds.hunt_reserve(w,a) if hunter else 8.0
	var affordable:=floori(maxf(0.0,float(a.energy)-reserve)/maxf(0.01,cost))
	var time_steps:=floori(speed*float(w.realtime_clock_steps())*w.Motor.DT/32.0*2.0)
	return clampi(mini(affordable,time_steps),0,24 if wet else 32)

## Knowledge acquired from actual intake receipts and perceived traces.
## Never grants food or reserves a resource merely because it is remembered.
static func remember(w,a:Dictionary,kind:String,p:Vector2i)->void:
	if not w.expanded_formal_kanto or not MEMORY_AGE.has(kind) or not w.inside(p) or a.has("underground") or a.custody!="wild":return
	if not a.has("forage_search"):a.forage_search={"history":[]}
	var s:Dictionary=a.forage_search;var rows:Array=s.get("memory",[])
	rows=rows.filter(func(m):return w.minute-int(m.last)<=int(MEMORY_AGE[m.kind]))
	for m in rows:
		if m.kind==kind and w.distance(w.pos(m.cell),p)<=3:
			if w.minute-int(m.last)>=60:m.visits=mini(8,int(m.visits)+1)
			m.cell=w.xy(p);m.last=w.minute;s.memory=rows;return
	rows.append({"kind":kind,"cell":w.xy(p),"last":w.minute,"visits":1})
	if kind=="prey":w.Combat.Traits.practice(a,"observe",1)
	rows.sort_custom(func(x,y):return x.last>y.last)
	s.memory=rows.slice(0,MEMORY_LIMIT)
static func recall(w,a:Dictionary,kind:String)->Array:
	var here:Vector2i=w.pos(a.cell);var rows:Array=[]
	for m in a.get("forage_search",{}).get("memory",[]):
		var age:int=w.minute-int(m.last);var p:Vector2i=w.pos(m.cell)
		if m.kind!=kind or age<0 or age>int(MEMORY_AGE[kind]) or w.distance(here,p)>96:continue
		if w.Profiles.aquatic_resident(a) and (not w.Entities.liquid_at(w,p) or not w.Entities.Basins.supports(w,a,p)):continue
		rows.append(m)
	rows.sort_custom(func(x,y):return (float(x.visits)+1.0)/(1.0+float(w.distance(here,w.pos(x.cell)))*0.08+float(w.minute-int(x.last))/1440.0)>(float(y.visits)+1.0)/(1.0+float(w.distance(here,w.pos(y.cell)))*0.08+float(w.minute-int(y.last))/1440.0))
	return rows
static func habitat_evidence(w,a:Dictionary,p:Vector2i)->bool:
	var fed:=false;var water:=false
	for m in a.get("forage_search",{}).get("memory",[]):
		if w.distance(p,w.pos(m.cell))>12 or w.minute-int(m.last)>int(MEMORY_AGE[m.kind]):continue
		if m.kind=="food" and m.visits>=2:fed=true
		if m.kind=="water":water=true
	return fed and (water or w.Profiles.get_profile(a).get("thirst_rate",0.22)<=0.0)
static func patrol(w,a:Dictionary)->bool:
	var intent:String=w.Tribes.Strategy.region_goal(w,a)
	if intent in ["avoid","recover"]:return false
	if not w.expanded_formal_kanto or a.custody!="wild" or not w.Profiles.mobile(a) or w.Birds.dependent(a) or not w.optional_due(a,60 if w.Profiles.hunts(a) else 120) or a.hunger<10 or a.hunger>=30 or a.thirst>=35 or a.energy<78 or a.sleep_pressure>=55 or a.attached!="" or pending(a) or a.has("region_journey") or a.has("bird_hunt") or w.Defense.active(a) or w.duel_of(a.uid)!="" or not a.courtship.is_empty() or a.leisure_id!="" or not a.play_partner.is_empty() or w.Tribes.on_duty(w,a.uid):return false
	if intent not in ["expand","explore"] and not w.Profiles.hunts(a) and habitat_evidence(w,a,w.pos(a.cell)):return false
	return seek(w,a,true)

static func water_first(w,a:Dictionary)->bool:
	var profile:Dictionary=w.Profiles.get_profile(a)
	# A thirsty predator is barred from starting/continuing a hunt. Water
	# is therefore a prerequisite, not a competing optional goal.
	if w.Profiles.hunts(a) and a.thirst>=70 and not a.has("bird_hunt"):return true
	return critical_water(a,w.Profiles.Size.hunger_step(profile),float(profile.get("thirst_rate",0.22))*(0.55 if w.kanto_test_profile else 1.0))
static func critical_water(a:Dictionary,food_rate:float,water_rate:float)->bool:
	return need_deadline(float(a.thirst),water_rate)<=need_deadline(float(a.hunger),food_rate)
static func need_deadline(value:float,rate:float,limit:float=95.0)->float:
	return (limit-value)/maxf(0.01,rate)
static func supply_order(w,a:Dictionary)->Array:
	# The same time-to-deprivation and legal dependency used by live AI.
	# The caller owns actual path, resource, action-time and energy payment.
	return ["water","food"] if water_first(w,a) else ["food","water"]
static func pending(a:Dictionary)->bool:
	return a.has("rt_walk") or a.has("rt_space") or a.has("rt_air")
static func survival_moving(w,a:Dictionary)->bool:
	return w.expanded_formal_kanto and a.custody=="wild" and a.alive and a.hp>0 and not a.has("underground") and not w.Defense.active(a) and w.duel_of(a.uid)=="" and a.leisure_id=="" and a.courtship.is_empty() and a.play_partner=="" and (a.hunger>=30 or a.thirst>=48) and (pending(a) or a.target!="" or a.get("forage_search",{}).has("goal"))
static func watch_progress(w,a:Dictionary)->bool:
	var rows:Dictionary=w.get_meta("survival_progress",{})
	if not survival_moving(w,a) or a.has("rt_air") or a.activity in ["sleep","eat_leaf","eat_seed","eat_meat","drink"]:
		rows.erase(a.uid);return false
	var p:Vector3=w.Motor.point3(w,a);var old:Dictionary=rows.get(a.uid,{})
	if old.is_empty() or p.distance_to(old.point)>2.0 or float(a.hunger)<float(old.hunger)-0.5 or float(a.thirst)<float(old.thirst)-0.5:
		rows[a.uid]={"point":p,"minute":w.minute,"hunger":a.hunger,"thirst":a.thirst};w.set_meta("survival_progress",rows);return false
	if w.minute-int(old.minute)<15:return false
	rows.erase(a.uid)
	if not w.Motor.stop_stalled(w,a):return false
	if a.has("bird_hunt"):w.Birds.end_hunt(w,a,"search_blocked")
	return true
static func recover_budget(w,a:Dictionary)->bool:
	if not w.Defense.grounded(a) or pending(a):return false
	var hunter:bool=w.Profiles.hunts(a) and w.Entities.More.water_diet(w,a).is_empty()
	# Recover only enough to move to safe food during starvation; the
	# larger reserve is a hunting requirement, not a requirement to eat.
	var urgent:bool=a.hunger>=85 or a.thirst>=85
	var reserve:float=w.Birds.hunt_reserve(w,a)+18.0 if hunter else (32.0 if w.Profiles.aquatic_resident(a) else 18.0) if urgent else 22.0
	if a.energy>=reserve or (not urgent and a.energy>=12 and a.activity!="sleep" and not hunter):return false
	a.activity="sleep";w.Vitals.restore_energy(a,1.5,true);return true
## Opportunistic feeding: an omnivore does not risk injury for a meal if
## an actually reachable compatible plant meal is already at hand.
static func cheap_food(w,a:Dictionary,profile:Dictionary)->bool:
	if profile.get("meat_diet","")=="carnivore":return false
	var diet:String=profile.get("diet","")
	if diet not in ["tree","grass","seed","flower"]:return false
	var kinds:Array=[diet]
	if w.Profiles.grass_nutrition(a)>0.0 and diet!="grass":kinds.append("grass")
	var before:float=a.hunger
	for kind in kinds:
		var target:Dictionary=w.nearest(a,kind)
		if target.is_empty() or int(target.distance)>3:continue
		w.eat(a,kind,target,false)
		if pending(a) or a.hunger<before:return true
	return false
## A starving animal may stop at a real edible fruit already in contact.
## No route is started here: callers retain ownership of the paid edge.
static func emergency_contact(w,a:Dictionary)->bool:
	if a.hunger<85 or a.has("bird_hunt") or not w.SpecialFood.ready(w,a):return false
	var before:float=a.hunger
	var handled:bool=w.Entities.Berries.forage(w,a,true,true)
	if not handled:handled=w.SpecialFood.ordinary_fruit(w,a,{},1,true)
	if handled and a.hunger<before:fulfilled(a)
	return handled
## A fruit's land coordinate is not an aquatic destination. Rank only
## resources with a legal stand in the same reachable water component,
## before applying the caller's six-candidate budget. Query once per list.
static func rank_shore_fruit(w,a:Dictionary,options:Array)->Array:
	if options.is_empty():return []
	var here:Vector2i=w.pos(a.cell)
	if not w.Entities.liquid_at(w,here):return []
	# Only the stands of actual candidate food sources are queried. The
	# existing targeted BFS retains the original exact predecessor order,
	# water medium, 32-step budget and blockers; no unrelated lake area.
	var goals:Dictionary={}
	for opt in options:
		var r:Dictionary=w.resources.get(opt.id,{})
		if r.is_empty():continue
		var source:Vector2i=w.pos(r.cell)
		goals[source]=true
		for d in w.DIRS:goals[source+d]=true
	var prior:Dictionary=Reach.search(w,here,32,w.ground_blockers(a.uid),true,a,goals.keys())
	if prior.is_empty():return []
	var landing:Dictionary={};var lengths:Dictionary={here:0}
	var context:Dictionary={}
	var result:Array=[]
	for opt in options:
		var r:Dictionary=w.resources.get(opt.id,{})
		if r.is_empty():continue
		var source:Vector2i=w.pos(r.cell)
		var stands:Array=[source]
		for d in w.DIRS:stands.append(source+d)
		var legal:Array=[]
		for q in stands:
			if not prior.has(q) or not w.Entities.Basins.supports(w,a,q):continue
			if q==here:
				if not w.SpecialFood.nearby(w,a,source):continue
			else:
				if not landing.has(q):
					if context.is_empty():context=w.SpatialMotion.landing_search_context(w,a)
					landing[q]=w.SpatialMotion.landing_clear(w,a,q,context)
				if not landing[q]:continue
			if not lengths.has(q):lengths[q]=Reach.path_from(prior,here,q).size()
			legal.append({"goal":q,"length":int(lengths[q])})
		if legal.is_empty():continue
		legal.sort_custom(func(x,y):return x.length<y.length)
		var row:Dictionary=opt.duplicate()
		row.shore_goals=legal.map(func(v):return v.goal)
		row.score=float(opt.score)*(1.0+float(opt.get("distance",w.distance(here,source))))/(1.0+float(legal[0].length))
		result.append(row)
	return result
static func nutrition_job(w,a:Dictionary,local_only:bool=false,allow_explore:bool=true)->bool:
	if not w.expanded_formal_kanto or not a.alive or a.is_egg or a.hp<=0 or w.Birds.dependent(a) or w.Defense.active(a) or w.duel_of(a.uid)!="" or a.has("containment") or a.has("underground"):return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	var diet:String=profile.get("diet","")
	# Root assimilation is one food transaction, not an exclusive AI.
	if diet=="root_light" and (a.hunger>=15 or a.thirst>=20):
		if w.SpecialFood.forage(w,a):return true
	var wet:bool=w.Profiles.aquatic_resident(a)
	var hunter:bool=w.Profiles.hunts(a)
	var large_grazer:bool=diet in ["grass","tree"] and w.Profiles.Size.food_demand(a,profile)>=6.0
	var food_due:bool=a.hunger>=(30 if large_grazer else 25 if w.SpecialFood.supports(a) else 45) or hunter and a.hunger>=30 or a.has("bird_hunt")
	if wet:food_due=food_due or w.Entities.More.water_food_due(w,a)
	var water_due:bool=a.thirst>=60 or hunter and a.thirst>=48
	if not food_due and not water_due:return false
	# Preserve active cooperative and trainer work until actual emergency.
	if (not a.courtship.is_empty() or a.leisure_id!="" or a.play_partner!="" or w.Tribes.on_duty(w,a.uid)) and a.hunger<70 and a.thirst<75:return false
	if a.hunger>=70 or a.thirst>=75:
		w.Social.cancel(w,a);w.Leisure.remove(w,a,"survival_need");w.Courtship.cancel(w,a,"survival_need")
	var first_water:bool=water_due and (not food_due or water_first(w,a))
	for i in range(2):
		var water:bool=first_water if i==0 else not first_water
		if water:
			if not water_due:continue
			if a.has("bird_hunt"):w.Birds.end_hunt(w,a,"water_priority")
			var before:float=a.thirst
			w.drink(a,{},false)
			if pending(a) or a.thirst<before:return true
		else:
			if not food_due:continue
			var before:float=a.hunger
			if a.has("bird_hunt") and w.Birds.hunt_tick(w,a):return true
			if (hunter or profile.get("meat_diet","") in ["carnivore","omnivore","scavenger"]) and w.Meat.forage(w,a):return true
			# A reachable fruit is safer than desperate hunting or a long
			# swimming expedition. Preserve ordinary preferred diets.
			if emergency_contact(w,a):return true
			var local_fruit_tried:bool=a.hunger>=70
			if local_fruit_tried and w.Entities.Berries.forage(w,a,true):return true
			if a.hunger>=85 and w.SpecialFood.ordinary_fruit(w,a,{},3,true):return true
			if wet and w.Entities.More.forage_water(w,a):return true
			if diet=="mineral" and w.SpecialFood.forage(w,a):return true
			# Preserve preferred prey/mineral/aquatic food. Nearby berries
			# are valuable to every species, including obligate hunters.
			var fruit_local:bool=local_only or hunter and a.hunger<65
			if not (local_fruit_tried and fruit_local) and w.Entities.Berries.forage(w,a,fruit_local):return true
			if a.hunger>=85 and w.SpecialFood.ordinary_fruit(w,a,{},3 if local_only else 24):return true
			if not wet and hunter and cheap_food(w,a,profile):return true
			# A hunt cannot begin below the existing energy gate. Rest before
			# searching, not after an energy-wasting failed expedition.
			# Do not return from an unsuccessful food attempt merely to sleep;
			# a real nearby drink may enable the next hunt. Rest after both.
			if hunter and w.Birds.hunt_tick(w,a,not local_only):return true
			if wet:continue
			if w.SpecialFood.supports(a):
				if w.SpecialFood.forage(w,a):return true
			elif diet=="waste":
				if w.Waste.forage(w,a):return true
			elif diet in ["tree","grass","seed","flower"]:
				if diet=="tree" and w.Profiles.capability(a,"grazes"):
					var q:Dictionary=w.nearest(a,"grass")
					if not q.is_empty() and int(q.distance)<=3:w.eat(a,"grass",q,false)
				if not pending(a) and a.hunger>=before:w.eat(a,diet,{},false)
				if pending(a) or a.hunger<before:return true
			if not wet and a.hunger>=40 and w.Profiles.grass_nutrition(a)>0.0:
				w.eat(a,"grass",{},false)
			if pending(a) or a.hunger<before:return true
	if local_only or not allow_explore:return false
	# Both actual intake attempts failed. Recover or explore with the same
	# physical motor, never return a fictitious meal.
	if recover_budget(w,a):return true
	if seek(w,a):return true
	a.activity="search_failed";return true

static func follow(w,a:Dictionary,goal:Vector2i,shared_query:Dictionary={})->bool:
	if pending(a) or not w.Profiles.mobile(a) or a.energy<12 or w.Defense.active(a) or w.duel_of(a.uid)!="" or not a.courtship.is_empty() or a.leisure_id!="":return false
	var here:Vector2i=w.pos(a.cell)
	if here==goal and w.Defense.grounded(a):return false
	var flying:bool=w.Profiles.flies(a)
	var wet:bool=w.Profiles.aquatic_resident(a)
	if shared_query.get("resident_supply",false):Reach.supply_mask(w,a,shared_query)
	var shared:bool=not shared_query.is_empty() and shared_query.get("uid","")==a.uid and shared_query.get("minute",-1)==w.minute and shared_query.get("start",Vector2i(-1,-1))==here and (w.space_segments.is_empty() or shared_query.get("resident_supply",false))
	var queued:=false
	if not flying and not w.Profiles.hovers(a) and a.attached=="" and not wet:
		var cached:Dictionary=w.journey_paths.get(a.uid,{})
		if cached.get("action","")=="forage" and cached.get("goal",[])==w.xy(goal):
			queued=w.advance_route(a,cached,"crawl")
		if not queued:
			var blocked:Dictionary=shared_query.blocked if shared else w.ground_blockers(a.uid)
			if not shared:blocked.merge(w.SpatialMotion.ground_mask(w,a,true),true)
			var path:Array=Reach.query_ground_route(w,a,here,goal,blocked,shared_query) if shared else w.route(here,goal,false,blocked)
			if shared:shared_query.route_plan={"uid":a.uid,"minute":w.minute,"start":here,"goal":goal,"id":"","path":path,"blocked":blocked}
			if not path.is_empty() and w.Motor.queue_ground(w,a,path[0],"crawl"):
				w.remember_route(a,path,{"resource":"","goal":w.xy(goal),"action":"forage"})
				queued=true
	if not queued:
		if wet:
			var cached:Dictionary=w.journey_paths.get(a.uid,{})
			if cached.get("action","")=="forage_water" and cached.get("goal",[])==w.xy(goal):
				queued=w.advance_route(a,cached,"swim")
			if not queued:
				var prior:Dictionary=shared_query.get("water_prior",{}) if shared else {}
				if not prior.has(goal):prior=Reach.water_routes(w,here,w.ground_blockers(a.uid),32,a)
				var path:Array=Reach.path_from(prior,here,goal)
				if not path.is_empty() and w.Motor.queue_ground(w,a,path[0],"swim"):
					w.remember_route(a,path,{"resource":"","goal":w.xy(goal),"action":"forage_water"})
					queued=true
		else:
			w.approach(a,{"id":"","goal":goal},"fly" if flying else "crawl",shared_query if shared else {})
			queued=pending(a)
	if not queued:return false
	var job:Dictionary=a.get("rt_walk",a.get("rt_space",{}))
	if job.is_empty():return true
	if job.get("activity",job.get("action","")) in ["crawl","game_search","swim","fly","hover","rock_climb"]:
		# Every low-level caller gets the same durable ownership contract.
		if not a.has("forage_search"):a.forage_search={"history":[]}
		var search:Dictionary=a.forage_search
		if not valid_cell(w,search.get("goal")) or w.pos(search.goal)!=goal:
			abandon(a);search.goal=w.xy(goal);search.until=w.minute+TIMEOUT
		job.forage_goal=w.xy(goal);a.target=""
	return true

# On an already-paid route, only a resource at this physical contact
# may take over. A newly scored distant resource must wait for the next
# decision boundary, otherwise two navigation owners can oscillate.
static func contact_intake(w,a:Dictionary)->bool:
	var old_hunger:float=a.hunger;var old_thirst:float=a.thirst
	if a.thirst>=60:
		var t:Dictionary=w.nearest_search(a,"water",true,0)
		if not t.is_empty():
			w.drink(a,t,false)
			if pending(a) or a.thirst<old_thirst:return true
	if a.hunger>=30:
		if w.Entities.Berries.forage(w,a,true,true) or w.SpecialFood.ordinary_fruit(w,a,{},1,true):return true
		var diet:String=w.Profiles.get_profile(a).get("diet","")
		var kinds:Array=[diet] if diet in ["tree","flower","seed","grass"] else []
		if w.Profiles.grass_nutrition(a)>0.0 and not "grass" in kinds:kinds.append("grass")
		for kind in kinds:
			var t:Dictionary=w.nearest_search(a,kind,true,0)
			if t.is_empty():continue
			w.eat(a,kind,t,false)
			if pending(a) or a.hunger<old_hunger:return true
	return false

static func continue_search(w,a:Dictionary,job:Dictionary)->void:
	if job.get("returning",false) or not a.alive or a.hp<=0 or pending(a) or a.target!="" or w.Defense.active(a) or w.duel_of(a.uid)!="" or not a.courtship.is_empty() or a.leisure_id!="":return
	var search:Dictionary=a.get("forage_search",{})
	if search.has("refuge"):
		w.Entities.Thermal.refuge_progress(w,a)
		return
	if a.species_id=="HUMAN" and not a.has("region_journey") and w.HumanNPC.available(w,a) and w.HumanNPC.Brain.need_goal(a)!="":
		# Preserve paid position and memory; native human decisions own
		# the next meal, including carried supplies and seeds.
		abandon(a);w.journey_paths.erase(a.uid);a.human_due=mini(int(a.human_due),w.minute)
		return
	if search.get("patrol",false):
		if a.hunger>=30 or a.thirst>=35 or a.energy<65:abandon(a);return
	elif a.hunger<(18 if w.Profiles.aquatic_resident(a) else 25 if w.SpecialFood.supports(a) else 30) and a.thirst<48:return
	if not valid_cell(w,search.get("goal")) or not valid_cell(w,job.forage_goal) or w.pos(search.goal)!=w.pos(job.forage_goal) or w.minute>=int(search.get("until",0)):return
	var goal:Vector2i=w.pos(job.forage_goal)
	# A long search can traverse several cells per biology tick. Its normal
	# once-per-tick intake probe can miss the only edible fruit on the way.
	# Admit at most four contact-only checks at distinct physical cells,
	# including the final cell. A real local meal can supersede migration.
	if w.expanded_formal_kanto and a.hunger>=85 and not search.get("patrol",false) and not a.has("bird_hunt"):
		var rows:Dictionary=w.get_meta("forage_emergency_probe",{})
		var at:Vector2i=w.pos(a.cell);var probe:Dictionary=rows.get(a.uid,{})
		if probe.get("minute",-1)!=w.minute:probe={"minute":w.minute,"cell":at,"count":0}
		if int(probe.count)<4 and (int(probe.count)==0 or at!=probe.cell):
			probe.cell=at;probe.count+=1;rows[a.uid]=probe;w.set_meta("forage_emergency_probe",rows)
			if emergency_contact(w,a):
				if a.has("region_journey"):
					var old:Dictionary=a.region_journey
					a.erase("region_journey");abandon(a)
					w.event("regional_migration_reconsidered",a.uid,{"to":old.to,"supply":"contact_food"})
				return
	# A completed physical edge is a new observation point. The search
	# owner may hand over to a real hunt, rather than walking past a meal
	# until the entire old exploration route finishes. Bounded to four
	# spatially separated probes per actual biological tick.
	if w.expanded_formal_kanto and not a.has("bird_hunt") and w.Birds.hunt_ready(w,a):
		var probes:Dictionary=w.get_meta("forage_hunt_probe",{})
		var at:Vector2i=w.pos(a.cell);var probe:Dictionary=probes.get(a.uid,{})
		if probe.get("minute",-1)!=w.minute:probe={"minute":w.minute,"cell":at,"count":0}
		if int(probe.count)<4 and (int(probe.count)==0 or w.distance(at,probe.cell)>=4):
			probe.cell=at;probe.count+=1;probes[a.uid]=probe;w.set_meta("forage_hunt_probe",probes)
			if w.Birds.hunt_tick(w,a,false):
				if a.has("region_journey"):
					var old:Dictionary=a.region_journey
					a.erase("region_journey")
					w.event("regional_migration_reconsidered",a.uid,{"to":old.to,"supply":"local_hunt"})
				abandon(a);return
	if goal==w.pos(a.cell) and w.Defense.grounded(a):
		w.journey_paths.erase(a.uid)
		if search.get("patrol",false):remember(w,a,"scout",goal);abandon(a)
		return
	# A single bounded probe per biological tick can pick up nearby food or
	# water before continuing the long search. Preserve explicit hunt and
	# migration owners rather than recursively restarting them.
	if not search.get("patrol",false) and not a.has("region_journey") and not a.has("bird_hunt"):
		var probes:Dictionary=w.get_meta("forage_intake_probe",{})
		if int(probes.get(a.uid,-1))!=w.minute:
			probes[a.uid]=w.minute;w.set_meta("forage_intake_probe",probes)
			if contact_intake(w,a):return
			if recover_budget(w,a):return
	# One existing goal only. A new search or feeding still belongs to
	# the biological decision, not a high-frequency movement callback.
	# Search expeditions must not spend the reserve required for a real hunt.
	if w.Profiles.hunts(a) and w.Entities.More.water_diet(w,a).is_empty() and a.hunger>=30 and a.energy<=w.Birds.hunt_reserve(w,a)+2.0 and not a.has("bird_hunt") and w.Defense.grounded(a):
		# Recovery is credited by the next biological tick, not repeatedly
		# by movement callbacks. Pause without throwing away paid movement.
		a.activity="sleep";return
	if not valid_cell(w,a.get("forage_search",{}).get("goal")):return
	if not follow(w,a,goal):
		reject(w,a,"",goal,"continuation_blocked");abandon(a)

static func navigate_to(w,a:Dictionary,goal:Vector2i,resource:String="",query:Dictionary={})->bool:
	if pending(a) or not w.inside(goal) or rejected(w,a,"",goal):return false
	if not a.has("forage_search"):a.forage_search={"history":[]}
	var search:Dictionary=a.forage_search
	if search.get("patrol",false) or not valid_cell(w,search.get("goal")) or w.pos(search.goal)!=goal:
		abandon(a)
		search.goal=w.xy(goal);search.until=w.minute+TIMEOUT
	if follow(w,a,goal,query):
		if resource!="":search.resource=resource
		else:search.erase("resource")
		return true
	reject(w,a,"",goal,"navigation_admission");abandon(a)
	return false

## The search only consumes eight nearest visible resource clues. Rank
## stocked candidates before expensive ray tests, with a deterministic
## tie key; never reduce the actual sensor radius or path budget.
static func nearest_visible_clues(w,a:Dictionary,here:Vector2i,rows:Array,limit:int=8)->Array:
	var ranked:Array=[];var seen:Dictionary={}
	for q in rows:
		if seen.has(q):continue
		seen[q]=true
		ranked.append({"cell":q,"d":w.distance(here,q)})
	ranked.sort_custom(func(x,y):return x.d<y.d if x.d!=y.d else (x.cell.y<y.cell.y if x.cell.y!=y.cell.y else x.cell.x<y.cell.x))
	var out:Array=[];var eye:Vector3=w.Birds.Life.eye(w,a)
	for row in ranked:
		var q:Vector2i=row.cell
		if not w.Habitat.sight_clear(w,eye,Vector3(q.x*32,q.y*32,8)):continue
		out.append(q)
		if out.size()>=limit:break
	return out

static func seek(w,a:Dictionary,scouting:bool=false)->bool:
	if not w.expanded_formal_kanto or not w.Profiles.mobile(a) or a.has("rt_space") or a.has("rt_walk") or a.has("rt_air") or a.has("underground") or w.duel_of(a.uid)!="" or w.Defense.active(a): return false
	if a.energy<12: return false
	if a.attached!="":
		var before:String=a.attached
		w.approach(a,{},"fly" if w.Profiles.flies(a) else "crawl")
		return a.has("rt_space") or a.has("rt_walk") or a.attached!=before
	if not a.has("forage_search"): a.forage_search={"history":[]}
	var s:Dictionary=a.forage_search
	var here:Vector2i=w.pos(a.cell)
	if s.has("goal") and bool(s.get("patrol",false))!=scouting:abandon(a)
	if s.has("goal") and (w.pos(s.goal)==here or w.minute>=int(s.until)):
		if not scouting:reject(w,a,"",w.pos(s.goal),"search_without_intake")
		abandon(a)
	var wet:bool=w.Profiles.aquatic_resident(a)
	var flying:bool=w.Profiles.flies(a)
	var radius:=travel_radius(w,a,scouting)
	if radius<(1 if a.hunger>=85 or a.thirst>=85 else 3):return false
	if s.has("goal"):
		var existing:Vector2i=w.pos(s.goal)
		if follow(w,a,existing):return true
		reject(w,a,"",existing,"search_admission");abandon(a);return false
	# Paired exactness is established, but rendered P95 did not improve.
	# Keep this read-only context path opt-in until its producer is persistent.
	var shared:bool=w.get_meta("shared_search_context",false) and w.spatial_motion_enabled and not flying and not wet and w.space_segments.is_empty()
	var query:Dictionary={"uid":a.uid,"minute":w.minute,"start":here} if shared else {}
	var admission:Dictionary=w.SpatialMotion.admission_view(w,a,true) if shared else {}
	if not admission.is_empty():query.admission=admission
	var blocked:Dictionary=admission.blockers.duplicate() if admission.has("blockers") else w.ground_blockers(a.uid)
	if w.spatial_motion_enabled and not flying and not wet:
		blocked.merge(w.SpatialMotion.ground_mask(w,a,true,Rect2i(),query),true)
	if shared:query.blocked=blocked
	var prior:Dictionary={}
	if wet: prior=Reach.water_routes(w,here,blocked,radius,a)
	if not s.has("goal"):
		var candidates:Dictionary={}
		if wet: candidates=prior
		elif flying:
			for y in range(-radius,radius+1):
				for x in range(-radius,radius+1):
					var p:=here+Vector2i(x,y)
					if absi(x)+absi(y)<=radius and w.walkable(p) and not blocked.has(w.key(p)): candidates[p]=true
		else: candidates=Reach.distances(w,here,radius,blocked)
		var best:=Vector2i(-1,-1); var score:=-INF
		var hunt_habitats:Array=[]
		var goal_habitats:Array=[]
		var raw_habitats:Array=[]
		var profile:Dictionary=w.Profiles.get_profile(a)
		var perception=w.Birds.Life.Perception
		var sight_cells:int=ceili(perception.range_px(w,a)/32.0)
		var clue_radius:int=mini(64,sight_cells)
		var scent_cells:int=ceili(perception.range_px(w,a,"scent")/32.0)
		var water_due:bool=a.thirst>=(55 if w.Profiles.hunts(a) else 60) and (a.hunger<35 or water_first(w,a))
		if scouting and not w.Profiles.aquatic_resident(a) and a.thirst>=20 and recall(w,a,"water").is_empty():water_due=true
		var kinds:Array=["water"] if water_due else [str(profile.get("diet",""))]
		# Hunters know the habitat of prey, not its concealed coordinates.
		# Search real nearby feeding habitat when no fresh tracks are found.
		if not water_due and w.Profiles.hunts(a):kinds=["aquatic"] if wet else ["grass","seed","flower","tree"]
		if wet and not water_due and not w.Entities.More.water_diet(w,a).is_empty():kinds=["aquatic"]
		if not water_due and profile.get("diet")=="fruit":kinds=["shrub","tree"]
		if not water_due and profile.get("diet")=="mineral":kinds=["ore","rock","shrub","berry"]
		if not water_due and not wet and a.hunger>=70:
			for kind in ["shrub","berry"]:
				if not kind in kinds:kinds.append(kind)
		if not water_due and w.Profiles.grass_nutrition(a)>0.0 and not "grass" in kinds:kinds.append("grass")
		if water_due and not wet:
			for q in w.indexed_banks(here,clue_radius):
				if w.distance(here,q)<3 or w.distance(here,q)>clue_radius:continue
				if w.Entities.Basins.bank_owners(w,q).any(func(id):return w.resources[id].stock>0):raw_habitats.append(q)
		for kind in kinds:
			if kind=="water" and not wet:continue
			for id in w.indexed_resource_ids(kind,here,clue_radius):
				var resource:Dictionary=w.resources[id]
				var stock:float=float(resource.stock)
				if kind=="shrub" or (kind=="tree" and profile.get("diet")=="fruit" and not water_due):stock=float(resource.get("environment",{}).get("products",{}).get("fruit",0))
				if stock<=0:continue
				if wet and not w.Entities.More.water_diet(w,a).is_empty() and not w.Entities.More.water_food_compatible(w,a,resource):continue
				var q:Vector2i=w.pos(resource.cell)
				if w.distance(here,q)>clue_radius or w.distance(here,q)<3:continue
				raw_habitats.append(q)
		goal_habitats=nearest_visible_clues(w,a,here,raw_habitats)
		if w.Profiles.hunts(a) and (a.hunger>=35 or scouting) and not water_due:
			# Previously recorded footprints are genuine local clues, not
			# hidden prey positions. Follow only visible, fresh traces.
			for kind in ["mud","sand","litter"]:
				for id in w.indexed_resource_ids(kind,here,16):
					var resource:Dictionary=w.resources[id]
					var trace:Dictionary=resource.get("environment",{}).get("track",{})
					if not w.Entities.Thermal.fresh(resource,w.minute):continue
					var q:Vector2i=w.pos(resource.cell)
					if w.distance(here,q)>16 or not w.Profiles.prey_for(a,{"species_id":trace.species}):continue
					if not w.Habitat.sight_clear(w,w.Motor.point3(w,a),Vector3(q.x*32,q.y*32,0)):continue
					var direction:Vector2i={2:Vector2i.DOWN,4:Vector2i.LEFT,6:Vector2i.RIGHT,8:Vector2i.UP}.get(int(trace.direction),Vector2i.ZERO)
					var clue:Vector2i=q+direction*2
					if w.inside(clue):hunt_habitats.append(clue);remember(w,a,"prey",q)
			for family in w.home_ranges:
				var row:Dictionary=w.home_ranges[family]
				if not row.claimed:continue
				var known:Vector2i=w.pos(row.center)
				if w.distance(here,known)>64 or w.distance(here,known)<4:continue
				if w.distance(here,known)<=16 and w.Habitat.sight_clear(w,w.Motor.point3(w,a),Vector3(known.x*32,known.y*32,8)) and w.Profiles.FAMILY.keys().any(func(id):return w.Profiles.FAMILY[id].get("tribe_family","")==family and w.Profiles.prey_for(a,{"species_id":id})):
					hunt_habitats.append(known)
			for q in perception.scent_clues(w,a):
				if w.distance(here,q)>=2:hunt_habitats.append(q)
			for b in perception.candidates(w,a,w.Birds.Life.hunt_radius(w,a)):
				if b.alive and w.Profiles.prey_for(a,b) and perception.direct(w,a,b):
					var q:Vector2i=w.pos(b.cell)
					if w.distance(here,q)>=3:hunt_habitats.append(q);remember(w,a,"prey",q)
			for b in w.Rodents.scent_candidates(w,here,scent_cells):
				if not b.alive or not w.Profiles.prey_for(a,b):continue
				for mark in b.get("rodent_scent",[]).slice(-3):
					var q:Vector2i=w.pos(mark.cell)
					if w.distance(here,q)>scent_cells or w.minute-int(mark.minute)>180:continue
					if w.Rodents.scent_strength(w,a,b)>=0.035:hunt_habitats.append(q);remember(w,a,"prey",q);break
		# A remembered location may be depleted. Intake still checks actual
		# stock on arrival; failed visits are penalized by existing history.
		for m in recall(w,a,"water" if water_due else "food").slice(0,4):
			var q:Vector2i=w.pos(m.cell)
			if w.distance(here,q)>=3:goal_habitats.append(q)
		if w.Profiles.hunts(a) and not water_due:
			for m in recall(w,a,"prey").slice(0,4):
				var q:Vector2i=w.pos(m.cell)
				if w.distance(here,q)>=3:hunt_habitats.append(q)
		# Keep the bounded search's cost independent of distant resource count.
		goal_habitats.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		goal_habitats=goal_habitats.slice(0,8)
		hunt_habitats.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		hunt_habitats=hunt_habitats.slice(0,8)
		var clue:=Vector2i(-1,-1)
		var clue_score:=INF
		for q in goal_habitats+hunt_habitats:
			# A recent prey track or established prey territory is a much
			# stronger lead than the nearest generic patch of vegetation.
			# Previously a nearby blade of grass always won this comparison.
			var cost:float=w.distance(here,q)*(0.35 if q in hunt_habitats else 1.0)
			for old in s.history:
				if w.distance(w.pos(old),q)<=4:cost+=24.0
			if w.Profiles.hunts(a) and not water_due and not q in hunt_habitats and w.distance(here,q)<radius/2:continue
			if cost<clue_score:clue=q;clue_score=cost
		var recent_scouts:Array=recall(w,a,"scout") if scouting else []
		# For an empty resource ID the rejection predicate is exactly
		# membership in currently rejected cells. Convert once per query.
		var rejected_cells:Dictionary={}
		for row in failures(a):
			if int(row.until)>w.minute:rejected_cells[w.pos(row.cell)]=true
		var visited:Array[Vector2i]=[]
		for old in s.history:visited.append(w.pos(old))
		for old in recent_scouts:visited.append(w.pos(old.cell))
		var clue_weight:float=7.0+5.0*perception.recognition(a)
		var clue_distance:int=w.distance(here,clue) if clue.x>=0 else 0
		var minimum:int=mini(3,radius)
		for p in candidates:
			var d:int=w.distance(here,p)
			if d<minimum or p==w.player_obstacle or rejected_cells.has(p): continue
			var novelty:float=radius
			for old in visited:novelty=minf(novelty,float(w.distance(old,p)))
			var value:float=novelty*4.0+d+float(posmod(w.Entities.hash_cell(w,p,int(a.personal_id)%997),100))/100.0
			# Avoid walking along the perimeter merely because migration
			# previously drew the animal there. Actual exits use their own job.
			value-=maxf(0.0,8.0-float(mini(mini(p.x,p.y),mini(w.map_width-1-p.x,w.map_height-1-p.y))))*3.0
			if clue.x>=0:
				value+=float(clue_distance-w.distance(p,clue))*clue_weight
				value-=float(w.distance(p,clue))*0.1
			if value>score: score=value; best=p
		if best.x<0: return false
		s.goal=w.xy(best); s.until=w.minute+TIMEOUT
		if scouting:s.patrol=true
		w.event("forage_patrol_started" if scouting else "forage_search_started",a.uid,{"goal":s.goal.duplicate()})
	var goal:Vector2i=w.pos(s.goal)
	if wet:query={"uid":a.uid,"minute":w.minute,"start":here,"water_prior":prior}
	if follow(w,a,goal,query):return true
	reject(w,a,"",goal,"search_admission");abandon(a)
	return false
