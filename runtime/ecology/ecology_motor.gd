extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Shared authority for continuous ground movement. Position belongs to the
## existing individual, while its grid cell is a derived navigation index.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Contact=preload("res://runtime/ecology/ecology_resource_contact.gd")
const Jump=preload("res://runtime/ecology/ecology_combat_jump.gd")
const SPEED_REFERENCE:=548.0
const HZ:=60
const DT:=1.0/60.0
const TEST_MAX_PX:=480.0 # shared locomotion ceiling, candidate calibration
const COMBAT_MAX_PX:=320.0 # preserve the independently tested Tackle timing
const HOVER_HEIGHT:=4.0
const HOVER_CEILING:=8.0
const MODE_MULTIPLIERS:Dictionary={"crawl":0.6,"bird_walk":0.8,"rodent_walk":1.1,"escape":1.2,"climb":0.5,"fly":1.5,"fast_fly":2.0,"flight_escape":2.5,"dive":3.0,"glide":1.7,"bank":1.0,"flare":0.65}
static func pack(p:Vector2)->Array:
	return [snappedf(p.x,0.000001),snappedf(p.y,0.000001)]
static func unpack(p:Array)->Vector2: return Vector2(float(p[0]),float(p[1]))
static func point(a:Dictionary)->Vector2:
	if a.has("underground"):
		var u:Dictionary=a.underground
		return unpack(u.local_point) if u.has("local_point") else Vector2(float(u.cell[0]),float(u.cell[1]))*32.0
	if a.has("rt_air"): return Vector2(float(a.rt_air[0]),float(a.rt_air[1]))
	return unpack(a.rt_position) if a.has("rt_position") else Vector2(float(a.cell[0]),float(a.cell[1]))*32.0
static func point3(w,a:Dictionary)->Vector3:
	if a.has("underground"): return Vector3(point(a).x,point(a).y,0.0)
	return w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a))
static func world_point3(w,a:Dictionary)->Vector3:
	var p:=point3(w,a)
	return p if a.has("underground") else w.Entities.Heightfield.absolute(w,p)
static func contact3(a:Dictionary,b:Dictionary,from:Vector3,to:Vector3,target:Vector3)->float:
	var ext:=Body.collision_volume(a)+Body.collision_volume(b)
	var d:=to-from; var low:=0.0; var high:=1.0
	for axis in range(3):
		var half:float=ext[axis]+0.06
		if absf(d[axis])<0.000001:
			if absf(from[axis]-target[axis])>half: return -1.0
			continue
		var x:float=(target[axis]-half-from[axis])/d[axis]; var y:float=(target[axis]+half-from[axis])/d[axis]
		low=maxf(low,minf(x,y)); high=minf(high,maxf(x,y))
		if low>high: return -1.0
	return low if low<=1.0 and high>=0.0 else -1.0
static func touching3(a:Dictionary,b:Dictionary,pa:Vector3,pb:Vector3)->bool:
	var ext:=Body.collision_volume(a)+Body.collision_volume(b); var d:Vector3=(pa-pb).abs()
	return d.x<=ext.x+0.10 and d.y<=ext.y+0.10 and d.z<=ext.z+0.10 and not (d.x<ext.x-0.002 and d.y<ext.y-0.002 and d.z<ext.z-0.002)
static func valid_triple(value:Variant,limit:float)->bool:
	if not value is Array or value.size()!=3: return false
	for n in value:
		if not (n is int or n is float) or not is_finite(float(n)) or absf(float(n))>limit: return false
	return true
static func valid_air(w,a:Dictionary)->bool:
	if not a.has("rt_air"): return not a.has("rt_jump")
	var jumping:=a.has("rt_jump")
	if jumping and not Jump.valid(a): return false
	if not a.alive or a.is_egg or not Profiles.get_profile(a).get("mobile",false) or (not Profiles.air_support(a) and a.hp>0 and not jumping) or a.attached!="" or a.has("rt_position") or a.has("rt_space") or a.has("rt_walk") or not valid_triple(a.rt_air,maxf(w.map_width,w.map_height)*32.0): return false
	var p:=unpack3(a.rt_air); var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	if a.hp>0 and not jumping and not Profiles.flies(a) and (p.z>HOVER_CEILING or int(a.get("flight_level",0))!=0): return false
	return p.z>0.0 and p.z<=244.0 and w.inside(cell) and w.pos(a.cell)==cell and bool(a.get("space_airborne",false))==(a.hp>0 and not jumping)
static func move_air(w,a:Dictionary,destination:Vector3,forced:bool=false)->bool:
	var jumping:=a.has("rt_jump") and Jump.capable(a)
	if not a.alive or a.is_egg or not Profiles.get_profile(a).get("mobile",false) or (not Profiles.air_support(a) and not jumping and (not forced or a.hp>0)) or a.attached!="" or a.has("rt_space") or a.has("rt_walk") or (not forced and a.hp<=0): return false
	var from:=point3(w,a); var to:=unpack3(pack3(destination))
	if Profiles.temporary_lift(a) and w.minute>=int(a.body_shape.until) and not forced and to.z>from.z+0.001:return false
	if jumping and (to.z>Jump.MAX_HEIGHT or not Jump.support(w,a,Vector2i(roundi(to.x/32.0),roundi(to.y/32.0)))): return false
	if a.hp>0 and not jumping and not Profiles.flies(a):
		if to.z>HOVER_CEILING or not w.walkable(Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))): return false
	if not to.is_finite() or to.z<0.0 or to.z>244.0 or from.distance_to(to)>TEST_MAX_PX*DT+0.001 or not clear3(w,a,from,to): return false
	var old:Vector2i=w.pos(a.cell); var cell:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	if not w.inside(cell) or (to.z<=0.0 and not (Jump.support(w,a,cell) if jumping else w.walkable(cell))): return false
	a.cell=w.xy(cell); a.erase("rt_position")
	if to.z>0.0:
		a.rt_air=pack3(to); a.space_airborne=a.hp>0 and not jumping; a.flight_level=0 if jumping else clampi(roundi((to.z-36.0)/52.0),0,4)
	else:
		a.erase("rt_air"); a.space_airborne=false; a.flight_level=0
		if Vector2(to.x,to.y).distance_to(Vector2(cell)*32.0)>0.001: a.rt_position=pack(Vector2(to.x,to.y))
	if not forced: NutritionSize.pay_energy(a,snappedf(maxf(0.0,float(a.energy)-from.distance_to(to)/32.0*(0.25 if to.z>from.z else 0.16)*w.movement_energy_factor()),0.000001))
	if old!=cell:
		w.totals.steps+=1
		var d:=cell-old; a.direction=2 if d.y>0 else 8 if d.y<0 else 6 if d.x>0 else 4
		w.Entities.step(w,a)
		if w.region_id(old)!=w.region_id(cell):
			w.totals.region_crossings=int(w.totals.get("region_crossings",0))+1
			w.event("region_crossed",a.uid,{"from":w.region_id(old),"to":w.region_id(cell),"cell":a.cell.duplicate()})
	if not w.motion_grid.is_empty(): w.SpatialMotion.grid_update(w,w.motion_grid,a)
	return true
static func recover_air(w,a:Dictionary)->void:
	if not w.get_meta("detailed_perf",false):
		_perf_impl_recover_air(w, a)
		return
	var t:=Time.get_ticks_usec()
	_perf_impl_recover_air(w, a)
	w.perf_add("detail_recover_air",t)
static func _perf_impl_recover_air(w,a:Dictionary)->void:
	if not a.has("rt_air") or w.duel_of(a.uid)!="": return
	if Jump.active(a): Jump.step(w,a); return
	var p:=point3(w,a); var here:Vector2i=w.pos(a.cell)
	var options:Array=[here]
	for radius in range(1,4):
		for d in w.DIRS: options.append(here+d*radius)
	var admission:Dictionary={}
	if w.get_meta("exact_shared_admission",true) and w.motion_grid.is_empty():admission=w.SpatialMotion.admission_view(w,a)
	for q in options:
		if not w.SpatialMotion.landing_clear(w,a,q,admission): continue
		var dest:=Vector3(q.x*32.0,q.y*32.0,0.0)
		var approach:=Vector3(dest.x,dest.y,p.z)
		var direct:=clear3(w,a,p,dest)
		var goal:=dest if direct else approach
		if p.distance_to(goal)<0.001 or ((not direct or not w.get_meta("exact_shared_admission",true)) and not clear3(w,a,p,goal)): continue
		var next:=p.move_toward(goal,(90.0 if a.hp<=0 else 72.0)*DT)
		if move_air(w,a,next,true):
			a.activity="knockdown" if a.hp<=0 else "land"
			if not a.has("rt_air"): w.event("bird_emergency_landed",a.uid,{"cell":a.cell.duplicate(),"knockout":a.hp<=0})
			return
static func advance_corpse(w,a:Dictionary)->void:
	if a.alive or not a.has("corpse_height") or a.attached!="": return
	var p:=point3(w,a); var here:Vector2i=w.pos(a.cell)
	var choices:Array=[Vector3(p.x,p.y,0)]
	for d in w.DIRS: choices.append(Vector3((here.x+d.x)*32,(here.y+d.y)*32,0))
	for dest in choices:
		var goal:Vector3=dest
		if not clear3(w,a,p,goal):
			goal=Vector3(dest.x,dest.y,p.z)
			if p.distance_to(goal)<0.001 or not clear3(w,a,p,goal): continue
		var next:=p.move_toward(goal,90.0*DT)
		if not clear3(w,a,p,next): continue
		var cell:=Vector2i(roundi(next.x/32.0),roundi(next.y/32.0))
		if not w.inside(cell): continue
		a.cell=w.xy(cell); a.rt_position=pack(Vector2(next.x,next.y))
		if next.z>0.001: a.corpse_height=snappedf(next.z,0.000001)
		else:
			a.erase("corpse_height")
			if Vector2(next.x,next.y).distance_to(Vector2(cell)*32.0)<0.001: a.erase("rt_position")
		w.totals.corpse_fall_steps=int(w.totals.get("corpse_fall_steps",0))+1
		return
static func emergency_air(w,a:Dictionary)->bool:
	if not Profiles.flies(a) or not w.continuous_space_enabled or not w.SpatialMotion.airborne(a) or a.has("rt_space") or a.has("rt_walk") or w.duel_of(a.uid)!="": return false
	if a.energy>=20 and Vitals.percent(a)>=25 and not (Profiles.temporary_lift(a) and w.minute>=int(a.body_shape.until)): return false
	a.rt_air=pack3(point3(w,a)); a.activity="land"
	w.SpatialMotion.release(a)
	w.event("bird_emergency_descent",a.uid,{"point":a.rt_air.duplicate(),"energy":a.energy})
	return true
static func knockout_air(w,a:Dictionary)->void:
	if not w.continuous_space_enabled or not a.alive or a.hp>0 or not Profiles.get_profile(a).get("mobile",false): return
	if a.get("rt_space",{}).get("action") in ["swim","water_dive"]:
		var wet:=unpack3(a.rt_space.point)
		if w.water_cells.has(w.key(Vector2i(roundi(wet.x/32),roundi(wet.y/32)))):
			w.die(a,"drowning"); return
	if a.has("rt_air"):
		a.space_airborne=false
		return
	if not a.has("rt_space") and not a.get("space_airborne",false): return
	var p:Vector3=unpack3(a.rt_space.point) if a.has("rt_space") else Vector3(point(a).x,point(a).y,36.0+52.0*int(a.get("flight_level",0)))
	a.erase("rt_space"); w.SpatialMotion.release(a)
	w.detach(a); a.cell=w.xy(Vector2i(roundi(p.x/32.0),roundi(p.y/32.0)))
	a.erase("rt_position"); a.space_airborne=false
	if p.z>0.01: a.rt_air=pack3(p)
	else: a.rt_position=pack(Vector2(p.x,p.y))
static func speed(stat:float,cap:float=TEST_MAX_PX,modifier:float=1.0)->float:
	return clampf(sqrt(clampf(stat/SPEED_REFERENCE,0.0,1.0))*maxf(0.0,modifier),0.0,1.0)*cap
static func physical_condition(a:Dictionary)->float:
	return lerpf(0.45,1.0,clampf(Vitals.percent(a)/100.0,0.0,1.0))*lerpf(0.5,1.0,clampf(float(a.energy)/100.0,0,1))
static func locomotion_speed(w,a:Dictionary,mode:String,profile:Dictionary={})->float:
	if profile.is_empty():profile=Profiles.get_profile(a)
	if a.has("containment") or not bool(profile.get("mobile",false)) or a.is_egg or not a.alive or int(a.hp)<=0 or a.has("underground"): return 0.0
	var condition:=physical_condition(a)
	if profile.get("body","")=="bird" and a.has("bird_carry"): condition*=0.85
	if a.has("material_carry"): condition*=0.8
	if w.environment_enabled: condition*=w.Entities.Thermal.speed(a,profile)
	if a.get("status")=="PARALYSIS": condition*=0.5
	if a.get("status") in ["SLEEP","FROZEN"]: return 0.0
	return speed(w.individual.speed_stat(a),TEST_MAX_PX,float(MODE_MULTIPLIERS.get(mode,1.0))*condition)
static func actor_speed(w,a:Dictionary,multiplier:float=1.0)->float:
	if not Profiles.biological_mobile(a) or a.attached!="": return 0.0
	var condition:=physical_condition(a)
	return clampf(w.Realtime.Secondary.base_stat(w,a,"SPEED",w.individual.speed_stat(a))*w.Realtime.Program.EnvironmentSkill.speed_factor(w,a)*multiplier*condition/SPEED_REFERENCE,0.0,1.0)*COMBAT_MAX_PX*(0.0 if a.get("status") in ["SLEEP","FROZEN"] else 0.5 if a.get("status")=="PARALYSIS" else 1.0)
static func accelerate(a:Dictionary,v:Vector2,desired:Vector2,dt:float=DT,derived_inertia:float=-1.0)->Vector2:
	var inertia:=maxf(0.1,Profiles.Size.inertia(a,Profiles.get_profile(a)) if derived_inertia<0.0 else derived_inertia)
	var current_speed:=v.length(); var target_speed:=desired.length()
	var rate:=maxf(current_speed,target_speed)/maxf(0.01,(0.12 if target_speed<current_speed or v.dot(desired)<0 else 0.18)*inertia)
	return v.move_toward(desired,rate*dt).limit_length(TEST_MAX_PX)
static func clear(w,a:Dictionary,from:Vector2,to:Vector2,known_shape:Array=[])->bool:
	return clear3(w,a,Vector3(from.x,from.y,0),Vector3(to.x,to.y,0),known_shape)
static func clear3(w,a:Dictionary,f:Vector3,t:Vector3,known_shape:Array=[])->bool:
	if not w.perf_collect:return _clear3(w,a,f,t,known_shape)
	var stamp:=Time.get_ticks_usec()
	var result:=_clear3(w,a,f,t,known_shape)
	w.perf_add("motion_clear",stamp)
	return result
