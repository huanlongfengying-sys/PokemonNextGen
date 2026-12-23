extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## MINIMIZE is a temporary geometry transform, not a hereditary mutation.
## Weight, nutritional demand, meat yield and IV/EV remain unchanged.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const DURATION=30
const ID="CAPABILITY_MORPH"
const MAX_FACTOR=180
const REPLICA_UNITS=2100
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
static func compile(v:Variant)->Dictionary:
	if not v is Dictionary or v.size()!=2+(1 if v.has("axes") else 0)+(1 if v.has("parts") else 0)+(1 if v.has("replicas") else 0) or not Stamina.integer(v.get("factor")) or not Stamina.integer(v.get("duration")):return {}
	if v.factor<70 or v.factor>MAX_FACTOR or int(v.factor)%5!=0 or v.duration<5 or v.duration>30 or int(v.duration)%5!=0:return {}
	var out:Dictionary={"factor":int(v.factor),"duration":int(v.duration)}
	if v.has("axes"):
		if v.factor!=100 or not v.axes is Array or v.axes.size()!=3 or not v.axes.all(func(n):return Stamina.integer(n) and n>=70 and n<=MAX_FACTOR and int(n)%5==0) or v.axes.all(func(n):return n==v.axes[0]):return {}
		out.axes=v.axes.map(func(n):return int(n))
	elif v.factor==100 and not v.has("parts") and not v.has("replicas"):return {}
	if v.has("parts"):
		if not v.parts is Dictionary or v.parts.is_empty() or v.parts.size()>4:return {}
		var parts:Dictionary={}
		for part in v.parts:
			if part not in preload("res://runtime/ecology/ecology_skill_operations.gd").BODY_PARTS:return {}
			var row:Variant=v.parts[part]
			if not row is Array or row.size()!=2 or not Stamina.integer(row[0]) or row[0]<1 or row[0]>4 or not Stamina.integer(row[1]) or row[1]<70 or row[1]>180 or int(row[1])%5!=0:return {}
			parts[part]=[int(row[0]),int(row[1])]
		out.parts=parts
	if v.has("replicas"):
		if not Stamina.integer(v.replicas) or v.replicas<1 or v.replicas>2 or v.factor!=100 or v.has("axes") or v.has("parts"):return {}
		out.replicas=int(v.replicas)
	return out
static func valid_factor(v:Variant)->bool:
	return Stamina.integer(v) and (v==100 or v>=70 and v<=85 or v>=70 and v<=MAX_FACTOR and int(v)%5==0)
static func matches(p:Dictionary,program:Dictionary)->bool:
	if p.get("move")!=program.get("base") or p.get("mix")!=program.get("mix"):return false
	if p.move=="MINIMIZE":return p.factor==factor(program.mix)
	var design:Dictionary={"factor":p.factor,"duration":p.duration}
	if p.has("axes"):design.axes=p.axes
	if p.has("parts"):design.parts=p.parts
	if p.has("replicas"):design.replicas=p.replicas
	return compile(program.get("morph"))==compile(design)
static func factor(mix:Dictionary)->int:
	return 85-floori(float(mix.get("NORMAL",0))*0.15)
