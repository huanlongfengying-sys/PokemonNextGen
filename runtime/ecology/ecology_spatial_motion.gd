extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## Candidate physical flight reservation. The previous projection-only
## settle pass changed heights after gameplay, including after landing.
## This version reserves a move BEFORE committing its coordinate. Flight
## state survives a biological decision to rest; landing is explicit.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Entities=preload("res://runtime/ecology/ecology_entities.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Dynamics=preload("res://runtime/ecology/ecology_body_dynamics.gd")
## A native player body is already present in the shared collision index.
static func player_collision_cells(w)->Array:
	var uid:String=w.get_meta("native_player_uid","")
	return [] if uid!="" and w.animals.has(uid) and w.visible_body(w.animals[uid]) else [w.player_obstacle,w.player_previous]
const BANDS:=5
const HEIGHT_PX:=52.0
const MAX_BODY_OCCLUSION:=0.5
# Measured nominal opaque atlas bounds at original presentation scales,
# not the oversized padded collision/wing rectangles. The conservative
# area budgets account for smaller frames and shrinking poses. Animated
# rotations/deformations still require separate actual silhouette QA.
const AIR_ACTIONS=["fly","seek_play","chase","race_fly","formation_fly","glide","dive","pull_up","aerial_show","dance","play_flight"]
static func resident(w,uid:String)->Dictionary:
	if w.animals.has(uid):return w.animals[uid]
	if "habitat_records" in w and w.habitat_records.has(uid):return w.habitat_records[uid]
	if "detailed_records" in w and w.detailed_records.has(uid):return w.detailed_records[uid]
	return {}
static func volume(a:Dictionary)->Vector3:
	# Conservative footprints from measured opaque atlas extrema and margin.
	# Half extents: x span, y depth, vertical body clearance in pixels.
	return Body.collision_volume(a)
static func airborne(a:Dictionary)->bool:
	return bool(a.get("space_airborne",false)) and a.alive and a.hp>0 and a.attached=="" and Profiles.air_support(a)
static func current_point(w,a:Dictionary)->Vector3:
	# Exact current position. Hypothetical movement still uses location().
	if a.has("rt_air"):return w.Motor.unpack3(a.rt_air)
	if not a.get("alive",true) and a.has("corpse_height"):return location(w,a,w.pos(a.cell),0,false)
	if a.has("rt_space"):return w.Motor.unpack3(a.rt_space.point)
	if a.attached!="":return location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),false)
	if airborne(a):return Vector3(int(a.cell[0])*32.0,int(a.cell[1])*32.0,36.0+int(a.get("flight_level",0))*HEIGHT_PX)
	if a.has("rt_position"):return Vector3(float(a.rt_position[0]),float(a.rt_position[1]),0)
	return Vector3(int(a.cell[0])*32.0,int(a.cell[1])*32.0,0)
static func location(w,a:Dictionary,cell:Vector2i,band:int,air:bool)->Vector3:
	var z:float=0.0
	if a.has("rt_air") and cell==w.pos(a.cell): return w.Motor.unpack3(a.rt_air)
	if not a.get("alive",true) and a.has("corpse_height"):
		var xy:Vector2=Vector2(float(a.rt_position[0]),float(a.rt_position[1])) if a.has("rt_position") and cell==w.pos(a.cell) else Vector2(cell)*32.0
		return Vector3(xy.x,xy.y,float(a.corpse_height))
	if a.has("rt_space") and cell==w.pos(a.cell) and band==int(a.get("flight_level",0)) and air==airborne(a):
		return w.Motor.unpack3(a.rt_space.point)
	if air: z=36.0+band*HEIGHT_PX
	elif a.attached!="" and w.resources.has(a.attached):
		if Entities.Buildings.elevated(w.resources[a.attached]):return Entities.Buildings.deck_point(w,a,w.resources[a.attached])
		return branch_position(w,w.resources[a.attached],w.branch_slot(a))
	elif a.has("rt_position") and cell==w.pos(a.cell):
		return Vector3(float(a.rt_position[0]),float(a.rt_position[1]),0)
	return Vector3(cell.x*32.0,cell.y*32.0,z)
static func branch_position(w,r:Dictionary,slot:int)->Vector3:
	if r.has("environment") and not r.environment.get("legacy_geometry",false):
		var anchor:=Entities.branch_anchor(r,slot); var at:Vector2i=w.pos(r.cell)
		return Vector3(at.x*32.0+anchor.x,at.y*32.0,anchor.y)
	var scale:float=[2.0,2.5,3.0][int(str(r.id).get_slice(":",1))%3]
	var root:Vector2i=w.pos(r.cell)
	var side:float=[-21.0,21.0,0.0][clampi(slot,0,2)]
	return Vector3(root.x*32.0+side*scale,root.y*32.0,(56.0 if slot==2 else 39.0)*scale)
static func branch_capacity(r:Dictionary,slot:int)->float:
	if Entities.Buildings.elevated(r):return 250.0 if slot==0 else 0.0
	if r.has("environment") and not r.environment.get("legacy_geometry",false): return Entities.branch_load(r,slot)
	# Actual existing tree visual variants; kg are provisional ecology tuning.
	var variant:int=int(str(r.id).get_slice(":",1))%3
	return [80.0,150.0,230.0][variant]*(0.8 if slot==2 else 1.0)
static func tree_capacity(r:Dictionary)->float:
	if Entities.Buildings.elevated(r):return 250.0
	if r.has("environment") and not r.environment.get("legacy_geometry",false): return Entities.total_load(r)
	return [150.0,280.0,460.0][int(str(r.id).get_slice(":",1))%3]
static func branch_weight(w,a:Dictionary)->float:
	var own:=Profiles.Size.mass_kg(w,a)
	# An immobile pupa cannot repair a bad perch choice. Reserve the actual
	# future adult load before committing the spin or initial pupa placement.
	if a.get("alive",true) and not a.is_egg and (Profiles.stage(a,"pupa") or Profiles.larva_ready(a)):
		var target:String=Profiles.get_profile(a).evolution
		if Profiles.declaration(target).life_stage=="pupa": target=Profiles.declaration(target).evolution
		var future:=a.duplicate(false); future.species_id=target
		own=maxf(own,Profiles.Size.mass_kg(w,future))
	return own
# One read-only tree selection groups actual pending arrivals, rather
# than scanning every creature for every branch slot. No new reservation.
static func branch_pending(w,r:Dictionary,query:Dictionary)->Array:
	if query.is_empty() or not w.expanded_formal_kanto or not w.get_meta("exact_job_prune",true):return w.animals.values()
	if not query.has("branch_pending"):
		var grouped:Dictionary={}
		for b in w.animals.values():
			if not b.alive:continue
			var id:String=b.get("rt_space",{}).get("tree","")
			if id=="":continue
			if not grouped.has(id):grouped[id]=[]
			grouped[id].append(b)
		query.branch_pending=grouped
	return query.branch_pending.get(r.id,[])
static func branch_query_weight(w,a:Dictionary,query:Dictionary)->float:
	if query.is_empty() or not w.get_meta("exact_job_prune",true):return branch_weight(w,a)
	if not query.has("branch_weights"):query.branch_weights={}
	if not query.branch_weights.has(a.uid):query.branch_weights[a.uid]=branch_weight(w,a)
	return query.branch_weights[a.uid]
static func branch_load_clear(w,a:Dictionary,r:Dictionary,slot:int,additional:float=0.0,query:Dictionary={})->bool:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_branch_load_clear(w, a, r, slot, additional, query)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_branch_load_clear(w, a, r, slot, additional, query)
	w.perf_add("detail_branch_load_clear",t)
	return result
static func _perf_impl_branch_load_clear(w,a:Dictionary,r:Dictionary,slot:int,additional:float=0.0,query:Dictionary={})->bool:
	if slot<0 or slot>=Entities.tree_slots(r): return false
	if not w.size_variation_enabled: return true
	var own:=branch_query_weight(w,a,query); var total:=own+additional
	if own>branch_capacity(r,slot): return false
	for uid in r.occupants:
		if uid!=a.uid and not resident(w,uid).is_empty(): total+=branch_query_weight(w,resident(w,uid),query)
	for b in branch_pending(w,r,query):
		if b.uid==a.uid or b.uid in r.occupants or not b.alive: continue
		var j:Dictionary=b.get("rt_space",{})
		if j.get("tree","")!=r.id: continue
		if int(j.slot)==slot: return false
		total+=branch_query_weight(w,b,query)
	return total<=tree_capacity(r)
static func branch_available(w,a:Dictionary,r:Dictionary,query:Dictionary={})->bool:
	if a.attached==r.id: return branch_load_clear(w,a,r,w.branch_slot(a),0.0,query)
	var used:Array=[]
	for uid in r.occupants:
		if uid!=a.uid and not resident(w,uid).is_empty(): used.append(w.branch_slot(resident(w,uid)))
	for slot in range(Entities.tree_slots(r)):
		if slot not in used and branch_load_clear(w,a,r,slot,0.0,query) and branch_body_clear(w,a,branch_position(w,r,slot),query): return true
	return false
static func branch_body_clear(w,a:Dictionary,p:Vector3,query:Dictionary)->bool:
	if not query.is_empty() and w.get_meta("exact_branch_search_context",true) and w.space_segments.is_empty() and w.motion_grid.is_empty() and w.native_index_enabled and w.native_collision_enabled:
		if not query.has("admission"):query.admission=landing_context(w,a)
		var ctx:Dictionary=query.admission
		if not ctx.is_empty():
			var shape:=cached_shape(w,a)
			var ok:Variant=ClassDB.class_call_static("NextGenMotionNative","permits_index",shape[1],shape[0],p,p,ctx.rows,ctx.slot)
			if ok is bool:return ok
	return collision_count(w,a,p,true)==0
static func branch_corridor(w,a:Dictionary,r:Dictionary,from:Vector3,to:Vector3,query:Dictionary={})->bool:
	if w.environment_enabled and w.continuous_space_enabled and Profiles.capability(a,"climb"):
		if from.distance_to(to)>256.0: return false
		return w.Motor.route3_clear(w,a,w.Motor.route3(w,a,from,to,r.id,"climb",w.resources),query)
	return permits(w,a,from,to)
static func branch_approach_available(w,a:Dictionary,r:Dictionary,cell:Vector2i,query:Dictionary={})->bool:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_branch_approach_available(w, a, r, cell, query)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_branch_approach_available(w, a, r, cell, query)
	w.perf_add("detail_branch_approach_available",t)
	return result
static func _perf_impl_branch_approach_available(w,a:Dictionary,r:Dictionary,cell:Vector2i,query:Dictionary={})->bool:
	if not w.size_variation_enabled or Profiles.flies(a): return true
	if a.attached==r.id: return branch_available(w,a,r,query)
	var from:=Vector3(cell.x*32.0,cell.y*32.0,0.0)
	for slot in range(Entities.tree_slots(r)):
		if r.occupants.any(func(uid):return uid!=a.uid and not resident(w,uid).is_empty() and w.branch_slot(resident(w,uid))==slot): continue
		if not branch_load_clear(w,a,r,slot,0.0,query): continue
		var dest:=branch_position(w,r,slot)
		if branch_corridor(w,a,r,from,dest,query): return true
	return false
static func branch_choice(w,a:Dictionary,r:Dictionary,required:int=-1)->int:
	var query:Dictionary={"uid":a.uid} if w.get_meta("exact_job_prune",true) else {}
	var used:Array=[]
	for uid in r.occupants:
		if uid!=a.uid and not resident(w,uid).is_empty(): used.append(w.branch_slot(resident(w,uid)))
	var from:=location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),airborne(a))
	var choices:Array=[]
	for slot in range(Entities.tree_slots(r)):
		if required>=0 and slot!=required: continue
		if slot in used: continue
		if not branch_load_clear(w,a,r,slot,0.0,query): continue
		var dest:=branch_position(w,r,slot)
		# An egg is newly placed, not a body climbing from its parent's
		# ground cell. Existing bodies must traverse the actual corridor.
		if (solid_clear(w,a,dest,dest) and collision_count(w,a,dest,true)==0 if a.is_egg else branch_corridor(w,a,r,from,dest,query)):
			choices.append({"slot":slot,"distance":from.distance_squared_to(dest)})
	choices.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.slot<y.slot)
	return -1 if choices.is_empty() else int(choices[0].slot)
static func branch_reposition(w,a:Dictionary,r:Dictionary,required:int=-1)->bool:
	if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): return false
	# Arrived beside a tree but the final swept corridor is unavailable.
	# Search legal vertical approaches; no extra logical step or branch
	# occupation is granted until the ordinary attachment succeeds.
	if w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	if not airborne(a):
		if a.attached!="": return false
		step(w,a,w.pos(a.cell),w.pos(a.cell),"fly",true)
		return a.has("rt_space") or airborne(a)
	var here:Vector2i=w.pos(a.cell); var band:int=int(a.flight_level)
	var from:=location(w,a,here,band,true)
	var options:Array=[]
	for next_band in [band-1,band+1]:
		if next_band<0 or next_band>=BANDS: continue
		var to:=location(w,a,here,next_band,true)
		if not permits(w,a,from,to): continue
		var score:=INF
		for slot in range(Entities.tree_slots(r)):
			if required>=0 and slot!=required: continue
			if r.occupants.any(func(uid):return uid!=a.uid and not resident(w,uid).is_empty() and w.branch_slot(resident(w,uid))==slot): continue
			var dest:=branch_position(w,r,slot)
			if not permits(w,a,to,dest): continue
			score=minf(score,to.distance_squared_to(dest))
		if is_finite(score): options.append({"band":next_band,"to":to,"score":score})
	if options.is_empty(): wait(w,a); return false
	options.sort_custom(func(x,y):return x.score<y.score if x.score!=y.score else x.band<y.band)
	var choice:Dictionary=options[0]
	if w.continuous_space_enabled:
		return w.Motor.queue_space(w,a,choice.to,here,int(choice.band),true,"fly")
	reserve(w,a,from,choice.to); a.flight_level=choice.band; a.activity="fly"; a.space_wait=0
	w.totals.space_vertical_steps=int(w.totals.get("space_vertical_steps",0))+1
	return true
