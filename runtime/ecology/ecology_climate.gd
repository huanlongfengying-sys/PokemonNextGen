extends RefCounted
## Derived regional environment. No saved parallel calendar, per-actor weather,
## frame simulation, or RNG consumption. One daily climate row per region.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const DAY:=1440
const SEASON_DAYS:=30
const SEASONS=["spring","summer","autumn","winter"]
const NIGHT=["zubat","meowth","venonat","oddish","paras","drowzee","gastly","rattata","clefairy"]
const TWILIGHT=["diglett","sandshrew","eevee","vulpix","ekans","nidoran","nidoranf","nidoranm","poliwag"]
const FLEXIBLE=["snorlax","geodude","onix","magnemite","voltorb","grimer","koffing","porygon","ditto","slowpoke"]
static func day_data(climate:Dictionary,seed_value:int,day:int)->Dictionary:
	var cycle:=posmod(day,SEASON_DAYS*4)
	var seasonal:=sin(TAU*float(cycle)/float(SEASON_DAYS*4))
	var peak:=float(climate.get("temperature",20.0))
	var base_rain:=float(climate.get("rain",48.0))
	var noise:=posmod(hash(str(seed_value)+":"+str(day)+":weather"),1000)
	var rain:=maxi(0,roundi(base_rain*(1.0+seasonal*0.14)+(float(noise%17)-8.0)))
	# Retain the existing daily rainfall accounting boundary; visual and
	# temperature state describe the wet/cloudy day, not a second water source.
	var condition:="storm" if noise%10<2 else "rain" if noise%10<6 else "cloud" if noise%10<8 else "clear"
	var temperature:=peak+seasonal*5.0
	if climate.get("geography",false):
		var chance:float=climate.rain_chance
		var roll:=float(noise)/1000.0
		condition="storm" if roll<chance*0.23 else "rain" if roll<chance else "cloud" if roll<chance+(1.0-chance)*0.35 else "clear"
		temperature=peak+seasonal*lerpf(3.0,14.0,clampf(absf(peak-25.0)/35.0,0.0,1.0))
	var elevation:float=climate.get("elevation",0.35)
	# Rare winter cold fronts in elevated regions, summer heat waves in
	# exposed lowlands. Deterministic daily fronts, not extra RNG streams.
	if seasonal<-0.55 and elevation>=0.58 and noise%5<=1:
		temperature-=14.0+elevation*8.0
	elif seasonal>0.65 and elevation<0.55 and noise%11==0:temperature+=8.0
	if condition in ["clear","cloud"]:rain=0
	elif condition=="storm":rain=roundi(rain*1.2)
	if temperature<=0.0 and condition in ["rain","storm"]:
		condition="blizzard" if condition=="storm" else "snow"
	var dawn:=360-roundi(75.0*seasonal)
	var dusk:=1200+roundi(75.0*seasonal)
	return {"day":day,"season":SEASONS[int(cycle/SEASON_DAYS)],"seasonal":seasonal,"dawn":dawn,"dusk":dusk,"temperature":temperature,"rain":rain,"weather":condition,"cloud":0.38 if condition in ["storm","blizzard"] else 0.55 if condition in ["rain","snow"] else 0.78 if condition=="cloud" else 1.0,"wind":1.8 if condition in ["storm","blizzard"] else 1.35 if condition in ["rain","snow"] else 1.0}
static func daily(w,at:int=-1)->Dictionary:
	var minute:int=w.minute if at<0 else at
	var day:=int(minute/DAY)
	var cache:Dictionary=w.get_meta("climate_day_cache",{})
	if cache.get("day",-1)==day:return cache
	var row:=day_data(w.get_meta("regional_climate",{}),int(w.rng.seed),day)
	w.set_meta("climate_day_cache",row)
	return row
static func sun(row:Dictionary,at:int)->float:
	var t:=posmod(at,DAY)
	if t<int(row.dawn) or t>=int(row.dusk):return 0.0
	return sin(PI*float(t-int(row.dawn))/float(int(row.dusk)-int(row.dawn)))
static func light(w,at:int=-1)->float:
	var minute:int=w.minute if at<0 else at
	var row:=daily(w,minute)
	return sun(row,minute)*float(row.cloud)
static func daylight(w,at:int=-1)->bool:
	var minute:int=w.minute if at<0 else at
	var row:=daily(w,minute);var t:=posmod(minute,DAY)
	return t>=int(row.dawn) and t<int(row.dusk)
static func air_temperature(w,at:int=-1)->float:
	var minute:int=w.minute if at<0 else at
	var row:=daily(w,minute)
	return float(row.temperature)+8.0*float(row.cloud)*sin(TAU*(float(posmod(minute,DAY))/DAY-0.25))-(2.0 if row.weather in ["rain","storm","snow","blizzard"] else 0.0)
