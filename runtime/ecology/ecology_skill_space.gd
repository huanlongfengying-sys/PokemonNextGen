extends RefCounted
## Showdown MIT Phantom Force's paid preparation / invulnerability /
## completion lifecycle, adapted to continuous ground combat.
## Endpoint checks reuse the original spatial owner. No new HP or SP pool.
const M=preload("res://runtime/ecology/ecology_motor.gd")
const S=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const MODES=["toward","away","left","right"]
const MAX_DISTANCE=96
const MAX_PHASE=48
const MEDIUM_MOVES=["DIG","DIVE","FLY","BOUNCE"]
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
	var j:Dictionary=a.get("rt_space",{})
	return (j.get("action")=="skill_medium" and float(j.point[2])< -1.0) or phased_motor(session.get("rt",{}).get("motors",{}).get(a.uid,{}))
static func medium_offer(w,s:Dictionary,a:Dictionary,move:String)->Array:
	if not w.environment_enabled or not w.continuous_space_enabled or not s.get("spatial_bout",false) or not w.Defense.grounded(a) or s.rt.has("grip") or w.Realtime.Secondary.escape_locked(w,s,a.uid):return []
	var at:Vector3=M.point3(w,a);var cell:Vector2i=w.pos(a.cell)
	if absf(at.z)>0.001 or Vector2(at.x,at.y).distance_to(Vector2(cell)*32)>0.001:return []
	var depth:=M.medium_depth(a,move)
	if depth<=0 or depth>96:return []
	if move=="DIG":
		if not w.Entities.can_dig(w,cell):return []
	elif move=="DIVE":
		if not w.Entities.liquid_at(w,cell) or w.Entities.water_depth(w,cell)<2 or float(w.Entities.water_column(w,cell))<depth:return []
	elif move in ["FLY","BOUNCE"]:
		if w.Realtime.Program.EnvironmentSkill.forced_ground(s,a.uid) or not M.clear3(w,a,at,at+Vector3(0,0,depth)):return []
	else:return []
	return M.route3(w,a,at,at,move,"skill_medium",w.resources)
static func medium_begin(w,s:Dictionary,a:Dictionary,m:Dictionary,route:Array)->void:
	var move:String=m.attack.program.base
	a.rt_space={"from":route[0].duplicate(),"to":route[-1].duplicate(),"point":route[0].duplicate(),"route":route.duplicate(true),"leg":1,"velocity":0.0,"cell":a.cell.duplicate(),"band":0,"air":false,"tree":"","slot":-1,"host":move,"action":"skill_medium","blocked":0,"returning":false,"skill_session":s.id,"skill_attack":m.attack.id};w.note_motion_change(a.uid)
	if move=="DIG":w.Entities.disturb(w,w.pos(a.cell),8)
	m.attack.medium={"route":route.duplicate(true),"completed":false}
