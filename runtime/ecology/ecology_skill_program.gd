extends RefCounted
const Operations=preload("res://runtime/ecology/ecology_skill_operations.gd")
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
const AbilityEffects=preload("res://runtime/ecology/ecology_ability_effects.gd")
const Human=preload("res://runtime/ecology/ecology_human_skill.gd")
const Framework=preload("res://runtime/ecology/ecology_skill_framework.gd")
const Capability=preload("res://runtime/ecology/ecology_skill_capabilities.gd")
const Energy=preload("res://runtime/ecology/ecology_energy_mastery.gd")
const Formation=preload("res://runtime/ecology/ecology_skill_formation.gd")
const Wisdom=preload("res://runtime/ecology/ecology_combat_wisdom.gd")
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const Branch=preload("res://runtime/ecology/ecology_skill_branches.gd")
const Payload=preload("res://runtime/ecology/ecology_skill_payload.gd")
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Registry=preload("res://runtime/ecology/ecology_skill_registry.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
## Bounded declarative skill recipes. Stage A supports contact only.
## The existing TACKLE executor remains the sole movement/payment/hit authority.
const TYPES=Operations.ENERGY_TYPES
const Grid=preload("res://runtime/ecology/ecology_skill_grid.gd")
const BodySkill=preload("res://runtime/ecology/ecology_skill_body.gd")
const Boost=preload("res://runtime/ecology/ecology_skill_boost.gd")
const EnvironmentSkill=preload("res://runtime/ecology/ecology_skill_environment.gd")
const Recovery=preload("res://runtime/ecology/ecology_skill_recovery.gd")
const Grip=preload("res://runtime/ecology/ecology_skill_grip.gd")
const Counter=preload("res://runtime/ecology/ecology_skill_counter.gd")
const Combo=preload("res://runtime/ecology/ecology_skill_combo.gd")
const Sound=preload("res://runtime/ecology/ecology_skill_sound.gd")
const Area=preload("res://runtime/ecology/ecology_skill_area.gd")
const Morph=preload("res://runtime/ecology/ecology_skill_morph.gd")
const SpaceSkill=preload("res://runtime/ecology/ecology_skill_space.gd")
const Group=preload("res://runtime/ecology/ecology_skill_group.gd")
const CopySkill=preload("res://runtime/ecology/ecology_skill_copy.gd")
const FORMS=Registry.FORMS
const MASTERY_HITS:=3
static func ranged(move:String)->bool:
	return FORMS.get(move,"") in ["net","ball","line","cloud"]
static func melee(move:String)->bool:
	return FORMS.get(move,"")=="part_contact"
static func boost(move:String)->bool:
	return FORMS.get(move,"")=="self_boost"
static func recovery(move:String)->bool:
	return FORMS.get(move,"")=="self_heal"
static func sound(move:String)->bool:
	return FORMS.get(move,"")=="sound"
static func area(move:String)->bool:
	return FORMS.get(move,"")=="area"
static func morph(move:String)->bool:
	return FORMS.get(move,"")=="self_morph"
static func copy_move(move:String)->bool:
	return FORMS.get(move,"")=="copy"
static func transform(move:String)->bool:
	return FORMS.get(move,"")=="transform"
static func spatial_shift(move:String)->bool:
	return FORMS.get(move,"")=="self_space"
static func trigger_for(move:String)->String:
	if spatial_shift(move): return "self_apply"
	return "self_guard" if barrier(move) else "self_apply" if boost(move) or recovery(move) or morph(move) or copy_move(move) or transform(move) else "sound_arrival" if sound(move) else "area_arrival" if area(move) else "swept_contact"
static func effect_for(move:String)->String:
	if spatial_shift(move): return "space"
	if move in Registry.STATUS_CONTACT: return "status"
	if Registry.DEBUFFS.has(move):return "debuff"
	return "intercept" if barrier(move) else "boost" if boost(move) else "heal" if recovery(move) else "debuff" if sound(move) else "morph" if morph(move) else "copy" if copy_move(move) else "transform" if transform(move) else "weighted_damage"
static func barrier(move:String)->bool:
	return FORMS.get(move,"")=="barrier"
const MAX_TRIALS:=10000
static func integral(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and floorf(float(v))==float(v)
## Public compiler accepts compact compatibility recipes or a strictly typed
## instruction sequence. It emits one canonical execution plan for both.
static func compile(recipe:Variant)->Dictionary:
	if recipe is Dictionary and recipe.has("nodes"):
		if recipe.has("base"): return compile_graph(recipe)
		var graph:=lower_invention_graph(recipe)
		return {} if graph.is_empty() else compile_graph(graph)
	if recipe is Dictionary and not recipe.has("base"): return compile_contact(Capability.lower_invention(recipe))
	return compile_contact(recipe)
static func lower_invention_graph(raw:Dictionary)->Dictionary:
	if raw.has("base") or raw.size()!=2+(1 if raw.has("part") else 0) or not raw.has("version") or not raw.get("nodes") is Array or raw.nodes.size()>32: return {}
	var shapes:Array=raw.nodes.filter(func(n):return n is Dictionary and n.get("op")=="shape")
	if shapes.size()!=1: return {}
	var description:Dictionary={"carrier":shapes[0].get("form",""),"mix":{}}
	if raw.has("part"): description.part=raw.part
	var lowered:=Capability.lower_invention(description)
	if lowered.is_empty(): return {}
	return {"version":raw.version,"base":lowered.base,"nodes":raw.nodes}
# Carrier learning is a transferable technique. Compatible projectile shapes
# use the existing shared sweep and budget; no arbitrary effect is granted.
static func payload_allowed(move:String)->bool:
	return (ranged(move) or melee(move)) and Combo.count(move)==0 and not Counter.RULES.has(move) and not Registry.ACTION_RULES.has(move) and move not in Grip.MOVES
static func has_payload(recipe:Dictionary)->bool:
	return recipe.has("payload") or recipe.get("split",[]).any(func(c):return c.has("payload"))
static func has_vm(recipe:Dictionary)->bool:
	return recipe.get("coalesce",false) or recipe.has("topology") or recipe.has("fork_after") or recipe.has("vm") or recipe.get("split",[]).any(func(c):return c.has("vm"))
static func shape_allowed(move:String,shape:String)->bool:
	if move==Capability.ID and shape=="compound": return true
	return FORMS.get(move,"")==shape or ranged(move) and shape in ["ball","line","net","cloud"]
static func energy_types(w,a:Dictionary)->Array:
	return Energy.elements(w,a)
static func shape_known(a:Dictionary,shape:String)->bool:
	if shape in a.get("battle_transform",{}).get("techniques",[]): return true
	for slot in a.moves:
		if FORMS.get(slot.id,"")==shape: return true
	return shape in w_profile(a).get("techniques",[])
static func w_profile(a:Dictionary)->Dictionary:
	return BodySkill.Profiles.get_profile(a)
static func compile_graph(graph:Dictionary)->Dictionary:
	if graph.size()!=3 or not integral(graph.get("version")) or graph.version!=1 or not FORMS.has(graph.get("base")) or not graph.get("nodes") is Array: return {}
	var nodes:Array=graph.nodes
	if nodes.size()<4 or nodes.size()>32: return {}
	var payload:Array=[]; var code:Array=[]; var shape:=""; var mix:Dictionary={}; var phase:=0; var pattern:Array=[]; var delay:=0; var condition:Variant=""; var multi:=false; var delivery:Dictionary={}; var fork_after:=0; var merge_after:=0; var topology:Array=[]; var coalesce:=false; var couple:=false; var after_fusion:Array=[]; var materialize:=false;var structural:=false; var reaction_interval:=0; var spatial:Dictionary={};var output:=100;var formation:Dictionary={};var brace:=0; var morph_policy:Dictionary={}
	for n in nodes:
		if not n is Dictionary or not n.get("op") is String: return {}
		match n.op:
			"charge":
				if phase!=0 or n.size()!=3 or n.get("type") not in TYPES or mix.has(n.type) or not integral(n.get("share")): return {}
				mix[n.type]=n.share
			"formation":
				if phase!=1 or n.size()!=2 or not formation.is_empty():return {}
				formation=Formation.compile(n.get("value"))
				if formation.is_empty():return {}
			"output":
				if phase!=1 or output!=100 or n.size()!=2 or not integral(n.get("percent")) or n.percent<125 or n.percent>600 or int(n.percent)%25!=0:return {}
				output=int(n.percent)
			"brace":
				if phase!=1 or brace!=0 or n.size()!=2 or not integral(n.get("percent")) or n.percent<10 or n.percent>60 or int(n.percent)%10!=0:return {}
				brace=int(n.percent)
			"shape":
				if phase!=0 or mix.is_empty() or n.size()!=2 or not shape_allowed(str(graph.base),str(n.get("form",""))): return {}
				shape=n.form; phase=1
			"materialize":
				if phase!=1 or n.size()!=1 or materialize: return {}
				materialize=true
			"structural":
				if phase!=1 or not materialize or structural or n.size()!=1:return {}
				structural=true
			"relocate":
				if phase!=1 or not spatial_shift(str(graph.base)) or n.size()!=2 or not spatial.is_empty(): return {}
				spatial=SpaceSkill.compile(n.get("policy"))
				if spatial.is_empty(): return {}
			"morph":
				if phase!=1 or graph.base!=Capability.MORPH or n.size()!=2 or not morph_policy.is_empty():return {}
				morph_policy=Morph.compile(n.get("policy"))
				if morph_policy.is_empty():return {}
			"reaction_clock":
				if phase!=1 or not materialize or n.size()!=2 or reaction_interval>0 or not integral(n.get("ticks")) or n.ticks<1 or n.ticks>60: return {}
				reaction_interval=int(n.ticks)
			"split":
				if phase!=1 or not ranged(str(graph.base)) or n.size()!=2 or not n.get("children") is Array or n.children.size()<2: return {}
				pattern=n.children; phase=4
			"fork":
				if phase!=4 or fork_after>0 or n.size()!=2 or not integral(n.get("ticks")) or n.ticks<1 or n.ticks>20: return {}
				fork_after=int(n.ticks)
			"merge":
				if phase!=4 or fork_after<=0 or merge_after>0 or n.size()!=2 or not integral(n.get("ticks")) or n.ticks<=fork_after or n.ticks>45: return {}
				merge_after=int(n.ticks)
			"topology":
				if phase!=4 or not topology.is_empty() or n.size()!=2 or not n.get("phases") is Array: return {}
				topology=n.phases
			"coalesce":
				if phase not in [1,4] or n.size()!=1 or coalesce: return {}
				coalesce=true
			"couple":
				if phase not in [1,4] or n.size()!=1 or couple: return {}
				couple=true
			"after_fusion":
				if phase not in [1,4] or not couple or not pattern.is_empty() or n.size()!=2 or not after_fusion.is_empty(): return {}
				after_fusion=VM.compile(n.get("code"))
				if after_fusion.is_empty(): return {}
			"wait":
				if phase not in [1,4] or not ranged(str(graph.base)) or n.size()!=2 or not integral(n.get("ticks")) or n.ticks<1 or n.ticks>20: return {}
				delay=int(n.ticks); phase=5
			"branch":
				if phase not in [1,4,5] or n.size()!=2 or not release_guard_valid(n.get("when")): return {}
				condition=n.when; phase=6
			"trajectory":
				if phase not in [1,4,5,6] or n.size()!=2 or not (ranged(str(graph.base)) or melee(str(graph.base)) and payload_allowed(str(graph.base))): return {}
				code=VM.compile(n.get("code"))
				if code.is_empty(): return {}
				phase=7
			"payload":
				if phase not in [1,4,5,6,7] or n.size()!=2 or not payload_allowed(str(graph.base)): return {}
				payload=Payload.compile(n.get("rows"))
				if payload.is_empty(): return {}
				phase=8
			"delivery":
				if phase not in [1,4,5,6,7,8] or n.size()!=2: return {}
				delivery=Delivery.compile(n.get("policy"))
				if delivery.is_empty(): return {}
				phase=10
			"multi":
				if phase not in [4,5,6,7,8,10] or n.size()!=1 or (pattern.is_empty() and delivery.is_empty()): return {}
				multi=true; phase=9
			"trigger":
				if phase not in [1,4,5,6,7,8,9,10] or n.size()!=(3 if n.has("policy") else 2) or (n.get("event")!=trigger_for(str(graph.base)) and not Operations.OBSERVATION_TRIGGERS.has(n.get("event"))): return {}
				if n.has("policy") and not Operations.OBSERVATION_TRIGGERS.has(n.event):return {}
				phase=2
			"effect":
				if phase!=2 or n.size()!=2 or n.get("kind")!=effect_for(str(graph.base)): return {}
				phase=3
			_: return {}
	if phase!=3: return {}
	var recipe:Dictionary={"base":graph.base,"carrier":shape,"mix":mix}
	if output>100:recipe.output=output
	if brace>0:recipe.brace=brace
	if not formation.is_empty():recipe.formation=formation
	if not spatial.is_empty(): recipe.space=spatial
	if not morph_policy.is_empty():recipe.morph=morph_policy
	if materialize: recipe.materialize=true
	if structural:recipe.structural=true
	if reaction_interval>0: recipe.reaction_interval=reaction_interval
	if not pattern.is_empty(): recipe.split=pattern
	if fork_after>0: recipe.fork_after=fork_after
	if merge_after>0: recipe.merge_after=merge_after
	if not topology.is_empty(): recipe.topology=topology
	if coalesce: recipe.coalesce=true
	if couple: recipe.couple=true
	if not after_fusion.is_empty(): recipe.after_fusion=after_fusion
	if delay>0: recipe.delay=delay
	if condition is Dictionary or condition!="": recipe.condition=condition
	if not code.is_empty(): recipe.vm=code
	if not payload.is_empty(): recipe.payload=payload
	if not delivery.is_empty(): recipe.delivery=delivery
	if multi: recipe.multi=true
	for n in nodes:
		if n.op=="trigger" and Operations.OBSERVATION_TRIGGERS.has(n.event):
			recipe.observe=n.event
			if n.has("policy"):recipe.sensory=n.policy
	return compile_contact(recipe)
static func graph_for(recipe:Dictionary)->Dictionary:
	var p:=compile(recipe)
	if p.is_empty(): return {}
	var nodes:Array=[]
	for t in p.mix: nodes.append({"op":"charge","type":t,"share":p.mix[t]})
	nodes.append({"op":"shape","form":p.carrier})
	if p.has("output"):nodes.append({"op":"output","percent":p.output})
	if p.has("brace"):nodes.append({"op":"brace","percent":p.brace})
	if p.has("formation"):nodes.append({"op":"formation","value":p.formation.duplicate(true)})
	if p.has("space"): nodes.append({"op":"relocate","policy":p.space.duplicate(true)})
	if p.has("morph"):nodes.append({"op":"morph","policy":p.morph.duplicate(true)})
	if p.get("materialize",false): nodes.append({"op":"materialize"})
	if p.get("structural",false):nodes.append({"op":"structural"})
	if p.has("reaction_interval"): nodes.append({"op":"reaction_clock","ticks":p.reaction_interval})
	if p.has("split"): nodes.append({"op":"split","children":p.split.duplicate(true)})
	if p.has("fork_after"): nodes.append({"op":"fork","ticks":p.fork_after})
	if p.has("merge_after"): nodes.append({"op":"merge","ticks":p.merge_after})
	if p.has("topology"): nodes.append({"op":"topology","phases":p.topology.duplicate(true)})
	if p.get("coalesce",false): nodes.append({"op":"coalesce"})
	if p.get("couple",false): nodes.append({"op":"couple"})
	if p.has("after_fusion"): nodes.append({"op":"after_fusion","code":p.after_fusion.duplicate(true)})
	if p.has("delay"): nodes.append({"op":"wait","ticks":p.delay})
	if p.has("condition"): nodes.append({"op":"branch","when":p.condition})
	if p.has("vm"): nodes.append({"op":"trajectory","code":p.vm.duplicate(true)})
	if p.has("payload"): nodes.append({"op":"payload","rows":p.payload.duplicate(true)})
	if p.has("delivery"): nodes.append({"op":"delivery","policy":p.delivery.duplicate(true)})
	if p.get("multi",false): nodes.append({"op":"multi"})
	var trigger:Dictionary={"op":"trigger","event":p.get("observe",trigger_for(str(p.base)))}
	if p.has("sensory"):trigger.policy=p.sensory.duplicate(true)
	nodes.append_array([trigger,{"op":"effect","kind":effect_for(str(p.base))}])
	return {"version":1,"base":p.base,"nodes":nodes}
static func invention_graph(recipe:Dictionary)->Dictionary:
	var graph:=graph_for(recipe)
	if graph.is_empty() or not Capability.internal(graph.base): return {}
	var part:=Capability.part_for(graph.base)
	graph.erase("base")
	if part!="": graph.part=part
	return graph
static func compile_contact(recipe:Variant)->Dictionary:
	if not recipe is Dictionary or recipe.size()<3 or recipe.size()>18 or not FORMS.has(recipe.get("base")) or not shape_allowed(str(recipe.base),str(recipe.get("carrier",""))) or not recipe.get("mix") is Dictionary: return {}
	var mix:Dictionary=recipe.mix
	if mix.is_empty() or mix.size()>TYPES.size(): return {}
	var sum:=0; var normalized:Dictionary={}
	for t in TYPES:
		if not mix.has(t): continue
		var n:Variant=mix[t]
		if not integral(n) or n<5 or n>100 or int(n)%5!=0: return {}
		normalized[t]=int(n); sum+=int(n)
	if normalized.size()!=mix.size() or sum!=100 or (recipe.base=="TACKLE" and (not normalized.has("NORMAL") or normalized.NORMAL<20)): return {}
	var out:Dictionary={"base":str(recipe.base),"carrier":str(recipe.carrier),"mix":normalized}
	if Combo.ranged(out.base) and (out.carrier!=FORMS[out.base] or not recipe.keys().all(func(k):return k in ["base","carrier","mix","condition"])):return {}
	if EnvironmentSkill.has(out.base) and (out.mix!={Registry.FIELD_RULES[out.base].type:100} or not recipe.keys().all(func(k):return k in ["base","carrier","mix","condition"])):return {}
	if spatial_shift(out.base):
		if not recipe.keys().all(func(k):return k in ["base","carrier","mix","space","condition"]): return {}
		out.space=SpaceSkill.compile(recipe.get("space"))
		if out.space.is_empty() or not SpaceSkill.energy_permits(out): return {}
		if out.base=="TELEPORT" and int(out.space.phase)>0: return {}
		if recipe.has("condition"):
			if not release_guard_valid(recipe.condition): return {}
			out.condition=Operations.normalize_guard(recipe.condition,true)
		return out
	if out.base==Capability.MORPH:
		if not recipe.keys().all(func(k):return k in ["base","carrier","mix","morph","condition"]):return {}
		out.morph=Morph.compile(recipe.get("morph"))
		if out.morph.is_empty():return {}
		if recipe.has("condition"):
			if not release_guard_valid(recipe.condition):return {}
			out.condition=Operations.normalize_guard(recipe.condition,true)
		return out
	if out.carrier=="compound": return compile_compound(recipe,out)
	for key in recipe:
		if key not in ["base","carrier","mix","split","delay","condition","vm","payload","multi","delivery","fork_after","merge_after","topology","coalesce","couple","after_fusion","materialize","reaction_interval","structural","output","formation","brace","observe","sensory"]: return {}
	if recipe.has("observe"):
		if not Operations.OBSERVATION_TRIGGERS.has(recipe.observe) or not ranged(str(recipe.base)) or not recipe.keys().all(func(k):return k in ["base","carrier","mix","payload","observe","condition","sensory"]):return {}
		var rows:=Payload.compile(recipe.get("payload"))
		if rows.is_empty() or not rows.all(func(r):return r.kind=="perception" and not r.has("when")):return {}
		out.payload=rows;out.observe=recipe.observe
		if recipe.has("sensory"):
			if not rows.any(func(r):return r.technique=="CAPABILITY_IMPRINT"):return {}
			out.sensory=preload("res://runtime/ecology/ecology_perception.gd").compile_policy(recipe.sensory)
			if out.sensory.is_empty():return {}
		if recipe.observe=="marked" and not out.has("sensory"):return {}
		if recipe.has("condition"):
			if not release_guard_valid(recipe.condition):return {}
			out.condition=Operations.normalize_guard(recipe.condition,true)
		return out
	if recipe.has("sensory"):return {}
	if recipe.has("brace"):
		if not integral(recipe.brace) or recipe.brace<10 or recipe.brace>60 or int(recipe.brace)%10!=0 or not Stamina.brace_allowed(recipe):return {}
		out.brace=int(recipe.brace)
	if recipe.has("formation"):
		if not Formation.allowed(recipe):return {}
		out.formation=Formation.compile(recipe.formation)
		if out.formation.is_empty():return {}
	if recipe.has("output"):
		if not integral(recipe.output) or recipe.output<125 or recipe.output>600 or int(recipe.output)%25!=0 or not Stamina.output_allowed(recipe):return {}
		out.output=int(recipe.output)
	if recipe.has("materialize"):
		if recipe.materialize!=true or not recipe.materialize is bool or not payload_allowed(str(recipe.base)) or not recipe.has("payload"): return {}
		out.materialize=true
	if recipe.has("structural"):
		if not out.get("materialize",false) or not recipe.structural is bool or not recipe.structural:return {}
		out.structural=true
	if recipe.has("reaction_interval"):
		if not out.get("materialize",false) or not integral(recipe.reaction_interval) or recipe.reaction_interval<1 or recipe.reaction_interval>60: return {}
		out.reaction_interval=int(recipe.reaction_interval)
	if recipe.has("coalesce"):
		if recipe.coalesce!=true or not recipe.coalesce is bool or not ranged(str(recipe.base)) or recipe.has("topology") or recipe.has("fork_after") or recipe.has("merge_after"): return {}
		out.coalesce=true
	if recipe.has("couple"):
		if recipe.couple!=true or not recipe.couple is bool or not out.get("coalesce",false): return {}
		out.couple=true
	if recipe.has("after_fusion"):
		if not out.get("couple",false) or recipe.has("split"): return {}
		var continuation:=VM.compile(recipe.after_fusion)
		if continuation.is_empty() or VM.Flow.operations(continuation).any(func(x):return x.op in ["reflect","after_bounce"]): return {}
		out.after_fusion=continuation
	if recipe.has("split"):
		if not ranged(str(recipe.base)) or not recipe.split is Array or recipe.split.size()<2 or recipe.split.size()>(Delivery.MAX_BRANCHES if out.get("coalesce",false) else Delivery.LEGACY_BRANCHES): return {}
		var children:Array=[]; var weight:=0; var angles:Dictionary={}
		for child in recipe.split:
			if not child is Dictionary or child.size()<2 or child.size()>7 or not integral(child.get("angle")) or not integral(child.get("share")) or absf(float(child.angle))>(180 if out.get("coalesce",false) else 45) or int(child.angle)%5!=0 or child.share<(5 if out.get("coalesce",false) else 10) or child.share>(95 if out.get("coalesce",false) else 80) or int(child.share)%5!=0 or angles.has(int(child.angle)): return {}
			angles[int(child.angle)]=true; weight+=int(child.share)
			var branch:Dictionary={"angle":int(child.angle),"share":int(child.share)}
			if child.has("path"):
				if not child.path is Array or child.path.is_empty() or child.path.size()>3: return {}
				var path:Array=[]; var prev:=0; var angle:=0
				for step in child.path:
					if not step is Dictionary or step.size()!=2 or not integral(step.get("at")) or step.at<=prev or step.at>40 or not integral(step.get("angle")) or absf(step.angle)>45 or int(step.angle)%5!=0: return {}
					prev=int(step.at); angle+=int(step.angle)
					path.append({"at":prev,"angle":int(step.angle)})
				if angle!=int(child.angle): return {}
				branch.path=path
			if child.has("vm"):
				var code:=VM.compile(child.vm)
				if code.is_empty(): return {}
				branch.vm=code
			if child.has("after_fusion"):
				if not recipe.get("couple",false): return {}
				var continuation:=VM.compile(child.after_fusion)
				if continuation.is_empty() or VM.Flow.operations(continuation).any(func(x):return x.op in ["reflect","after_bounce"]): return {}
				branch.after_fusion=continuation
			if child.has("payload"):
				var payload:=Payload.compile(child.payload)
				if payload.is_empty(): return {}
				branch.payload=payload
			if child.has("delivery"):
				var d:=Delivery.compile(child.delivery)
				if d.is_empty(): return {}
				branch.delivery=d
			if child.size()!=branch.size(): return {}
			children.append(branch)
		if weight!=100: return {}
		children.sort_custom(func(a,b):return a.angle<b.angle)
		out.split=children
	if recipe.has("fork_after"):
		if not out.has("split") or not integral(recipe.fork_after) or recipe.fork_after<1 or recipe.fork_after>20 or recipe.get("multi",false)!=true: return {}
		out.fork_after=int(recipe.fork_after)
		var explicit:bool=out.split.any(func(c):return c.has("path"))
		if explicit and (not out.split.all(func(c):return c.has("path") and c.path[0].at==out.fork_after) or not Delivery.valid_tree(out)): return {}
	elif out.get("split",[]).any(func(c):return c.has("path")): return {}
	if recipe.has("delay"):
		if not ranged(str(recipe.base)) or not integral(recipe.delay) or recipe.delay<1 or recipe.delay>20: return {}
		out.delay=int(recipe.delay)
	if recipe.has("condition"):
		if not release_guard_valid(recipe.condition): return {}
		out.condition=Operations.normalize_guard(recipe.condition,true)
	if recipe.has("vm"):
		if not (ranged(str(recipe.base)) or melee(str(recipe.base)) and payload_allowed(str(recipe.base))): return {}
		var code:=VM.compile(recipe.vm)
		if code.is_empty() or melee(str(recipe.base)) and not BodySkill.vm_allowed(code): return {}
		out.vm=code
	if recipe.has("payload"):
		if not payload_allowed(str(recipe.base)): return {}
		var payload:=Payload.compile(recipe.payload)
		if payload.is_empty(): return {}
		out.payload=payload
	if has_payload(out):
		# Every branch must have an explicit or inherited payload; avoid
		# mixing native implicit effects with explicitly budgeted effects.
		for child in out.get("split",[{}]):
			if child.get("payload",out.get("payload",[])).is_empty(): return {}
	if recipe.has("delivery"):
		var d:=Delivery.compile(recipe.delivery)
		if d.is_empty() or (not ranged(str(recipe.base)) and not Formation.world(recipe)): return {}
		if Formation.world(recipe):
			if Formation.release_tick(out)==0 or not d.get("drift",false) or d.has("seek") or d.has("fuse") or d.has("weights") or d.start<=Formation.release_tick(out) or d.start+d.interval*(d.count-1)>60 or out.get("payload",[])!=[{"kind":"damage","share":100}]:return {}
		out.delivery=d
	if Delivery.children(out).any(func(c):return c.get("delivery",out.get("delivery",{})).has("weights")):
		if out.get("coalesce",false) or out.has("fork_after") or out.has("merge_after") or recipe.has("topology"):return {}
	# Continuous output is a finite sequence of physics-tick energy slices.
	# Each slice must own a positive paid allocation; no fractional free hits.
	for i in range(Delivery.children(out).size()):
		var d:=Delivery.policy(out,i)
		if not d.get("stream",false):continue
		var lane:Dictionary=Delivery.children(out)[i]
		if out.base!=Capability.ID or not Stamina.output_allowed(recipe) or lane.get("payload",out.get("payload",[{"kind":"damage","share":100}]))!=[{"kind":"damage","share":100}]:return {}
		for j in range(int(d.count)):
			if Delivery.share(out,{"branch":i,"share":lane.share,"life_slot":j})<1:return {}
	# World-native effects share the same component registry. Effects
	# whose actual owner is still a duel motor remain unavailable until
	# that state is migrated, rather than silently granting a fake effect.
	if Delivery.world_field(out) and (out.has("split") or not out.has("payload") or out.payload.any(func(row):return row.kind not in ["damage","status","heal"] and not (row.kind=="bind" and Delivery.Construct.tether(out)))): return {}
	if not Delivery.Construct.permits(out):return {}
	if out.get("split",[]).any(func(c):return c.get("delivery",{}).get("world",false)): return {}
	if recipe.has("topology"):
		if not out.has("split") or not out.has("payload") or out.has("fork_after") or recipe.has("merge_after") or Delivery.active(out) or recipe.get("multi")!=true or out.split.any(func(c):return c.has("payload") or c.has("path")): return {}
		var topology:=Delivery.Topology.compile(recipe.topology,out)
		if topology.is_empty(): return {}
		out.topology=topology
		if not Delivery.Topology.geometry_valid(out): return {}
	if recipe.has("merge_after"):
		if not integral(recipe.merge_after) or recipe.merge_after<1 or recipe.merge_after>45: return {}
		out.merge_after=int(recipe.merge_after)
		if not recipe.get("multi",false) or not Delivery.merge_permits(out.merged({"multi":true},true)): return {}
	if out.has("fork_after"):
		for i in range(Delivery.children(out).size()):
			if VM.compile(Delivery.code(out,i)).is_empty(): return {}
			var life:=Delivery.policy(out,i)
			if life.get("mode")=="pulse" and not Delivery.armed(out,i,int(life.start)): return {}
	var wants_detach:=false
	for child in Delivery.children(out):
		if child.get("delivery",out.get("delivery",{})).get("detach",false): wants_detach=true
	if wants_detach:
		for i in range(Delivery.children(out).size()):
			var d:=Delivery.policy(out,i)
			if not d.get("detach",false): continue
			var code:Array=Delivery.code(out,i)
			if Formation.world(out):continue
			if code.is_empty() or VM.reactive(code): return {}
			if d.get("drift",false):
				# A world-owned trajectory has no duel target or fusion lock.
				# Time-only continuation remains valid even after a duel ends.
				if out.get("coalesce",false) or VM.Flow.operations(code).any(func(x):return x.op=="distance"): return {}
				continue
			var at:=VM.sample(code,out.carrier,Vector2.ZERO,Vector2.RIGHT,int(d.start)-1)
			var final:=VM.sample(code,out.carrier,Vector2.ZERO,Vector2.RIGHT,60)
			if not final.anchored or not final.contact_enabled or at.point.distance_to(final.point)>0.001: return {}
			for age in range(int(d.start),61):
				var state:=VM.sample(code,out.carrier,Vector2.ZERO,Vector2.RIGHT,age)
				if not state.anchored or not state.contact_enabled: return {}
	if Delivery.spread(out):
		for i in range(Delivery.children(out).size()):
			if Delivery.fanout(out,i)==1: continue
			var code:Array=Delivery.code(out,i)
			var d:=Delivery.policy(out,i)
			if code.is_empty() or VM.reactive(code): return {}
			var start:=VM.sample(code,out.carrier,Vector2.ZERO,Vector2.RIGHT,int(d.start)-1)
			for age in range(int(d.start),61):
				var state:=VM.sample(code,out.carrier,Vector2.ZERO,Vector2.RIGHT,age)
				if not state.anchored or not state.contact_enabled or state.point.distance_to(start.point)>0.001: return {}
	if out.base==Capability.ID:
		if not has_payload(out): out.payload=[{"kind":"damage","share":100}]
		for child in Delivery.children(out):
			if child.get("payload",out.get("payload",[])).is_empty(): return {}
	if recipe.has("multi") or Delivery.active(out):
		if (recipe.has("multi") and (recipe.multi!=true or not recipe.multi is bool)) or (not out.has("split") and not Delivery.active(out)) or not has_payload(out): return {}
		out.multi=true
	# Anatomical extension is a local actuator, not a projectile property.
	var programs:Array=[out.get("vm",[]),out.get("after_fusion",[])]
	for child in out.get("split",[]):
		programs.append(child.get("vm",[])); programs.append(child.get("after_fusion",[]))
	programs.append_array(Delivery.resume_codes(out))
	if not melee(str(out.base)):
		for code in programs:
			if VM.Flow.operations(code).any(func(x):return x.op=="actuate" or x.op=="motion" and x.param=="extension"): return {}
	elif not str(out.base).begins_with("CAPABILITY_PART_") and VM.Flow.operations(out.get("vm",[])).any(func(x):return x.op=="actuate"): return {}
	return out
static func compile_compound(raw:Dictionary,out:Dictionary)->Dictionary:
	if not raw.keys().all(func(k):return k in ["base","carrier","mix","split","multi","condition","coalesce","couple"]) or not raw.get("split") is Array or raw.split.size()<2 or raw.split.size()>20 or raw.get("multi",true)!=true: return {}
	if raw.has("coalesce"):
		if raw.coalesce!=true or not raw.coalesce is bool: return {}
		out.coalesce=true
	if raw.has("couple"):
		if raw.couple!=true or not raw.couple is bool or not out.get("coalesce",false): return {}
		out.couple=true
	var total:=0; var elements:Dictionary={}; var lanes:Array=[]
	for c in raw.split:
		if not c is Dictionary or not c.keys().all(func(k):return k in ["carrier","part","angle","share","mix","vm","payload","materialize","reaction_interval","structural","after","delivery","after_fusion","formation"]) or c.get("carrier") not in ["part_contact","line","ball","net","cloud"]: return {}
		# Anatomical lanes stay attached to their bodies. Their measured
		# contacts can activate later free carriers which may physically fuse.
		if out.get("coalesce",false) and c.carrier=="part_contact" and c.has("after_fusion"): return {}
		if not integral(c.get("share")) or c.share<5 or c.share>95 or int(c.share)%5!=0 or not integral(c.get("angle")) or absf(c.angle)>180 or int(c.angle)%5!=0: return {}
		if c.carrier=="part_contact":
			if c.get("part") not in Capability.PARTS: return {}
		elif c.has("part"): return {}
		var lane:Dictionary=c.duplicate(true)
		lane.payload=c.get("payload",[{"kind":"damage","share":100}])
		var leaf:=compile_contact(Capability.compound_leaf(out.merged({"split":[lane]}),0))
		if leaf.is_empty(): return {}
		if out.get("coalesce",false) and leaf.get("delivery",{}).has("weights"):return {}
		if leaf.get("delivery",{}).get("stream",false):
			for j in range(int(leaf.delivery.count)):
				if Delivery.share(leaf,{"branch":0,"share":int(c.share),"life_slot":j})<1:return {}
		if out.get("coalesce",false) and leaf.carrier!="part_contact" and VM.reactive(Delivery.code(leaf,0)): return {}
		if Delivery.world_field(leaf):
			if out.get("coalesce",false) or c.carrier=="part_contact" or int(leaf.delivery.count)>int(c.share) or int(leaf.delivery.start)>60: return {}
		elif leaf.get("delivery",{}).get("detach",false) and c.has("after"): return {}
		if VM.Flow.operations(leaf.get("vm",[])).any(func(x):return x.op=="inherit"): return {}
		lane={"carrier":leaf.carrier,"angle":int(c.angle),"share":int(c.share),"payload":leaf.payload}
		if c.has("part"): lane.part=c.part
		if c.has("mix"): lane.mix=leaf.mix
		for k in ["vm","materialize","reaction_interval","structural","delivery","after_fusion","formation"]:
			if leaf.has(k): lane[k]=leaf[k]
		if c.has("after"):
			var dep:Variant=c.after
			if not dep is Dictionary or not dep.keys().all(func(k):return k in ["lane","delay","inherit","origin"]) or not integral(dep.get("lane")) or dep.lane<0 or dep.lane>=lanes.size() or not integral(dep.get("delay",0)) or dep.get("delay",0)<0 or dep.get("delay",0)>20 or not dep.get("inherit",false) is bool or dep.get("origin","caster") not in ["caster","contact"] or (leaf.carrier=="part_contact" and dep.get("origin","caster")!="caster"): return {}
			if dep.get("inherit",false) and VM.Flow.work_bound(leaf.get("vm",[]))>VM.MAX_OPS-8: return {}
			lane.after={"lane":int(dep.lane),"delay":int(dep.get("delay",0)),"inherit":dep.get("inherit",false),"origin":dep.get("origin","caster")}
		for t in leaf.mix: elements[t]=int(elements.get(t,0))+int(leaf.mix[t])*int(c.share)
		total+=int(c.share); lanes.append(lane)
	if total!=100 or elements.size()!=out.mix.size(): return {}
	for t in out.mix:
		if elements.get(t,0)!=int(out.mix[t])*100: return {}
	out.split=lanes; out.multi=true
	if raw.has("condition"):
		if not release_guard_valid(raw.condition): return {}
		out.condition=raw.condition
	return out
static func knows(w,a:Dictionary,recipe:Dictionary,require_vitality:bool=true)->bool:
	if recipe.is_empty(): return false
	if a.get("species_id","")=="HUMAN" and not Human.physical_recipe(recipe):return false
	if Human.is_actor(a):return (not require_vitality or a.hp>0) and Human.permits(w.Realtime.Program,a,recipe)
	if a.is_egg or (require_vitality and (not a.alive or a.hp<=0)): return false
	if recipe.get("carrier")=="compound":
		if not Capability.permits(a,recipe,w): return false
		for i in range(recipe.split.size()):
			if not knows(w,a,Capability.compound_leaf(recipe,i),require_vitality): return false
		return true
	if melee(str(recipe.base)) and not BodySkill.permits(a,recipe.base): return false
	if melee(str(recipe.base)) and not BodySkill.actuation_allowed(a,recipe): return false
	if recovery(str(recipe.base)) and not Recovery.permits(a,recipe.base): return false
	var known:Dictionary={}; var base_known:=false
	for slot in a.moves:
		if slot.id==recipe.base: base_known=true
		if not w.individual.catalog.has_record("moves",slot.id): continue
		var row:Dictionary=w.individual.catalog.get_record("moves",slot.id)
		if row.has("type") and not Energy.blocked(w,a,str(row.type)): known[row.type]=true
	if Capability.internal(recipe.base):
		if not Capability.permits(a,recipe,w): return false
	elif not base_known: return false
	if has_payload(recipe):
		for child in recipe.get("split",[{}]):
			if not Payload.knows(w,a,recipe,child.get("payload",recipe.get("payload",[]))): return false
	if recipe.base!=Capability.ID and recipe.carrier!=FORMS[recipe.base] and not shape_known(a,recipe.carrier): return false
	var codes:Array=[recipe.get("vm",[]),recipe.get("after_fusion",[])]
	for child in recipe.get("split",[]):
		codes.append(child.get("vm",[])); codes.append(child.get("after_fusion",[]))
	codes.append_array(Delivery.resume_codes(recipe))
	for code in codes:
		for op in VM.Flow.operations(code):
			if op.op=="motion" and op.param=="extension" and not melee(str(recipe.base)): return false
			if op.op=="shape" and (recipe.base==Capability.ID or op.form!=FORMS[recipe.base]) and not shape_known(a,op.form): return false
	for t in energy_types(w,a): known[t]=true
	for t in recipe.mix:
		if (t!="NORMAL" or recipe.base!="TACKLE") and not known.has(t):
			# A pre-existing canonical native move is not a new energy generator.
			if not (base_known and native_valid(w,recipe)):return false
	return true
const LIBRARY_LIMIT:=32
## A finite number of speculative drafts, not a lifetime cap on knowledge.
## Every additional tested record is backed by an actual battle serial.
static func library_room(all:Dictionary)->bool:
	return all.values().filter(func(r):return int(r.trials)==0).size()<LIBRARY_LIMIT
static func recipe_key(recipe:Variant)->String:
	var p:=compile(recipe)
	if p.is_empty(): return ""
	var parts:Array[String]=[p.base,p.carrier]
	for t in TYPES:
		if p.mix.has(t): parts.append(t+":"+str(int(p.mix[t])))
	if p.has("split"):
		for c in p.split:
			parts.append("fan:%d:%d"%[c.angle,c.share])
			if c.has("carrier"): parts.append("actuator:"+str(c.carrier)+":"+str(c.get("part",""))+":"+JSON.stringify(c.get("mix",{}),"",true))
			if c.has("formation"):parts.append("branch_formation:"+JSON.stringify(c.formation,"",true))
			if c.has("after"): parts.append("after:"+JSON.stringify(c.after,"",true))
			if c.get("materialize",false): parts.append("branch_materialize")
			if c.get("structural",false):parts.append("branch_structural_v1")
			if c.has("reaction_interval"): parts.append("branch_reaction:"+str(c.reaction_interval))
			if c.has("path"): parts.append("path:"+JSON.stringify(c.path,"",true))
			if c.has("vm"): parts.append("branch_vm:"+JSON.stringify(c.vm,"",true).sha256_text())
			if c.has("after_fusion"): parts.append("after_fusion:"+JSON.stringify(c.after_fusion,"",true).sha256_text())
			if c.has("payload"): parts.append("branch_payload:"+JSON.stringify(c.payload,"",true).sha256_text())
			if c.has("delivery"): parts.append("branch_delivery:"+JSON.stringify(c.delivery,"",true))
	if p.has("output"):parts.append("output:"+str(p.output))
	if p.has("brace"):parts.append("brace:"+str(p.brace))
	if p.has("morph"):parts.append("morph:%d:%d"%[p.morph.factor,p.morph.duration])
	if p.get("morph",{}).has("axes"):parts.append("axes:%d:%d:%d"%p.morph.axes)
	if p.get("morph",{}).has("parts"):parts.append("parts:"+JSON.stringify(p.morph.parts,"",true))
	if p.get("morph",{}).has("replicas"):parts.append("replicas:"+str(int(p.morph.replicas)))
	if p.has("formation"):
		parts.append("formation:%d:%d"%[p.formation.compression,p.formation.spin])
		if p.formation.has("release"):parts.append("release:"+str(p.formation.release))
		if p.formation.has("shear"):parts.append("shear:"+str(p.formation.shear))
	if p.has("delay"): parts.append("wait:"+str(p.delay))
	if p.has("fork_after"): parts.append("fork:"+str(p.fork_after))
	if p.has("merge_after"): parts.append("merge:"+str(p.merge_after))
	if p.has("topology"): parts.append("topology:"+JSON.stringify(p.topology,"",true))
	if p.get("coalesce",false): parts.append("coalesce")
	if p.get("materialize",false): parts.append("materialize")
	if p.get("structural",false):parts.append("structural_v1")
	if p.has("reaction_interval"): parts.append("reaction_clock:"+str(p.reaction_interval))
	if p.get("couple",false): parts.append("couple")
	if p.has("after_fusion"): parts.append("after_fusion:"+JSON.stringify(p.after_fusion,"",true).sha256_text())
	if p.has("condition"): parts.append("when:"+JSON.stringify(p.condition,"",true).sha256_text() if p.condition is Dictionary else "when:"+p.condition)
	if p.has("vm"): parts.append("vm:"+JSON.stringify(p.vm,"",true).sha256_text())
	if p.has("payload"): parts.append("payload:"+JSON.stringify(p.payload,"",true).sha256_text())
	if p.has("observe"):parts.append("observe:"+p.observe)
	if p.has("sensory"):parts.append("sensory:"+JSON.stringify(p.sensory,"",true).sha256_text())
	if p.has("delivery"): parts.append("delivery:"+JSON.stringify(p.delivery,"",true))
	if p.get("multi",false): parts.append("multi")
	return "/".join(parts)
static func records(a:Dictionary)->Dictionary:
	var rows:Dictionary=a.get("skill_library",{}).duplicate()
	if a.has("skill_research"): rows[recipe_key(a.skill_research.recipe)]=a.skill_research
	return rows
static func record_for(a:Dictionary,key:String)->Dictionary:
	var active:Dictionary=a.get("skill_research",{})
	if not active.is_empty() and recipe_key(active.recipe)==key:return active
	return a.get("skill_library",{}).get(key,{})
# Heritable technique predispositions are canonical recipe references,
# not learned records. A child still needs its own anatomy, elements,
# move knowledge and paid training. Keep at most four per individual.
const INHERITED_LIMIT:=4
static func inherit_recipes(w,a:Dictionary,parents:Array)->void:
	if not a.is_egg or parents.size()!=2:return
	var offered:Dictionary={}
	for parent in parents:
		var library:=records(parent)
		for key in library:
			var record:Dictionary=library[key]
			if record.hits<MASTERY_HITS or not valid_record(record,int(w.totals.get("battle_serial",0))):continue
			var recipe:Dictionary=compile(record.recipe)
			if recipe.is_empty():continue
			var roll:int=posmod(hash(str(a.personal_id)+":"+key+":"+parent.uid),100)
			if roll>=45:continue
			var prior:Dictionary=offered.get(key,{})
			if prior.is_empty() or int(record.last_serial)>int(prior.serial):
				offered[key]={"parent":parent.uid,"recipe":recipe,"serial":int(record.last_serial)}
	var keys:Array=offered.keys();keys.sort()
	if not keys.is_empty():
		a.inherited_recipes=[]
		for key in keys.slice(0,INHERITED_LIMIT):a.inherited_recipes.append(offered[key])
static func valid_inherited(a:Dictionary,max_serial:int)->bool:
	if not a.has("inherited_recipes"):return true
	var rows:Variant=a.inherited_recipes
	if not rows is Array or rows.is_empty() or rows.size()>INHERITED_LIMIT:return false
	var seen:Dictionary={}
	for row in rows:
		if not row is Dictionary or row.size()!=3 or not row.get("parent") is String or row.parent not in a.get("parents",[]) or not integral(row.get("serial")) or row.serial<1 or row.serial>max_serial or not valid_program(row.get("recipe")):return false
		var key:=recipe_key(row.recipe)
		if seen.has(key):return false
		seen[key]=true
	return true
static func inherited_candidate(w,a:Dictionary)->Dictionary:
	if a.is_egg:return {}
	var all:=records(a)
	for row in a.get("inherited_recipes",[]):
		var p:Dictionary=compile(row.recipe)
		if not p.is_empty() and not all.has(recipe_key(p)) and knows(w,a,p):return p
	return {}
static func configure(w,a:Dictionary,recipe:Variant,method:String="")->bool:
	if method not in ["","grammar"]: return false
	if not w.realtime_combat_enabled or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or w.duel_of(a.uid)!="": return false
	if target_cast_active(w,a.uid):return false
	var p:=compile(recipe)
	if p.is_empty() or not valid_program(p) or (p.base=="TACKLE" and p.mix.size()<2) or not knows(w,a,p) or p.mix.keys().any(func(t):return Energy.blocked(w,a,t)): return false
	var key:=recipe_key(p)
	if a.has("skill_research") and same_recipe(a.skill_research.recipe,p): return true
	var all:=records(a)
	if not all.has(key) and not library_room(all): return false
	var existing:=all.has(key)
	var next:Dictionary=all.get(key,{"recipe":p,"trials":0,"hits":0,"last_serial":0,"equipped":false})
	if not existing and method=="grammar": next.origin="grammar"
	all.erase(key)
	a.skill_research=next
	if all.is_empty(): a.erase("skill_library")
	else: a.skill_library=all
	var discovery:Dictionary={"recipe":p}
	if next.has("origin"): discovery.origin=next.origin
	w.event("skill_research_selected" if existing else "skill_research_started",a.uid,discovery)
	return true
static func equip(w,a:Dictionary,on:bool)->bool:
	if not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or w.duel_of(a.uid)!="" or not a.has("skill_research"): return false
	var r:Dictionary=a.skill_research
	if on and (r.hits<MASTERY_HITS or not knows(w,a,r.recipe) or not Energy.can_equip(w,a,r.recipe)): return false
	if r.equipped!=on:
		r.equipped=on
		prune_chain(w,a)
		w.event("skill_equipped",a.uid,{"recipe":r.recipe,"equipped":on})
	return true
## Bounded, serializable Beehave composite traversal. Sequence remembers
## successful_index; selector picks the first runnable child. Adaptation:
## a real paid terminal attack (not necessarily a hit) is a completed leaf.
## Remember its path across bout boundaries; no fake success or new SP pool.
const CHAIN_DEPTH:=6
const CHAIN_LEAVES:=32
const CHAIN_GUARDS=Operations.LEGACY_GUARDS
static func chain_shape(plan:Variant)->bool:
	return chain_node(plan,0,true,[0])
static func chain_node(node:Variant,depth:int,root:bool,budget:Array)->bool:
	if not node is Dictionary or depth>CHAIN_DEPTH: return false
	if not root and not Operations.guard_valid(node.get("when")): return false
	if node.has("recipe"):
		budget[0]+=1
		return budget[0]<=CHAIN_LEAVES and not root and node.size()==2 and valid_program(node.recipe)
	if node.size()!=(2 if root else 3) or node.get("mode") not in ["sequence","selector"] or not node.get("steps") is Array or node.steps.size()<2 or node.steps.size()>8: return false
	for step in node.steps:
		if not chain_node(step,depth+1,false,budget): return false
	return true
static func chain_leaves(node:Dictionary)->Array:
	if node.has("recipe"): return [node.recipe]
	var leaves:Array=[]
	for child in node.get("steps",[]): leaves.append_array(chain_leaves(child))
	return leaves
static func chain_allowed(w,a:Dictionary,p:Dictionary)->bool:
	if not knows(w,a,p,false): return false
	if Human.is_actor(a):return Human.baseline(w.Realtime.Program,p) or record_for(a,recipe_key(p)).get("equipped",false)
	if native_valid(w,p): return true
	var row:Dictionary=record_for(a,recipe_key(p))
	return row.get("equipped",false) and int(row.get("hits",0))>=MASTERY_HITS and Energy.can_equip(w,a,p)
static func plan_allowed(w,a:Dictionary,plan:Dictionary)->bool:
	return chain_shape(plan) and chain_leaves(plan).all(func(p):return chain_allowed(w,a,p))
## Lower public, move-name-free action leaves before the established paid
## action-tree validator. Keep the original canonical save and receipt format.
static func lower_plan(node:Variant,depth:int=0,budget:Array=[])->Dictionary:
	if depth==0: budget=[0]
	if depth>CHAIN_DEPTH or not node is Dictionary: return {}
	if node.has("recipe"):
		budget[0]+=1
		if budget[0]>CHAIN_LEAVES: return {}
		if node.size()!=2 or not node.has("when") or not Operations.guard_valid(node.when): return {}
		var p:=compile(node.recipe)
		return {} if p.is_empty() else {"when":Operations.normalize_guard(node.when),"recipe":p}
	if node.get("mode") not in ["sequence","selector"] or not node.get("steps") is Array or node.steps.size()<2 or node.steps.size()>8: return {}
	if node.size()!=(2 if depth==0 else 3): return {}
	if depth>0 and not Operations.guard_valid(node.get("when")): return {}
	var steps:Array=[]
	for child in node.steps:
		var lowered:=lower_plan(child,depth+1,budget)
		if lowered.is_empty(): return {}
		steps.append(lowered)
	var result:Dictionary={"mode":node.mode,"steps":steps}
	if depth>0: result.when=Operations.normalize_guard(node.when)
	return result
static func configure_chain(w,a:Dictionary,plan:Dictionary,autonomous:bool=false)->bool:
	plan=lower_plan(plan)
	if not w.realtime_combat_enabled or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or w.duel_of(a.uid)!="" or not a.alive or a.hp<=0 or not plan_allowed(w,a,plan): return false
	if chain_signature(plan)==chain_signature(a.get("skill_chain",{})):
		if not autonomous: a.erase("skill_chain_autonomous")
		return true
	a.skill_chain=plan.duplicate(true)
	a.skill_chain_since=int(w.totals.get("battle_serial",0))
	a.erase("skill_chain_progress")
	if autonomous: a.skill_chain_autonomous=true
	else: a.erase("skill_chain_autonomous")
	return true
static func clear_chain(a:Dictionary)->void:
	for k in ["skill_chain","skill_chain_progress","skill_chain_since","skill_chain_autonomous"]: a.erase(k)
static func prune_chain(w,a:Dictionary)->void:
	if a.has("skill_chain") and not plan_allowed(w,a,a.skill_chain):
		clear_chain(a)
static func chain_contains(a:Dictionary,key:String)->bool:
	return chain_leaves(a.get("skill_chain",{})).any(func(p):return recipe_key(p)==key)
static func research_intent(a:Dictionary,key:String)->bool:
	if key==recipe_key(a.get("skill_research",{}).get("recipe",{})): return true
	return a.get("skill_library",{}).get(key,{}).get("equipped",false)
static func chain_guard(w,s:Dictionary,a:Dictionary,when:Variant)->bool:
	return Operations.evaluate(w,s,a,w.Realtime.Program,when)
static func chain_active(s:Dictionary,a:Dictionary)->bool:
	if a.get("species_id","")=="HUMAN" and not chain_leaves(a.get("skill_chain",{})).all(func(p):return Human.physical_recipe(p)):return false
	return s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("trainer_order",{}).get("kind","")!="move" and a.has("skill_chain") and not a.has("battle_transform") and not s.get("rt",{}).get("motors",{}).get(a.uid,{}).has("copied")
static func chain_signature(plan:Dictionary)->String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(plan)),"",true).sha256_text()
static func chain_at(plan:Dictionary,path:Variant)->Dictionary:
	if not path is Array or path.size()>CHAIN_DEPTH: return {}
	var node:=plan
	for x in path:
		if not integral(x) or x<0 or x>=node.get("steps",[]).size(): return {}
		node=node.steps[int(x)]
	return node
