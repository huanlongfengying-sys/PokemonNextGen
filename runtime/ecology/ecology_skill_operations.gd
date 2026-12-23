extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Registry of existing native operation owners. No duplicate physics or
## payment implementation. Both grammar and editor query these descriptors.
const ENERGY_TYPES=["NORMAL","FIRE","WATER","ELECTRIC","GRASS","ICE","FIGHTING","POISON","GROUND","FLYING","PSYCHIC","BUG","ROCK","GHOST","DRAGON","DARK","STEEL","FAIRY"]
const ENERGY_MATERIAL={"NORMAL":"neutral","FIRE":"heat","WATER":"liquid","ELECTRIC":"charge","GRASS":"biomass","ICE":"cold","FIGHTING":"impulse","POISON":"toxic","GROUND":"grain","FLYING":"air","PSYCHIC":"force","BUG":"fiber","ROCK":"stone","GHOST":"phase","DRAGON":"dense","DARK":"noise","STEEL":"metal","FAIRY":"stable"}
const BODY_PARTS=["mouth","beak","wing","claw","tail","talon","body","hand","foot"]
const Expr=preload("res://runtime/ecology/ecology_skill_expression.gd")
const MaterialProperties=preload("res://runtime/ecology/ecology_skill_properties.gd")
const SocialTraits=preload("res://runtime/ecology/ecology_social_traits.gd")
const EFFECT_KINDS=["damage","bind","status","heal","fortify","guard","perception"]
## Reception is a trigger, not another action or an additional damage owner.
const OBSERVATION_TRIGGERS={"seen":"被看见","heard":"被听见","sensed":"被能量感知","marked":"已有标记"}
const EFFECT_TECHNIQUES={"guard":["PROTECT","CAPABILITY_GUARD"],"heal":["RECOVER","ROOST","SLACKOFF","SOFTBOILED","CAPABILITY_HEAL"],"fortify":["HARDEN","IRONDEFENSE","CALMMIND","BULKUP","CAPABILITY_BOOST"],"bind":["STRINGSHOT","ELECTROWEB","CAPABILITY_BIND_FIBER","CAPABILITY_BIND_CHARGE"],"status":["POISONPOWDER","SLEEPPOWDER","STUNSPORE","EMBER","FLAMETHROWER","THUNDERSHOCK","THUNDERBOLT","ICEBEAM","POISONSTING","CAPABILITY_BURN","CAPABILITY_POISON","CAPABILITY_FREEZE","CAPABILITY_PARALYZE","CAPABILITY_SLEEP"],"perception":["CAPABILITY_DISTORT","CAPABILITY_OBSCURE","CAPABILITY_MISIDENTIFY","CAPABILITY_MIND_LINK","CAPABILITY_IMPRINT"]}
## Intrinsic effect declarations identify materials/physiology rather than
## learned move names. The ordinary effect owners still settle paid shares.
const INNATE_EFFECTS={
	"CAPABILITY_BIND_FIBER":{"kind":"bind","energy":["BUG"],"label":"材料纤维束缚"},
	"CAPABILITY_BIND_CHARGE":{"kind":"bind","energy":["ELECTRIC"],"label":"电荷束缚"},
	"CAPABILITY_GUARD":{"kind":"guard","energy":["NORMAL","BUG","GRASS","ICE","GROUND","ROCK","STEEL"],"label":"材料拦截屏障"},
	"CAPABILITY_BURN":{"kind":"status","energy":["FIRE"],"label":"热能灼伤"},
	"CAPABILITY_POISON":{"kind":"status","energy":["POISON"],"label":"毒素接触"},
	"CAPABILITY_FREEZE":{"kind":"status","energy":["ICE"],"label":"低温冻结"},
	"CAPABILITY_PARALYZE":{"kind":"status","energy":["ELECTRIC"],"label":"电荷麻痹"},
	"CAPABILITY_SLEEP":{"kind":"status","energy":["GRASS"],"form":"cloud","label":"草系催眠"},
	"CAPABILITY_DISTORT":{"kind":"perception","energy":["PSYCHIC","GHOST","DARK"],"label":"感知位置偏移","axis":"turn"},
	"CAPABILITY_OBSCURE":{"kind":"perception","energy":["PSYCHIC","GHOST","DARK"],"label":"感知遮蔽","axis":"mask"},
	"CAPABILITY_MISIDENTIFY":{"kind":"perception","energy":["PSYCHIC","GHOST","DARK"],"label":"感知身份替换","axis":"identity"},
	"CAPABILITY_MIND_LINK":{"kind":"perception","energy":["PSYCHIC","GHOST"],"label":"意识交换","axis":"mind"},
	"CAPABILITY_IMPRINT":{"kind":"perception","energy":["PSYCHIC","GHOST","DARK"],"label":"持续感知印记","axis":"imprint"}
}
static func effect_energy_share(mix:Dictionary,technique:String)->int:
	var n:=0
	for t in INNATE_EFFECTS.get(technique,{}).get("energy",[]): n+=int(mix.get(t,0))
	return n
