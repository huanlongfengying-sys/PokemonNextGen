class_name NextGenPokemonGameState
extends RefCounted
## Detached domain state. No _ready, autoload, scene hook, starter or item grant.
## An eventual host must supply a synchronous whole-world commit callback.
const Catalog = preload("res://runtime/pokemon_catalog.gd")
const Individual = preload("res://runtime/pokemon_individual.gd")
const Party = preload("res://runtime/pokemon_party.gd")
const Bag = preload("res://runtime/pokemon_bag.gd")
const ItemUse = preload("res://runtime/pokemon_item_use.gd")
const Evolution = preload("res://runtime/pokemon_evolution.gd")
const Capture = preload("res://runtime/pokemon_capture.gd")
const Eggs = preload("res://runtime/pokemon_eggs.gd")
const FieldItems = preload("res://runtime/pokemon_field_items.gd")
const SCHEMA := 2
var catalog: NextGenPokemonCatalog
var _party: NextGenPokemonParty
var _bag: NextGenPokemonBag
var _pending_moves: Dictionary = {}
var _pending_evolutions: Dictionary = {}
var _encounter: Dictionary = {}
var _field_items: Dictionary = FieldItems.empty_state()
var _commit: Callable
var _in_transaction := false

func _init(source: NextGenPokemonCatalog, persist: Callable = Callable()) -> void:
	catalog=source
	_party=Party.new(catalog)
	_bag=Bag.new(catalog)
	_commit=persist

func snapshot() -> Dictionary:
	return {"schema":SCHEMA,"pokemon":_party.snapshot(),"bag":_bag.snapshot(),"pending_moves":_pending_moves.duplicate(true),"pending_evolutions":_pending_evolutions.duplicate(true),"encounter":_encounter.duplicate(true),"field_items":_field_items.duplicate(true)}

func _decode(value: Variant) -> Dictionary:
	if not value is Dictionary or value.get("schema")!=SCHEMA or not value.get("pending_moves") is Dictionary: return {}
	var party:=Party.new(catalog); var bag:=Bag.new(catalog)
	if not party.restore(value.get("pokemon")) or not bag.restore(value.get("bag")): return {}
	var pending: Dictionary={}
	for uid in value.pending_moves:
		if not uid is String or party.get_pokemon(uid)==null or not value.pending_moves[uid] is Array: return {}
		var moves: Array[String]=[]
		for move in value.pending_moves[uid]:
			if not move is String or not catalog.has_record("moves",move) or moves.has(move): return {}
			moves.append(move)
		if not moves.is_empty(): pending[uid]=moves
	var evolutions:Variant=value.get("pending_evolutions",{})
	if not evolutions is Dictionary: return {}
	for uid in evolutions:
		var p:=party.get_pokemon(str(uid))
		if p==null or not evolutions[uid] is Dictionary: return {}
		var info:Dictionary=evolutions[uid]
		if info.get("source")!=p.state.species_id or not info.get("context") is Dictionary or info.get("trigger")!="level": return {}
	var encounter:Variant=value.get("encounter",{})
	if not encounter is Dictionary: return {}
	if not encounter.is_empty():
		if not encounter.get("id") is String or str(encounter.id).is_empty() or not encounter.get("pokemon") is Dictionary or not encounter.get("context") is Dictionary: return {}
		var wild:=Individual.new(catalog)
		if not wild.restore(encounter.pokemon) or wild.state.is_egg or party.get_pokemon(str(wild.state.uid))!=null: return {}
	var field:Variant=value.get("field_items",FieldItems.empty_state())
	if not FieldItems.valid(field,catalog): return {}
	return {"party":party,"bag":bag,"pending":pending,"evolutions":evolutions.duplicate(true),"encounter":encounter.duplicate(true),"field_items":field.duplicate(true)}

func _adopt(decoded: Dictionary) -> void:
	_party=decoded.party; _bag=decoded.bag; _pending_moves=decoded.pending; _pending_evolutions=decoded.evolutions; _encounter=decoded.encounter; _field_items=decoded.field_items

func restore(value: Variant) -> bool:
	if _in_transaction: return false
	var decoded:=_decode(value)
	if decoded.is_empty(): return false
	_adopt(decoded)
	return true