static func _clear3(w,a:Dictionary,f:Vector3,t:Vector3,known_shape:Array=[])->bool:
	if a.has("underground"): return absf(f.z)<0.001 and absf(t.z)<0.001 and w.Caves.combat_clear(w,a,Vector2(f.x,f.y),Vector2(t.x,t.y))
	var indexed:Variant=w.SpatialMotion.native_index_permits(w,a,f,t,known_shape)
	if indexed is bool: return indexed and w.SpatialMotion.solid_clear(w,a,f,t,known_shape)
	# At a read-only admission boundary, avoid constructing and filtering
	# six-field script rows for every body. A coarse swept reservation
	# still requires the original conservative path.
	if w.expanded_formal_kanto and w.native_index_enabled and w.native_collision_enabled and w.motion_grid.is_empty() and w.space_segments.is_empty() and w.get_meta("exact_admission_context",true):
		var ctx:Dictionary=w.SpatialMotion.landing_context(w,a)
		if not ctx.is_empty():
			var shape:Array=w.SpatialMotion.cached_shape(w,a) if known_shape.is_empty() else known_shape
			var ok:Variant=ClassDB.class_call_static("NextGenMotionNative","permits_index",shape[1],shape[0],f,t,ctx.rows,ctx.slot)
			if ok is bool:return ok and w.SpatialMotion.solid_clear(w,a,f,t,shape)
	# Grid-compatibility actors may still be in flight along an earlier
	# coarse reservation. Treat its complete sweep as an obstacle, never
	# assume its interpolation fraction matches this independent 60Hz step.
	var context:Array=w.SpatialMotion.sweep_context(w,a,f,t)
	for e in context:
		if not e[5]: continue
		var lo:Vector3=e[1].min(e[2]); var hi:Vector3=e[1].max(e[2]); var center:Vector3=(lo+hi)*0.5
		if w.SpatialMotion.swept_overlap(f,t,center,e[3]+(hi-lo)*0.5): return false
		var projected_a:Vector3=w.SpatialMotion.projection_body(a)
		var projected_b:Vector3=e[4]
		# Projection of the compatibility segment is likewise conservatively
		# occupied for its entire coarse interval.
		var p:Vector3=w.SpatialMotion.projection(e[1]); var q:Vector3=w.SpatialMotion.projection(e[2])
		var middle:Vector3=(p+q)*0.5
		var span:=Vector3((projected_a.x+projected_b.x+absf(p.x-q.x))*0.5,(projected_a.y+projected_b.y+absf(p.y-q.y))*0.5,1.0)
		if w.SpatialMotion.swept_overlap(w.SpatialMotion.projection(f),w.SpatialMotion.projection(t),middle+Vector3(0,(projected_a.y-projected_b.y)*0.5,0),span): return false
		e[1]=e[0]; e[2]=e[0]; e[5]=false
	return w.SpatialMotion.permits(w,a,f,t,context)
## One exertion calculation for walking, flying, swimming and climbing.
static func pay_travel(w,a:Dictionary,travel:float,cost:float,inertia:float,load:float=1.0,footwear:float=1.0)->void:
	NutritionSize.pay_energy(a,snappedf(maxf(0.0,float(a.energy)-travel/32.0*cost*inertia*load*w.movement_energy_factor()*footwear),0.000001))
static func move(w,a:Dictionary,destination:Vector2,forced:bool=false,pay_motion:bool=true,derived_inertia:float=-1.0,known_shape:Array=[],elapsed:float=DT,habitat_arrival:bool=false,admitted_walk:bool=false)->bool:
	if a.has("underground"): return w.Caves.combat_move(w,a,destination,forced,pay_motion)
	if not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or not a.alive or a.is_egg or a.attached!="" or a.has("rt_air") or w.SpatialMotion.airborne(a) or (not forced and not Profiles.mobile(a)) or not destination.is_finite(): return false
	var from:=point(a); var to:=unpack(pack(destination))
	if from.distance_to(to)>TEST_MAX_PX*elapsed+0.001: return false
	var old:Vector2i=w.pos(a.cell);var cell:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	var aquatic:bool=Profiles.aquatic_resident(a)
	# Same-cell dry movement has no terrain-entry callback; the swept
	# admission already proved its support. No second movement executor.
	var quick:bool=admitted_walk and elapsed==DT and old==cell and not aquatic and not known_shape.is_empty() and w.expanded_formal_kanto and w.size_variation_enabled and w.get_meta("exact_same_cell_walk",true) and w.get_meta("exact_walk_publish",true) and not a.has("rt_space") and not a.has("corpse_height") and a.leisure_id=="" and not w.activities.has("")
	if habitat_arrival:
		if not habitat_clear(w,a,from,to,known_shape):return false
	elif not clear(w,a,from,to,known_shape): return false
	if not quick and not w.Entities.surface_passable(w,a,cell): return false
	commit_ground(w,a,from,to,old,cell,pay_motion and not forced,derived_inertia,known_shape,quick)
	return true
## One authoritative ground-motion publication after admission. The fast
## same-cell and native batch paths only differ in collision admission.
static func commit_ground(w,a:Dictionary,from:Vector2,to:Vector2,old:Vector2i,cell:Vector2i,pay_motion:bool,inertia:float,shape:Array,quick:bool=false)->void:
	a.cell=w.xy(cell)
	var load_factor:=1.0
	if a.leisure_id!="" or w.activities.has(""):
		var token:String=w.activities.get(a.leisure_id,{}).get("task",{}).get("token","")
		if w.resources.has(token) and w.resources[token].get("carrier","")==a.uid:
			if old!=cell:w.Habitat.follow(w,a,w.resources[token])
			load_factor=1.0+float(w.Habitat.leaf_mass(w.resources[token]))/maxf(0.01,Profiles.Size.carry_capacity(w,a))
	if pay_motion:
		var wet:bool=w.Entities.surface_swimming(w,a,cell) or w.Entities.surface_swimming(w,a,old)
		pay_travel(w,a,from.distance_to(to),0.7 if wet else 0.16,Profiles.Size.inertia(a,Profiles.get_profile(a)) if inertia<0.0 else inertia,load_factor,1.0 if wet else w.HumanNPC.boots_factor(w,a))
	if to.distance_to(Vector2(cell)*32.0)<0.0005: a.erase("rt_position")
	else: a.rt_position=pack(to)
	if old!=cell:
		if pay_motion:w.HumanNPC.boots_step(w,a)
		cell_entered(w,a,old,cell)
	if not w.motion_grid.is_empty():
		# Same-cell ground motion has no terrain/arrival callbacks. Reuse
		# the geometry already read by the proposal; crossing a cell always
		# takes the ordinary publication path after all authoritative effects.
		if old==cell and not shape.is_empty() and not a.has("rt_space") and not a.has("corpse_height"):
			var point_now:=to if a.has("rt_position") else Vector2(cell)*32.0
			var p:=Vector3(point_now.x,point_now.y,0.0)
			if not quick or not w.SpatialMotion.publish_walk_point(w,w.motion_grid,a,p,shape):
				w.SpatialMotion.grid_update(w,w.motion_grid,a,p,shape)
		else:w.SpatialMotion.grid_update(w,w.motion_grid,a)
static func cell_entered(w,a:Dictionary,old:Vector2i,cell:Vector2i)->void:
	w.totals.steps+=1
	var d:=cell-old;a.direction=2 if d.y>0 else 8 if d.y<0 else 6 if d.x>0 else 4
	w.Entities.step(w,a)
	var origin:int=w.region_id(old);var destination:int=w.region_id(cell)
	if origin!=destination:
		w.totals.region_crossings=int(w.totals.get("region_crossings",0))+1
		w.event("region_crossed",a.uid,{"from":origin,"to":destination,"cell":a.cell.duplicate()})
static func contact_fraction(a:Dictionary,b:Dictionary,from:Vector2,to:Vector2)->float:
	# Exact first contact with the existing measured body volume. Return -1
	# when a fixed-direction dash genuinely misses the moved target.
	var ext:=Body.collision_volume(a)+Body.collision_volume(b)
	return Body.sweep_fraction(from,to,point(b),ext,false,0.06)
static func touching(a:Dictionary,b:Dictionary,pa:Vector2,pb:Vector2)->bool:
	var ext:=Body.collision_volume(a)+Body.collision_volume(b); var d:Vector2=(pa-pb).abs()
	return d.x<=ext.x+0.10 and d.y<=ext.y+0.10 and not (d.x<ext.x-0.002 and d.y<ext.y-0.002)
static func valid_pair(value:Variant,limit:float)->bool:
	if not value is Array or value.size()!=2: return false
	for n in value:
		if not (n is int or n is float) or not is_finite(float(n)) or absf(float(n))>limit: return false
	return true
static func valid_position(w,a:Dictionary)->bool:
	if not a.has("rt_position"): return true
	if a.is_egg or a.attached!="" or a.get("space_airborne",false) or not valid_pair(a.rt_position,maxf(w.map_width,w.map_height)*32.0): return false
	var p:=point(a); var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	return w.inside(cell) and w.pos(a.cell)==cell

# Ordinary ground travel uses the exact same continuous position and speed
# authority as Tackle. A route edge is an intention, never a committed cell.
static func navigation_allowed(w,a:Dictionary)->bool:
	# A concealed actor's refuge owner must explicitly transition it out
	# of hiding before an ordinary navigation request can take control.
	if a.get("defense",{}).get("phase","")=="hidden":return false
	if not Profiles.mobile(a) or a.has("rt_air"): return false
	var id:String=w.duel_of(a.uid)
	return id=="" or w.duels[id].phase in ["assemble","reposition"]
static func ground_actor(a:Dictionary)->bool:
	# Silhouette and locomotion are independent: a mobile limbless cluster
	# can move along the ground; immobile pupae cannot acquire this gate.
	var profile:=Profiles.get_profile(a)
	return Body.supports(str(profile.get("body","")),"ground") or Profiles.aquatic_resident(a) or str(profile.get("body",""))=="floating" or (profile.get("body","")=="fixed" and Profiles.mobile(a))
static func ground_action(activity:String)->bool:
	return activity in ["crawl","seek_play","chase","race_run","game_search","leaf_carry","shore_step","obstacle_step","branch_step","play_crawl","fly","hover","swim"]
## Short arbitrary-direction input uses the same ground motor, collision,
## exertion, cell-entry callbacks and canonical save as a grid route.
static func queue_ground_point(w,a:Dictionary,dest:Vector2)->bool:
	if not a.get("player_avatar",false) or not w.continuous_ground_enabled or not navigation_allowed(w,a) or not ground_actor(a) or a.attached!="" or a.has("rt_walk") or a.has("rt_space") or a.has("underground") or w.SpatialMotion.airborne(a):return false
	var from:=point(a);var here:Vector2i=w.pos(a.cell);var goal:=Vector2i(roundi(dest.x/32.0),roundi(dest.y/32.0))
	if not dest.is_finite() or from.distance_to(dest)<0.001 or from.distance_to(dest)>24.01 or not w.inside(goal) or not w.Entities.surface_passable(w,a,goal):return false
	if not w.Entities.Heightfield.edge_allowed(w,here,goal):return false
	if here.x!=goal.x and here.y!=goal.y:
		for q in [Vector2i(here.x,goal.y),Vector2i(goal.x,here.y)]:
			if not w.Entities.surface_passable(w,a,q) or not w.Entities.Heightfield.edge_allowed(w,here,q) or not w.Entities.Heightfield.edge_allowed(w,q,goal):return false
	if not clear(w,a,from,dest) or not w.admit_motion(a,false):return false
	var activity:="swim" if w.Entities.surface_swimming(w,a,here) or w.Entities.surface_swimming(w,a,goal) else "crawl"
	a.rt_walk={"goal":w.xy(goal),"point_goal":pack(dest),"velocity":[0.0,0.0],"blocked":0,"activity":activity};a.activity=activity
	return true
static func queue_ground(w,a:Dictionary,to:Vector2i,activity:String,admission:Dictionary={})->bool:
	if a.has("rt_walk") or a.has("rt_space"):return false
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid)
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_queue_ground(w, a, to, activity, admission)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_queue_ground(w, a, to, activity, admission)
	w.perf_add("detail_queue_ground",t)
	return result
static func _perf_impl_queue_ground(w,a:Dictionary,to:Vector2i,activity:String,admission:Dictionary={})->bool:
	if not w.continuous_ground_enabled or not navigation_allowed(w,a) or not ground_actor(a) or not ground_action(activity) or a.attached!="" or a.has("rt_walk") or a.has("rt_space") or w.SpatialMotion.airborne(a): return false
	var here:Vector2i=w.pos(a.cell)
	if w.distance(here,to)>1 or not w.Entities.surface_passable(w,a,to) or w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	if not w.Entities.Heightfield.edge_allowed(w,here,to):return false
	if w.Entities.surface_swimming(w,a,here) or w.Entities.surface_swimming(w,a,to):activity="swim"
	var dest:=Vector2(to)*32.0
	if point(a).distance_to(dest)<0.001:return false
	var start:=point(a)
	var habitat:bool=cohort_travel_eligible(w,a,{"goal":w.xy(to),"activity":activity})
	if habitat:
		if not habitat_clear(w,a,start,dest):return false
	elif not admission.is_empty() and w.get_meta("exact_shared_admission",true) and not a.has("underground") and w.space_segments.is_empty():
		if not w.SpatialMotion.permits(w,a,Vector3(start.x,start.y,0),Vector3(dest.x,dest.y,0),admission):return false
	elif not clear(w,a,start,dest):return false
	if not w.admit_motion(a,false):return false
	a.rt_walk={"goal":w.xy(to),"velocity":[0.0,0.0],"blocked":0,"activity":activity}
	if habitat:a.rt_walk.cohort_departure=w.mixed_tick()
	a.activity=activity
	return true
# Ordered route admission for callers that submit many independent
# ordinary moves. Admission never commits coordinates; reuse one exact
# body index while retaining every per-actor legality gate and order.
static func queue_ground_ordered(w,requests:Array)->Array:
	var results:Array=[]
	var scoped:bool=w.get_meta("exact_ordered_ground_admission",true) and w.expanded_formal_kanto and w.motion_grid_enabled and w.motion_grid.is_empty() and w.space_segments.is_empty()
	if scoped:w.motion_grid=w.SpatialMotion.grid_build(w)
	for row in requests:
		var uid:String=row.uid
		if not w.animals.has(uid):continue
		var a:Dictionary=w.animals[uid]
		for q in row.goals:
			if queue_ground(w,a,q,row.activity):
				results.append(uid)
				break
	if scoped:w.motion_grid={}
	return results
static func cancel_walk(a:Dictionary)->void:
	a.erase("rt_walk")
static func cancel_navigation(a:Dictionary)->void:
	cancel_walk(a)
	if not a.has("rt_space"): return
	if exercise_job(a): cancel_exercise(a); return
	var j:Dictionary=a.rt_space
	if j.returning: return
	j.returning=true; j.leg=maxi(0,int(j.leg)-1); j.velocity=0.0; j.blocked=0
	j.erase("journey");j.erase("forage_goal")
