extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Shared, derived sensory capabilities. No new saved attribute or hidden target.
## Distances are game balance defaults, not canonical Pokemon measurements.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const RAPTORS=["pidgey","spearow","farfetchd","doduo","aerodactyl"]
const SCENT=["growlithe","vulpix","ekans","meowth","rattata","sandshrew","eevee","diglett"]
const ECHO=["zubat","lapras"]
const PSYCHIC=["abra","drowzee","mew","mewtwo","mr_mime","exeggcute"]
const THERMAL=["ekans"]
const CUE_CHANNELS=["vision","hearing","scent","touch","taste","pain","psychic","echo","thermal"]
static func compile_policy(raw:Variant)->Dictionary:
	if not raw is Dictionary or not raw.keys().all(func(k):return k in ["duration","offset","drift","channels","form"]):return {}
	var duration:Variant=raw.get("duration",500)
	if not integral(duration) or duration<0 or duration>500:return {}
	var out:Dictionary={"duration":int(duration)}
	for key in ["offset","drift"]:
		if not raw.has(key):continue
		var v:Variant=raw[key];var limit:=128 if key=="offset" else 8
		if not v is Array or v.size()!=2 or not v.all(func(x):return integral(x) and absf(float(x))<=limit):return {}
		out[key]=[int(v[0]),int(v[1])]
	if raw.has("channels"):
		var v:Variant=raw.channels
		if not v is Array or v.is_empty() or not v.all(func(x):return x in CUE_CHANNELS):return {}
		out.channels=CUE_CHANNELS.filter(func(x):return x in v)
	if raw.has("form"):
		if not raw.form is String or not Profiles.supports_species(raw.form):return {}
		out.form=raw.form
	return out
static func integral(x:Variant)->bool:
	return (x is int or x is float) and is_finite(float(x)) and x==floorf(float(x))
## A sensory imprint belongs to the observer, not to a battle or a fake
## body. It is derived exclusively from an existing paid contact receipt.
static func imprint(w,a:Dictionary)->Dictionary:
	var p:Dictionary=a.get("sensory_imprint",{})
	return p if int(p.get("until",0))>w.minute and a.get("alive",false) else {}
static func grant_for(w,a:Dictionary,b:Dictionary)->Dictionary:
	var p:=imprint(w,a)
	return p.grant if p.get("grant",{}).get("source","")==b.uid else {}
static func distort(w,a:Dictionary,real:Vector3,grant:Dictionary)->Vector3:
	if int(grant.get("turn",0))==0:return real
	var at:Vector3=w.Motor.point3(w,a)
	var fake:=at+(real-at).rotated(Vector3.BACK,deg_to_rad(float(grant.turn)))
	fake.x=clampf(fake.x,0.0,float(w.map_width-1)*32.0)
	fake.y=clampf(fake.y,0.0,float(w.map_height-1)*32.0)
	return fake
static func make_imprint(grant:Dictionary,minute:int,session:String,receipt:Dictionary,program:Dictionary={})->Dictionary:
	if int(grant.get("imprint",0))<1:return {}
	var src:Array=receipt.get("source",[])
	var dst:Array=receipt.get("target",[])
	if src.size()!=2 or dst.size()!=2:return {}
	# A phantom is an observed cue, not a UID. Keep its actual received
	# coordinates and deterministic provenance; no random second clock.
	var out:Dictionary={"grant":grant.duplicate(true),"started":minute,"until":minute+5*int(grant.imprint),"session":session,"attack":int(receipt.attack),"source":src.duplicate(),"anchor":dst.duplicate()}
	if program.has("sensory"):
		out.policy=program.sensory.duplicate(true)
		out.mark_until=int(receipt.get("emission",{}).get("mark",{}).get("until",minute+100*int(grant.imprint)))
		out.until=mini(out.mark_until,minute+mini(int(out.policy.duration),5*int(grant.imprint)))
	return out
