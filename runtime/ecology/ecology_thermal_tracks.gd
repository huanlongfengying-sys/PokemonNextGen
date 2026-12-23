extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## Thermal exposure, real movement tracks and underwater visibility.
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
static func physiology(a:Dictionary)->Dictionary:
	return Profiles.get_profile(a).thermal
static func insect(a:Dictionary)->bool:
	return float(physiology(a).ambient_weight)==1.0
static func optimum(a:Dictionary)->float:
	return float(physiology(a).optimum)
static func ambient(w,a:Dictionary)->float:
	var t:=Climate.air_temperature(w)
	if a.has("underground"): return Climate.cave_temperature(w,a.underground.cave)+minf(15.0,float(w.AmbientTransport.node_amount(w,w.AmbientTransport.cave_key(w,a.underground.cave,w.pos(a.underground.cell)),"heat"))/60.0)
	var p:Vector3=w.Motor.point3(w,a)
	var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	if p.z<=16.0:t=w.Entities.Buildings.local_temperature(w,cell,t)
	var extra:=minf(15.0,float(w.AmbientTransport.amount(w,cell,"heat"))/60.0)
	if w.water_cells.has(w.key(cell)) and p.z<=0 and (Profiles.aquatic_resident(a) or p.z<0 or not w.Entities.Buildings.water_support(w,cell,w.resources)): return (lerpf(17.0,float(Climate.daily(w).temperature),0.35) if not w.Entities.frozen_at(w,cell) else 2.0)+extra
	t=terrain_air(w,cell,t,p.z)
	if a.attached!="" or w.Defense.concealed(w,a): t=lerpf(t,22.0,0.45)
	return t+minf(15.0,float(w.AmbientTransport.node_amount(w,w.AmbientTransport.air_key(w,cell),"heat"))/60.0) if p.z>16.0 else t+extra
static func valid(a:Dictionary)->bool:
	if not a.has("body_temperature"): return true
	var v:Variant=a.body_temperature
	return (v is int or v is float) and is_finite(float(v)) and v>=0 and v<=55
static func tick(w,a:Dictionary)->void:
	if not w.environment_enabled or not a.alive: return
	var ideal:=optimum(a); var air:=ambient(w,a)
	var traits:=physiology(a)
	var target:=lerpf(ideal,air,float(traits.ambient_weight))
	if a.activity in ["crawl","fly","swim","lunge","race_run","race_fly"]: target+=1.0
	a.body_temperature=snappedf(clampf(lerpf(float(a.get("body_temperature",ideal)),target,float(traits.exchange)),0.0,55.0),0.001)
	var deviation:=absf(float(a.body_temperature)-ideal)
	var limit:float=w.Combat.Traits.thermal_exposure(a,float(a.body_temperature)-ideal,float(traits.tolerance))
	if deviation>limit:
		NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-0.1))
		a.stress=minf(100.0,float(a.stress)+0.1)
		if deviation>limit+7: Vitals.harm(w,a,0.1)
# Thermal risk reuses the actual body temperature, not random disasters.
static func weather_risk(w,a:Dictionary)->bool:
	if not a.has("body_temperature") or not Profiles.mobile(a) or Profiles.aquatic_resident(a) or a.get("custody","")!="wild":return false
	if absf(float(a.body_temperature)-optimum(a))<=float(physiology(a).tolerance)+w.Combat.Traits.thermal_bonus(a,float(a.body_temperature)-optimum(a)):return false
	return Climate.daily(w).weather in ["storm","blizzard","snow","rain"]
# Shared route ownership: non-tree refuges use the existing saved
# navigation goal, not a second motor or an extra simulation pass.
static func terrain_air(w,p:Vector2i,t:float,z:float)->float:
	var r:Dictionary=w.resources.get(w.resource_at(p),{})
	if r.get("kind")=="sand":t+=4.0 if t>20 else -2.0
	if r.get("kind")=="lava" and int(r.stock)>0 and z<=16.0:t+=minf(45.0,float(r.stock))
	if r.get("kind")=="vent" and int(r.stock)>0 and z<=16.0:t+=minf(30.0,float(r.stock))
	if r.get("kind")=="spring" and int(r.environment.variant)==1 and r.stock>0 and z<=16.0:t=maxf(t,38.0)
	if r.get("kind") in ["mud","litter","humus"]:t=lerpf(t,20.0,0.4)
	return t
