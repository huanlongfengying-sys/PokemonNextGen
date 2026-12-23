extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## A perceived move is not a predicted hit. The observer stores a short-lived
## visible cue; the only persistent learning is an actual move receipt.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Experience=preload("res://runtime/ecology/ecology_experience.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const PERCEPTION_RANGE:=192.0
const MEMORY_TICKS:=18
## One transient sensory transform on the existing duel motor.
## A transform changes observed information, never real body geometry.
static func perception(w,a:Dictionary,b:Dictionary)->Dictionary:
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var p:Dictionary=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("perception",{})
	return p if p.get("source","")==b.uid and int(p.get("until",0))>int(s.get("rt",{}).get("ticks",0)) else w.Birds.Life.Perception.grant_for(w,a,b)
static func perceived_point(w,a:Dictionary,b:Dictionary)->Vector3:
	var real:=Motor.point3(w,b)
	var p:=perception(w,a,b)
	return w.Birds.Life.Perception.distort(w,a,real,p)
static func perceived_flat(w,a:Dictionary,b:Dictionary)->Vector2:
	var p:=perceived_point(w,a,b)
	return Vector2(p.x,p.y)
static func perception_grant(p:Dictionary,rows:Array,share:int,tick:int,source:String)->Dictionary:
	var amounts:Dictionary={"turn":0,"mask":0,"identity":0,"mind":0,"imprint":0}
	for row in rows:
		if row.kind!="perception":continue
		var spec:Dictionary=preload("res://runtime/ecology/ecology_skill_operations.gd").INNATE_EFFECTS.get(row.technique,{})
		var axis:String=spec.get("axis","")
		if not amounts.has(axis):continue
		var energy:int=preload("res://runtime/ecology/ecology_skill_operations.gd").effect_energy_share(p.mix,row.technique)
		amounts[axis]+=floori(float(energy)*share*int(row.share)/10000.0)
	var total:int=amounts.turn+amounts.mask+amounts.identity+amounts.mind+amounts.imprint
	if total<=0:return {}
	var result:Dictionary={"source":source,"until":tick if p.get("sensory",{}).get("duration",-1)==0 else tick+40+2*total,"turn":amounts.turn,"mask":amounts.mask}
	if amounts.identity>0:result.identity=amounts.identity
	if amounts.mind>0:result.mind=amounts.mind
	if amounts.imprint>0:result.imprint=amounts.imprint
	return result
## The original dictionaries own each mind and its memories. A reciprocal
## link only changes which mind drives a body; it cannot clone knowledge,
## HP, inventory, genes, skills, payment, or physical permissions.
static func native_mind(w,a:Dictionary)->Dictionary:
	var owner:String=a.get("projection",{}).get("owner","")
	if owner!="":
		var source:Dictionary=w.animals.get(owner,{})
		if not source.is_empty() and source.alive:return source
	return a
static func mind(w,a:Dictionary)->Dictionary:
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	if s.is_empty():return native_mind(w,a)
	var motors:Dictionary=s.get("rt",{}).get("motors",{})
	var now:int=s.rt.ticks
	var links:Array=[]
	for target in motors:
		var p:Dictionary=motors[target].get("perception",{})
		if int(p.get("mind",0))<50 or int(p.get("until",0))<=now:continue
		var source:String=p.get("source","")
		if source==target or not w.animals.has(source) or not w.animals.has(target) or not w.animals[source].alive or not w.animals[target].alive or w.animals[source].hp<=0 or w.animals[target].hp<=0:continue
		links.append({"source":source,"target":target,"until":p.until})
	if links.is_empty():return native_mind(w,a)
	links.sort_custom(func(x,y):return x.until>y.until if x.until!=y.until else (x.source+"|"+x.target)<(y.source+"|"+y.target))
	var used:Dictionary={}
	for link in links:
		if used.has(link.source) or used.has(link.target):continue
		used[link.source]=true;used[link.target]=true
		if a.uid==link.source:return native_mind(w,w.animals[link.target])
		if a.uid==link.target:return native_mind(w,w.animals[link.source])
	return native_mind(w,a)
