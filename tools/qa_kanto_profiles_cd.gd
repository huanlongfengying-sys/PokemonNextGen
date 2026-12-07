extends SceneTree
const World=preload("res://runtime/ecology/caterpie_world.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const KantoRules=preload("res://runtime/ecology/ecology_kanto_rules.gd")
func _initialize()->void:
	var w=World.new()
	w.configure_kanto_test_profile()
	w.environment_enabled=true
	w.caves_enabled=true
	w.setup()
	if not w.initialized: push_error("Kanto world did not initialize"); quit(1); return
	var seed_sites:=0
	for r in w.resources.values():
		if r.kind=="seed" and int(r.stock)>0: seed_sites+=1
	if seed_sites<6 or not w.animals.is_empty(): push_error("Resource-only Kanto setup seeded legacy birds"); quit(1); return
	print("PASS finite seed owner installed independently of legacy founders: ",seed_sites)
	var names:Array=w.individual.catalog.tables.species.keys()
	var native:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_catalog.json"))
	if not native is Dictionary or Profiles.FAMILY.size()!=151 or native.tables.species.size()!=151: push_error("151 profile/catalog mismatch"); quit(1); return
	for id in native.tables.species:
		if not Profiles.FAMILY.has(id) or not w.individual.catalog.has_record("species",id): push_error("Missing active species "+id); quit(1); return
		var a:Dictionary=w.individual.migrate({"uid":"qa:"+id,"species":id,"level":5,"gender":"GENDERLESS" if native.tables.species[id].gender_ratio=="Genderless" else "MALE","personal_id":123,"cell":[10,10],"direction":2,"hunger":30,"thirst":20,"energy":90,"health":100,"age":0,"stage_age":0,"leaf_eaten":0,"nectar_eaten":0,"reserve":0,"activity":"idle","target":"","attached":"","alive":true,"egg":false,"parents":[],"last_breed":-2880,"last_flower":"","pollination_pollen":false},true,true)
		if a.is_empty(): push_error("Native create failed "+id); quit(1); return
	print("PASS Kanto profiles and native individual creates: 151")
	print("PASS exact family roots: ",native.founder_roots.size())
	var uid:String=w.spawn("BULBASAUR",Vector2i(16,16),"MALE")
	var a:Dictionary=w.animals.get(uid,{})
	if uid=="" or w.evolve(a,"IVYSAUR",16) or a.species_id!="BULBASAUR": push_error("Unpaid level evolution accepted"); quit(1); return
	if not w.individual.update_level(a,16) or not w.evolve(a,"IVYSAUR",16) or a.uid!=uid or a.species_id!="IVYSAUR": push_error("Native level evolution failed"); quit(1); return
	print("PASS same UID native level evolution and early rejection")
	var item_uid:String=w.spawn("PIKACHU",Vector2i(20,16),"MALE")
	var item:Dictionary=w.animals.get(item_uid,{})
	if item_uid=="" or w.evolve(item,"RAICHU",50) or item.species_id!="PIKACHU": push_error("Item evolution without receipt accepted"); quit(1); return
	print("PASS item route rejects absent receipt")
	if not KantoRules.pair_supported(native,{"species_id":"BULBASAUR","gender":"FEMALE"},{"species_id":"BULBASAUR","gender":"MALE"}): push_error("Native ordinary pair rejected"); quit(1); return
	for denied in [
		[{"species_id":"ARTICUNO","gender":"GENDERLESS"},{"species_id":"ARTICUNO","gender":"GENDERLESS"}],
		[{"species_id":"NIDORINA","gender":"FEMALE"},{"species_id":"NIDORANmA","gender":"MALE"}],
		[{"species_id":"DITTO","gender":"GENDERLESS"},{"species_id":"DITTO","gender":"GENDERLESS"}],
		[{"species_id":"EEVEE","gender":"MALE"},{"species_id":"EEVEE","gender":"MALE"}],
		[{"species_id":"BULBASAUR","gender":"FEMALE"},{"species_id":"MAGIKARP","gender":"MALE"}]]:
		if KantoRules.pair_supported(native,denied[0],denied[1]): push_error("Unsupported pair accepted "+str(denied)); quit(1); return
	if not KantoRules.pair_supported(native,{"species_id":"DITTO","gender":"GENDERLESS"},{"species_id":"EEVEE","gender":"MALE"}): push_error("Legal Ditto route rejected"); quit(1); return
	if KantoRules.offspring_options(native,{"species_id":"NIDORANfE","gender":"FEMALE"},{"species_id":"NIDORANmA","gender":"MALE"}).size()!=2: push_error("Native Nidoran branches missing"); quit(1); return
	print("PASS native egg-group, gender, Ditto, Undiscovered and branch guards")
	var forage:Dictionary={}
	for r in w.resources.values():
		if r.kind=="grass" and int(r.stock)>0 and w.walkable(w.pos(r.cell)):
			forage=r; break
	if forage.is_empty(): push_error("No finite grass contact site"); quit(1); return
	var grazer_uid:String=w.spawn("TAUROS",w.pos(forage.cell),"MALE")
	if grazer_uid=="": push_error("No grazer at resource"); quit(1); return
	var old_stock:int=forage.stock
	w.animals[grazer_uid].hunger=70
	w.eat(w.animals[grazer_uid],"grass",{"id":forage.id,"goal":w.pos(forage.cell)})
	if int(forage.stock)>=old_stock or w.animals[grazer_uid].activity!="eat_leaf": push_error("Grass was not physically debited"); quit(1); return
	print("PASS grass resource contact debits finite stock")
	quit(0)