static func overlaps(a:Dictionary,pa:Vector3,b:Dictionary,pb:Vector3)->bool:
	var span:=volume(a)+volume(b); var d:Vector3=(pa-pb).abs()
	return d.x<span.x and d.y<span.y and d.z<span.z
static func projection(p:Vector3)->Vector3:
	return Vector3(p.x,p.y-p.z,0)
static func projection_body(a:Dictionary)->Vector3:
	var dims:Array=Profiles.get_profile(a).get("projection",[0,0,0])
	var base:Vector3=Vector3(16,17,147) if a.is_egg else Vector3(dims[0],dims[1],dims[2])
	var s:=Profiles.Size.geometry_axes(a)
	return Vector3(base.x*s.x,base.y*s.z,base.z*s.x*s.z)
static func projection_center(p:Vector3,body:Vector3)->Vector2:
	return Vector2(p.x,p.y-p.z-body.y*0.5)
static func projection_area(a:Vector3,pa:Vector3,b:Vector3,pb:Vector3)->float:
	var d:Vector2=(projection_center(pa,a)-projection_center(pb,b)).abs()
	return minf(minf(a.x,b.x),maxf(0.0,(a.x+b.x)*0.5-d.x))*minf(minf(a.y,b.y),maxf(0.0,(a.y+b.y)*0.5-d.y))
static func projected_overlap(a:Dictionary,pa:Vector3,b:Dictionary,pb:Vector3)->bool:
	# True means an excessive pairwise cover, not just touching outlines.
	var aa:=projection_body(a); var bb:=projection_body(b)
	return projection_area(aa,pa,bb,pb)>minf(aa.z,bb.z)*MAX_BODY_OCCLUSION
static func swept_projection_area(a:Vector3,af:Vector3,at:Vector3,b:Vector3,bf:Vector3,bt:Vector3)->float:
	# Bound the entire relative path, not merely the endpoints. Splitting
	# intervals reduces diagonal false positives; each interval is bounded
	# by the closest coordinate along that interval on both axes.
	var f:=projection_center(af,a)-projection_center(bf,b)
	var t:=projection_center(at,a)-projection_center(bt,b)
	if f==t: return projection_area(a,af,b,bf)
	var half:=Vector2(a.x+b.x,a.y+b.y)*0.5
	if minf(f.x,t.x)>=half.x or maxf(f.x,t.x)<=-half.x or minf(f.y,t.y)>=half.y or maxf(f.y,t.y)<=-half.y: return 0.0
	var delta:=t-f
	var maximum:=0.0
	for k in range(4):
		var lo:=f+delta*(float(k)/4.0); var hi:=f+delta*(float(k+1)/4.0)
		var dx:=0.0 if lo.x*hi.x<=0.0 else minf(absf(lo.x),absf(hi.x))
		var dy:=0.0 if lo.y*hi.y<=0.0 else minf(absf(lo.y),absf(hi.y))
		var area:=minf(minf(a.x,b.x),maxf(0.0,(a.x+b.x)*0.5-dx))*minf(minf(a.y,b.y),maxf(0.0,(a.y+b.y)*0.5-dy))
		maximum=maxf(maximum,area)
	return maximum
static func projection_permits(a:Dictionary,from:Vector3,to:Vector3,entries:Array)->bool:
	# Summed pairwise cover is an upper bound on union cover. Count all
	# neighbours, including those obscuring the same other actor; never
	# accept two individually legal covers which jointly hide half a body.
	var own:=projection_body(a)
	var used:=0.0; var old_used:=0.0; var end_used:=0.0
	for i in range(entries.size()):
		var b:Array=entries[i]; var bb:Vector3=b[4]
		var amount:=swept_projection_area(own,from,to,bb,b[1],b[2])
		if amount<=0.0: continue
		var old:=projection_area(own,from,bb,b[1]); var end:=projection_area(own,to,bb,b[2])
		used+=amount; old_used+=old; end_used+=end
		# Permit legacy crowded snapshots to separate, never deepen cover.
		var other_used:=amount; var other_old:=old; var other_end:=end
		for j in range(entries.size()):
			if j==i: continue
			var c:Array=entries[j]; var cc:Vector3=c[4]
			var extra:=swept_projection_area(bb,b[1],b[2],cc,c[1],c[2])
			if extra<=0.0: continue
			other_used+=extra
			other_old+=projection_area(bb,b[1],cc,c[1]); other_end+=projection_area(bb,b[2],cc,c[2])
		var limit:=bb.z*MAX_BODY_OCCLUSION
		if other_used>limit and not (old>0.0 and other_old>limit and other_end<other_old and other_used<=other_old+0.001): return false
	var limit:=own.z*MAX_BODY_OCCLUSION
	return used<=limit or (old_used>limit and end_used<old_used and used<=old_used+0.001)
static func swept_overlap(from:Vector3,to:Vector3,center:Vector3,extent:Vector3)->bool:
	return Body.sweep_fraction(from,to,center,extent,true)>=0.0
static func reserve(w,a:Dictionary,from:Vector3,to:Vector3,voluntary:bool=true)->void:
	# An arrival can change the body coordinate later in this same decision.
	# Rebuild the derived biological view at the next admission query.
	if w.biological_admission_allowed and not w.biological_admission_rows.is_empty():w.biological_admission_rows.clear()
	var prior:Dictionary=w.space_segments.get(a.uid,{})
	w.space_segments[a.uid]={"minute":w.minute,"from":prior.from if prior.get("minute",-1)==w.minute else from,"to":to}
	if voluntary and w.size_variation_enabled and Profiles.mobile(a):
		# Charge physical movement once per committed segment, scaled by the
		# mass-to-propulsive-area ratio. No acceleration speed cap is chosen here.
		var cost:=from.distance_to(to)/32.0*0.16*Profiles.Size.inertia(a,Profiles.get_profile(a))
		var token:String=w.activities.get(a.get("leisure_id",""),{}).get("task",{}).get("token","")
		if w.resources.has(token) and w.resources[token].get("carrier","")==a.uid:
			cost*=1.0+w.Habitat.leaf_mass(w.resources[token])/maxf(0.01,Profiles.Size.carry_capacity(w,a))
		NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-cost*w.movement_energy_factor()))
static func attack_corridor(w,a:Dictionary,b:Dictionary,move:String)->bool:
	if not w.size_variation_enabled: return true
	var from:=location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),airborne(a))
	var target:=location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),airborne(b))
	if move=="HARDEN": return true
	if move in ["TACKLE","BUGBITE"]:
		var delta:=target-from; var direction:=delta.normalized(); var spans:=volume(a)+volume(b)
		var reach:=spans.x if absf(delta.x)>absf(delta.y) else spans.y
		var end:=from+direction*maxf(0.0,delta.length()-reach-1.0)
		return permits(w,a,from,end)
	# A directed gust/silk path has its own small ray footprint; the full
	# attacker's wings do not obstruct a projectile through open space.
	for r in w.resources.values():
		if not Entities.solid(r): continue
		var p:Vector2i=w.pos(r.cell); var ext:=Entities.trunk(r)
		if swept_overlap(from+Vector3(0,0,10),target+Vector3(0,0,10),Vector3(p.x*32,p.y*32,ext.z),ext+Vector3(2,2,2)): return false
	for other in w.animals.values():
		if other.uid in [a.uid,b.uid] or not w.visible_body(other): continue
		var p:=location(w,other,w.pos(other.cell),int(other.get("flight_level",0)),airborne(other))
		if swept_overlap(from,target,p,volume(other)+Vector3(2,2,2)): return false
	for c in player_collision_cells(w):
		if w.inside(c) and swept_overlap(from,target,Vector3(c.x*32,c.y*32,0),Vector3(12,12,26)): return false
	return true
static func hit_impulse(a:Dictionary,b:Dictionary,move:String,damage:int,hp_max:int)->float:
	var fraction:=clampf(float(damage)/maxf(1.0,float(hp_max))*2.0,0.0,1.0)
	return fraction*(Profiles.Size.mass_ratio(a,Profiles.get_profile(a))*0.9 if move=="TACKLE" else pow(Profiles.Size.scale(a),2.0)*1.0)
static func knockback(w,a:Dictionary,b:Dictionary,move:String,damage:int)->Dictionary:
	if not w.size_variation_enabled or damage<=0 or move not in ["TACKLE","GUST"] or not Profiles.mobile(b) or b.attached!="" or airborne(b): return {}
	var hp_max:int=w.individual.stats(b).HP
	var impulse:=hit_impulse(a,b,move,damage,hp_max)
	var distance:=Dynamics.displacement(b,impulse,Profiles.get_profile(b))
	var here:Vector2i=w.pos(b.cell); var delta:Vector2i=here-w.pos(a.cell)
	var d:=Vector2i(signi(delta.x),signi(delta.y)); var dest:=here+d
	var receipt:Dictionary={"from":w.xy(here),"to":w.xy(here),"hp_max":hp_max,"impulse":snappedf(impulse,0.000001),"distance":snappedf(distance,0.000001),"result":"resisted"}
	if distance<1.0: return receipt
	var from:=location(w,b,here,0,false); var to:=location(w,b,dest,0,false)
	if abs(d.x)+abs(d.y)!=1 or w.space_segments.get(b.uid,{}).get("minute",-1)==w.minute or not w.walkable(dest) or not permits(w,b,from,to):
		receipt.result="blocked"; return receipt
	reserve(w,b,from,to,false); release(b)
	b.cell=w.xy(dest); b.space_wait=0
	w.totals.steps+=1; w.totals.knockback_steps=int(w.totals.get("knockback_steps",0))+1
	if w.region_id(here)!=w.region_id(dest):
		w.totals.region_crossings=int(w.totals.get("region_crossings",0))+1
		w.event("region_crossed",b.uid,{"from":w.region_id(here),"to":w.region_id(dest),"cell":w.xy(dest)})
	receipt.to=w.xy(dest); receipt.result="displaced"
	return receipt
static func core_volume(a:Dictionary)->Vector3:
	var v:=volume(a)
	if Profiles.flies(a): v.x=minf(v.x,10.0*Profiles.Size.scale(a)); v.y=minf(v.y,10.0*Profiles.Size.scale(a))
	return v
# Only expanded bodies need this additional water-footprint check.
# Reuse the same conservative swept core extents as collision admission.
static func expanded_water_clear(w,a:Dictionary,from:Vector3,to:Vector3,ext:Vector3)->bool:
	if not a.has("dynamax_scale") and not a.has("special_form_id"):return true
	var here:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	if to.z>=0.0 and (to.z>0.001 or not Entities.liquid_at(w,here)):return true
	if to.z<0.0 and a.get("rt_space",{}).get("action")!="water_dive":return true
	var low:=Vector2(from.x,from.y).min(Vector2(to.x,to.y))-Vector2(ext.x,ext.y)
	var high:=Vector2(from.x,from.y).max(Vector2(to.x,to.y))+Vector2(ext.x,ext.y)
	var required_depth:=maxf(0.0,-minf(from.z,to.z)+ext.z) if minf(from.z,to.z)<0.0 else 0.0
	for y in range(floori((low.y+16.01)/32.0),floori((high.y+15.99)/32.0)+1):
		for x in range(floori((low.x+16.01)/32.0),floori((high.x+15.99)/32.0)+1):
			var p:=Vector2i(x,y)
			if not w.inside(p) or not Entities.liquid_at(w,p) or float(Entities.water_column(w,p))<required_depth:return false
	return true

static func solid_clear(w,a:Dictionary,from:Vector3,to:Vector3,known_shape:Array=[])->bool:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_solid_clear(w, a, from, to, known_shape)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_solid_clear(w, a, from, to, known_shape)
	w.perf_add("detail_solid_clear",t)
	return result
