extends SceneTree
## Stage B intake validation, not ecology runtime admission.
const Catalog=preload("res://runtime/pokemon_catalog.gd")
const Individual=preload("res://runtime/pokemon_individual.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_catalog.json"))
	var manifest:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_asset_manifest.json"))
	if not data is Dictionary or not manifest is Dictionary:
		print("FAIL missing prepared inputs"); quit(1); return
	var catalog:=Catalog.new(); catalog.tables=data.tables
	var rng:=RandomNumberGenerator.new(); rng.seed=151
	var created:=0; var art:=0; var cries:=0; var bad:Array=[]
	for species in data.tables.species:
		var individual:=Individual.new(catalog)
		if individual.create(species,5,"kanto-intake:"+species,rng) and individual.validate(individual.state): created+=1
		else: bad.append("individual:"+species)
		for variant in ["normal","shiny"]:
			var path:String=manifest.species[species][variant].path
			var image:=Image.new()
			if image.load(ProjectSettings.globalize_path(path))==OK and image.get_width()==256 and image.get_height()==256: art+=1
			else: bad.append("art:"+species+":"+variant)
		var cry_path:String=manifest.species[species].cry.path
		var file:=FileAccess.open(cry_path,FileAccess.READ)
		if file!=null and file.get_buffer(4).get_string_from_ascii()=="OggS": cries+=1
		else: bad.append("cry:"+species)
	var ok:bool=created==151 and art==302 and cries==151 and bad.is_empty()
	print("KANTO_INTAKE ",JSON.stringify({"pass":ok,"native_individuals":created,"walking_sheets":art,"cries":cries,"bad":bad}))
	quit(0 if ok else 1)