static func ground_air(w,p:Vector2i)->float:
	var t:float=w.Entities.Buildings.local_temperature(w,p,Climate.air_temperature(w))
	return terrain_air(w,p,t,0.0)+minf(15.0,float(w.AmbientTransport.amount(w,p,"heat"))/60.0)
static func refuge_site_valid(w,a:Dictionary,r:Dictionary,goal:Vector2i)->bool:
	if r.get("kind")=="ground":
		var site:Dictionary=w.resources.get(r.id,{})
		return site.get("kind","") in ["litter","humus","mud","structure"] and w.pos(site.cell)==goal and w.walkable(goal) and not w.water_cells.has(w.key(goal))
	if r.get("kind")!="cave" or not w.caves.has(r.id):return false
	var c:Dictionary=w.caves[r.id];var i:int=r.portal
	if c.kind=="interior":return false
	if i<0 or i>=c.portals.size():return false
	var e:Dictionary=c.portals[i]
	return e.open and not e.get("aquatic",false) and w.pos(e.surface)==goal and w.Caves.required_width(a)<=float(e.width) and w.Caves.fits(c,w.pos(e.inside),w.Caves.required_width(a))
static func refuge_progress(w,a:Dictionary)->bool:
	var search:Dictionary=a.get("forage_search",{})
	if not search.has("refuge"):return false
	var r:Dictionary=search.refuge;var goal:Vector2i=w.pos(search.goal)
	if w.minute>=int(search.until) or a.hunger>=85 or a.thirst>=85 or a.energy<12 or w.Defense.active(a) or w.duel_of(a.uid)!="" or not refuge_site_valid(w,a,r,goal):
		w.FoodSearch.abandon(a);return false
	if w.FoodSearch.pending(a):return true
	if w.pos(a.cell)==goal and w.Defense.grounded(a):
		if r.kind=="cave" and not w.Caves.enter(w,a,r.id,int(r.portal)):
			w.FoodSearch.abandon(a);return false
		a.activity="rest"
		w.event("weather_refuge_reached",a.uid,{"refuge":r.duplicate(),"cell":w.xy(goal)})
		w.FoodSearch.abandon(a);return true
	if w.FoodSearch.follow(w,a,goal):return true
	w.FoodSearch.abandon(a);return false
static func choose_refuge(w,a:Dictionary)->bool:
	var here:Vector2i=w.pos(a.cell);var ideal:=optimum(a)
	var origin_error:=absf(ambient(w,a)-ideal)
	var choices:Array=[]
	if w.caves_enabled and (Profiles.capability(a,"cave_refuge") or w.Caves.residence(a)) and (not Profiles.flies(a) or Profiles.digs(a) or w.Caves.residence(a)):
		for c in w.caves.values():
			if c.kind=="interior":continue
			for i in range(c.portals.size()):
				var e:Dictionary=c.portals[i];var p:Vector2i=w.pos(e.surface)
				var d:int=w.distance(here,p)
				if d>8:continue
				var r:Dictionary={"kind":"cave","id":c.id,"portal":i}
				if not refuge_site_valid(w,a,r,p):continue
				var cave_air:=Climate.cave_temperature(w,c.id)
				var improvement:=origin_error-absf(cave_air-ideal)
				if improvement>=1.0 and w.SpatialMotion.landing_clear(w,a,p) and not w.Caves.occupied(w,c.id,w.pos(e.inside),a.uid):choices.append({"refuge":r,"goal":p,"score":improvement-d*0.25})
	for kind in ["litter","humus","mud","structure"]:
		for id in w.indexed_resource_ids(kind,here,8):
			var p:Vector2i=w.pos(w.resources[id].cell);var d:int=w.distance(here,p)
			if d>8 or d==0:continue
			var r:Dictionary={"kind":"ground","id":id,"portal":-1}
			if not refuge_site_valid(w,a,r,p):continue
			var improvement:=origin_error-absf(ground_air(w,p)-ideal)
			if improvement>=1.0:choices.append({"refuge":r,"goal":p,"score":improvement-d*0.25})
	choices.sort_custom(func(x,y):return x.score>y.score)
	for choice in choices.slice(0,4):
		var r:Dictionary=choice.refuge;var p:Vector2i=choice.goal
		if w.FoodSearch.rejected(w,a,r.id,p):continue
		w.FoodSearch.abandon(a)
		if not a.has("forage_search"):a.forage_search={"history":[]}
		a.forage_search.goal=w.xy(p);a.forage_search.until=w.minute+w.FoodSearch.TIMEOUT;a.forage_search.refuge=r
		if refuge_progress(w,a):
			w.event("weather_escape_started",a.uid,{"weather":Climate.daily(w).weather,"cell":w.xy(here),"goal":w.xy(p),"refuge":r})
			return true
	return false