static func _perf_impl_solid_clear(w,a:Dictionary,from:Vector3,to:Vector3,known_shape:Array=[])->bool:
	if not w.size_variation_enabled:return Entities.Heightfield.clear_segment(w,from,to)
	var shape:=cached_shape(w,a) if known_shape.is_empty() else known_shape; var ext:Vector3=shape[2]; var full:Vector3=shape[0]
	# World boundaries include the full physical body. Ground support is
	# determined by the feet; wings may overhang the bank without swimming.
	if to.x-full.x< -16.0 or to.y-full.y< -16.0 or to.x+full.x>(w.map_width-0.5)*32.0 or to.y+full.y>(w.map_height-0.5)*32.0: return false
	var target_cell:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	if to.z==0.0 and not w.walkable(target_cell):
		# A falling dead body may settle in water; living non-swimmers may not.
		var cell:=target_cell
		var depth:int=w.Entities.water_depth(w,cell)
		var crossing:bool=w.environment_enabled and ((a.get("rt_space",{}).get("action") in ["swim","water_dive"] and depth>0 and depth<=Profiles.swim_depth(a)) or Profiles.aquatic_resident(a) or Entities.surface_swimming(w,a,cell)) and w.Entities.liquid_at(w,cell)
		if not crossing and (a.get("alive",true) or not w.water_cells.has(w.key(cell))): return false
	elif to.z==0.0 and Profiles.aquatic_resident(a): return false
	if to.z<0.0:
		var wet_cell:=target_cell
		var job:Dictionary=a.get("rt_space",{})
		if job.get("action")=="skill_medium" and job.host=="DIG":
			if not w.Entities.can_dig(w,wet_cell) or to.z< -w.Motor.medium_depth(a,"DIG") or Vector2(to.x,to.y).distance_to(Vector2(from.x,from.y))>0.001:return false
		elif not w.environment_enabled or (job.get("action")!="water_dive" and not (job.get("action")=="skill_medium" and job.host=="DIVE")) or to.z< -Profiles.dive_depth(a) or w.Entities.water_depth(w,wet_cell)<2 or to.z< -float(w.Entities.water_column(w,wet_cell)) or not w.Entities.liquid_at(w,wet_cell): return false
	if not expanded_water_clear(w,a,from,to,full):return false
	var radius:=16.0 if w.environment_enabled else 8.0
	var H=Entities.Heightfield
	# The exact heightfield sweep itself returns true within one rounded cell.
	# Defer even its grid lookup until a real horizontal obstacle requires Z.
	var lazy:bool=w.get_meta("exact_lazy_solid_support",true)
	var height_enabled:bool=H.enabled(w)
	var deferred:bool=height_enabled and lazy and w.get_meta("exact_deferred_height_support",true) and H.cell(Vector2(from.x,from.y))==H.cell(Vector2(to.x,to.y))
	var base:PackedByteArray=H.motion_grid(w) if height_enabled and not deferred else PackedByteArray()
	var edits:Dictionary={}
	if height_enabled and not deferred and base.is_empty():base=H.base_grid(w);edits=w.totals.get("surface_height_edits",{})
	var absolute_from:=from;var absolute_to:=to
	var resolved:=base.is_empty() and not deferred
	if not resolved and not lazy:
		absolute_from+=Vector3(0,0,H.sample_grid(w,Vector2(from.x,from.y),base,edits))
		absolute_to=absolute_from if from==to else to+Vector3(0,0,H.sample_grid(w,Vector2(to.x,to.y),base,edits))
		resolved=true
	if not base.is_empty():
		if not H.clear_segment_grid(w,from,to,base,edits,absolute_from if resolved else Vector3.INF,absolute_to if resolved else Vector3.INF):return false
	var horizontal_min:=Vector2(from.x,from.y).min(Vector2(to.x,to.y))
	var horizontal_max:=Vector2(from.x,from.y).max(Vector2(to.x,to.y))
	# Only candidates intersecting the conservative horizontal sweep can
	# require an exact 3D support sample. No collision result is cached.
	var minx:=floori((minf(from.x,to.x)-ext.x-radius)/32.0); var maxx:=ceili((maxf(from.x,to.x)+ext.x+radius)/32.0)
	var miny:=floori((minf(from.y,to.y)-ext.y-radius)/32.0); var maxy:=ceili((maxf(from.y,to.y)+ext.y+radius)/32.0)
	if minf(from.z,to.z)-ext.z<32.0 and maxf(from.z,to.z)+ext.z>30.0:
		for p:Vector2i in Entities.Buildings.platform_cells(w,Rect2i(minx,miny,maxx-minx+1,maxy-miny+1)):
			if lazy and not horizontal_candidate(horizontal_min,horizontal_max,Vector2(p)*32.0,ext+Vector3(16,16,1)):continue
			if not resolved:
				if deferred:
					base=H.motion_grid(w)
					if base.is_empty():base=H.base_grid(w);edits=w.totals.get("surface_height_edits",{})
					deferred=false
				absolute_from=from+Vector3(0,0,H.sample_grid(w,Vector2(from.x,from.y),base,edits))
				absolute_to=absolute_from if from==to else to+Vector3(0,0,H.sample_grid(w,Vector2(to.x,to.y),base,edits))
				resolved=true
			if swept_overlap(absolute_from,absolute_to,Vector3(p.x*32,p.y*32,31+(H.read_height(w,p,base,edits) if not base.is_empty() else 0)),ext+Vector3(16,16,1)):return false
	if minf(from.z,to.z)-ext.z<(120.0 if w.environment_enabled else 60.0):
		var climbing:bool=false
		var check_climb:bool=from.z>0.0 or to.z>0.0
		if check_climb:climbing=bool(Profiles.get_profile(a).get("climb",false))
		for row in w.solid_candidates(Rect2i(minx,miny,maxx-minx+1,maxy-miny+1)):
			var id:String=row[1]; var cell:Vector2i=row[0]
			var resource:Dictionary=w.resources[id]
			if not Entities.solid(resource): continue
			var support:=Entities.trunk(resource)
			var p:=Vector3(cell.x*32.0,cell.y*32.0,support.z); var span:=ext+support
			# Intentional trunk/branch contact retains the original exceptions.
			if a.get("attached","")==id and climbing and from.z>0.0 and to.z==0.0:
				var endpoint:Vector3=(to-p).abs()
				if endpoint.x>=span.x or endpoint.y>=span.y or endpoint.z>=span.z: continue
			if climbing and from.z==0.0 and to.z>0.0 and absf(from.x-p.x)+absf(from.y-p.y)==32.0:
				var on_branch:=false
				for slot in range(Entities.tree_slots(resource)) if resource.kind=="tree" else []:
					if to.is_equal_approx(branch_position(w,resource,slot)): on_branch=true; break
				if on_branch: continue
			if lazy and not horizontal_candidate(horizontal_min,horizontal_max,Vector2(p.x,p.y),span):continue
			if not resolved:
				if deferred:
					base=H.motion_grid(w)
					if base.is_empty():base=H.base_grid(w);edits=w.totals.get("surface_height_edits",{})
					deferred=false
				absolute_from=from+Vector3(0,0,H.sample_grid(w,Vector2(from.x,from.y),base,edits))
				absolute_to=absolute_from if from==to else to+Vector3(0,0,H.sample_grid(w,Vector2(to.x,to.y),base,edits))
				resolved=true
			if swept_overlap(absolute_from,absolute_to,p+Vector3(0,0,(H.read_height(w,cell,base,edits) if not base.is_empty() else 0)),span): return false
	for cell in player_collision_cells(w):
		if not w.inside(cell): continue
		if lazy and not horizontal_candidate(horizontal_min,horizontal_max,Vector2(cell)*32.0,full+Vector3(10,10,24)):continue
		if not resolved:
			if deferred:
				base=H.motion_grid(w)
				if base.is_empty():base=H.base_grid(w);edits=w.totals.get("surface_height_edits",{})
				deferred=false
			absolute_from=from+Vector3(0,0,H.sample_grid(w,Vector2(from.x,from.y),base,edits))
			absolute_to=absolute_from if from==to else to+Vector3(0,0,H.sample_grid(w,Vector2(to.x,to.y),base,edits))
			resolved=true
		if swept_overlap(absolute_from,absolute_to,Vector3(cell.x*32.0,cell.y*32.0,(H.read_height(w,cell,base,edits) if not base.is_empty() else 0)),full+Vector3(10,10,24)): return false
	return true
# A conservative AABB rejection before the original open-interior slab.
static func horizontal_candidate(lo:Vector2,hi:Vector2,center:Vector2,extent:Vector3)->bool:
	return not (hi.x<center.x-extent.x-0.001 or lo.x>center.x+extent.x+0.001 or hi.y<center.y-extent.y-0.001 or lo.y>center.y+extent.y+0.001)
static func player_clear(w,from:Vector2i,to:Vector2i)->bool:
	if not w.size_variation_enabled: return true
	var f:=Vector3(from.x*32.0,from.y*32.0,0); var t:=Vector3(to.x*32.0,to.y*32.0,0)
	for a in w.animals.values():
		if not w.visible_body(a): continue
		if w.get_meta("native_player_uid","")==a.uid:continue
		var p:=location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),airborne(a)); var span:=volume(a)+Vector3(10,10,24)
		var initial:Vector3=(f-p).abs(); var final:Vector3=(t-p).abs()
		if initial.x<span.x and initial.y<span.y and initial.z<span.z and (final.x>=span.x or final.y>=span.y or final.z>=span.z): continue
		if swept_overlap(f,t,p,span): return false
		var segment:Dictionary=w.space_segments.get(a.uid,{})
		if segment.get("minute",-1)==w.minute:
			var lo:Vector3=segment.from.min(segment.to); var hi:Vector3=segment.from.max(segment.to)
			if swept_overlap(f,t,(lo+hi)*0.5,span+(hi-lo)*0.5): return false
	return true
static func collision_count(w,a:Dictionary,p:Vector3,include_projection:bool=false)->int:
	var n:=0
	for b in w.animals.values():
		if a.uid==b.uid or not w.visible_body(b): continue
		var bp:=location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),airborne(b))
		if overlaps(a,p,b,bp): n+=1
	if include_projection and n==0:
		var stationary:=sweep_context(w,a)
		for entry in stationary:
			entry[1]=entry[0]; entry[2]=entry[0]; entry[5]=false
		if not projection_permits(a,p,p,stationary): n+=1
	return n
static func cached_shape(w,a:Dictionary)->Array:
	if not w.kanto_test_profile or not a.has("uid"): return [volume(a),projection_body(a),core_volume(a),Profiles.Size.inertia(a,Profiles.get_profile(a))]
	var c:Dictionary=w.geometry_shape_cache.get(a.uid,{})
	var sig:Array=c.get("sig",[])
	var growth:=Profiles.HumanSpecies.growth(a)
	if sig.size()!=7 or sig[0]!=a.species_id or sig[1]!=Profiles.form_shape(a) or sig[2]!=a.is_egg or sig[3]!=a.get("size_value",0.5) or sig[4]!=a.get("body_shape",{}).get("factor",100) or sig[5]!=a.get("dynamax_scale",1.0) or sig[6]!=growth:
		sig=[a.species_id,Profiles.form_shape(a),a.is_egg,a.get("size_value",0.5),a.get("body_shape",{}).get("factor",100),a.get("dynamax_scale",1.0),growth]
		c={"sig":sig,"shape":[volume(a),projection_body(a),core_volume(a),Profiles.Size.inertia(a,Profiles.get_profile(a))]}; w.geometry_shape_cache[a.uid]=c
	return c.shape
static func projected_bounds(body:Vector3,f:Vector3,t:Vector3)->Rect2:
	var a:=projection_center(f,body); var b:=projection_center(t,body); var half:=Vector2(body.x,body.y)*0.5
	return Rect2(a.min(b)-half,a.max(b)-a.min(b)+half*2.0)
# Immutable broadphase geometry for a single synchronous route decision.
# It is never retained across a movement commit or actor mutation.
static func prepare_local_context(rows:Array)->Array:
	var boxes:Array=[];var lows:Array=[];var highs:Array=[]
	for e in rows:
		var bp:Vector3=e[0];var f:Vector3=e[1];var t:Vector3=e[2];var ext:Vector3=e[3]
		boxes.append(projected_bounds(e[4],f,t).merge(projected_bounds(e[4],bp,bp)))
		lows.append(f.min(t).min(bp)-ext);highs.append(f.max(t).max(bp)+ext)
	return [boxes,lows,highs]
static func local_context(a:Dictionary,from:Vector3,to:Vector3,rows:Array,prepared:Array=[])->Array:
	var own:=projection_body(a);var own_box:=projected_bounds(own,from,to)
	var reuse:=not prepared.is_empty()
	var boxes:Array=prepared[0] if reuse else []
	var selected:Dictionary={}
	var own_lo:=from.min(to);var own_hi:=from.max(to)
	for i in range(rows.size()):
		var lo:Vector3;var hi:Vector3
		if reuse:
			lo=prepared[1][i];hi=prepared[2][i]
		else:
			var e:Array=rows[i];var bp:Vector3=e[0];var f:Vector3=e[1];var t:Vector3=e[2];var ext:Vector3=e[3]
			boxes.append(projected_bounds(e[4],f,t).merge(projected_bounds(e[4],bp,bp)))
			lo=f.min(t).min(bp)-ext;hi=f.max(t).max(bp)+ext
		if (own_lo.x<=hi.x and own_hi.x>=lo.x and own_lo.y<=hi.y and own_hi.y>=lo.y and own_lo.z<=hi.z and own_hi.z>=lo.z) or own_box.intersects(boxes[i],true):selected[i]=true
	var direct:Array=selected.keys()
	for i in direct:
		for j in range(rows.size()):
			if not selected.has(j) and boxes[i].intersects(boxes[j],true):selected[j]=true
	var out:Array=[]
	for i in range(rows.size()):
		if selected.has(i):out.append(rows[i])
	return out