## Escape a permanently blocked ordinary job at its actual physical point.
## Airborne bodies enter the existing swept emergency descent; no snap to
## the original tile or free movement. Attached/deep-water jobs retain
## their own legal return owner.
static func stop_stalled(w,a:Dictionary)->bool:
	if a.has("rt_air") or a.attached!="" or a.has("underground") or w.duel_of(a.uid)!="":return false
	var p:=point3(w,a);var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	if not w.inside(cell) or p.z<0.0:return false
	if p.z>0.01 and not Profiles.flies(a):return false
	if p.z<=0.01 and not w.Entities.surface_passable(w,a,cell):return false
	var job:Dictionary=a.get("rt_space",{})
	if not job.is_empty() and (exercise_job(a) or job.get("action") in ["water_dive","rock_climb","climb"]):return false
	var goal:Vector2i=w.pos(a.get("space_route_goal",a.cell))
	if a.has("rt_walk"):goal=w.pos(a.rt_walk.goal)
	elif not job.is_empty():goal=w.pos(job.cell)
	elif w.resources.has(a.target):goal=w.pos(w.resources[a.target].cell)
	var journey:Dictionary=a.get("rt_walk",job).get("journey",{})
	var resource:String=journey.get("resource",a.target)
	var final_goal:Vector2i=w.pos(journey.get("goal",w.xy(goal)))
	if w.inside(final_goal):w.FoodSearch.reject(w,a,resource,final_goal,"no_progress")
	var search:Dictionary=a.get("forage_search",{})
	if w.FoodSearch.valid_cell(w,search.get("goal")):
		w.FoodSearch.reject(w,a,"",w.pos(search.goal),"search_no_progress")
	if w.resources.has(resource) and w.distance(cell,w.pos(w.resources[resource].cell))<=1:
		w.FoodSearch.reject(w,a,resource,cell,"contact_no_progress")
	if w.inside(goal):a.space_rejected_goal=w.xy(goal);a.space_goal_retry=w.minute+30
	if a.has("rt_walk") and goal!=cell:a.space_ground_reject=w.xy(goal);a.space_ground_retry=w.minute+30
	a.erase("rt_space");a.erase("rt_walk");a.erase("space_route_goal");w.SpatialMotion.release(a)
	w.journey_paths.erase(a.uid);w.FoodSearch.abandon(a);a.target=""
	a.cell=w.xy(cell);a.erase("rt_position")
	if p.z>0.01:
		a.rt_air=pack3(p);a.space_airborne=true;a.activity="land"
	else:
		a.space_airborne=false;a.flight_level=0;a.activity="rest"
		if Vector2(p.x,p.y).distance_to(Vector2(cell)*32.0)>0.001:a.rt_position=pack(Vector2(p.x,p.y))
	w.motion_grid.clear()
	w.event("survival_navigation_stalled",a.uid,{"point":pack3(p),"goal":w.xy(goal)})
	return true
## The fixed clock still advances in 60Hz units. Only an off-camera,
## ordinary autonomous job is admitted to the cheaper motion cadence.
## Pending elapsed ticks live on the authoritative job, so a save/load
## cannot award a future interval or repeat an already paid displacement.
static func valid_lod_wait(job:Dictionary, cadence:int=60)->bool:
	if not job.has("lod_wait"):return true
	var n:Variant=job.lod_wait
	return (n is int or n is float) and is_finite(float(n)) and n==floor(float(n)) and n>=1 and n<cadence

static func lod_eligible(w,a:Dictionary,job:Dictionary,space:bool)->bool:
	if job.has("point_goal"):return false
	var stride:int=int(w.get_meta("lod_motion_stride",1))
	var coarse:bool=stride==6 and w.expanded_formal_kanto and a.alive and int(a.hp)>0 and not a.is_egg and a.get("custody","wild")=="wild" and a.attached=="" and not a.has("underground") and not a.has("rt_air") and not a.has("bird_hunt") and not a.has("defense") and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and w.duel_of(a.uid)=="" and not w.rampage_ids.has(a.uid) and w.world_fields.is_empty() and w.field_runners.is_empty() and w.rampage_ids.is_empty()
	if coarse:
		if space:
			coarse=job.action in ["fly","hover","food_approach","drink_approach"] and job.tree=="" and job.host=="" and not job.has("float_site") and not job.has("motion") and not job.returning and float(job.point[2])>=0.0
		else:
			coarse=job.activity in ["crawl","seek_play","game_search","play_crawl","fly","hover","swim","shore_step","obstacle_step"] and not a.has("corpse_height")
	if coarse:
		var focus:Vector2i=w.get_meta("lod_motion_focus",Vector2i(-1,-1))
		var radius:int=int(w.get_meta("lod_motion_radius",32))
		var p:Vector2i=w.pos(a.cell)
		var q:Vector2i=w.pos(job.cell if space else job.goal)
		if w.inside(focus) and (maxi(absi(p.x-focus.x),absi(p.y-focus.y))<=radius or maxi(absi(q.x-focus.x),absi(q.y-focus.y))<=radius):coarse=false
		if w.inside(w.player_obstacle) and w.distance(p,w.player_obstacle)<=12:coarse=false
	return coarse

static func lod_cadence(w)->int:
	return 60 if w.get_meta("local_cohort_policy",false) and w.get_meta("local_rare_motion",false) else 18 if w.get_meta("local_cohort_policy",false) else 6

# Remote ordinary ground jobs own an elapsed arrival event, not a stream
# of acceleration proposals. The original legal adjacent edge and its
# arrival callbacks remain authoritative.
static func arrival_eligible(w,a:Dictionary,job:Dictionary)->bool:
	return w.get_meta("remote_arrival_events",false) and coarse_ground_eligible(w,a,job)

static func cohort_travel_eligible(w,a:Dictionary,job:Dictionary)->bool:
	return w.get_meta("cohort_travel_enabled",false) and coarse_ground_eligible(w,a,job)

static func habitat_clear(w,a:Dictionary,from:Vector2,to:Vector2,shape:Array=[])->bool:
	# A remote journey has no simultaneous body trajectory. Terrain still
	# blocks the complete edge, and the resulting occupied site must be legal.
	var f:=Vector3(from.x,from.y,0);var t:=Vector3(to.x,to.y,0)
	if not w.SpatialMotion.solid_clear(w,a,f,t,shape):return false
	var indexed:Variant=w.SpatialMotion.native_index_permits(w,a,t,t,shape)
	if indexed is bool:return indexed
	return w.SpatialMotion.landing_clear(w,a,Vector2i(roundi(to.x/32.0),roundi(to.y/32.0)))

static func coarse_ground_eligible(w,a:Dictionary,job:Dictionary)->bool:
	if job.has("point_goal"):return false
	if w.HumanNPC.boots_factor(w,a)!=1.0:return false
	if not w.get_meta("local_cohort_policy",false) or not w.expanded_formal_kanto or not navigation_allowed(w,a) or not ground_actor(a):return false
	if a.get("custody","wild")!="wild" or a.attached!="" or a.has("underground") or a.has("rt_air") or a.has("rt_space") or a.has("corpse_height") or a.has("trainer_id") or a.has("quest_id") or str(a.get("nickname",""))!="" or a.status!="NONE" or Profiles.aquatic_resident(a):return false
	if a.has("material_carry") or a.has("meat_carry") or a.has("bird_carry") or a.has("containment") or a.has("body_shape") or not a.courtship.is_empty() or a.leisure_id!="" or a.play_partner!="" or a.has("bird_hunt") or a.has("defense") or w.duel_of(a.uid)!="":return false
	if not w.world_fields.is_empty() or not w.field_runners.is_empty() or not w.rampage_ids.is_empty() or not w.RemoteCohorts.local_far(w,a):return false
	var q:Vector2i=w.pos(job.goal);var focus:Vector2i=w.get_meta("lod_motion_focus",Vector2i(-1,-1))
	if w.inside(focus) and maxi(absi(q.x-focus.x),absi(q.y-focus.y))<=int(w.get_meta("lod_motion_radius",32))+12:return false
	if w.inside(w.player_obstacle) and w.distance(q,w.player_obstacle)<=40:return false
	return w.distance(w.pos(a.cell),q)<=1 and job.activity in ["crawl","seek_play","game_search","play_crawl","fly","hover","shore_step","obstacle_step"]

static func cohort_travel(w,a:Dictionary,through:int)->int:
	if not a.get("rt_walk",{}).has("cohort_departure"):return 0
	var start:int=a.rt_walk.cohort_departure;var arrivals:=0
	# Use only the elapsed biological interval; chained edges consume the
	# same finite time budget. No per-frame acceleration or trajectory.
	for edge in range(8):
		var job:Dictionary=a.get("rt_walk",{})
		if not job.has("cohort_departure"):break
		if not cohort_travel_eligible(w,a,job) or a.energy<8.0:
			job.erase("cohort_departure");break
		var from:=point(a);var target:=Vector2(w.pos(job.goal))*32.0
		var speed_px:=arrival_speed(w,a)
		if speed_px<=0.01:job.erase("cohort_departure");break
		var duration:=maxi(1,ceili(from.distance_to(target)/speed_px*HZ))
		if through-start<duration:
			job.cohort_departure=start;break
		var shape:Array=w.SpatialMotion.cached_shape(w,a)
		var cost:float=from.distance_to(target)/32.0*0.16*float(shape[3])*w.movement_energy_factor()
		if a.energy<cost+8.0:cancel_walk(a);a.activity="sleep";break
		if not move(w,a,target,false,true,float(shape[3]),shape,DT*duration,true):
			cancel_walk(a);a.activity="search_failed";break
		start+=duration;arrivals+=1
		cancel_walk(a);w.totals.continuous_ground_arrivals=int(w.totals.get("continuous_ground_arrivals",0))+1
		if not w.Leisure.Games.race_arrived(w,a):w.continue_journey(a,job)
		if a.get("rt_walk",{}).has("cohort_departure"):a.rt_walk.cohort_departure=start
	return arrivals

static func arrival_speed(w,a:Dictionary)->float:
	var p:=Profiles.get_profile(a)
	var mode:="bird_walk" if p.get("body","")=="bird" else "rodent_walk" if p.get("behavior","")=="burrower" else "crawl"
	return locomotion_speed(w,a,mode,p)*w.Entities.Next.speed_factor(w,a)

# One admission/cadence calculation for parking and the fixed dispatcher.
# Zero means this job must remain at the native fixed-step cadence.
static func job_cadence(w,a:Dictionary,job:Dictionary,space:bool)->int:
	if not space and arrival_eligible(w,a,job):
		job.arrival_clock=true
		var distance:=point(a).distance_to(Vector2(w.pos(job.goal))*32.0)
		return clampi(ceili(distance/maxf(0.01,arrival_speed(w,a))*HZ),1,240)
	if not lod_eligible(w,a,job,space):return 0
	if job.has("arrival_clock"):
		job.erase("arrival_clock");job.erase("lod_wait")
	return lod_cadence(w)

static func lod_steps(w,a:Dictionary,job:Dictionary,space:bool)->int:
	var cadence:=job_cadence(w,a,job,space)
	if cadence==0:
		# A body entering the visible/sensitive tier resumes immediately at
		# the original per-step speed. Never release a delayed large jump.
		job.erase("lod_wait")
		job.erase("arrival_clock")
		return 1
	var waited:int=int(job.get("lod_wait",0))+1
	if waited<cadence:
		job.lod_wait=waited;w.lod_motion_waits+=1;return 0
	job.erase("lod_wait");w.lod_motion_updates+=1
	return waited

static func advance_walk(w,a:Dictionary,steps:int=1)->void:
	if not a.has("rt_walk"): return
	a.rt_walk.erase("cohort_departure")
	if not navigation_allowed(w,a) or not ground_actor(a) or a.attached!="": cancel_walk(a); return
	if w.environment_enabled and not Profiles.flies(a) and float(a.energy)<8.0:
		cancel_walk(a); a.activity="sleep"; return
	if a.rt_walk.get("arrival_clock",false) and arrival_eligible(w,a,a.rt_walk):
		var from:=point(a);var goal:Vector2i=w.pos(a.rt_walk.goal);var target:=Vector2(goal)*32.0
		var shape:Array=w.SpatialMotion.cached_shape(w,a);var velocity:Vector2=(target-from).normalized()*arrival_speed(w,a)
		var step:Vector2=(target-from).limit_length(velocity.length()*DT*steps)
		var motion:Array=[from,goal,target,float(shape[3]),velocity,step,shape]
		finish_walk(w,a,motion,null,true,steps)
		w.set_meta("remote_arrival_commits",int(w.get_meta("remote_arrival_commits",0))+1)
		return
	var motion:=walk_proposal(w,a) if steps==1 else _perf_impl_walk_proposal(w,a,DT*steps)
	finish_walk(w,a,motion,null,true,steps)
static func walk_proposal(w,a:Dictionary)->Array:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_walk_proposal(w, a)
	var t:=Time.get_ticks_usec()
	var result:Array=_perf_impl_walk_proposal(w, a)
	w.perf_add("detail_walk_proposal",t)
	return result
static func _perf_impl_walk_proposal(w,a:Dictionary,elapsed:float=DT)->Array:
	var job:Dictionary=a.rt_walk
	var from:=point(a); var goal:Vector2i=w.pos(job.goal); var target:=unpack(job.point_goal) if job.has("point_goal") else Vector2(goal)*32.0
	var delta:=target-from; var remaining:=delta.length()
	var profile:Dictionary=Profiles.get_profile(a)
	var aquatic:bool=Profiles.aquatic_resident(a,profile) or job.activity=="swim" and Profiles.capability(a,"surface_swim")
	var mode:String="escape" if a.get("defense",{}).get("phase","")=="flee" or job.activity in ["chase","race_run"] else "bird_walk" if profile.get("body","")=="bird" else "rodent_walk" if profile.get("behavior","")=="burrower" else "crawl"
	var direction:=delta.normalized()
	var vmax:float=(swim_speed(w,a,from,direction) if aquatic else locomotion_speed(w,a,mode,profile))*w.Entities.Next.speed_factor(w,a)
	if not aquatic:vmax*=w.Entities.Heightfield.slope_speed(w,w.pos(a.cell),goal)
	var shape:Array=w.SpatialMotion.cached_shape(w,a)
	var raw_inertia:float=shape[3]
	var inertia:=maxf(0.1,raw_inertia)
	var stopping_speed:=sqrt(2.0*maxf(vmax,0.01)/(0.12*inertia)*remaining)
	var desired:=direction*minf(vmax,stopping_speed)
	var velocity:=accelerate(a,unpack(job.velocity),desired,elapsed,raw_inertia)
	var step:=velocity*elapsed
	# Coarse ordinary locomotion follows the already admitted adjacent-cell
	# edge. Never overshoot a corner or cross two terrain receipt boundaries.
	if elapsed>DT:step=direction*minf(remaining,velocity.length()*elapsed)
	if step.length()>=remaining: step=delta
	return [from,goal,target,raw_inertia,velocity,step,shape if w.get_meta("exact_motion_context",true) else []]
static func finish_walk(w,a:Dictionary,motion:Array,accepted:Variant=null,admitted:bool=false,steps:int=1)->void:
	var job:Dictionary=a.rt_walk
	var from:Vector2=motion[0];var goal:Vector2i=motion[1];var target:Vector2=motion[2];var raw_inertia:float=motion[3];var velocity:Vector2=motion[4];var step:Vector2=motion[5]
	a.activity=job.activity
	var moved:bool
	if accepted==null:
		moved=step.length()>=0.000001 and move(w,a,from+step,false,true,raw_inertia,motion[6],DT*steps,false,admitted)
	else:
		moved=bool(accepted)
		if moved:
			# The batch admits only same-cell moves without external effects.
			# Preserve exact snapping, energy debit, and the authoritative row.
			var to:=unpack(pack(from+step))
			var cell:Vector2i=w.pos(a.cell)
			commit_ground(w,a,from,to,cell,cell,true,raw_inertia,[])
	if not moved:
		job.velocity=[0.0,0.0]; job.blocked=int(job.blocked)+steps
		if job.blocked>=60:
			if goal!=w.pos(a.cell): a.space_ground_reject=w.xy(goal); a.space_ground_retry=w.minute+30
			cancel_walk(a); a.activity="search_failed"
			if a.hunger>=30 or a.thirst>=48:
				var journey:Dictionary=job.get("journey",{})
				w.FoodSearch.fail_contact(w,a,journey.get("resource",a.target),w.pos(journey.get("goal",w.xy(goal))),"blocked_edge")
		return
	job.blocked=0; job.velocity=pack(velocity)
	a.direction=(6 if step.x>0 else 4) if absf(step.x)>absf(step.y) else (2 if step.y>0 else 8)
	if point(a).distance_to(target)<0.001:
		if not job.has("point_goal"):a.erase("rt_position")
		cancel_walk(a)
		w.totals.continuous_ground_arrivals=int(w.totals.get("continuous_ground_arrivals",0))+1
		if not job.has("point_goal") and not w.Leisure.Games.race_arrived(w,a): w.continue_journey(a,job)