static func chain_next(plan:Dictionary,path:Array)->Array:
	var cursor:=path.duplicate()
	while not cursor.is_empty():
		var child:int=int(cursor.pop_back())
		var parent:=chain_at(plan,cursor)
		if parent.get("mode")=="sequence" and child+1<parent.steps.size():
			cursor.append(child+1); return cursor
	return []
static func chain_start(a:Dictionary)->Array:
	var p:Dictionary=a.get("skill_chain_progress",{})
	return chain_next(a.skill_chain,p.path) if p.has("path") else []
## The full upstream GAS behavior-tree runtime owns traversal; the
## existing receipt cursor owns progress between paid casts.
static func chain_pick(w,s:Dictionary,a:Dictionary,node:Dictionary,path:Array)->Dictionary:
	return Framework.choose_cached(w,a.uid,node,path,func(when):return chain_guard(w,s,a,when),func(p):return chain_allowed(w,a,p) and executable(w,s,a,p) and w.Realtime.Stamina.available(a,p.base,Energy.discount(w,a,p),p))
static func chain_choice(w,s:Dictionary,a:Dictionary)->Dictionary:
	if not chain_active(s,a) or not chain_shape(a.skill_chain): return {}
	var path:=chain_start(a)
	return chain_pick(w,s,a,chain_at(a.skill_chain,path),path)