# A phase-local spatial grid indexes both physical and projected sweeps.
# Only the ordinary movement phase uses it. Combat and biological mutation
# run outside the index and retain the exhaustive authoritative query.
const GRID_PX:=128.0
static func grid_keys(rect:Rect2)->Array:
	var out:Array=[]
	var lo:=Vector2i(floori(rect.position.x/GRID_PX),floori(rect.position.y/GRID_PX))
	var hi:=Vector2i(floori(rect.end.x/GRID_PX),floori(rect.end.y/GRID_PX))
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1): out.append(Vector2i(x,y))
	return out
static func ground_box(f:Vector3,t:Vector3,bp:Vector3,ext:Vector3)->Rect2:
	var lo:=f.min(t).min(bp)-ext; var hi:=f.max(t).max(bp)+ext
	return Rect2(Vector2(lo.x,lo.y),Vector2(hi.x-lo.x,hi.y-lo.y))
static func grid_remove(index:Dictionary,uid:String,removed:bool=true)->void:
	if not index.rows.has(uid): return
	if index.has("dirty_proxies"):index.dirty_proxies.erase(uid)
	if removed: index.erase("native_rows"); index.erase("native_slots"); index.erase("native_context")
	var row:Dictionary=index.rows[uid]
	for entry in [["physical",row.physical],["projected",row.projected]]:
		for key in entry[1]:
			var bucket:Dictionary=index[entry[0]][key]
			bucket.erase(uid)
			if bucket.is_empty(): index[entry[0]].erase(key)
	index.rows.erase(uid)
# Ordered same-cell walking already passed the live visibility, support,
# swept collision and shape checks. Publish the same native slot and lazy
# broad-phase marker without re-deriving the whole geometry row.
static func publish_native_context(index:Dictionary,slot:int,p:Vector3,e:Vector3,b:Vector3)->void:
	if not index.has("native_context"):return
	var result:Variant=ClassDB.class_call_static("NextGenMotionNative","spatial_update",index.native_context,slot,p,e,b)
	if not result is int or result!=1:index.erase("native_context")
static func publish_walk_point(w,index:Dictionary,a:Dictionary,bp:Vector3,shape:Array,already_native:bool=false)->bool:
	if not w.native_index_enabled or not w.native_collision_enabled or not w.space_segments.is_empty() or not w.get_meta("exact_lazy_proxy",true) or not index.has("native_rows") or not index.native_slots.has(a.uid):return false
	var previous:Dictionary=index.rows.get(a.uid,{})
	if previous.is_empty() or previous.body[5] or previous.body[3]!=shape[0] or previous.body[4]!=shape[1] or not w.visible_body(a):return false
	var slot:int=index.native_slots[a.uid]*3
	index.native_rows[slot]=bp
	if not already_native:publish_native_context(index,int(slot/3),bp,shape[0],shape[1])
	previous.body=[bp,bp,bp,shape[0],shape[1],false]
	if not index.has("dirty_proxies"):index.dirty_proxies={}
	index.dirty_proxies[a.uid]=true
	return true
static func grid_update(w,index:Dictionary,a:Dictionary,known_point:Variant=null,known_shape:Array=[])->void:
	if not w.visible_body(a):
		grid_remove(index,a.uid); return
	var bp:Vector3=known_point if known_point is Vector3 else current_point(w,a)
	var segment:Dictionary=w.space_segments.get(a.uid,{})
	var moving:bool=segment.get("minute",-1)==w.minute
	var bf:Vector3=segment.from if moving else bp; var bt:Vector3=segment.to if moving else bp
	var shape:=cached_shape(w,a) if known_shape.is_empty() else known_shape
	var previous:Dictionary=index.rows.get(a.uid,{})
	var dirty:bool=index.get("dirty_proxies",{}).has(a.uid)
	var unchanged:=false
	if not previous.is_empty():
		var prior:Array=previous.body
		unchanged=prior[0]==bp and prior[1]==bf and prior[2]==bt and prior[3]==shape[0] and prior[4]==shape[1] and prior[5]==moving
		if unchanged and not dirty:return
	# A deferred proxy already published the native slot. Only the
	# script buckets need repair if the exact body is still identical.
	if not unchanged and index.has("native_rows"):
		if not index.native_slots.has(a.uid): index.erase("native_rows"); index.erase("native_slots"); index.erase("native_context")
		else:
			var slot:int=index.native_slots[a.uid]*3
			index.native_rows[slot]=bp
			if previous.is_empty() or previous.body[3]!=shape[0]: index.native_rows[slot+1]=shape[0]
			if previous.is_empty() or previous.body[4]!=shape[1]: index.native_rows[slot+2]=shape[1]
			publish_native_context(index,int(slot/3),bp,shape[0],shape[1])
	# Native ordered queries consume the exact packed rows, not the script
	# bucket topology. Defer a proxy refresh until a consumer actually uses
	# the fallback buckets. The next phase refresh also drains this set.
	if known_point is Vector3 and not known_shape.is_empty() and not moving and not previous.is_empty() and index.has("native_rows") and w.native_index_enabled and w.native_collision_enabled and w.space_segments.is_empty() and w.get_meta("exact_lazy_proxy",true):
		previous.body=[bp,bf,bt,shape[0],shape[1],moving]
		if not index.has("dirty_proxies"):index.dirty_proxies={}
		index.dirty_proxies[a.uid]=true
		return
	if dirty:index.dirty_proxies.erase(a.uid)
	var actual_physical:=ground_box(bf,bt,bp,shape[0])
	var actual_projected:=projected_bounds(shape[1],bf,bt)
	if moving:actual_projected=actual_projected.merge(projected_bounds(shape[1],bp,bp))
	# Box2D v2.4.1 b2DynamicTree::MoveProxy: keep a conservative
	# enlarged broad-phase proxy while it contains the new exact bounds.
	# The narrow phase always uses the actual body and swept coordinates.
	var fat:bool=w.exact_fat_proxy_enabled and w.expanded_formal_kanto
	if fat and previous.has("fat_physical") and previous.has("fat_projected") and previous.fat_physical.encloses(actual_physical) and previous.fat_projected.encloses(actual_projected) and actual_physical.grow(32.0).encloses(previous.fat_physical) and actual_projected.grow(32.0).encloses(previous.fat_projected):
		previous.body=[bp,bf,bt,shape[0],shape[1],moving]
		w.fat_proxy_hits+=1
		return
	var physical_box:=actual_physical.grow(8.0) if fat else actual_physical
	var projected_box:=actual_projected.grow(8.0) if fat else actual_projected
	var phys:=grid_keys(physical_box)
	var proj:=grid_keys(projected_box)
	var old:Dictionary=index.rows.get(a.uid,{})
	if not old.is_empty() and old.physical==phys and old.projected==proj:
		old.body=[bp,bf,bt,shape[0],shape[1],moving]
		if fat:old.fat_physical=physical_box;old.fat_projected=projected_box
		else:old.erase("fat_physical");old.erase("fat_projected")
		return
	grid_remove(index,a.uid,false)
	index.rows[a.uid]={"body":[bp,bf,bt,shape[0],shape[1],moving],"physical":phys,"projected":proj}
	if fat:
		index.rows[a.uid].fat_physical=physical_box;index.rows[a.uid].fat_projected=projected_box
		w.fat_proxy_reinserts+=1
	for entry in [["physical",phys],["projected",proj]]:
		for key in entry[1]:
			if not index[entry[0]].has(key): index[entry[0]][key]={}
			index[entry[0]][key][a.uid]=true
static func grid_build(w)->Dictionary:
	var index:Dictionary={"rows":{},"physical":{},"projected":{}}
	for a in w.animals.values(): grid_update(w,index,a)
	pack_native_index(w,index)
	return index
static func grid_refresh(w,index:Dictionary)->Dictionary:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_grid_refresh(w, index)
	var t:=Time.get_ticks_usec()
	var result:Dictionary=_perf_impl_grid_refresh(w, index)
	w.perf_add("detail_grid_refresh",t)
	return result
static func _perf_impl_grid_refresh(w,index:Dictionary)->Dictionary:
	if index.is_empty(): return grid_build(w)
	for uid in index.rows.keys():
		if not w.animals.has(uid): grid_remove(index,uid)
	for a in w.animals.values(): grid_update(w,index,a)
	pack_native_index(w,index)
	return index
static func pack_native_index(w,index:Dictionary)->void:
	if not w.native_index_enabled or not native_available(): return
	# grid_update maintains every live slot; insertion/removal invalidates
	# the packed cache. Rebuilding an unchanged membership wastes a copy.
	if index.has("native_rows") and index.has("native_slots") and index.has("native_ids") and index.native_slots.size()==index.rows.size():return
	var ids:Array=index.rows.keys();ids.sort()
	var packed:=PackedVector3Array();packed.resize(ids.size()*3)
	var slots:Dictionary={}
	for i in range(ids.size()):
		var row:Array=index.rows[ids[i]].body
		slots[ids[i]]=i;packed[i*3]=row[0];packed[i*3+1]=row[3];packed[i*3+2]=row[4]
	index.erase("native_context")
	index.native_rows=packed;index.native_slots=slots;index.native_ids=ids
static func carrier_candidates(w,f:Vector3,t:Vector3,extra:Vector3)->Array:
	var index:Dictionary=w.motion_grid
	if not w.get_meta("exact_native_carrier_candidates",true) or not w.native_collision_enabled or not w.native_index_enabled or not index.has("native_rows") or not index.has("native_ids") or not w.space_segments.is_empty() or not ClassDB.class_has_method("NextGenMotionNative","sweep_candidates"):return w.animals.values()
	var slots:Variant=ClassDB.class_call_static("NextGenMotionNative","sweep_candidates",index.native_rows,f,t,extra)
	if not slots is PackedFloat64Array:return w.animals.values()
	var out:Array=[]
	for slot in slots:
		var uid:String=index.native_ids[int(slot)]
		if w.animals.has(uid):out.append(w.animals[uid])
	return out
static func native_context_token(index:Dictionary)->int:
	if not native_context_ready or not index.has("native_rows"):return -1
	if not index.has("native_context"):
		var token:Variant=ClassDB.class_call_static("NextGenMotionNative","spatial_begin",index.native_rows)
		if token is int and token>0:index.native_context=token
	return int(index.get("native_context",-1))
static func native_index_permits(w,a:Dictionary,f:Vector3,t:Vector3,known_shape:Array=[])->Variant:
	var index:Dictionary=w.motion_grid
	if not w.native_index_enabled or not w.native_collision_enabled or not index.has("native_rows") or not index.native_slots.has(a.uid) or not w.space_segments.is_empty(): return null
	if not native_index_ready:return null
	var shape:=cached_shape(w,a) if known_shape.is_empty() else known_shape
	if native_context_ready and w.get_meta("native_persistent_spatial",false):
		if native_context_token(index)>0:
			var result:Variant=ClassDB.class_call_static("NextGenMotionNative","spatial_query",index.native_context,index.native_slots[a.uid],shape[1],shape[0],f,t)
			if result is int and result>=0:
				w.native_index_queries+=1
				w.set_meta("native_context_queries",int(w.get_meta("native_context_queries",0))+1)
				return result==1
			index.erase("native_context")
	var method:StringName=&"permits_index_local" if native_local_ready and w.get_meta("native_local_index",true) else &"permits_index"
	var answer:Variant=ClassDB.class_call_static("NextGenMotionNative",method,shape[1],shape[0],f,t,index.native_rows,index.native_slots[a.uid])
	if answer is bool:
		w.native_index_queries+=1
		return answer
	return null
static func grid_members(bins:Dictionary,rect:Rect2)->Dictionary:
	var ids:Dictionary={}
	if bins.is_empty():return ids
	var lo:=Vector2i(floori(rect.position.x/GRID_PX),floori(rect.position.y/GRID_PX))
	var hi:=Vector2i(floori(rect.end.x/GRID_PX),floori(rect.end.y/GRID_PX))
	# Preserve row-major order even when a sparse query skips empty bins.
	if (hi.x-lo.x+1)*(hi.y-lo.y+1)>bins.size()*2:
		var occupied:Array=[]
		for k:Vector2i in bins:
			if k.x>=lo.x and k.x<=hi.x and k.y>=lo.y and k.y<=hi.y:occupied.append(k)
		occupied.sort_custom(func(x:Vector2i,y:Vector2i):return x.y<y.y if x.y!=y.y else x.x<y.x)
		for k in occupied:ids.merge(bins[k],true)
	else:
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var key:=Vector2i(x,y)
				if bins.has(key):ids.merge(bins[key],true)
	return ids
static func grid_query(index:Dictionary,a:Dictionary,from:Vector3,to:Vector3,own:Vector3)->Array:
	var selected:=grid_members(index.physical,ground_box(from,to,from,own))
	var direct:=grid_members(index.projected,projected_bounds(projection_body(a),from,to))
	# Include neighbours of every potential covered body, since the
	# existing summed occlusion rule also checks their mutual coverage.
	selected.merge(direct,true)
	for uid in direct:
		if uid==a.uid: continue
		for key in index.rows[uid].projected:
			if index.projected.has(key):selected.merge(index.projected[key],true)
	selected.erase(a.uid)
	var out:Array=[]
	var ids:=selected.keys(); ids.sort()
	for uid in ids:
		var row:Array=index.rows[uid].body
		out.append([row[0],row[1],row[2],own+Vector3(row[3]),row[4],row[5]])
	return local_context(a,from,to,out)