static func apply(w,s:Dictionary,a:Dictionary,m:Dictionary)->Dictionary:
	var program:Dictionary=m.attack.program;var move:String=program.base
	if a.has("body_shape") or a.has("dynamax_scale") or a.is_egg or not a.alive or a.hp<=0 or a.has("underground") or not w.Defense.grounded(a) or not Stamina.valid_cost(m.attack,move): return {}
	var design:=compile(program.get("morph")) if move==ID else {"factor":factor(program.mix),"duration":DURATION}
	if design.is_empty() or move not in [ID,"MINIMIZE"]:return {}
	var p:Dictionary={"move":move,"factor":design.factor,"mix":program.mix.duplicate(),"started":w.minute,"until":w.minute+int(design.duration),"session":s.id,"attack":int(m.attack.id)}
	if move==ID:p.duration=design.duration
	if design.has("axes"):p.axes=design.axes
	if design.has("parts"):p.parts=design.parts
	if design.has("replicas"):
		if a.has("projection") or a.species_id=="HUMAN" or w.Profiles.aquatic_resident(a):return {}
		var ids:=project(w,s,a,p,int(design.replicas))
		if ids.is_empty():return {}
		p.replicas=design.replicas;p.projected=ids
	if int(p.factor)>100 or p.has("axes"):
		var probe:Dictionary=a.duplicate(false);probe.body_shape=p
		var at:=Motor.point3(w,a)
		if not w.SpatialMotion.solid_clear(w,probe,at,at) or w.SpatialMotion.collision_count(w,probe,at,true)>0:return {}
	a.body_shape=p.duplicate(true)
	return p
static func valid(p:Variant,minute:int)->bool:
	if not p is Dictionary or p.get("move") not in ["MINIMIZE",ID] or p.size()!=((8+(1 if p.has("axes") else 0)+(1 if p.has("parts") else 0)+(2 if p.has("replicas") else 0)) if p.move==ID else 7) or not p.get("mix") is Dictionary or not p.get("session") is String or not p.session.begins_with("spar:"): return false
	for k in ["factor","started","until","attack"]:
		if not Stamina.integer(p.get(k)): return false
	var raw:Dictionary={"factor":p.factor,"duration":p.get("duration")}
	if p.has("axes"):raw.axes=p.axes
	if p.has("parts"):raw.parts=p.parts
	if p.has("replicas"):
		raw.replicas=p.replicas
		if not p.get("projected") is Array or p.projected.size()!=p.replicas or not p.projected.all(func(uid):return uid is String and uid.begins_with("wild:caterpie:")):return false
		if p.projected.size()==2 and p.projected[0]==p.projected[1]:return false
	var design:Dictionary=compile(raw) if p.move==ID else {"factor":factor(p.mix),"duration":DURATION}
	if design.is_empty() or p.factor!=design.factor or p.started<0 or p.started>minute or p.until!=p.started+int(design.duration) or p.attack<1 or p.attack>2147483647:return false
	var total:=0
	for t in p.mix:
		if not Stamina.integer(p.mix[t]) or p.mix[t]<5 or p.mix[t]>100 or int(p.mix[t])%5!=0: return false
		total+=int(p.mix[t])
	return total==100
## A projected body is registered as a normal native actor, not a field
## pretending to be an actor. Only its finite material lifetime differs.
## Each body receives exactly the energy reserved by the original cast.
static func project(w,s:Dictionary,a:Dictionary,p:Dictionary,count:int)->Array:
	var positions:Array=[]
	var from:Vector2i=w.pos(a.cell)
	var probe:Dictionary=a.duplicate(false);probe.uid="projection_probe";probe.erase("rt_position")
	var target:Dictionary=w.animals.get(w.Realtime.Group.opponent(s,a.uid),{}) if s.get("hostile",false) else {}
	var directions:Array=[Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]
	if not target.is_empty():
		var at:Vector2i=w.pos(target.cell)
		directions.sort_custom(func(x,y):return (from+x).distance_squared_to(at)<(from+y).distance_squared_to(at))
	for radius in range(1,4):
		for d in directions:
			var q:Vector2i=from+d*radius
			if not w.inside(q) or not w.SpatialMotion.landing_clear(w,probe,q):continue
			# Keep the real body envelopes separate at creation.
			if positions.any(func(x):return w.distance(x,q)<2):continue
			positions.append(q)
			if positions.size()==count:break
		if positions.size()==count:break
	if positions.size()!=count:return []
	var ids:Array=[]
	for q in positions:
		var uid:String=w.spawn(a.species_id,q,a.gender,false,[],false)
		if uid=="":
			for prior in ids:w.animals.erase(prior)
			w.motion_grid.clear();w.motion_index_cache={}
			return []
		var body:Dictionary=w.animals[uid]
		# Copy anatomy and technique knowledge, not inventory, research
		# receipts, hereditary/parent identity or the owner's resource balance.
		for k in ["level","exp","nature","stat_nature","ability","shiny","iv","ev","moves","contest","size_value","age","stage_age","birth_aptitude"]:
			if a.has(k):body[k]=a[k].duplicate(true) if a[k] is Dictionary or a[k] is Array else a[k]
		body.hp=w.Vitals.maximum(body);body.hp_residual=0.0
		body.energy=float(REPLICA_UNITS)/Stamina.UNIT
		body.hunger=0.0;body.thirst=0.0;body.entertainment=100.0;body.social=100.0;body.activity="rest";body.last_breed=w.minute
		body.origin="energy_projection"
		body.memories=a.memories.duplicate(true)
		body.relationships=a.relationships.duplicate(true);body.relationships.erase(uid)
		body.projection={"owner":a.uid,"session":s.id,"attack":p.attack,"created":p.started,"until":p.until,"units":REPLICA_UNITS,"target":w.Realtime.Group.opponent(s,a.uid) if s.get("hostile",false) else ""}
		ids.append(uid)
	w.motion_grid.clear();w.motion_index_cache={}
	return ids