static func chain_selected(w,s:Dictionary,a:Dictionary)->Dictionary:
	return chain_choice(w,s,a).get("recipe",{})
static func chain_stamp(a:Dictionary,path:Array)->Dictionary:
	return {"path":path.duplicate(),"plan":chain_signature(a.skill_chain),"since":int(a.get("skill_chain_since",0))}
static func chain_stamp_valid(stamp:Variant)->bool:
	if not stamp is Dictionary or stamp.size()!=3 or not stamp.get("path") is Array or stamp.path.is_empty() or stamp.path.size()>CHAIN_DEPTH or not stamp.get("plan") is String or stamp.plan.length()!=64 or not integral(stamp.get("since")) or stamp.since<0: return false
	return stamp.path.all(func(x):return integral(x) and x>=0 and x<8)
static func chain_entry_path(plan:Dictionary,start:Array,path:Array)->bool:
	for i in range(start.size(),path.size()):
		var node:=chain_at(plan,path.slice(0,i))
		if node.get("mode")=="sequence" and int(path[i])!=0: return false
	return true
static func chain_pending_valid(a:Dictionary,attack:Dictionary)->bool:
	var mark:Variant=attack.get("chain")
	if not chain_stamp_valid(mark) or not a.has("skill_chain"): return false
	if mark.plan!=chain_signature(a.skill_chain) or mark.since!=a.get("skill_chain_since",0): return false
	var path:Array=mark.path; var start:=chain_start(a)
	if path.size()<start.size(): return false
	for i in range(start.size()):
		if path[i]!=start[i]: return false
	var n:=chain_at(a.skill_chain,path)
	return n.has("recipe") and chain_entry_path(a.skill_chain,start,path) and same_recipe(n.recipe,attack.get("program",{}))
static func chain_settle(w,s:Dictionary,a:Dictionary,attack:Dictionary,receipt:Dictionary)->void:
	if not attack.has("chain") or not chain_pending_valid(a,attack): return
	if not w.duels.has(s.id) or not is_same(w.duels[s.id],s) or not is_same(s.rt.motors[a.uid].attack,attack) or int(receipt.serial)!=int(w.totals.get("battle_serial",0)) or not w.Realtime.Stamina.valid_cost(attack,str(receipt.move)): return
	receipt.chain=attack.chain.duplicate(true)
	a.skill_chain_progress={"path":attack.chain.path.duplicate(),"serial":int(receipt.serial)}
	var m:Dictionary=s.rt.motors[a.uid]
	if m.get("trainer_order",{}).get("kind")=="chain":
		if chain_next(a.skill_chain,attack.chain.path).is_empty():
			m.erase("trainer_order")
			w.event("trainer_order_executed",a.uid,{"session":s.id,"kind":"chain","tick":s.rt.ticks})
		else:
			m.trainer_order.issued=s.rt.ticks;m.trainer_order.react=s.rt.ticks;m.trainer_order.expires=s.rt.ticks+360
static func chain_valid_actor(a:Dictionary,max_serial:int)->bool:
	if not a.has("skill_chain"): return not a.has("skill_chain_progress") and not a.has("skill_chain_since") and not a.has("skill_chain_autonomous")
	if a.has("skill_chain_autonomous") and (not a.skill_chain_autonomous is bool or not a.skill_chain_autonomous): return false
	if a.is_egg or not chain_shape(a.skill_chain): return false
	var since:Variant=a.get("skill_chain_since",0)
	if not integral(since) or since<0 or since>max_serial: return false
	if not a.has("skill_chain_progress"): return true
	var p:Variant=a.skill_chain_progress
	return p is Dictionary and p.size()==2 and integral(p.get("serial")) and p.serial>since and p.serial<=max_serial and chain_at(a.skill_chain,p.get("path")).has("recipe")
static func valid_chain_history(actors:Dictionary,events:Array)->bool:
	var first:=0; var latest:Dictionary={}; var releases:Dictionary={}
	for e in events:
		var d:Dictionary=e.get("data",{})
		if e.kind=="battle_action" and first==0: first=int(d.get("serial",0))
		if not d.has("chain"): continue
		if not chain_stamp_valid(d.chain) or not actors.has(e.uid) or not d.has("program"): return false
		var key:String=d.get("session","")+":"+str(int(d.get("attack",d.get("rt",{}).get("attack",0))))
		if e.kind=="rt_move_released": releases[key]=e; continue
		if e.kind!="battle_action" or d.serial<=d.chain.since: return false
		if releases.has(key):
			var release:Dictionary=releases[key]
			if release.uid!=e.uid or JSON.stringify(release.data.chain)!=JSON.stringify(d.chain) or not same_recipe(release.data.program,d.program): return false
		var a:Dictionary=actors[e.uid]
		if int(d.serial)<=int(a.get("regional_arrival",{}).get("serial",-1)):continue
		if not a.has("skill_chain") or d.chain.plan!=chain_signature(a.skill_chain) or d.chain.since!=a.get("skill_chain_since",0): continue
		var n:=chain_at(a.skill_chain,d.chain.path)
		if not n.has("recipe") or not same_recipe(n.recipe,d.program): return false
		if latest.has(e.uid):
			var next:=chain_next(a.skill_chain,latest[e.uid].path)
			if next.size()>d.chain.path.size(): return false
			for i in range(next.size()):
				if next[i]!=d.chain.path[i]: return false
			if not chain_entry_path(a.skill_chain,next,d.chain.path): return false
		latest[e.uid]={"path":d.chain.path,"serial":d.serial}
	for a in actors.values():
		var progress:Dictionary=a.get("skill_chain_progress",{})
		if latest.has(a.uid):
			if progress.is_empty() or progress.serial!=latest[a.uid].serial or progress.path!=latest[a.uid].path: return false
		elif not progress.is_empty() and first>0 and progress.serial>=first and progress.serial>int(a.get("regional_arrival",{}).get("serial",-1)): return false
	return true
static func selected(w,s:Dictionary,a:Dictionary)->Dictionary:
	if w.Realtime.CopySkill.once(s.rt.motors[a.uid].get("copied",{})):return research_selected(w,s,a)
	if w.Realtime.Command.move_pending(s,a): return w.Realtime.Command.recipe(w,s,a)
	var planned:=chain_selected(w,s,a)
	if chain_active(s,a): return planned
	var active:Dictionary=a.get("skill_research",{})
	# Mastered recipes are capabilities, not an unconditional AI order.
	# Explicit orders, chains, copy/transform and unfinished experiments
	# retain their existing owners. The same utility ranks native and
	# mastered actions, including voluntary retreat and recovery.
	if active.get("equipped",false) and not a.has("battle_transform") and not s.rt.motors[a.uid].has("copied"):
		return autonomous_native(w,s,a,true)
	var custom:=research_selected(w,s,a)
	if not custom.is_empty():return custom
	if a.has("battle_transform") or s.get("rt",{}).get("motors",{}).get(a.uid,{}).has("copied"): return {}
	return autonomous_native(w,s,a)
# Native skill choice is a utility decision, not learnset order.
# Authored programs, research trials, and explicit trainer commands retain
# their existing owner; this evaluates only ordinary native autonomy.
static func attack_power(w,p:Dictionary)->float:
	var move:String=p.get("base","")
	if Capability.internal(move):
		if move==Capability.ID or Capability.part_for(move)!="": return Capability.POWER*float(Stamina.output_percent(p))/100.0*Formation.power_factor(p)
		return 0.0
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	if Registry.POWER_RULES.has(move) and row.get("base_damage",0)==1:return 65.0
	return float(row.get("base_damage",0)) if int(row.get("category",2)) in [0,1] else 0.0
static func native_combat_choices(w,s:Dictionary,a:Dictionary)->Array:
	var stamp:=Time.get_ticks_usec() if w.perf_collect else 0
	var out:Array=[]
	if a.is_egg or not a.alive or a.hp<=0:return out
	for slot in a.moves:
		var p:=native_recipe(w,str(slot.id))
		if p.is_empty() or not venue_permits(s,p.base):continue
		if a.get("species_id","")=="HUMAN" and not Human.physical_recipe(p):continue
		# The canonical native recipe was generated from this very learned
		# slot and its catalog type. For that narrow case, its base and
		# energy are already proven; retain live anatomy and healing gates.
		# Custom, internal or augmented recipes still use the full checker.
		if w.get_meta("exact_native_skill_cache",true) and not Capability.internal(p.base) and p.size()==(4 if spatial_shift(p.base) else 3) and p.carrier==FORMS.get(p.base) and p.mix.size()==1 and p.mix.get(w.individual.catalog.get_record("moves",str(slot.id)).get("type",""))==100:
			if melee(p.base) and not BodySkill.permits(a,p.base):continue
			if recovery(p.base) and not Recovery.permits(a,p.base):continue
			out.append(p)
		elif knows(w,a,p):out.append(p)
	var active:Dictionary=a.get("skill_research",{})
	if active.get("equipped",false) and not a.has("battle_transform"):
		var p:Dictionary=compile(active.get("recipe",{}))
		if not p.is_empty() and venue_permits(s,p.base) and chain_allowed(w,a,p) and not out.any(func(q):return same_recipe(q,p)):out.append(p)
	if w.perf_collect:w.perf_add("combat_native_choices",stamp)
	return out
static func native_attack_ready(w,s:Dictionary,a:Dictionary)->bool:
	for p in native_combat_choices(w,s,a):
		if attack_power(w,p)*Operations.damage_fraction(p)>0 and w.Realtime.Stamina.available(a,p.base,Energy.discount(w,a,p),p) and executable(w,s,a,p): return true
	var custom:=research_selected(w,s,a)
	return not custom.is_empty() and attack_power(w,custom)*Operations.damage_fraction(custom)>0 and w.Realtime.Stamina.available(a,custom.base,Energy.discount(w,a,custom),custom)
static func native_offensive(w,s:Dictionary,a:Dictionary)->bool:
	for p in native_combat_choices(w,s,a):
		if attack_power(w,p)*Operations.damage_fraction(p)>0: return true
	return false
static func decision_damage(w,a:Dictionary,b:Dictionary,p:Dictionary)->float:
	if p.get("carrier")=="compound":
		var total:=0.0
		for i in range(p.split.size()):
			total+=decision_damage(w,a,b,Capability.compound_leaf(p,i))*float(p.split[i].share)/100.0
		return total
	var power:=attack_power(w,p)*Operations.damage_fraction(p)
	if power<=0:return 0.0
	return power*weighted_multiplier(w,a,b,p)