func pokemon(uid: String) -> Dictionary:
	var p:=_party.get_pokemon(uid)
	if p==null: return {}
	return {"individual":p.snapshot(),"stats":p.stats(),"display_name":p.display_name(),"types":p.species_record().get("types",[]).duplicate(),"pending_moves":_pending_moves.get(uid,[]).duplicate()}

func party_ids() -> Array[String]:
	return _party.party.duplicate()

func box_ids(index: int) -> Array:
	return _party.boxes[index].duplicate() if index>=0 and index<_party.boxes.size() else []

func pocket(id: int) -> Array:
	return _bag.pocket(id)

func quantity(id: String) -> int:
	return _bag.quantity(id)

func _transaction(action: Callable) -> Dictionary:
	if _in_transaction: return ItemUse.result(false,"transaction_busy")
	if not _commit.is_valid(): return ItemUse.result(false,"persistence_not_connected")
	var candidate:=_decode(snapshot())
	if candidate.is_empty(): return ItemUse.result(false,"invalid_current_state")
	_in_transaction=true
	var outcome: Dictionary=action.call(candidate)
	if not outcome.get("ok",false):
		_in_transaction=false
		return outcome
	var next: Dictionary={"schema":SCHEMA,"pokemon":candidate.party.snapshot(),"bag":candidate.bag.snapshot(),"pending_moves":candidate.pending.duplicate(true),"pending_evolutions":candidate.evolutions.duplicate(true),"encounter":candidate.encounter.duplicate(true),"field_items":candidate.field_items.duplicate(true)}
	var checked:=_decode(next)
	if checked.is_empty():
		_in_transaction=false
		return ItemUse.result(false,"invalid_candidate")
	# The host must persist location + this entire candidate in ONE save revision.
	# No item consumption or ownership changes become visible before durable success.
	var persisted: Variant=_commit.call(next.duplicate(true))
	if not persisted is bool or not persisted:
		_in_transaction=false
		return ItemUse.result(false,"save_failed")
	_adopt(checked)
	_in_transaction=false
	return outcome

func receive_pokemon(exact_species_id: String, level: int, uid: String, rng: RandomNumberGenerator, options: Dictionary = {}) -> Dictionary:
	# Caller owns stable UID and RNG. Never generate a free creature on startup.
	return _transaction(func(c: Dictionary) -> Dictionary:
		var p:=Individual.new(catalog)
		if not p.create(exact_species_id,level,uid,rng,options): return ItemUse.result(false,"invalid_individual")
		if not c.party.add_pokemon(p): return ItemUse.result(false,"duplicate_uid_or_full")
		return ItemUse.result(true,"received",{"uid":uid}))

func receive_item(id: String, amount: int) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var ok: bool=c.bag.add(id,amount)
		return ItemUse.result(ok,"received" if ok else "unknown_item_or_full"))

func use_field_item(id:String,context:Dictionary={},rng:RandomNumberGenerator=null) -> Dictionary:
	var before:int=rng.state if rng!=null else 0
	var result:=_transaction(func(c:Dictionary)->Dictionary:
		var item:=catalog.get_record("items",id)
		if item.is_empty() or int(item.get("field_use",0))!=2 or c.bag.quantity(id)<1: return ItemUse.result(false,"not_owned_field_item")
		if not c.encounter.is_empty(): return ItemUse.result(false,"battle_active")
		var outcome:=FieldItems.apply(id,catalog,c.party,c.bag,c.field_items,context,rng)
		if not outcome.ok: return outcome
		if item.get("consumable",false) and not c.bag.remove(id): return ItemUse.result(false,"item_debit_failed")
		return outcome)
	if not result.ok and rng!=null: rng.state=before
	return result

func field_item_state() -> Dictionary:
	return _field_items.duplicate(true)

func advance_field_items(steps:int,on_ice:bool,map_id:int) -> Dictionary:
	return _transaction(func(c:Dictionary)->Dictionary:
		if steps<0 or map_id<=0: return ItemUse.result(false,"invalid_field_step")
		var changed:=FieldItems.step(c.field_items,steps,on_ice,map_id)
		return ItemUse.result(changed,"field_steps_updated" if changed else "no_effect"))

func remove_item(id: String, amount: int) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		if c.bag.key_item(id): return ItemUse.result(false,"key_item_protected")
		var ok: bool=c.bag.remove(id,amount)
		return ItemUse.result(ok,"removed" if ok else "insufficient_quantity"))

