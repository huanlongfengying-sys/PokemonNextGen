extends RefCounted
const Catalog=preload("res://runtime/pokemon_catalog.gd")
const Program=preload("res://runtime/ecology/ecology_skill_program.gd")
## Pure source extraction. A hint is NOT an available runtime executor.
static func move_seed(row:Dictionary)->Dictionary:
	var flags:Array=row.get("flags",[])
	var code:String=str(row.get("function_code",""))
	var hints:Array=[]
	if "Contact" in flags: hints.append("physical_contact")
	if code.begins_with("LowerTargetSpeed"): hints.append("speed_control")
	if code.begins_with("RaiseUser"): hints.append("self_enhancement")
	if "Bomb" in flags: hints.append("projectile_hint")
	if "Sound" in flags: hints.append("sound_hint")
	if row.id=="STRINGSHOT": hints.append("silk_thread")
	if row.id=="ELECTROWEB": hints.append("net_shape")
	return {"id":row.id,"name":str(row.get("real_name",row.id)),"type":str(row.get("type","")),"category":int(row.get("category",-1)),"power":int(row.get("base_damage",0)),"target":str(row.get("target","")),"function":code,"flags":flags.duplicate(),"hints":hints,"executor":Program.FORMS.get(row.id,"irrigation" if row.id=="WATERGUN" else "excavation" if row.id=="DIG" else "")}
static func extract(root:String=Catalog.ROOT)->Dictionary:
	var path:=root.path_join("moves.dat.json")
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary: return {}
	var moves:Variant=Catalog.decode(raw.get("data"))
	if not moves is Dictionary: return {}
	var out:Dictionary={}
	for key in moves:
		var row:Variant=moves[key]
		if not row is Dictionary or not row.get("id") is String: continue
		if out.has(row.id): return {}
		out[row.id]=move_seed(row)
	return {"schema":1,"source_sha256":FileAccess.get_sha256(path),"moves":out}