static func same(a:Variant,b:Variant)->bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(b)),"",true)
static func valid_history(w,actors:Dictionary,events:Array,minute:int)->bool:
	var latest:Dictionary={}
	for e in events:
		if e.kind!="battle_action":continue
		var d:Dictionary=e.data;var r:Dictionary=d.get("rt",{})
		if r.get("emission",{}).get("mode")=="marked":
			var stamp:Dictionary=r.emission.get("mark",{})
			if stamp.get("source")!=e.uid or int(stamp.get("until",0))<=int(e.minute):return false
			if latest.has(d.target):
				if not same(mark_stamp(latest[d.target]),stamp):return false
			elif int(stamp.get("started",0))>=int(events[0].minute):return false
		var p:=make_imprint(r.get("payload_perception",{}),int(e.minute),str(d.get("session","")),r,d.get("program",{}))
		if not p.is_empty():latest[d.target]=p
	for uid in actors:
		var a:Dictionary=actors[uid];var p:Variant=a.get("sensory_imprint",{})
		if not p is Dictionary:return false
		if latest.has(uid):
			if not same(latest[uid],p):return false
		if p.is_empty():continue
		if p.size()!=(9 if p.has("policy") else 7) or not p.get("grant") is Dictionary or not p.get("session") is String:return false
		var g:Dictionary=p.grant
		if not g.get("source") is String or g.source==uid or not actors.has(g.source):return false
		for k in ["started","until","attack"]:
			if not w.Combat.integral(p.get(k)):return false
		for k in ["turn","mask","imprint","until"]:
			if not w.Combat.integral(g.get(k)) or g[k]<0:return false
		var total:int=int(g.turn)+int(g.mask)+int(g.imprint)
		for k in ["identity","mind"]:
			if g.has(k):
				if not w.Combat.integral(g[k]) or g[k]<=0:return false
				total+=int(g[k])
		if g.size()!=5+int(g.has("identity"))+int(g.has("mind")) or g.imprint<1 or total>100 or p.started<0 or p.started>minute or p.attack<1:return false
		if p.has("policy"):
			if not same(compile_policy(p.policy),p.policy) or not integral(p.get("mark_until")) or p.mark_until<=p.started or p.mark_until>p.started+10000 or p.until!=mini(int(p.mark_until),int(p.started)+mini(int(p.policy.duration),5*int(g.imprint))):return false
		elif p.until!=p.started+5*int(g.imprint):return false
		for k in ["source","anchor"]:
			if not p.get(k) is Array or not w.Motor.valid_pair(p[k],Coordinates.MAX_COORD):return false
		if not latest.has(uid) and (events.is_empty() or p.started>=events[0].minute):return false
	return true
static func mark_stamp(p:Dictionary)->Dictionary:
	if not p.has("mark_until"):return {}
	return {"source":p.grant.source,"session":p.session,"attack":int(p.attack),"started":int(p.started),"until":int(p.mark_until)}
## Every channel reads the same observed cue; a nonphysical cue never
## supplies an attackable UID or creates HP, sound emitters or resources.
static func phantom(w,a:Dictionary,channel:String)->Dictionary:
	var p:=imprint(w,a)
	if p.is_empty() or int(p.grant.imprint)<25:return {}
	var policy:Dictionary=p.get("policy",{})
	if policy.has("channels") and channel not in policy.channels:return {}
	var src:=Vector2(float(p.source[0]),float(p.source[1]));var anchor:=Vector2(float(p.anchor[0]),float(p.anchor[1]))
	var offset:=src-anchor
	if offset.length()<8.0:offset=Vector2(32,0)
	var fake:=anchor+offset.rotated(PI*0.5).limit_length(96.0)
	if policy.has("offset"):fake=anchor+Vector2(float(policy.offset[0]),float(policy.offset[1]))
	if policy.has("drift"):fake+= (Vector2(float(policy.drift[0]),float(policy.drift[1]))*float(w.minute-p.started)).limit_length(128.0)
	fake.x=clampf(fake.x,0.0,float(w.map_width-1)*32.0);fake.y=clampf(fake.y,0.0,float(w.map_height-1)*32.0)
	var at:Vector3=w.Motor.point3(w,a);var point:=Vector3(fake.x,fake.y,at.z)
	if channel in ["touch","pain","taste"]:point=at
	var radius:float=16.0 if channel in ["touch","pain","taste"] else range_px(w,a,channel)
	if radius<=0.0 or at.distance_to(point)>radius:return {}
	return {"uid":"","virtual":true,"point":point,"channel":channel,"strength":float(p.grant.imprint)/100.0,"species_id":policy.get("form","")}