static func projection_action(w,a:Dictionary)->void:
	var p:Dictionary=a.projection
	if not a.alive:return
	if a.hp<=0 or a.energy<1.0 or w.minute>=p.until or not w.animals.has(p.owner) or not w.animals[p.owner].alive:
		dissolve(w,a);return
	if w.duel_of(a.uid)!="":return
	var uid:String=p.target
	if uid=="" or not w.animals.has(uid):return
	if w.Entities.physical(w,uid).is_empty():return
	var b:Dictionary=w.animals[uid]
	if not w.Realtime.Group.live_member(w,a) or not w.Realtime.Group.live_member(w,b) or not w.Realtime.connected_pair(w,a,b):return
	var group=w.Realtime.Group
	var edge:Dictionary={"source":a.uid,"target":uid,"self_intent":true}
	var sid:String=w.duel_of(uid)
	if sid!="" and not group.bridge_possible(w,a,b):return
	if w.field_requests.any(func(q):return q.edge==edge):return
	w.event("actor_engagement_intent",a.uid,{"edge":edge.duplicate(true)})
	if sid!="":group.request(w,a,b,edge)
	else:group.start(w,[a.uid,uid],true,[edge])
static func dissolve(w,a:Dictionary)->void:
	if not a.alive or not a.has("projection"):return
	var p:Dictionary=a.projection
	var sid:String=w.duel_of(a.uid)
	if sid!="":w.Combat.finish(w,sid,"interrupted")
	w.Social.cancel(w,a);w.Leisure.remove(w,a);w.Courtship.cancel(w,a);w.Defense.clear(w,a,"projection_ended")
	w.Motor.cancel_navigation(a);w.detach(a);w.SpatialMotion.release(a)
	for k in ["rt_air","rt_jump","rt_space","rt_walk","rt_position","corpse_height","ko_recover_at","ko_danger_since","space_destination"]:a.erase(k)
	a.space_airborne=false;a.flight_level=0;a.alive=false;a.hp=0;a.hp_residual=0.0;a.energy=0.0;a.status="NONE";a.status_turns=0;a.activity="dead";a.target=""
	p.ended=w.minute
	var memories:Array=[]
	for e in w.events:
		if e.uid!=a.uid or e.kind!="battle_action" or e.minute<p.created:continue
		var d:Dictionary=e.data
		if not d.has("rt"):continue
		memories.append({"kind":"projection_observation","minute":int(e.minute),"data":{"body":a.uid,"serial":int(d.serial),"target":d.target,"move":d.move,"effect":d.effect}})
		if memories.size()>Relations.MEMORY_LIMIT:memories.pop_front()
	if w.animals.has(p.owner):
		for memory in memories:Relations.remember(w.animals[p.owner],memory)
	w.event("projection_ended",a.uid,{"owner":p.owner,"session":p.session,"attack":p.attack,"observations":memories})
	w.field_requests=w.field_requests.filter(func(row):return a.uid not in [row.edge.source,row.edge.target])
	w.motion_grid.clear();w.motion_index_cache={}