## Resolve a false identity using existing live contact candidates. The
## real actor UID remains the only authority for geometry and settlement.
static func identity_pair(w,s:Dictionary,a:Dictionary,candidates:Array)->Dictionary:
	var grant:Dictionary=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("perception",{})
	if int(grant.get("identity",0))<50 or int(grant.get("until",0))<=int(s.rt.ticks):return {}
	var source:String=grant.get("source","")
	if source not in candidates or not w.Realtime.Group.available_target(w,s,source):return {}
	var best:=INF;var substitute:=""
	var ordered:Array=s.ids.duplicate();ordered.sort()
	for uid in ordered:
		if uid==source or uid==a.uid or not w.Realtime.Group.available_target(w,s,uid):continue
		var b:Dictionary=w.animals[uid]
		if not visible(w,a,b):continue
		# Prefer a genuinely nonopposing body; ordinary free spars have
		# no such distinction and fall back to other existing opponents.
		var dist:=Motor.point3(w,a).distance_to(Motor.point3(w,b))+(1000.0 if uid in candidates else 0.0)
		if dist<best:best=dist;substitute=uid
	return {} if substitute=="" else {"source":source,"substitute":substitute}
static func perceived_identity(w,s:Dictionary,a:Dictionary,b:Dictionary,candidates:Array)->String:
	var pair:=identity_pair(w,s,a,candidates)
	if pair.is_empty():return b.uid
	if b.uid==pair.source:return pair.substitute
	return pair.source if b.uid==pair.substitute else b.uid
static func reaction_seconds(w,a:Dictionary)->float:
	var speed:=clampf(w.individual.speed_stat(a)/Motor.SPEED_REFERENCE,0.0,1.0)
	return lerpf(0.24,0.08,sqrt(speed))*(1.0+float(a.sleep_pressure)*0.004+w.Birds.Life.Perception.perceived_pain(w,a)*0.005+float(a.stress)*0.002)*(1.25-0.005*float(a.get("birth_aptitude",{}).get("reaction",50)))
static func judgment_seconds(a:Dictionary,move:String)->float:
	var familiar:=Experience.move_familiarity(a,move)
	return lerpf(0.18,0.045,clampf(0.50*Traits.contest(a,"smart")+0.50*familiar,0.0,1.0))*(1.0+float(a.stress)*0.003)
static func visible(w,a:Dictionary,b:Dictionary)->bool:
	if w.Realtime.SpaceSkill.phased(w,b): return false
	var grant:=perception(w,a,b)
	if int(grant.get("mask",0))>=50:return false
	if a.has("underground") or b.has("underground"):
		return w.Caves.combat_visible(w,a,b)
	var at:=Motor.point3(w,a); var source:=Motor.point3(w,b); var delta:=source-at
	var shared:bool=w.expanded_formal_kanto and w.get_meta("exact_combat_sense_reuse",true)
	var sample:Array=w.Birds.Life.Perception.direct_sample(w,a,at) if shared else []
	var range_px:float=maxf(sample[2],maxf(sample[3],maxf(sample[4],sample[5]))) if shared else w.Birds.Life.Perception.detection_range(w,a) if w.expanded_formal_kanto else PERCEPTION_RANGE
	if at.z<0 or source.z<0: return delta.length()<=range_px and b.alive and b.hp>0 and w.Realtime.AirSkill.Water.open_segment(w,at,source)
	if delta.length()>range_px or not b.alive or b.hp<=0 or w.Defense.concealed(w,b): return false
	var forward:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.DOWN)
	var perceived:Vector3=(w.Birds.Life.Perception.distort(w,a,source,grant) if shared else perceived_point(w,a,b))-at
	var flat:=Vector2(perceived.x,perceived.y)
	var echo:bool=w.expanded_formal_kanto and delta.length()<=(float(sample[3]) if shared else w.Birds.Life.Perception.range_px(w,a,"echo"))
	if not echo and flat.length()>32.0 and forward.dot(flat.normalized())< -0.35: return false
	return w.Birds.Life.Perception.direct(w,a,b,-1.0,[at,source,sample] if shared else []) if w.expanded_formal_kanto else w.Habitat.sight_clear(w,at+Vector3(0,0,8),source+Vector3(0,0,8))