static func perceived_pain(w,a:Dictionary)->float:
	var real:=Injury.pain(a)
	var cue:=phantom(w,a,"pain")
	return real if cue.is_empty() else maxf(real,float(cue.strength)*100.0)
## A paid emission is received by the target's actual sense, not the
## caster's aim and not a projectile collision. Witness shares geometry
## with the native sensory routines. No synthetic hit is admitted.
static func emission(w,a:Dictionary,b:Dictionary,mode:String)->Dictionary:
	if a.uid==b.uid or not a.alive or not b.alive or b.hp<=0 or b.status=="SLEEP" or a.has("containment") or b.has("containment") or w.Realtime.SpaceSkill.phased(w,a):return {}
	if a.has("underground") or b.has("underground"):return {}
	var source:Vector3=w.Motor.point3(w,a);var target:Vector3=w.Motor.point3(w,b)
	var delta:=source-target;var limit:=128.0
	var clear:bool=w.Habitat.sight_clear(w,source+Vector3(0,0,8),target+Vector3(0,0,8))
	var direction:int=int(b.direction)
	if mode=="marked":
		var stamp:=mark_stamp(b.get("sensory_imprint",{}))
		if stamp.get("source")!=a.uid or int(stamp.get("until",0))<=w.minute:return {}
		return {"mode":mode,"direction":direction,"clear":clear,"limit":128.0,"source_z":source.z,"target_z":target.z,"mark":stamp}
	elif mode=="seen":
		limit=minf(limit,range_px(w,b,"vision"))
		var forward:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(direction,Vector2.DOWN)
		var flat:=Vector2(delta.x,delta.y)
		if not clear or w.Defense.concealed(w,a) or int(w.Realtime.Cognition.perception(w,b,a).get("mask",0))>=50 or (flat.length()>32.0 and forward.dot(flat.normalized())< -0.35):return {}
	elif mode=="heard":
		limit=minf(range_px(w,b,"hearing"),128.0 if clear else 56.0)
	elif mode=="sensed":
		limit=minf(range_px(w,b,"psychic"),128.0)
		if not clear:return {}
	else:return {}
	if delta.length()>limit or limit<=0:return {}
	return {"mode":mode,"direction":direction,"clear":clear,"limit":snappedf(limit,0.000001),"source_z":source.z,"target_z":target.z}
static func emission_valid(p:Dictionary,r:Dictionary)->bool:
	var q:Variant=r.get("emission")
	if not q is Dictionary or q.size()!=(7 if q.get("mode")=="marked" else 6) or q.get("mode")!=p.get("observe") or not integral(q.get("direction")) or int(q.direction) not in [2,4,6,8] or not q.get("clear") is bool:return false
	for k in ["limit","source_z","target_z"]:
		if not (q.get(k) is int or q.get(k) is float) or not is_finite(float(q[k])):return false
	if q.limit<=0 or q.limit>(56.0 if q.mode=="heard" and not q.clear else 128.0) or absf(q.source_z)>244 or absf(q.target_z)>244:return false
	if q.mode=="marked":
		var mark:Variant=q.get("mark")
		return mark is Dictionary and mark.size()==5 and mark.get("source") is String and mark.get("session") is String and integral(mark.get("attack")) and mark.attack>0 and integral(mark.get("started")) and integral(mark.get("until")) and mark.until>mark.started and mark.until<=mark.started+10000
	if q.mode!="heard" and not q.clear:return false
	var delta:=Vector2(float(r.source[0])-float(r.target[0]),float(r.source[1])-float(r.target[1]))
	if Vector3(delta.x,delta.y,float(q.source_z)-float(q.target_z)).length()>float(q.limit)+0.002:return false
	if q.mode=="seen" and delta.length()>32.0:
		var forward:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}[int(q.direction)]
		if forward.dot(delta.normalized())< -0.35001:return false
	return true