static func fire_escape(w,a:Dictionary)->bool:
	if w.ambient_energy.is_empty():return false
	var p:Vector2i=w.pos(a.cell)
	var heat:int=w.AmbientTransport.amount(w,p,"heat")
	if heat<w.AmbientTransport.IGNITION_HEAT:return false
	if not Profiles.mobile(a) or a.get("custody","")!="wild" or a.has("underground") or a.energy<12 or w.FoodSearch.pending(a) or a.attached!="" or w.Birds.dependent(a) or w.Rodents.dependent(a) or w.Tribes.on_duty(w,a.uid):return false
	w.Defense.remember_hazard(w,a,p,"fire")
	var candidates:Array=[]
	for d in w.DIRS:
		var q:Vector2i=p+d
		if not w.inside(q) or not w.Entities.surface_passable(w,a,q):continue
		var other:int=w.AmbientTransport.amount(w,q,"heat")
		if other<heat:candidates.append({"goal":q,"heat":other})
	candidates.sort_custom(func(x,y):return x.heat<y.heat)
	for row in candidates.slice(0,2):
		if w.FoodSearch.navigate_to(w,a,row.goal):
			w.event("fire_escape_started",a.uid,{"cell":w.xy(p),"goal":w.xy(row.goal),"heat":heat})
			return true
	return false
static func weather_escape(w,a:Dictionary)->bool:
	# A real reachable tree refuge, using the same persistent resource
	# journey and attachment owner. Never claim that a generic walk is shelter.
	if a.get("forage_search",{}).has("refuge"):return refuge_progress(w,a)
	if a.activity=="rest" and weather_risk(w,a) and a.energy>=12 and a.hunger<70 and a.thirst<70 and w.Defense.grounded(a):
		var p:Vector2i=w.pos(a.cell)
		var r:Dictionary=w.resources.get(w.resource_at(p),{})
		if r.get("kind","") in ["litter","humus","mud","structure"] and absf(ground_air(w,p)-optimum(a))+1.0<=absf(Climate.air_temperature(w)-optimum(a)):return true
	if not w.optional_due(a,60) or not weather_risk(w,a) or a.energy<15 or a.hunger>=85 or a.thirst>=85 or a.attached!="" or a.has("region_journey") or w.Birds.dependent(a) or w.Rodents.dependent(a) or w.Tribes.on_duty(w,a.uid) or not a.courtship.is_empty() or a.leisure_id!="" or a.play_partner!="" or a.has("bird_hunt"):return false
	if Profiles.get_profile(a).get("shelter","tree")!="tree":return choose_refuge(w,a)
	var here:Vector2i=w.pos(a.cell)
	var query:Dictionary={}
	var t:Dictionary=w.nearest_search(a,"tree",true,8,query)
	if t.is_empty():return choose_refuge(w,a)
	var reached:bool=w.approach(a,t,"fly" if Profiles.flies(a) else "crawl",query)
	if reached and w.attach(a,t.id):a.activity="rest"
	var admitted:bool=a.has("rt_walk") or a.has("rt_space") or a.attached==t.id
	if not admitted:return choose_refuge(w,a)
	w.event("weather_escape_started",a.uid,{"weather":Climate.daily(w).weather,"cell":w.xy(here),"goal":w.xy(t.goal),"resource":t.id})
	return true
