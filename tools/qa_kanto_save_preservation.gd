extends SceneTree
const Save=preload("res://runtime/realtime_save.gd")
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func write_bytes(path:String,bytes:PackedByteArray)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null: return
	f.store_buffer(bytes); f.close()
func run()->void:
	var base:="res://.codex-maker/qa_kanto_save_preservation_"+str(Time.get_ticks_usec())+".json"
	var originals:Dictionary={}
	for suffix in ["", ".a", ".b"]:
		var bytes:=PackedByteArray([0,1,2,255,13,10])
		bytes.append_array(suffix.to_utf8_buffer())
		write_bytes(base+suffix,bytes)
		originals[base+suffix]=bytes
	var save:=Save.new(base)
	var first:Dictionary=save.preserve_originals()
	check(first.get("ok",false) and first.get("files",{}).size()==3,"all three original byte streams preserved")
	for source in originals:
		var record:Dictionary=first.get("files",{}).get(source,{})
		check(not record.is_empty() and FileAccess.get_file_as_bytes(record.backup)==originals[source] and record.sha256==FileAccess.get_sha256(source),"backup bytes and hash "+source.get_extension())
	var again:Dictionary=save.preserve_originals()
	check(again.get("ok",false) and again.get("files",{}).size()==3,"backup is idempotent")
	check(save.commit({"schema":2,"sample":true}),"alternating save commit after backup")
	for source in originals:
		var record:Dictionary=first.files[source]
		check(FileAccess.get_file_as_bytes(record.backup)==originals[source],"backup survives slot replacement "+source.get_extension())
	print("KANTO_SAVE_PRESERVATION failed=",failures)
	quit(0 if failures.is_empty() else 1)