static func channels(a:Dictionary)->Dictionary:
	var p:Dictionary=Profiles.get_profile(a);var f:String=p.get("tribe_family","")
	var wet:=Profiles.aquatic_resident(a)
	return {"vision":48.0 if f in RAPTORS else 24.0,"scent":0.0 if wet else 48.0 if f in SCENT else 16.0,"hearing":32.0 if f in ECHO else 16.0,"echo":32.0 if f in ECHO else 0.0,"psychic":32.0 if f in PSYCHIC else 0.0,"thermal":24.0 if f in THERMAL else 0.0}
static func acuity(a:Dictionary)->float:
	# Training improves interpretation, not the physical organ. Modest level
	# and aptitude bonuses; injury, sleep and exhaustion reduce usable range.
	var level:=clampf((float(a.get("level",1))-1.0)/99.0,0.0,1.0)
	var iv:Dictionary=a.get("iv",{});var talent:=clampf(float(iv.get("SPECIAL_DEFENSE",15))/31.0,0.0,1.0)
	var aptitude:=clampf(float(a.get("birth_aptitude",{}).get("reaction",50))/100.0,0.0,1.0)
	var fatigue:=0.18*clampf(float(a.get("sleep_pressure",0))/100.0,0.0,1.0)+0.22*(1.0-clampf(float(a.get("energy",100))/100.0,0.0,1.0))
	var pain:=clampf(Injury.pain(a)/100.0,0.0,1.0)
	return clampf(1.0+0.22*level+0.10*(talent-0.5)+0.10*(aptitude-0.5)+0.12*clampf((aptitude-0.85)/0.15,0.0,1.0)-fatigue-0.15*pain,0.55,1.35)
static func recognition(a:Dictionary)->float:
	var smart:=clampf(float(a.get("contest",{}).get("smart",0))/255.0,0.0,1.0)
	var practice:=1.0-exp(-float(a.get("practice_minutes",{}).get("observe",0))/240.0)
	var learning:=clampf(float(a.get("birth_aptitude",{}).get("learning",50))/100.0,0.0,1.0)
	return clampf(0.35+0.35*smart+0.20*practice+0.10*learning,0.0,1.0)
static func eye(w,a:Dictionary)->Vector3:
	return eye_at(w,a,w.Motor.point3(w,a),Profiles.aquatic_resident(a))
static func eye_at(w,a:Dictionary,p:Vector3,wet:bool)->Vector3:
	if not wet:p.z+=w.SpatialMotion.volume(a).z*1.4
	return p
static func vision_base(w,a:Dictionary,base:float,at:Vector3,wet:bool)->float:
	if not wet:
		base+=clampf(maxf(0.0,at.z-10.0)/8.0,0.0,48.0)
		base*=Climate.vision_factor(w,a)
	return base
static func scaled_range(base:float,quality:float)->float:
	return minf(96.0,base*quality)*32.0
static func range_px(w,a:Dictionary,channel:String="vision")->float:
	var p:Dictionary=channels(a);var base:float=p.get(channel,0.0)
	if base<=0.0:return 0.0
	if channel=="vision" and not Profiles.aquatic_resident(a):base=vision_base(w,a,base,eye(w,a),false)
	return scaled_range(base,acuity(a))