static func try_restore(w,a:Dictionary)->bool:
	if not a.has("body_shape") or w.minute<int(a.body_shape.until) or a.has("underground") or a.has("rt_space") or a.has("rt_walk") or a.has("rt_air") or a.attached!="": return false
	if a.body_shape.has("parts") and w.duel_of(a.uid)!="":return false
	if w.SpatialMotion.airborne(a):
		if w.Profiles.temporary_lift(a):Motor.emergency_air(w,a)
		return false
	var pos:=Motor.point3(w,a)
	var probe:Dictionary=a.duplicate(false); probe.erase("body_shape")
	if not w.SpatialMotion.solid_clear(w,probe,pos,pos) or w.SpatialMotion.collision_count(w,probe,pos,true)>0: return false
	var prior:Dictionary=a.body_shape.duplicate(true); a.erase("body_shape")
	w.event("shape_reverted",a.uid,{"shape":prior,"at":Motor.pack3(pos)})
	return true
static func tick(w)->void:
	for a in w.animals.values():
		if a.has("projection"):projection_action(w,a)
		if a.has("body_shape"): try_restore(w,a)
static func valid_history(actors:Dictionary,events:Array,minute:int)->bool:
	var states:Dictionary={}; var known:Dictionary={}
	var projected:Dictionary={};var ended:Dictionary={};var observations:Dictionary={};var hostile_sessions:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="group_conflict_started":hostile_sessions[d.get("session","")]=true
		if e.kind=="battle_action" and d.has("rt") and projected.has(e.uid):
			var rows:Array=observations.get(e.uid,[])
			rows.append({"kind":"projection_observation","minute":int(e.minute),"data":{"body":e.uid,"serial":int(d.serial),"target":d.target,"move":d.move,"effect":d.effect}})
			if rows.size()>Relations.MEMORY_LIMIT:rows.pop_front()
			observations[e.uid]=rows
		if e.kind=="battle_action" and d.get("rt",{}).has("morph"):
			var p:Dictionary=d.rt.morph
			if not valid(p,int(e.minute)) or not matches(p,d.get("program",{})) or p.started!=e.minute or p.session!=d.session or p.attack!=d.rt.attack or states.has(e.uid): return false
			states[e.uid]=p; known[e.uid]=true
			for uid in p.get("projected",[]):
				if projected.has(uid) or uid==e.uid or not actors.has(uid):return false
				projected[uid]={"owner":e.uid,"session":p.session,"attack":p.attack,"created":p.started,"until":p.until,"units":REPLICA_UNITS,"target":d.target if hostile_sessions.has(p.session) else ""}
		if e.kind=="projection_ended":
			if ended.has(e.uid) or not d.get("observations") is Array or d.observations.size()>Relations.MEMORY_LIMIT:return false
			if projected.has(e.uid) and JSON.stringify(JSON.parse_string(JSON.stringify(d.observations)),"",true)!=JSON.stringify(JSON.parse_string(JSON.stringify(observations.get(e.uid,[]))),"",true):return false
			ended[e.uid]=e
		if e.kind=="shape_reverted":
			if not actors.has(e.uid) or not valid(d.get("shape"),int(e.minute)) or d.shape.until>e.minute or not Motor.valid_triple(d.get("at"),Coordinates.MAX_COORD): return false
			if known.has(e.uid) and states.get(e.uid,{})!=d.shape: return false
			states.erase(e.uid); known[e.uid]=true
		if e.kind in ["hit","battle_action"] and d.has("body_size"):
			var source:String=d.attacker if e.kind=="hit" else e.uid
			var target:String=e.uid if e.kind=="hit" else d.target
			var scales:Array=d.get("body_form",[100,100])
			if scales.size()!=2: return false
			for pair in [[source,scales[0]],[target,scales[1]]]:
				var v:Variant=pair[1]
				if v is Dictionary and v.has("dynamax_scale"):
					# SpecialBattle validates the activation and session witness.
					if states.has(pair[0]) or not valid_witness(v):return false
				elif known.has(pair[0]) and not same_witness(v,witness(states.get(pair[0],{}))):return false
	for uid in actors:
		var a:Dictionary=actors[uid]
		if a.has("projection"):
			var g:Variant=a.projection
			if not g is Dictionary or g.size()!=(8 if g.has("ended") else 7) or g.get("owner")==uid or not actors.has(g.get("owner")) or g.get("units")!=REPLICA_UNITS or not g.get("session") is String or not g.get("target") is String or a.origin!="energy_projection" or a.is_egg or a.custody!="wild" or a.has("trainer_id") or a.held_item!="" or a.has("meat") or a.has("body_remains"):return false
			for key in ["created","until","attack"]:
				if not Stamina.integer(g.get(key)) or g[key]<0:return false
			if g.until<=g.created or g.until-g.created>30 or g.created>minute or g.attack<1 or Stamina.units(a)>REPLICA_UNITS:return false
			if projected.has(uid):
				for key in projected[uid]:
					if projected[uid][key]!=g.get(key):return false
			elif not events.is_empty() and g.created>=events[0].minute:return false
			if a.alive:
				if g.has("ended") or ended.has(uid) or minute>=g.until:return false
			elif not g.has("ended") or not Stamina.integer(g.ended) or g.ended<g.created or g.ended>minute or a.energy!=0 or a.has("corpse_until"):return false
			elif ended.has(uid) and (ended[uid].minute!=g.ended or ended[uid].data.owner!=g.owner or ended[uid].data.session!=g.session or ended[uid].data.attack!=g.attack):return false
		elif projected.has(uid) or a.get("origin")=="energy_projection":return false
		if a.has("body_shape"):
			if a.is_egg or not valid(a.body_shape,minute): return false
			if known.has(uid):
				if states.get(uid,{})!=a.body_shape: return false
			elif not events.is_empty() and int(a.body_shape.started)>=int(events[0].minute): return false
		elif states.has(uid): return false
	return true