static func sweep_context(w,a:Dictionary,from:Variant=null,to:Variant=null)->Array:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_sweep_context(w, a, from, to)
	var t:=Time.get_ticks_usec()
	var result:Array=_perf_impl_sweep_context(w, a, from, to)
	w.perf_add("detail_sweep_context",t)
	return result
static func _perf_impl_sweep_context(w,a:Dictionary,from:Variant=null,to:Variant=null)->Array:
	# Ephemeral geometry for one decision only. All candidates in that
	# decision see the exact same authoritative current actors and sweeps.
	# Never persist, reserve, or modify positions through this cache.
	var result:Array=[]
	var own:Vector3=cached_shape(w,a)[0]
	if not w.motion_grid.is_empty() and from is Vector3 and to is Vector3:
		# Before using the script grid, publish every deferred proxy from
		# the same authoritative current bodies; never use a stale bucket.
		for uid in w.motion_grid.get("dirty_proxies",{}).keys():
			if w.animals.has(uid):grid_update(w,w.motion_grid,w.animals[uid])
			else:grid_remove(w.motion_grid,uid)
		return grid_query(w.motion_grid,a,from,to,own)
	for b in w.animals.values():
		if b.uid==a.uid or not w.visible_body(b): continue
		var bp:=location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),airborne(b))
		var segment:Dictionary=w.space_segments.get(b.uid,{})
		var moving:bool=segment.get("minute",-1)==w.minute
		var bf:Vector3=segment.from if moving else bp
		var bt:Vector3=segment.to if moving else bp
		var shape:=cached_shape(w,b)
		result.append([bp,bf,bt,own+Vector3(shape[0]),shape[1],moving])
	return local_context(a,from,to,result) if w.kanto_test_profile and from is Vector3 and to is Vector3 else result
static func admission_view(w,a:Dictionary,with_blockers:bool=false)->Dictionary:
	if not w.expanded_formal_kanto or not w.get_meta("exact_shared_admission",true) or not w.native_index_enabled or not w.native_collision_enabled or not w.space_segments.is_empty() or a.has("underground"):return {}
	return landing_context(w,a,with_blockers)
static func stationary_permits(w,a:Dictionary,f:Vector3,t:Vector3,ctx:Dictionary,shape:Array=[])->Variant:
	if ctx.is_empty():return null
	if shape.is_empty():shape=cached_shape(w,a)
	return ClassDB.class_call_static("NextGenMotionNative","permits_index",shape[1],shape[0],f,t,ctx.rows,ctx.slot)
static func permits(w,a:Dictionary,from:Vector3,to:Vector3,context:Variant=null)->bool:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_permits(w, a, from, to, context)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_permits(w, a, from, to, context)
	w.perf_add("detail_permits",t)
	return result
static func _perf_impl_permits(w,a:Dictionary,from:Vector3,to:Vector3,context:Variant=null)->bool:
	# Swept volume. Legacy/initial crowded fixtures may move out of an
	# existing intersection, but not enter another obstacle along the way.
	if not solid_clear(w,a,from,to): return false
	if w.get_meta("exact_shared_admission",true):
		var allowed:Variant=null
		if context is Dictionary and not context.is_empty():
			allowed=stationary_permits(w,a,from,to,context)
		elif context==null and w.expanded_formal_kanto and w.space_segments.is_empty():
			allowed=native_index_permits(w,a,from,to)
			if not allowed is bool:
				var view:=admission_view(w,a)
				allowed=stationary_permits(w,a,from,to,view)
		if allowed is bool:return allowed
		if context is Dictionary:context=null
	if context is PackedVector3Array:
		if context.is_empty():return true
		var allowed:Variant=ClassDB.class_call_static("NextGenMotionNative","permits",projection_body(a),from,to,context,true)
		if allowed is bool:return allowed
		context=sweep_context(w,a,from,to)
	var entries:Array=sweep_context(w,a,from,to) if context==null else context
	if entries.is_empty(): return true
	if w.expanded_formal_kanto and w.native_collision_enabled and native_available():
		return native_body_permits(a,from,to,entries,true)
	return script_body_permits(a,from,to,entries)
# Only the mathematical kernel runs natively. The authoritative geometry,
# terrain and resource checks remain in the same existing world owner.
static var native_checked:=false
static var native_ready:=false
static var native_index_ready:=false
static var native_batch_ready:=false
static var native_local_ready:=false
static var native_context_ready:=false
static func native_available()->bool:
	if not native_checked:
		native_checked=true
		if OS.get_name()=="Windows" and Engine.get_version_info().get("major")==4 and Engine.get_version_info().get("minor")==7:
			if not ClassDB.class_exists("NextGenMotionNative"):
				if FileAccess.file_exists("res://runtime/native/ecology_motion/ecology_motion.gdextension"):
					GDExtensionManager.load_extension("res://runtime/native/ecology_motion/ecology_motion.gdextension")
			native_ready=ClassDB.class_exists("NextGenMotionNative")
			native_index_ready=native_ready and ClassDB.class_has_method("NextGenMotionNative","permits_index")
			native_batch_ready=native_ready and ClassDB.class_has_method("NextGenMotionNative","permits_batch")
			native_local_ready=native_ready and ClassDB.class_has_method("NextGenMotionNative","permits_index_local")
			native_context_ready=native_ready and ClassDB.class_has_method("NextGenMotionNative","spatial_begin") and ClassDB.class_has_method("NextGenMotionNative","spatial_update") and ClassDB.class_has_method("NextGenMotionNative","spatial_query")
	return native_ready
static func pack_body_context(entries:Array)->PackedVector3Array:
	var packed:=PackedVector3Array()
	packed.resize(entries.size()*6)
	var i:=0
	for row in entries:
		packed[i]=row[0];packed[i+1]=row[1];packed[i+2]=row[2];packed[i+3]=row[3];packed[i+4]=row[4];packed[i+5]=Vector3(1 if row[5] else 0,0,0)
		i+=6
	return packed
static func reusable_body_context(w,entries:Array)->Variant:
	return pack_body_context(entries) if w.expanded_formal_kanto and w.get_meta("exact_bounded_supply",true) and w.native_collision_enabled and native_available() else entries
static func native_body_permits(a:Dictionary,from:Vector3,to:Vector3,entries:Array,physical:bool)->bool:
	var result:Variant=ClassDB.class_call_static("NextGenMotionNative","permits",projection_body(a),from,to,pack_body_context(entries),physical)
	if result is bool: return result
	return script_body_permits(a,from,to,entries) if physical else projection_permits(a,from,to,entries)
static func script_body_permits(a:Dictionary,from:Vector3,to:Vector3,entries:Array)->bool:
	for entry in entries:
		var bp:Vector3=entry[0]; var bf:Vector3=entry[1]; var bt:Vector3=entry[2]
		var extent:Vector3=entry[3]; var moving:bool=entry[5]
		# Relative swept AABB broad phase, including the other's current
		# segment. It rejects no legal movement and reduces distant checks.
		var rf:=from-bf; var rt:=to-bt
		var physical_near:bool=not (minf(rf.x,rt.x)>=extent.x or maxf(rf.x,rt.x)<=-extent.x or minf(rf.y,rt.y)>=extent.y or maxf(rf.y,rt.y)<=-extent.y or minf(rf.z,rt.z)>=extent.z or maxf(rf.z,rt.z)<=-extent.z)
		if not physical_near: continue
		var endpoint:Vector3=(to-bp).abs()
		if endpoint.x<extent.x and endpoint.y<extent.y and endpoint.z<extent.z: return false
		if moving:
			var relative_from:Vector3=rf; var relative_to:Vector3=rt
			var initial:=relative_from.abs()
			if not (initial.x<extent.x and initial.y<extent.y and initial.z<extent.z) and swept_overlap(relative_from,relative_to,Vector3.ZERO,extent): return false
			continue
		# Cheap broad phase before checking intermediate swept volumes.
		if bp.x<minf(from.x,to.x)-extent.x or bp.x>maxf(from.x,to.x)+extent.x or bp.y<minf(from.y,to.y)-extent.y or bp.y>maxf(from.y,to.y)+extent.y: continue
		var initial_delta:Vector3=(from-bp).abs()
		var already:bool=initial_delta.x<extent.x and initial_delta.y<extent.y and initial_delta.z<extent.z
		if not already and swept_overlap(from,to,bp,extent): return false
	return projection_permits(a,from,to,entries)
static func landing_context(w,a:Dictionary,with_blockers:bool=false)->Dictionary:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_landing_context(w, a, with_blockers)
	var t:=Time.get_ticks_usec()
	var result:Dictionary=_perf_impl_landing_context(w, a, with_blockers)
	w.perf_add("detail_landing_context",t)
	return result
static func _perf_impl_landing_context(w,a:Dictionary,with_blockers:bool=false)->Dictionary:
	if not w.expanded_formal_kanto or not w.native_collision_enabled or not native_available() or not native_index_ready:return {}
	# The biological actor pass owns one packed, ordered view. The owner
	# publishes dirty actors after each decision and discards it at the
	# phase boundary. No separate world state is stored here.
	var bio:Dictionary=w.biological_admission_rows
	if w.biological_admission_allowed and w.bio_stage==14 and bio.is_empty() and w.world_fields.is_empty() and w.field_runners.is_empty() and w.rampage_ids.is_empty():
		bio=biology_pack(w);w.biological_admission_rows=bio
	if w.biological_admission_allowed and w.bio_stage==14 and not bio.is_empty() and bio.get("count",-1)==w.animals.size() and bio.slots.has(a.uid) and w.visible_body(a) and w.world_fields.is_empty() and w.field_runners.is_empty() and w.rampage_ids.is_empty():
		var packed:Dictionary={"rows":bio.rows,"slot":int(bio.slots[a.uid])}
		if with_blockers:
			var blockers:Dictionary=bio.blockers.duplicate()
			var own_key:String=bio.ground.get(a.uid,"")
			if own_key!="" and int(bio.counts.get(own_key,0))==1:blockers.erase(own_key)
			packed.blockers=blockers
		w.set_meta("biology_packed_admission_uses",int(w.get_meta("biology_packed_admission_uses",0))+1)
		return packed
	# During an ordinary ordered motor step the published grid is already
	# the current physical snapshot. Reuse its packed rows for read-only
	# admission instead of rebuilding every visible body on each arrival.
	# Keep this candidate opt-in until paired full-scene evidence is better.
	var index:Dictionary=w.motion_grid
	if w.get_meta("motion_admission_rows",false) and not index.is_empty() and index.has("native_rows") and index.has("native_slots") and index.has("native_ids") and index.native_slots.has(a.uid) and index.native_slots.size()==index.rows.size() and w.space_segments.is_empty() and w.world_fields.is_empty() and w.field_runners.is_empty() and w.rampage_ids.is_empty():
		var result:Dictionary={"rows":index.native_rows,"slot":int(index.native_slots[a.uid])}
		if with_blockers:
			var blockers:Dictionary={}
			for uid in index.native_ids:
				if uid==a.uid:continue
				var b:Dictionary=w.animals.get(uid,{})
				if not b.is_empty() and b.attached=="" and not Profiles.airborne(b):blockers[w.key(w.pos(b.cell))]=true
			result.blockers=blockers
		w.set_meta("motion_admission_rows_uses",int(w.get_meta("motion_admission_rows_uses",0))+1)
		return result
	var bodies:Array=w.animals.values()
	var rows:=PackedVector3Array();rows.resize((bodies.size()+1)*3)
	var row_count:=0;var self_slot:=-1;var blockers:Dictionary={}
	# Preserve the original world iteration order (projection sums).
	for b in bodies:
		if b.uid!=a.uid and not w.visible_body(b):continue
		if b.uid==a.uid:self_slot=row_count
		elif with_blockers and b.attached=="" and not Profiles.airborne(b):blockers[w.key(w.pos(b.cell))]=true
		var shape:=cached_shape(w,b)
		var slot:=row_count*3
		var cell:Vector2i=w.pos(b.cell)
		if b.attached=="" and not b.has("rt_air") and not b.has("rt_space") and not b.has("corpse_height") and not b.get("space_airborne",false):
			rows[slot]=Vector3(float(b.rt_position[0]),float(b.rt_position[1]),0.0) if b.has("rt_position") else Vector3(cell.x*32.0,cell.y*32.0,0.0)
		else:
			rows[slot]=location(w,b,cell,int(b.get("flight_level",0)),airborne(b))
		rows[slot+1]=shape[0];rows[slot+2]=shape[1]
		row_count+=1
	# Detached arrival probes are not yet members of this map. The
	# skipped self slot is a placeholder, not an admitted physical body.
	if self_slot<0:
		self_slot=row_count
		row_count+=1
	rows.resize(row_count*3)
	var result:Dictionary={"rows":rows,"slot":self_slot}
	if with_blockers:result.blockers=blockers
	return result