func reorder_party(from_index: int,to_index: int) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var ok: bool=c.party.reorder(from_index,to_index)
		return ItemUse.result(ok,"reordered" if ok else "invalid_slot"))

func deposit(uid: String,box: int) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var ok: bool=c.party.deposit(uid,box)
		return ItemUse.result(ok,"deposited" if ok else "invalid_deposit"))

func withdraw(box: int,uid: String) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var ok: bool=c.party.withdraw(box,uid)
		return ItemUse.result(ok,"withdrawn" if ok else "invalid_withdraw"))

func swap_with_box(party_index: int,box: int,box_index: int) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var ok: bool=c.party.swap_with_box(party_index,box,box_index)
		return ItemUse.result(ok,"swapped" if ok else "invalid_swap"))

func move_box(uid: String,from_box: int,to_box: int) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var ok: bool=c.party.move_box(uid,from_box,to_box)
		return ItemUse.result(ok,"moved" if ok else "invalid_box_move"))

func _queue_moves(c: Dictionary,uid: String,learnable: Array) -> void:
	var p: NextGenPokemonIndividual=c.party.get_pokemon(uid)
	var known: Array=[]
	for move in p.state.moves: known.append(move.id)
	var pending: Array=c.pending.get(uid,[])
	for move in learnable:
		if move not in known and move not in pending: pending.append(move)
	if not pending.is_empty(): c.pending[uid]=pending

func use_item(id: String,uid: String,move_index: int = -1,context: Dictionary = {},rng:RandomNumberGenerator=null) -> Dictionary:
	var before:int=rng.state if rng!=null else 0
	var result:=_transaction(func(c: Dictionary) -> Dictionary:
		var item:=catalog.get_record("items",id)
		if item.is_empty() or c.bag.quantity(id)<1: return ItemUse.result(false,"item_not_owned")
		if int(item.get("field_use",0)) not in [1,3,4,5]: return ItemUse.result(false,"not_party_field_item")
		if uid not in c.party.party: return ItemUse.result(false,"target_not_in_party")
		var p: NextGenPokemonIndividual=c.party.get_pokemon(uid)
		var outcome:Dictionary={}
		var old_level:=int(p.state.level)
		var ctx:=context.duplicate(true)
		ctx["item"]=id
		if item.get("move")!=null and int(item.field_use) in [3,4,5]:
			var move:=str(item.move)
			if move not in p.species_record().get("tutor_moves",[]): return ItemUse.result(false,"incompatible_move")
			if not p.learn_move(move,move_index): return ItemUse.result(false,"cannot_learn_or_replacement_required")
			p.change_happiness("machine")
			outcome=ItemUse.result(true,"machine_learned")
		else:
			var possible:=Evolution.candidates(p,"item",ctx)
			if not possible.is_empty():
				var target:=str(ctx.get("evolution_target",possible[0].target if possible.size()==1 else ""))
				if target.is_empty(): return ItemUse.result(false,"choose_evolution",{"choices":possible})
				outcome=Evolution.apply(p,target,"item",ctx)
				if outcome.ok: c.evolutions.erase(uid)
			else: outcome=ItemUse.apply_to_pokemon(id,p,move_index,ctx,rng)
		if not outcome.ok: return outcome
		if bool(item.get("consumable",false)) and not c.bag.remove(id,1): return ItemUse.result(false,"item_debit_failed")
		_queue_moves(c,uid,outcome.get("learnable_moves",[]))
		if int(p.state.level)>old_level: _queue_evolution(c,uid,ctx)
		return outcome)
	if not result.ok and rng!=null: rng.state=before
	return result

func give_held_item(uid: String,id: String) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var item:=catalog.get_record("items",id)
		var p: NextGenPokemonIndividual=c.party.get_pokemon(uid)
		if p==null or uid not in c.party.party or p.state.is_egg or item.is_empty() or c.bag.key_item(id) or c.bag.quantity(id)<1: return ItemUse.result(false,"invalid_held_item")
		if item.get("move")!=null or id==p.state.held_item: return ItemUse.result(false,"invalid_held_item")
		var old:=str(p.state.held_item)
		if not c.bag.remove(id): return ItemUse.result(false,"item_debit_failed")
		if not old.is_empty() and not c.bag.add(old): return ItemUse.result(false,"bag_full")
		p.state.held_item=id
		return ItemUse.result(true,"held_item_given"))