static func decision_effectiveness(w,a:Dictionary,b:Dictionary,p:Dictionary,power:float)->float:
	if power<=0.0:return 0.0
	if p.carrier=="compound":return decision_damage(w,a,b,p)/power
	var row:Dictionary=w.individual.catalog.get_record("moves",p.base)
	if not Capability.internal(p.base) and p.mix.size()==1 and damage_mix(w,a,p).has(row.get("type","NORMAL")):
		return w.Combat.effectiveness(w,a,b,str(row.get("type","NORMAL")))
	return weighted_multiplier(w,a,b,p)
static func native_utility(w,s:Dictionary,a:Dictionary,b:Dictionary,p:Dictionary,m:Dictionary,has_attack:bool)->float:
	var move:String=p.base
	var dist:float=w.Motor.point3(w,a).distance_to(w.Motor.point3(w,b))
	var power:=attack_power(w,p)*Operations.damage_fraction(p)
	if Counter.RULES.has(move):
		var prior:=Counter.offer(w,s,a,move)
		if prior.is_empty():return -INF
		power=2.0*float(prior.amount)
	if power>0:
		var effectiveness:=decision_effectiveness(w,a,b,p,power)
		if effectiveness<=0: return -INF
		var reach:float=144.0
		if p.carrier=="compound":reach=w.Realtime.Tactics.attack_reach(w,a,b,p)*0.7
		elif p.carrier=="part_contact": reach=BodySkill.reach(a,b,move)*0.7
		elif p.carrier=="body_contact": reach=maxf(w.SpatialMotion.volume(a).x+w.SpatialMotion.volume(b).x,w.SpatialMotion.volume(a).y+w.SpatialMotion.volume(b).y)+float(w.Realtime.SKILLS.get(move,w.Realtime.SKILLS.TACKLE).launch_gap)
		elif ranged(move): reach=float(w.Realtime.Carrier.spec(p.carrier).speed)*0.6
		elif area(move): reach=Area.radius(p)
		var efficiency:=power*effectiveness*600.0/maxf(60.0,float(Energy.battle_cost(w,a,p)))
		# A far-away melee strike is still a valid plan to approach, not a
		# reason to cast an unrelated self buff at the starting position.
		return (30.0+efficiency*clampf(reach/maxf(reach,dist),0.35,1.0))*Wisdom.utility(w.Realtime.Cognition.mind(w,a),p,b.uid)
	if spatial_shift(move):
		# A non-damaging spatial technique is a real escape option. Never
		# substitute a made-up attack for an actor whose learnset is defensive.
		if p.get("space",{}).get("direction")!="away": return -INF
		var danger:bool=w.Realtime.open_fight(s) or s.has("defender")
		if not danger: return -INF
		var need:bool=not has_attack or w.Realtime.Vitals.percent(a)<35.0 or a.energy<22.0 or w.Realtime.Traits.fear(a,b.uid,w.minute)>0.15
		return 120.0 if need and dist<112.0 else -INF
	if recovery(move): return 105.0 if w.Realtime.Vitals.percent(a)<Partner.recovery_threshold(a,Partner.combat_specialties(w,a)) else -INF
	if EnvironmentSkill.has(move):return 24.0 if has_attack and EnvironmentSkill.ready(s,a,move) else -INF
	if boost(move):
		if not has_attack or m.has("body_boost") or a.energy<45.0: return -INF
		var changes:=Boost.distribution(move,p.mix)
		var foe:Dictionary=s.rt.motors[b.uid]
		var threat:Dictionary=foe.get("attack",{}).get("program",{})
		var enemy_move:String=threat.get("base","TACKLE")
		var enemy:Dictionary=w.individual.catalog.get_record("moves",enemy_move)
		var relevant:bool=changes.has("DEFENSE") and enemy.get("category",0)==0 or changes.has("SPECIAL_DEFENSE") and enemy.get("category",0)==1
		if relevant and foe.phase in ["windup","dash"] and w.Realtime.Vitals.percent(a)<75.0: return 78.0
		return 12.0 if changes.has("ATTACK") or changes.has("SPECIAL_ATTACK") or changes.has("SPEED") else -INF
	if sound(move):
		if s.rt.motors[b.uid].has("sound_debuff") or a.energy<35.0: return -INF
		return 10.0 if has_attack else 18.0 if native_offensive(w,s,b) else -INF
	if barrier(move):
		return 84.0 if w.Realtime.Cognition.live(s,m) and m.threat.get("cautious",false) else -INF
	if move in Registry.STATUS_CONTACT:
		if move=="STUNSPORE" and b.get("status")=="SLEEP" and not Partner.powder_witness(w,s,a,b).is_empty():return 85.0
		return 38.0 if b.get("status","NONE")=="NONE" and has_attack and a.energy>=35.0 else -INF
	if Registry.DEBUFFS.has(move):
		var kind:String=Registry.DEBUFFS[move].effect
		var foe:Dictionary=s.rt.motors[b.uid]
		var active:bool=int(foe.get("confusion_remaining",0))>0 if kind=="confusion" else Registry.DEBUFFS[move].deltas.keys().all(func(stat):return w.Realtime.Secondary.stage(s,foe,stat.to_upper())<0.0) if kind=="stages" else w.Realtime.Secondary.stage(s,foe,kind.to_upper())<0.0
		return 28.0 if not active and has_attack and a.energy>=35.0 else -INF
	# Utility-only moves need an explicit learned program or trainer intent,
	# rather than endlessly spending energy without any goal.
	return -INF
static func autonomous_native(w,s:Dictionary,a:Dictionary,use_archive:bool=false)->Dictionary:
	var m:Dictionary=s.get("rt",{}).get("motors",{}).get(a.uid,{})
	if m.is_empty(): return {}
	var choices:=native_combat_choices(w,s,a)
	var target:String=Group.opponent(s,a.uid)
	if target=="" or not w.animals.has(target): return {}
	if use_archive and not a.get("skill_library",{}).is_empty():
		var active:Dictionary=a.get("skill_research",{})
		var keys:Array=Wisdom.archive_keys(w.Realtime.Cognition.mind(w,a),target)
		var active_key:=recipe_key(active.get("recipe",{}))
		var locked_key:String=m.get("intent_program","") if m.phase=="windup" else ""
		if not locked_key.is_empty() and locked_key not in keys:keys.push_front(locked_key)
		for k in keys:
			if k==active_key:continue
			var r:Dictionary=a.skill_library.get(k,{})
			if not r.get("equipped",false):continue
			var p:Dictionary=compile(r.recipe)
			if chain_allowed(w,a,p) and executable(w,s,a,p) and not native_valid(w,p) and not choices.any(func(q):return same_recipe(q,p)):choices.append(p)
	var b:Dictionary=w.animals[target]
	var locked:String=m.get("intent_program","") if m.phase=="windup" else ""
	# An immune target is not a usable offensive option. The same damage
	# estimate governs fallback decisions, irrespective of move identity.
	var has_attack:=choices.any(func(p):return decision_effectiveness(w,a,b,p,attack_power(w,p)*Operations.damage_fraction(p))>0.0)
	var best:Dictionary={}; var score:=-INF
	var partner_traits:Array[String]=[]
	if m.phase!="windup":partner_traits=Partner.combat_specialties(w,a)
	var tactical_sample:=Operations.decision_sample(w,s,a,w.Realtime.Program,partner_traits)
	var temperament:=Operations.temperament_context(w,a,b)
	var learned:Dictionary=Operations.lived_context(a)
	var available_roles:Array=[]
	if not tactical_sample.is_empty():
		for p in choices:
			if not w.Realtime.Stamina.available(a,p.base,Energy.discount(w,a,p),p) or not executable(w,s,a,p):continue
			for role in Operations.decision_roles(w,w.Realtime.Program,p):
				if role not in available_roles:available_roles.append(role)
	var stamp:=Time.get_ticks_usec() if w.perf_collect else 0
	for p in choices:
		if not w.get_meta("exact_native_skill_cache",true):
			if not executable(w,s,a,p) or not w.Realtime.Stamina.available(a,p.base,Energy.discount(w,a,p),p):continue
		elif not w.Realtime.Stamina.available(a,p.base,Energy.discount(w,a,p),p):continue
		if m.phase=="windup":
			if locked==recipe_key(p) or locked=="" and p.base=="TACKLE":
				if not w.get_meta("exact_native_skill_cache",true) or executable(w,s,a,p):return {} if p.base=="TACKLE" and locked=="" else p
			continue
		var merit:=native_utility(w,s,a,b,p,m,has_attack)
		if not partner_traits.is_empty():merit=Partner.move_preference(w,a,b,p,partner_traits,merit)
		merit=Operations.decision_utility(w,w.Realtime.Program,p,tactical_sample,partner_traits,merit,available_roles)
		merit=Operations.temperament_utility(w,w.Realtime.Program,p,merit,temperament)
		merit=Operations.lived_utility(w,w.Realtime.Program,p,merit,learned)
		# Old exclusive and learned tactic receipts remain readable/executable
		# in the existing motor until their locked owner is migrated. They
		# no longer determine the autonomous candidate shortlist.
		# Native utility and eligibility are read-only. An inferior score
		# cannot win even if its expensive collision/receipt gate passes.
		if merit>score and (not w.get_meta("exact_native_skill_cache",true) or executable(w,s,a,p)):score=merit;best=p
	# Keep the legacy unprogrammed Tackle evidence shape, while selecting it
	# by utility like any other native move.
	if w.perf_collect:w.perf_add("combat_native_utility",stamp)
	return {} if best.get("base")=="TACKLE" and best==native_recipe(w,"TACKLE") else best
static var native_recipe_cache:Dictionary={}
static func native_recipe(w,move:String)->Dictionary:
	if not FORMS.has(move) or not w.individual.catalog.has_record("moves",move): return {}
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	var cache_key:String=move+"|"+str(row.type)+"|"+str(FORMS[move])
	var enabled:bool=w.get_meta("exact_native_skill_cache",true)
	if enabled and native_recipe_cache.has(cache_key):return native_recipe_cache[cache_key].duplicate(true)
	var p:Dictionary=compile({"base":move,"carrier":"self_space","mix":{row.type:100},"space":{"direction":"away","distance":64,"phase":0}}) if move=="TELEPORT" else compile({"base":move,"carrier":FORMS[move],"mix":{row.type:100}})
	if enabled:
		if native_recipe_cache.size()>=2048:native_recipe_cache.clear()
		native_recipe_cache[cache_key]=p.duplicate(true)
	return p
static func native_valid(w,p:Variant)->bool:
	return p is Dictionary and not p.is_empty() and (innate_strike(p) or same_recipe(p,native_recipe(w,str(p.get("base","")))))
## Unaugmented anatomical strikes are ordinary motor capabilities.
## Composite payloads and stronger outputs retain the mastery gate.
static func innate_strike(p:Variant)->bool:
	return p is Dictionary and p.size()==3 and p.get("carrier")=="part_contact" and Capability.part_for(str(p.get("base","")))!="" and p.get("mix") in [{"NORMAL":100},{"FIGHTING":100}] and valid_program(p)
static func preferred_tackle(a:Dictionary)->bool:
	return w_profile(a).get("legacy_tackle",true) and a.moves.any(func(slot):return slot.id=="TACKLE")
static func native_intent(w,a:Dictionary,key:String)->bool:
	for part in w.Profiles.get_profile(a).get("parts",[]):
		for t in ["NORMAL","FIGHTING"]:
			var p:=compile({"carrier":"part_contact","part":part,"mix":{t:100}})
			if not p.is_empty() and recipe_key(p)==key and knows(w,a,p,false):return true
	for slot in a.moves:
		var p:=native_recipe(w,str(slot.id))
		if not p.is_empty() and knows(w,a,p) and recipe_key(p)==key: return true
	return false
static func research_selected(w,s:Dictionary,a:Dictionary)->Dictionary:
	var planned:=chain_selected(w,s,a)
	if chain_active(s,a): return {} if planned.is_empty() or native_valid(w,planned) else planned
	if a.has("battle_transform"): return w.Realtime.TransformSkill.selected(w,s,a)
	var copied:Dictionary=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("copied",{})
	if not copied.is_empty():
		if CopySkill.usable(w,s,a,copied) and executable(w,s,a,copied.recipe) and w.Realtime.Stamina.available(a,copied.recipe.base): return copied.recipe
		return {}
	var r:Dictionary=a.get("skill_research",{})
	if r.is_empty() or r.trials>=MAX_TRIALS or not knows(w,a,r.recipe): return {}
	# Research-only releases are limited to accepted nonlethal sparring.
	if not r.equipped and ((r.hits>=MASTERY_HITS and Energy.can_equip(w,a,r.recipe)) or dangerous(s) or (not Energy.can_equip(w,a,r.recipe) and (s.has("trainer_bout") or s.has("field_trainer")))): return {}
	if not executable(w,s,a,r.recipe): return {}
	return compile(r.recipe)
static func executable(w,s:Dictionary,a:Dictionary,p:Dictionary)->bool:
	var move:String=p.base
	if not stage_ready(w,a,p):return false
	if not w.Realtime.Secondary.allows(w,s,a,move) or not w.Realtime.native_action_allowed(w,s,a,move):return false
	if not venue_permits(s,move): return false
	if not composite_venue_permits(s,p) or not composite_intent(w,s,a,p): return false
	if Delivery.detachable(p) and not Delivery.world_field(p) and chain_active(s,a): return false
	if melee(move) and not BodySkill.permits(a,move): return false
	if boost(move) and (not EnvironmentSkill.ready(s,a,move) if EnvironmentSkill.has(move) else Boost.active(s,s.rt.motors[a.uid])): return false
	if recovery(move) and not Recovery.ready(w,a,p): return false
	if move in Grip.MOVES and s.rt.has("grip"): return false
	if Counter.RULES.has(move) and Counter.offer(w,s,a,move).is_empty(): return false
	if area(move) and not Area.safe(w,s,a,p): return false
	if morph(move) and (a.has("body_shape") or a.has("battle_transform") or not w.size_variation_enabled or not w.spatial_motion_enabled): return false
	if morph(move) and p.get("morph",{}).has("replicas") and (a.has("projection") or a.species_id=="HUMAN" or w.Profiles.aquatic_resident(a)):return false
	if spatial_shift(move) and not SpaceSkill.ready(w,s,a,p): return false
	if copy_move(move) and CopySkill.offer(w,s,a,move).is_empty(): return false
	if transform(move) and w.Realtime.TransformSkill.offer(w,s,a).is_empty(): return false
	if sound(move):
		var uid:String=Group.opponent(s,a.uid)
		if uid=="" or Sound.active(s,s.rt.motors[uid]): return false
	return condition_met(w,s,a,p)
static func stage_capacity(w,a:Dictionary,p:Dictionary)->float:
	if Human.is_actor(a):return Human.capacity(w.Realtime.Program,a,p)
	# No level gate: native physical ability, understanding and practice.
	var stats:Dictionary=w.individual.stats(a)
	var aptitude:=100
	for t in p.mix:aptitude=mini(aptitude,Energy.aptitude(w,a,t))
	var control:=Energy.precision(w,a,p)
	var practice:Dictionary=records(a).get(recipe_key(p),{})
	return minf(100.0,12.0+float(w.Realtime.Traits.contest(a,"smart"))*20.0+minf(28.0,sqrt(float(stats.ATTACK))*2.2)+float(aptitude)*0.15+float(control)*0.35+minf(12.0,float(practice.get("hits",0))*2.0))
static func stage_ready(w,a:Dictionary,p:Dictionary)->bool:
	if a.get("species_id","")=="HUMAN" and not Human.physical_recipe(p):return false
	if Human.is_actor(a):return Human.ready(w.Realtime.Program,a,p)
	if not Stamina.advanced_stage(p):return true
	if a.has("battle_transform"):return false
	return float(Stamina.stage_difficulty(p))<=stage_capacity(w,a,p) and Stamina.price(p.base,0,p)<=Stamina.MAX
static func dangerous(s:Dictionary)->bool:
	return s.get("hostile",false) or s.has("rampage") or s.has("predator") or s.has("defender") or s.has("bird_conflict") or s.has("competition")
static func composite_intent(w,s:Dictionary,a:Dictionary,p:Dictionary)->bool:
	if not dangerous(s) or not (has_vm(p) or has_payload(p) or Capability.internal(str(p.get("base","")))): return true
	# Only evidence-mastered/equipped composite recipes can enter a genuine
	# hostile encounter; trial-only recipes stay in mutually accepted spar.
	return chain_allowed(w,a,p)
static func composite_venue_permits(s:Dictionary,p:Dictionary)->bool:
	if not has_vm(p) and not has_payload(p): return true
	# Single-contact payloads share the ordinary locked-target sweep.
	# No need to manufacture additional lanes merely to use a paid effect.
	if not has_vm(p) and not p.has("split") and not Delivery.active(p) and not p.get("payload",[]).is_empty():return true
	if Delivery.relaunches(p) and Delivery.group_required(p) and not s.get("group",false): return false
	if Delivery.detachable(p) and (s.has("cave") or s.get("water_combat",false)): return false
	if (Delivery.world_field(p) or Delivery.world_lanes(p)) and (s.has("predator") or s.has("defender") or s.has("bird_conflict") or s.has("water_combat")): return false
	if Delivery.spread(p) and (not s.get("group",false) or s.get("airborne_combat",false)): return false
	if s.get("group",false):
		if not p.get("multi",false): return false
		# Each reactive branch records its own actual target lock; contact
		# and terrain checks remain authoritative in Carrier.
	return true
static func venue_permits(s:Dictionary,move:String)->bool:
	if move in ["DIG","DIVE","FLY","BOUNCE"]:return s.get("spatial_bout",false) and not s.get("water_combat",false)
	if Registry.ACTION_RULES.has(move):return not s.get("group",false) and not s.get("water_combat",false) and not s.get("spatial_bout",false) and not s.get("airborne_combat",false) and not s.has("cave")
	if Counter.RULES.has(move) and move!="COUNTER":return not s.get("group",false) and not s.get("water_combat",false) and not s.get("spatial_bout",false) and not s.get("airborne_combat",false) and not s.has("cave")
	if move in ["DIG","DIVE","MAGNETRISE","BATONPASS","HEALINGWISH"]:return s.get("spatial_bout",false) and not s.get("water_combat",false)
	if move=="GRAVITY":return not s.has("cave") and not s.get("water_combat",false)
	if Registry.FIELD_RULES.get(move,{}).get("kind")=="switch_hit":return not s.has("cave") and (s.get("spatial_bout",false) or not s.get("airborne_combat",false)) and not s.get("water_combat",false)
	if move=="SUBSTITUTE":return not s.get("group",false) and not s.has("cave") and not s.get("airborne_combat",false) and not s.get("water_combat",false)
	if move=="CAMOUFLAGE":return not s.has("cave") and not s.get("group",false)
	if EnvironmentSkill.has(move):return not s.has("cave") and not s.get("water_combat",false) and not s.get("airborne_combat",false) and not s.get("spatial_bout",false)
	if Combo.ranged(move) and (s.get("group",false) or s.get("spatial_bout",false) or s.get("water_combat",false)):return false
	if spatial_shift(move): return not s.has("cave") and not s.get("airborne_combat",false) and not s.get("water_combat",false) and (not s.get("group",false) or s.get("hostile",false))
	if s.get("water_combat",false): return ranged(move) or (melee(move) and move.begins_with(Capability.PREFIX))
	if s.get("group",false):
		# Native barrier already uses the original intercept executor. Admit it
		# in Max sessions; no fabricated protection on a status cast.
		if barrier(move) and s.get("rt",{}).get("special_forms",{}).values().any(func(p):return p.get("kind")=="dynamax"):return true
		return Group.permits(move)
	if s.has("cave"): return not area(move) and not morph(move) and not transform(move)
	if s.get("airborne_combat",false): return move in ["TACKLE","QUICKATTACK","MIMIC","TRANSFORM"] or barrier(move) or boost(move) or sound(move) or ranged(move) or (melee(move) and move!="WRAP")
	return true
static func release_guard_valid(value:Variant)->bool:
	return Operations.guard_valid(value,0,true) if value is Dictionary else value in ["near","unbound","bound"]
static func condition_met(w,s:Dictionary,a:Dictionary,recipe:Dictionary)->bool:
	if not recipe.has("condition"): return true
	if recipe.condition is Dictionary:
		return s.has("rt") and a.uid in s.ids and Operations.evaluate(w,s,a,w.Realtime.Program,recipe.condition,recipe)
	if not s.has("rt") or a.uid not in s.ids: return false
	var uid:String=Group.opponent(s,a.uid)
	var foe:Dictionary=w.animals[uid]
	var bound:bool=int(s.rt.motors[uid].get("net_until",0))>int(s.rt.ticks) or Grip.caught(s,uid) or w.Realtime.Secondary.trapped(s,s.rt.motors[uid])
	match recipe.condition:
		"near": return w.Motor.point3(w,a).distance_to(w.Motor.point3(w,foe))<=48.0
		"bound": return bound
		"unbound": return not bound
	return false