static func medium_step(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	var j:Dictionary=a.get("rt_space",{})
	if j.get("action")!="skill_medium":return false
	var paid:bool=not m.attack.is_empty() and m.attack.has("medium") and int(m.attack.id)==int(j.skill_attack)
	if not paid:
		m.stun=maxi(0,int(m.stun)-1);m.velocity=[0.0,0.0];m.air_velocity=[0.0,0.0,0.0]
		return true
	if s.rt.ending!="" or m.stun>0 or w.Realtime.StatusSkill.immobile(a) or w.Realtime.Secondary.flinching(s,m):
		if int(j.leg)==1 and not j.returning:M.cancel_navigation(a)
		w.Realtime.resolve(w,s,a,b,m,"interrupted");return true
	var old_leg:int=j.leg
	M.advance_space(w,a)
	m.age+=1;m.velocity=[0.0,0.0];m.air_velocity=[0.0,0.0,0.0]
	if not a.has("rt_space"):
		if old_leg==2 and not j.returning:
			m.attack.medium.completed=true
			m.age=0
			w.Realtime.SpatialBout.aim(w,a,b,m)
		else:w.Realtime.resolve(w,s,a,b,m,"blocked")
	return true
static func valid_medium(p:Variant,move:String)->bool:
	if not p is Dictionary or p.size()!=2 or not p.get("completed") is bool or not p.get("route") is Array or p.route.size()!=3:return false
	if not p.route.all(func(x):return M.valid_triple(x,10000000.0)):return false
	var f:=M.unpack3(p.route[0]);var d:=M.unpack3(p.route[1]);var t:=M.unpack3(p.route[2])
	return move in MEDIUM_MOVES and f==t and f.z==0 and d.x==f.x and d.y==f.y and (d.z>0 and d.z<=48 if move in ["FLY","BOUNCE"] else d.z<0 and d.z>=(-96 if move=="DIG" else -16))
static func valid_medium_side(p:Variant,z:float)->bool:
	if not p is Dictionary or p.size()!=3 or not p.has("move"):return false
	return valid_medium({"route":p.get("route"),"completed":p.get("completed")},p.move) and not p.completed and z<0.0 and z>=float(p.route[1][2])-0.001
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
## Atomic exchange of two real bodies. Check both endpoints against
## the shared stationary geometry with the partner excluded, before publishing.
static func swap_ground(w,s:Dictionary,a:Dictionary,b:Dictionary)->Dictionary:
	if not w.spatial_motion_enabled or not w.Defense.grounded(a) or not w.Defense.grounded(b) or a.has("rt_air") or b.has("rt_air") or a.has("rt_space") or b.has("rt_space") or a.has("underground") or b.has("underground") or w.Realtime.Grip.caught(s,a.uid) or w.Realtime.Secondary.escape_locked(w,s,a.uid) or w.Realtime.Secondary.escape_locked(w,s,b.uid):return {}
	var bm:Dictionary=s.rt.motors[b.uid]
	if bm.phase in ["windup","dash"] or not bm.attack.is_empty():return {}
	var x:=M.point(a);var y:=M.point(b)
	if x.distance_to(y)>128.0 or x.distance_to(y)<0.01:return {}
	var ac:=Vector2i(roundi(x.x/32),roundi(x.y/32));var bc:=Vector2i(roundi(y.x/32),roundi(y.y/32))
	if w.region_id(ac)!=w.region_id(bc) or not w.Entities.surface_passable(w,a,bc) or not w.Entities.surface_passable(w,b,ac):return {}
	var ax:=Vector3(x.x,x.y,0);var by:=Vector3(y.x,y.y,0)
	for pair in [[a,ax,by,b],[b,by,ax,a]]:
		var actor:Dictionary=pair[0];var at:Vector3=pair[1];var to:Vector3=pair[2]
		if not w.SpatialMotion.solid_clear(w,actor,to,to):return {}
		var context:Array=[]
		var own:Vector3=w.SpatialMotion.cached_shape(w,actor)[0]
		for uid in w.animals:
			if uid in [a.uid,b.uid] or not w.visible_body(w.animals[uid]):continue
			var other:Dictionary=w.animals[uid]
			var op:Vector3=M.point3(w,other);var shape:Array=w.SpatialMotion.cached_shape(w,other)
			context.append([op,op,op,own+Vector3(shape[0]),shape[1],false])
		if not w.SpatialMotion.projection_permits(actor,to,to,context):return {}
		for uid in w.animals:
			if uid in [a.uid,b.uid] or not w.visible_body(w.animals[uid]):continue
			var other:Dictionary=w.animals[uid]
			if w.SpatialMotion.overlaps(actor,to,other,M.point3(w,other)):return {}
	if w.SpatialMotion.overlaps(a,by,b,ax):return {}
	# Both checks preceded this synchronous commit. No movement charge
	# beyond the paid spatial action, no duplicated body or fake walking.
	for pair in [[a,y,bc],[b,x,ac]]:
		var actor:Dictionary=pair[0];var to:Vector2=pair[1];var cell:Vector2i=pair[2]
		actor.cell=w.xy(cell)
		if to.distance_to(Vector2(cell)*32.0)<0.0005:actor.erase("rt_position")
		else:actor.rt_position=M.pack(to)
		s.rt.motors[actor.uid].velocity=[0.0,0.0]
		if not w.motion_grid.is_empty():w.SpatialMotion.grid_update(w,w.motion_grid,actor)
	return {"uid":b.uid,"source_from":M.pack(x),"ally_from":M.pack(y),"source_to":M.pack(y),"ally_to":M.pack(x)}
static func valid_swap(p:Dictionary)->bool:
	if p.size()!=5:return false
	for k in ["source_from","ally_from","source_to","ally_to"]:
		if not M.valid_pair(p.get(k),1000000.0):return false
	return p.source_from==p.ally_to and p.ally_from==p.source_to and M.unpack(p.source_from).distance_to(M.unpack(p.ally_from))>0.01 and M.unpack(p.source_from).distance_to(M.unpack(p.ally_from))<=128.001
static func valid_proof(w,p:Dictionary,x:Variant,source:Vector2)->bool:
	if not x is Dictionary or x.size()!=4 or not M.valid_pair(x.get("from"),maxf(w.map_width,w.map_height)*32.0) or not M.valid_pair(x.get("to"),maxf(w.map_width,w.map_height)*32.0) or not M.valid_pair(x.get("heading"),1.0) or not S.integer(x.get("age")) or x.age!=maxi(1,int(p.space.phase)): return false
	var h:=M.unpack(x.heading); var from:=M.unpack(x.from); var to:=M.unpack(x.to)
	if absf(h.length()-1.0)>0.001 or source.distance_to(to)>0.002: return false
	var d:=from.distance_to(to); var dir:=vector(p.space.direction,h)
	if d<15.998 or d>float(p.space.distance)+0.002 or (to-from).distance_to(dir*d)>0.003 or absf((float(p.space.distance)-d)/8.0-roundf((float(p.space.distance)-d)/8.0))>0.001: return false
	var a:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0)); var b:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	return w.inside(a) and w.inside(b) and w.region_id(a)==w.region_id(b)