static func detection_range(w,a:Dictionary)->float:
	var wet:=Profiles.aquatic_resident(a);var p:=channels(a)
	var base:=vision_base(w,a,p.vision,eye(w,a) if not wet else Vector3.ZERO,wet)
	return scaled_range(maxf(base,maxf(p.echo,maxf(p.psychic,p.thermal))),acuity(a))
## An echo/heat signal may pass low vegetation, but never solid rock or
## trunks. This is a bounded physical ray, not omniscient target access.
static func signal_clear(w,from:Vector3,to:Vector3)->bool:
	var n:=maxi(1,ceili(from.distance_to(to)/16.0))
	var first:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0))
	var last:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	for i in range(1,n):
		var at:=from.lerp(to,float(i)/n)
		var cell:=Vector2i(roundi(at.x/32.0),roundi(at.y/32.0))
		if cell==first or cell==last:continue
		var r:Dictionary=w.resources.get(w.resource_at(cell),{})
		if not r.is_empty() and w.Entities.solid(r) and at.z<w.Entities.trunk(r).z*2.0:return false
	return true
# One read-only sensory sample for directional admission and its exact
# occlusion ray. No persisted knowledge or sensor refresh interval.
static func direct_sample(w,a:Dictionary,p:Vector3)->Array:
	var wet:=Profiles.aquatic_resident(a);var senses:=channels(a);var quality:=acuity(a)
	var from:=eye_at(w,a,p,wet)
	return [wet,from,scaled_range(vision_base(w,a,senses.vision,from,wet),quality),scaled_range(senses.echo,quality),scaled_range(senses.psychic,quality),scaled_range(senses.thermal,quality)]
static func direct(w,a:Dictionary,b:Dictionary,limit:float=-1.0,known:Array=[])->bool:
	if a.uid==b.uid or not b.alive or b.hp<=0 or a.has("containment") or b.has("containment") or a.has("underground") or b.has("underground") or w.Defense.concealed(w,b):return false
	if int(grant_for(w,a,b).get("mask",0))>=50:return false
	var p:Vector3=w.Motor.point3(w,a) if known.is_empty() else known[0]
	var q:Vector3=w.Motor.point3(w,b) if known.is_empty() else known[1]
	var d:=p.distance_to(q)
	if limit>=0.0 and d>limit:return false
	# Query-local inputs: no stale cache across movement, climate or injury.
	var senses:Array=direct_sample(w,a,p) if known.is_empty() else known[2]
	var wet:bool=senses[0];var from:Vector3=senses[1]
	var vision:float=senses[2];var echo:float=senses[3];var psychic:float=senses[4];var thermal:float=senses[5]
	if d>maxf(vision,maxf(echo,maxf(psychic,thermal))):return false
	if wet:
		if not Profiles.aquatic_resident(b) or w.Entities.Basins.id_at(w,w.pos(a.cell))!=w.Entities.Basins.id_at(w,w.pos(b.cell)):return false
		var n:=maxi(1,ceili(d/16.0))
		for i in range(n+1):
			var at:=p.lerp(q,float(i)/n)
			if not w.Entities.liquid_at(w,Vector2i(roundi(at.x/32.0),roundi(at.y/32.0))):return false
		return true
	if not w.Defense.detectable(w,w.pos(a.cell),b):return false
	var to:=eye_at(w,b,q,Profiles.aquatic_resident(b))
	if d<=vision and w.Habitat.sight_clear(w,from,to):return true
	if d<=echo and signal_clear(w,from,to):return true
	if d>echo and d<=thermal and absf(float(b.get("body_temperature",w.Entities.Thermal.optimum(b)))-w.Entities.Thermal.ambient(w,b))>=2.0 and signal_clear(w,from,to):return true
	# Psychic awareness is deliberately local and occluded; a separate
	# paid psychic sensing program would be required to cross solid barriers.
	return d>vision and d<=psychic and w.Habitat.sight_clear(w,from,to)
