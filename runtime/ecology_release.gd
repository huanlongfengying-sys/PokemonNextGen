extends RefCounted
## Main-world save mode guard, outside the ecological rule engine.
## A release switch is not a license to reinterpret an existing save.
const STABLE:="stable"
const SPATIAL:="spatial-v1"
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")

static func saved_mode(snapshot:Dictionary)->String:
	var explicit_spatial:=false
	var ecology:Variant=snapshot.get("ecology",{})
	if ecology is Dictionary and ecology.get("animals") is Dictionary:
		if ecology.get("size_variation_enabled",false)==true: explicit_spatial=true
		for a in ecology.animals.values():
			if a is Dictionary and (a.has("space_airborne") or a.has("space_destination") or a.has("space_recent")):
				explicit_spatial=true; break
	if snapshot.has("ecology_space_mode"):
		var mode:Variant=snapshot.ecology_space_mode
		if mode==STABLE and explicit_spatial: return "invalid"
		return str(mode) if mode in [STABLE,SPATIAL] else "invalid"
	# Existing untagged QA/legacy archives remain readable. Explicit
	# spatial state is evidence that the archive cannot use legacy motion.
	return SPATIAL if explicit_spatial else STABLE

static func mode(w)->String:
	return SPATIAL if w.spatial_motion_enabled else STABLE

static func promote(w)->bool:
	# Only migrate presentation-independent movement ownership. Do not
	# rearrange bodies, advance time, alter needs, consume or grant goods.
	# If a legacy arrangement is already intersecting, keep that save on
	# the stable engine until it reaches a valid configuration.
	if w.spatial_motion_enabled: return true
	# Active sessions have their own already accepted geometry and targets.
	# Preserve them on the old engine rather than reinterpret their contract.
	if not w.duels.is_empty() or not w.activities.is_empty(): return false
	for group in w.tribes.values():
		if not group.get("mission",{}).is_empty(): return false
	for a in w.animals.values():
		if not a.get("courtship",{}).is_empty(): return false
	var bodies:Array=[]
	for a in w.animals.values():
		if not w.visible_body(a): continue
		var air:bool=Profiles.airborne(a)
		var band:int=int(a.get("flight_level",0)) if air else 0
		var p:=Space.location(w,a,w.pos(a.cell),band,air)
		for other in bodies:
			if Space.overlaps(a,p,other.actor,other.position) or Space.projected_overlap(a,p,other.actor,other.position): return false
		bodies.append({"actor":a,"position":p,"air":air,"band":band})
	# Pairwise clearance alone misses several smaller simultaneous covers.
	for entry in bodies:
		var others:Array=[]
		for other in bodies:
			if other.actor.uid==entry.actor.uid: continue
			var p:Vector3=other.position
			others.append([p,p,p,Vector3.ZERO,Space.projection_body(other.actor),false])
		if not Space.projection_permits(entry.actor,entry.position,entry.position,others): return false
	for entry in bodies:
		var a:Dictionary=entry.actor
		a.space_airborne=entry.air; a.flight_level=entry.band
	w.spatial_motion_enabled=true
	return true

static func can_open(snapshot:Dictionary,requested:bool,requested_size:bool=true,requested_rt:bool=false,requested_ground:bool=false,requested_space:bool=false)->bool:
	var actual:=saved_mode(snapshot)
	var ecology:Variant=snapshot.get("ecology",{})
	if ecology is Dictionary and ecology.get("size_variation_enabled",false)==true and not requested_size: return false
	if ecology is Dictionary and ecology.get("realtime_combat_enabled",false)==true and (not requested_rt or not requested_size or not requested): return false
	if ecology is Dictionary and ecology.get("continuous_ground_enabled",false)==true and not requested_ground: return false
	if ecology is Dictionary and ecology.get("continuous_space_enabled",false)==true and not requested_space: return false
	if ecology is Dictionary and ecology.get("duels",{}) is Dictionary:
		for d in ecology.get("duels",{}).values():
			if d is Dictionary and d.get("phase")=="realtime" and d.get("rt",{}).get("resource","")!="stamina-v1": return false
	return actual!= "invalid" and (actual!=SPATIAL or requested)
static func promote_size(w,player_cell:Vector2i=Vector2i(-1,-1))->bool:
	if w.size_variation_enabled: return true
	if not w.spatial_motion_enabled or not w.duels.is_empty() or not w.activities.is_empty(): return false
	for g in w.tribes.values():
		if not g.get("mission",{}).is_empty(): return false
	for a in w.animals.values():
		if not a.get("courtship",{}).is_empty(): return false
	# Nominal legacy bodies remain nominal. No draws, relocations, or
	# material grants are permitted during the promotion check.
	w.size_variation_enabled=true
	var legal:=true
	for a in w.animals.values():
		if not w.visible_body(a): continue
		var p:=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
		if not Space.solid_clear(w,a,p,p) or Space.collision_count(w,a,p,true)>0: legal=false; break
		if a.attached!="" and (not a.has("branch_slot") or not Space.branch_load_clear(w,a,w.resources[a.attached],w.branch_slot(a))): legal=false; break
	if legal and w.inside(player_cell): legal=Space.player_clear(w,player_cell,player_cell)
	if not legal: w.size_variation_enabled=false
	return legal