func take_held_item(uid: String) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var p: NextGenPokemonIndividual=c.party.get_pokemon(uid)
		if p==null or uid not in c.party.party or str(p.state.held_item).is_empty(): return ItemUse.result(false,"no_held_item")
		if not c.bag.add(str(p.state.held_item)): return ItemUse.result(false,"bag_full")
		p.state.held_item=""
		return ItemUse.result(true,"held_item_taken"))

func gain_experience(uid: String,amount: int,context: Dictionary={}) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var p: NextGenPokemonIndividual=c.party.get_pokemon(uid)
		if p==null or uid not in c.party.party or amount<=0: return ItemUse.result(false,"invalid_experience_target")
		var before:=int(p.state.exp); var old_level:=int(p.state.level)
		var learnable:=p.gain_experience(amount)
		if int(p.state.exp)==before: return ItemUse.result(false,"no_effect")
		_queue_moves(c,uid,learnable)
		if int(p.state.level)>old_level: _queue_evolution(c,uid,context)
		return ItemUse.result(true,"experience_gained",{"learnable_moves":learnable}))

func resolve_pending_move(uid: String,move_id: String,replace_index: int = -1,decline: bool = false) -> Dictionary:
	return _transaction(func(c: Dictionary) -> Dictionary:
		var p: NextGenPokemonIndividual=c.party.get_pokemon(uid)
		var pending: Array=c.pending.get(uid,[])
		if p==null or move_id not in pending: return ItemUse.result(false,"not_pending")
		if not decline:
			var moves: Array=p.state.moves
			for existing in moves:
				if existing.id==move_id: return ItemUse.result(false,"already_known")
			var move: Dictionary={"id":move_id,"pp":p.max_pp(move_id),"pp_ups":0}
			if moves.size()<4 and replace_index==-1: moves.append(move)
			elif replace_index>=0 and replace_index<moves.size(): moves[replace_index]=move
			else: return ItemUse.result(false,"replacement_required")
		pending.erase(move_id)
		if pending.is_empty(): c.pending.erase(uid)
		return ItemUse.result(true,"declined" if decline else "learned"))

func _queue_evolution(c: Dictionary,uid: String,ctx: Dictionary) -> void:
	var p:NextGenPokemonIndividual=c.party.get_pokemon(uid)
	var context:=ctx.duplicate(true); context["level_up"]=true
	context["inventory"]=c.bag.snapshot()
	var species:Array=[]; var types:Array=[]
	for member in c.party.party:
		var other:NextGenPokemonIndividual=c.party.get_pokemon(member)
		if other.state.is_egg: continue
		species.append(other.state.base_species)
		for type in other.species_record().get("types",[]):
			if type not in types: types.append(type)
	context["party_species"]=species; context["party_types"]=types
	if not Evolution.candidates(p,"level",context).is_empty(): c.evolutions[uid]={"source":p.state.species_id,"trigger":"level","context":context}

func evolution_choices(uid: String) -> Array:
	var p:=_party.get_pokemon(uid); var pending:Dictionary=_pending_evolutions.get(uid,{})
	if p==null or pending.is_empty(): return []
	var context:Dictionary=pending.context.duplicate(true); context.inventory=_bag.snapshot()
	return Evolution.candidates(p,"level",context)