# Paid lunge emits a short positional sound, not an exact move prediction.
const HEARING_RANGE:=128.0
const HEARING_OCCLUDED_RANGE:=56.0
const SOUND_TICKS:=12
static func heard_bearing(w,s:Dictionary,a:Dictionary,b:Dictionary,foe:Dictionary)->int:
	if int(perception(w,a,b).get("mask",0))>=50:return 0
	if foe.get("attack",{}).get("program",{}).get("carrier","body_contact")!="body_contact" or foe.phase!="dash" or not b.alive or b.hp<=0: return 0
	var attack:Dictionary=foe.get("attack",{})
	if attack.is_empty() or not Stamina.valid_cost(attack,str(attack.get("program",{}).get("base","TACKLE"))): return 0
	var elapsed:=int(s.rt.ticks)-int(attack.get("start",-1))
	if elapsed<0 or elapsed>SOUND_TICKS: return 0
	if a.has("underground") or b.has("underground"):
		if not w.Caves.combat_visible(w,a,b): return 0
	var at:=Motor.point3(w,a); var source:=Motor.point3(w,b); var delta:=source-at
	var perceived:=perceived_point(w,a,b)-at
	var flat:=Vector2(perceived.x,perceived.y)
	var hearing:float=w.Birds.Life.Perception.range_px(w,a,"hearing") if w.expanded_formal_kanto else HEARING_RANGE
	if flat.length()<1.0 or delta.length()>hearing: return 0
	if not a.has("underground") and not w.Habitat.sight_clear(w,at+Vector3(0,0,8),source+Vector3(0,0,8)) and delta.length()>(hearing*0.4375 if w.expanded_formal_kanto else HEARING_OCCLUDED_RANGE): return 0
	return (6 if flat.x>0 else 4) if absf(flat.x)>absf(flat.y) else (2 if flat.y>0 else 8)
static func auditory_orient(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,foe:Dictionary)->void:
	var now:int=s.rt.ticks
	var cue:Dictionary=m.get("auditory",{})
	if m.phase!="ready" or int(m.stun)>0: return
	if not cue.is_empty() and now<=int(cue.expires) and not cue.turned and now>=int(cue.react):
		a.direction=int(cue.bearing); cue.turned=true
		return
	var bearing:=heard_bearing(w,s,a,b,foe)
	if bearing==0: return
	var id:int=foe.attack.id
	if not cue.is_empty() and int(cue.attack)==id: return
	var delay:=ceili(reaction_seconds(w,a)*Motor.HZ)
	m.auditory={"attack":id,"first":now,"react":now+delay,"expires":now+maxi(delay+1,30),"bearing":bearing,"turned":false}
static func observe(w,s:Dictionary,a:Dictionary,b:Dictionary)->void:
	var m:Dictionary=s.rt.motors[a.uid]; var foe:Dictionary=s.rt.motors[b.uid]
	var now:int=s.rt.ticks
	var t:Dictionary=m.get("threat",{})
	if t.is_empty() and foe.phase not in ["windup","dash"] and m.get("auditory",{}).is_empty(): return
	if not visible(w,a,b):
		auditory_orient(w,s,a,b,m,foe)
		return
	if foe.phase not in ["windup","dash"]:
		if not t.is_empty(): t.ended=true
		return
	var p:Dictionary=foe.get("attack",{}).get("program",{}) if foe.phase=="dash" else w.Realtime.Program.selected(w,s,b)
	var move:String=p.get("base","TACKLE")
	var program=w.Realtime.Program
	if program.boost(move) or program.recovery(move) or program.barrier(move) or program.morph(move) or program.copy_move(move) or program.transform(move) or program.spatial_shift(move):
		if not t.is_empty(): t.ended=true
		return
	var intent:int=foe.get("intent_tick",maxi(0,now-int(foe.age)))
	# Notice a visible pose first; identify its attack cue separately.
	var thinker:=mind(w,a)
	var recognition:=clampf(Traits.contest(thinker,"smart")*0.7+Experience.move_familiarity(thinker,move)*0.8,0.0,1.0)
	var direction:=Motor.unpack3(foe.air_heading) if s.get("airborne_combat",false) else Vector3(float(foe.heading[0]),float(foe.heading[1]),0)
	if direction.length()<0.9: return
	if t.is_empty() or int(t.intent)!=intent:
		if m.phase=="evade": m.phase="ready"; m.age=0
		var identify:=now+(ceili(lerpf(8.0,0.0,recognition)) if foe.phase=="windup" else 0)
		var react:=now+ceili(reaction_seconds(w,a)*Motor.HZ)
		t={"intent":intent,"first":now,"last":now,"identify":identify,"react":react,"decide":maxi(react,identify)+ceili(judgment_seconds(thinker,move)*Motor.HZ),"origin":Motor.pack3(perceived_point(w,a,b)),"heading":Motor.pack3(direction),"ended":false}
		t.cautious=float(Traits.traits(thinker).courage)<0.50+0.20*Traits.contest(thinker,"smart") or not w.Realtime.Program.native_attack_ready(w,s,a) or Vitals.percent(a)<65.0 or w.Realtime.Program.Partner.learned_caution(a,move)
		m.threat=t
	t.last=now; t.origin=Motor.pack3(perceived_point(w,a,b)); t.heading=Motor.pack3(direction); t.ended=false