static func speed(a:Dictionary,profile:Dictionary={})->float:
	if not a.has("body_temperature"): return 1.0
	var thermal:Dictionary=profile.get("thermal",{}) if not profile.is_empty() else physiology(a)
	var d:=absf(float(a.body_temperature)-float(thermal.optimum))
	return clampf(1.0-maxf(0.0,d-float(thermal.speed_deadband))*0.025,0.55,1.0)
static func submerged(w,a:Dictionary)->bool:
	if not w.environment_enabled or a.get("rt_space",{}).get("action")!="water_dive": return false
	var p:Vector3=w.Motor.point3(w,a)
	var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	return p.z<=-4.0 and w.Entities.water_depth(w,cell)>=2 and w.Entities.liquid_at(w,cell)
static func track(w,a:Dictionary,r:Dictionary)->void:
	if r.get("kind") not in ["mud","sand","litter"] or a.is_egg or not a.alive or a.has("underground") or a.attached!="" or w.Profiles.airborne(a): return
	# Same physical footprint ledger: source and condition describe evidence,
	# not a reference to a living actor. Death/migration never erase traces.
	var life:=base_track_lifetime(r)
	var weather:String=Climate.daily(w).get("weather","clear")
	if weather in ["rain","storm","thunderstorm","snow","blizzard"]:life=maxi(15,int(life*0.5))
	r.environment.track={"species":a.species_id,"direction":int(a.direction),"minute":w.minute,"source":a.uid,"blood":float(a.get("bleeding",0))>0.0,"life":life}
	# The footprint records only its observable size at actual ground
	# contact, never genetic potential, shiny colour or the current position.
	var size:=NutritionSize.percentile(a)
	if a.species_id!="HUMAN" and (size<0.01 or size>=0.99):r.environment.track.size_mark="small" if size<0.01 else "large"
static func track_valid(w,r:Dictionary,now:int)->bool:
	if not r.get("environment") is Dictionary: return false
	if not r.get("environment",{}).has("track"): return true
	var t:Variant=r.environment.track
	if not (t is Dictionary and r.kind in ["mud","sand","litter"] and w.Profiles.supports_species(t.get("species","")) and w.Combat.integral(t.get("direction")) and int(t.direction) in [2,4,6,8] and w.Combat.integral(t.get("minute")) and t.minute>=0 and t.minute<=now):return false
	if t.has("source") and (not t.source is String or t.source.is_empty() or t.source.length()>96):return false
	if t.has("blood") and not t.blood is bool:return false
	if t.has("life") and (not w.Combat.integral(t.life) or t.life<15 or t.life>base_track_lifetime(r)):return false
	if t.has("size_mark") and t.size_mark not in ["small","large"]:return false
	return true
static func base_track_lifetime(r:Dictionary)->int:
	return 180 if r.kind=="mud" else 90 if r.kind=="sand" else 60
static func track_lifetime(r:Dictionary)->int:
	return int(r.get("environment",{}).get("track",{}).get("life",base_track_lifetime(r)))
static func fresh(r:Dictionary,minute:int)->bool:
	var t:Dictionary=r.get("environment",{}).get("track",{})
	return not t.is_empty() and minute>=int(t.minute) and minute-int(t.minute)<track_lifetime(r)
static func token(t:Dictionary)->String:
	return str(int(t.minute))+("|"+t.source if t.has("source") else "")
static func matches(t:Dictionary,other:Dictionary)->bool:
	return t.species==other.species and (not t.has("source") or not other.has("source") or t.source==other.source)
static func confirmed(t:Dictionary,other:Dictionary)->bool:
	return t.has("source") and other.has("source") and t.source==other.source
static func track_asset(species:String)->String:
	return "envtrack_"+species.to_lower()