func resolve_evolution(uid: String,target: String,decline: bool=false) -> Dictionary:
	return _transaction(func(c:Dictionary)->Dictionary:
		var p:NextGenPokemonIndividual=c.party.get_pokemon(uid); var pending:Dictionary=c.evolutions.get(uid,{})
		if p==null or pending.is_empty() or p.state.species_id!=pending.source: return ItemUse.result(false,"no_pending_evolution")
		if decline: c.evolutions.erase(uid); return ItemUse.result(true,"declined")
		var context:Dictionary=pending.context.duplicate(true); context.inventory=c.bag.snapshot()
		var split_target:=""
		var is_ninjask:=false
		for candidate in Evolution.candidates(p,"level",context):
			if candidate.target==target and candidate.method=="Ninjask": is_ninjask=true; break
		if is_ninjask and c.party.party.size()<c.party.PARTY_LIMIT and c.bag.quantity("POKEBALL")>0:
			for row in p.species_record().get("evolutions",[]):
				if row.size()>=4 and not row[3] and row[1]=="Shedinja" and int(p.state.level)>=int(row[2]): split_target=str(row[0]); break
		var result:=Evolution.apply(p,target,"level",context)
		if not result.ok: return result
		if result.method in ["CollectItems","CollectItems2"]:
			if not c.bag.remove(str(result.parameter),99 if result.method=="CollectItems" else 50): return ItemUse.result(false,"evolution_materials_missing")
		if not split_target.is_empty():
			# Clone the evolved individual's stats/moves, as native evolution does,
			# but allocate a separate ownership UID. No extra ball or held item copy.
			var child:=Individual.new(catalog)
			var copy:=p.snapshot(); copy.uid=uid+"/split/"+split_target; copy.nickname=""; copy.held_item=""; copy.ball="POKEBALL"
			if not child.restore(copy) or not child.change_species(split_target): return ItemUse.result(false,"split_individual_invalid")
			child.state.hp=int(child.stats().HP); child.state.status="NONE"; child.state.status_turns=0; child.state.evolution_progress={"steps":0,"moves":{}}
			for move in child.state.moves: move.pp=child.max_pp(str(move.id),int(move.pp_ups))
			if not c.party.add_pokemon(child) or not c.bag.remove("POKEBALL"): return ItemUse.result(false,"split_transaction_failed")
			result.split_uid=child.state.uid
		c.evolutions.erase(uid); _queue_moves(c,uid,result.get("learnable_moves",[]))
		return result)

func receive_egg(exact_id:String,uid:String,rng:RandomNumberGenerator,options:Dictionary={}) -> Dictionary:
	return _transaction(func(c:Dictionary)->Dictionary:
		var egg:=Eggs.make_egg(catalog,exact_id,uid,rng,options)
		if egg==null or not c.party.add_pokemon(egg): return ItemUse.result(false,"invalid_egg_or_storage_full")
		return ItemUse.result(true,"egg_received",{"uid":uid}))

func receive_bred_egg(parent_a:String,parent_b:String,uid:String,rng:RandomNumberGenerator,context:Dictionary) -> Dictionary:
	# The nursery owner supplies a completed, unique production UID. This does
	# not run a nursery clock or create eggs on movement by itself.
	if rng==null: return ItemUse.result(false,"missing_rng")
	var before:=rng.state
	var result:=_transaction(func(c:Dictionary)->Dictionary:
		if not context.get("production_completed",false): return ItemUse.result(false,"nursery_production_not_completed")
		if c.party.get_pokemon(uid)!=null: return ItemUse.result(false,"duplicate_egg_uid")
		var a:NextGenPokemonIndividual=c.party.get_pokemon(parent_a); var b:NextGenPokemonIndividual=c.party.get_pokemon(parent_b)
		var egg:=Eggs.breed(a,b,uid,rng,context)
		if egg==null or not c.party.add_pokemon(egg): return ItemUse.result(false,"incompatible_parents_or_storage_full")
		return ItemUse.result(true,"bred_egg_received",{"uid":uid}))
	if not result.ok: rng.state=before
	return result

func record_evolution_move(uid:String,move_id:String) -> Dictionary:
	# Called only by the future battle owner after an actual move use.
	return _transaction(func(c:Dictionary)->Dictionary:
		var p:NextGenPokemonIndividual=c.party.get_pokemon(uid)
		if p==null or p.state.is_egg or uid not in c.party.party: return ItemUse.result(false,"invalid_actor")
		var relevant:=false
		for row in p.species_record().get("evolutions",[]):
			if row.size()>=4 and not row[3] and row[1]=="LevelUseMoveCount" and row[2]==move_id: relevant=true; break
		if not relevant: return ItemUse.result(false,"not_evolution_move")
		var progress:Dictionary=p.state.evolution_progress.moves
		progress[move_id]=mini(20,int(progress.get(move_id,0))+1)
		return ItemUse.result(true,"evolution_move_recorded"))

