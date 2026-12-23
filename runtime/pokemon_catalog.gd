class_name NextGenPokemonCatalog
extends RefCounted
## Explicitly loaded catalog; never initializes from the scene tree.
const ROOT := "res://imported_database_v2/database/"
const TABLES := ["species","moves","items","abilities","types"]
const STATS := ["HP","ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]
var tables: Dictionary = {}
var last_error := ""

static func decode(v: Variant) -> Variant:
	if v is Array:
		var a: Array = []
		for x in v: a.append(decode(x))
		return a
	if v is Dictionary:
		if v.has("$symbol"): return str(v["$symbol"])
		if v.has("$hash"):
			var h: Dictionary = {}
			for row in v["$hash"]:
				var key: Variant = decode(row[0])
				if key is Array or key is Dictionary: key = JSON.stringify(key)
				h[key] = decode(row[1])
			return h
		var out: Dictionary = {}
		for key in v: out[key] = decode(v[key])
		return out
	return v

func load_catalog(root: String = ROOT) -> bool:
	var result: Dictionary = {}
	for name in TABLES:
		var path := root.path_join(name+".dat.json")
		if not FileAccess.file_exists(path):
			last_error = "Missing catalog: "+name
			return false
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
			last_error = "Invalid catalog: "+name
			return false
		var data: Variant = decode(parser.data.get("data"))
		if not data is Dictionary or data.is_empty():
			last_error = "Empty catalog: "+name
			return false
		var indexed: Dictionary = {}
		for key in data:
			var row: Variant = data[key]
			if not row is Dictionary or not row.has("id"): continue
			var id := str(row.id)
			if indexed.has(id) and indexed[id]!=row:
				last_error="Conflicting exact ID: "+name+"/"+id
				return false
			indexed[id]=row
		if indexed.is_empty(): return false
		result[name]=indexed
	tables=result
	if has_meta("recordable_machine_index"):remove_meta("recordable_machine_index")
	last_error=""
	return true

func get_record(table: String, id: String) -> Dictionary:
	return tables.get(table,{}).get(id,{})

func exact_species(base_id: String, form: int) -> Dictionary:
	for row in tables.get("species",{}).values():
		if str(row.get("species",""))==base_id and int(row.get("form",0))==form: return row
	return {}

func has_record(table: String, id: String) -> bool:
	return not get_record(table,id).is_empty()

func display_name(table: String, id: String) -> String:
	return str(get_record(table,id).get("real_name",id))
