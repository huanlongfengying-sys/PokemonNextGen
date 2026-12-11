extends RefCounted
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
## Exact native egg groups and sex constraints, shared by planning and laying.
static func gender_valid(record:Dictionary,gender:String)->bool:
	match str(record.get("gender_ratio","")):
		"Genderless": return gender=="GENDERLESS"
		"AlwaysMale": return gender=="MALE"
		"AlwaysFemale": return gender=="FEMALE"
		_: return gender in ["MALE","FEMALE"]

static func record(catalog:Dictionary,a:Dictionary)->Dictionary:
	return catalog.get("tables",{}).get("species",{}).get(str(a.get("species_id","")),{})

static func ditto(row:Dictionary)->bool:
	return "Ditto" in row.get("egg_groups",[])

static func pair_supported(catalog:Dictionary,a:Dictionary,b:Dictionary)->bool:
	var ar:=record(catalog,a); var br:=record(catalog,b)
	if ar.is_empty() or br.is_empty() or (a.has("uid") and b.has("uid") and a.uid==b.uid) or a.get("is_egg",false) or b.get("is_egg",false): return false
	if not gender_valid(ar,str(a.get("gender",""))) or not gender_valid(br,str(b.get("gender",""))): return false
	var ag:Array=ar.get("egg_groups",[]); var bg:Array=br.get("egg_groups",[])
	if "Undiscovered" in ag or "Undiscovered" in bg or "None" in ag or "None" in bg: return false
	if ditto(ar) or ditto(br): return ditto(ar)!=ditto(br)
	if not ((a.gender=="FEMALE" and b.gender=="MALE") or (a.gender=="MALE" and b.gender=="FEMALE")): return false
	for group in ag:
		if group in bg: return true
	return false

static func offspring_options(catalog:Dictionary,a:Dictionary,b:Dictionary)->Array:
	if not pair_supported(catalog,a,b): return []
	var parent:Dictionary=b if ditto(record(catalog,a)) else a if ditto(record(catalog,b)) else a if a.gender=="FEMALE" else b
	var row:=record(catalog,parent)
	var options:Array=row.get("offspring",[])
	if options.is_empty():
		var child:=Profiles.offspring(parent)
		# A baby outside the installed Kanto scope must not silently make
		# a legal family sterile. Use its first supported native founder
		# stage, not an invented species or an out-of-scope asset.
		if child=="":
			var family:String=Profiles.get_profile(parent).get("tribe_family","")
			for root in catalog.get("founder_roots",[]):
				if Profiles.get_profile({"species_id":root}).get("tribe_family","") == family:
					child=str(root);break
		if child!="":options=[child]
	var species:Dictionary=catalog.get("tables",{}).get("species",{})
	for id in options:
		if not species.has(str(id)): return []
	return options

static func offspring_supported(catalog:Dictionary,a:Dictionary,b:Dictionary={},draw:int=0)->String:
	var options:=offspring_options(catalog,a,b)
	return str(options[posmod(draw,options.size())]) if not options.is_empty() else ""

static func egg_gender(catalog:Dictionary,species_id:String,draw:int)->String:
	var row:Dictionary=catalog.get("tables",{}).get("species",{}).get(species_id,{})
	match str(row.get("gender_ratio","")):
		"Genderless": return "GENDERLESS"
		"AlwaysMale": return "MALE"
		"AlwaysFemale": return "FEMALE"
		_:
			var ratio:String=str(row.get("gender_ratio","Female50Percent"))
			var chances:Dictionary={"FemaleOneEighth":12.5,"Female25Percent":25.0,"Female50Percent":50.0,"Female75Percent":75.0,"FemaleSevenEighths":87.5,"Female12.5Percent":12.5,"Female87.5Percent":87.5}
			return "FEMALE" if float(posmod(draw,10000))/100.0<float(chances.get(ratio,50.0)) else "MALE"
