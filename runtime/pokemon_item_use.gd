class_name NextGenPokemonItemUse
extends RefCounted
## One declarative effect program for admission and execution. Inventory,
## body transitions and battle admission remain with their existing owners.
const ALL_STATUS := ["SLEEP","POISON","TOXIC","BURN","PARALYSIS","FROZEN"]
const PROGRAM_PATH="res://runtime/ecology/data/item_effect_programs.json"
const FRUIT_PATH="res://runtime/ecology/data/legacy_apriplum.json"
static var source:Variant=JSON.parse_string(FileAccess.get_file_as_string(PROGRAM_PATH))
static var held_rules:Dictionary=source.get("held",{}) if source is Dictionary and source.get("schema")==1 else {}
static var programs:Dictionary=load_programs()
static func load_programs()->Dictionary:
	var data:Variant=source
	if not data is Dictionary or data.get("schema")!=1 or not data.get("rules") is Dictionary:return {}
	var rules:Dictionary=data.rules
	# Source crop rules are authoritative for healing and seed byproducts.
	var crops:Variant=JSON.parse_string(FileAccess.get_file_as_string(FRUIT_PATH))
	if crops is Dictionary:
		for id in crops.get("fruits",{}):
			var r:Dictionary=crops.fruits[id]
			var ops:Array=[{"op":"heal","amount":r.hp}]
			if r.cure:ops.append({"op":"cure","statuses":ALL_STATUS})
			rules[id]={"ops":[],"ecology_ops":ops,"ecology_only":true,"outputs":{str(r.seed):1}}
	return rules

static func result(ok:bool,reason:String,extra:Dictionary={}) -> Dictionary:
	return {"ok":ok,"reason":reason}.merged(extra,true)

static func program(id:String,ecology:bool=false)->Dictionary:
	var raw:Variant=programs.get(id,{})
	if not raw is Dictionary or raw.is_empty() or not ecology and raw.get("ecology_only",false):return {}
	var rule:Dictionary=raw
	var ops:Variant=rule.get("ecology_ops",rule.get("ops",[])) if ecology else rule.get("ops",[])
	if not ops is Array or ops.is_empty() or not ops.all(valid_step) or ecology and ops.any(func(op):return op.op in ["form","pp","pp_capacity"]):return {}
	return {"ops":ops,"conditions":rule.get("conditions",[]),"denied":rule.get("denied","condition_not_met"),"mode":rule.get("ecology_mode","use") if ecology else "use","outputs":rule.get("outputs",{}),"profile_override":ecology and (rule.get("ecology_only",false) or rule.has("ecology_mode"))}

static func held_rule(id:String)->Dictionary:return held_rules.get(id,{})
static func effect_step(id:String,kind:String)->Dictionary:
	for step in programs.get(id,{}).get("ops",[]):
		if step.op==kind:return step
	return {}
static func heal_amount(op:Dictionary,cap:int)->int:
	if op.is_empty():return 0
	return maxi(1,floori(cap*float(op.fraction))) if op.has("fraction") else int(op.amount)
static func requires_rng(rule:Dictionary)->bool:
	return rule.get("ops",[]).any(func(op):return op.get("randomize",false))

static func conditions_met(p:NextGenPokemonIndividual,conditions:Variant)->bool:
	if not conditions is Array:return false
	for c in conditions:
		if not c is Dictionary or not c.get("field") is String or not p.state.has(c.field) or not c.keys().all(func(k):return k in ["field","min","in","not_in"]) or c.size()<2:return false
		var value:Variant=p.state[c.field]
		if c.has("min") and (not number(value) or not number(c.min) or value<c.min):return false
		if c.has("not_in") and (not c.not_in is Array or value in c.not_in):return false
		if c.has("in") and (not c.in is Array or value not in c.in):return false
	return true