# Ordered, event-free runs can share one native broadphase. Every boundary
# crossing, arrival, task callback, special medium or unsupported actor is
# an ordering barrier and executes through the original motor.
static func advance_walk_batch(w,ids:Array,start:int)->int:
	var index:Dictionary=w.motion_grid
	if not w.SpatialMotion.native_batch_ready or not index.has("native_rows") or not index.has("native_slots"):return 0
	var jobs:Array=[];var packed:=PackedVector3Array()
	for i in range(start,mini(ids.size(),start+60)):
		var a:Dictionary=w.animals[ids[i]]
		if not a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("underground") or a.has("corpse_height") or a.has("containment") or a.is_egg or not a.alive or a.get("space_airborne",false) or a.attached!="" or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty() or not index.native_slots.has(a.uid):break
		if not navigation_allowed(w,a) or not ground_actor(a) or (w.environment_enabled and not Profiles.flies(a) and float(a.energy)<8.0):break
		var motion:=walk_proposal(w,a)
		var from:Vector2=motion[0];var step:Vector2=motion[5];var to:=unpack(pack(from+step));var cell:Vector2i=w.pos(a.cell)
		if step.length()<0.000001 or from.distance_to(to)>TEST_MAX_PX*DT+0.001 or Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))!=cell or to.distance_to(Vector2(cell)*32.0)<0.001 or to.distance_to(motion[2])<0.001:break
		if not w.Entities.surface_passable(w,a,cell):break
		var f:=Vector3(from.x,from.y,0);var t:=Vector3(to.x,to.y,0);var slot:int=index.native_slots[a.uid]
		if index.native_rows[slot*3]!=f or not w.SpatialMotion.solid_clear(w,a,f,t):break
		jobs.append([a,motion]);packed.append(Vector3(slot,0,0));packed.append(t)
	if jobs.size()<2:return 0
	var mask:Variant=ClassDB.class_call_static("NextGenMotionNative","permits_batch",index.native_rows,packed)
	if not mask is int or mask<0:return 0
	w.native_batch_calls+=1;w.native_batch_proposals+=jobs.size()
	for i in range(jobs.size()):
		var ok:bool=(mask & (1<<i))!=0
		if ok:w.native_batch_accepted+=1
		finish_walk(w,jobs[i][0],jobs[i][1],ok)
	return jobs.size()

# Native integration across a bounded event-free interval. The script
# supplies the exact live shape/terrain data and retains every event
# boundary. No native actor, path or resource is a second owner.
static func native_ground_eligible(w,a:Dictionary)->bool:
	if a.get("rt_walk",{}).has("point_goal"):return false
	if w.HumanNPC.boots_factor(w,a)!=1.0:return false
	if a.get("rt_walk",{}).get("activity")=="swim":return false
	if a.is_empty() or not a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("corpse_height") or a.has("underground") or a.attached!="" or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty() or a.has("material_carry") or a.has("bird_carry") or Profiles.aquatic_resident(a) or w.SpatialMotion.airborne(a) or a.get("status") in ["PARALYSIS","SLEEP","FROZEN"]:return false
	if not navigation_allowed(w,a) or not ground_actor(a) or (w.environment_enabled and not Profiles.flies(a) and float(a.energy)<8.0):return false
	var extent:Vector3=w.SpatialMotion.core_volume(a)
	if extent.z>30.0:
		var p:Vector2i=w.pos(a.cell)
		var radius:=ceili(maxf(extent.x,extent.y)/32.0)+2
		if not w.Entities.Buildings.platform_cells(w,Rect2i(p-Vector2i.ONE*radius,Vector2i.ONE*(radius*2+1))).is_empty():return false
	return true
static func native_ground_terrain_current(w,record:Dictionary)->bool:
	if not record.has("sources"):return false
	for source in record.sources:
		var r:Dictionary=w.resources.get(source[0],{})
		if r.is_empty():return false
		var solid:bool=w.Entities.solid(r)
		if solid!=source[1] or (solid and w.Entities.trunk(r)!=source[2]):return false
	return true
static func append_native_ground_job(w,a:Dictionary,index:Dictionary,buffers:Dictionary,ordered_run:bool=false)->bool:
	if not index.native_slots.has(a.uid):return false
	var slot:int=index.native_slots[a.uid]
	var shape:Array=w.SpatialMotion.cached_shape(w,a)
	var full:Vector3=shape[0];var core:Vector3=shape[2]
	var cell:Vector2i=w.pos(a.cell);var center:=Vector2(cell)*32.0;var from:=point(a)
	if not w.walkable(cell) or index.native_rows[slot*3]!=Vector3(from.x,from.y,0):return false
	if center.x-16.0-full.x< -16.0 or center.y-16.0-full.y< -16.0 or center.x+16.0+full.x>(w.map_width-0.5)*32.0 or center.y+16.0+full.y>(w.map_height-0.5)*32.0:return false
	var first:=int(buffers.solids.size()/2)
	# Keep derived terrain rows through combat only while every candidate's
	# live solidity and collision shape still match the cached geometry.
	var cache:Dictionary=w.native_ground_static_cache
	var record:Dictionary=cache.get(a.uid,{})
	if record.get("minute",-1)!=w.minute or record.get("cell",Vector2i(-1,-1))!=cell or record.get("core",Vector3.ZERO)!=core or record.get("environment",null)!=w.environment_enabled or not native_ground_terrain_current(w,record):
		var terrain:=PackedVector3Array()
		var sources:Array=[]
		var radius:=16.0 if w.environment_enabled else 8.0
		var low:=Vector2i(floori((center.x-16.0-core.x-radius)/32.0),floori((center.y-16.0-core.y-radius)/32.0))
		var high:=Vector2i(ceili((center.x+16.0+core.x+radius)/32.0),ceili((center.y+16.0+core.y+radius)/32.0))
		for row in w.solid_candidates(Rect2i(low,high-low+Vector2i.ONE)):
			var r:Dictionary=w.resources[row[1]]
			var solid:bool=w.Entities.solid(r)
			var support:Vector3=w.Entities.trunk(r) if solid else Vector3.ZERO
			sources.append([row[1],solid,support])
			if not solid:continue
			var p:Vector2i=row[0]
			terrain.append(Vector3(p.x*32.0,p.y*32.0,support.z));terrain.append(core+support)
		record={"minute":w.minute,"cell":cell,"core":core,"environment":w.environment_enabled,"terrain":terrain,"sources":sources}
		if cache.size()>=512:cache.clear()
		cache[a.uid]=record
	buffers.solids.append_array(record.terrain)
	for p in w.SpatialMotion.player_collision_cells(w):
		if w.inside(p):
			buffers.solids.append(Vector3(p.x*32.0,p.y*32.0,0));buffers.solids.append(full+Vector3(10,10,24))
	var job:Dictionary=a.rt_walk
	var target:=Vector2(w.pos(job.goal))*32.0;var velocity:=unpack(job.velocity)
	var mode:float=MODE_MULTIPLIERS.get("escape" if a.get("defense",{}).get("phase","")=="flee" or job.activity in ["chase","race_run"] else "bird_walk" if Profiles.bird(a) else "rodent_walk" if Profiles.rodent(a) else "crawl",1.0)
	buffers.jobs.append_array(PackedFloat64Array([slot,target.x,target.y,velocity.x,velocity.y,float(a.energy),sqrt(clampf(w.individual.speed_stat(a)/SPEED_REFERENCE,0.0,1.0)),lerpf(0.45,1.0,clampf(Vitals.percent(a)/100.0,0.0,1.0)),mode,w.Entities.Thermal.speed(a) if w.environment_enabled else 1.0,float(shape[3]),w.Entities.Next.speed_factor(w,a)*w.Entities.Heightfield.slope_speed(w,cell,w.pos(job.goal)),w.movement_energy_factor(),center.x,center.y,1 if Profiles.flies(a) or not w.environment_enabled else 0,first,int(buffers.solids.size()/2)-first,int(job.blocked) if ordered_run else int(a.direction)]))
	return true
static func advance_ground_span(w,ids:Array,steps:int)->int:
	if ids.is_empty() or steps<2 or not w.size_variation_enabled or not w.native_index_enabled or not w.native_collision_enabled or not w.SpatialMotion.native_available() or not ClassDB.class_has_method("NextGenMotionNative","ground_span"):return 0
	if not w.space_segments.is_empty():return 0
	# The native interval is limited to ordinary dry walking without
	# callbacks, attachment, shared activities or condition changes.
	for uid in ids:
		var a:Dictionary=w.animals.get(uid,{})
		if not native_ground_eligible(w,a):return 0
	var index:Dictionary=w.SpatialMotion.grid_refresh(w,w.motion_index_cache)
	w.motion_index_cache=index
	if not index.has("native_rows"):return 0
	var buffers:Dictionary={"jobs":PackedFloat64Array(),"solids":PackedVector3Array()}
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if not append_native_ground_job(w,a,index,buffers):return 0
	var result:Variant=ClassDB.class_call_static("NextGenMotionNative","ground_span",index.native_rows,buffers.jobs,buffers.solids,mini(steps,32))
	if not result is PackedFloat64Array or result.is_empty():return 0
	var done:=int(result[0])
	if done<=0 or done>steps or result.size()!=1+ids.size()*6:return 0
	for i in range(ids.size()):
		var a:Dictionary=w.animals[ids[i]];var at:=1+i*6
		a.cell=w.xy(w.pos(a.cell))
		a.rt_position=[result[at],result[at+1]]
		a.rt_walk.velocity=[result[at+2],result[at+3]]
		a.rt_walk.blocked=0;a.activity=a.rt_walk.activity
		NutritionSize.pay_energy(a,result[at+4]);a.direction=int(result[at+5])
		w.SpatialMotion.grid_update(w,index,a)
	w.native_ground_span_calls+=1;w.native_ground_span_steps+=done;w.native_ground_span_actor_steps+=done*ids.size()
	return done
# Same fixed-step native run for ordinary walkers interspersed with
# complex actors. A prefix stops before every eventful/blocked actor.
static func advance_ground_run(w,ids:Array,start:int)->int:
	var index:Dictionary=w.motion_grid
	if index.is_empty() or not index.has("native_rows") or not w.space_segments.is_empty() or not w.SpatialMotion.native_context_ready or not ClassDB.class_has_method("NextGenMotionNative","ground_run"):return 0
	var token:int=w.SpatialMotion.native_context_token(index)
	if token<=0:return 0
	var buffers:Dictionary={"jobs":PackedFloat64Array(),"solids":PackedVector3Array()}
	var candidates:Array=[]
	# Duel members are ordering barriers, but unrelated walkers can retain
	# their packed inputs across the fixed steps of the same combat minute.
	# Field and rampage work can change arbitrary actors between those steps.
	var phase_reuse:bool=w.get_meta("native_ground_phase_reuse",true) and w.world_fields.is_empty() and w.field_runners.is_empty() and w.rampage_ids.is_empty()
	if not phase_reuse and not w.native_ground_phase_cache.is_empty():w.native_ground_phase_cache.clear()
	var cache:Dictionary=w.native_ground_phase_cache.get(start,{}) if phase_reuse else {}
	var reuse:bool=not cache.is_empty() and cache.minute==w.minute and cache.get("static_epoch",-1)==w.native_ground_static_epoch and cache.get("player_obstacle") == w.player_obstacle and cache.get("player_previous") == w.player_previous and start+cache.uids.size()<=ids.size()
	if reuse:
		for n in range(cache.uids.size()):
			var a:Dictionary=w.animals.get(ids[start+n],{})
			if a.is_empty() or a.uid!=cache.uids[n] or not native_ground_eligible(w,a) or w.duel_of(a.uid)!="" or not native_ground_terrain_current(w,w.native_ground_static_cache.get(a.uid,{})) or index.native_slots.get(a.uid,-1)!=cache.slots[n] or a.cell!=cache.cells[n] or point(a)!=cache.points[n] or index.native_rows[cache.slots[n]*3+1]!=cache.extents[n] or a.rt_walk.goal!=cache.goals[n] or a.rt_walk.activity!=cache.activities[n] or [a.energy,a.hp,a.rt_walk.velocity,a.rt_walk.blocked,a.get("defense",{}).get("phase", ""),a.get("status","")]!=cache.states[n]:
				reuse=false;break
			candidates.append(a)
	if reuse:
		buffers=cache.buffers
		if not (cache.get("resident",false) and cache.get("token",-1)==token):
			var jobs:PackedFloat64Array=buffers.jobs
			for n in range(candidates.size()):
				var a:Dictionary=candidates[n];var velocity:=unpack(a.rt_walk.velocity);var at:=n*19
				jobs[at+3]=velocity.x;jobs[at+4]=velocity.y;jobs[at+5]=float(a.energy);jobs[at+18]=int(a.rt_walk.blocked)
			buffers.jobs=jobs
		w.set_meta("native_ground_packed_reuses",int(w.get_meta("native_ground_packed_reuses",0))+candidates.size())
	else:
		candidates.clear()
		for i in range(start,mini(start+64,ids.size())):
			var a:Dictionary=w.animals[ids[i]]
			if not native_ground_eligible(w,a) or w.duel_of(a.uid)!="" or not append_native_ground_job(w,a,index,buffers,true):break
			candidates.append(a)
		if candidates.size()>=2 and phase_reuse:
			var uids:Array=[];var slots:Array=[];var cells:Array=[];var points:Array=[];var extents:Array=[];var goals:Array=[];var activities:Array=[];var states:Array=[]
			for a in candidates:
				uids.append(a.uid);slots.append(index.native_slots[a.uid]);cells.append(a.cell);points.append(point(a));extents.append(index.native_rows[index.native_slots[a.uid]*3+1]);goals.append(a.rt_walk.goal.duplicate());activities.append(a.rt_walk.activity)
				states.append([a.energy,a.hp,a.rt_walk.velocity.duplicate(),a.rt_walk.blocked,a.get("defense",{}).get("phase", ""),a.get("status","")])
			w.native_ground_phase_cache[start]={"minute":w.minute,"static_epoch":w.native_ground_static_epoch,"player_obstacle":w.player_obstacle,"player_previous":w.player_previous,"uids":uids,"slots":slots,"cells":cells,"points":points,"extents":extents,"goals":goals,"activities":activities,"states":states,"buffers":buffers}
	if candidates.size()<2:return 0
	var result:Variant=null
	var resident:bool=phase_reuse and w.get_meta("native_ground_resident",true) and ClassDB.class_has_method("NextGenMotionNative","ground_prepare") and ClassDB.class_has_method("NextGenMotionNative","ground_run_prepared")
	if resident:
		if not reuse or not cache.get("resident",false) or cache.get("token",-1)!=token:
			var prepared:Variant=ClassDB.class_call_static("NextGenMotionNative","ground_prepare",token,start,buffers.jobs,buffers.solids)
			if prepared is int and prepared==candidates.size():
				cache=w.native_ground_phase_cache[start];cache.token=token;cache.resident=true
			else:resident=false
		if resident:result=ClassDB.class_call_static("NextGenMotionNative","ground_run_prepared",token,start)
		# A zero prefix discards the resident native group (or reports that a
		# script mutation already invalidated it). Repack live kinematics before
		# the next prepare, while keeping the derived static geometry cache.
		if result is PackedFloat64Array and result.size()==1 and int(result[0])==0 and not cache.is_empty():cache.resident=false
	if result==null:result=ClassDB.class_call_static("NextGenMotionNative","ground_run",token,buffers.jobs,buffers.solids)
	if not result is PackedFloat64Array or result.is_empty():
		index.erase("native_context");return 0
	var done:=int(result[0])
	if done<0 or done>candidates.size() or result.size()!=1+done*6:
		index.erase("native_context");return 0
	for i in range(done):
		var a:Dictionary=candidates[i];var at:=1+i*6
		if int(result[at+5])==0:
			a.rt_walk.velocity=[0.0,0.0];a.rt_walk.blocked=int(a.rt_walk.blocked)+1;a.activity=a.rt_walk.activity
			if resident and not cache.is_empty():cache.states[i]=[a.energy,a.hp,a.rt_walk.velocity.duplicate(),a.rt_walk.blocked,a.get("defense",{}).get("phase", ""),a.get("status","")]
			w.set_meta("native_ground_run_blocked",int(w.get_meta("native_ground_run_blocked",0))+1)
			continue
		a.cell=w.xy(w.pos(a.cell));a.rt_position=[result[at],result[at+1]]
		a.rt_walk.velocity=[result[at+2],result[at+3]];a.rt_walk.blocked=0;a.activity=a.rt_walk.activity
		NutritionSize.pay_energy(a,result[at+4]);a.direction=int(result[at+5])
		if resident and not cache.is_empty():
			cache.points[i]=point(a)
			cache.states[i]=[a.energy,a.hp,a.rt_walk.velocity.duplicate(),a.rt_walk.blocked,a.get("defense",{}).get("phase", ""),a.get("status","")]
		var point_now:=point(a)
		var shape:Array=w.SpatialMotion.cached_shape(w,a)
		if not w.SpatialMotion.publish_walk_point(w,index,a,Vector3(point_now.x,point_now.y,0),shape,true):
			w.SpatialMotion.grid_update(w,index,a)
	if done>0:w.set_meta("native_ground_run_actors",int(w.get_meta("native_ground_run_actors",0))+done)
	return -done if done>0 and done<candidates.size() else done
