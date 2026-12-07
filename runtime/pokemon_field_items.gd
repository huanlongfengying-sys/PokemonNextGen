class_name NextGenPokemonFieldItems
extends RefCounted
## Pure field state and machine-box rules. No map scene or encounter is launched.
## Sources: native_252_000_Item_Effects and crossover_machine_boxes.rb.
const REPELS := {"REPEL":100,"SUPERREPEL":200,"MAXREPEL":250}
const TYPES := {"NORMAL":"NORMAL","FIGHT":"FIGHTING","FLY":"FLYING","POISON":"POISON","GROUND":"GROUND","ROCK":"ROCK","BUG":"BUG","GHOST":"GHOST","STEEL":"STEEL","FIRE":"FIRE","WATER":"WATER","GRASS":"GRASS","ELECTRIC":"ELECTRIC","PSYCHIC":"PSYCHIC","ICE":"ICE","DRAGON":"DRAGON","DARK":"DARK","FAIRY":"FAIRY"}

static func empty_state() -> Dictionary:
	return {"repel_steps":0,"repel_count":0,"flute_map":0,"flute":"NONE","machine_draws":{}}

static func valid(s:Variant,catalog:NextGenPokemonCatalog) -> bool:
	if not s is Dictionary: return false
	for key in ["repel_steps","repel_count","flute_map"]:
		if not NextGenPokemonIndividual.integral(s.get(key)) or s[key]<0: return false
	if s.repel_steps>250 or s.get("flute") not in ["NONE","BLACK","WHITE"]: return false
	if not s.get("machine_draws") is Dictionary: return false
	for move in s.machine_draws:
		if not move is String or not catalog.has_record("moves",move) or s.machine_draws[move]!=true: return false
	return true

static func pack_rule(id:String) -> Dictionary:
	for prefix in TYPES:
		for grade in [1,2]:
			if id==prefix+"PACK"+str(grade): return {"type":TYPES[prefix],"count":1 if grade==1 else 3}
	return {}

static func open_pack(id:String,catalog:NextGenPokemonCatalog,bag:NextGenPokemonBag,field:Dictionary,rng:RandomNumberGenerator,context:Dictionary) -> Dictionary:
	var rule:=pack_rule(id)
	if rule.is_empty() or rng==null: return {"ok":false,"reason":"unknown_pack_or_rng"}
	# The static database lacks dynamically registered crossover machines. Do not
	# silently remove the rare pool or misclassify a custom machine as ordinary.
	if context.get("machine_catalog_complete",false)!=true: return {"ok":false,"reason":"machine_catalog_incomplete"}
	var crossover_moves:Variant=context.get("crossover_moves")
	if not crossover_moves is Array: return {"ok":false,"reason":"crossover_registry_missing"}
	for move in crossover_moves:
		if not move is String or not catalog.has_record("moves",move): return {"ok":false,"reason":"invalid_crossover_registry"}
	var ordinary:Array=[]; var rare:Dictionary={}
	for item in catalog.tables.get("items",{}).values():
		if int(item.get("field_use",0))!=5 or item.get("move")==null: continue
		var move:=str(item.move); var record:=catalog.get_record("moves",move)
		if record.is_empty() or record.get("type")!=rule.type: continue
		if "CrossoverMachine" in item.get("flags",[]) or move in crossover_moves:
			if item.get("consumable",false) and not rare.has(move): rare[move]=str(item.id)
		else: ordinary.append(str(item.id))
	var won:Array=[]
	for i in range(int(rule.count)):
		var available:Array=[]
		for move in rare:
			if not field.machine_draws.has(move): available.append(rare[move])
		var pool:Array=ordinary
		if not available.is_empty() and rng.randi_range(0,9999)<50: pool=available
		if pool.is_empty(): break
		var reward:=str(pool[rng.randi_range(0,pool.size()-1)])
		if not bag.add(reward): break
		var move:=str(catalog.get_record("items",reward).move)
		if rare.has(move): field.machine_draws[move]=true
		won.append(reward)
	if won.is_empty(): return {"ok":false,"reason":"no_reward_received"}
	return {"ok":true,"reason":"machine_pack_opened","rewards":won}

static func apply(id:String,catalog:NextGenPokemonCatalog,party:NextGenPokemonParty,bag:NextGenPokemonBag,field:Dictionary,context:Dictionary,rng:RandomNumberGenerator) -> Dictionary:
	if not pack_rule(id).is_empty(): return open_pack(id,catalog,bag,field,rng,context)
	if REPELS.has(id):
		if field.repel_steps>0: return {"ok":false,"reason":"repel_active"}
		field.repel_steps=REPELS[id]; field.repel_count=int(field.repel_count)+1
		return {"ok":true,"reason":"repel_applied","steps":field.repel_steps}
	if id in ["BLACKFLUTE","WHITEFLUTE"]:
		if not NextGenPokemonIndividual.integral(context.get("map")) or int(context.map)<=0: return {"ok":false,"reason":"map_context_required"}
		field.flute_map=int(context.map); field.flute="BLACK" if id=="BLACKFLUTE" else "WHITE"
		return {"ok":true,"reason":"flute_applied"}
	if id=="SACREDASH":
		var count:=0
		for uid in party.party:
			var p:=party.get_pokemon(uid)
			if p==null or p.state.is_egg or p.state.hp!=0: continue
			if not p.revive(true): continue
			for move in p.state.moves: move.pp=p.max_pp(str(move.id),int(move.pp_ups))
			count+=1
		return {"ok":count>0,"reason":"party_revived" if count>0 else "no_effect","revived":count}
	return {"ok":false,"reason":"field_effect_requires_owner"}

static func step(field:Dictionary,steps:int,on_ice:bool,map_id:int) -> bool:
	var changed:=false
	if int(field.flute_map)!=0 and int(field.flute_map)!=map_id:
		field.flute_map=0; field.flute="NONE"; changed=true
	if not on_ice and steps>0 and field.repel_steps>0:
		field.repel_steps=maxi(0,int(field.repel_steps)-steps); changed=true
	return changed

static func repels_encounter(field:Dictionary,wild_level:int,lead_level:int,repel_applies:bool) -> bool:
	return repel_applies and int(field.repel_steps)>0 and wild_level<lead_level

static func flute_level(field:Dictionary,map_id:int) -> String:
	return str(field.flute) if int(field.flute_map)==map_id else "NONE"