static func phase(a:Dictionary)->String:
	var p:=Profiles.get_profile(a);var f:String=p.get("tribe_family","")
	if p.get("day_roost",false) or f in NIGHT:return "night"
	if f in FLEXIBLE or Profiles.aquatic_resident(a):return "flexible"
	if f in TWILIGHT:return "twilight"
	if p.get("life_stage","")=="larva":return "flexible"
	return "day" if p.get("nocturnal_rest",false) else "flexible"
static func active(w,a:Dictionary,at:int=-1)->bool:
	var minute:int=w.minute if at<0 else at
	var rhythm:=phase(a)
	if rhythm=="flexible":return true
	var row:=daily(w,minute);var t:=posmod(minute,DAY)
	var day:=t>=int(row.dawn) and t<int(row.dusk)
	match rhythm:
		"day":return day
		"night":return not day
		"twilight":return absi(t-int(row.dawn))<=180 or absi(t-int(row.dusk))<=180
	return true
static func rest_window(w,a:Dictionary,at:int=-1)->bool:
	return not active(w,a,at) and float(a.get("hunger",0))<45.0 and float(a.get("thirst",0))<55.0
static func sleep_due(w,a:Dictionary,at:int=-1)->bool:
	if float(a.get("energy",100))<22.0 or float(a.get("sleep_pressure",0))>=70.0:return true
	return rest_window(w,a,at) and (float(a.get("sleep_pressure",0))>=10.0 or float(a.get("energy",100))<85.0)
static func hunt_allowed(w,a:Dictionary)->bool:
	return active(w,a) or float(a.get("hunger",0))>=65.0
static func vision_factor(w,a:Dictionary)->float:
	if a.has("underground"):return 0.40 if phase(a)!="night" else 0.80
	var brightness:float=w.Entities.Buildings.local_light(w,w.pos(a.cell))
	return lerpf(0.72 if phase(a)=="night" else 0.36,1.0,brightness)
static func biomass_factor(row:Dictionary,at:int)->float:
	# Biomass can grow from stored sugars after sunset, but photosynthetic
	# replenishment depends on the actual light and temperature.
	var temperature:=clampf(1.0+(float(row.temperature)-20.0)*0.018,0.0 if float(row.temperature)<=0 else 0.25,1.05)
	if float(row.temperature)<=0.0:temperature=0.0
	return temperature*(0.65+0.70*sun(row,at)*float(row.cloud))
static func growth_factor(w)->float:
	return biomass_factor(daily(w),int(w.minute))
static func daily_growth_factor(w)->float:
	var row:=daily(w)
	var temperature:=clampf(1.0+(float(row.temperature)-20.0)*0.018,0.0 if float(row.temperature)<=0 else 0.25,1.05)
	if float(row.temperature)<=0.0:temperature=0.0
	return temperature*(0.65+0.70*float(row.dusk-row.dawn)/DAY*2.0/PI*float(row.cloud))
static func cave_temperature(w,id:String,at:int=-1)->float:
	var air:=lerpf(21.0,float(daily(w,at).temperature),0.20)
	if w.caves.get(id,{}).get("kind")=="interior":return lerpf(21.0,float(daily(w,at).temperature),0.10)
	if w.totals.get("kanto_landmarks_v1",{}).get("seafoam",{}).get("cave","")==id:return lerpf(3.0,float(daily(w,at).temperature),0.06)
	return air
static func coarse_thermal(w,a:Dictionary,ticks:int,at:int=-1)->float:
	if ticks<=0 or not a.get("alive",true) or a.get("is_egg",false):return 0.0
	var row:=daily(w,at)
	var p:=Profiles.get_profile(a);var t:Dictionary=p.get("thermal",{})
	if t.is_empty():return 0.0
	var air:=air_temperature(w,at)
	if a.has("underground"):air=cave_temperature(w,a.underground.cave,at)
	elif Profiles.aquatic_resident(a):air=lerpf(17.0,float(row.temperature),0.35)
	elif a.get("attached","")!="":air=lerpf(air,22.0,0.45)
	else:air=w.Entities.Buildings.local_temperature(w,w.pos(a.cell),air,at)
	var ideal:float=t.optimum
	var target:=lerpf(ideal,air,float(t.ambient_weight))
	var initial:float=a.get("body_temperature",ideal)
	var exchange:float=t.exchange
	var body:=lerpf(target,initial,pow(1.0-exchange,float(ticks)))
	a.body_temperature=snappedf(clampf(body,0.0,55.0),0.001)
	var harmful:=0
	if maxf(absf(initial-ideal),absf(body-ideal))>float(t.tolerance):
		# Only a thermally endangered record needs this tiny interval
		# count; healthy bodies keep the analytical group formula.
		for i in range(1,ticks+1):
			var signed_dev:=clampf(lerpf(target,initial,pow(1.0-exchange,float(i))),0.0,55.0)-ideal
			var limit:float=w.Combat.Traits.thermal_exposure(a,signed_dev,float(t.tolerance))
			var dev:=absf(signed_dev)
			if dev>limit:
				Profiles.Size.pay_energy(a,maxf(0.0,float(a.energy)-0.1))
				a.stress=minf(100.0,float(a.stress)+0.1)
			harmful+=int(dev>limit+7.0)
	return 0.1*harmful