# Detached restore checks the candidate world's terrain, never the
# receiving world's still-empty live index.
static func saved_walkable(w,a:Dictionary,p:Vector2i,water:Dictionary,resources:Dictionary,now:int,saved_solids:Variant=null)->bool:
	if not w.inside(p): return false
	var wet:bool=water.has(w.key(p))
	if Profiles.aquatic_resident(a):
		return wet and not w.Entities.Buildings.water_support(w,p,resources) and int(w.Entities.Basins.at(w,p,resources).get("environment",{}).get("frozen",{}).get(w.key(p),0))<=now
	if wet: return w.Entities.Buildings.water_support(w,p,resources) or (Profiles.capability(a,"surface_swim") and int(w.Entities.Basins.at(w,p,resources).get("environment",{}).get("frozen",{}).get(w.key(p),0))<=now)
	if saved_solids is Dictionary: return not saved_solids.has(p)
	for r in resources.values():
		if r.kind not in ["water","leaf"] and w.pos(r.cell)==p and w.Entities.solid(r): return false
	return true
static func valid_walk(w,a:Dictionary,saved_water:Variant=null,saved_resources:Variant=null,saved_minute:int=0,saved_solids:Variant=null)->bool:
	if not a.has("rt_walk"): return true
	var job:Variant=a.rt_walk
	if not job is Dictionary or not Profiles.mobile(a) or not ground_actor(a) or a.attached!="" or a.get("space_airborne",false) or a.has("rt_air"): return false
	if job.has("arrival_clock") and (not job.arrival_clock is bool or not job.arrival_clock):return false
	if job.has("cohort_departure"):
		var departure:Variant=job.cohort_departure
		if not (departure is int or departure is float) or not is_finite(float(departure)) or departure!=floor(float(departure)) or departure<0 or departure>(int(saved_minute/5)+1)*w.realtime_clock_steps() or job.has("lod_wait") or job.has("arrival_clock"):return false
	if not valid_lod_wait(job,240 if job.get("arrival_clock",false) else 60):return false
	if not valid_pair(job.get("goal"),maxf(w.map_width,w.map_height)) or not valid_pair(job.get("velocity"),TEST_MAX_PX) or unpack(job.velocity).length()>TEST_MAX_PX+0.001: return false
	for n in job.goal:
		if n!=floor(float(n)): return false
	var g:Vector2i=w.pos(job.goal)
	var passable:bool=saved_walkable(w,a,g,saved_water,saved_resources,saved_minute,saved_solids) if saved_water is Dictionary and saved_resources is Dictionary else w.Entities.surface_passable(w,a,g)
	if not passable:return false
	if job.has("point_goal"):
		if not a.get("player_avatar",false) or not valid_pair(job.point_goal,maxf(w.map_width,w.map_height)*32.0) or job.has("cohort_departure") or job.has("arrival_clock") or job.has("lod_wait"):return false
		var target:=unpack(job.point_goal)
		if Vector2i(roundi(target.x/32.0),roundi(target.y/32.0))!=g or point(a).distance_to(target)>24.01:return false
	elif w.distance(w.pos(a.cell),g)>1 or point(a).distance_to(Vector2(g)*32.0)>64.0:return false
	var b:Variant=job.get("blocked")
	return (b is int or b is float) and is_finite(float(b)) and b==floor(float(b)) and b>=0 and b<60 and job.get("activity") is String and ground_action(job.activity)

static func pack3(p:Vector3)->Array:
	return [snappedf(p.x,0.000001),snappedf(p.y,0.000001),snappedf(p.z,0.000001)]
static func unpack3(p:Array)->Vector3: return Vector3(float(p[0]),float(p[1]),float(p[2]))
static func ordinary_space(w,a:Dictionary)->bool:
	# Every activity uses the same navigation owner. Active real-time
	# combat remains exclusive; assembly is ordinary physical travel.
	return w.continuous_space_enabled and navigation_allowed(w,a)
static func medium_depth(a:Dictionary,move:String)->float:
	if move=="FLY":return 48.0 if Profiles.flies(a) else 0.0
	if move=="BOUNCE":return 24.0 if Profiles.biological_mobile(a) else 0.0
	if move=="DIG":return maxf(16.0,2.0*Body.collision_volume(a).z+4.0) if Profiles.digs(a) else 0.0
	return minf(16.0,Profiles.dive_depth(a)) if move=="DIVE" else 0.0
static func route3(w,a:Dictionary,origin:Vector3,dest:Vector3,host:String,action:String,resources:Dictionary)->Array:
	if action=="skill_medium":
		var depth:=medium_depth(a,host)
		if depth<=0 or depth>96 or origin.z!=0 or origin.distance_to(dest)>0.001:return []
		return [pack3(origin),pack3(origin+Vector3(0,0,depth if host in ["FLY","BOUNCE"] else -depth)),pack3(dest)]
	if action=="surface_cross":
		var out:Array=[]
		for p in w.Entities.Heightfield.crossing(w,origin,dest,{},w.Entities.Heightfield.can_climb(w,a)):out.append(pack3(p))
		return out
	if action=="building_walk":return w.Entities.Buildings.deck_route(w,a,origin,dest,host,resources)
	if action=="building_cross":return w.Entities.Buildings.cross_route(w,a,origin,dest,host,resources)
	if action=="hover":
		if not Profiles.hovers(a) or host!="" or origin.z!=0.0 or dest.z!=0.0 or origin.distance_to(dest)>32.001 or origin.distance_to(dest)<0.001: return []
		var lift:=Vector3(0,0,HOVER_HEIGHT)
		return [pack3(origin),pack3(origin+lift),pack3(dest+lift),pack3(dest)]
	if action=="water_dive":
		if Profiles.dive_depth(a)<=0 or origin.z!=0 or dest.z!=0 or origin.distance_to(dest)>0.001 or not host.begins_with("dive:"): return []
		var x:=host.get_slice(":",1); var y:=host.get_slice(":",2)
		if host.get_slice_count(":")!=3 or not x.is_valid_int() or not y.is_valid_int(): return []
		var target:=Vector3(int(x)*32.0,int(y)*32.0,0.0)
		var direction:=target-origin
		if Profiles.aquatic_resident(a):
			if direction.length_squared()>0.000001: return []
			return [pack3(origin),pack3(origin-Vector3(0,0,Profiles.dive_depth(a))),pack3(origin)]
		if absf(direction.x)+absf(direction.y)!=64.0 or (direction.x!=0 and direction.y!=0): return []
		var down:=target-Vector3(0,0,Profiles.dive_depth(a))
		return [pack3(origin),pack3(target),pack3(down),pack3(target),pack3(origin)]
	if action=="rock_climb":
		if not resources.has(host) or resources[host].kind not in ["rock","log","vine","ore","bamboo"] or not w.Entities.solid(resources[host]) or not Profiles.get_profile(a).get("climb",false): return []
		var r:Dictionary=resources[host]
		var root:=Vector3(r.cell[0]*32.0,r.cell[1]*32.0,0)
		var side:=origin-root
		if origin.z!=0 or dest.z!=0 or absf(side.x)+absf(side.y)!=32.0 or dest.distance_to(root-side)>0.01: return []
		var ext:Vector3=w.SpatialMotion.core_volume(a); var support:Vector3=w.Entities.trunk(r)
		var top:=2.0*support.z+ext.z+0.5
		return [pack3(origin),pack3(origin+Vector3(0,0,top)),pack3(dest+Vector3(0,0,top)),pack3(dest)]
	if action!="climb" or not Profiles.capability(a,"climb"): return [pack3(origin),pack3(dest)]
	if not resources.has(host) or resources[host].kind!="tree": return []
	var ascent:=origin.z<=0.001 and dest.z>0.0
	if not ascent and not (dest.z<=0.001 and origin.z>0.0): return []
	var ground:=origin if ascent else dest; var branch:=dest if ascent else origin
	var r:Dictionary=resources[host]; var root:=Vector3(r.cell[0]*32,r.cell[1]*32,0)
	var ext:Vector3=w.SpatialMotion.core_volume(a); var side:=ground-root
	if absf(side.x)<0.001 and absf(side.y)<0.001: return []
	# Ground approach, supported trunk surface, canopy-level traversal. The
	# footprint stays outside the solid host even during the vertical leg.
	var base:=root; var trunk:Vector3=w.Entities.trunk(r)
	if absf(side.x)>absf(side.y): base.x+=signf(side.x)*maxf(16.25,ext.x+trunk.x+0.25)
	else: base.y+=signf(side.y)*maxf(16.25,ext.y+trunk.y+0.25)
	var height:=maxf(branch.z,2.0*trunk.z+0.25+ext.z)
	var top:=Vector3(base.x,base.y,height); var crown:=Vector3(branch.x,branch.y,height)
	var raw:Array=[ground,base,top,crown,branch]
	if not ascent: raw.reverse()
	var result:Array=[]
	for p in raw:
		if result.is_empty() or unpack3(result[-1]).distance_to(p)>0.001: result.append(pack3(p))
	return result
static func route3_clear(w,a:Dictionary,route:Array,query:Dictionary={})->bool:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_route3_clear(w, a, route, query)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_route3_clear(w, a, route, query)
	w.perf_add("detail_route3_clear",t)
	return result
static func _perf_impl_route3_clear(w,a:Dictionary,route:Array,query:Dictionary={})->bool:
	if route.size()<2: return false
	if query.is_empty():query={}
	# All legs are read-only. Pack the same bodies once rather than
	# reconstructing the world for each leg of a trunk/canopy route.
	if w.expanded_formal_kanto and w.get_meta("exact_branch_search_context",true) and w.get_meta("exact_admission_context",true) and w.native_index_enabled and w.native_collision_enabled and w.motion_grid.is_empty() and w.space_segments.is_empty() and not a.has("underground"):
		if not query.has("admission"):query.admission=w.SpatialMotion.landing_context(w,a)
		var ctx:Dictionary=query.admission
		if not ctx.is_empty():
			var shape:Array=w.SpatialMotion.cached_shape(w,a)
			for i in range(1,route.size()):
				var f:=unpack3(route[i-1]);var t:=unpack3(route[i])
				var ok:Variant=ClassDB.class_call_static("NextGenMotionNative","permits_index",shape[1],shape[0],f,t,ctx.rows,ctx.slot)
				if not ok is bool:
					if not clear3(w,a,f,t):return false
				elif not ok or not w.SpatialMotion.solid_clear(w,a,f,t,shape):return false
			return true
	for i in range(1,route.size()):
		if not clear3(w,a,unpack3(route[i-1]),unpack3(route[i])): return false
	return true
# Exercise is a bounded round trip on the same physical body and clock.
# No free jump, artificial success, or second position registry.
static func exercise_route(a:Dictionary,origin:Vector3,action:String,direction:int)->Array:
	var scale:=Profiles.Size.scale(a)
	if action=="hop":
		return [pack3(origin),pack3(origin+Vector3(0,0,6.0*scale)),pack3(origin)]
	if action=="roll":
		var d:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(direction,Vector2.ZERO)
		return [pack3(origin),pack3(origin+Vector3(d.x,d.y,0)*minf(15.0,12.0*scale)),pack3(origin)]
	return []
static func queue_exercise(w,a:Dictionary,action:String,session:String)->bool:
	if not w.continuous_space_enabled or not Profiles.mobile(a) or (Profiles.get_profile(a).body!="worm" and not (Profiles.bird(a) and action=="hop")) or a.attached!="" or w.SpatialMotion.airborne(a) or a.has("rt_air") or a.has("rt_walk") or a.has("rt_space") or a.has("rt_position") or w.duel_of(a.uid)!="" or a.leisure_id!=session or not w.activities.has(session) or w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	var s:Dictionary=w.activities[session]
	if action not in ["hop","roll"] or s.mode!=action or not s.members.has(a.uid) or s.members[a.uid].role!="performer" or w.pos(s.members[a.uid].slot)!=w.pos(a.cell): return false
	var origin:=Vector3(a.cell[0]*32,a.cell[1]*32,0)
	var route:=exercise_route(a,origin,action,int(a.direction))
	if not route3_clear(w,a,route): return false
	if not w.admit_motion(a,true):return false
	a.rt_space={"from":pack3(origin),"to":pack3(origin),"point":pack3(origin),"route":route,"leg":1,"velocity":0.0,"cell":a.cell.duplicate(),"band":0,"air":false,"tree":"","slot":-1,"host":"","action":action,"blocked":0,"returning":false,"session":session,"exercise_direction":int(a.direction)}
	if not valid_space(w,a,w.resources): a.erase("rt_space"); return false
	a.activity=action; w.event("exercise_started",a.uid,{"mode":action,"session":session,"route":route.duplicate(true)})
	return true
static func queue_drink(w,a:Dictionary,site:Dictionary)->bool:
	return queue_contact(w,a,site,"drink_approach")
static func queue_food(w,a:Dictionary,site:Dictionary)->bool:
	return queue_contact(w,a,site,"food_approach")
static func swim_valid(w,a:Dictionary,from:Vector3,to:Vector3,water:Dictionary)->bool:
	if Profiles.swim_depth(a)==0 or a.attached!="" or from.z!=0 or to.z!=0: return false
	var p:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0)); var q:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	if from.distance_to(Vector3(p.x*32,p.y*32,0))>0.01 or to.distance_to(Vector3(q.x*32,q.y*32,0))>0.01: return false
	var d:=q-p; var length:=absi(d.x)+absi(d.y)
	if length<2 or length>(8 if Profiles.swim_depth(a)>1 else 4) or (d.x!=0 and d.y!=0) or not w.inside(p) or not w.inside(q) or water.has(w.key(p)) or water.has(w.key(q)): return false
	var step:=Vector2i(signi(d.x),signi(d.y))
	for i in range(1,length):
		var cell:=p+step*i
		if not water.has(w.key(cell)) or (Profiles.swim_depth(a)==1 and not w.DIRS.any(func(s):return not water.has(w.key(cell+s)))): return false
	return true