const DELIVERY_MODES=["pulse","pierce","attach","sequence"]
const MOVEMENT={
	"track":{"rate":[1,2,3,4,5,6,7,8,9,10]},
	"turn":{"degrees":[-60,-45,-30,-15,-5,5,15,30,45,60]},
	"wait":{"ticks":[1,2,3,4,5]},
	"velocity":{"percent":[25,50,75,100]},
	"accelerate":{"rate":[30,60,120],"percent":[25,50,75,100]},
	"near":{"distance":[16,24,32,48]},
	"distance":{"pixels":[8,16,24]},
	"anchor":{},"resume":{},"untrack":{},"reflect":{"count":[1]},
	"shape":{"form":[]}
}
const VM_EXTRA=["after_bounce","repeat","while","if","await","contact_on","contact_off","remember","motion","parallel","actuate","aim","inherit"]
const GRAMMAR_THRESHOLDS={"age":[2,4,8,12],"target_distance":[12,20,28,40],"travel":[8,16,32,48],"speed":[25,50,75]}
const CARRIER_METRICS={"age":180,"travel":576,"target_distance":512,"bounces":2,"speed":100,"height":244,"anchored":1,"body_part":9,"extension":100}
const BIO_METRICS={"self_hunger":100,"self_thirst":100,"self_stress":100,"self_sleep":100,"target_energy":100}
const HISTORY_METRICS={"last_damage":100000,"last_contact":1,"last_binding":120,"last_spent":6000,"last_shift":96,"last_material_heat":100,"last_material_moisture":100,"last_material_conductivity":100,"last_material_cohesion":100,"last_material_rigidity":100,"last_material_toxicity":100,"last_material_porosity":100,"last_material_density":100,"last_material_suspension":100,"last_material_opacity":100,"last_material_emission":100,"last_material_diffusion":100,"last_material_fracture":100,"last_material_fluidity":100,"last_material_buoyancy":100}
const WORLD_METRICS={"self_hp":100,"target_hp":100,"self_energy":100,"target_distance":512,"height":4096,"target_height":4096,"visible":1,"self_bound":1,"target_bound":1,"wet":1,"frozen":1,"temperature":55,"self_hunger":100,"self_thirst":100,"self_stress":100,"self_sleep":100,"target_energy":100}
const REACTION_METRICS={"received_hit":1,"received_damage":100,"self_anger":100}
const LIVE_METRICS={"self_hp":100,"target_hp":100,"self_energy":100,"visible":1,"self_bound":1,"target_bound":1,"wet":1,"frozen":1,"temperature":55,"source_height":4096,"target_height":4096,"self_hunger":100,"self_thirst":100,"self_stress":100,"self_sleep":100,"target_energy":100}
const MOTION_METRICS={"target_speed":200,"closing_speed":400,"target_elevation":488,"target_dx":Coordinates.MAX_COORD,"target_dy":Coordinates.MAX_COORD,"target_dz":488,"target_vx":200,"target_vy":200,"target_vz":200}
const LEGACY_GUARDS=["always","wounded","near","bound","unbound"]
const GUARD_NAMES=["无条件","受伤","近距离","已束缚","未束缚"]
static func vm_operation(op:String)->bool:
	return MOVEMENT.has(op) or op in VM_EXTRA