static func biology_pack(w)->Dictionary:
	var ids:Array=[];var slots:Dictionary={};var ground:Dictionary={};var counts:Dictionary={}
	var rows:=PackedVector3Array();rows.resize(3*w.animals.size())
	for b in w.animals.values():
		if not w.visible_body(b):continue
		var slot:int=ids.size();ids.append(b.uid);slots[b.uid]=slot
		var shape:Array=cached_shape(w,b)
		var cell:Vector2i=w.pos(b.cell)
		var point:Vector3=current_point(w,b)
		rows[slot*3]=point;rows[slot*3+1]=shape[0];rows[slot*3+2]=shape[1]
		if b.attached=="" and not Profiles.airborne(b):
			var key:String=w.key(cell);ground[b.uid]=key;counts[key]=int(counts.get(key,0))+1
	rows.resize(ids.size()*3)
	var blockers:Dictionary={}
	for key in counts:blockers[key]=true
	return {"ids":ids,"slots":slots,"rows":rows,"ground":ground,"counts":counts,"blockers":blockers,"count":w.animals.size()}
static func biology_publish(w,cache:Dictionary,uid:String)->void:
	if cache.is_empty():return
	if not cache.slots.has(uid):
		if w.animals.has(uid) and w.visible_body(w.animals[uid]):cache.clear()
		return
	var b:Dictionary=w.animals.get(uid,{})
	if b.is_empty() or not w.visible_body(b):
		cache.clear();return
	var slot:int=int(cache.slots[uid])*3
	var shape:Array=cached_shape(w,b);var cell:Vector2i=w.pos(b.cell)
	var point:Vector3=current_point(w,b)
	cache.rows[slot]=point;cache.rows[slot+1]=shape[0];cache.rows[slot+2]=shape[1]
	var old_key:String=cache.ground.get(uid,"")
	var new_key:String=w.key(cell) if b.attached=="" and not Profiles.airborne(b) else ""
	if old_key==new_key:return
	if old_key!="":
		var n:int=int(cache.counts[old_key])-1
		if n==0:cache.counts.erase(old_key);cache.blockers.erase(old_key)
		else:cache.counts[old_key]=n
	if new_key!="":cache.counts[new_key]=int(cache.counts.get(new_key,0))+1;cache.blockers[new_key]=true
	if new_key=="":cache.ground.erase(uid)
	else:cache.ground[uid]=new_key
static func landing_search_context(w,a:Dictionary)->Dictionary:
	return landing_context(w,a) if w.get_meta("exact_landing_search_context",true) else {}
static func landing_clear(w,a:Dictionary,p:Vector2i,context:Dictionary={})->bool:
	if not Entities.surface_passable(w,a,p) or p==w.player_obstacle: return false
	# The player is a transient ground body. No second creature registry.
	if w.inside(w.player_obstacle) and Vector2(p-w.player_obstacle).length()<1.5: return false
	var at:=Vector3(p.x*32.0,p.y*32.0,0.0)
	if not solid_clear(w,a,at,at):return false
	if context.is_empty() and w.get_meta("exact_shared_admission",true) and w.expanded_formal_kanto:
		var indexed:Variant=native_index_permits(w,a,at,at)
		if indexed is bool:return indexed
	if not context.is_empty():
		var shape:=cached_shape(w,a)
		var result:Variant=ClassDB.class_call_static("NextGenMotionNative","permits_index",shape[1],shape[0],at,at,context.rows,context.slot)
		if result is bool:return result
	return collision_count(w,a,at,true)==0
static func settle_corpse(w,a:Dictionary)->bool:
	if a.alive or not a.has("corpse_height") or w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	var here:Vector2i=w.pos(a.cell); var from:=location(w,a,here,0,false)
	var z:=maxf(0.0,from.z-HEIGHT_PX)
	var choices:Array=[here]
	for d in w.DIRS: choices.append(here+d)
	for p in choices:
		if not w.inside(p): continue
		var dest:=Vector3(p.x*32.0,p.y*32.0,z)
		if not permits(w,a,from,dest): continue
		reserve(w,a,from,dest,false); a.cell=w.xy(p)
		a.erase("rt_position")
		if z>0.0: a.corpse_height=z
		else: a.erase("corpse_height")
		w.totals.corpse_fall_steps=int(w.totals.get("corpse_fall_steps",0))+1
		return true
	return false
static func branch_exit_cells(w,from:Vector3)->Array:
	# The approach cell is not the physical perch. Enumerate the actual
	# neighbouring lattice points of the perch, not a fictitious ground origin.
	var root:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0))
	var cells:Array=[root]
	for d in w.DIRS: cells.append(root+d)
	for d in [Vector2i(-1,-1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(1,1)]:
		cells.append(root+d)
	return cells
static func descend_branch(w,a:Dictionary)->bool:
	if a.has("rt_space"): return false
	if a.attached=="": return true
	if w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	var cell:Vector2i=w.pos(a.cell)
	var from:=location(w,a,cell,0,false)
	var candidates:Array=[cell]
	for d in w.DIRS: candidates.append(cell+d)
	for p in branch_exit_cells(w,from):
		if p not in candidates: candidates.append(p)
	for p in candidates:
		var to:=Vector3(p.x*32.0,p.y*32.0,0.0)
		if Vector2(to.x-from.x,to.y-from.y).length()>48.0: continue
		if not w.walkable(p) or p==w.player_obstacle or not branch_corridor(w,a,w.resources[a.attached],from,to): continue
		if w.continuous_space_enabled: return w.Motor.queue_space(w,a,to,p,0,false,"climb")
		reserve(w,a,from,to); w.detach(a); a.cell=w.xy(p); a.activity="climb"
		a.space_wait=0
		if p!=cell:
			w.totals.steps+=1
			if w.region_id(cell)!=w.region_id(p):
				w.totals.region_crossings=int(w.totals.get("region_crossings",0))+1
				w.event("region_crossed",a.uid,{"from":w.region_id(cell),"to":w.region_id(p),"cell":w.xy(p)})
		return true
	wait(w,a)
	return false
static func stage_clear(w,a:Dictionary,species:String,egg:bool)->bool:
	var next:=a.duplicate(false); next.species_id=species; next.is_egg=egg
	var p:=location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),airborne(a))
	if a.attached!="" and w.resources.has(a.attached) and not branch_load_clear(w,next,w.resources[a.attached],w.branch_slot(a)): return false
	return solid_clear(w,next,p,p) and collision_count(w,next,p,true)==0
## Surface nursery capacity is decided at laying, not by moving a
## sibling out of the way at hatching. Compare future body envelopes
## with the same physical/projection predicates used by normal movement.
static func future_eggs_clear(w,grown:Dictionary,p:Vector3,extra:Dictionary={})->bool:
	for table in [w.animals,extra]:
		for b in table.values():
			if b.uid==grown.uid or not b.is_egg or not b.alive or b.attached!="" or b.has("underground") or not w.visible_body(b):continue
			var future:Dictionary=b.duplicate(false);future.is_egg=false
			var bp:=location(w,b,w.pos(b.cell),0,false)
			if overlaps(grown,p,future,bp) or projected_overlap(grown,p,future,bp):return false
	return true
# A due life-stage change requests space, not a forced position change.
# The future envelope is derived from the same body geometry as hatching.
# Cache only the candidate list for the current biological boundary.
static func waiting_eggs(w)->Array:
	var cached:Dictionary=w.get_meta("stage_waiting_cache",{})
	if int(cached.get("minute",-1))==w.minute:return cached.rows
	var rows:Array=[]
	var tables:Array=[w.animals]
	if "habitat_records" in w:tables.append(w.habitat_records)
	if "detailed_records" in w:tables.append(w.detailed_records)
	for table in tables:
		for egg in table.values():
			if not egg.alive or not egg.is_egg or egg.attached!="" or egg.has("underground") or int(egg.stage_age)<w.Reproduction.incubation(egg):continue
			var grown:Dictionary=egg.duplicate(false);grown.is_egg=false
			rows.append({"egg":egg,"grown":grown,"at":current_point(w,egg)})
	w.set_meta("stage_waiting_cache",{"minute":w.minute,"rows":rows})
	return rows
static func stage_overlap_score(a:Dictionary,p:Vector3,b:Dictionary,q:Vector3)->float:
	var extent:=volume(a)+volume(b);var d:Vector3=(p-q).abs()
	var penetration:=maxf(0.0,1.0-d.x/maxf(0.01,extent.x))*maxf(0.0,1.0-d.y/maxf(0.01,extent.y))*maxf(0.0,1.0-d.z/maxf(0.01,extent.z))
	var aa:=projection_body(a);var bb:=projection_body(b)
	var cover:=projection_area(aa,p,bb,q)/maxf(0.01,minf(aa.z,bb.z))
	return penetration+maxf(0.0,cover-MAX_BODY_OCCLUSION)
static func stage_yield_goal(w,a:Dictionary)->Dictionary:
	if not a.alive or a.is_egg or a.hp<=0 or a.get("custody","wild")!="wild" or not Profiles.mobile(a) or not w.Motor.ground_actor(a) or a.attached!="" or a.has("underground") or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or airborne(a) or a.energy<20.0 or a.hunger>=60.0 or a.thirst>=65.0 or w.duel_of(a.uid)!="" or w.Defense.active(a) or a.has("region_journey") or not a.courtship.is_empty() or a.leisure_id!="" or a.play_partner!="":return {}
	var here:Vector2i=w.pos(a.cell);var from:=current_point(w,a)
	var nearby:Array=[];var score:=0.0;var waiting:Array=[]
	for row in waiting_eggs(w):
		if not row.egg.alive or not row.egg.is_egg or w.distance(here,w.pos(row.egg.cell))>12:continue
		var value:=stage_overlap_score(a,from,row.grown,row.at)
		nearby.append([row,value]);score+=value
		if value>0.0:waiting.append(row.egg.uid)
	if score<=0.000001:return {}
	# Dormant cohorts may share a tile with the detailed live surface.
	# Reuse the ordinary swept-body kernel for those extra occupants too.
	var detailed:Array=[]
	if "detailed_records" in w:
		var own:Vector3=cached_shape(w,a)[0]
		for b in w.detailed_records.values():
			if b.uid==a.uid or not w.visible_body(b):continue
			var bp:=current_point(w,b);var shape:=cached_shape(w,b)
			detailed.append([bp,bp,bp,own+Vector3(shape[0]),shape[1],false])
	var best:Dictionary={};var merit:=score
	for d in w.DIRS:
		var q:Vector2i=here+d
		if not Entities.surface_passable(w,a,q) or not Entities.Heightfield.edge_allowed(w,here,q) or q==w.player_obstacle:continue
		var to:=Vector3(q.x*32.0,q.y*32.0,0.0);var after:=0.0;var legal:=true
		for pair in nearby:
			var value:=stage_overlap_score(a,to,pair[0].grown,pair[0].at)
			if value>float(pair[1])+0.000001:legal=false;break
			after+=value
		if not legal or after>=merit-0.000001:continue
		if not permits(w,a,from,to) or not script_body_permits(a,from,to,detailed):continue
		best={"goal":q,"waiting":waiting.duplicate(),"before":score,"after":after};merit=after
	return best
# Exact obstacle mask equivalence classes: radii change only where
# ceil((body_core + actual_trunk_extent) / tile_size) changes. Cache the
# resulting geometry, never a resource owner or a simulation outcome.
static func solid_axis_class(axis:Array,core:float)->String:
	if axis.is_empty():return ""
	var last:int=ceili(Vector3(core+float(axis[-1]),0,0).x/32.0)
	var cuts:Array=[]
	for radius in range(1,last):
		var low:=0;var high:=axis.size()
		while low<high:
			var mid:=int((low+high)/2)
			if ceili(Vector3(core+float(axis[mid]),0,0).x/32.0)>radius:high=mid
			else:low=mid+1
		cuts.append(low)
	return str(last)+":"+str(cuts)
static func solid_mask_for_core(w,core:Vector3)->Dictionary:
	var cache:Dictionary=w.biological_solid_mask_cache
	if not cache.has("groups"):
		var groups:Dictionary={};var xs:Dictionary={};var ys:Dictionary={}
		for kind in ["tree","rock","bamboo","structure"]+Entities.More.SOLID:
			for id in w.resource_kind_index.get(kind,[]):
				if not w.resources.has(id):continue
				var r:Dictionary=w.resources[id]
				if not Entities.solid(r):continue
				var t:=Entities.trunk(r);var k:=Vector2(t.x,t.y)
				if not groups.has(k):groups[k]=[]
				groups[k].append(w.pos(r.cell));xs[t.x]=true;ys[t.y]=true
		var ax:=xs.keys();ax.sort();var ay:=ys.keys();ay.sort()
		cache.groups=groups;cache.xs=ax;cache.ys=ay;cache.masks={}
	var code:=solid_axis_class(cache.xs,core.x)+"/"+solid_axis_class(cache.ys,core.y)
	if not cache.masks.has(code):
		var mask:Dictionary={}
		for trunk in cache.groups:
			var c:=core+Vector3(trunk.x,trunk.y,0)
			var nx:=ceili(c.x/32.0);var ny:=ceili(c.y/32.0)
			for p in cache.groups[trunk]:
				for x in range(p.x-nx+1,p.x+nx):
					for y in range(p.y-ny+1,p.y+ny):mask[w.key(Vector2i(x,y))]=true
		if cache.masks.size()>=48:cache.masks.clear()
		cache.masks[code]=mask
	return cache.masks[code]
