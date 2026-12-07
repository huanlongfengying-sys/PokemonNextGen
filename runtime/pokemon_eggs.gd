class_name NextGenPokemonEggs
extends RefCounted
## Explicit egg acquisition and step-based hatching; no automatic generation.
const POWER_STATS := {"POWERWEIGHT":"HP","POWERBRACER":"ATTACK","POWERBELT":"DEFENSE","POWERLENS":"SPECIAL_ATTACK","POWERBAND":"SPECIAL_DEFENSE","POWERANKLET":"SPEED"}
static func make_egg(catalog: NextGenPokemonCatalog,exact_id: String,uid: String,rng: RandomNumberGenerator,options: Dictionary={}) -> NextGenPokemonIndividual:
	var p:=NextGenPokemonIndividual.new(catalog)
	if not p.create(exact_id,1,uid,rng,options): return null
	var steps:=int(p.species_record().get("hatch_steps",0))
	if steps<=0: return null
	p.state.is_egg=true; p.state.egg_steps=steps
	return p if p.validate(p.state) else null

static func advance(p: NextGenPokemonIndividual,steps: int,heat_ability: bool=false) -> bool:
	if p==null or not p.state.is_egg or steps<=0: return false
	p.state.egg_steps=maxi(0,int(p.state.egg_steps)-steps*(2 if heat_ability else 1))
	if p.state.egg_steps>0: return false
	p.state.is_egg=false; p.state.hp=int(p.stats().HP)
	return true

static func compatible(a: NextGenPokemonIndividual,b: NextGenPokemonIndividual) -> bool:
	if a==null or b==null or a.state.uid==b.state.uid or a.state.is_egg or b.state.is_egg: return false
	var ag:Array=a.species_record().get("egg_groups",[]); var bg:Array=b.species_record().get("egg_groups",[])
	if "Undiscovered" in ag or "Undiscovered" in bg or "None" in ag or "None" in bg: return false
	var ad:bool="Ditto" in ag; var bd:bool="Ditto" in bg
	if ad or bd: return ad!=bd
	if a.state.gender not in ["MALE","FEMALE"] or b.state.gender not in ["MALE","FEMALE"] or a.state.gender==b.state.gender: return false
	for group in ag:
		if group in bg: return true
	return false

static func baby_species(p: NextGenPokemonIndividual) -> String:
	var id:=str(p.state.species_id); var seen:Dictionary={}
	while not seen.has(id):
		seen[id]=true
		var species:=p.catalog.get_record("species",id); var parent:=""
		for evo in species.get("evolutions",[]):
			if evo is Array and evo.size()>=4 and bool(evo[3]) and p.catalog.has_record("species",str(evo[0])): parent=str(evo[0]); break
		if parent.is_empty(): return id
		id=parent
	return ""

static func ancestry(catalog:NextGenPokemonCatalog,id:String,items:Array,check_incense:bool) -> String:
	var seen:Dictionary={}
	while not seen.has(id):
		seen[id]=true
		var species:=catalog.get_record("species",id)
		if species.is_empty(): return ""
		var previous:=""
		for row in species.get("evolutions",[]):
			if not row is Array or row.size()<4 or not row[3]: continue
			var pre:=catalog.get_record("species",str(row[0]))
			if pre.is_empty(): return ""
			if not check_incense or pre.get("incense")==null or pre.incense in items: previous=str(row[0])
			break
		if previous.is_empty(): return id
		id=previous
	return ""

static func related(p:NextGenPokemonIndividual,baby_id:String) -> bool:
	var root:=ancestry(p.catalog,str(p.state.base_species),[],false)
	var baby_root:=ancestry(p.catalog,baby_id,[],false)
	if root.is_empty() or baby_root.is_empty(): return false
	if root==baby_root: return true
	return baby_id in p.catalog.get_record("species",root).get("offspring",[]) or baby_id in p.species_record().get("offspring",[])

static func knows(p:NextGenPokemonIndividual,move:String) -> bool:
	for m in p.state.moves:
		if m.id==move: return true
	return false

static func sample(a:Array,rng:RandomNumberGenerator) -> Variant:
	return a[rng.randi_range(0,a.size()-1)]