static func resolved_mix(w,a:Dictionary,recipe:Dictionary)->Dictionary:
	var c:Dictionary=w.Realtime.TransformSkill.SpecialBattle.damage_conversion(w,a,recipe)
	if not c.is_empty():return {str(c.type):100}
	var mix:Dictionary=recipe.get("mix",{})
	var rule:String=Registry.POWER_RULES.get(recipe.get("base",""),"")
	var s:Dictionary=EnvironmentSkill.current(w,a)
	if mix.size()==1 and mix.values()[0]==100:
		var type:=""
		if rule=="tera_normal":type=str(w.Realtime.TransformSkill.tera_state(w,a).get("type",""))
		if rule=="natural_gift":type=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{}).get("natural_gift",w.Realtime.Items.gift_info(a.held_item)).get("type","")
		if rule=="weather_type":type={"sun":"FIRE","rain":"WATER","sand":"ROCK","hail":"ICE","snow":"ICE"}.get(EnvironmentSkill.weather(s,w),"")
		if rule=="terrain_type" and EnvironmentSkill.grounded(w,a):type={"grass":"GRASS","electric":"ELECTRIC","psychic":"PSYCHIC","misty":"FAIRY"}.get(EnvironmentSkill.active(s,"terrain").get("kind",""),"")
		if rule=="iv_type":
			var n:=0
			var axes=["HP","ATTACK","DEFENSE","SPEED","SPECIAL_ATTACK","SPECIAL_DEFENSE"]
			for i in range(axes.size()):n+=(int(a.iv[axes[i]])%2)<<i
			type=["FIGHTING","FLYING","POISON","GROUND","ROCK","BUG","GHOST","STEEL","FIRE","WATER","GRASS","ELECTRIC","PSYCHIC","ICE","DRAGON","DARK"][floori(float(n)*15.0/63.0)]
		if not type.is_empty():mix={type:100}
	if mix=={"NORMAL":100} and AbilityEffects.aerilate(w,a,recipe):mix={"FLYING":100}
	if mix.has("NORMAL") and not EnvironmentSkill.active(s,"ion").is_empty():
		mix=mix.duplicate();mix.ELECTRIC=int(mix.get("ELECTRIC",0))+int(mix.NORMAL);mix.erase("NORMAL")
	return mix
# The same resolved damage elements and effectiveness serve every
# modifier, including mixed-element charged items.
static func damage_mix(w,a:Dictionary,recipe:Dictionary)->Dictionary:
	var mix:Dictionary=resolved_mix(w,a,recipe)
	if Registry.POWER_RULES.get(recipe.base)=="second_type":
		var types:Array=w.individual.catalog.get_record("species",w.Realtime.TransformSkill.shape(a)).get("types",[])
		if types.size()>1:mix={types[1]:100}
	return mix
static func damage_effectiveness(w,a:Dictionary,b:Dictionary,recipe:Dictionary,t:String)->float:
	if t=="STELLAR":return 2.0 if not w.Realtime.TransformSkill.tera_state(w,b).is_empty() else 1.0
	var rule:String=Registry.POWER_RULES.get(recipe.get("base",""),"")
	var effectiveness:float=w.Combat.effectiveness_types(w.Realtime.TransformSkill.types(w,b),t,w.Realtime.TransformSkill.ability(a,w),rule) if rule=="water_weakness" else w.Combat.effectiveness(w,a,b,t)
	if rule=="flying_press":effectiveness*=w.Combat.effectiveness(w,a,b,"FLYING")
	return effectiveness
static func weighted_multiplier(w,a:Dictionary,b:Dictionary,recipe:Dictionary,element_factors:Dictionary={})->float:
	var total:=0.0
	var mix:=damage_mix(w,a,recipe)
	var types:Array=w.Realtime.TransformSkill.types(w,a)
	for t in mix:
		var stab:=AbilityEffects.stab(w,a,t)
		var effectiveness:=damage_effectiveness(w,a,b,recipe,t)
		var part:float=float(mix[t])/100.0*stab*effectiveness*w.Realtime.Items.type_factor(a,t,w)*w.Realtime.Items.effectiveness_factor(w,a,b,effectiveness)*EnvironmentSkill.element_factor(w,a,b,t,recipe.base)*AbilityEffects.element(w,a,b,t,effectiveness)
		total+=part*float(element_factors.get(t,1.0))
	return total
static func valid_terminal(w,s:Dictionary,a:Dictionary,attack:Dictionary,receipt:Dictionary)->bool:
	if not w.Realtime.Stamina.valid_cost(attack,str(receipt.move)): return false
	if not w.duels.has(s.id) or not is_same(w.duels[s.id],s) or not is_same(s.rt.motors[a.uid].attack,attack) or int(receipt.serial)!=int(w.totals.get("battle_serial",0)): return false
	if receipt.effect=="branch_multi" and not Branch.actual_rows(w.events,receipt.rt.branch_rows,a.uid,s.id,int(attack.id)): return false
	if receipt.effect=="combo" and not Combo.actual_rows(w.events,receipt.rt.combo_hits,a.uid,receipt.target,s.id,int(attack.id),receipt.move): return false
	if receipt.effect=="area_multi" and not Group.actual_rows(w.events,receipt.rt.area_hits,a.uid,s.id,int(attack.id),receipt.move): return false
	if receipt.effect=="damage" and not w.recent_events("hit").any(func(e):return e.uid==receipt.target and e.data.attacker==a.uid and e.data.get("session")==s.id and e.data.get("rt",{}).get("attack")==attack.id and e.data.amount==receipt.damage): return false
	return true
static func successful_terminal(receipt:Dictionary)->bool:
	if receipt.get("rt",{}).get("reason")=="observe":return receipt.effect=="status" and receipt.rt.has("payload_perception")
	if receipt.effect=="area_multi" and Group.effect_success(receipt.rt.get("area_effects",{})):return true
	if Registry.DEBUFFS.has(receipt.get("move")):return receipt.effect=="debuff" and receipt.rt.reason=="contact" and receipt.rt.get("secondary",{}).get("applied",false)
	return (receipt.effect=="branch_multi" and Branch.success(receipt.rt.branch_rows)) or (receipt.effect=="damage" and receipt.damage>0 and receipt.rt.reason=="contact") or receipt.effect=="defense" and (receipt.rt.reason in ["intercept","boost"] or receipt.rt.has("payload_fortify") or receipt.rt.has("payload_guard")) or receipt.effect=="speed" and receipt.rt.reason=="contact" or receipt.effect=="heal" and (receipt.rt.reason=="heal" or receipt.rt.has("payload_heal")) or receipt.effect=="combo" and receipt.get("combo_damage",0)>0 or receipt.effect=="debuff" and receipt.rt.reason=="sound" or receipt.effect=="morph" and receipt.rt.reason=="morph" or receipt.effect=="area_multi" and receipt.get("area_damage",0)>0 or receipt.effect=="copy" and receipt.rt.reason=="copy" or receipt.effect=="transform" and receipt.rt.reason=="transform" or receipt.effect=="status" and receipt.rt.reason=="contact" or receipt.effect=="space" and receipt.rt.reason=="space"
static func settle(w,s:Dictionary,a:Dictionary,attack:Dictionary,receipt:Dictionary)->void:
	chain_settle(w,s,a,attack,receipt)
	if not valid_terminal(w,s,a,attack,receipt):return
	w.Realtime.TransformSkill.SpecialBattle.settle_stellar(w,s,a,attack,receipt)
	w.Realtime.TransformSkill.SpecialBattle.settle_max(w,s,a,attack,receipt)
	w.Realtime.TransformSkill.SpecialBattle.z_settle(w,s,a,attack,receipt)
	var success:=successful_terminal(receipt)
	Energy.settle(w,s,a,attack,receipt,success)
	Wisdom.settle(w,a,receipt,success)
	if success and not attack.get("copy_origin",{}) and not attack.get("transform_origin",{}):
		var program:Dictionary=attack.get("program",{})
		if program.is_empty():program=native_recipe(w,str(receipt.move))
		var roles:=Operations.decision_roles(w,w.Realtime.Program,program) if not program.is_empty() else []
		if demonstrated_damage(receipt):
			w.Realtime.Traits.learn_lived(a,"contact" if "contact" in roles else "ranged",5)
			w.Experience.rescue_contact(w,a,s,receipt)
		elif receipt.effect=="defense" and receipt.rt.get("reason")=="intercept":w.Realtime.Traits.learn_lived(a,"guard",5)
	if attack.has("copy_origin") or attack.has("transform_origin") or attack.get("native_origin",false): return
	if not attack.has("program") or not a.has("skill_research"): return
	var r:Dictionary=records(a).get(recipe_key(attack.program),{})
	if r.is_empty(): return
	if not same_recipe(attack.program,r.recipe) or int(receipt.serial)<=int(r.last_serial) or r.trials>=MAX_TRIALS: return
	r.last_serial=int(receipt.serial); r.trials=int(r.trials)+1
	settle_lanes(r,receipt)
	# Persist the best actual paid damaging result in the existing
	# research record. The 500-event ring is presentation/history, not
	# the lifetime of a learned observation.
	if demonstrated_damage(receipt):
		var damage:int=int(receipt.get("branch_damage",receipt.damage))
		if damage>int(r.get("performance",{}).get("damage",0)):
			r.performance={"serial":int(receipt.serial),"damage":damage,"cost":int(receipt.stamina_cost)}
	if success:r.hits=int(r.hits)+1
	if r.trials==12 and r.hits<MASTERY_HITS:
		w.Realtime.Traits.learn_lived(a,"bottleneck",1)
		w.event("partner_research_bottleneck",a.uid,{"recipe":r.recipe,"trials":r.trials,"hits":r.hits})
	# A research recipe used successfully against a real, sufficiently
	# challenging opponent counts toward the same training interval as a
	# target. No extra bond for repeated casts, or unchallenging opponents.
	if success and (demonstrated_damage(receipt) or receipt.effect in ["heal","defense","status","debuff","speed"] and (receipt.rt.get("reason")=="heal" or receipt.rt.get("reason")=="intercept" or receipt.rt.get("status_effect",{}).get("applied",false) or receipt.rt.get("secondary",{}).get("applied",false))) and a.get("custody","")=="trainer":
		var owner:String=a.get("trainer_id","")
		var foe:Dictionary=w.animals.get(receipt.target,{})
		if owner!="" and owner in [str(s.get("trainer_bout","")),str(s.get("field_trainer",""))] and not foe.is_empty() and int(foe.level)>=maxi(1,int(a.level)-5) and Partner.reward_due(a,owner,"training",w.minute):
			if Partner.earned(w,a,owner,"training",describe(attack.program)+" · 实战",foe.uid,720):
				w.event("partner_training_progress",a.uid,{"trainer":owner,"serial":receipt.serial,"move":receipt.move,"hits":r.hits})
	if success and r.hits==MASTERY_HITS and receipt.effect in ["damage","defense","speed","heal","combo","debuff","morph","area_multi","copy","transform","status","branch_multi","space"]:
		w.event("skill_mastered",a.uid,{"recipe":r.recipe,"serial":receipt.serial})
static func lane_contacts(p:Dictionary,d:Dictionary)->Dictionary:
	var result:Dictionary={}
	if not p.has("split") or d.get("effect") not in ["branch_multi","miss"] or Delivery.merge_age(p)>0 or p.get("coalesce",false):return result
	for x in d.get("rt",{}).get("branch_rows",[]):
		var lane:=str(Delivery.branch(p,int(x.index)))
		result[lane]=result.get(lane,false) or x.effect not in ["immune","miss"]
	return result
static func settle_lanes(r:Dictionary,d:Dictionary)->void:
	var contacts:=lane_contacts(r.recipe,d)
	if contacts.is_empty():return
	var rows:Dictionary=r.get("lane_experience",{})
	for lane in contacts:
		var row:Dictionary=rows.get(lane,{"contacts":0,"success":0,"last_serial":0})
		if int(d.serial)<=int(row.last_serial):continue
		row.contacts+=1
		if contacts[lane]:row.success+=1
		row.last_serial=int(d.serial);rows[lane]=row
	r.lane_experience=rows
static func valid_lanes(r:Dictionary,p:Dictionary)->bool:
	var rows:Variant=r.get("lane_experience",{})
	if not rows is Dictionary or rows.size()>p.get("split",[]).size():return false
	if r.has("lane_experience") and (rows.is_empty() or Delivery.merge_age(p)>0 or p.get("coalesce",false)):return false
	for k in rows:
		if not Delivery.valid_branch_key(k,p.get("split",[]).size()):return false
		var x:Variant=rows[k]
		if not x is Dictionary or x.size()!=3:return false
		for f in ["contacts","success","last_serial"]:
			if not integral(x.get(f)) or x[f]<0:return false
		if x.contacts<1 or x.contacts>r.trials or x.success>x.contacts or x.success>r.hits or x.last_serial<1 or x.last_serial>r.last_serial:return false
	return true
static func valid_record(r:Variant,max_serial:int)->bool:
	if not r is Dictionary or r.size()!=5+(1 if r.has("origin") else 0)+(1 if r.has("performance") else 0)+(1 if r.has("lane_experience") else 0) or not r.get("equipped") is bool or (r.has("origin") and r.origin!="grammar"): return false
	var p:=compile_contact(r.get("recipe"))
	if not valid_program(p) or (p.base=="TACKLE" and p.mix.size()<2): return false
	for k in ["trials","hits","last_serial"]:
		if not integral(r.get(k)) or r[k]<0: return false
	if r.has("performance"):
		var proof:Variant=r.performance
		if not proof is Dictionary or proof.size()!=3 or not integral(proof.get("serial")) or proof.serial<1 or proof.serial>r.last_serial or not integral(proof.get("damage")) or proof.damage<=0 or proof.damage>100000 or (not integral(proof.get("cost")) or proof.cost>Stamina.price(p.base,0,p) or proof.cost<Stamina.price(p.base,100,p) or (proof.cost!=Stamina.price(p.base,0,p) and not Stamina.discountable(p))) or r.hits<1: return false
	return valid_lanes(r,p) and r.trials<=MAX_TRIALS and r.hits<=r.trials and r.last_serial<=max_serial and r.last_serial>=r.trials and (r.trials==0)==(r.last_serial==0) and (not r.equipped or r.hits>=MASTERY_HITS)
static func valid_actor(a:Dictionary,max_serial:int,max_minute:int=-1)->bool:
	if a.has("legacy_skill_import"):
		var old:Variant=a.legacy_skill_import
		if not a.get("player_avatar",false) or a.species_id!="HUMAN" or not old is Dictionary or old.size()!=2 or not integral(old.get("base")) or old.base<0 or not Human.valid(load("res://runtime/ecology/ecology_skill_program.gd"),old.get("state")) or old.base+int(old.state.serial)>max_serial or not old.state.has("skill_research"):return false
		var current:=records(a)
		for key in records(old.state):
			var r:Dictionary=records(old.state)[key];var now:Dictionary=current.get(key,{})
			if now.is_empty() or int(now.get("trials",-1))<int(r.trials) or int(now.get("hits",-1))<int(r.hits) or int(now.get("last_serial",-1))<(int(old.base)+int(r.last_serial) if r.last_serial>0 else 0):return false
	if not valid_inherited(a,max_serial) or not Energy.valid(a,max_serial,max_minute) or not Wisdom.valid(a,max_serial) or not chain_valid_actor(a,max_serial): return false
	if a.has("skill_composed_serial") and (not a.has("skill_research") or not integral(a.skill_composed_serial) or a.skill_composed_serial<0 or a.skill_composed_serial>max_serial): return false
	if not a.has("skill_research"): return not a.has("skill_library")
	if a.is_egg or not valid_record(a.skill_research,max_serial): return false
	var library:Variant=a.get("skill_library",{})
	if not library is Dictionary or library.size()>max_serial+LIBRARY_LIMIT or library.has(recipe_key(a.skill_research.recipe)): return false
	for key in library:
		if not key is String or not valid_record(library[key],max_serial) or key!=recipe_key(library[key].recipe): return false
	var all:=records(a); var trials:=0; var drafts:=0
	for r in all.values():
		trials+=int(r.trials); drafts+=int(r.trials==0)
	return trials<=max_serial and drafts<=LIBRARY_LIMIT
static func valid_program(p:Variant)->bool:
	var normalized:=compile_contact(p)
	return not normalized.is_empty()
static func same_recipe(a:Variant,b:Variant)->bool:
	var first:=compile(a); var second:=compile(b)
	return not first.is_empty() and not second.is_empty() and first==second
## Candidates come from the actor's actual native move catalog, not a list
## of predefined species variants. Only one candidate per type is proposed.
static func candidates(w,a:Dictionary)->Array:
	var out:Array=[]
	if not a.alive or a.is_egg or a.hp<=0: return out
	out.append_array(Capability.candidates(a,w))
	if Human.is_actor(a):return out.filter(func(p):return knows(w,a,p))
	var native:Array=w.individual.species(a).types
	var known:Dictionary={}
	for slot in a.moves:
		if not w.individual.catalog.has_record("moves",slot.id): continue
		var row:Dictionary=w.individual.catalog.get_record("moves",slot.id)
		var t:String=str(row.get("type",""))
		if t in TYPES and t!="NORMAL": known[t]=true
	for t in energy_types(w,a):
		if t!="NORMAL": known[t]=true
	for t in native+TYPES:
		if not known.has(t): continue
		known.erase(t)
		for share in [40,20,60,80]:
			var p:=compile_contact({"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":100-share,t:share}})
			if knows(w,a,p): out.append(p)
	var learned:Array=energy_types(w,a)
	for i in range(learned.size()):
		for j in range(i+1,learned.size()):
			if "NORMAL" in [learned[i],learned[j]]: continue
			var p:=compile_contact({"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":40,learned[i]:30,learned[j]:30}})
			if knows(w,a,p): out.append(p)
	for move in FORMS:
		if move=="TACKLE" or not a.moves.any(func(slot):return slot.id==move): continue
		for t in TYPES:
			var p:=compile_contact({"base":move,"carrier":FORMS[move],"mix":{t:100}})
			if knows(w,a,p): out.append(p)
		for i in range(learned.size()):
			for j in range(i+1,learned.size()):
				var p:=compile_contact({"base":move,"carrier":FORMS[move],"mix":{learned[i]:50,learned[j]:50}})
				if knows(w,a,p): out.append(p)
		if ranged(move):
			for form in ["ball","line","net","cloud"]:
				if form==FORMS[move] or not shape_known(a,form): continue
				for t in learned:
					var variant:=compile_contact({"base":move,"carrier":form,"mix":{t:100}})
					if knows(w,a,variant): out.append(variant)
	# Propose bounded movement experiments from learned carrier capabilities.
	# Do not grant knowledge or mastery; existing research owns selection.
	var motion_variants:Array=[]
	for p in out:
		if not ranged(p.base) or p.has("vm"): continue
		var alternate:=""
		for form in VM.SHAPES:
			if form!=p.carrier and shape_known(a,form): alternate=form; break
		if alternate=="": continue
		var variant:Dictionary=p.duplicate(true)
		variant.vm=[{"op":"wait","ticks":2},{"op":"shape","form":alternate},{"op":"turn","degrees":15},{"op":"wait","ticks":4},{"op":"turn","degrees":-15}]
		var normalized:=compile(variant)
		if knows(w,a,normalized): motion_variants.append(normalized)
		if motion_variants.size()>=8: break
	out.append_array(motion_variants)
	return out.filter(func(p):return not p.mix.keys().any(func(t):return Energy.blocked(w,a,t)))
const TYPE_NAMES={"NORMAL":"一般","FIRE":"火","WATER":"水","ELECTRIC":"电","GRASS":"草","ICE":"冰","FIGHTING":"格斗","POISON":"毒","GROUND":"地面","FLYING":"飞行","PSYCHIC":"超能力","BUG":"虫","ROCK":"岩石","GHOST":"幽灵","DRAGON":"龙","DARK":"恶","STEEL":"钢","FAIRY":"妖精"}
const PALETTE={"NORMAL":"ded6bb","FIRE":"fc7540","WATER":"65bfff","ELECTRIC":"f7d24f","GRASS":"81d868","ICE":"b9efff","FIGHTING":"e58e72","POISON":"b77bdb","GROUND":"d9af72","FLYING":"b3d5f7","PSYCHIC":"ee86ca","BUG":"adcf54","ROCK":"c8af75","GHOST":"967fc5","DRAGON":"7f8bea","DARK":"817b93","STEEL":"cbd9e5","FAIRY":"f2a7d7"}
static func describe(recipe:Dictionary)->String:
	var words:Array[String]=[]
	for t in TYPES:
		if recipe.mix.has(t): words.append("%s%d%%"%[TYPE_NAMES[t],int(recipe.mix[t])])
	var name_text:String=({"body_contact":"身体冲击","net":"能量网","ball":"能量球","line":"能量流","barrier":"能量屏障","part_contact":"部位攻击 "+str(BodySkill.PARTS.get(recipe.base,"")),"self_boost":"身体强化 "+str(recipe.base),"self_heal":"自我恢复","sound":"声音传播","area":"自身范围释放","copy":"临时模仿","transform":"战斗变身","cloud":"粉末扩散"}.get(recipe.carrier,"原创技能")+" · ")+"/".join(words)
	if recipe.has("output"):name_text+=" / %d%% SP"%recipe.output
	if recipe.base=="CAPABILITY_PART_HAND":name_text=name_text.replace("部位攻击 hand","拳击")
	if recipe.base=="CAPABILITY_PART_FOOT":name_text=name_text.replace("部位攻击 foot","踢击")
	if recipe.has("brace"):name_text+=" / 抗冲击%d%%"%recipe.brace
	if Stamina.advanced_stage(recipe):name_text+=" / 难度%d"%Stamina.stage_difficulty(recipe)
	if recipe.has("formation"):
		name_text+=" / %d%% / %d rpm"%[recipe.formation.compression,recipe.formation.spin]
		if recipe.formation.has("release"):name_text+=" / %d"%recipe.formation.release+"f"
		if recipe.formation.has("shear"):name_text+=" / 剪切%d%%"%recipe.formation.shear
	if recipe.has("split"): name_text+=" · %d分支"%recipe.split.size()
	if recipe.has("fork_after"): name_text+=" · 飞行%d帧后分裂"%recipe.fork_after
	if recipe.has("merge_after"): name_text+=" · %d帧合流"%recipe.merge_after
	if recipe.has("topology"): name_text+=" · %d段分合拓扑"%recipe.topology.size()
	if recipe.get("coalesce",false): name_text+=" · 自主分合"
	if recipe.get("couple",false): name_text+=" · 碰撞融合"
	if has_vm(recipe): name_text+=" · VM"
	if has_payload(recipe): name_text+=" · 效果组合"
	if recipe.get("materialize",false): name_text+=" · 材料反应"
	if recipe.get("structural",false):name_text+=" · 结构组合"
	if recipe.has("reaction_interval"): name_text+=" · 每%d帧反应"%recipe.reaction_interval
	if recipe.get("multi",false): name_text+=" · 独立命中"
	if Delivery.active(recipe):
		var modes:Array=[]
		for i in range(Delivery.children(recipe).size()):
			var life:=Delivery.policy(recipe,i)
			var mode:String={"pulse":"周期场域","attach":"附着","pierce":"穿透","sequence":"递送序列"}.get(life.get("mode",""),"")
			if life.get("detach",false): mode="独立"+mode
			if Delivery.fanout(recipe,i)>1: mode+="×%d目标"%Delivery.fanout(recipe,i)
			if mode!="" and mode not in modes: modes.append(mode)
		name_text+=" · "+"/".join(modes)
	if recipe.has("delay"): name_text+=" · 延迟%d帧"%recipe.delay
	if recipe.has("space"):
		name_text+=" · 空间位移%d像素 / 相位%d帧"%[recipe.space.distance,recipe.space.phase]
	if recipe.has("condition"): name_text+=" · "+("组合感知" if recipe.condition is Dictionary else str({"near":"近距","unbound":"未束缚","bound":"已束缚"}.get(recipe.condition,"")))
	return name_text