static func sample_vm(rng:RandomNumberGenerator,forms:Array)->Dictionary:
	var choices:Array=MOVEMENT.keys()
	if forms.is_empty(): choices.erase("shape")
	var op:String=choices[rng.randi_range(0,choices.size()-1)]
	var row:Dictionary={"op":op}
	for field in MOVEMENT[op]:
		var choices_for_field:Array=forms if field=="form" else MOVEMENT[op][field]
		row[field]=choices_for_field[0] if choices_for_field.size()==1 else choices_for_field[rng.randi_range(0,choices_for_field.size()-1)]
	return row
static func known_roots(w,a:Dictionary,P)->Array:
	var roots:Array=[]
	for slot in a.moves:
		if P.FORMS.has(slot.id) and slot.id not in roots: roots.append(slot.id)
	for move in P.Capability.available_bases(a,w):
		if P.FORMS.has(move) and move not in roots: roots.append(move)
	return roots
static func family(P,p:Dictionary)->String:
	var base:String=p.base
	if P.ranged(base): return "carrier"
	if P.melee(base) or p.carrier=="body_contact": return "body"
	if P.boost(base) or P.recovery(base) or P.barrier(base) or P.morph(base): return "self"
	return str(p.carrier)
static func callable_actions(w,a:Dictionary,P)->Dictionary:
	var out:Dictionary={}
	if P.Human.is_actor(a):
		for part in ["hand","foot","body"]:
			var p:Dictionary=P.Human.basic(P,part)
			out[P.recipe_key(p)]=p
	for move in known_roots(w,a,P):
		var p:Dictionary=P.native_recipe(w,move)
		if not p.is_empty() and P.chain_allowed(w,a,p): out[P.recipe_key(p)]=p
	for rec in P.records(a).values():
		if P.chain_allowed(w,a,rec.recipe): out[P.recipe_key(rec.recipe)]=rec.recipe
	return out
static func integer(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and int(v)==v
static func guard_valid(v:Variant,depth:int=0,material:bool=false)->bool:
	if v is String: return v in LEGACY_GUARDS
	if not v is Dictionary or depth>=4: return false
	match v.get("op"):
		"all","any":
			return v.size()==2 and v.get("items") is Array and v.items.size()>=2 and v.items.size()<=4 and v.items.all(func(x):return guard_valid(x,depth+1,material))
		"not": return v.size()==2 and guard_valid(v.get("item"),depth+1,material)
		"gte","lte","eq":
			var limits:=WORLD_METRICS.merged(HISTORY_METRICS).merged(REACTION_METRICS)
			if material: limits.merge(MaterialProperties.LIMITS)
			if v.size()==3 and v.has("left") and v.has("right"):
				return not Expr.compile(v.left,limits).is_empty() and not Expr.compile(v.right,limits).is_empty()
			return v.size()==3 and limits.has(v.get("metric")) and integer(v.get("value")) and v.value>=0 and v.value<=limits[v.metric]
	return false
static func normalize_guard(v:Variant,material:bool=false)->Variant:
	if v is String: return v
	if v.op in ["all","any"]: return {"op":v.op,"items":v.items.map(func(x):return normalize_guard(x,material))}
	if v.op=="not": return {"op":"not","item":normalize_guard(v.item,material)}
	var limits:=WORLD_METRICS.merged(HISTORY_METRICS).merged(REACTION_METRICS)
	if material: limits.merge(MaterialProperties.LIMITS)
	if v.has("left"): return {"op":v.op,"left":Expr.compile(v.left,limits),"right":Expr.compile(v.right,limits)}
	return {"op":v.op,"metric":v.metric,"value":int(v.value)}
static func sense(w,s:Dictionary,a:Dictionary,P,target:String="")->Dictionary:
	if target=="": target=P.Group.opponent(s,a.uid)
	if not w.animals.has(target): return {}
	var b:Dictionary=w.animals[target]
	var from:Vector3=w.Motor.point3(w,a); var to:Vector3=w.Realtime.Cognition.perceived_point(w,a,b)
	var cell:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0))
	var ticks:int=int(s.rt.ticks)
	var visible:bool=not w.Realtime.SpaceSkill.phased(w,b) and not a.has("underground") and not b.has("underground") and int(w.Realtime.Cognition.perception(w,a,b).get("mask",0))<50 and w.Habitat.sight_clear(w,from,w.Motor.point3(w,b))
	return {"self_hp":w.Vitals.percent(a),"target_hp":w.Vitals.percent(b),"self_energy":float(a.energy),"target_distance":from.distance_to(to),"height":absf(from.z),"target_height":absf(to.z),"visible":int(visible),"self_bound":int(int(s.rt.motors[a.uid].get("net_until",0))>ticks or P.Grip.caught(s,a.uid) or w.Realtime.Secondary.trapped(s,s.rt.motors[a.uid])),"target_bound":int(int(s.rt.motors[target].get("net_until",0))>ticks or P.Grip.caught(s,target) or w.Realtime.Secondary.trapped(s,s.rt.motors[target])),"wet":int(w.water_cells.has(w.key(cell)) and from.z<=0.0),"frozen":int(w.environment_enabled and w.Entities.frozen_at(w,cell)),"temperature":float(a.get("body_temperature",w.Profiles.get_profile(a).thermal.optimum))}.merged(biological(a,b))
