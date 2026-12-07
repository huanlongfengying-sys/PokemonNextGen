extends RefCounted
## Two alternating snapshots: never replace the last known good slot.
## A temporary file is not a committed snapshot. Checksums detect damaged writes.
const FORMAL_PATH:="user://nextgen_kanto_formal_v3.json"
var base: String
var revision := 0
var active_slot := ""

func _init(path: String) -> void:
	base = path

func has_history() -> bool:
	if base!=FORMAL_PATH: return false
	return FileAccess.file_exists(base) or FileAccess.file_exists(base+".a") or FileAccess.file_exists(base+".b")

## Copy each original byte stream before a release migration can replace a slot.
## The content hash makes repeated launches idempotent and retains distinct
## historical slot contents instead of overwriting an earlier backup.
func preserve_originals() -> Dictionary:
	if base!=FORMAL_PATH: return {"ok":false,"reason":"formal journal only"}
	var copies:Dictionary={}
	for suffix in ["", ".a", ".b"]:
		var source:String=base+str(suffix)
		if not FileAccess.file_exists(source): continue
		var input:=FileAccess.open(source,FileAccess.READ)
		if input==null: return {"ok":false,"path":source}
		var original:=input.get_buffer(input.get_length())
		var read_error:=input.get_error()
		input.close()
		if read_error!=OK and read_error!=ERR_FILE_EOF: return {"ok":false,"path":source}
		var source_hash:String=FileAccess.get_sha256(source)
		if source_hash.is_empty(): return {"ok":false,"path":source}
		var backup:String=source+".pre_kanto_"+source_hash
		if FileAccess.file_exists(backup):
			if FileAccess.get_file_as_bytes(backup)!=original: return {"ok":false,"path":source}
		else:
			var temp:String=backup+".tmp"
			var output:=FileAccess.open(temp,FileAccess.WRITE)
			if output==null: return {"ok":false,"path":source}
			output.store_buffer(original)
			output.flush()
			var write_error:=output.get_error()
			output.close()
			if write_error!=OK or FileAccess.get_file_as_bytes(temp)!=original: return {"ok":false,"path":source}
			if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(backup))!=OK: return {"ok":false,"path":source}
		if FileAccess.get_file_as_bytes(backup)!=original or FileAccess.get_file_as_bytes(source)!=original or FileAccess.get_sha256(backup)!=source_hash: return {"ok":false,"path":source}
		copies[source]={"backup":backup,"sha256":source_hash}
	return {"ok":true,"files":copies}

func parse(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text)==OK else null

func candidates() -> Array:
	if base!=FORMAL_PATH: return []
	var result: Array = []
	for slot in ["a","b"]:
		var path := base+"."+str(slot)
		if not FileAccess.file_exists(path): continue
		var envelope: Variant = parse(FileAccess.get_file_as_string(path))
		if not envelope is Dictionary or envelope.get("format") != 1: continue
		var payload: Variant = envelope.get("payload")
		if not payload is String or payload.sha256_text()!=envelope.get("sha256"): continue
		var body: Variant = parse(payload)
		if not body is Dictionary or not body.get("state") is Dictionary: continue
		var rev: Variant = body.get("revision",0)
		if not (rev is int or rev is float) or rev<1 or rev!=floor(float(rev)): continue
		result.append({"slot":slot,"revision":int(body.revision),"state":body.state})
	result.sort_custom(func(a,b): return a.revision>b.revision)
	# Read the earlier prototype's F5 save without overwriting it.
	if FileAccess.file_exists(base):
		var old: Variant = parse(FileAccess.get_file_as_string(base))
		if old is Dictionary: result.append({"slot":"","revision":0,"state":old})
	return result

func adopt(candidate: Dictionary) -> void:
	active_slot = str(candidate.slot)
	revision = int(candidate.revision)

func commit(state: Dictionary) -> bool:
	if base!=FORMAL_PATH: return false
	if not state.get("ecology") is Dictionary or state.ecology.get("test_profile","")!="kanto_large_v3": return false
	var slot := "b" if active_slot=="a" else "a"
	var final := base+"."+slot
	var temp := final+".tmp"
	var payload := JSON.stringify({"revision":revision+1,"state":state})
	var encoded := JSON.stringify({"format":1,"payload":payload,"sha256":payload.sha256_text()})
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file==null: return false
	file.store_string(encoded)
	file.flush()
	var err := file.get_error()
	file.close()
	if err!=OK or FileAccess.get_file_as_string(temp)!=encoded: return false
	# Only remove the inactive slot. Interrupted writes cannot destroy the active slot.
	if FileAccess.file_exists(final) and DirAccess.remove_absolute(ProjectSettings.globalize_path(final))!=OK: return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(final))!=OK: return false
	revision+=1
	active_slot=slot
	return true