static func thermal_risk(w,a:Dictionary)->bool:
	var t:Dictionary=Profiles.get_profile(a).get("thermal",{})
	if t.is_empty():return false
	var row:=daily(w);var ideal:float=t.optimum
	var signed_dev:=float(a.get("body_temperature",ideal))-ideal
	var ambient_dev:=float(row.temperature)-ideal
	return absf(signed_dev)>float(t.tolerance)+w.Combat.Traits.thermal_bonus(a,signed_dev) or (absf(ambient_dev)+10.0)*float(t.ambient_weight)>float(t.tolerance)+w.Combat.Traits.thermal_bonus(a,ambient_dev)
static func dawn_window(w,duration:int)->bool:
	var row:=daily(w);var t:int=posmod(int(w.minute),DAY)
	return t>=int(row.dawn) and t<int(row.dawn)+duration
static func sunbathe(w)->bool:return light(w)>=0.28 and daily(w).weather not in ["rain","storm","snow","blizzard"]
static func storm_minute(w)->int:
	# The old energy owner emits at noon, now only on a real storm day.
	for d in range(int(w.minute/DAY),int(w.minute/DAY)+120):
		if d*DAY+720>=w.minute and daily(w,d*DAY).weather=="storm":return d*DAY+720
	return -1
# A shoreline deletion is legal only if its live cardinal neighbours
# remain connected locally. This preserves the full pre-existing water
# component by induction, including narrow channels and river mouths.
static func shore_can_freeze(w,p:Vector2i)->bool:
	var neighbours:Array[Vector2i]=[]
	var deep:=false
	for d in w.DIRS:
		var q:Vector2i=p+d
		if not w.Entities.liquid_at(w,q):continue
		neighbours.append(q)
		if w.Entities.water_depth(w,q)>1:deep=true
	if neighbours.is_empty() or not deep:return false
	if neighbours.size()==1:return true
	var reached:Dictionary={neighbours[0]:true}
	var queue:Array[Vector2i]=[neighbours[0]]
	var cursor:=0
	while cursor<queue.size():
		var q:Vector2i=queue[cursor];cursor+=1
		for d in w.DIRS:
			var n:Vector2i=q+d
			if n==p or absi(n.x-p.x)>2 or absi(n.y-p.y)>2 or reached.has(n) or not w.Entities.liquid_at(w,n):continue
			reached[n]=true;queue.append(n)
	return neighbours.all(func(n):return reached.has(n))
static func protect_ice_point(w,protected:Dictionary,p:Vector2i,radius:int)->void:
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var q:=p+Vector2i(x,y);var k:String=w.key(q)
			if w.water_cells.has(k):protected[k]=true
static func protect_ice_path(w,protected:Dictionary,route:Array,radius:int)->void:
	for i in range(1,route.size()):
		var a:Vector3=w.Motor.unpack3(route[i-1]);var b:Vector3=w.Motor.unpack3(route[i])
		if minf(a.z,b.z)>16.0:continue
		var count:=maxi(1,ceili(Vector2(b.x-a.x,b.y-a.y).length()/16.0))
		for j in range(count+1):
			var q:=a.lerp(b,float(j)/count)
			if q.z<=16.0:protect_ice_point(w,protected,Vector2i(roundi(q.x/32.0),roundi(q.y/32.0)),radius)