static func native_body_ground_mask(w,a:Dictionary,bounds:Rect2i,query:Dictionary)->Variant:
	if not w.native_index_enabled or not w.native_collision_enabled or not native_available() or not ClassDB.class_has_method("NextGenMotionNative","body_ground_mask"):return null
	var ctx:Dictionary=query.get("admission",{})
	if ctx.is_empty():
		ctx=landing_context(w,a)
		if not query.is_empty():query.admission=ctx
	if ctx.is_empty():return null
	var own:=projection_body(a);var extent:=volume(a)
	var result:Variant=ClassDB.class_call_static("NextGenMotionNative","body_ground_mask",ctx.rows,extent,own,PackedFloat64Array([ctx.slot,w.map_width,w.map_height,int(bounds.has_area()),bounds.position.x,bounds.position.y,bounds.end.x,bounds.end.y]))
	if not result is PackedFloat64Array or result.size()%2!=0:return null
	var mask:Dictionary={}
	for i in range(0,result.size(),2):mask[w.key(Vector2i(int(result[i]),int(result[i+1])))]=true
	return mask
static func ground_mask(w,a:Dictionary,regional:bool=true,bounds:Rect2i=Rect2i(),query:Dictionary={})->Dictionary:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_ground_mask(w, a, regional, bounds, query)
	var t:=Time.get_ticks_usec()
	var result:Dictionary=_perf_impl_ground_mask(w, a, regional, bounds, query)
	w.perf_add("detail_ground_mask",t)
	return result
static func _perf_impl_ground_mask(w,a:Dictionary,regional:bool=true,bounds:Rect2i=Rect2i(),query:Dictionary={})->Dictionary:
	# One derived occupancy query per resource search, rather than rescanning
	# every individual for every tree, flower, or shoreline candidate.
	var mask:Dictionary={}; var extent:=volume(a); var cover_cells:Dictionary={}
	var own:=projection_body(a); var stationary:Array=[]; var existing_cover:Dictionary={}
	var buckets:Dictionary={}; var row_keys:Array=[]
	var bounded:=bounds.has_area()
	var native:Variant=native_body_ground_mask(w,a,bounds,query) if regional and w.expanded_formal_kanto and w.get_meta("exact_native_body_mask",true) else null
	if native is Dictionary:mask=native
	else:
		for b in w.animals.values():
			if b.uid==a.uid or not w.visible_body(b): continue
			var p:=location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),airborne(b))
			var shape:=cached_shape(w,b) if regional and w.expanded_formal_kanto else [volume(b),projection_body(b)]
			var span:=extent+Vector3(shape[0])
			if absf(p.z)<span.z:
				var rect:=Rect2i(floori((p.x-span.x)/32.0)+1,floori((p.y-span.y)/32.0)+1,0,0)
				rect.end=Vector2i(ceili((p.x+span.x)/32.0),ceili((p.y+span.y)/32.0))
				if bounded: rect=rect.intersection(bounds)
				for x in range(rect.position.x,rect.end.x):
					for y in range(rect.position.y,rect.end.y):
						mask[w.key(Vector2i(x,y))]=true
			var other:Vector3=shape[1]; var center:=projection_center(p,other)+Vector2(0,own.y*0.5)
			var half:=Vector2(own.x+other.x,own.y+other.y)*0.5
			var index:=stationary.size()
			stationary.append([p,other])
			if regional and w.expanded_formal_kanto:
				var keys:=grid_keys(projected_bounds(other,p,p)); row_keys.append(keys)
				for bucket_key in keys:
					if not buckets.has(bucket_key): buckets[bucket_key]=[]
					buckets[bucket_key].append(index)
			var projected_rect:=Rect2i(floori((center.x-half.x)/32.0)+1,floori((center.y-half.y)/32.0)+1,0,0)
			projected_rect.end=Vector2i(ceili((center.x+half.x)/32.0),ceili((center.y+half.y)/32.0))
			if bounded: projected_rect=projected_rect.intersection(bounds)
			for x in range(projected_rect.position.x,projected_rect.end.x):
				for y in range(projected_rect.position.y,projected_rect.end.y):
					var cell:=Vector2i(x,y)
					if not w.inside(cell): continue
					var at:=Vector3(cell.x*32.0,cell.y*32.0,0.0)
					var cover:=projection_area(own,at,other,p)
					if cover<=0.0: continue
					var key:String=w.key(cell)
					if not cover_cells.has(key): cover_cells[key]=[]
					cover_cells[key].append([index,cover])
		# Re-evaluate only potentially covered cells with the combined budget.
		# This keeps resource selection and landing reservations in agreement.
		for key in cover_cells:
			if mask.has(key): continue
			var used:=0.0
			for contact in cover_cells[key]:
				var i:int=contact[0]; var amount:float=contact[1]
				used+=amount
				if used>own.z*MAX_BODY_OCCLUSION: mask[key]=true; break
				var b:Array=stationary[i]
				if not existing_cover.has(i):
					var total:=0.0
					var candidates:Array=[]
					if regional and w.expanded_formal_kanto:
						var unique:Dictionary={}
						for bucket_key in row_keys[i]:
							for j in buckets[bucket_key]: unique[j]=true
						candidates=unique.keys(); candidates.sort()
					else: candidates=range(stationary.size())
					for j in candidates:
						if j==i: continue
						var c:Array=stationary[j]
						total+=projection_area(b[1],b[0],c[1],c[0])
					existing_cover[i]=total
				if amount+float(existing_cover[i])>float(b[1].z)*MAX_BODY_OCCLUSION: mask[key]=true; break
	if w.inside(w.player_obstacle):
		if Profiles.flies(a):
			for x in range(-1,2):
				for y in range(-1,2): mask[w.key(w.player_obstacle+Vector2i(x,y))]=true
		else: mask[w.key(w.player_obstacle)]=true
	if w.size_variation_enabled:
		# Actor core is invariant throughout a read-only mask query.
		var core:=core_volume(a)
		if regional and w.expanded_formal_kanto and w.get_meta("exact_biology_solid_mask",true) and (w.bio_stage>=14 and w.bio_stage<=21 or w.get_meta("human_food_mask_scope",false)):
			var terrain:=solid_mask_for_core(w,core)
			if bounded:
				for x in range(bounds.position.x,bounds.end.x):
					for y in range(bounds.position.y,bounds.end.y):
						var k:String=w.key(Vector2i(x,y))
						if terrain.has(k):mask[k]=true
			else:mask.merge(terrain,true)
		else:
			var solid_rows:Array=[]
			if regional and w.expanded_formal_kanto:
				for kind in ["tree","rock","bamboo","structure"]+Entities.More.SOLID:
					for id in w.resource_kind_index.get(kind,[]):
						if w.resources.has(id): solid_rows.append(w.resources[id])
			else: solid_rows=w.resources.values()
			for r in solid_rows:
				if not Entities.solid(r): continue
				var p:Vector2i=w.pos(r.cell)
				var c:=core+Entities.trunk(r)
				var solid_rect:=Rect2i(p.x-ceili(c.x/32.0)+1,p.y-ceili(c.y/32.0)+1,ceili(c.x/32.0)*2-1,ceili(c.y/32.0)*2-1)
				if bounded: solid_rect=solid_rect.intersection(bounds)
				for x in range(solid_rect.position.x,solid_rect.end.x):
					for y in range(solid_rect.position.y,solid_rect.end.y): mask[w.key(Vector2i(x,y))]=true
		for cell in player_collision_cells(w):
			if not w.inside(cell): continue
			var c:=extent+Vector3(10,10,24)
			for x in range(cell.x-ceili(c.x/32.0)+1,cell.x+ceili(c.x/32.0)):
				for y in range(cell.y-ceili(c.y/32.0)+1,cell.y+ceili(c.y/32.0)): mask[w.key(Vector2i(x,y))]=true
		var nx:=maxi(0,ceili((extent.x-16.0)/32.0)); var ny:=maxi(0,ceili((extent.y-16.0)/32.0))
		for x in range(nx):
			for y in range(w.map_height):
				mask[w.key(Vector2i(x,y))]=true; mask[w.key(Vector2i(w.map_width-1-x,y))]=true
		for y in range(ny):
			for x in range(w.map_width):
				mask[w.key(Vector2i(x,y))]=true; mask[w.key(Vector2i(x,w.map_height-1-y))]=true
	if w.size_variation_enabled and not Profiles.flies(a) and a.get("space_ground_reject",[]).size()==2 and w.minute<int(a.get("space_ground_retry",0)):
		mask[w.key(w.pos(a.space_ground_reject))]=true
	if bounded:
		for k in mask.keys():
			if not bounds.has_point(Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))): mask.erase(k)
	return mask
static func destination_mask(w,a:Dictionary)->Dictionary:
	# Capacity is derived from the existing actor's live intent; no second
	# resource stock or persistent occupancy registry. Only approaching
	# resource consumers hold a bounded reservation.
	var mask:Dictionary={}; var extent:=volume(a)
	for b in w.animals.values():
		if b.uid==a.uid or not b.alive: continue
		var intent:Dictionary=b.get("space_destination",{})
		if intent.is_empty() or int(intent.get("until",0))<=w.minute: continue
		var p:Vector2i=w.pos(intent.goal); var span:=extent+volume(b)
		for x in range(p.x-ceili(span.x/32.0)+1,p.x+ceili(span.x/32.0)):
			for y in range(p.y-ceili(span.y/32.0)+1,p.y+ceili(span.y/32.0)):
				mask[w.key(Vector2i(x,y))]=true
	return mask
static func claim(w,a:Dictionary,target:Dictionary)->void:
	var previous:Dictionary=a.get("space_destination",{})
	var goal:Vector2i=target.goal
	var distance:int=w.distance(w.pos(a.cell),goal)
	var progress:int=distance*8+int(a.get("flight_level",0))
	if previous.get("resource","")==target.id and previous.get("goal",[]).size()==2 and w.pos(previous.goal)==goal and int(previous.get("until",0))>w.minute:
		if progress<int(previous.get("progress",int(previous.get("distance",999))*8+int(a.get("flight_level",0)))):
			previous.distance=distance; previous.progress=progress; previous.until=w.minute+30
		return
	a.space_destination={"resource":target.id,"goal":w.xy(goal),"distance":distance,"progress":progress,"until":w.minute+30}
static func release(a:Dictionary)->void:
	a.erase("space_destination")
static func wait(w,a:Dictionary)->void:
	a.space_wait=int(a.get("space_wait",0))+1
	a.activity="fly" if airborne(a) else "rest"
	w.totals.space_waits=int(w.totals.get("space_waits",0))+1
static func landing_route(w,a:Dictionary,r:Dictionary)->bool:
	# Bounded three-dimensional search for an actual resource landing, not
	# just the nearest ground cell. Only the first checked sweep commits.
	# All subsequent edges are predictions against current stationary
	# endpoints and are revalidated on the next five-minute decision.
	if a.has("rt_space") or not airborne(a) or w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	var here:Vector2i=w.pos(a.cell); var band:int=int(a.flight_level)
	var start:=Vector3i(here.x,here.y,band)
	var goals:Dictionary={}
	var mask:=ground_mask(w,a)
	mask.merge(destination_mask(w,a),true)
	var query:Dictionary={"uid":a.uid}
	for p in w.nearby_resource_cells(a,r,true,7,query):
		if w.distance(here,p)>7 or not w.walkable(p) or mask.has(w.key(p)): continue
		if w.continuous_space_enabled and r.kind=="water" and (w.Motor.Contact.search_water_site(w,a,p,query).is_empty() or (a.get("space_rejected_goal",[]).size()==2 and w.pos(a.space_rejected_goal)==p and w.minute<int(a.get("space_goal_retry",0)))): continue
		goals[Vector2i(p)]=true
	if goals.is_empty(): return false
	var live_context:=sweep_context(w,a); var stationary:Array=[]
	for entry in live_context: stationary.append([entry[0],entry[0],entry[0],entry[3],entry[4],false])
	var live_packed:Variant=reusable_body_context(w,live_context)
	var stationary_packed:Variant=reusable_body_context(w,stationary)
	var queue:Array[Vector3i]=[start]; var parents:Dictionary={start:start}; var depths:Dictionary={start:0}
	var index:=0; var finish:=Vector3i(-1,-1,-1)
	while index<queue.size() and index<480:
		var state:Vector3i=queue[index]; index+=1
		var cell:=Vector2i(state.x,state.y)
		var context:Variant=live_packed if state==start else stationary_packed
		var origin:=location(w,a,cell,state.z,true)
		if state.z==0 and goals.has(cell) and permits(w,a,origin,Vector3(cell.x*32.0,cell.y*32.0,0.0),context):
			finish=Vector3i(cell.x,cell.y,-1); parents[finish]=state; break
		if int(depths[state])>=15: continue
		var neighbours:Array[Vector3i]=[]
		if state.z>0: neighbours.append(state+Vector3i(0,0,-1))
		for d in w.DIRS:
			neighbours.append(state+Vector3i(d.x,d.y,0))
			if state.z>0: neighbours.append(state+Vector3i(d.x,d.y,-1))
		if state.z<BANDS-1: neighbours.append(state+Vector3i(0,0,1))
		for next in neighbours:
			if parents.has(next): continue
			var p:=Vector2i(next.x,next.y)
			if w.distance(here,p)>7 or not w.walkable(p,true): continue
			if not permits(w,a,origin,location(w,a,p,next.z,true),context): continue
			parents[next]=state; depths[next]=int(depths[state])+1; queue.append(next)
	if finish.x<0: return false
	var first:=finish
	while parents[first]!=start: first=parents[first]
	var goal:=Vector2i(finish.x,finish.y); var p:=Vector2i(first.x,first.y)
	var from:=location(w,a,here,band,true)
	var dest:=location(w,a,p,maxi(0,first.z),first.z>=0)
	if not permits(w,a,from,dest,live_context): return false
	if w.continuous_space_enabled:
		if not w.Motor.queue_space(w,a,dest,p,maxi(0,first.z),first.z>=0,"fly"): return false
		release(a); claim(w,a,{"id":r.id,"goal":goal})
		w.totals.space_landing_replans=int(w.totals.get("space_landing_replans",0))+1
		return true
	reserve(w,a,from,dest)
	a.cell=w.xy(p); a.erase("rt_position"); a.space_airborne=first.z>=0; a.flight_level=maxi(0,first.z); a.space_wait=0
	a.activity="fly" if a.space_airborne else "rest"
	if p!=here:
		var d:=p-here
		a.direction=2 if d.y>0 else 8 if d.y<0 else 6 if d.x>0 else 4
		w.totals.steps+=1
		if w.region_id(here)!=w.region_id(p):
			w.totals.region_crossings=int(w.totals.get("region_crossings",0))+1
			w.event("region_crossed",a.uid,{"from":w.region_id(here),"to":w.region_id(p),"cell":w.xy(p)})
	elif first.z>=0: w.totals.space_vertical_steps=int(w.totals.get("space_vertical_steps",0))+1
	if first.z<0: w.totals.space_landings=int(w.totals.get("space_landings",0))+1
	release(a)
	claim(w,a,{"id":r.id,"goal":goal})
	w.totals.space_landing_replans=int(w.totals.get("space_landing_replans",0))+1
	return true
