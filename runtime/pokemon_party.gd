class_name NextGenPokemonParty
extends RefCounted
## A single ownership registry. Party and box are two containers, not copies.
const Individual = preload("res://runtime/pokemon_individual.gd")
const PARTY_LIMIT := 6
const BOX_CAPACITY := 30
var catalog: NextGenPokemonCatalog
var roster: Dictionary = {}
var party: Array[String] = []
var boxes: Array = []
var box_limit := 66 # Native Settings::NUM_STORAGE_BOXES

func _init(source: NextGenPokemonCatalog) -> void:
	catalog=source
	boxes.resize(box_limit)
	for i in range(box_limit): boxes[i]=[]

func get_pokemon(uid: String) -> NextGenPokemonIndividual:
	return roster.get(uid) as NextGenPokemonIndividual

func first_empty_box() -> int:
	for i in range(boxes.size()):
		if boxes[i].size()<BOX_CAPACITY: return i
	return -1

func add_pokemon(pokemon: NextGenPokemonIndividual) -> bool:
	if pokemon==null or not pokemon.validate(pokemon.state): return false
	var uid:=str(pokemon.state.uid)
	if roster.has(uid): return false
	var box:=first_empty_box()
	if party.size()>=PARTY_LIMIT and box<0: return false
	# Copy the supplied snapshot into the single canonical registry.
	var individual:=Individual.new(catalog)
	if not individual.restore(pokemon.snapshot()): return false
	roster[uid]=individual
	if party.size()<PARTY_LIMIT: party.append(uid)
	else: boxes[box].append(uid)
	return true

func reorder(from_index: int, to_index: int) -> bool:
	if from_index<0 or to_index<0 or from_index>=party.size() or to_index>=party.size() or from_index==to_index: return false
	var uid:=party[from_index]
	party.remove_at(from_index)
	party.insert(to_index,uid)
	return true

func deposit(uid: String, box: int) -> bool:
	if not party.has(uid) or party.size()<=1 or box<0 or box>=boxes.size() or boxes[box].size()>=BOX_CAPACITY: return false
	party.erase(uid); boxes[box].append(uid)
	return true

func withdraw(box: int, uid: String) -> bool:
	if box<0 or box>=boxes.size() or party.size()>=PARTY_LIMIT or not boxes[box].has(uid): return false
	boxes[box].erase(uid); party.append(uid)
	return true

func swap_with_box(party_index: int, box: int, box_index: int) -> bool:
	if party_index<0 or party_index>=party.size() or box<0 or box>=boxes.size() or box_index<0 or box_index>=boxes[box].size(): return false
	var a:=party[party_index]
	party[party_index]=str(boxes[box][box_index]); boxes[box][box_index]=a
	return true

func move_box(uid: String, from_box: int, to_box: int) -> bool:
	if from_box<0 or to_box<0 or from_box>=boxes.size() or to_box>=boxes.size() or from_box==to_box: return false
	if not boxes[from_box].has(uid) or boxes[to_box].size()>=BOX_CAPACITY: return false
	boxes[from_box].erase(uid); boxes[to_box].append(uid)
	return true

func first_usable() -> NextGenPokemonIndividual:
	for uid in party:
		var p:=get_pokemon(uid)
		if p!=null and not p.state.is_egg and p.state.hp>0: return p
	return null

func snapshot() -> Dictionary:
	var records: Dictionary={}
	for uid in roster: records[uid]=roster[uid].snapshot()
	return {"roster":records,"party":party.duplicate(),"boxes":boxes.duplicate(true)}

func restore(value: Variant) -> bool:
	if not value is Dictionary or not value.get("roster") is Dictionary or not value.get("party") is Array or not value.get("boxes") is Array: return false
	if value.party.size()>PARTY_LIMIT or value.boxes.size()!=box_limit: return false
	var next_roster: Dictionary={}; var seen: Dictionary={}
	for uid in value.roster:
		if not uid is String or not value.roster[uid] is Dictionary: return false
		var pokemon:=Individual.new(catalog)
		if not pokemon.restore(value.roster[uid]) or pokemon.state.uid!=uid: return false
		next_roster[uid]=pokemon
	var next_party: Array[String]=[]; var next_boxes: Array=[]
	for uid in value.party:
		if not uid is String or not next_roster.has(uid) or seen.has(uid): return false
		seen[uid]=true; next_party.append(uid)
	for box in value.boxes:
		if not box is Array or box.size()>BOX_CAPACITY: return false
		var next_box: Array[String]=[]
		for uid in box:
			if not uid is String or not next_roster.has(uid) or seen.has(uid): return false
			seen[uid]=true; next_box.append(uid)
		next_boxes.append(next_box)
	if seen.size()!=next_roster.size() or (not next_roster.is_empty() and next_party.is_empty()): return false
	roster=next_roster; party=next_party; boxes=next_boxes
	return true