static func freeze_hourly(w)->void:
	if not w.environment_enabled or air_temperature(w)>-1.0:return
	var protected:Dictionary={}
	var records:Array=w.animals.values()
	if "habitat_records" in w:records.append_array(w.habitat_records.values())
	if "detailed_records" in w:records.append_array(w.detailed_records.values())
	protect_ice_point(w,protected,w.player_obstacle,2)
	for a in records:
		if not a.alive or a.has("underground") or a.get("attached","")!="" or a.has("containment"):continue
		var p:Vector2i=w.pos(a.cell)
		if not Profiles.aquatic_resident(a) and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air"):continue
		var body:Vector3=w.SpatialMotion.core_volume(a)
		var radius:=maxi(2,ceili(maxf(body.x,body.y)/32.0)+1)
		protect_ice_point(w,protected,p,radius)
		if a.has("rt_walk"):protect_ice_point(w,protected,w.pos(a.rt_walk.goal),radius)
		if a.has("rt_space"):
			protect_ice_path(w,protected,a.rt_space.get("route",[]),radius)
		if a.has("region_journey"):protect_ice_point(w,protected,w.pos(a.region_journey.goal),radius)
	# Real floating refuges and cave entry/exit routes stay available.
	for r in w.resources.values():
		if r.kind=="floating" and r.stock>0:protect_ice_point(w,protected,w.pos(r.cell),1)
	for r in w.Entities.Basins.rows(w):
		if r.environment.get("water_medium","fresh")!="fresh":continue
		var cells:Array=r.environment.get("basin_cells",[])
		if cells.is_empty():continue
		var added:=0;var frozen:Dictionary=r.environment.get("frozen",{})
		var start:=posmod(int(w.minute/60)*193+hash(r.id),cells.size())
		for i in range(mini(384,cells.size())):
			var key:String=cells[(start+i)%cells.size()]
			if protected.has(key):continue
			var p:Vector2i=w.pos(w.water_cells[key])
			if w.Entities.water_depth(w,p)!=1:continue
			if w.Caves.near_portal(w,p,2):continue
			if int(frozen.get(key,0))>w.minute:continue
			if not shore_can_freeze(w,p):continue
			# Publish each change before the next connectivity query.
			frozen[key]=w.minute+65;r.environment.frozen=frozen;added+=1
			if w.has_method("surface_ice_changed"):w.surface_ice_changed(p)
			if added>=16:break
		if added>0:w.event("climate_shore_ice","",{"basin":r.id,"cells":added,"until":w.minute+65})
static func fertility_factor(w,a:Dictionary,b:Dictionary)->float:
	var row:=daily(w)
	var factor:=1.0
	for parent in [a,b]:
		var p:=Profiles.get_profile(parent);var t:Dictionary=p.get("thermal",{})
		if t.is_empty():continue
		var temp:=float(row.temperature)
		if parent.has("underground"):temp=lerpf(21.0,temp,0.20)
		elif Profiles.aquatic_resident(parent):temp=lerpf(17.0,temp,0.35)
		var deviation:=absf(temp-float(t.optimum))*float(t.ambient_weight)
		factor=minf(factor,clampf(1.0-maxf(0.0,deviation-float(t.tolerance)*0.75)*0.035,0.45,1.0))
	return factor
## Visual astronomy uses the existing climate calendar, never a second
## simulation clock. +X is east, +Y is south, +Z is up.
static func celestial(w)->Dictionary:
	var row:=daily(w);var minute:=int(w.minute);var t:=posmod(minute,DAY)
	var phase:=fposmod(float(minute)/DAY/29.53059,1.0)
	var illuminated:float=0.5+0.5*cos(TAU*phase)
	var moon_t:=posmod(t+DAY/2-roundi(phase*DAY),DAY)
	var sunlight:=sun(row,t);var moonlight:=sun(row,moon_t)*illuminated
	var lunar:=sunlight<=0.0
	var local_t:=moon_t if lunar else t
	var angle:=PI*clampf(float(local_t-int(row.dawn))/float(int(row.dusk)-int(row.dawn)),0.0,1.0)
	var altitude:=sin(angle);var direction:=Vector3(cos(angle),0.32*altitude,maxf(0.035,altitude)).normalized()
	var strength:=float(row.cloud)*(0.82*smoothstep(0.0,0.16,sunlight) if not lunar else 0.56*smoothstep(0.0,0.16,moonlight)*illuminated)
	return {"direction":direction,"strength":strength,"moon":lunar,"phase":phase,"illuminated":illuminated,"moonlight":moonlight*float(row.cloud),"sunlight":sunlight*float(row.cloud),"color":Color(0.70,0.82,1.0) if lunar else Color(1.0,0.68,0.40).lerp(Color.WHITE,smoothstep(0.0,0.70,sunlight)),"weather":row.weather}
static func tint(w)->Color:
	var row:=daily(w);var t:=posmod(int(w.minute),DAY)
	var edge:=minf(float(t-int(row.dawn)),float(int(row.dusk)-t))
	# A dark moonless baseline. Rain/clouds reduce incoming light rather than
	# brightening the night; actual local PointLight2D sources restore visibility.
	var blend:=smoothstep(-12.0,85.0,edge)
	var warm:=maxf(0.0,1.0-absf(edge-38.0)/55.0)*blend
	var base:=Color(0.035,0.045,0.075).lerp(Color(1,1,1),blend)
	var sky:=celestial(w)
	base+=Color(0.24,0.30,0.44,0.0)*float(sky.moonlight)*(1.0-blend)
	base=base.lerp(Color(0.98,0.73,0.50),warm*0.24)
	var cloud:=0.64 if row.weather in ["storm","blizzard"] else 0.80 if row.weather in ["rain","snow"] else 0.91 if row.weather=="cloud" else 1.0
	return Color(base.r*cloud,base.g*cloud,base.b*cloud,1.0)