static func biological(a:Dictionary,b:Dictionary)->Dictionary:
	return {"self_hunger":float(a.hunger),"self_thirst":float(a.thirst),"self_stress":float(a.stress),"self_sleep":float(a.sleep_pressure),"target_energy":float(b.energy)}
# Reuse the same guard interpreter and physical recipe roles for autonomous
# decisions. These weights never pay for or release a move. The caller's
# native availability, authorization and collision gates remain the owner.
const TACTICAL_WEIGHTS=[
	{"role":"bind","traits":["coordination","training"],"requires":"contact","when":{"op":"all","items":[{"op":"eq","metric":"visible","value":1},{"op":"eq","metric":"target_bound","value":0},{"op":"gte","metric":"target_distance","value":24},{"op":"gte","metric":"self_energy","value":35}]},"baseline":80.0},
	{"role":"contact","traits":["coordination","training"],"when":{"op":"all","items":[{"op":"eq","metric":"visible","value":1},{"op":"eq","metric":"target_bound","value":1}]},"weight":35.0},
	{"role":"damage","traits":["resolve"],"when":{"op":"all","items":[{"op":"eq","metric":"visible","value":1},{"op":"eq","metric":"received_hit","value":1},{"op":"gte","metric":"self_hp","value":45},{"op":"gte","metric":"self_energy","value":35}]},"weight":15.0},
	{"role":"guard","traits":["rescue","resolve"],"when":{"op":"all","items":[{"op":"lte","metric":"self_hp","value":45},{"op":"gte","metric":"self_energy","value":25}]},"weight":25.0},
	{"role":"bind","traits":["rescue"],"when":{"op":"all","items":[{"op":"eq","metric":"ally_danger","value":1},{"op":"eq","metric":"target_bound","value":0}]},"baseline":130.0},
	{"role":"damage","traits":["rescue"],"when":{"op":"eq","metric":"ally_danger","value":1},"weight":30.0}
]
static func decision_sample(w,s:Dictionary,a:Dictionary,P,traits:Array)->Dictionary:
	if traits.is_empty():return {}
	var sample:=sense(w,s,a,P)
	if sample.is_empty():return sample
	# The already bounded motor cue is a genuine combat receipt, not a
	# second history scan or a fabricated hit. Require current foe and age.
	var cue:Dictionary=s.rt.motors[a.uid].get("partner_cues",{}).get("hurt",{})
	var age:int=int(s.rt.ticks)-int(cue.get("tick",-10000))
	sample.received_hit=int(cue.get("foe","")==P.Group.opponent(s,a.uid) and int(cue.get("serial",0))>0 and age>=0 and age<=180)
	# The same real threatened-ally observation already used by the group
	# target selector now participates in ordinary action utility too.
	var uid:String=P.Group.opponent(s,a.uid)
	sample.ally_danger=0
	if "rescue" in traits and s.get("group",false) and s.rt.motors.has(uid) and w.animals.has(uid):
		sample.ally_danger=int(P.Partner.rescue_bias(w,s,a,w.animals[uid],s.rt.motors[uid],bool(sample.visible))>0.0)
	return sample