static func dive_valid(w,a:Dictionary,route:Array,water:Dictionary,resources:Dictionary,now:int)->bool:
	if Profiles.aquatic_resident(a):
		if route.size()!=3 or Profiles.dive_depth(a)<=0: return false
		var p:=unpack3(route[0]); var down:=unpack3(route[1])
		var at:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
		var frozen:Dictionary=w.Entities.Basins.at(w,at,resources).get("environment",{}).get("frozen",{})
		return w.inside(at) and water.has(w.key(at)) and not w.DIRS.any(func(d):return not water.has(w.key(at+d))) and int(frozen.get(w.key(at),0))<=now and p.z==0.0 and down.distance_to(p-Vector3(0,0,Profiles.dive_depth(a)))<0.001 and unpack3(route[2]).distance_to(p)<0.001
	if route.size()!=5 or Profiles.dive_depth(a)<=0: return false
	var p:=unpack3(route[0]); var q:=unpack3(route[1])
	var start:=Vector2i(roundi(p.x/32),roundi(p.y/32)); var target:=Vector2i(roundi(q.x/32),roundi(q.y/32))
	var middle:Vector2i=start+(target-start)/2
	var ice:Dictionary=w.Entities.Basins.at(w,middle,resources).get("environment",{}).get("frozen",{})
	return w.inside(start) and w.inside(target) and not water.has(w.key(start)) and water.has(w.key(middle)) and water.has(w.key(target)) and not w.DIRS.any(func(d):return not water.has(w.key(target+d))) and int(ice.get(w.key(middle),0))<=now and int(ice.get(w.key(target),0))<=now
static func queue_dive(w,a:Dictionary,target:Vector2i)->bool:
	if not w.environment_enabled or not ordinary_space(w,a) or a.has("rt_space") or a.has("rt_walk") or a.has("rt_position") or a.has("material_carry") or a.has("cave_food") or a.has("meat_carry") or a.attached!="" or w.duel_of(a.uid)!="" or a.energy<65 or a.hunger>=25 or a.thirst>=35 or not w.Defense.grounded(a): return false
	var origin:=Vector3(a.cell[0]*32.0,a.cell[1]*32.0,0)
	var host:="dive:%d:%d"%[target.x,target.y]
	var route:=route3(w,a,origin,origin,host,"water_dive",w.resources)
	if not dive_valid(w,a,route,w.water_cells,w.resources,w.minute): return false
	if not w.admit_motion(a,true):return false
	a.rt_space={"from":pack3(origin),"to":pack3(origin),"point":pack3(origin),"route":route,"leg":1,"velocity":0.0,"cell":a.cell.duplicate(),"band":0,"air":false,"tree":"","slot":-1,"host":host,"action":"water_dive","blocked":0,"returning":false}
	if not valid_space(w,a,w.resources,w.water_cells) or not route3_clear(w,a,route):
		a.erase("rt_space"); return false
	a.activity="swim"; w.event("terrain_motion_started",a.uid,{"mode":"water_dive","route":route.duplicate(true)})
	return true
static func swim_speed(w,a:Dictionary,point:Vector2,direction:Vector2)->float:
	var current:Vector2=w.Entities.water_current(w,Vector2i(roundi(point.x/32.0),roundi(point.y/32.0)))
	var base:=locomotion_speed(w,a,"crawl")*0.45
	var along:=current.dot(direction)
	var across:float=(current-direction*along).length()
	# The swimmer compensates cross-current drift to remain in the narrow
	# traversable lane; that compensation spends part of its thrust budget.
	return clampf(sqrt(maxf(0.0,base*base-across*across))+along,8.0,TEST_MAX_PX)
static func water_reserved(w,cell:Vector2i)->bool:
	var p:=Vector2(cell)*32.0
	for a in w.animals.values():
		var job:Dictionary=a.get("rt_space",{})
		if job.get("action") not in ["swim","water_dive"]: continue
		for i in range(1,job.route.size()):
			var from:=unpack3(job.route[i-1]); var to:=unpack3(job.route[i])
			var u:=Vector2(from.x,from.y); var v:=Vector2(to.x,to.y)
			if Geometry2D.get_closest_point_to_segment(p,u,v).distance_to(p)<16.0: return true
	return false
const LocalReach=preload("res://runtime/ecology/ecology_local_reach.gd")
static func terrain_shortcut(w,a:Dictionary,goal:Vector2i,normal:Array,blocked:Dictionary)->bool:
	if not w.environment_enabled or not w.continuous_space_enabled or a.attached!="" or a.has("rt_position") or a.has("material_carry") or w.Defense.active(a) or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty(): return false
	var here:Vector2i=w.pos(a.cell)
	if w.Entities.Heightfield.enabled(w) and Profiles.capability(a,"climb") and (normal.is_empty() or normal.size()>w.distance(here,goal)+4):
		for d:Vector2i in w.DIRS:
			var q:=here+d
			if w.distance(q,goal)<w.distance(here,goal) and not blocked.has(w.key(q)) and queue_surface(w,a,q,false):return true
	if goal==w.player_obstacle or (goal!=here and blocked.has(w.key(goal))): return false
	var prune:bool=w.expanded_formal_kanto and w.get_meta("exact_job_prune",true)
	if prune:
		# Identical mandatory admission predicates in queue_terrain. A
		# rejected job cannot alter any actor or consume any resource.
		if not ordinary_space(w,a) or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.SpatialMotion.airborne(a) or w.duel_of(a.uid)!="" or a.energy<45 or a.hunger>=35 or a.thirst>=45 or not w.walkable(here):return false
		if not Profiles.get_profile(a).get("climb",false) and Profiles.swim_depth(a)<=0:return false
		# All path edges are cardinal; every shortcut pays two extra
		# traversal units. A shortest normal route cannot be improved.
		if not normal.is_empty() and normal.size()<=w.distance(here,goal)+2:return false
	var distances:Dictionary={};var distance_ready:=false
	if not prune and not normal.is_empty() and normal.size()<=12:
		distances=LocalReach.distances(w,goal,normal.size(),blocked)
		distance_ready=true
	var options:Array=[]
	for d in w.DIRS:
		if w.distance(here+d,goal)>=w.distance(here,goal): continue
		var id:String=w.resource_at(here+d)
		for length in range(2,9 if Profiles.swim_depth(a)>1 else 5):
			var dest:Vector2i=here+d*length
			if blocked.has(w.key(dest)) or not w.walkable(dest) or w.distance(dest,goal)>=w.distance(here,goal): continue
			var mode:="rock_climb" if length==2 and w.resources.get(id,{}).get("kind") in ["rock","log","vine","ore","bamboo"] else "swim"
			if mode=="swim" and not swim_valid(w,a,Vector3(here.x*32,here.y*32,0),Vector3(dest.x*32,dest.y*32,0),w.water_cells): continue
			if mode=="rock_climb" and not Profiles.get_profile(a).get("climb",false): continue
			if prune and not normal.is_empty() and length+w.distance(dest,goal)+2>=normal.size():continue
			if prune and not distance_ready:
				distance_ready=true
				if not normal.is_empty() and normal.size()<=12:distances=LocalReach.distances(w,goal,normal.size(),blocked)
			var tail_count:int=0
			if not distances.is_empty():
				if not distances.has(dest): continue
				tail_count=int(distances[dest])
			else:
				var tail:Array=w.route(dest,goal,false,blocked)
				if dest!=goal and tail.is_empty(): continue
				tail_count=tail.size()
			var cost:int=tail_count+length+2
			if not normal.is_empty() and normal.size()<=cost: continue
			options.append({"goal":dest,"mode":mode,"id":id if mode=="rock_climb" else "","cost":cost})
	options.sort_custom(func(x,y):return x.cost<y.cost if x.cost!=y.cost else w.key(x.goal)<w.key(y.goal))
	for choice in options:
		if queue_terrain(w,a,choice.goal,choice.mode,choice.id): return true
	return false
static func queue_surface(w,a:Dictionary,p:Vector2i,allow_fall:bool=true)->bool:
	var h=w.Entities.Heightfield
	if not h.enabled(w) or a.has("underground") or a.has("rt_position") or a.has("rt_air") or a.attached!="" or w.SpatialMotion.airborne(a) or w.duel_of(a.uid)!="" or not w.walkable(p) or a.energy<8:return false
	var here:Vector2i=w.pos(a.cell)
	if w.distance(here,p)!=1:return false
	var rise:int=h.height(w,p)-h.height(w,here)
	if absi(rise)<=h.MAX_WALK_RISE:return false
	if rise>0 and not h.can_climb(w,a):return false
	if rise<0 and not allow_fall and not h.can_climb(w,a):return false
	return queue_space(w,a,Vector3(p.x*32,p.y*32,0),p,0,false,"surface_cross")
static func queue_terrain(w,a:Dictionary,dest:Vector2i,mode:String,resource:String="")->bool:
	if not w.environment_enabled or not ordinary_space(w,a) or a.has("rt_walk") or a.has("rt_space") or a.has("rt_position") or a.has("rt_air") or a.attached!="" or w.SpatialMotion.airborne(a) or w.duel_of(a.uid)!="" or a.energy<(5.0 if mode=="building_cross" else 45.0) or (mode!="building_cross" and (a.hunger>=35 or a.thirst>=45)) or not w.walkable(dest) or not w.walkable(w.pos(a.cell)): return false
	var origin:=Vector3(point(a).x,point(a).y,0)
	var to:=Vector3(dest.x*32,dest.y*32,0)
	if mode not in ["rock_climb","swim","building_cross"]: return false
	if mode=="swim":
		if not swim_valid(w,a,origin,to,w.water_cells): return false
		var p:Vector2i=w.pos(a.cell); var step:=Vector2i(signi(dest.x-p.x),signi(dest.y-p.y))
		for i in range(1,w.distance(p,dest)):
			if not w.Entities.liquid_at(w,p+step*i): return false
	var route:=route3(w,a,origin,to,resource,mode,w.resources)
	if not w.admit_motion(a,true):return false
	a.rt_space={"from":pack3(origin),"to":pack3(to),"point":pack3(origin),"route":route,"leg":1,"velocity":0.0,"cell":w.xy(dest),"band":0,"air":false,"tree":"","slot":-1,"host":resource,"action":mode,"blocked":0,"returning":false}
	if not valid_space(w,a,w.resources,w.water_cells) or not route3_clear(w,a,route):
		a.erase("rt_space"); return false
	a.activity="climb" if mode in ["rock_climb","building_cross"] else "swim"
	w.event("terrain_motion_started",a.uid,{"mode":mode,"resource":resource,"route":route.duplicate(true)})
	return true
static func queue_building_cross(w,a:Dictionary,host:String)->bool:
	if a.is_empty():return false
	for goal in w.Entities.Buildings.cross_goals(w,a,host):
		if queue_terrain(w,a,goal,"building_cross",host):return true
	return false
static func queue_deck(w,a:Dictionary,p:Vector2i)->bool:
	var b=w.Entities.Buildings
	if a.is_empty() or a.has("underground") or a.has("rt_position") or a.has("rt_air") or w.duel_of(a.uid)!="" or not w.inside(p) or w.distance(w.pos(a.cell),p)!=1:return false
	var r:Dictionary=b.elevated_at(p,w.resources)
	if not r.is_empty() and (b.deck_supported(w,a) or b.access_mode(w,a,r)!=""):
		return r.occupants.is_empty() and queue_space(w,a,b.deck_point(w,a,r),p,0,false,"building_walk",r.id,0)
	if b.deck_supported(w,a) and w.walkable(p):
		return queue_space(w,a,Vector3(p.x*32,p.y*32,0),p,0,false,"building_walk")
	return false
static func queue_contact(w,a:Dictionary,site:Dictionary,action:String)->bool:
	if site.is_empty() or not ordinary_space(w,a) or a.has("rt_walk") or a.has("rt_space") or a.attached!="" or w.SpatialMotion.airborne(a): return false
	if w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	var origin:=Vector3(point(a).x,point(a).y,0)
	var dest:=Vector3(site.stand.x,site.stand.y,0)
	if origin.distance_to(dest)<0.001 or not clear3(w,a,origin,dest): return false
	if not w.admit_motion(a,true):return false
	a.rt_space={"from":pack3(origin),"to":pack3(dest),"point":pack3(origin),"route":[pack3(origin),pack3(dest)],"leg":1,"velocity":0.0,"cell":a.cell.duplicate(),"band":0,"air":false,"tree":"","slot":-1,"host":"","action":action,"blocked":0,"returning":false}
	if action=="food_approach": a.rt_space.resource=site.resource
	if not valid_space(w,a,w.resources): a.erase("rt_space"); return false
	a.activity="seek_play" if Profiles.flies(a) else "crawl"
	return true
static func exercise_job(a:Dictionary)->bool:
	return a.get("rt_space",{}).get("action","") in ["hop","roll"]
static func cancel_exercise(a:Dictionary)->void:
	if not exercise_job(a): return
	var j:Dictionary=a.rt_space
	if not j.returning:
		j.returning=true
		# During the return leg, continue to the origin, rather than climbing
		# again or rolling away from the safe support point.
		if int(j.leg)==1: j.leg=0
		else: j.leg=2
		j.velocity=0.0
static func queue_space(w,a:Dictionary,to:Vector3,cell:Vector2i,band:int,air:bool,action:String,tree:String="",slot:int=-1,query:Dictionary={})->bool:
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid)
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_queue_space(w, a, to, cell, band, air, action, tree, slot, query)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_queue_space(w, a, to, cell, band, air, action, tree, slot, query)
	w.perf_add("detail_queue_space",t)
	return result
static func _perf_impl_queue_space(w,a:Dictionary,to:Vector3,cell:Vector2i,band:int,air:bool,action:String,tree:String="",slot:int=-1,query:Dictionary={})->bool:
	if not ordinary_space(w,a) or a.has("rt_space") or a.has("rt_walk") or w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	var origin:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a))
	if Profiles.temporary_lift(a) and w.minute>=int(a.body_shape.until) and to.z>0.01:return false
	# A grounded exhausted flier must recover before climbing into the air.
	if Profiles.flies(a) and origin.z<=0.01 and to.z>0.01 and a.energy<20.0: return false
	if origin.distance_to(to)<0.001 or origin.distance_to(to)>256: return false
	var host:String=tree if tree!="" else str(a.attached)
	if tree!="" and (not w.resources.has(tree) or not w.SpatialMotion.branch_load_clear(w,a,w.resources[tree],slot)): return false
	var route:=route3(w,a,origin,to,host,action,w.resources)
	if not route3_clear(w,a,route,query): return false
	if not w.admit_motion(a,true):return false
	a.rt_space={"from":pack3(origin),"to":pack3(to),"point":pack3(origin),"route":route,"leg":1,"velocity":0.0,"cell":w.xy(cell),"band":band,"air":air,"tree":tree,"slot":slot,"host":host,"action":action,"blocked":0,"returning":false}
	if not valid_space(w,a,w.resources): a.erase("rt_space"); return false
	a.activity=action
	return true