static func candidates(w,a:Dictionary,radius:float)->Array:
	var p:Vector3=w.Motor.point3(w,a);var grid:Dictionary=w.motion_grid
	if not grid.is_empty() and grid.has("physical") and grid.has("rows"):
		var out:Array=[]
		var area:=Rect2(Vector2(p.x-radius,p.y-radius),Vector2(radius*2.0,radius*2.0))
		var ids:Dictionary=w.SpatialMotion.grid_members(grid.physical,area)
		for uid in ids:
			if w.animals.has(uid):out.append(w.animals[uid])
		return out
	# No stale index is reused when the motor owner has no live grid.
	var out:Array=[]
	for uid in w.animals:
		var b:Dictionary=w.animals[uid]
		if not b.alive or b.has("containment") or b.has("underground"):continue
		# The ordinary body's XY is exactly its logical cell. Reject it
		# without resolving full height/flight geometry. Exceptional poses
		# retain the authoritative current_point path and original ordering.
		if b.attached=="" and not b.has("rt_air") and not b.has("rt_space") and not b.has("rt_position"):
			if absf(float(b.cell[0])*32.0-p.x)<=radius and absf(float(b.cell[1])*32.0-p.y)<=radius:out.append(b)
		else:
			var q:Vector3=w.SpatialMotion.current_point(w,b)
			if absf(q.x-p.x)<=radius and absf(q.y-p.y)<=radius:out.append(b)
	return out
## Living prey emits scent. Return only a coarse observed bearing along
## a traversable diffusion path, never the body coordinate or a target UID.
static func scent_clues(w,a:Dictionary)->Array:
	var radius:=range_px(w,a,"scent")/32.0
	if radius<1.0 or Profiles.aquatic_resident(a):return []
	var here:Vector2i=w.pos(a.cell);var options:Array=[]
	for b in candidates(w,a,radius*32.0):
		if not b.alive or b.is_egg or b.hp<=0 or Profiles.aquatic_resident(b) or not Profiles.prey_for(a,b):continue
		var grant:=grant_for(w,a,b)
		if int(grant.get("mask",0))>=50:continue
		var observed:Vector3=distort(w,a,w.Motor.point3(w,b),grant)
		var q:=Vector2i(roundi(observed.x/32.0),roundi(observed.y/32.0));var d:int=w.distance(here,q)
		if d<2 or d>radius:continue
		options.append({"cell":q,"distance":d,"uid":b.uid})
	options.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.uid<y.uid)
	var result:Array=[]
	for row in options.slice(0,4):
		var goal:Vector2i=row.cell
		if not w.walkable(goal):
			var legal:Array=[]
			for dir in w.DIRS:
				if w.walkable(goal+dir):legal.append(goal+dir)
			if legal.is_empty():continue
			legal.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
			goal=legal[0]
		var path:Array=w.route(here,goal,false)
		if path.size()<2 or path.size()>radius:continue
		var strength:=exp(-float(path.size())/maxf(1.0,radius*0.40))
		if strength<lerpf(0.20,0.06,recognition(a)):continue
		# The animal smells a direction. It must move and re-observe before
		# it can resolve a specific prey body or launch a paid attack.
		var clue:Vector2i=path[mini(path.size()-2,7)]
		if clue!=row.cell and clue not in result:result.append(clue)
	var false_cue:=phantom(w,a,"scent")
	if not false_cue.is_empty() and (false_cue.get("species_id","")=="" or Profiles.prey_for(a,{"species_id":false_cue.species_id,"is_egg":false,"size_value":0.0})):
		var q:=Vector2i(roundi(false_cue.point.x/32.0),roundi(false_cue.point.y/32.0))
		if w.walkable(q) and q!=here and q not in result:result.append(q)
	return result