static func decision_roles(w,P,p:Dictionary)->Array:
	var roles:Array=[]
	# A compound recipe is a composition of the same physical operations.
	# Recognize the admitted leaves, not the artificial carrier name.
	if p.get("carrier","")=="compound":
		for i in range(p.get("split",[]).size()):
			for role in decision_roles(w,P,P.Capability.compound_leaf(p,i)):
				if role not in roles:roles.append(role)
		return roles
	if p.carrier=="net":roles.append("bind")
	# Carrier power is potential, not an assertion that its allocation
	# includes damage. A pure bind/status payload must remain non-damaging.
	if P.attack_power(w,p)>0 and (not p.has("payload") or p.payload.any(func(e):return e.kind=="damage" and int(e.share)>0)):
		roles.append("damage")
		if p.carrier in ["part_contact","body_contact"]:roles.append("contact")
	if P.barrier(p.base):roles.append("guard")
	if P.recovery(p.base):roles.append("heal")
	if P.boost(p.base):roles.append("fortify")
	if p.carrier=="self_space" and p.get("space",{}).get("direction","")=="away":roles.append("retreat")
	for effect in p.get("payload",[]):
		if effect.kind not in roles:roles.append(effect.kind)
	return roles
# Nominal carrier strength is not all assigned to damage. Compose the
# actual allocated shares, without inventing another attack power owner.
static func damage_fraction(p:Dictionary)->float:
	if p.get("carrier","")=="compound":
		var total:=0.0
		for row in p.get("split",[]):total+=float(row.share)*damage_fraction(row)/100.0
		return clampf(total,0.0,1.0)
	if not p.has("payload"):return 1.0
	var total:=0.0
	for row in p.payload:
		if row.kind=="damage":total+=float(row.share)/100.0
	return clampf(total,0.0,1.0)
static func decision_utility(w,P,p:Dictionary,sample:Dictionary,traits:Array,merit:float,available_roles:Array)->float:
	if sample.is_empty():return merit
	var roles:=decision_roles(w,P,p)
	var weight:=0.0
	for row in TACTICAL_WEIGHTS:
		if row.role not in roles or not row.traits.any(func(t):return t in traits) or (row.has("requires") and row.requires not in available_roles) or not P.VM.Flow.matches(row.when,sample):continue
		# An explicitly declared utility can admit a non-damaging action
		# that had no ordinary attack score. Never revive an immune attack.
		if row.has("baseline") and "damage" not in roles:merit=maxf(merit,float(row.baseline))
		weight+=float(row.get("weight",0.0))
	return merit+weight if is_finite(merit) else merit

## A single context response for all legal partner actions. Temperament
## modifies willingness under risk, never capability, damage or payment.
static func temperament_context(w,a:Dictionary,b:Dictionary={})->float:
	if a.get("custody","")!="trainer" and SocialTraits.lived(a,"trauma")==0:return 0.0
	var risk:=maxf(maxf(1.0-w.Vitals.percent(a)/100.0,1.0-float(a.energy)/100.0),float(a.stress)/100.0)
	return clampf((0.5-float(SocialTraits.traits(a).courage))*risk+SocialTraits.fear(a,str(b.get("uid","")),w.minute),-0.35,0.50)
static func temperament_utility(w,P,p:Dictionary,merit:float,caution:float)->float:
	if not is_finite(merit) or is_zero_approx(caution):return merit
	var roles:=decision_roles(w,P,p)
	var defensive:=roles.any(func(role):return role in ["guard","heal","retreat","bind"])
	var exposure:=1.0 if "contact" in roles else 0.45 if "damage" in roles else 0.0
	return merit*(1.0+caution*(1.0 if defensive else -exposure))