static func color(recipe:Dictionary)->Color:
	var result:=Color(0,0,0,0); var sum:=0.0
	for t in recipe.mix:
		if t=="NORMAL": continue
		var f:float=float(recipe.mix[t]); result+=Color(PALETTE[t])*f; sum+=f
	return Color.WHITE if sum<=0 else Color(result.r/sum,result.g/sum,result.b/sum,1.0)
## Completed cast only. A multi-target demonstration belongs to the
## actually struck student, not merely the initial aimed-at opponent.
static func demonstrated_damage(d:Dictionary,target:String="")->bool:
	var rt:Dictionary=d.get("rt",{})
	if rt.get("branch_partial",false): return false
	if d.get("effect")=="branch_multi":
		return rt.get("branch_rows",[]).any(func(x):return x.amount>0 and (target=="" or x.target==target))
	return d.get("effect")=="damage" and int(d.get("damage",0))>0 and (target=="" or d.get("target")==target)
## A training target is a physical contact sink, never a fake opponent.
## Direct part strikes and ordinary damaging carriers share a contact sink.
static func target_cast_active(w,uid:String)->bool:
	for row in w.world_fields.values():
		if row.field.get("training_target","")!="" and row.field.owner==uid:return true
	return false
## Reuse the exact ordinary carrier path and the shared first-blocker probe.
## This adapter only classifies the already computed contact destination.
static func target_sweep(w,a:Dictionary,r:Dictionary,p:Dictionary,origin:Vector2,heading:Vector2,age:int)->Dictionary:
	var carrier=w.Realtime.Carrier
	var attack:Dictionary={"origin":[origin.x,origin.y,0],"program":p,"heading":w.Motor.pack(heading)}
	var f:Vector2=carrier.point(attack,heading,age-1)
	var t:Vector2=carrier.point(attack,heading,age)
	var shape:String=carrier.current_shape(attack,age)
	var terrain:Dictionary=carrier.terrain_hit(w,f,t,shape)
	var blocker:float=carrier.first_blocker(w,a,{"uid":""},f,t,shape)
	if terrain.is_empty():return {"reason":"blocked"} if blocker>=0 else {}
	if not terrain.has("cell") or r.is_empty() or w.pos(terrain.cell)!=w.pos(r.cell) or blocker<0 or blocker+0.00001<float(terrain.fraction):return {"reason":"blocked"}
	if not carrier.contact_enabled(attack,heading,age):return {"reason":"blocked"}
	return {"reason":"contact","contact":f.lerp(t,float(terrain.fraction)),"age":age,"shape":shape}
## Read-only physical candidate evaluation, shared by the actual cast and
## a trainer's approach intent. A candidate cannot create a hit or SP debit.
static func target_lane(w,a:Dictionary,r:Dictionary,p:Dictionary,origin:Vector2)->Dictionary:
	var B=w.Entities.Buildings;var center:=Vector2(w.pos(r.cell)*32)
	var projectile:bool=p.carrier!="part_contact"
	var distance:=origin.distance_to(center)
	if distance<1 or distance>(192.0 if projectile else 48.0):return {}
	var heading:=origin.direction_to(center)
	if projectile:
		for age in range(1,Delivery.max_age(p)+1):
			var hit:=target_sweep(w,a,r,p,origin,heading,age)
			if hit.is_empty():continue
			return hit if hit.reason=="contact" else {}
	else:
		var prev:Vector2=BodySkill.program_state(a,p,origin,heading,0).point
		for age in range(1,BodySkill.ACTIVE+1):
			var next:Vector2=BodySkill.program_state(a,p,origin,heading,age).point
			var hit:float=w.Realtime.Carrier.swept_box(prev,next,center,Vector2.ONE*B.trunk(r).x)
			if hit>=0:
				var contact:=prev.lerp(next,hit)
				return {"contact":contact} if w.Habitat.sight_clear(w,Vector3(origin.x,origin.y,8),Vector3(contact.x,contact.y,8)) else {}
			prev=next
	return {}
## Use the existing native motion queue and route owner to find a clear
## release position. No state is committed until ordinary motion accepts
## a step. The caller retains its existing bounded interaction intent.
static func target_prepare(w,a:Dictionary,r:Dictionary,trainer:String,at:Vector2i,authorized:bool=false)->String:
	if a.is_empty() or not a.alive or a.hp<=0 or not w.Trainer.owned(a,trainer) or not w.visible_body(a) or not w.Profiles.mobile(a) or a.attached!="" or a.has("underground") or a.has("rt_air") or a.has("rt_space") or w.SpatialMotion.airborne(a) or w.duel_of(a.uid)!="" or w.Defense.active(a):return "blocked"
	var contact:bool=w.Trainer.contact(w,trainer,at,a,6)
	# A previously heard bounded command can survive a short obstruction
	# while walking. Casting itself still requires renewed physical contact.
	if not contact and (not authorized or w.distance(at,w.pos(a.cell))>8):return "blocked"
	if a.has("rt_walk"):return "moving"
	var p:=compile(a.get("skill_research",{}).get("recipe",{}))
	if not target_recipe(p) or not knows(w,a,p) or not stage_ready(w,a,p) or target_cast_active(w,a.uid):return "blocked"
	if contact and not target_lane(w,a,r,p,w.Motor.point(a)).is_empty():return "ready"
	if a.hunger>=39 or a.thirst>=50 or a.energy<30 or a.sleep_pressure>=75 or w.Injury.needs_rest(a):return "blocked"
	# The shared motion owner permits only one settled segment per biological
	# boundary. A legal first step is not a failed multi-step approach.
	if w.space_segments.get(a.uid,{}).get("minute",-1)==w.minute:return "moving"
	var here:Vector2i=w.pos(a.cell);var center:Vector2i=w.pos(r.cell)
	# Small bodies often cannot strike from a 32px tile center. Seek a
	# legal stance inside the current cell via the existing continuous
	# motor; no teleport or hit-radius increase.
	if contact and p.carrier=="part_contact" and w.distance(here,center)==1:
		var origin:Vector2=w.Motor.point(a);var heading:=origin.direction_to(Vector2(center*32))
		for i in range(2,17,2):
			var point:Vector2=origin+heading*float(i)
			if Vector2i(roundi(point.x/32.0),roundi(point.y/32.0))!=here:continue
			if target_lane(w,a,r,p,point).is_empty():continue
			if w.Motor.queue_ground_point(w,a,point):return "moving"
	var radius:=1 if p.carrier=="part_contact" else 6
	var options:Array[Vector2i]=[]
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var q:=center+Vector2i(x,y)
			if q==here or q==center or q==at or w.distance(at,q)>6 or not w.inside(q) or not w.Entities.surface_passable(w,a,q):continue
			options.append(q)
	options.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	var blocked:Dictionary={}
	for b in w.animals.values():
		if b.uid!=a.uid and w.visible_body(b) and b.attached=="" and not w.SpatialMotion.airborne(b):blocked[w.key(w.pos(b.cell))]=true
	var goals:Array=[]
	for q in options:
		if blocked.has(w.key(q)) or not w.Habitat.sight_clear(w,Vector3(at.x*32.0,at.y*32.0,16),Vector3(q.x*32.0,q.y*32.0,8)):continue
		if target_lane(w,a,r,p,Vector2(q*32)).is_empty():continue
		goals.append(q)
	if goals.is_empty():return "blocked"
	var origin:Vector2=w.Motor.point(a)
	var route:Array=w.Motor.LocalReach.physical_path(w,here,goals,12,blocked,func(f:Vector2i,t:Vector2i):
		return w.Entities.surface_passable(w,a,t) and w.Motor.clear(w,a,origin if f==here else Vector2(f*32),Vector2(t*32)))
	if not route.is_empty() and w.Motor.queue_ground(w,a,route[0],"crawl"):return "moving"
	return "blocked"
static func target_practice(w,a:Dictionary,r:Dictionary)->bool:
	if a.is_empty() or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or not a.alive or a.is_egg or a.hp<=0 or not w.visible_body(a) or a.attached!="" or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("underground") or w.SpatialMotion.airborne(a) or w.duel_of(a.uid)!="":return false
	var B=w.Entities.Buildings
	if not B.is_building(r) or not w.resources.has(r.id) or not is_same(w.resources[r.id],r) or not B.TYPES.get(B.type_of(r),{}).get("training",false) or r.building.hp<=1:return false
	if B.TYPES[B.type_of(r)].get("research_lab",false) and not B.power_active(w,r):return false
	var row:Dictionary=a.get("skill_research",{})
	var p:Dictionary=compile(row.get("recipe",{}))
	if not target_recipe(p) or not knows(w,a,p) or not stage_ready(w,a,p) or int(row.trials)>=MAX_TRIALS or target_cast_active(w,a.uid):return false
	var origin:Vector2=w.Motor.point(a);var center:=Vector2(w.pos(r.cell)*32)
	var projectile:bool=p.carrier!="part_contact"
	if origin.distance_to(center)<1 or origin.distance_to(center)>(192.0 if projectile else 48.0) or (not projectile and not B.near(w,r,w.pos(a.cell))):return false
	var move:Dictionary=Capability.damage_record(p) if Capability.internal(p.base) else w.individual.catalog.get_record("moves",p.base)
	if int(move.get("base_damage",0))<=0:return false
	var heading:=origin.direction_to(center)
	var contact:Vector2=origin
	var witness:Dictionary={}
	if projectile:
		if w.world_fields.size()>=w.WorldFields.MAX_FIELDS or not w.admit_carrier(a,p):return false
	var lane:=target_lane(w,a,r,p,origin)
	if lane.is_empty():return false
	contact=lane.contact
	var paid:=Stamina.spend(a,p.base,0,p)
	if paid.is_empty():return false
	paid.program=p.duplicate(true)
	if projectile:
		var start:int=w.WorldFields.frame(w)
		var id:String="target:"+a.uid+":"+str(start)
		var field:Dictionary={"id":id,"owner":a.uid,"targets":[],"training_target":r.id,"start":start,"center":w.Motor.pack3(Vector3(origin.x,origin.y,0)),"shape":p.carrier,"paid":paid,"heading":w.Motor.pack(heading)}
		w.world_fields[id]={"field":field,"next":1}
		w.event("skill_target_released",a.uid,field.duplicate(true))
		return true
	return settle_target(w,a,r,p,paid,origin,contact,witness)
static func settle_target(w,a:Dictionary,r:Dictionary,p:Dictionary,paid:Dictionary,origin:Vector2,contact:Vector2,witness:Dictionary={},cast:String="")->bool:
	var row:Dictionary=a.get("skill_research",{})
	if not same_recipe(row.get("recipe",{}),p) or int(row.trials)>=MAX_TRIALS or r.building.hp<=1:return false
	var projectile:bool=p.carrier!="part_contact"
	var move:Dictionary=Capability.damage_record(p) if Capability.internal(p.base) else w.individual.catalog.get_record("moves",p.base)
	var before:int=r.building.hp
	var strength:float=sqrt(float(w.Profiles.Size.mass_kg(w,a)))*2.0
	if projectile:
		var stats:Dictionary=w.individual.stats(a)
		strength=sqrt(float(stats.get("SPECIAL_ATTACK" if int(move.get("category",0))==1 else "ATTACK",1)))*float(move.base_damage)/20.0*Energy.factor(w,a,p)
	var damage:=mini(before-1,clampi(roundi(strength*float(Stamina.output_percent(p))/100.0),1,60))
	r.building.hp-=damage
	w.Entities.Buildings.notice_damage(w,r,before)
	var serial:=int(w.totals.get("battle_serial",0))+1
	w.totals.battle_serial=serial
	row.trials+=1;row.hits+=1;row.last_serial=serial
	var receipt:Dictionary={"serial":serial,"program":p.duplicate(true),"target":r.id,"target_type":w.Entities.Buildings.type_of(r),"before":before,"after":r.building.hp,"damage":damage,"payment":paid,"origin":w.Motor.pack(origin),"contact":w.Motor.pack(contact)}
	if projectile:receipt.carrier_witness=witness
	if cast!="":receipt.cast=cast
	w.event("skill_target_contact",a.uid,receipt)
	if row.hits>=MASTERY_HITS:observe_target(w,a,receipt)
	var owner:String=a.get("trainer_id","")
	var trainer:Dictionary=w.Entities.Buildings.owner_body(w,owner)
	var at:Vector2i=w.player_obstacle if owner==w.Trainer.PLAYER else w.pos(trainer.cell) if not trainer.is_empty() and trainer.alive and trainer.hp>0 else Vector2i(-100,-100)
	if owner!="" and w.inside(at) and w.Trainer.contact(w,owner,at,a,6):
		var due:=Partner.reward_due(a,owner,"training",w.minute)
		if due and Partner.note(w,a,owner,"training",describe(p)):
			var stat:="SPECIAL_ATTACK" if int(move.get("category",0))==1 else "ATTACK"
			var ev_before:int=a.ev[stat]
			w.individual.unit(a).add_ev(stat,Partner.training_gain(a,owner))
			w.event("partner_training_gain",a.uid,{"trainer":owner,"serial":serial,"stat":stat,"gain":int(a.ev[stat])-ev_before,"hits":row.hits,"move":p.base})
	if row.hits==MASTERY_HITS:w.event("skill_mastered",a.uid,{"recipe":p,"serial":serial})
	return true
## WorldFields owns time, identity, persistence and the normal GAS runner.
## The training receiver only resolves an actual terrain contact.
static func step_target_field(w,id:String)->bool:
	var row:Dictionary=w.world_fields[id];var f:Dictionary=row.field
	var a:Dictionary=w.animals.get(f.owner,{})
	var r:Dictionary=w.resources.get(f.training_target,{})
	var B=w.Entities.Buildings
	var reason:="interrupted"
	if not a.is_empty() and a.alive and not a.has("containment") and B.is_building(r) and B.TYPES.get(B.type_of(r),{}).get("training",false) and r.building.hp>1:
		var origin:=Vector2(f.center[0],f.center[1]);var p:Dictionary=f.paid.program;var age:int=row.next
		var hit:=target_sweep(w,a,r,p,origin,w.Motor.unpack(f.heading),age)
		if hit.is_empty() and age<Delivery.max_age(p):
			row.next+=1;return true
		reason=hit.get("reason","missed")
		if reason=="contact" and not settle_target(w,a,r,p,f.paid,origin,hit.contact,{"age":age,"shape":hit.shape},id):reason="interrupted"
	w.event("skill_target_ended",f.owner,{"id":id,"frame":w.WorldFields.frame(w),"reason":reason})
	w.world_fields.erase(id)
	return false
static func valid_target_field(f:Variant,actors:Dictionary)->bool:
	if not f is Dictionary or f.size()!=9 or not actors.has(f.get("owner")) or f.get("targets")!=[] or not f.get("training_target") is String or not f.training_target.begins_with("structure:") or not integral(f.get("start")) or f.start<0:return false
	if f.get("id")!="target:"+str(f.owner)+":"+str(int(f.start)):return false
	var paid:Variant=f.get("paid")
	if not paid is Dictionary or not paid.get("program") is Dictionary or not target_recipe(paid.program) or paid.program.carrier=="part_contact" or f.get("shape")!=paid.program.carrier or not Stamina.valid_cost(paid,paid.program.base):return false
	if actors[f.owner].get("species_id","")=="HUMAN" and not Human.physical_recipe(paid.program):return false
	if not BodySkill.Motor.valid_triple(f.get("center"),10000000) or f.center[2]!=0 or not BodySkill.Motor.valid_pair(f.get("heading"),1):return false
	var xy:Array=f.training_target.get_slice(":",1).split("_")
	if xy.size()!=2 or not str(xy[0]).is_valid_int() or not str(xy[1]).is_valid_int():return false
	var delta:=Vector2(int(xy[0]),int(xy[1]))*32.0-Vector2(f.center[0],f.center[1])
	return delta.length()>=1 and delta.length()<=192.001 and delta.normalized().distance_to(BodySkill.Motor.unpack(f.heading))<0.002
static func valid_target_fields(snapshot:Dictionary,actors:Dictionary,now:int,pending:Dictionary)->bool:
	var released:Dictionary={};var ended:Dictionary={};var contacts:Dictionary={}
	var events:Array=snapshot.events
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="skill_target_released":
			if not valid_target_field(d,actors) or d.owner!=e.uid or d.start>now or released.has(d.id):return false
			released[d.id]=d
		elif e.kind=="skill_target_contact" and d.has("cast"):
			if not d.cast is String or contacts.has(d.cast) or ended.has(d.cast):return false
			var f:Dictionary=released.get(d.cast,{})
			if f.is_empty():
				if events.size()<500:return false
			elif f.owner!=e.uid or f.training_target!=d.target or f.paid!=d.payment or f.center.slice(0,2)!=d.origin:return false
			contacts[d.cast]=true
		elif e.kind=="skill_target_ended":
			if not d.get("id") is String or ended.has(d.id) or not integral(d.get("frame")) or d.frame>now or d.get("reason") not in ["contact","blocked","missed","interrupted"]:return false
			var f:Dictionary=released.get(d.id,{})
			if f.is_empty():
				if events.size()<500:return false
			elif f.owner!=e.uid or d.frame<f.start or d.frame>=f.start+Delivery.max_age(f.paid.program):return false
			if (d.reason=="contact")!=contacts.has(d.id) and events.size()<500:return false
			ended[d.id]=true
	for id in pending.keys():
		var row:Variant=pending[id]
		if not row is Dictionary or not row.get("field") is Dictionary or not row.field.has("training_target"):continue
		var f:Dictionary=row.field
		if row.size()!=2 or not valid_target_field(f,actors) or f.id!=id or ended.has(id) or contacts.has(id) or not integral(row.get("next")) or row.next<1 or row.next>Delivery.max_age(f.paid.program) or int(row.next)!=now-int(f.start)+1:return false
		if released.has(id):
			if released[id]!=f:return false
		elif events.size()<500:return false
		if not same_recipe(actors[f.owner].get("skill_research",{}).get("recipe",{}),f.paid.program):return false
		pending.erase(id)
	for id in released:
		if not ended.has(id) and not snapshot.get("world_fields",{}).has(id):return false
	return true
static func target_recipe(p:Dictionary)->bool:
	# JSON journals represent integral fields as floats. Use the same
	# canonical compiler as every other recipe consumer before inspecting
	# the allocated effects; do not reject a saved legal recipe by type.
	var q:=compile(p)
	return q.get("carrier") in ["part_contact","ball","line","net","cloud"] and q.keys().all(func(k):return k in ["base","carrier","mix","output","payload","vm"]) and (not q.has("payload") or q.payload==[{"kind":"damage","share":100}]) and (not q.has("vm") or (q.carrier!="part_contact" and not VM.reactive(q.vm))) and not q.get("base","") in ["COUNTER","BIND","WRAP"] and not Counter.RULES.has(q.get("base","")) and not Registry.ACTION_RULES.has(q.get("base","")) and Combo.count(q.base)==0
static func training_recipe(w,a:Dictionary,move:String)->Dictionary:
	var p:=native_recipe(w,move)
	if p.is_empty() or p.base=="TACKLE" or not valid_program(p) or not (attack_power(w,p)>0.0 or recovery(move) or barrier(move) or move in Registry.STATUS_CONTACT or Registry.DEBUFFS.has(move)) or not knows(w,a,p) or p.mix.keys().any(func(t):return Energy.blocked(w,a,t)):return {}
	return p