## Respiration belongs to the actual transit job. Air is replenished on
## reaching the surface, not by a five-minute scheduler or a visual pose.
static func respiration_step(w,a:Dictionary,j:Dictionary)->void:
	if (j.action!="water_dive" and not (j.action=="skill_medium" and j.host=="DIVE")) or float(j.point[2])>=0.0:
		j.erase("breath_used"); return
	var breath:Dictionary=Profiles.get_profile(a).respiration
	if breath.medium!="air": return
	var cap:int=int(breath.reserve_ticks)
	j.breath_used=mini(cap+3600,int(j.get("breath_used",0))+1)
	var destination:=unpack3(j.route[int(j.leg)])
	# Reuse the motor's legal reversed route; never teleport to the surface.
	if not j.returning and destination.z<float(j.point[2]) and int(j.breath_used)>=cap/2:
		cancel_navigation(a)
		w.event("dive_breath_return",a.uid,{"used":j.breath_used,"capacity":cap})
	if int(j.breath_used)>=cap and (int(j.breath_used)-cap)%60==0:
		Vitals.harm(w,a,5.0)
		w.event("dive_hypoxia",a.uid,{"used":j.breath_used,"capacity":cap})
# Remote event span: use the existing motor integrator in scalar shadows.
# Commit only a swept interval with no contact, cell-entry, arrival or medium
# event. Unsupported or crowded paths fall back to ordinary fixed steps.
static func remote_motion_plan(w,a:Dictionary,steps:int)->Dictionary:
	if w.HumanNPC.boots_factor(w,a)!=1.0:return {}
	if not a.alive or a.is_egg or a.hp<=0 or a.attached!="" or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty() or a.has("underground") or a.has("rt_air") or a.has("corpse_height") or a.has("material_carry") or a.has("bird_carry") or Profiles.aquatic_resident(a):return {}
	var walking:bool=a.has("rt_walk")
	if walking and (a.has("rt_space") or w.SpatialMotion.airborne(a) or not navigation_allowed(w,a) or not ground_actor(a)):return {}
	if not walking:
		var j:Dictionary=a.get("rt_space",{})
		if j.is_empty() or j.action not in ["fly","hover","food_approach","drink_approach"] or j.tree!="" or j.host!="" or j.has("float_site") or j.has("breath_used"):return {}
	var shadow:=a.duplicate()
	var field:="rt_walk" if walking else "rt_space"
	shadow[field]=a[field].duplicate()
	var points:Array=[]
	for i in range(steps):
		if walking:
			if w.environment_enabled and not Profiles.flies(shadow) and float(shadow.energy)<8.0:return {}
			var motion:=walk_proposal(w,shadow)
			var f:Vector2=motion[0];var t:=unpack(pack(f+Vector2(motion[5])))
			var step:Vector2=motion[5];var goal:Vector2=motion[2]
			if step.length()<0.000001 or not t.is_finite() or f.distance_to(t)>TEST_MAX_PX*DT+0.001 or Vector2i(roundi(t.x/32.0),roundi(t.y/32.0))!=w.pos(shadow.cell) or t.distance_to(goal)<0.001:return {}
			if points.is_empty():points.append(Vector3(f.x,f.y,0))
			points.append(Vector3(t.x,t.y,0))
			shadow.energy=snappedf(maxf(0.0,float(shadow.energy)-f.distance_to(t)/32.0*0.16*float(motion[3])*w.movement_energy_factor()),0.000001)
			if t.distance_to(Vector2(w.pos(shadow.cell))*32.0)<0.0005:shadow.erase("rt_position")
			else:shadow.rt_position=pack(t)
			shadow.rt_walk.velocity=pack(motion[4]);shadow.rt_walk.blocked=0;shadow.activity=shadow.rt_walk.activity
			shadow.direction=(6 if step.x>0 else 4) if absf(step.x)>absf(step.y) else (2 if step.y>0 else 8)
		else:
			var motion:=space_motion_plan(w,shadow,false)
			var f:Vector3=motion[0];var target:Vector3=motion[1];var delta:Vector3=motion[2];var t:Vector3=motion[3]
			if not t.is_finite() or t.distance_to(target)<=0.001 or t.z<0.0:return {}
			if t.z==0.0 and not w.walkable(Vector2i(roundi(t.x/32.0),roundi(t.y/32.0))):return {}
			if points.is_empty():points.append(f)
			points.append(t)
			shadow.rt_space.velocity=snappedf(float(motion[4]),0.000001);shadow.rt_space.blocked=0;shadow.rt_space.point=pack3(t)
			if absf(delta.x)+absf(delta.y)>0.01:shadow.direction=(6 if delta.x>0 else 4) if absf(delta.x)>absf(delta.y) else (2 if delta.y>0 else 8)
			shadow.energy=snappedf(maxf(0.0,float(shadow.energy)-f.distance_to(t)/32.0*float(motion[5])*float(motion[6])*w.movement_energy_factor()),0.000001)
	var first:Vector3=points[0];var last:Vector3=points[-1]
	if first.distance_to(last)<0.001:return {}
	for point_now in points:
		if Geometry3D.get_closest_point_to_segment(point_now,first,last).distance_to(point_now)>0.001:return {}
	var shape:Array=w.SpatialMotion.cached_shape(w,a).duplicate()
	shape[0]=Vector3(shape[0])+Vector3.ONE*0.004;shape[2]=Vector3(shape[2])+Vector3.ONE*0.004
	if not w.SpatialMotion.solid_clear(w,a,first,last,shape):return {}
	return {"shadow":shadow,"field":field,"first":first,"last":last,"shape":shape}
static func remote_bounds(w,a:Dictionary,f:Vector3,t:Vector3)->Array:
	var shape:Array=w.SpatialMotion.cached_shape(w,a)
	var ext:Vector3=Vector3(shape[0])+Vector3.ONE*0.006
	var lo:Vector3=f.min(t)-ext;var hi:Vector3=f.max(t)+ext
	return [AABB(lo,hi-lo),w.SpatialMotion.projected_bounds(shape[1],f,t).grow(0.006)]
static func advance_remote_span(w,steps:int)->int:
	if steps<2 or not w.duels.is_empty() or not w.isolated_motion_queue() or not w.space_segments.is_empty():return 0
	var plans:Dictionary={};var bounds:Dictionary={}
	for a in w.animals.values():
		if w.motor_active(a):
			var plan:=remote_motion_plan(w,a,steps)
			if plan.is_empty():return 0
			plans[a.uid]=plan;bounds[a.uid]=remote_bounds(w,a,plan.first,plan.last)
		elif w.visible_body(a):
			var at:=point3(w,a);bounds[a.uid]=remote_bounds(w,a,at,at)
	if plans.is_empty():return 0
	# All-body and all-projection separation also excludes cumulative
	# occlusion against a common static neighbor.
	for uid in plans:
		for other in bounds:
			if uid==other:continue
			if bounds[uid][0].intersects(bounds[other][0]) or bounds[uid][1].intersects(bounds[other][1]):return 0
	for uid in plans:
		var a:Dictionary=w.animals[uid];var plan:Dictionary=plans[uid];var shadow:Dictionary=plan.shadow
		NutritionSize.pay_energy(a,shadow.energy);a.direction=shadow.direction;a.activity=shadow.activity
		a[plan.field]=shadow[plan.field]
		if plan.field=="rt_walk":
			a.cell=w.xy(w.pos(a.cell))
			if shadow.has("rt_position"):a.rt_position=shadow.rt_position
			else:a.erase("rt_position")
	w.remote_event_spans+=1;w.remote_event_steps+=steps;w.remote_event_actor_steps+=steps*plans.size()
	return steps

static func space_motion_plan(w,a:Dictionary,exercise:bool)->Array:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_space_motion_plan(w, a, exercise)
	var t:=Time.get_ticks_usec()
	var result:Array=_perf_impl_space_motion_plan(w, a, exercise)
	w.perf_add("detail_space_motion_plan",t)
	return result
static func _perf_impl_space_motion_plan(w,a:Dictionary,exercise:bool,elapsed:float=DT)->Array:
	var j:Dictionary=a.rt_space; var from:=unpack3(j.point); var to:=unpack3(j.route[int(j.leg)]); var delta:=to-from
	a.activity=("seek_play" if Profiles.flies(a) else "crawl") if j.action in ["drink_approach","food_approach"] else "climb" if j.action in ["rock_climb","building_cross","building_walk"] else "crawl" if j.action=="climb" and from.z==0.0 and to.z==0.0 else j.action
	var inertia:=maxf(0.1,Profiles.Size.inertia(a,Profiles.get_profile(a)))
	var mode:String="climb" if j.action in ["climb","rock_climb","building_cross","building_walk"] else "flight_escape" if a.get("defense",{}).get("phase","")=="flee" else "fly"
	var crossing:bool=j.action=="surface_cross"
	var from_world:Vector3=from;var to_world:Vector3=to
	if crossing:
		from_world=w.Entities.Heightfield.absolute(w,from);to_world=w.Entities.Heightfield.absolute(w,to)
		delta=to_world-from_world
		mode="climb";a.activity="climb"
		if delta.z< -0.01 and not w.Entities.Heightfield.can_climb(w,a):
			mode="dive";a.activity="fall"
	if j.action=="hover": mode="crawl"
	var explicit:String=j.get("motion","")
	if not explicit.is_empty() and j.action=="fly" and (from.z>0.0 or to.z>0.0):
		if explicit=="dive": explicit="dive" if delta.z< -0.01 else "pull_up" if delta.z>0.01 else "glide"
		elif explicit=="pull_up" and delta.z< -0.01: explicit="dive"
		mode="glide" if explicit=="glide" and absf(delta.z)<0.01 else "dive" if explicit=="dive" else "fast_fly" if explicit=="race_fly" else "flight_escape" if explicit=="chase" else "fly"
		a.activity=explicit
	if mode=="fly" and j.has("journey") and j.air and absf(delta.z)<0.01 and w.distance(w.pos(a.cell),w.pos(j.journey.goal))>=4: mode="fast_fly"
	if Profiles.bird(a) and j.action=="fly" and explicit.is_empty():
		var horizontal:=Vector2(delta.x,delta.y)
		var old_direction:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.DOWN)
		if to.z<=0.01 and from.z>0.01: mode="flare"; a.activity="land"
		elif from.z<12.0 and delta.z>0: a.activity="takeoff"
		elif delta.z < -8.0 and a.has("bird_hunt"): mode="dive"; a.activity="dive"
		elif delta.z>8.0: a.activity="pull_up"
		elif horizontal.length()>4.0 and horizontal.normalized().dot(old_direction)<0.25: mode="bank"; a.activity="bank_turn"
		elif mode=="fast_fly" or (j.air and absf(delta.z)<0.01 and float(a.energy)<70.0): mode="glide"; a.activity="glide"
	var vmax:float
	if j.action=="skill_medium":
		a.activity="swim" if j.host=="DIVE" else "fly" if j.host=="FLY" else "hop" if j.host=="BOUNCE" else "crawl"
		vmax=minf(96.0,actor_speed(w,a,2.0))
	elif j.action in ["swim","water_dive"]:
		a.activity="swim"
		vmax=swim_speed(w,a,Vector2(from.x,from.y),Vector2(delta.x,delta.y).normalized())
		if j.action=="water_dive" and from.z<0.0: vmax*=0.65
	elif from.z==0.0 and to.z==0.0:
		vmax=locomotion_speed(w,a,"bird_walk" if Profiles.bird(a) else "crawl")
	else:
		vmax=locomotion_speed(w,a,mode)
		if Profiles.bird(a) and j.action=="fly" and from.z>0.0 and absf(delta.x)+absf(delta.y)>0.01:
			var airflow:Vector2=w.Habitat.wind_at(w,from)
			vmax=clampf(vmax+airflow.dot(Vector2(delta.x,delta.y).normalized()),12.0,TEST_MAX_PX)
			if w.activities.get(a.leisure_id,{}).get("mode","")=="formation_flight" and absf(delta.z)<0.01: a.activity="formation_fly"
	# A short voluntary exercise has a bounded local impulse; not a move
	# speed override for navigation or combat. Heavier bodies move slower.
	if exercise: vmax=minf(32.0,18.0/maxf(0.6,inertia))*maxf(0.35,physical_condition(a))
	var desired:=minf(vmax,sqrt(2.0*maxf(vmax,0.01)/(0.12*inertia)*delta.length()))
	var v:=move_toward(float(j.velocity),desired,maxf(float(j.velocity),desired)/(0.18*inertia)*elapsed)
	if crossing and mode=="dive":v=minf(TEST_MAX_PX,float(j.velocity)+96.0*elapsed)
	var next:=from.move_toward(to,v*elapsed)
	if crossing:next=w.Entities.Heightfield.relative(w,from_world.move_toward(to_world,v*elapsed))
	var cost:float=0.65 if j.action in ["water_dive","skill_medium"] else 0.38 if j.action=="swim" else 0.25 if j.action in ["rock_climb","building_cross"] else 0.08 if mode=="glide" else 0.25 if mode=="dive" or (delta.z>0 and Profiles.bird(a)) else 0.16
	return [from,to,delta,next,v,cost,inertia]