static func breed(a:NextGenPokemonIndividual,b:NextGenPokemonIndividual,uid:String,rng:RandomNumberGenerator,context:Dictionary={}) -> NextGenPokemonIndividual:
	# Actual nursery production timing and parent custody belong to the host.
	if rng==null or not compatible(a,b) or a.catalog!=b.catalog: return null
	var mother:=a; var father:=b
	if mother.state.gender in ["MALE","GENDERLESS"] or father.state.gender=="FEMALE": mother=b; father=a
	var md:bool="Ditto" in mother.species_record().get("egg_groups",[])
	var fd:bool="Ditto" in father.species_record().get("egg_groups",[])
	var parent:=father if md else mother
	var items:Array=[mother.state.held_item,father.state.held_item]
	var baby_id:=ancestry(a.catalog,str(parent.state.base_species),items,true)
	if baby_id.is_empty(): return null
	var alternatives:Array=a.catalog.get_record("species",baby_id).get("offspring",[])
	if not alternatives.is_empty(): baby_id=str(sample(alternatives,rng))
	var base:=a.catalog.get_record("species",baby_id)
	if base.is_empty(): return null
	var form:=int(context.get("regional_form",0))
	if "InheritFormFromMother" in parent.species_record().get("flags",[]): form=int(parent.state.form)
	for p in [mother,father]:
		if related(p,baby_id) and p.state.held_item=="EVERSTONE" and "InheritFormWithEverStone" in p.species_record().get("flags",[]): form=int(p.state.form); break
	if baby_id=="SINISTEA": form=0
	var exact:=a.catalog.exact_species(str(base.species),form)
	if exact.is_empty(): return null
	var options:Dictionary={"original_trainer":str(context.get("trainer","")),"obtained_map":int(context.get("map",0))}
	var natures:Array=[]
	for p in [mother,father]:
		if p.state.held_item=="EVERSTONE": natures.append(p.state.nature)
	if not natures.is_empty(): options.nature=str(sample(natures,rng))
	var egg:=make_egg(a.catalog,str(exact.id),uid,rng,options)
	if egg==null: return null
	egg.state.happiness=120
	# Source bugfix plugin uses 60% hidden / 80% ordinary ability inheritance.
	var source_normal:Array=parent.species_record().get("abilities",[]); var source_hidden:Array=parent.species_record().get("hidden_abilities",[])
	var normal:Array=exact.get("abilities",[]); var hidden:Array=exact.get("hidden_abilities",[])
	var hidden_slot:=source_hidden.find(parent.state.ability); var normal_slot:=source_normal.find(parent.state.ability)
	if hidden_slot>=0 and normal_slot<0:
		if rng.randi_range(0,99)<60 and hidden_slot<hidden.size(): egg.state.ability=hidden[hidden_slot]
	elif normal_slot>=0 and not normal.is_empty():
		var slot:=normal_slot if rng.randi_range(0,99)<80 else (normal_slot+1)%2
		egg.state.ability=normal[mini(slot,normal.size()-1)]
	# Inherit 3 IVs, or 5 with Destiny Knot; both distinct Power items count.
	var count:=5 if "DESTINYKNOT" in items else 3
	var stats:Array=egg.STATS.duplicate(); var forced:Dictionary={}
	for p in [mother,father]:
		var held:=str(p.state.held_item)
		if not POWER_STATS.has(held): continue
		var stat:=str(POWER_STATS[held]); var candidates:Array=forced.get(stat,[]); candidates.append(p.state.iv[stat]); forced[stat]=candidates
	for stat in forced:
		egg.state.iv[stat]=int(sample(forced[stat],rng)); stats.erase(stat); count-=1
	for i in range(maxi(0,count)):
		var stat:=str(sample(stats,rng)); stats.erase(stat)
		var source:NextGenPokemonIndividual=mother if rng.randi_range(0,1)==0 else father
		egg.state.iv[stat]=int(source.state.iv[stat])
	var moves:Array=[]
	for row in exact.get("moves",[]):
		if int(row[0])>1 and knows(mother,str(row[1])) and knows(father,str(row[1])): moves.append(str(row[1]))
	var move_father:=mother if fd else father; var move_mother:=father if fd else mother
	for move in exact.get("egg_moves",[]):
		if (move_father.state.gender!="FEMALE" and knows(move_father,str(move))) or (move_mother.state.gender=="FEMALE" and knows(move_mother,str(move))): moves.append(str(move))
	if baby_id=="PICHU" and a.catalog.has_record("moves","VOLTTACKLE"):
		for p in [mother,father]:
			if related(p,baby_id) and p.state.held_item=="LIGHTBALL": moves.append("VOLTTACKLE"); break
	for move in moves:
		if not a.catalog.has_record("moves",str(move)): continue
		for i in range(egg.state.moves.size()-1,-1,-1):
			if egg.state.moves[i].id==move: egg.state.moves.remove_at(i)
		if egg.state.moves.size()>=4: egg.state.moves.pop_front()
		egg.state.moves.append({"id":move,"pp":egg.max_pp(str(move)),"pp_ups":0})
	var balls:Array=[]
	for p in [mother,father]:
		if related(p,baby_id) and p.state.ball not in ["MASTERBALL","CHERISHBALL"]: balls.append(p.state.ball)
	if not balls.is_empty(): egg.state.ball=str(sample(balls,rng))
	var retries:=10 # Native DayCare source increases base egg chance.
	if context.get("different_parent_languages",false): retries+=6
	if context.get("shiny_charm",false): retries+=2
	for i in range(retries):
		if egg.state.shiny: break
		egg.state.personal_id=rng.randi(); egg.state.shiny=rng.randi_range(0,65535)<16
	egg.state.hp=int(egg.stats().HP)
	return egg if egg.validate(egg.state) else null
