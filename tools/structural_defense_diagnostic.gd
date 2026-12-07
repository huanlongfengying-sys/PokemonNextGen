extends "res://runtime/ecology/ecology_defense.gd"
static func reject(line:int,a:Dictionary)->bool:
	print("DEFENSE_REJECT ",line," uid=",a.uid," defense=",a.get("defense",{}));return false
static func valid(w,a:Dictionary,actors:Dictionary,resources:Dictionary,now:int)->bool:
	if not a.has("defense"): return true
	if not Profiles.mobile(a): return reject(267,a)
	var d:Variant=a.defense
	if not d is Dictionary or d.get("kind") not in ["player","hit","predator","enemy","competition"] or d.get("phase") not in ["flee","hidden","counter"] or not d.get("source") is String or not d.get("refuge") is String or not d.get("countered") is bool: return reject(269,a)
	if not w.Combat.integral(d.get("last_seen")) or d.last_seen<0 or d.last_seen>now or not d.get("cell") is Array or d.cell.size()!=2 or not w.Combat.integral(d.cell[0]) or not w.Combat.integral(d.cell[1]) or not w.inside(w.pos(d.cell)): return reject(270,a)
	if d.has("origin") and (not d.origin is Array or d.origin.size()!=2 or not w.Combat.integral(d.origin[0]) or not w.Combat.integral(d.origin[1]) or not w.inside(w.pos(d.origin))): return reject(271,a)
	if d.kind=="player" and d.source!="player": return reject(272,a)
	if d.kind in ["hit","predator","enemy","competition"] and (d.source==a.uid or not actors.has(d.source)): return reject(273,a)
	if d.kind=="competition" and w.Competition.recent(a,"competition_yielded",d.source,now,180).is_empty(): return reject(274,a)
	if d.kind in ["predator","enemy"] and not natural_enemy(a,actors[d.source]): return reject(275,a)
	if d.refuge!="":
		if not resources.has(d.refuge): return reject(277,a)
		var r:Dictionary=resources[d.refuge]
		if r.kind=="tree":
			if not w.Combat.integral(d.get("canopy_slot")) or not Habitat.fits_canopy(a,r,int(d.canopy_slot)) or not d.get("canopy_goal") is Array or d.canopy_goal.size()!=2 or not w.Combat.integral(d.canopy_goal[0]) or not w.Combat.integral(d.canopy_goal[1]) or not w.inside(w.pos(d.canopy_goal)) or w.distance(w.pos(d.canopy_goal),w.pos(r.cell))!=1: return reject(280,a)
			if d.phase=="hidden" and (a.attached!=r.id or a.uid not in r.occupants or int(a.get("branch_slot",-1))!=int(d.canopy_slot) or a.has("rt_space") or a.has("rt_walk") or a.activity!="hide"): return reject(281,a)
		elif r.kind not in ["grass","shrub","reed","moss","litter"] or not Habitat.fits_cover(a,r): return reject(282,a)
		elif d.phase=="hidden" and (a.cell!=r.cell or not grounded(a) or a.activity!="hide" or Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.01): return reject(283,a)
	elif d.phase=="hidden": return reject(284,a)
	if d.phase=="counter" and (d.kind not in ["hit","enemy","predator"] or not d.countered): return reject(285,a)
	return true