static func lived_context(a:Dictionary)->Dictionary:
	var out:Dictionary={}
	for key in ["contact","ranged","guard"]:
		if SocialTraits.lived(a,key)>0:out[key]=SocialTraits.proficiency(a,key)
	return out
static func lived_utility(w,P,p:Dictionary,merit:float,learned:Dictionary)->float:
	if learned.is_empty() or not is_finite(merit) or merit<=0:return merit
	var roles:=decision_roles(w,P,p)
	var key:="contact" if "contact" in roles else "ranged" if "damage" in roles else "guard" if "guard" in roles else ""
	return merit*(1.0+0.18*float(learned.get(key,0.0)))
static func live_sample(w,a:Dictionary,b:Dictionary,keys:Array)->Dictionary:
	if keys.is_empty(): return {}
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var from:Vector3=w.Motor.point3(w,a); var to:Vector3=w.Motor.point3(w,b)
	var cell:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0))
	var motors:Dictionary=s.get("rt",{}).get("motors",{})
	var ticks:int=int(s.get("rt",{}).get("ticks",0))
	var readings:Dictionary={
		"self_hp":w.Vitals.percent(a),"target_hp":w.Vitals.percent(b),"self_energy":float(a.energy),
		"source_height":absf(from.z),"target_height":absf(to.z),
		"self_bound":int(motors.has(a.uid) and (int(motors[a.uid].get("net_until",0))>ticks or w.Realtime.Program.Grip.caught(s,a.uid) or w.Realtime.Secondary.trapped(s,motors[a.uid]))),
		"target_bound":int(motors.has(b.uid) and (int(motors[b.uid].get("net_until",0))>ticks or w.Realtime.Program.Grip.caught(s,b.uid) or w.Realtime.Secondary.trapped(s,motors[b.uid]))),
		"wet":int(w.water_cells.has(w.key(cell)) and from.z<=0.0),
		"frozen":int(w.environment_enabled and w.Entities.frozen_at(w,cell)),
		"temperature":float(a.get("body_temperature",w.Profiles.get_profile(a).thermal.optimum))}
	if "visible" in keys: readings.visible=int(w.Realtime.Cognition.visible(w,a,b))
	if keys.any(func(k):return BIO_METRICS.has(k)): readings.merge(biological(a,b))
	var out:Dictionary={}
	for key in keys:
		# Canonical hundredths, no NaN or unbounded observations.
		out[key]=snappedf(clampf(float(readings.get(key,0)),0,float(LIVE_METRICS[key])),0.01)
	return out
static func valid_sample(row:Variant,keys:Array)->bool:
	if not row is Dictionary or row.size()!=keys.size(): return false
	for k in keys:
		var v:Variant=row.get(k)
		if not (v is int or v is float) or not is_finite(float(v)) or v<0 or v>LIVE_METRICS[k] or absf(float(v)*100.0-roundf(float(v)*100.0))>0.0001: return false
		if k in ["visible","self_bound","target_bound","wet","frozen"] and not integer(v): return false
	return true
static func evaluate(w,s:Dictionary,a:Dictionary,P,g:Variant,recipe:Dictionary={})->bool:
	if not guard_valid(g,0,not recipe.is_empty()): return false
	if g is String:
		if g=="always": return true
		if g=="wounded": return w.Vitals.percent(a)<75.0
		return P.condition_met(w,s,a,{"condition":g})
	match g.op:
		"all": return g.items.all(func(x):return evaluate(w,s,a,P,x,recipe))
		"any": return g.items.any(func(x):return evaluate(w,s,a,P,x,recipe))
		"not":
			if not guard_observed(w,s,a,P,g.item,recipe): return false
			return not evaluate(w,s,a,P,g.item,recipe)
	return P.VM.Flow.matches(g,guard_context(w,s,a,P,recipe,P.VM.Flow.metrics_used(g)))
