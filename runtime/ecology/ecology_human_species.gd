extends RefCounted
## Extension species, deliberately excluded from the 151-species Kanto founder
## inventory. Values are provisional gameplay balance, not real-world biology.
const ID="HUMAN"
# Accelerated game clock, consistent with the existing city founder age.
const MATURITY:=2880
const FAMILY_WAIT:=4320
const FAMILY_INTERVAL:=7200
static func child(a:Dictionary)->bool:
	return a.get("species_id","")==ID and not a.get("player_avatar",false) and a.get("parents",[]).size()==2 and int(a.get("age",0))<MATURITY
static func growth(a:Dictionary)->float:
	if not child(a):return 1.0
	return lerpf(0.45,1.0,float(int(a.age/120)*120)/MATURITY)
const PROFILE={"name":"人类","stage":"成年","body":"biped","scale":1.0,"diet":"fruit","edible_seed":true,"meal":8,"hunger_rate":0.35,"thirst_rate":0.50,"activity_energy_rate":0.24,"fly":false,"climb":false,"swim":false,"mobile":true,"nocturnal_rest":true,"tribe_family":"human","parts":["hand","foot","mouth","body"],"volume":[12,10,22],"projection":[30,40,240],"clearance":0.50,"meat":[0.45,100],"offspring":"","lifespan":[21900,7300],"life_stage":"adult","energy_policy":"learned","innate_energy":["NORMAL","FIGHTING"],"techniques":["part_contact"],"surface_swim":true,"asset_group":"","swim_depth":0,"dive_depth":0,"behavior":"general","initial_level":10,"shelter":"ground","legacy_tackle":false,"birth_minutes":1440,"pollinates":false,"shore_offset":false,"prey_tag":"","hunt_tags":[],"cave_refuge":false,"grass_play":true,"warn_delay":15,"threat_tags":[],"thermal":{"optimum":37.0,"ambient_weight":0.2,"exchange":0.04,"tolerance":6.0,"speed_deadband":3.0},"respiration":{"medium":"air","reserve_ticks":1200},"metabolism":{"residue_per_unit":{"leaf":350,"seed":400,"nectar":100,"water":80,"meat":200},"deposit_threshold":2000,"susceptibility":1.0},"native_gender_ratio":"Female50Percent","native_egg_groups":["Undiscovered"],"native_offspring_options":[],"native_height_dm":17,"native_weight_hg":650,"social_mode":"loose","territoriality":15,"range_radius":0,"contact_bounds":[[30,40],[30,40],[30,40],[30,40]]}
const RECORD={"id":"HUMAN","species":"HUMAN","form":0,"real_name":"人类","types":["NORMAL","FIGHTING"],"base_stats":{"HP":70,"ATTACK":50,"DEFENSE":50,"SPECIAL_ATTACK":40,"SPECIAL_DEFENSE":50,"SPEED":50},"evs":{"HP":0,"ATTACK":0,"DEFENSE":0,"SPECIAL_ATTACK":0,"SPECIAL_DEFENSE":0,"SPEED":0},"base_exp":60,"growth_rate":"Medium","gender_ratio":"Female50Percent","catch_rate":45,"happiness":70,"moves":[[1,"TACKLE"]],"tutor_moves":[],"egg_moves":[],"abilities":["RUNAWAY"],"hidden_abilities":[],"wild_item_common":[],"wild_item_uncommon":[],"wild_item_rare":[],"egg_groups":["Undiscovered"],"hatch_steps":0,"offspring":[],"evolutions":[],"height":17,"weight":650,"flags":[],"color":"Brown","shape":"Bipedal","habitat":"Urban","generation":0}
static func install(catalog)->bool:
	if not catalog.has_record("abilities","RUNAWAY") or not catalog.has_record("moves","TACKLE"):return false
	catalog.tables.species[ID]=RECORD.duplicate(true)
	# Reserve the future item policy without creating an item or an alternate
	# capture/containment implementation.
	catalog.tables.species[ID].required_capture_ball="HUMANBALL"
	return true