# A known nearby encounter can be searched without seeing through solids.
# Turn the head/body at the normal reaction cadence; visibility is checked
# again by the actual directional sensor before an attack may arm.
static func reacquire(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->void:
	if m.phase!="ready":return
	var shared:bool=w.get_meta("exact_combat_sense_reuse",true)
	if not shared and visible(w,a,b):return
	var period:=maxi(6,ceili(reaction_seconds(w,a)*Motor.HZ))
	if int(m.age)%period!=0:return
	if shared and visible(w,a,b):return
	var directions:=[2,4,8,6]
	var index:=directions.find(int(a.direction))
	a.direction=directions[posmod(index+(1 if hash(a.uid)%2==0 else -1),4)]
static func live(s:Dictionary,m:Dictionary)->bool:
	var t:Dictionary=m.get("threat",{})
	return not t.is_empty() and not t.ended and int(s.rt.ticks)-int(t.last)<=MEMORY_TICKS
static func speed(w,a:Dictionary,air:bool)->float:
	return minf(Motor.COMBAT_MAX_PX,Motor.locomotion_speed(w,a,"flight_escape")) if air and Profiles.flies(a) else Motor.actor_speed(w,a,2.0)
static func ground_jump_possible(w,s:Dictionary,a:Dictionary)->bool:
	return Motor.Jump.possible(w,s,a)
static func closing_evade(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	if not w.Realtime.Tactics.enabled(w,s,a,m) or not visible(w,a,b) or s.get("airborne_combat",false) or s.get("water_combat",false) or a.has("underground") or Vitals.percent(a)<30.0:return false
	var p:Dictionary=w.Realtime.Program.selected(w,s,a)
	if p.get("carrier","body_contact") not in ["body_contact","part_contact"] or (p.is_empty() and w.Realtime.pp_entry(a,"TACKLE").is_empty()):return false
	var foe:Dictionary=s.rt.motors[b.uid]
	var enemy:Dictionary=foe.get("attack",{}).get("program",{}) if foe.phase=="dash" else w.Realtime.Program.selected(w,s,b)
	return enemy.get("carrier","") in ["line","ball","net"] and not enemy.has("split") and not enemy.has("vm")
static func candidates(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,closing:bool=false)->Vector3:
	if s.get("water_combat",false) or w.Realtime.AirSkill.Water.submerged(a): return w.Realtime.AirSkill.Water.evade_direction(w,a,b,false)
	var t:Dictionary=m.threat; var at:=Motor.point3(w,a)
	var source:=Motor.unpack3(t.origin); var axis:=Motor.unpack3(t.heading).normalized()
	var side:=Vector3(-axis.y,axis.x,0).normalized()
	if side.length()<0.1: side=Vector3.RIGHT
	var choices:Array[Vector3]=[side,-side,axis,(side+axis*0.6).normalized(),(-side+axis*0.6).normalized()]
	if closing:choices.append_array([(side-axis*0.85).normalized(),(-side-axis*0.85).normalized()])
	var air:bool=s.get("airborne_combat",false) and Profiles.flies(a)
	if air: choices.append_array([Vector3.BACK,Vector3.FORWARD,(side+Vector3.BACK*0.6).normalized(),(-side+Vector3.BACK*0.6).normalized()])
	var thinker:=mind(w,a)
	var insight:=0.5*Traits.contest(thinker,"smart")+0.5*Experience.move_familiarity(thinker,"TACKLE")
	var range_px:=clampf(speed(w,a,air)*lerpf(0.45,0.8,insight),4.0,72.0)
	var best:=Vector3.ZERO; var best_score:=-INF
	var scoped:bool=w.expanded_formal_kanto and w.motion_grid_enabled and w.motion_grid.is_empty() and not a.has("underground")
	if scoped: w.motion_grid=w.SpatialMotion.grid_build(w)
	for choice in choices:
		if not air: choice.z=0.0
		if choice.length()<0.1: continue
		choice=choice.normalized()
		var length:=range_px
		# Find a real reachable segment, not an ideal endpoint behind a wall.
		while length>=2.0:
			var goal:=at+choice*length
			if goal.z>=0.0 and goal.z<=244.0 and Motor.clear3(w,a,at,goal):
				var relative:=goal-source
				var perpendicular:=relative-axis*maxf(0.0,relative.dot(axis))
				var score:=perpendicular.length()+maxf(0.0,(goal-at).dot(axis))*0.55+length*0.20
				if closing:
					# Maintain a lateral escape component but take ground toward
					# a retreating ranged opponent rather than surrendering it.
					score=perpendicular.length()*1.2-maxf(0.0,(goal-at).dot(axis))*0.8+maxf(0.0,-(goal-at).dot(axis))*1.5+length*0.20
				if score>best_score: best_score=score; best=choice
				break
			length*=0.5
	if scoped: w.motion_grid={}
	return best
# Estimate the first physical encounter from the observed heading and existing
# motor / delivery parameters. This is advice, never a hit or an immunity.
# Only commanded evasion uses this bounded additional lookahead.
static func adaptive_ground(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,side:Vector3)->Vector3:
	if not ground_jump_possible(w,s,a): return side
	var foe:Dictionary=s.rt.motors[b.uid]
	var program:Dictionary=foe.get("attack",{}).get("program",{})
	if program.is_empty() and foe.phase=="windup": program=w.Realtime.Program.selected(w,s,b)
	var move:String=program.get("base","TACKLE")
	var ranged:bool=w.Realtime.Program.ranged(move) and program.get("carrier","") in ["net","ball","line","cloud"]
	var body_lunge:bool=move in w.Realtime.SKILLS and not ranged
	if not body_lunge and not ranged: return side
	var at:=Motor.point3(w,a); var origin:=Motor.point3(w,b)
	var axis:=Motor.unpack3(m.threat.heading).normalized()
	var delta:=Vector2(axis.x,axis.y)
	if delta.length()<0.9: return side
	var ext:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
	var attack_speed:float=Motor.actor_speed(w,b,float(w.Realtime.SKILLS.get(move,w.Realtime.SKILLS.TACKLE).speed_multiplier))*w.Realtime.slow(s,foe)*w.Realtime.speed_boost(s,foe)*w.Realtime.Grip.factor(s,b.uid)
	if foe.phase=="windup":
		# The native release pays before the lunge. Estimate its resulting
		# condition rather than assuming the pre-release maximum speed.
		var energy:=clampf(float(b.energy),0.0,100.0)
		attack_speed*=lerpf(0.5,1.0,maxf(0.0,energy-float(Stamina.cost(move))/Stamina.UNIT)/100.0)/lerpf(0.5,1.0,energy/100.0)
	attack_speed=minf(Motor.COMBAT_MAX_PX,attack_speed)
	if ranged:
		var shape:Dictionary=w.Realtime.Carrier.spec(program.carrier)
		attack_speed=float(shape.speed)
		ext=w.SpatialMotion.volume(a)+Vector3.ONE*float(shape.width)
	var windup:=maxi(0,int(w.Realtime.SKILLS.get(move,w.Realtime.SKILLS.TACKLE).windup)-int(foe.age)) if foe.phase=="windup" else 0
	var velocity:=Motor.unpack(foe.velocity)
	var start:=Vector2(origin.x,origin.y)
	var hit_at:=-1
	for i in range(1,49):
		if i<=windup: continue
		var old:=start
		velocity=delta*attack_speed if ranged else Motor.accelerate(b,velocity,delta*attack_speed)
		start+=velocity*Motor.DT
		var f:=Vector3(old.x,old.y,origin.z); var t:=Vector3(start.x,start.y,origin.z)
		if (w.Realtime.Carrier.swept_box(old,start,Vector2(at.x,at.y),Vector2(ext.x,ext.y))>=0 if ranged else Motor.contact3(b,a,f,t,at)>=0):
			hit_at=i; break
	if hit_at<1: return side
	var secs:=float(hit_at)*Motor.DT
	var energy:=clampf(float(a.energy),0.0,100.0)
	var h:=Motor.Jump.height(w,a)*lerpf(0.5,1.0,maxf(0.0,energy-float(Stamina.cost("EVADE"))/Stamina.UNIT)/100.0)/lerpf(0.5,1.0,energy/100.0)
	var vz:=sqrt(2.0*Motor.Jump.GRAVITY*h)
	var predicted_z:=maxf(0.0,vz*secs-0.5*Motor.Jump.GRAVITY*secs*secs)
	var jump_margin:=predicted_z-ext.z
	if jump_margin<=1.0: return side
	var lateral:=Vector2(at.x,at.y)
	var own_velocity:=Motor.unpack(m.velocity)
	for i in range(hit_at):
		var v:=Vector2(side.x,side.y)*speed(w,a,false)
		own_velocity=Motor.accelerate(a,own_velocity,v)
		var next:=lateral+own_velocity*Motor.DT
		if not Motor.clear(w,a,lateral,next): break
		lateral=next
	var lateral_delta:=lateral-start
	var side_margin:=maxf(absf(lateral_delta.x)-ext.x,absf(lateral_delta.y)-ext.y)
	# Prefer keeping the current position if the predicted vertical clearance
	# is comparable. A plainly safer reachable side step wins.
	return Vector3.BACK if side==Vector3.ZERO or jump_margin+ext.x*0.5>=side_margin else side
static func straight_lane_clear(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	if s.get("airborne_combat",false) or s.get("water_combat",false) or a.has("underground") or not visible(w,a,b):return false
	var foe:Dictionary=s.rt.motors[b.uid];var attack:Dictionary=foe.get("attack",{});var p:Dictionary=attack.get("program",{})
	if foe.phase!="dash" or p.get("carrier","") not in ["line","ball","net"] or p.has("vm") or p.has("children") or attack.has("resume"):return false
	var t:Dictionary=m.threat
	if int(s.rt.ticks)-int(t.get("evade_tick",s.rt.ticks))<6 or float(t.get("travel",0.0))<2.0:return false
	var axis:=Motor.unpack(foe.heading)
	var from:Vector2=w.Realtime.Carrier.point(attack,axis,int(foe.age))
	var end:Vector2=w.Realtime.Carrier.point(attack,axis,w.Realtime.Program.Delivery.max_age(p))
	var at:=Motor.point(a)
	var body:Vector3=w.SpatialMotion.volume(a)
	var extent:=Vector2(body.x,body.y)+Vector2.ONE*(float(w.Realtime.Carrier.spec(p.carrier).width)+6.0)
	if w.Realtime.Carrier.swept_box(from,end,at,extent)>=0:return false
	# Approach cannot immediately re-enter the still-live lane.
	var next:=at+(Motor.point(b)-at).normalized()*minf(10.0,Motor.actor_speed(w,a,2.0)*0.15)
	return w.Realtime.Carrier.swept_box(from,end,next,extent)<0
static func choose(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,prefer_up:bool=false,adaptive:bool=false)->String:
	if not live(s,m):
		if m.phase=="evade": m.phase="ready"; m.age=0
		return "attack"
	var t:Dictionary=m.threat
	if m.phase=="evade" and t.has("evade_tick"):
		# A simple straight projectile only threatens the remaining lane.
		# Keep paid dodge evidence, but do not flee for its entire lifetime.
		if not prefer_up and not adaptive and w.Realtime.Tactics.enabled(w,s,a,m) and straight_lane_clear(w,s,a,b,m):
			m.phase="ready";m.age=0
			return "attack"
		return "evade"
	# Courage and current resource condition decide whether to counter;
	# a ready attack is not an unconditional veto on evasion.
	var cautious:bool=t.get("cautious",false)
	if not cautious: return "attack"
	if int(s.rt.ticks)<int(t.decide):
		# Continue an ordinary legal closing movement while processing a
		# ranged cue. A decision delay is not a compulsory full-body freeze.
		# No paid evade or immunity before the original reaction deadline.
		if not adaptive and not prefer_up and s.rt.motors[b.uid].phase=="windup" and closing_evade(w,s,a,b,m) and Motor.point3(w,a).distance_to(Motor.point3(w,b))>28.0:return "attack"
		return "hold"
	if t.has("evade_tick"): return "attack" if w.Realtime.Tactics.enabled(w,s,a,m) and straight_lane_clear(w,s,a,b,m) else "hold"
	var source:=Motor.unpack3(t.origin); var axis:=Motor.unpack3(t.heading)
	# An attack aimed elsewhere is not a reason to pay for an emergency dodge.
	if Motor.contact3(b,a,source,source+axis*96.0,Motor.point3(w,a))<0.0: return "attack" if w.Realtime.Program.native_attack_ready(w,s,a) else "hold"
	if not Stamina.available(a,"EVADE"): return "attack" if w.Realtime.Program.native_attack_ready(w,s,a) else "hold"
	var dir:=candidates(w,s,a,b,m,not adaptive and not prefer_up and closing_evade(w,s,a,b,m))
	if adaptive and not prefer_up and (not s.get("airborne_combat",false) or s.get("spatial_bout",false) and not Profiles.flies(a)) and not s.get("water_combat",false) and not w.Realtime.AirSkill.Water.submerged(a): dir=adaptive_ground(w,s,a,b,m,dir)
	if prefer_up:
		var at:=Motor.point3(w,a)
		if s.get("water_combat",false) or w.Realtime.AirSkill.Water.submerged(a): dir=w.Realtime.AirSkill.Water.evade_direction(w,a,b,true)
		elif ground_jump_possible(w,s,a): dir=Vector3.BACK
		else:
			if not s.get("airborne_combat",false) or not Profiles.flies(a) or at.z>=236.0 or not Motor.clear3(w,a,at,at+Vector3(0,0,8)): return "hold"
			dir=Vector3.BACK
	if dir==Vector3.ZERO: return "attack" if Stamina.available(a,"TACKLE") else "hold"
	var payment:=Stamina.spend(a,"EVADE")
	if payment.is_empty(): return "hold"
	t.evade_tick=int(s.rt.ticks); t.evade_from=Motor.pack3(Motor.point3(w,a)); t.evade_direction=Motor.pack3(dir); t.travel=0.0
	t.evade_end=t.evade_from.duplicate()
	m.phase="evade"; m.age=0
	var data:Dictionary={"session":s.id,"intent":t.intent,"tick":s.rt.ticks,"first":t.first,"identify":t.identify,"react":t.react,"decide":t.decide,"direction":t.evade_direction.duplicate(),"from":t.evade_from.duplicate(),"opponent":b.uid}
	data.merge(payment); w.event("rt_evade_started",a.uid,data)
	return "evade"
static func direction(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->Vector3:
	var t:Dictionary=m.threat; var d:=Motor.unpack3(t.evade_direction)
	var at:=Motor.point3(w,a); var next:=at+d*speed(w,a,s.get("airborne_combat",false))*Motor.DT
	if s.get("water_combat",false) or w.Realtime.AirSkill.Water.submerged(a): return w.Realtime.AirSkill.Water.evade_direction(w,a,b,d.z>0.0)
	if next.z<0.0 or next.z>244.0 or not Motor.clear3(w,a,at,next):
		d=candidates(w,s,a,b,m); t.evade_direction=Motor.pack3(d)
	return d
static func travelled(m:Dictionary,distance:float,position:Vector3)->void:
	if m.phase=="evade" and m.get("threat",{}).has("travel"):
		m.threat.travel=snappedf(float(m.threat.travel)+maxf(0.0,distance),0.000001)
		m.threat.evade_end=Motor.pack3(position)
static func probe(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,from:Vector3,to:Vector3)->void:
	var t:Dictionary=s.rt.motors[b.uid].get("threat",{})
	if m.attack.is_empty() or m.attack.has("avoid_probe") or not t.has("evade_from") or t.intent!=m.get("intent_tick",-1): return
	var before:=Motor.unpack3(t.evade_from)
	var paid_end:=Motor.unpack3(t.evade_end)
	if before.distance_to(paid_end)>1.0 and Motor.contact3(a,b,from,to,before)>=0.0 and Motor.contact3(a,b,from,to,paid_end)<0.0 and Motor.contact3(a,b,from,to,Motor.point3(w,b))<0.0:
		m.attack.avoid_probe={"from":Motor.pack3(from),"to":Motor.pack3(to),"before":t.evade_from.duplicate(),"target":Motor.pack3(Motor.point3(w,b)),"paid_end":t.evade_end.duplicate(),"travel":t.travel,"tick":int(s.rt.ticks)}
static func settle(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,receipt:Dictionary)->void:
	var observer:Dictionary=s.rt.motors[b.uid]; var t:Dictionary=observer.get("threat",{})
	var observed:bool=not t.is_empty() and int(t.intent)==int(m.get("intent_tick",-1)) and int(t.last)>=int(t.identify)
	var hit:bool=receipt.effect=="damage"
	if not observed and not hit: return
	var avoided:=false
	if observed and receipt.rt.reason=="missed" and t.has("evade_from") and float(t.travel)>1.0 and m.attack.has("avoid_probe"):
		var before:=Motor.unpack3(t.evade_from); var after:=Motor.point3(w,b)
		# Proof is a specific accepted physics step, never a speculative line
		# joining the attack's initial and final positions.
		var jump_sweep:bool=(not s.get("airborne_combat",false) or s.get("spatial_bout",false)) and float(m.attack.avoid_probe.before[2])==0.0 and float(m.attack.avoid_probe.paid_end[2])>1.0
		avoided=jump_sweep or before.distance_to(after)>1.0
		if avoided:
			receipt.rt.evade={"sweep":m.attack.avoid_probe.duplicate(true),"after":Motor.pack3(after),"travel":t.travel,"tick":t.evade_tick}
			w.event("rt_evade_completed",b.uid,{"session":s.id,"attack":m.attack.id,"proof":receipt.rt.evade.duplicate(true)})
	receipt.rt.observed=observed
	Experience.observe_move(b,"TACKLE",int(receipt.serial),hit,avoided)
static func settle_observation(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,d:Dictionary)->void:
	var t:Dictionary=s.rt.motors[b.uid].get("threat",{})
	var observed:bool=not t.is_empty() and int(t.intent)==int(m.get("intent_tick",-1)) and int(t.last)>=int(t.identify)
	var hit:bool=int(d.get("damage",0))>0
	if observed or hit:Experience.observe_move(b,str(d.move),int(d.serial),hit,false)
static func valid_threat(m:Dictionary,ticks:int)->bool:
	if m.has("intent_tick") and (not Stamina.integer(m.intent_tick) or m.intent_tick<0 or m.intent_tick>ticks): return false
	if m.has("auditory"):
		var cue:Variant=m.auditory
		if not cue is Dictionary or not cue.get("turned") is bool: return false
		for k in ["attack","first","react","expires","bearing"]:
			if not Stamina.integer(cue.get(k)): return false
		if cue.attack<1 or cue.first<0 or cue.first>ticks or cue.react<cue.first or cue.react>cue.first+180 or cue.expires<cue.react or cue.expires>cue.first+181 or int(cue.bearing) not in [2,4,6,8]: return false
		if cue.turned and ticks<cue.react: return false
	if not m.has("threat"): return true # legacy active session
	var t:Variant=m.threat
	if not t is Dictionary or not t.get("ended") is bool or not t.get("cautious") is bool: return false
	for k in ["intent","first","last","identify","react","decide"]:
		if not Stamina.integer(t.get(k)) or t[k]<0: return false
	if t.intent>t.first or t.first>t.last or t.last>ticks or t.identify<t.first or t.identify>t.first+8 or t.react<t.first or t.decide<t.react or t.decide<t.identify or t.decide>t.first+180: return false
	if not Motor.valid_triple(t.get("origin"),Coordinates.MAX_COORD) or not Motor.valid_triple(t.get("heading"),1.0) or absf(Motor.unpack3(t.heading).length()-1.0)>0.002: return false
	if t.has("evade_tick"):
		if not Stamina.integer(t.evade_tick) or t.evade_tick<t.decide or t.evade_tick>ticks or not Motor.valid_triple(t.get("evade_from"),Coordinates.MAX_COORD) or not Motor.valid_triple(t.get("evade_end"),Coordinates.MAX_COORD) or not Motor.valid_triple(t.get("evade_direction"),1.0) or Motor.unpack3(t.evade_direction).length()>1.002 or not Vitals.bounded(t.get("travel"),0,12000): return false
		if Motor.unpack3(t.evade_from).distance_to(Motor.unpack3(t.evade_end))>float(t.travel)+0.02: return false
	elif t.has("evade_from") or t.has("evade_end") or t.has("evade_direction") or t.has("travel"): return false
	return true