func advance_eggs(steps:int) -> Dictionary:
	return _transaction(func(c:Dictionary)->Dictionary:
		if steps<=0: return ItemUse.result(false,"invalid_steps")
		var heat:=false; var changed:=false; var hatched:Array=[]
		for uid in c.party.party:
			var p:NextGenPokemonIndividual=c.party.get_pokemon(uid)
			if not p.state.is_egg and p.state.ability in ["FLAMEBODY","MAGMAARMOR","STEAMENGINE"]: heat=true
		var lead:NextGenPokemonIndividual=c.party.first_usable()
		if lead!=null:
			for row in lead.species_record().get("evolutions",[]):
				if row.size()>=4 and not row[3] and row[1]=="LevelWalk":
					lead.state.evolution_progress.steps=mini(int(row[2]),int(lead.state.evolution_progress.steps)+steps)
					changed=true; break
		for uid in c.party.party:
			var p:NextGenPokemonIndividual=c.party.get_pokemon(uid)
			if not p.state.is_egg: continue
			changed=true
			if Eggs.advance(p,steps,heat): hatched.append(uid)
		return ItemUse.result(changed,"egg_steps_updated" if changed else "no_eggs",{"hatched":hatched}))

func open_encounter(encounter_id:String,wild_snapshot:Dictionary,context:Dictionary) -> Dictionary:
	# Only the future encounter owner may call this after a real wild encounter.
	return _transaction(func(c:Dictionary)->Dictionary:
		if encounter_id.is_empty() or not c.encounter.is_empty() or not context.get("wild",false): return ItemUse.result(false,"encounter_not_allowed")
		var wild:=Individual.new(catalog)
		if not wild.restore(wild_snapshot) or wild.state.is_egg or wild.state.hp<=0 or c.party.get_pokemon(str(wild.state.uid))!=null: return ItemUse.result(false,"invalid_wild")
		c.encounter={"id":encounter_id,"pokemon":wild.snapshot(),"context":context.duplicate(true)}
		return ItemUse.result(true,"encounter_opened"))

func update_encounter(encounter_id:String,wild_snapshot:Dictionary,context:Dictionary) -> Dictionary:
	# Future battle owner supplies the authoritative battle result, not UI input.
	return _transaction(func(c:Dictionary)->Dictionary:
		if c.encounter.get("id")!=encounter_id: return ItemUse.result(false,"encounter_mismatch")
		var p:=Individual.new(catalog)
		if not p.restore(wild_snapshot) or p.state.uid!=c.encounter.pokemon.uid or p.state.species_id!=c.encounter.pokemon.species_id or p.state.is_egg: return ItemUse.result(false,"wild_identity_mismatch")
		c.encounter.pokemon=p.snapshot(); c.encounter.context=context.duplicate(true)
		return ItemUse.result(true,"encounter_updated"))

func close_encounter(encounter_id:String) -> Dictionary:
	return _transaction(func(c:Dictionary)->Dictionary:
		if c.encounter.get("id")!=encounter_id: return ItemUse.result(false,"encounter_mismatch")
		c.encounter.clear(); return ItemUse.result(true,"encounter_closed"))

func throw_ball(encounter_id:String,ball:String,rng:RandomNumberGenerator,trainer:String,map_id:int) -> Dictionary:
	if rng==null: return ItemUse.result(false,"missing_rng")
	var rng_state:=rng.state
	var result:=_transaction(func(c:Dictionary)->Dictionary:
		if c.encounter.get("id")!=encounter_id or c.bag.quantity(ball)<1: return ItemUse.result(false,"no_encounter_or_ball")
		if "PokeBall" not in catalog.get_record("items",ball).get("flags",[]): return ItemUse.result(false,"not_ball")
		if c.party.party.size()>=c.party.PARTY_LIMIT and c.party.first_empty_box()<0: return ItemUse.result(false,"storage_full")
		var wild:=Individual.new(catalog)
		if not wild.restore(c.encounter.pokemon): return ItemUse.result(false,"invalid_wild")
		var ctx:Dictionary=c.encounter.context.duplicate(true)
		var outcome:=Capture.attempt(wild,ball,ctx,rng)
		if not outcome.ok: return outcome
		if not c.bag.remove(ball): return ItemUse.result(false,"ball_debit_failed")
		if outcome.caught:
			Capture.on_catch(wild,ball,trainer,map_id)
			if not c.party.add_pokemon(wild): return ItemUse.result(false,"capture_storage_failed")
			c.encounter.clear()
		else: c.encounter.pokemon=wild.snapshot()
		return outcome)
	if not result.ok: rng.state=rng_state
	return result