static func valid_history(duels:Dictionary,events:Array)->bool:
	var medium:Dictionary={};var reached:Dictionary={};var emerged:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="rt_move_released" and d.get("move") in MEDIUM_MOVES:
			var k:String=d.session+"|"+e.uid+"|"+str(int(d.attack))
			if medium.has(k) or not valid_medium(d.get("medium"),d.move) or d.medium.completed:return false
			medium[k]=d
		elif e.kind in ["skill_medium_depth","skill_medium_emerged"]:
			var k:String=d.session+"|"+e.uid+"|"+str(int(d.attack));var r:Dictionary=medium.get(k,{})
			if r.is_empty() or r.move!=d.move:return false
			if e.kind=="skill_medium_depth":
				if reached.has(k) or M.unpack3(d.point).distance_to(M.unpack3(r.medium.route[1]))>0.001:return false
				reached[k]=true
			else:
				if emerged.has(k) or M.unpack3(d.point).distance_to(M.unpack3(r.medium.route[0]))>0.001 or d.completed and not reached.has(k):return false
				emerged[k]=d.completed
		elif e.kind in ["battle_action","hit"] and d.get("move") in MEDIUM_MOVES:
			var k:String=d.session+"|"+(e.uid if e.kind=="battle_action" else d.attacker)+"|"+str(int(d.rt.attack));var r:Dictionary=medium.get(k,{})
			var p:Dictionary=d.rt.get("medium",{})
			if r.is_empty() or not valid_medium(p,d.move) or JSON.stringify(p.route)!=JSON.stringify(r.medium.route) or p.completed!=emerged.get(k,false) or (e.kind=="hit" and not p.completed):return false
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