static func step(w,a:Dictionary,goal:Vector2i,preferred:Vector2i,action:String,strict_route:bool=false,requested_band:int=-1)->Dictionary:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_step(w, a, goal, preferred, action, strict_route, requested_band)
	var t:=Time.get_ticks_usec()
	var result:Dictionary=_perf_impl_step(w, a, goal, preferred, action, strict_route, requested_band)
	w.perf_add("detail_step",t)
	return result
static func _perf_impl_step(w,a:Dictionary,goal:Vector2i,preferred:Vector2i,action:String,strict_route:bool=false,requested_band:int=-1)->Dictionary:
	if a.has("rt_space") or w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return {}
	var here:Vector2i=w.pos(a.cell); var old_band:int=int(a.get("flight_level",0)); var in_air:=airborne(a)
	var from:=location(w,a,here,old_band,in_air)
	var options:Array=[]
	var history:Array=[]
	var route_goal:Array=a.get("space_route_goal",[])
	if route_goal.size()==2 and w.pos(route_goal)==goal:
		for past in a.get("space_recent",[]): history.append([int(past[0]),int(past[1]),int(past[2]),int(past[3])])
	# Takeoff and altitude-only adjustments use an actual timed step, never
	# teleport to an arbitrary height. A blocked move retains the same UID.
	var bands:Array[int]=[old_band]
	if old_band>0: bands.append(old_band-1)
	if old_band<BANDS-1: bands.append(old_band+1)
	var from_branch:bool=a.attached!=""
	if not in_air:
		bands.assign([0,1,2,3,4] if from_branch else [0,1,2])
	var cells:Array=[preferred]
	var admission:=admission_view(w,a)
	var context:Variant=admission if not admission.is_empty() else reusable_body_context(w,sweep_context(w,a))
	if not strict_route:
		for d in w.DIRS:
			var p:Vector2i=here+d
			if p not in cells and w.walkable(p,true): cells.append(p)
	cells.append(here)
	for p in cells:
		for band in bands:
			if requested_band>=0 and (band!=requested_band or p!=preferred): continue
			if p==here and in_air and band==old_band: continue
			if not in_air and not from_branch and p!=here: continue
			if p!=here and not from_branch and band!=old_band:
				# Near a required landing site, descend while advancing
				# along an actual adjacent swept diagonal. This saves a
				# separate vertical-only tick without skipping a cell.
				if not in_air or p!=preferred or (requested_band<0 and (band>=old_band or w.distance(here,goal)>5)): continue
			if not w.walkable(p,true): continue
			var to:=location(w,a,p,band,true)
			# A branch is not the adjacent logical cell. Permit a genuine
			# diagonal departure into an adjoining air cell only when the
			# entire physical corridor is clear and the swept flight is bounded.
			if from_branch and (from.distance_to(to)>112.0 or Vector2(to.x-from.x,to.y-from.y).length()>48.0): continue
			if not permits(w,a,from,to,context): continue
			# No oscillating detours if the intended step is available.
			var score:float=float(w.distance(p,goal))*4.0+band*(2.2 if w.distance(p,goal)<=5 else 0.9)+(1.5 if p!=preferred else 0.0)
			if in_air and p==here and preferred!=here:
				# An altitude change is useful only if it opens the next
				# horizontal edge. Avoid repeated up/down without travel.
				var next:=location(w,a,preferred,band,true)
				score+=-4.0 if permits(w,a,to,next,context) else 5.0
			var state:Array=[p.x,p.y,band,1]
			score+=history.count(state)*9.0
			options.append({"p":p,"band":band,"score":score,"air":true})
	# A perch may lie outside the four neighbours of its old approach
	# cell. Escape via its real physical neighbourhood, still using the
	# identical sweep and unchanged 112px travel bound.
	if options.is_empty() and from_branch and requested_band<0:
		for p in branch_exit_cells(w,from):
			if not w.walkable(p,true): continue
			for band in bands:
				var to:=location(w,a,p,band,true)
				if Vector2(to.x-from.x,to.y-from.y).length()>48.0 or from.distance_to(to)>112.0: continue
				if not permits(w,a,from,to,context): continue
				options.append({"p":p,"band":band,"score":float(w.distance(p,goal))*4.0+from.distance_to(to)*0.05,"air":true})
	# If all vertical corridors are occupied, a grounded winged actor can
	# step to a free neighbouring takeoff site. No teleport or smaller body.
	if options.is_empty() and not in_air and a.attached=="" and not strict_route and requested_band<0:
		for d in w.DIRS:
			var p:Vector2i=here+d
			var to:=location(w,a,p,0,false)
			if not landing_clear(w,a,p,admission) or not permits(w,a,from,to,context): continue
			var state:Array=[p.x,p.y,0,0]
			options.append({"p":p,"band":0,"score":float(w.distance(p,goal))*4.0+history.count(state)*9.0,"air":false})
	if options.is_empty(): wait(w,a); return {}
	options.sort_custom(func(x,y):return x.score<y.score if x.score!=y.score else x.band<y.band if x.band!=y.band else w.key(x.p)<w.key(y.p))
	var choice:Dictionary=options[0]
	if w.continuous_space_enabled:
		if w.Motor.queue_space(w,a,location(w,a,choice.p,int(choice.band),bool(choice.air)),choice.p,int(choice.band),bool(choice.air),"fly","",-1,{"admission":admission} if not admission.is_empty() else {}):
			if action in ["glide","dive","pull_up","formation_fly","race_fly","chase"]: a.rt_space.motion=action
			a.space_route_goal=w.xy(goal); history.append([here.x,here.y,old_band,1 if in_air else 0])
			while history.size()>8: history.pop_front()
			a.space_recent=history
		return {}
	reserve(w,a,from,location(w,a,choice.p,int(choice.band),bool(choice.air)))
	# The departure's swept receipt has captured the actual fractional
	# ground position. A committed legacy air step may not retain it.
	a.erase("rt_position")
	# A fractional shoreline position belongs to the grounded body only.
	# The verified sweep starts there; once the compatibility takeoff
	# commits, its airborne endpoint is the sole position authority.
	if choice.air or choice.p!=here: a.erase("rt_position")
	if a.attached!="":
		w.detach(a)
		# arrive() can invoke step() directly, without approach() committing
		# its returned cell. Commit the branch exit in either call path.
		a.cell=w.xy(choice.p)
		# A direct arrive() call owns this departure too. Use the same
		# coordinate receipt here and in approach(), exactly once.
		if choice.p!=here:
			w.totals.steps+=1
			if w.region_id(here)!=w.region_id(choice.p):
				w.totals.region_crossings=int(w.totals.get("region_crossings",0))+1
				w.event("region_crossed",a.uid,{"from":w.region_id(here),"to":w.region_id(choice.p),"cell":w.xy(choice.p)})
		a.activity="fly"
		choice["branch_exit"]=true
	a.space_airborne=choice.air; a.flight_level=int(choice.band); a.space_wait=0
	a.space_route_goal=w.xy(goal)
	history.append([here.x,here.y,old_band,1 if in_air else 0])
	while history.size()>8: history.pop_front()
	a.space_recent=history
	if choice.p==here:
		a.activity="fly"; w.totals.space_vertical_steps=int(w.totals.get("space_vertical_steps",0))+1
	return choice
static func arrive(w,a:Dictionary,p:Vector2i,keep_air:bool=false)->bool:
	if not w.get_meta("detailed_perf",false):
		return _perf_impl_arrive(w, a, p, keep_air)
	var t:=Time.get_ticks_usec()
	var result:bool=_perf_impl_arrive(w, a, p, keep_air)
	w.perf_add("detail_arrive",t)
	return result
static func _perf_impl_arrive(w,a:Dictionary,p:Vector2i,keep_air:bool=false)->bool:
	if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): return false
	if w.pos(a.cell)!=p: return false
	if not w.spatial_motion_enabled: return true
	if not Profiles.flies(a):
		if a.attached!="":
			descend_branch(w,a); return false
		if a.has("rt_position"):
			if w.continuous_ground_enabled:
				w.Motor.queue_ground(w,a,p,"crawl"); return false
			var from:=location(w,a,p,0,false); var to:=Vector3(p.x*32.0,p.y*32.0,0.0)
			if w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute or not permits(w,a,from,to): return false
			reserve(w,a,from,to); a.erase("rt_position"); return false
		return true
	if w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute: return false
	if keep_air:
		if airborne(a): return true
		step(w,a,p,p,"fly",true); return false
	if a.attached!="":
		step(w,a,p,p,"fly",true); return false
	if not airborne(a):
		if w.continuous_ground_enabled and a.has("rt_position"):
			w.Motor.queue_ground(w,a,p,"crawl"); return false
		return landing_clear(w,a,p)
	var band:int=int(a.get("flight_level",0))
	var from:=location(w,a,p,band,true)
	if band>0:
		if permits(w,a,from,location(w,a,p,band-1,true)):
			if w.continuous_space_enabled:
				w.Motor.queue_space(w,a,location(w,a,p,band-1,true),p,band-1,true,"fly"); return false
			reserve(w,a,from,location(w,a,p,band-1,true))
			a.flight_level=band-1; a.activity="fly"; w.totals.space_vertical_steps=int(w.totals.get("space_vertical_steps",0))+1
		else: wait(w,a)
		return false
	if not landing_clear(w,a,p) or not permits(w,a,from,location(w,a,p,0,false)):
		wait(w,a); return false
	if w.continuous_space_enabled:
		w.Motor.queue_space(w,a,location(w,a,p,0,false),p,0,false,"fly"); return false
	a.space_airborne=false; a.flight_level=0; a.space_wait=0
	reserve(w,a,from,location(w,a,p,0,false))
	w.totals.space_landings=int(w.totals.get("space_landings",0))+1
	return true
static func valid(a:Dictionary)->bool:
	if a.has("space_ground_reject") or a.has("space_ground_retry"):
		if not a.get("space_ground_reject") is Array or a.space_ground_reject.size()!=2: return false
		for v in a.space_ground_reject+[a.get("space_ground_retry")]:
			if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(float(v)) or v<0: return false
	if a.has("corpse_height"):
		var h:Variant=a.corpse_height
		if a.alive or a.is_egg or not Profiles.get_profile(a).get("mobile",false) or a.attached!="" or not (h is int or h is float) or not is_finite(float(h)) or h<=0.0 or h>36.0+(BANDS-1)*HEIGHT_PX: return false
	if a.has("space_airborne") and not a.space_airborne is bool: return false
	if a.has("space_wait"):
		var n:Variant=a.space_wait
		if not (n is float or n is int) or not is_finite(float(n)) or n<0 or n!=floor(float(n)): return false
	if bool(a.get("space_airborne",false)) and (not Profiles.air_support(a) or not a.alive or a.hp<=0 or a.attached!=""): return false
	if bool(a.get("space_airborne",false)) and not Profiles.flies(a) and not a.has("rt_air"): return false
	if a.has("space_destination"):
		var intent:Variant=a.space_destination
		if not intent is Dictionary or not intent.get("resource") is String or not intent.get("goal") is Array or intent.goal.size()!=2: return false
		for v in intent.goal+[intent.get("distance"),intent.get("until")]:
			if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(float(v)) or v<0: return false
		if intent.has("progress") and (not (intent.progress is int or intent.progress is float) or not is_finite(float(intent.progress)) or intent.progress<0 or intent.progress!=floor(float(intent.progress))): return false
	if a.has("space_recent"):
		if not a.space_recent is Array or a.space_recent.size()>8: return false
		for state in a.space_recent:
			if not state is Array or state.size()!=4: return false
			for v in state:
				if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(float(v)) or v<0: return false
			if int(state[2])>=BANDS or int(state[3])>1: return false
	return true