## Old scalar receipts remain byte-compatible. The optional vector is the
## same body geometry owner, not a second transformation state.
static func witness(shape:Dictionary)->Variant:
	if shape.has("parts"):
		var out:Dictionary={"factor":shape.get("factor",100),"parts":shape.parts.duplicate(true)}
		if shape.has("axes"):out.axes=shape.axes.duplicate()
		return out
	return shape.axes.duplicate() if shape.has("axes") else shape.get("factor",100)
static func valid_witness(v:Variant)->bool:
	if v is Dictionary:
		if v.has("dynamax_scale"):return v.size()==1 and v.dynamax_scale in [1.5,2.0,2.5,3.0]
		return v.has("parts") and not compile(v.merged({"duration":5})).is_empty()
	return not compile({"factor":100,"duration":5,"axes":v}).is_empty() if v is Array else valid_factor(v)
static func descriptor(v:Variant)->Dictionary:
	if v is Dictionary:return v.duplicate(true)
	return {"factor":100,"axes":v.duplicate()} if v is Array else {"factor":v}
static func neutral(v:Variant)->bool:
	return Stamina.integer(v) and v==100
static func same_witness(a:Variant,b:Variant)->bool:
	if not valid_witness(a) or not valid_witness(b) or (a is Array)!=(b is Array) or (a is Dictionary)!=(b is Dictionary):return false
	return JSON.stringify(a,"",true)==JSON.stringify(b,"",true) if a is Array or a is Dictionary else a==b