static func valid_target_receipt(a:Dictionary,d:Dictionary)->bool:
	if not d.get("program") is Dictionary or not target_recipe(d.program) or (a.get("species_id","")=="HUMAN" and not Human.physical_recipe(d.program)) or not d.get("payment") is Dictionary or d.payment.get("program")!=d.program or not Stamina.valid_cost(d.payment,d.program.base):return false
	if not d.get("target") is String or not d.target.begins_with("structure:"):return false
	for k in ["serial","before","after","damage"]:
		if not integral(d.get(k)) or d[k]<1:return false
	var kind:Variant=d.get("target_type","ECO_BUILD_TRAINING_TARGET")
	if not kind is String:return false
	var B=load("res://runtime/ecology/ecology_buildings.gd")
	var spec:Dictionary=B.TYPES.get(kind,{})
	if not spec.get("training",false) or d.before>int(spec.hp) or d.before-d.after!=d.damage or d.damage>60:return false
	if not BodySkill.Motor.valid_pair(d.get("origin"),10000000) or not BodySkill.Motor.valid_pair(d.get("contact"),10000000):return false
	var xy:Array=d.target.get_slice(":",1).split("_")
	if xy.size()!=2 or not str(xy[0]).is_valid_int() or not str(xy[1]).is_valid_int():return false
	var center:=Vector2(int(xy[0]),int(xy[1]))*32.0
	var origin:=BodySkill.Motor.unpack(d.origin);var contact:=BodySkill.Motor.unpack(d.contact)
	var offset:Vector2=(contact-center).abs()
	if d.program.carrier!="part_contact":
		var proof:Variant=d.get("carrier_witness")
		var carrier=load("res://runtime/ecology/ecology_skill_carrier.gd")
		if not proof is Dictionary or proof.size()!=2 or not integral(proof.get("age")) or proof.age<1 or proof.age>Delivery.max_age(d.program) or origin.distance_to(center)<1 or origin.distance_to(center)>192.001:return false
		var heading:=origin.direction_to(center)
		var attack:Dictionary={"origin":[origin.x,origin.y,0],"program":d.program,"heading":BodySkill.Motor.pack(heading)}
		if proof.get("shape")!=carrier.current_shape(attack,int(proof.age)) or not carrier.contact_enabled(attack,heading,int(proof.age)):return false
		var f:Vector2=carrier.point(attack,heading,int(proof.age)-1)
		var t:Vector2=carrier.point(attack,heading,int(proof.age))
		var hit:float=carrier.swept_box(f,t,center,Vector2.ONE*(10.0+float(carrier.spec(proof.shape).width)))
		return hit>=0 and f.lerp(t,hit).distance_to(contact)<0.002
	if d.has("carrier_witness"):return false
	return origin.distance_to(center)<=48.001 and origin.distance_to(contact)<=48.001 and maxf(offset.x,offset.y)<=10.01
static func valid_research_receipts(actors:Dictionary,events:Array)->bool:
	var counts:Dictionary={}; var started:Dictionary={}; var first_serial:=0; var by_actor:Dictionary={}; var lane_witness:Dictionary={}
	var demonstrations:Dictionary={};var target_demonstrations:Dictionary={};var target_observations:Dictionary={};var arrivals:Dictionary={};var index:=0
	for a in actors.values():
		if a.has("skill_research"): by_actor[a.uid]=records(a)
	for a in actors.values():
		for row in a.get("inherited_recipes",[]):
			if not actors.has(row.parent):continue
			var source:Dictionary=by_actor.get(row.parent,{}).get(recipe_key(row.recipe),{})
			if source.get("hits",0)<MASTERY_HITS or int(source.get("last_serial",0))<int(row.serial):return false
	for e in events:
		index+=1
		if not e is Dictionary or not e.get("data") is Dictionary: return false
		var d:Dictionary=e.data
		if e.kind=="regional_transfer_in":arrivals[e.uid]=index
		if e.kind in ["skill_research_started","skill_research_selected","skill_equipped"]:
			var k:=recipe_key(d.get("recipe"))
			if not by_actor.get(e.uid,{}).has(k): return false
			var id:String=e.uid+"|"+k
			if e.kind in ["skill_research_started","skill_research_selected"] and d.get("origin","")!=by_actor[e.uid][k].get("origin",""): return false
			if e.kind=="skill_research_started":
				if started.has(id): return false
				started[id]=index
		if e.kind=="skill_target_observed":
			if not actors.has(e.uid) or not d.get("mentor") is String or d.mentor==e.uid or not integral(d.get("serial")) or d.serial<1 or not d.get("lesson") is String or d.lesson!=target_lesson_session(d.mentor,int(e.minute)) or not BodySkill.Motor.valid_pair(d.get("point"),10000000):return false
			var key:String=e.uid+"|"+str(int(d.serial))
			if target_observations.has(key):return false
			var prior:Dictionary=target_demonstrations.get(int(d.serial),{})
			if prior.is_empty():
				if events.size()<500 or (first_serial>0 and int(d.serial)>=first_serial):return false
			else:
				if prior.uid!=d.mentor or prior.minute!=e.minute:return false
				var at:=BodySkill.Motor.unpack(d.point)
				if at.distance_to(BodySkill.Motor.unpack(prior.data.origin))>160.001 or at.distance_to(BodySkill.Motor.unpack(prior.data.contact))>192.001:return false
			target_observations[key]=d
		if e.kind=="skill_mentored":
			var k:=recipe_key(d.get("recipe"))
			if not by_actor.get(e.uid,{}).has(k) or not by_actor.get(d.get("mentor",""),{}).has(k) or not d.get("serials") is Array or not d.get("sessions") is Array or d.serials.size()!=d.sessions.size() or d.serials.size()<MENTOR_SESSIONS: return false
			var sessions:Dictionary={}
			for i in range(d.serials.size()):
				if not integral(d.serials[i]) or d.serials[i]<1 or not d.sessions[i] is String or sessions.has(d.sessions[i]): return false
				sessions[d.sessions[i]]=true
				if first_serial>0 and d.serials[i]>=first_serial:
					if d.sessions[i].begins_with("target_lesson:"):
						var proof:Dictionary=target_observations.get(e.uid+"|"+str(int(d.serials[i])),{})
						var prior:Dictionary=target_demonstrations.get(int(d.serials[i]),{})
						if proof.is_empty() or prior.is_empty() or proof.mentor!=d.mentor or proof.lesson!=d.sessions[i] or prior.uid!=d.mentor or not same_recipe(prior.data.program,d.recipe):return false
					else:
						var prior:Dictionary=demonstrations.get(int(d.serials[i]),{})
						if prior.is_empty() or prior.uid!=d.mentor or not demonstrated_damage(prior.data,e.uid) or prior.data.session!=d.sessions[i] or not same_recipe(prior.data.program,d.recipe): return false
		if e.kind=="skill_target_contact":
			if not actors.has(e.uid) or not valid_target_receipt(actors[e.uid],d):return false
			if first_serial==0:first_serial=int(d.serial)
			var k:=recipe_key(d.program)
			if not by_actor.get(e.uid,{}).has(k):return false
			var id:String=e.uid+"|"+k
			var row:Dictionary=counts.get(id,{"trials":0,"hits":0,"last":0})
			if d.serial<=row.last:return false
			row.trials+=1;row.hits+=1;row.last=int(d.serial);counts[id]=row
			target_demonstrations[int(d.serial)]=e
			continue
		if e.kind!="battle_action": continue
		if first_serial==0: first_serial=int(d.get("serial",0))
		if d.get("rt",{}).get("branch_partial",false): continue
		if not d.has("program"): continue
		if d.has("copy_origin") or d.has("transform_origin") or d.get("native_origin",false): continue
		if demonstrated_damage(d): demonstrations[int(d.serial)]=e
		var k:=recipe_key(d.program)
		if not by_actor.get(e.uid,{}).has(k): return false
		lane_witness[int(d.serial)]={"uid":e.uid,"key":k,"contacts":lane_contacts(d.program,d)}
		var id:String=e.uid+"|"+k
		var row:Dictionary=counts.get(id,{"trials":0,"hits":0,"last":0})
		row.trials+=1
		if successful_terminal(d): row.hits+=1
		row.last=int(d.serial); counts[id]=row
	for uid in by_actor:
		for key in by_actor[uid]:
			var id:String=uid+"|"+key
			var r:Dictionary=by_actor[uid][key]; var row:Dictionary=counts.get(id,{"trials":0,"hits":0,"last":0})
			var imported:Dictionary=actors[uid].get("legacy_skill_import",{})
			var legacy:Dictionary=records(imported.get("state",{})).get(key,{})
			var old_serial:int=int(imported.get("base",0))+int(legacy.get("last_serial",0)) if legacy.get("last_serial",0)>0 else 0
			if r.trials<row.trials+int(legacy.get("trials",0)) or r.hits<row.hits+int(legacy.get("hits",0)) or r.last_serial<maxi(row.last,old_serial): return false
			if started.has(id) and int(started[id])>int(arrivals.get(uid,0)) and (r.trials!=row.trials or r.hits!=row.hits or r.last_serial!=row.last): return false
			var floor:int=int(actors[uid].get("regional_arrival",{}).get("serial",-1))
			if first_serial>0 and r.last_serial>=first_serial and r.last_serial>floor and r.last_serial!=row.last and r.last_serial!=old_serial: return false
			for lane in r.get("lane_experience",{}):
				var last:int=int(r.lane_experience[lane].last_serial)
				if first_serial>0 and last>=first_serial and last>floor:
					var observed:Dictionary=lane_witness.get(last,{})
					if observed.get("uid")!=uid or observed.get("key")!=key or not observed.get("contacts",{}).has(lane):return false
			if r.has("performance"):
				var proof:Dictionary=r.performance
				if first_serial>0 and proof.serial>=first_serial and proof.serial>floor:
					var witness:Dictionary=demonstrations.get(int(proof.serial),{})
					if witness.is_empty() or witness.uid!=uid or not same_recipe(witness.data.program,r.recipe) or witness.data.get("branch_damage",witness.data.damage)!=proof.damage or witness.data.stamina_cost!=proof.cost: return false
	return true
## Read-only quality-diversity view of the actor's retained, paid contact
## results. Measures: elemental share and normalized damage. Objective:
## actual HP removed per SP. No invented combat simulations or save ledger.
static func observed_archive(w,a:Dictionary)->Dictionary:
	var cells:Dictionary={}; var partials:Dictionary={}
	if not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a): return cells
	for e in w.events:
		if e.kind!="battle_action" or e.uid!=a.uid: continue
		var d:Dictionary=e.data
		if not d.has("program") or not valid_program(d.program) or not w.Realtime.Stamina.valid_cost(d,str(d.move)): continue
		if d.get("rt",{}).get("branch_partial",false):
			partials[int(d.serial)]=d
			continue
		if not demonstrated_damage(d): continue
		var damage:int=int(d.get("branch_damage",d.damage)); var hp:float=float(d.hp_before)
		if d.get("effect")=="branch_multi":
			var first_hp:Dictionary={}; var complete:=true
			for row in d.rt.branch_rows:
				if row.amount<=0: continue
				var part:Dictionary=partials.get(int(row.serial),{})
				if part.is_empty() or part.target!=row.target or part.damage!=row.amount or part.session!=d.session or part.rt.attack!=d.rt.attack:
					complete=false; break
				if not first_hp.has(row.target): first_hp[row.target]=part.hp_before
			if not complete: continue
			hp=0.0
			for value in first_hp.values(): hp+=float(value)
		elif d.get("rt",{}).get("reason")!="contact": continue
		if hp<=0 or damage<=0: continue
		var fraction:=clampf(float(damage)/hp,0.0,1.0)
		var share:=100-int(d.program.mix.get("NORMAL",0))
		Grid.add_single(cells,{"recipe":compile_contact(d.program),"serial":int(d.serial),"session":d.session},float(damage)*60.0/float(d.stamina_cost),[share,fraction],[4,4],[0,0],[100,1])
	return cells
## Research selection is a bounded, deterministic mutation of known
## techniques. Only actual sparring can grant mastery. The old combat
## invitation/venue/needs gates remain the authority.
## Bounded structural mutation, seeded by completed real cast evidence.
## Only known components may enter the candidate pool. No mastery is copied.
static func observed_contact_age(w,a:Dictionary,parent:Dictionary,bi:int)->int:
	var latest:=0; var key:=recipe_key(parent)
	for e in w.events:
		if e.kind!="battle_action" or e.uid!=a.uid: continue
		var d:Dictionary=e.data
		if not d.has("program") or recipe_key(d.program)!=key or d.get("effect") not in ["damage","speed","status","heal","defense"]: continue
		var c:=Branch.contact(d.get("rt",{}))
		if c.is_empty() or int(c.get("branch",0))!=bi: continue
		latest=int(c.get("age",0))
	return clampi(latest,2,40)
## Mutate only actual known techniques; the normal research journal owns
## trial selection, mastery and equipment. No native move is synthesized.
static func support_mutations(w,a:Dictionary,parent:Dictionary)->Array:
	var out:Array=[]
	if not payload_allowed(str(parent.get("base",""))) or not knows(w,a,parent): return out
	for i in range(Delivery.children(parent).size()):
		var rows:=Payload.rows_for(parent,i)
		if rows.is_empty(): rows=[{"kind":"damage","share":100}]
		var damage:=Payload.row_for(rows,"damage")
		if damage.get("share",0)<20: continue
		for kind in ["fortify","heal"]:
			if not Payload.row_for(rows,kind).is_empty(): continue
			var technique:String=Capability.BOOST if kind=="fortify" else Capability.HEAL
			if technique not in Capability.available_bases(a,w): continue
			var v:=parent.duplicate(true); var next:=rows.duplicate(true)
			var share:=mini(50,int(damage.share)-5)
			for row in next:
				if row.kind=="damage": row.share-=share; break
			next.append({"kind":kind,"technique":technique,"share":share})
			if v.has("split"):
				if not v.has("payload"): v.payload=[{"kind":"damage","share":100}]
				v.split[i].payload=next
			else: v.payload=next
			var normalized:=compile(v)
			if not normalized.is_empty() and knows(w,a,normalized): out.append(normalized)
	return out
## Topology mutations are bounded geometric candidates evaluated by the
## same contact engine, not predetermined successes or learned presets.
static func topology_mutations(w,a:Dictionary,parent:Dictionary)->Array:
	var out:Array=[]
	if not ranged(str(parent.get("base",""))) or not parent.has("split") or Delivery.active(parent) or not knows(w,a,parent): return out
	# Preserve the old mastery progression. New topology is a further
	# research candidate, not a replacement for an already validated skill.
	if not parent.get("coalesce",false) and not parent.has("topology") and not parent.has("fork_after") and not parent.has("merge_after"):
		var v:=parent.duplicate(true)
		var earliest:=60
		for i in range(parent.split.size()): earliest=mini(earliest,observed_contact_age(w,a,parent,i))
		v.fork_after=clampi(earliest-2,1,4); v.multi=true
		if not has_payload(v): v.payload=[{"kind":"damage","share":100}]
		out.append(v)
	elif parent.has("fork_after") and not parent.has("merge_after") and parent.split.size()==2 and parent.has("payload") and not parent.split.any(func(c):return c.has("payload")):
		var v:=parent.duplicate(true)
		v.erase("vm")
		v.fork_after=mini(3,int(parent.fork_after)); v.merge_after=int(v.fork_after)+8
		v.split=[]
		for sign in [-1,1]:
			v.split.append({"angle":sign*45,"share":50,"vm":[{"op":"velocity","percent":25},{"op":"wait","ticks":4},{"op":"turn","degrees":-sign*90},{"op":"wait","ticks":4},{"op":"turn","degrees":sign*45},{"op":"velocity","percent":100}]})
		out.append(v)
		var tree:=parent.duplicate(true); tree.erase("vm"); tree.split=[]
		for j in range(4):
			var root_angle:=-15 if j<2 else 15
			var child_angle:int=[-15,5,-5,15][j]
			tree.split.append({"angle":root_angle+child_angle,"share":25,"path":[{"at":tree.fork_after,"angle":root_angle},{"at":int(tree.fork_after)+2,"angle":child_angle}],"vm":[{"op":"track","rate":10}]})
		out.append(tree)
	if not parent.get("coalesce",false):
		var dynamic:=parent.duplicate(true)
		dynamic.coalesce=true; dynamic.multi=true
		dynamic.erase("fork_after"); dynamic.erase("merge_after"); dynamic.erase("topology")
		if not has_payload(dynamic): dynamic.payload=[{"kind":"damage","share":100}]
		for i in range(dynamic.split.size()):
			var child:Dictionary=dynamic.split[i]; child.erase("path")
			var code:Array=[]
			var angle:=int(Delivery.initial_angle(parent,i))
			if angle!=0:
				code.append({"op":"wait","ticks":1})
				code.append({"op":"turn","degrees":angle})
			code.append_array(Delivery.code(parent,i))
			if not code.is_empty(): child.vm=code
		out.append(dynamic)
	elif not parent.get("couple",false):
		var coupled:=parent.duplicate(true)
		coupled.couple=true; out.append(coupled)
	var normalized:Array=[]
	for v in out:
		var p:=compile(v)
		if not p.is_empty() and knows(w,a,p): normalized.append(p)
	return normalized
static func structural_candidates(w,a:Dictionary,parent:Dictionary)->Array:
	var out:Array=[]
	if not ranged(str(parent.get("base",""))) or not knows(w,a,parent): return out
	var list:=Delivery.children(parent)
	for i in range(list.size()):
		var v:=parent.duplicate(true)
		if not has_payload(v):
			v.payload=[{"kind":"damage","share":100}]
		var child:Dictionary=v.split[i] if v.has("split") else v
		var policy:=Delivery.policy(parent,i)
		var age:=observed_contact_age(w,a,parent,i)
		if policy.is_empty():
			# First extend real contact into repeated effects on the same
			# body; later test anchoring near the observed contact point.
			child.delivery={"mode":"attach","interval":8,"count":2}
			v.multi=true; out.append(v.duplicate(true))
			child.delivery={"mode":"sequence","steps":[{"op":"contact"},{"op":"pierce"},{"op":"attach","interval":6}]}
			out.append(v.duplicate(true))
			child.vm=[{"op":"wait","ticks":age-1},{"op":"anchor"}]
			child.delivery={"mode":"pulse","start":age,"interval":8,"count":2}
			out.append(v.duplicate(true))
			if not v.has("split"):
				child.delivery.detach=true; child.delivery.interval=64
				out.append(v.duplicate(true))
		elif policy.get("mode")=="attach" and int(policy.count)<4:
			child.delivery=policy.duplicate(true); child.delivery.count=int(policy.count)+1
			out.append(v.duplicate(true))
		elif policy.get("mode")=="pulse":
			child.delivery=policy.duplicate(true); child.delivery.interval=mini(60,int(policy.interval)+4)
			out.append(v.duplicate(true))
			if not v.has("split") and not policy.get("detach",false):
				child.delivery.detach=true; child.delivery.interval=40
				out.append(v.duplicate(true))
		if out.size()>=12: break
	var normalized:Array=[]
	for v in out:
		var p:=compile(v)
		if not p.is_empty() and knows(w,a,p) and not Delivery.spread(p): normalized.append(p)
	return normalized
const GrammarResearch=preload("res://runtime/ecology/ecology_skill_grammar_research.gd")
const GoalSearch=preload("res://runtime/ecology/ecology_skill_goal_search.gd")
static func next_candidate(w,a:Dictionary)->Dictionary:
	return candidate_selection(w,a).get("recipe",{})
## Evidence-directed hypotheses use existing geometry, perception and
## research authorities; exposure never grants a new innate energy or organ.
static func adaptive_candidate(w,a:Dictionary,all:Dictionary)->Dictionary:
	if a.get("species_id","")=="HUMAN" or a.has("body_shape"):return {}
	var close_hits:=0;var ranged_hits:=0
	for e in w.recent_events("hit"):
		if e.uid!=a.uid or w.minute-int(e.minute)>2880 or not e.data.has("rt") or int(e.data.get("amount",0))<=0:continue
		if ranged(str(e.data.get("move",""))):ranged_hits+=1
		else:close_hits+=1
	if close_hits+ranged_hits>=2 and Capability.MORPH in Capability.available_bases(a,w):
		var types:=energy_types(w,a)
		for t in types:
			if not Energy.mastered(w,a,t):continue
			var geometry:Dictionary={"factor":100,"duration":10,"axes":[70,70,100] if ranged_hits>=close_hits else [100,100,70]}
			var p:=compile({"carrier":"self_morph","mix":{t:100},"morph":geometry})
			if not p.is_empty() and knows(w,a,p) and not all.has(recipe_key(p)):return p
	# A demonstrated sensory payload can be tested against alternative
	# reception channels without inventing a second combat program.
	for r in all.values():
		var p:Dictionary=r.recipe
		if not ranged(str(p.get("base",""))) or int(r.get("hits",0))<1:continue
		if not p.get("payload",[]).any(func(row):return row.kind=="perception"):continue
		for mode in Operations.OBSERVATION_TRIGGERS:
			if mode=="marked":continue
			var sensory_rows:Array=p.payload.filter(func(row):return row.kind=="perception" and not row.has("when"))
			if sensory_rows.is_empty():continue
			var total:=0
			for row in sensory_rows:total+=int(row.share)
			if total!=100:continue
			var v:=compile({"base":p.base,"carrier":p.carrier,"mix":p.mix,"payload":sensory_rows,"observe":mode})
			if not v.is_empty() and knows(w,a,v) and not all.has(recipe_key(v)):return v
	return {}
## Accepted practice must not stall simply because an individual has never
## learned a named move. Do not replace a player's fixed chain, an active
## experiment, or a usable native recipe. Only seed a genuine new draft.
static func prepare_innate_trial(w,a:Dictionary,venue:Dictionary={})->bool:
	if not Capability.ready(a) or a.has("skill_chain") or a.has("skill_research"): return true
	for slot in a.moves:
		var p:=native_recipe(w,str(slot.id))
		if not p.is_empty() and knows(w,a,p) and venue_permits(venue,p.base): return true
	var p:=next_candidate(w,a)
	if not p.is_empty() and Capability.internal(p.base) and knows(w,a,p) and venue_permits(venue,p.base) and composite_venue_permits(venue,p) and not recovery(p.base):
		return configure(w,a,Capability.invention(p),"grammar")
	for seed in Capability.candidates(a,w):
		if recovery(seed.base) or not venue_permits(venue,seed.base): continue
		if configure(w,a,Capability.invention(seed),"grammar"): return true
	return false