static func number(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v))
# Config programs are intentionally bounded. A malformed step must not
# reach any effect (including an earlier valid step of the same program).
static func valid_step(step:Variant)->bool:
	if not step is Dictionary or not step.get("op") is String:return false
	if step.has("after_change") and not step.after_change is bool:return false
	match step.op:
		"heal":
			if step.has("amount")==step.has("fraction"):return false
			return number(step.get("amount")) and step.amount>0 if step.has("amount") else number(step.get("fraction")) and step.fraction>0 and step.fraction<=1
		"cure":return step.get("statuses") is Array and not step.statuses.is_empty() and step.statuses.all(func(v):return v in ALL_STATUS)
		"revive":return step.get("full") is bool
		"stamina","pp","pp_capacity":return number(step.get("amount")) and step.amount>0
		"iv","ev":
			if step.get("randomize",false):return step.op=="iv" and not step.has("amount")
			return step.get("stat") in NextGenPokemonIndividual.STATS and number(step.get("amount")) and step.amount!=0
		"happiness":return step.get("curve") in ["vitamin","wing","machine","levelup","evberry","powder","energyroot","revivalherb"] if step.has("curve") else number(step.get("amount"))
		"contest":return step.get("stat") in ["cool","beauty","cute","smart","tough","sheen"] and number(step.get("amount"))
		"contest_food":return step.get("recipe") in NextGenPokemonContestFood.IDS
		"ability":return step.get("mode") in ["cycle","normal","hidden"]
		"nature":return step.get("value") in NextGenPokemonIndividual.NATURES
		"experience":return step.get("next_level",false)==true or number(step.get("amount")) and step.amount>0
		"form":return step.get("species") is Array and not step.species.is_empty() and (step.get("toggle",false)==true or number(step.get("to")) and step.to>=0)
	return false
static func execute(rule:Dictionary,p:NextGenPokemonIndividual,move_index:int=-1,context:Dictionary={},rng:RandomNumberGenerator=null)->Dictionary:
	if p==null or p.state.is_empty() or p.state.is_egg:return result(false,"invalid_target")
	if rule.is_empty():return result(false,"effect_not_implemented")
	if not rule.get("ops") is Array or rule.ops.is_empty() or not rule.ops.all(valid_step):return result(false,"invalid_program")
	if not conditions_met(p,rule.get("conditions",[])):return result(false,rule.get("denied","condition_not_met"))
	if requires_rng(rule) and rng==null:return result(false,"rng_required")
	var changed:=false;var previous:=false;var learned:Array=[]
	var original:Dictionary=p.state
	var checkpoint:Dictionary=original.duplicate(true) if rule.ops.size()>1 else {}
	var rng_before:int=rng.state if rng!=null else 0
	for op in rule.ops:
		if op.get("after_change",false) and not previous:continue
		var outcome:=apply_primitive(op,p,move_index,context,rng)
		if outcome.has("error"):
			if not checkpoint.is_empty():
				original.clear();original.merge(checkpoint,true);p.state=original
			if rng!=null:rng.state=rng_before
			return result(false,outcome.error)
		previous=outcome.ok;changed=changed or previous
		learned.append_array(outcome.get("learnable_moves",[]))
	return result(changed,"applied" if changed else "no_effect",{"learnable_moves":learned})

