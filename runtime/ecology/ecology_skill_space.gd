extends RefCounted
## Showdown MIT Phantom Force's paid preparation / invulnerability /
## completion lifecycle, adapted to continuous ground combat.
## Endpoint checks reuse the original spatial owner. No new HP or SP pool.
const M=preload("res://runtime/ecology/ecology_motor.gd")
const S=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const MODES=["toward","away","left","right"]
const MAX_DISTANCE=96
const MAX_PHASE=48
static func compile(raw:Variant)->Dictionary:
	if not raw is Dictionary or raw.size()!=3 or raw.get("direction") not in MODES or not S.integer(raw.get("distance")) or raw.distance<16 or raw.distance>MAX_DISTANCE or int(raw.distance)%8!=0 or not S.integer(raw.get("phase")) or raw.phase<0 or raw.phase>MAX_PHASE: return {}
	return {"direction":raw.direction,"distance":int(raw.distance),"phase":int(raw.phase)}
static func energy_permits(p:Dictionary)->bool:
	var mix:Dictionary=p.get("mix",{})
	return int(mix.get("PSYCHIC",0))+int(mix.get("GHOST",0))>=50 and (int(p.get("space",{}).get("phase",0))==0 or int(mix.get("GHOST",0))>=50)
static func phased_motor(m:Dictionary)->bool:
	var p:Dictionary=m.get("attack",{}).get("program",{})
	return m.get("phase")=="dash" and p.get("carrier")=="self_space" and int(p.get("space",{}).get("phase",0))>int(m.get("age",0))
static func phased(w,a:Dictionary)->bool:
	var session:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	return phased_motor(session.get("rt",{}).get("motors",{}).get(a.uid,{}))
static func ready(w,s:Dictionary,a:Dictionary,p:Dictionary)->bool:
	return w.spatial_motion_enabled and not s.has("cave") and not s.get("airborne_combat",false) and (not s.get("group",false) or s.get("hostile",false) and int(p.get("space",{}).get("phase",0))==0) and not a.has("underground") and w.Defense.grounded(a) and not w.Profiles.aquatic_resident(a) and not s.rt.has("grip") and energy_permits(p)
static func vector(direction:String,h:Vector2)->Vector2:
	match direction:
		"away": return -h
		"left": return h.rotated(-PI/2.0)
		"right": return h.rotated(PI/2.0)
	return h
## Like safe target teleport, test the destination, not the traversed line.
## The original body remains reserved during phase; it is never duplicated.
static func destination(w,a:Dictionary,from:Vector2,h:Vector2,p:Dictionary)->Variant:
	var direction:=vector(p.space.direction,h)
	for d in range(int(p.space.distance),15,-8):
		var to:=M.unpack(M.pack(from+direction*float(d)))
		var cell:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
		if not w.inside(cell) or not w.walkable(cell) or w.region_id(cell)!=w.region_id(w.pos(a.cell)): continue
		if w.inside(w.player_obstacle) and Vector2(cell-w.player_obstacle).length()<1.5: continue
		var point:=Vector3(to.x,to.y,0)
		if w.SpatialMotion.solid_clear(w,a,point,point) and w.SpatialMotion.collision_count(w,a,point,true)==0: return to
	return null
static func apply(w,s:Dictionary,a:Dictionary,m:Dictionary)->Dictionary:
	var p:Dictionary=m.attack.program
	if not ready(w,s,a,p) or not S.valid_cost(m.attack,p.base) or int(m.age)<maxi(1,int(p.space.phase)): return {}
	var from:=M.point(a); var heading:=M.unpack(m.heading)
	var to:Variant=destination(w,a,from,heading,p)
	if to==null: return {}
	var cell:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	a.cell=w.xy(cell)
	if to.distance_to(Vector2(cell)*32.0)<0.0005: a.erase("rt_position")
	else: a.rt_position=M.pack(to)
	# A discontinuous move is not walking: no false footprint or path
	# receipt and no separate locomotion charge.
	return {"from":M.pack(from),"to":M.pack(to),"heading":M.pack(heading),"age":int(m.age)}
static func valid_proof(w,p:Dictionary,x:Variant,source:Vector2)->bool:
	if not x is Dictionary or x.size()!=4 or not M.valid_pair(x.get("from"),maxf(w.map_width,w.map_height)*32.0) or not M.valid_pair(x.get("to"),maxf(w.map_width,w.map_height)*32.0) or not M.valid_pair(x.get("heading"),1.0) or not S.integer(x.get("age")) or x.age!=maxi(1,int(p.space.phase)): return false
	var h:=M.unpack(x.heading); var from:=M.unpack(x.from); var to:=M.unpack(x.to)
	if absf(h.length()-1.0)>0.001 or source.distance_to(to)>0.002: return false
	var d:=from.distance_to(to); var dir:=vector(p.space.direction,h)
	if d<15.998 or d>float(p.space.distance)+0.002 or (to-from).distance_to(dir*d)>0.003 or absf((float(p.space.distance)-d)/8.0-roundf((float(p.space.distance)-d)/8.0))>0.001: return false
	var a:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0)); var b:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	return w.inside(a) and w.inside(b) and w.region_id(a)==w.region_id(b)
static func valid_history(duels:Dictionary,events:Array)->bool:
	var active:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="rt_move_released" and d.get("program",{}).get("carrier")=="self_space":
			if active.has(e.uid): return false
			active[e.uid]=d
		elif e.kind=="hit" and active.has(e.uid) and int(active[e.uid].program.space.phase)>0: return false
		elif e.kind=="battle_action" and active.has(e.uid):
			var original:Dictionary=active[e.uid]
			if original.session==d.session and int(original.attack)==int(d.get("rt",{}).get("attack",-1)):
				active.erase(e.uid)
	for uid in active:
		var d:Dictionary=active[uid]; var m:Dictionary=duels.get(d.session,{}).get("rt",{}).get("motors",{}).get(uid,{})
		var p:Dictionary=m.get("attack",{})
		if p.get("id")!=d.attack or p.get("start")!=d.tick or p.get("origin",[]).slice(0,2)!=d.space_origin or m.get("heading")!=d.space_heading: return false
	for session in duels.values():
		for uid in session.get("rt",{}).get("motors",{}):
			var m:Dictionary=session.rt.motors[uid]; var p:Dictionary=m.attack
			if p.get("program",{}).get("carrier")=="self_space" and not active.has(uid) and events.size()<500: return false
	return true