static func candidate_selection(w,a:Dictionary)->Dictionary:
	var all:=records(a)
	var elites:=observed_archive(w,a)
	# New researchers and exhausted unsuccessful experiments explore
	# the grammar directly; established mastered progression remains.
	var current:Dictionary=a.get("skill_research",{})
	if not library_room(all): return {}
	var adaptive:=adaptive_candidate(w,a,all)
	if not adaptive.is_empty():return {"recipe":adaptive,"method":"grammar"}
	# A newly understood compatible energy is a useful first experiment,
	# before the general optimizer returns to older familiar elements.
	var pending:Array=Energy.elements(w,a).filter(func(t):return not Energy.mastered(w,a,t))
	if not pending.is_empty():
		for seed in Capability.candidates(a,w):
			if seed.mix.size()==1 and seed.mix.keys()[0] in pending and not recovery(seed.base) and not all.has(recipe_key(seed)) and knows(w,a,seed):return {"recipe":seed,"method":"grammar"}
	# A mastered anatomical action can be intensified or braced using the
	# same grammar. Do not let a weak actor repeatedly propose an impossible
	# experiment; real trials still own all mastery.
	if int(current.get("hits",0))>=MASTERY_HITS:
		var root:Dictionary=current.recipe
		if Stamina.brace_allowed(root):
			var trials:Array=[]
			var amplified:=root.duplicate(true);amplified.output=Stamina.output_percent(root)+25;trials.append(amplified)
			var braced:=root.duplicate(true);braced.brace=int(root.get("brace",0))+10;trials.append(braced)
			for raw in trials:
				var next:=compile(raw)
				if not next.is_empty() and not all.has(recipe_key(next)) and knows(w,a,next) and stage_ready(w,a,next):return {"recipe":next,"method":"grammar"}
	var goal:=GoalSearch.propose(w,a,w.Realtime.Program,all)
	if not goal.is_empty(): return {"recipe":goal.recipe,"method":"grammar"}
	if current.is_empty() or current.get("origin","")=="grammar" or (current.trials>=12 and current.hits<MASTERY_HITS) or current.get("recipe",{}).get("couple",false):
		var generated:=GrammarResearch.propose(w,a,w.Realtime.Program,all,elites)
		if not generated.is_empty(): return {"recipe":generated,"method":"grammar"}
	var options:=candidates(w,a)
	var elite:Dictionary={}; var score:float=-1.0
	for row in elites.values():
		if float(row.objective)>score:
			elite=row.solution.recipe; score=float(row.objective)
	if not elite.is_empty() and knows(w,a,elite):
		var keys:Array=elite.mix.keys()
		for source in keys:
			for dest in keys:
				if source==dest or elite.mix[source]<10: continue
				var variant:=elite.duplicate(true); variant.mix[source]-=5; variant.mix[dest]+=5
				var normalized:=compile(variant)
				if not normalized.is_empty(): options.push_front(normalized)
	if a.has("skill_research") and a.skill_research.hits>=MASTERY_HITS and melee(str(a.skill_research.recipe.base)):
		var parent:Dictionary=a.skill_research.recipe
		if parent.get("carrier")=="part_contact" and Capability.part_for(parent.base)!="" and not parent.has("vm"):
			var shaped:=parent.duplicate(true)
			if not shaped.has("formation"):shaped.formation={"compression":50,"spin":900}
			elif not shaped.formation.has("release"):shaped.formation.release=8
			else:shaped.formation.spin=clampi(int(shaped.formation.spin)+100,0,1800)
			options.push_front(shaped)
	if a.has("skill_research") and a.skill_research.hits>=MASTERY_HITS and ranged(str(a.skill_research.recipe.base)):
		var parent:Dictionary=a.skill_research.recipe
		if Stamina.output_allowed(parent):
			for amount in [int(parent.get("output",100))-100,int(parent.get("output",100))+100]:
				if amount<100 or amount>600:continue
				var scaled:=parent.duplicate(true)
				if amount==100:scaled.erase("output")
				else:scaled.output=amount
				options.push_front(scaled)
		if not parent.has("split"):
			var child:=parent.duplicate(true); child.split=[{"angle":-15,"share":50},{"angle":15,"share":50}]
			options.push_front(child)
		if not parent.has("delay"):
			var delayed:=parent.duplicate(true); delayed.delay=12; options.push_front(delayed)
		if not parent.has("condition"):
			var conditional:=parent.duplicate(true); conditional.condition="near"; options.push_front(conditional)
	if a.has("skill_research") and a.skill_research.hits>=MASTERY_HITS:
		var structural:=support_mutations(w,a,a.skill_research.recipe)
		structural.append_array(topology_mutations(w,a,a.skill_research.recipe))
		structural.append_array(structural_candidates(w,a,a.skill_research.recipe))
		structural.append_array(options); options=structural
	for raw in options:
		var p:=compile(raw); var key:=recipe_key(p)
		if not p.is_empty() and key!="" and not all.has(key) and knows(w,a,p) and stage_ready(w,a,p): return {"recipe":p,"method":""}
	return {}
static func composite_ready(a:Dictionary)->bool:
	# Compose once per newly earned grammar technique, not forever after two.
	var mastered:=records(a).values().filter(func(r):return r.get("origin","")=="grammar" and r.equipped and int(r.hits)>=MASTERY_HITS)
	return not a.has("skill_chain") and mastered.size()>=2 and mastered.any(func(r):return int(r.last_serial)>int(a.get("skill_composed_serial",0)))
static func chain_exercised(w,a:Dictionary)->bool:
	if not a.get("skill_chain_autonomous",false): return false
	var since:int=a.get("skill_chain_since",0)
	if int(a.get("skill_chain_progress",{}).get("serial",0))>since and chain_next(a.skill_chain,a.skill_chain_progress.path).is_empty(): return true
	var count:=0; var stamp:=chain_signature(a.skill_chain)
	for e in w.events:
		if e.uid==a.uid and e.kind=="battle_action" and e.data.get("chain",{}).get("plan")==stamp and e.data.chain.since==since and int(e.data.serial)>since: count+=1
	return count>=6
## Compare legal new hypotheses using the native damage equation at
## expected rather than random roll. The estimate is only a selection
## criterion: it cannot award a hit, spend stamina or change mastery.
static func efficiency_estimate(w,a:Dictionary,b:Dictionary,p:Dictionary)->float:
	if p.is_empty() or p.get("carrier")=="compound" or p.has("split") or p.has("delivery") or p.has("condition") or p.has("vm"): return -1.0
	var move:Dictionary=Capability.damage_record(p) if Capability.internal(str(p.base)) else w.individual.catalog.get_record("moves",p.base)
	if int(move.get("base_damage",0))<=0 or not (ranged(p.base) or melee(p.base) or p.base=="TACKLE" or p.base=="QUICKATTACK"): return -1.0
	var damage_share:=100
	if p.has("payload"):
		damage_share=0
		for row in p.payload:
			if row.kind=="damage" and not row.has("when"): damage_share+=int(row.share)
	if damage_share==0: return -1.0
	var special:bool=int(move.category)==1
	var attack:float=w.Realtime.effective_stat(w,a,"SPECIAL_ATTACK" if special else "ATTACK")
	var defense:float=w.Realtime.effective_stat(w,b,"SPECIAL_DEFENSE" if special else "DEFENSE")
	var mult:=weighted_multiplier(w,a,b,p)*Energy.factor(w,a,p)*float(Stamina.output_percent(p))/100.0*Formation.power_factor(p)
	if mult<=0: return 0.0
	var base:=floorf(floorf((floorf(2.0*float(a.level)/5.0)+2.0)*float(move.base_damage)*attack/maxf(1.0,defense))/50.0)+2.0
	return maxf(1.0,floorf(base*mult*0.925))*float(damage_share)/100.0*60.0/float(Energy.battle_cost(w,a,p))
static func efficiency_candidate(w,a:Dictionary,b:Dictionary)->Dictionary:
	if b.is_empty() or w.Defense.concealed(w,b) or w.Motor.point3(w,a).distance_to(w.Motor.point3(w,b))>192.0 or not w.Habitat.sight_clear(w,w.Motor.point3(w,a)+Vector3(0,0,8),w.Motor.point3(w,b)+Vector3(0,0,8)): return {}
	var all:=records(a); var archive:=observed_archive(w,a)
	var threshold:=-1.0
	for record in all.values():
		if record.has("performance"):
			threshold=maxf(threshold,60.0*float(record.performance.damage)/float(record.performance.cost))
	for e in archive.values():
		var parent:Dictionary=e.solution.recipe
		if not all.has(recipe_key(parent)): continue
		threshold=maxf(threshold,float(e.objective))
	if threshold<0: return {}
	var best:Dictionary={}; var score:=threshold
	for raw in candidates(w,a):
		var p:=compile(raw)
		if p.is_empty() or all.has(recipe_key(p)) or not knows(w,a,p) or (p.base=="TACKLE" and p.mix.size()<2): continue
		var value:=efficiency_estimate(w,a,b,p)
		if value>score+0.000001: best=p; score=value
	return best
static func prepare_autonomous(w,a:Dictionary,partner:Dictionary={})->bool:
	var before:=recipe_key(a.get("skill_research",{}).get("recipe",{}))
	if not prepare_autonomous_impl(w,a,partner):return false
	var r:Dictionary=a.get("skill_research",{});var after:=recipe_key(r.get("recipe",{}))
	if after!="" and after!=before and int(r.get("trials",-1))==0 and r.get("origin","")=="grammar":
		w.Relations.remember(a,{"kind":"life_research_plan","minute":w.minute,"data":{"recipe":after}})
		w.event("partner_research_proposed",a.uid,{"recipe":r.recipe})
	return true
static func prepare_autonomous_impl(w,a:Dictionary,partner:Dictionary={})->bool:
	if not w.realtime_combat_enabled or not w.Combat.eligible(w,a,not partner.is_empty()) or a.energy<70 or a.hunger>=35 or a.thirst>=40 or w.Realtime.Traits.curiosity(a)<58: return false
	# A retired human supernatural recipe must not stall the common research loop.
	if a.get("species_id","")=="HUMAN" and not Human.physical_recipe(a.get("skill_research",{}).get("recipe",{})) and a.has("skill_research"):
		for p in candidates(w,a):
			if knows(w,a,p) and configure(w,a,p):return true
		return false
	if a.has("skill_research"):
		var r:Dictionary=a.skill_research
		if r.hits<MASTERY_HITS and r.trials<12: return false
		if r.hits>=MASTERY_HITS and not r.equipped:
			return equip(w,a,true) if Energy.can_equip(w,a,r.recipe) else false
		# Avoid abandoning a mastered technique before a genuine later
		# opportunity. The existing spar cooldown is already checked.
	if a.has("skill_chain") and (a.get("species_id","")!="HUMAN" or chain_leaves(a.skill_chain).all(func(p):return Human.physical_recipe(p))):
		if not chain_exercised(w,a): return false
		var next:=candidate_selection(w,a)
		if next.is_empty(): return false
		if not configure(w,a,next.recipe,next.method): return false
		clear_chain(a)
		return true
	var inherited:=inherited_candidate(w,a)
	if not inherited.is_empty() and configure(w,a,inherited):return true
	if learn_from_mentor(w,a): return true
	if composite_ready(a):
		var plan:=GrammarResearch.design_chain(w,a,w.Realtime.Program,hash(str(a.personal_id)+":composite"))
		if not plan.is_empty() and configure_chain(w,a,plan,true):
			a.skill_composed_serial=int(w.totals.get("battle_serial",0))
			return true
	# Establish a measurable, affordable baseline before proposing a complex
	# first experiment. This is the same existing innate grammar and energy
	# legality, not a fixed species or move-specific research path.
	if records(a).is_empty() and not partner.is_empty():
		var baseline:Dictionary={};var merit:float=-INF
		for seed in Capability.candidates(a,w):
			var candidate:=compile(seed)
			if candidate.is_empty() or candidate.has("delivery") or candidate.has("vm") or not knows(w,a,candidate) or not stage_ready(w,a,candidate):continue
			var damage:=decision_damage(w,a,partner,candidate)
			if damage<=0:continue
			var value:=damage/maxf(1.0,float(Energy.battle_cost(w,a,candidate)))
			if value>merit:merit=value;baseline=candidate
		if not baseline.is_empty() and configure(w,a,baseline,"grammar"):return true
	if not partner.is_empty():
		var specific:=Wisdom.repair(w,a,partner,w.Realtime.Program,records(a),true)
		if not specific.is_empty() and configure(w,a,specific,"grammar"):return true
		# Preserve the existing physically verified goal search for reach failures.
		var verified:=GoalSearch.propose(w,a,w.Realtime.Program,records(a))
		if not verified.is_empty() and configure(w,a,verified.recipe,"grammar"):return true
		var repaired:=Wisdom.repair(w,a,partner,w.Realtime.Program,records(a))
		if not repaired.is_empty() and configure(w,a,repaired,"grammar"):return true
		var optimized:=efficiency_candidate(w,a,partner)
		if not optimized.is_empty() and configure(w,a,optimized,"grammar"): return true
	var candidate:=candidate_selection(w,a)
	return not candidate.is_empty() and configure(w,a,candidate.recipe,candidate.method)
static func wants_research(w,a:Dictionary)->bool:
	# Contentment is not the absence of curiosity. Still require actual
	# available knowledge, free time and a non-saturated exercise preference.
	var live_chain:bool=a.has("skill_chain") and (a.get("species_id","")!="HUMAN" or chain_leaves(a.get("skill_chain",{})).all(func(p):return Human.physical_recipe(p)))
	if not w.realtime_combat_enabled or (live_chain and not chain_exercised(w,a)) or w.Realtime.Traits.curiosity(a)<58 or float(a.activity_saturation.exercise)>=55.0: return false
	if composite_ready(a): return true
	var r:Dictionary=a.get("skill_research",{})
	if a.get("species_id","")=="HUMAN" and not r.is_empty() and not Human.physical_recipe(r.recipe):return candidates(w,a).any(func(p):return knows(w,a,p))
	if not r.is_empty() and r.hits<MASTERY_HITS and r.trials<12: return knows(w,a,r.recipe)
	if not r.is_empty() and r.hits>=MASTERY_HITS and not r.equipped: return knows(w,a,r.recipe)
	return not inherited_candidate(w,a).is_empty() or not mentor_offer(w,a).is_empty() or not next_candidate(w,a).is_empty()
## Mentoring inferred from actual paid demonstrations experienced by
## the student. Native learnset/tutor compatibility
## are required for a new base move. Mastery is never copied.
const MENTOR_SESSIONS:=2
static func can_learn_base(w,a:Dictionary,move:String)->bool:
	if Capability.internal(move): return move in Capability.available_bases(a,w)
	if a.moves.any(func(m):return m.id==move): return true
	if not w.individual.catalog.has_record("moves",move): return false
	var species:Dictionary=w.individual.species(a)
	if move in species.get("tutor_moves",[]): return true
	return species.get("moves",[]).any(func(m):return m[1]==move and int(m[0])<=int(a.level))
## A local prospective teacher is only a scheduling preference. It
## grants no recipe or mastery until actual paid demonstrations exist.
static func mentor_compatible(w,a:Dictionary,p:Dictionary)->bool:
	if a.get("species_id","")=="HUMAN" and not Human.physical_recipe(p):return false
	if p.is_empty() or records(a).has(recipe_key(p)) or not can_learn_base(w,a,p.base):return false
	if Capability.internal(p.base):return knows(w,a,p)
	var known:Dictionary={}
	for t in Energy.elements(w,a):known[t]=true
	var move:Dictionary=w.individual.catalog.get_record("moves",p.base)
	if Energy.blocked(w,a,str(move.get("type",""))):return false
	known[str(move.get("type",""))]=true
	return p.mix.keys().all(func(t):return known.has(t) or t=="NORMAL" and p.base=="TACKLE")
static func mentor_rank(w,a:Dictionary,b:Dictionary)->int:
	if b.uid in a.parents or a.get("family_guardian","")==b.uid:return 2
	var id:String=w.Tribes.group_of(w,a.uid)
	return 1 if id!="" and id==w.Tribes.group_of(w,b.uid) else 0
static func mentor_prospect(w,a:Dictionary,b:Dictionary)->bool:
	if a.uid==b.uid or int(a.relationships.get(b.uid,{}).get("trust",0))<45:return false
	var r:Dictionary=b.get("skill_research",{})
	return r.get("equipped",false) and int(r.get("hits",0))>=MASTERY_HITS and not b.has("skill_chain") and mentor_compatible(w,a,r.recipe)
# Observation is earned at contact time, not inferred from current proximity.
# The original journal is the only proof; a new recipe still needs practice.
static func target_lesson_session(teacher:String,minute:int)->String:
	return "target_lesson:"+teacher+":"+str(minute)
static func mentor_near(w,a:Dictionary,b:Dictionary)->bool:
	return not b.is_empty() and b.alive and b.hp>0 and not b.get("is_egg",false) and w.visible_body(a) and w.visible_body(b) and not b.has("underground") and w.distance(w.pos(a.cell),w.pos(b.cell))<=5 and int(a.relationships.get(b.uid,{}).get("trust",0))>=45 and w.Realtime.Traits.willing(a,b,"social") and w.Realtime.Traits.willing(b,a,"social")
static func observe_target(w,b:Dictionary,receipt:Dictionary)->void:
	var session:=target_lesson_session(b.uid,w.minute)
	var seen:Dictionary={}
	for e in w.recent_events("skill_target_observed"):
		if e.data.get("lesson","")==session:seen[e.uid]=true
	var origin:=BodySkill.Motor.unpack(receipt.origin)
	var contact:=BodySkill.Motor.unpack(receipt.contact)
	var count:=0
	for uid in b.relationships:
		if count>=4:break
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or a.uid==b.uid or seen.has(uid) or not a.alive or a.hp<=0 or a.is_egg or a.has("containment") or not mentor_near(w,a,b) or not w.Combat.eligible(w,a) or not mentor_compatible(w,a,receipt.program):continue
		var pos:Vector3=w.Motor.point3(w,a)
		var at:=Vector2(pos.x,pos.y)
		if at.distance_to(origin)>160 or at.distance_to(contact)>192:continue
		if not w.Habitat.sight_clear(w,pos+Vector3(0,0,12),Vector3(contact.x,contact.y,12)):continue
		w.Profiles.Size.pay_energy(a,maxf(0.0,a.energy-0.5))
		w.event("skill_target_observed",uid,{"mentor":b.uid,"serial":receipt.serial,"lesson":session,"point":w.Motor.pack(at)})
		count+=1
static func mentor_offer(w,a:Dictionary)->Dictionary:
	if not w.Combat.eligible(w,a): return {}
	var observed:Dictionary={}; var existing:=records(a)
	for e in w.recent_events("battle_action"):
		if e.uid==a.uid: continue
		var d:Dictionary=e.data
		if not demonstrated_damage(d,a.uid) or not valid_program(d.get("program")) or not w.Realtime.Stamina.valid_cost(d,str(d.move)): continue
		var mentor:Dictionary=w.animals.get(e.uid,{})
		if mentor.is_empty() or not mentor.alive or mentor.hp<=0 or w.distance(w.pos(a.cell),w.pos(mentor.cell))>5 or not w.Realtime.Traits.willing(a,mentor,"social") or not w.Realtime.Traits.willing(mentor,a,"social"): continue
		if int(a.relationships.get(e.uid,{}).get("trust",0))<45: continue
		var key:=recipe_key(d.program)
		if existing.has(key) or not records(mentor).has(key) or int(records(mentor)[key].hits)<MASTERY_HITS or not can_learn_base(w,a,d.program.base): continue
		var id:String=e.uid+"|"+key
		var item:Dictionary=observed.get(id,{"mentor":e.uid,"recipe":compile_contact(d.program),"sessions":{},"serials":[]})
		if not item.sessions.has(d.session):
			item.sessions[d.session]=true; item.serials.append(int(d.serial))
		observed[id]=item
	var contacts:Dictionary={}
	for e in w.recent_events("skill_target_contact"):contacts[int(e.data.serial)]=e
	for e in w.recent_events("skill_target_observed"):
		if e.uid!=a.uid:continue
		var d:Dictionary=e.data
		var prior:Dictionary=contacts.get(int(d.serial),{})
		if prior.is_empty() or prior.uid!=d.mentor or prior.minute!=e.minute or d.lesson!=target_lesson_session(d.mentor,e.minute):continue
		var mentor:Dictionary=w.animals.get(d.mentor,{})
		if not mentor_near(w,a,mentor):continue
		var p:Dictionary=prior.data.program
		var key:=recipe_key(p)
		if not mentor_compatible(w,a,p) or int(records(mentor).get(key,{}).get("hits",0))<MASTERY_HITS:continue
		var id:String=d.mentor+"|"+key
		var item:Dictionary=observed.get(id,{"mentor":d.mentor,"recipe":compile_contact(p),"sessions":{},"serials":[]})
		if not item.sessions.has(d.lesson):
			item.sessions[d.lesson]=true;item.serials.append(int(d.serial))
		observed[id]=item
	var best:Dictionary={};var rank:=-1
	for item in observed.values():
		if item.sessions.size()<MENTOR_SESSIONS or not mentor_compatible(w,a,item.recipe):continue
		var score:=mentor_rank(w,a,w.animals[item.mentor])
		if score>rank or score==rank and (best.is_empty() or item.sessions.size()>best.sessions.size()):best=item;rank=score
	return best
static func learn_from_mentor(w,a:Dictionary)->bool:
	var offer:=mentor_offer(w,a)
	if offer.is_empty() or not library_room(records(a)): return false
	var old:Array=a.moves.duplicate(true)
	if not Capability.internal(offer.recipe.base) and not a.moves.any(func(m):return m.id==offer.recipe.base):
		var unit=w.individual.unit(a)
		if not unit.learn_move(offer.recipe.base): return false
	if not configure(w,a,offer.recipe):
		a.moves=old; return false
	w.event("skill_mentored",a.uid,{"mentor":offer.mentor,"recipe":offer.recipe,"serials":offer.serials.duplicate(),"sessions":offer.sessions.keys()})
	return true