static func apply_primitive(op:Dictionary,p:NextGenPokemonIndividual,move_index:int,context:Dictionary,rng:RandomNumberGenerator)->Dictionary:
	var s:Dictionary=p.state;var changed:=false
	match str(op.op):
		"heal":
			var amount:=heal_amount(op,int(p.stats().HP))
			var heal:Callable=context.get("heal",Callable())
			changed=bool(heal.call(p.state,amount)) if heal.is_valid() else p.heal(amount)
		"cure":changed=p.cure_status(op.statuses)
		"revive":changed=p.revive(bool(op.full))
		"stamina":
			if s.hp>0 and s.has("energy") and float(s.energy)<100.0:
				s.energy=minf(100.0,float(s.energy)+float(op.amount));changed=true
		"pp":
			if op.get("all",false):
				for i in range(s.moves.size()):
					var restored:=p.restore_pp(i,int(op.amount));changed=changed or restored
			else:changed=p.restore_pp(move_index,int(op.amount))
		"pp_capacity":
			if move_index<0 or move_index>=s.moves.size():return {"error":"invalid_move"}
			var m:Dictionary=s.moves[move_index];var old:=int(m.pp_ups)
			if old<3 and p.max_pp(str(m.id))>1:
				var next:=mini(3,old+int(op.amount))
				m.pp=int(m.pp)+p.max_pp(str(m.id),next)-p.max_pp(str(m.id),old);m.pp_ups=next;changed=true
		"iv","ev":
			var kind:String=op.op
			var old_hp:=int(p.stats().HP)
			if op.get("randomize",false):
				for stat in p.STATS:s[kind][stat]=rng.randi_range(0,31)
				changed=true
			else:
				var stat:String=op.stat;var old:=int(s[kind][stat])
				if op.amount>0:return {"ok":p.change_iv(stat,int(op.amount)) if kind=="iv" else p.add_ev(stat,int(op.amount))}
				s[kind][stat]=clampi(old+int(op.amount),0,31) if kind=="iv" else maxi(0,old+int(op.amount))
				changed=s[kind][stat]!=old
			if (changed or kind=="ev") and s.hp>0:s.hp=clampi(int(s.hp)+int(p.stats().HP)-old_hp,1,int(p.stats().HP))
		"happiness":
			if op.has("curve"):changed=p.change_happiness(str(op.curve))
			else:
				var old:=int(s.happiness);s.happiness=clampi(old+int(op.amount),0,255);changed=old!=s.happiness
		"contest":changed=p.change_contest(str(op.stat),float(op.amount))
		"contest_food":changed=NextGenPokemonContestFood.apply(str(op.recipe),p)
		"ability":
			var species:=p.species_record();var normal:Array=species.get("abilities",[]);var hidden:Array=species.get("hidden_abilities",[])
			var next_ability:=""
			if op.mode=="cycle":
				var choices:Array=[]
				for ability in normal+hidden:
					if ability not in choices:choices.append(ability)
				if choices.size()>1:next_ability=str(choices[(choices.find(s.ability)+1)%choices.size()])
			else:
				if s.base_species in op.get("excluded_species",[]) or op.get("exclude_hidden",false) and s.ability in hidden:return {"error":"ability_restricted"}
				if op.mode=="normal" and normal.size()>=2:next_ability=str(normal[1] if s.ability==normal[0] else normal[0])
				elif op.mode=="hidden" and not hidden.is_empty():next_ability=str(hidden[0])
			if next_ability!="" and next_ability!=s.ability:s.ability=next_ability;changed=true
		"nature":
			changed=s.stat_nature!=op.value;s.stat_nature=op.value
		"experience":
			if int(s.level)>=p.MAX_LEVEL:return {"error":"max_level"}
			var amount:=int(op.get("amount",0))
			if op.get("next_level",false):amount=p.exp_at(int(s.level)+1,str(p.species_record().growth_rate))-int(s.exp)
			var before:=int(s.exp);var moves:=p.gain_experience(amount)
			return {"ok":int(s.exp)>before,"learnable_moves":moves}
		"form":
			if s.hp<=0:return {"error":"fainted_target"}
			var old:=int(s.form)
			if s.base_species not in op.species or op.has("from") and old not in op.from or s.status in op.get("status_not",[]) or op.has("time") and context.get("time","") not in op.time:return {"error":"invalid_form_target"}
			var form:=1-old if op.get("toggle",false) else int(op.to)
			if old==form:return {"error":"invalid_form_target"}
			var exact:=p.catalog.exact_species(str(s.base_species),form)
			if exact.is_empty():return {"error":"missing_exact_form"}
			changed=p.change_species(str(exact.id))
		_:return {"error":"unknown_primitive"}
	return {"ok":changed}

static func apply_to_pokemon(id:String,p:NextGenPokemonIndividual,move_index:int=-1,context:Dictionary={},rng:RandomNumberGenerator=null)->Dictionary:
	return execute(program(id),p,move_index,context,rng)

static func battle_recovery_supported(id:String)->bool:
	return bool(programs.get(id,{}).get("battle",false))