static func guard_context(w,s:Dictionary,a:Dictionary,P,recipe:Dictionary,keys:Array=[])->Dictionary:
	var context:=sense(w,s,a,P)
	if not recipe.is_empty(): context.merge(P.Payload.Chemistry.properties(recipe,{},0))
	if keys.any(func(k):return HISTORY_METRICS.has(k)): context.merge(prior_action(w,a,P))
	if keys.any(func(k):return REACTION_METRICS.has(k)):context.merge(reaction_context(w,s,a,P))
	return context
static func reaction_context(w,s:Dictionary,a:Dictionary,P)->Dictionary:
	# A counter opportunity is consumed by the next real paid release.
	# The anger estimate persists longer, but only from actual harm.
	var now:int=int(s.rt.ticks)
	var target:String=P.Group.opponent(s,a.uid)
	var damage_now:=0.0;var anger:=0.0;var consumed:=false
	var hp:float=maxf(1.0,float(w.Vitals.maximum(a)))
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i];var d:Dictionary=e.data
		if d.get("session","")!=s.id:continue
		if e.kind=="rt_move_released" and e.uid==a.uid:consumed=true
		if e.kind!="hit" or e.uid!=a.uid or d.get("amount",0)<=0 or not d.has("rt"):continue
		var age:int=now-int(d.rt.tick)
		if age<0 or age>600:continue
		var fraction:=float(d.amount)*100.0/hp
		anger+=fraction*(1.0-float(age)/600.0)
		if not consumed and age<=180 and d.get("attacker","")==target:damage_now+=fraction
	return {"received_hit":int(damage_now>0.0),"received_damage":clampf(damage_now,0.0,100.0),"self_anger":clampf(anger*1.5+float(a.stress)*float(w.Realtime.Traits.traits(a).courage)*0.25,0.0,100.0)}
## The existing paid chain cursor identifies the prior terminal receipt.
## No new persistent memory ledger, no inferred or fabricated contact.
static func prior_action(w,a:Dictionary,P)->Dictionary:
	var cursor:Dictionary=a.get("skill_chain_progress",{})
	if cursor.is_empty() or not a.has("skill_chain"): return {}
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i]; var d:Dictionary=e.data
		if e.uid!=a.uid or e.kind!="battle_action" or d.get("serial",0)!=cursor.serial: continue
		if not P.chain_stamp_valid(d.get("chain")) or d.chain.plan!=P.chain_signature(a.skill_chain) or d.chain.path!=cursor.path or d.chain.since!=a.get("skill_chain_since",0) or not w.Realtime.Stamina.valid_cost(d,d.move): return {}
		var proof:Dictionary=d.get("rt",{})
		var contact:Dictionary=proof.get("body",proof.get("carrier",proof.get("air_contact",{})))
		var context:Dictionary={"last_damage":int(d.damage),"last_contact":int(proof.get("reason")=="contact"),"last_spent":int(d.stamina_cost),"last_binding":int(proof.get("payload_bind",{}).get("duration",0))}
		if proof.get("reason")=="space" and proof.has("space"):
			context.last_shift=roundi(w.Motor.unpack(proof.space.from).distance_to(w.Motor.unpack(proof.space.to)))
		if proof.get("reason")=="contact" and d.has("program") and not contact.is_empty():
			var physical:Dictionary=P.Payload.Chemistry.properties(d.program,contact.get("resume",{}),P.Payload.Chemistry.contact_tick(contact))
			for key in physical: context["last_"+key]=physical[key]
		return context
	return {}
static func guard_observed(w,s:Dictionary,a:Dictionary,P,g:Variant,recipe:Dictionary={})->bool:
	if g is String: return g in ["always","wounded"] or not sense(w,s,a,P).is_empty()
	if g.op in ["all","any"]: return g.items.all(func(x):return guard_observed(w,s,a,P,x,recipe))
	if g.op=="not": return guard_observed(w,s,a,P,g.item,recipe)
	return P.VM.Flow.observed(g,guard_context(w,s,a,P,recipe,P.VM.Flow.metrics_used(g)))