static func advance_space(w,a:Dictionary,steps:int=1)->void:
	if not a.has("rt_space") or not a.alive: return
	var exercise:=exercise_job(a)
	if exercise and (a.hp<=0 or a.leisure_id!=a.rt_space.session or not w.activities.has(a.rt_space.session)): cancel_exercise(a)
	if a.hp<=0:
		if a.rt_space.action in ["swim","water_dive"]:
			var wet:=unpack3(a.rt_space.point)
			if w.water_cells.has(w.key(Vector2i(roundi(wet.x/32),roundi(wet.y/32)))):
				w.die(a,"drowning"); return
		knockout_air(w,a); return
	respiration_step(w,a,a.rt_space)
	if a.hp<=0: w.die(a,"drowning"); return
	if w.Entities.Next.hold_float(w,a): return
	var j:Dictionary=a.rt_space
	var plan:=space_motion_plan(w,a,exercise) if steps==1 else _perf_impl_space_motion_plan(w,a,exercise,DT*steps)
	var from:Vector3=plan[0];var to:Vector3=plan[1];var delta:Vector3=plan[2];var next:Vector3=plan[3]
	var v:float=plan[4];var cost:float=plan[5];var inertia:float=plan[6]
	if not clear3(w,a,from,next):
		j.velocity=0.0; j.blocked=mini(600,int(j.blocked)+steps)
		if w.expanded_formal_kanto and j.returning and j.blocked>=120 and w.FoodSearch.survival_moving(w,a) and stop_stalled(w,a):return
		if j.blocked>=60 and not j.returning:
			if exercise: cancel_exercise(a)
			else: j.returning=true; j.leg=int(j.leg)-1
			j.blocked=0
		return
	j.velocity=snappedf(v,0.000001); j.blocked=0; j.point=pack3(next)
	if next.z>=0.0: j.erase("breath_used")
	if j.action in ["swim","water_dive"]:
		w.Entities.More.water_contact(w,a,next)
		if w.Entities.Next.water_contact(w,a,next) and j.has("float_site"): return
	if not exercise and absf(delta.x)+absf(delta.y)>0.01: a.direction=(6 if delta.x>0 else 4) if absf(delta.x)>absf(delta.y) else (2 if delta.y>0 else 8)
	var travel:float=from.distance_to(next)
	if j.action=="surface_cross":travel=w.Entities.Heightfield.absolute(w,from).distance_to(w.Entities.Heightfield.absolute(w,next))
	pay_travel(w,a,travel,cost,inertia)
	if next.distance_to(to)>0.001: return
	if j.action=="skill_medium" and not j.returning and int(j.leg)==1:
		w.event("skill_medium_depth",a.uid,{"session":j.skill_session,"attack":j.skill_attack,"move":j.host,"point":j.point.duplicate()})
	if j.action=="skill_medium" and ((j.returning and int(j.leg)==0) or (not j.returning and int(j.leg)==j.route.size()-1)):
		w.event("skill_medium_emerged",a.uid,{"session":j.skill_session,"attack":j.skill_attack,"move":j.host,"point":j.point.duplicate(),"completed":not j.returning})
		a.erase("rt_space");a.activity="swim" if j.host=="DIVE" else "rest";return
	if exercise and j.returning:
		a.erase("rt_space"); a.activity="rest"; w.event("exercise_cancelled",a.uid,{"mode":j.action,"session":j.session}); return
	if (j.returning and int(j.leg)>0) or (not j.returning and int(j.leg)<j.route.size()-1):
		j.point=j.route[int(j.leg)].duplicate(); j.leg=int(j.leg)+(-1 if j.returning else 1); j.velocity=0.0; return
	if j.returning:
		a.erase("rt_space"); a.activity="fly" if w.SpatialMotion.airborne(a) else "rest"
		a.space_wait=int(a.get("space_wait",0))+1
		if j.action in ["drink_approach","food_approach"]: a.space_rejected_goal=a.cell.duplicate(); a.space_goal_retry=w.minute+30
		if j.tree!="": a.space_rejected_tree=j.tree; a.space_tree_retry=w.minute+30
		w.event("continuous_space_returned",a.uid,{"from":j.point,"goal":j.to,"tree":j.tree}); return
	if exercise:
		a.erase("rt_space"); a.activity="rest"
		if a.hp>0 and a.leisure_id==j.session and w.activities.has(j.session) and w.activities[j.session].members.has(a.uid):
			w.activities[j.session].members[a.uid].exercise_done=true
			w.totals.exercise_completed=int(w.totals.get("exercise_completed",0))+1
			w.event("exercise_completed",a.uid,{"mode":j.action,"session":j.session,"route":j.route.duplicate(true)})
		return
	if j.action in ["drink_approach","food_approach"]:
		a.rt_position=pack(Vector2(next.x,next.y)); a.erase("rt_space"); a.activity="rest"
		return
	var old:Vector2i=w.pos(a.cell); var cell:Vector2i=w.pos(j.cell); var old_band:int=int(a.get("flight_level",0))
	var old_air:bool=w.SpatialMotion.airborne(a)
	if j.tree!="":
		var r:Dictionary=w.resources[j.tree]
		if not w.SpatialMotion.branch_load_clear(w,a,r,int(j.slot)) or r.occupants.any(func(uid):
			var resident:Dictionary=w.SpatialMotion.resident(w,uid)
			return uid!=a.uid and not resident.is_empty() and w.branch_slot(resident)==int(j.slot)):
			j.returning=true; j.leg=int(j.leg)-1; j.velocity=0.0; return
		w.detach(a); r.occupants.append(a.uid); a.attached=j.tree; a.branch_slot=int(j.slot)
	else: w.detach(a)
	a.cell=w.xy(cell); a.erase("rt_position"); a.space_airborne=j.air; a.flight_level=int(j.band); a.space_wait=0
	a.activity="fly" if j.air else "rest"
	a.erase("rt_space")
	if j.action=="surface_cross":
		var drop:int=w.Entities.Heightfield.height(w,old)-w.Entities.Heightfield.height(w,cell)
		if drop>0 and not w.Entities.Heightfield.can_climb(w,a):
			var loss:float=Vitals.harm(w,a,maxf(0.0,float(drop-8)*0.6))
			w.event("surface_landing",a.uid,{"drop":drop,"loss_percent":loss,"cell":a.cell.duplicate()})
	if cell!=old:
		cell_entered(w,a,old,cell)
	elif old_band!=int(j.band) or old_air!=bool(j.air): w.totals.space_vertical_steps=int(w.totals.get("space_vertical_steps",0))+1
	if old_air and not j.air and j.tree=="": w.totals.space_landings=int(w.totals.get("space_landings",0))+1
	w.totals.continuous_space_arrivals=int(w.totals.get("continuous_space_arrivals",0))+1
	var evidence:Dictionary={"from":j.from,"to":j.to,"tree":j.tree,"air":j.air,"action":j.action}
	if j.has("motion"): evidence.motion=j.motion
	w.event("continuous_space_arrived",a.uid,evidence)
	if j.action in ["swim","rock_climb","water_dive","building_cross"]:
		w.event("terrain_motion_completed",a.uid,{"mode":j.action,"resource":j.host,"from":j.from,"to":j.to})
		if j.action=="water_dive":
			a.entertainment=minf(100.0,float(a.entertainment)+4.0)
			w.totals.water_dives_completed=int(w.totals.get("water_dives_completed",0))+1
	if emergency_air(w,a): return
	if not w.Leisure.Games.race_arrived(w,a): w.continue_journey(a,j)
static func valid_space(w,a:Dictionary,resources:Dictionary,water:Dictionary={},at_minute:int=-1,saved_solids:Variant=null,saved_totals:Dictionary={})->bool:
	if not a.has("rt_space"): return true
	var j:Variant=a.rt_space
	if not j is Dictionary or not a.alive or a.is_egg or not Profiles.get_profile(a).get("mobile",false) or a.has("rt_walk"): return false
	if not valid_lod_wait(j):return false
	for k in ["from","to","point"]:
		if not j.get(k) is Array or j[k].size()!=3: return false
		for axis in range(3):
			var n:Variant=j[k][axis]
			if not (n is int or n is float) or not is_finite(float(n)) or n<(-medium_depth(a,j.get("host","")) if axis==2 and j.get("action")=="skill_medium" else -Profiles.dive_depth(a) if axis==2 and j.get("action")=="water_dive" else 0.0) or n>maxf(w.map_width,w.map_height)*32: return false
		if j[k][2]>244: return false
	var f:=unpack3(j.from); var t:=unpack3(j.to); var p:=unpack3(j.point)
	if f.distance_to(t)>256: return false
	var origin:=Vector3(a.cell[0]*32,a.cell[1]*32,36+52*int(a.get("flight_level",0)) if a.get("space_airborne",false) else 0)
	if a.attached!="":
		if not resources.has(a.attached): return false
		origin=w.Entities.Buildings.deck_point(w,a,resources[a.attached]) if w.Entities.Buildings.elevated(resources[a.attached]) else w.SpatialMotion.branch_position(w,resources[a.attached],int(a.get("branch_slot",-1)))
	elif a.has("rt_position"): origin=Vector3(a.rt_position[0],a.rt_position[1],0)
	if f.distance_to(origin)>0.01: return false
	if not valid_pair(j.get("cell"),maxf(w.map_width,w.map_height)) or not w.inside(w.pos(j.cell)): return false
	for n in j.cell+[j.get("band"),j.get("slot"),j.get("blocked")]:
		if not (n is int or n is float) or not is_finite(float(n)) or n!=floor(float(n)): return false
	if j.band<0 or j.band>=5 or j.slot< -1 or j.slot>=w.Entities.MAX_SLOTS or j.blocked<0 or j.blocked>600 or not j.get("air") is bool or not j.get("returning") is bool or j.get("action") not in ["climb","fly","hop","roll","drink_approach","food_approach","rock_climb","swim","water_dive","hover","building_cross","building_walk","surface_cross","skill_medium"] or not j.get("tree") is String or not j.get("host") is String: return false
	if j.action=="surface_cross":
		if j.air or j.band!=0 or j.tree!="" or j.host!="" or a.attached!="" or a.has("rt_position") or a.has("underground") or not saved_walkable(w,a,w.pos(j.cell),w.water_cells if water.is_empty() else water,resources,w.minute if at_minute<0 else at_minute,saved_solids):return false
		var rise:int=w.Entities.Heightfield.height(w,w.pos(j.cell),saved_totals)-w.Entities.Heightfield.height(w,w.pos(a.cell),saved_totals)
		if rise>0 and not w.Entities.Heightfield.can_climb(w,a):return false
	if j.action=="building_walk" and (j.air or j.band!=0 or a.has("rt_position") or (j.tree=="" and not saved_walkable(w,a,w.pos(j.cell),w.water_cells if water.is_empty() else water,resources,w.minute if at_minute<0 else at_minute,saved_solids))):return false
	if j.action=="hover":
		if not Profiles.hovers(a) or j.air or j.band!=0 or j.tree!="" or a.attached!="" or j.host!="" or w.distance(w.pos(a.cell),w.pos(j.cell))>1 or not saved_walkable(w,a,w.pos(j.cell),w.water_cells if water.is_empty() else water,resources,w.minute if at_minute<0 else at_minute,saved_solids): return false
	if j.has("motion") and (j.action!="fly" or j.motion not in ["glide","dive","pull_up","formation_fly","race_fly","chase"]): return false
	if not (j.get("velocity") is int or j.get("velocity") is float) or not is_finite(float(j.velocity)) or j.velocity<0 or j.velocity>TEST_MAX_PX: return false
	if j.has("breath_used"):
		var count:Variant=j.breath_used; var breath:Dictionary=Profiles.get_profile(a).respiration
		if (j.action!="water_dive" and not (j.action=="skill_medium" and j.host=="DIVE")) or float(j.point[2])>=0.0 or breath.medium!="air" or not (count is int or count is float) or not is_finite(float(count)) or count!=floor(float(count)) or count<1 or count>int(breath.reserve_ticks)+3600: return false
	if j.has("float_done") and (not j.float_done is bool or not j.float_done or j.action not in ["swim","water_dive"]): return false
	if j.has("float_site") or j.has("float_until"):
		if not j.has("float_site") or not j.has("float_until") or not w.Entities.Next.float_supported(w,a,j,resources,w.water_cells if water.is_empty() else water,w.minute if at_minute<0 else at_minute): return false
	if j.action=="building_cross":
		if not w.environment_enabled or j.tree!="" or j.air or j.band!=0 or a.attached!="" or a.has("rt_position") or not w.Entities.Buildings.elevated(resources.get(j.host,{})):return false
		if not saved_walkable(w,a,w.pos(j.cell),w.water_cells if water.is_empty() else water,resources,w.minute if at_minute<0 else at_minute,saved_solids):return false
	elif j.action=="rock_climb":
		if not w.environment_enabled or j.tree!="" or j.air or a.attached!="" or not resources.has(j.host) or resources[j.host].kind not in ["rock","log","vine","ore","bamboo"]: return false
	elif j.action=="skill_medium":
		if not w.environment_enabled or j.air or j.tree!="" or j.slot!=-1 or a.attached!="" or j.host not in ["DIG","DIVE","FLY","BOUNCE"] or not j.get("skill_session") is String or not j.skill_session.begins_with("spar:") or not w.Combat.integral(j.get("skill_attack")) or j.skill_attack<1 or f.distance_to(t)>0.001 or w.pos(j.cell)!=w.pos(a.cell):return false
		var wet:Dictionary=w.water_cells if water.is_empty() else water
		if j.host=="DIG" and (wet.has(w.key(w.pos(a.cell))) or not saved_walkable(w,a,w.pos(a.cell),wet,resources,w.minute if at_minute<0 else at_minute,saved_solids)):return false
		if j.host=="DIVE" and not wet.has(w.key(w.pos(a.cell))):return false
	elif j.action=="water_dive":
		if not w.environment_enabled or j.tree!="" or j.air or a.attached!="" or not dive_valid(w,a,route3(w,a,f,t,j.host,j.action,resources),w.water_cells if water.is_empty() else water,resources,w.minute if at_minute<0 else at_minute): return false
	elif j.host!=(j.tree if j.tree!="" else a.attached): return false
	if j.action=="swim" and (not w.environment_enabled or j.tree!="" or j.air or not swim_valid(w,a,f,t,w.water_cells if water.is_empty() else water)): return false
	var exercise:bool=j.action in ["hop","roll"]
	if exercise:
		var d:Variant=j.get("exercise_direction")
		if not (d is int or d is float) or not is_finite(float(d)) or d!=floor(float(d)) or int(d) not in [2,4,6,8]: return false
		if (not Profiles.capability(a,"climb") and not (Profiles.bird(a) and j.action=="hop")) or a.attached!="" or a.has("rt_position") or j.air or j.band!=0 or j.tree!="" or j.slot!=-1 or w.pos(j.cell)!=w.pos(a.cell) or f.distance_to(t)>0.001 or not j.get("session") is String or not j.session.begins_with("activity:") or (not j.returning and a.leisure_id!=j.session): return false
	var expected:Array=[]
	if j.action=="surface_cross":
		for point_now in w.Entities.Heightfield.crossing(w,f,t,saved_totals,w.Entities.Heightfield.can_climb(w,a)):expected.append(pack3(point_now))
	else:expected=exercise_route(a,f,j.action,int(j.get("exercise_direction",2))) if exercise else route3(w,a,f,t,j.host,j.action,resources)
	if not j.get("route") is Array or expected.size()<2 or j.route.size()!=expected.size() or not (j.get("leg") is int or j.get("leg") is float) or not is_finite(float(j.leg)) or j.leg!=floor(float(j.leg)): return false
	for i in range(expected.size()):
		if not j.route[i] is Array or j.route[i].size()!=3: return false
		for n in j.route[i]:
			if not (n is int or n is float) or not is_finite(float(n)): return false
		if unpack3(j.route[i]).distance_to(unpack3(expected[i]))>0.01: return false
	var leg:int=int(j.leg); var prev:int=1 if exercise and j.returning else leg+(1 if j.returning else -1)
	if leg<0 or leg>=expected.size() or prev<0 or prev>=expected.size(): return false
	var lo:=unpack3(expected[prev]); var hi:=unpack3(expected[leg])
	if j.action=="surface_cross":
		lo=w.Entities.Heightfield.absolute(w,lo,saved_totals);hi=w.Entities.Heightfield.absolute(w,hi,saved_totals);p=w.Entities.Heightfield.absolute(w,p,saved_totals)
	if lo.distance_to(p)+p.distance_to(hi)>lo.distance_to(hi)+0.02: return false
	if j.tree!="" and j.action=="building_walk":
		var r:Dictionary=resources.get(j.tree,{})
		if not w.Entities.Buildings.elevated(r) or j.slot!=0 or w.pos(r.cell)!=w.pos(j.cell) or t.distance_to(w.Entities.Buildings.deck_point(w,a,r))>0.01:return false
	elif j.tree!="":
		if not resources.has(j.tree) or resources[j.tree].kind!="tree" or j.air or j.slot<0 or j.slot>=w.Entities.tree_slots(resources[j.tree]) or w.distance(w.pos(j.cell),w.pos(resources[j.tree].cell))!=1: return false
		if t.distance_to(w.SpatialMotion.branch_position(w,resources[j.tree],int(j.slot)))>0.01: return false
	else:
		if j.slot!=-1 or (j.air and not Profiles.flies(a)): return false
		if j.action in ["drink_approach","food_approach"]:
			var site:Dictionary={}
			if j.action=="drink_approach": site=Contact.water_site(w,a,w.pos(j.cell),w.water_cells if water.is_empty() else water,resources,at_minute)
			else:
				if not resources.has(j.get("resource","")): return false
				site=Contact.food_site(w,a,resources[j.resource],w.pos(j.cell))
			if site.is_empty() or a.attached!="" or j.air or j.band!=0 or w.pos(j.cell)!=w.pos(a.cell) or t.distance_to(Vector3(site.stand.x,site.stand.y,0))>0.01: return false
		elif t.distance_to(Vector3(j.cell[0]*32,j.cell[1]*32,36+52*j.band if j.air else 0))>0.01: return false
	return true
