extends RefCounted
const Size=preload("res://runtime/ecology/ecology_size.gd")
## Data-driven body, diet and daily rhythm for the current family. Other
## species must supply an explicit profile instead of inheriting type guesses.
const Registry=preload("res://runtime/ecology/ecology_species_registry.gd")
const FAMILY:Dictionary=Registry.PROFILES
const HumanSpecies=preload("res://runtime/ecology/ecology_human_species.gd")
static func supports_species(id:String)->bool:
	return id==HumanSpecies.ID or FAMILY.has(id)
static func declaration(id:String)->Dictionary:
	return HumanSpecies.PROFILE if id==HumanSpecies.ID else FAMILY.get(id,{})
static func get_profile(a:Dictionary)->Dictionary:
	if preload("res://runtime/ecology/ecology_human_skill.gd").is_actor(a):return preload("res://runtime/ecology/ecology_human_skill.gd").profile(a)
	if a.get("species_id","")=="HUMAN":
		var p:Dictionary=HumanSpecies.PROFILE.duplicate()
		p.techniques=["part_contact"]
		p.innate_energy=["NORMAL","FIGHTING"]
		p.surface_swim=true
		return p
	var original:=declaration(a.get("species_id",""))
	var parts:Dictionary=a.get("body_shape",{}).get("parts",{})
	if parts.is_empty():return original
	var p:=original.duplicate()
	p.parts=p.get("parts",[]).duplicate()
	p.part_counts={}
	for part in parts:
		if part not in p.parts:p.parts.append(part)
		p.part_counts[part]=int(parts[part][0])
	if shape_lift(a,original):p.fly=true
	return p
## Lift is derived from a paid body's supporting area versus its mass.
## Merely declaring a wing does not grant an unrestricted flight flag.
static func shape_lift(a:Dictionary,profile:Dictionary)->bool:
	var wing:Array=a.get("body_shape",{}).get("parts",{}).get("wing",[])
	if wing.size()!=2 or int(wing[0])<2 or not profile.get("mobile",false):return false
	var load:=maxf(0.1,float(profile.get("native_weight_hg",60))/10.0)*Size.mass_ratio(a,profile)
	return Size.support_capacity(a,"wing",3.0)>=load
static func temporary_lift(a:Dictionary)->bool:
	if not a.has("body_shape"):return false
	var p:=declaration(a.get("species_id",""))
	return not p.get("fly",false) and shape_lift(a,p)
static func bird(a:Dictionary)->bool:
	return get_profile(a).get("body","")=="bird"
static func rodent(a:Dictionary)->bool:
	return get_profile(a).get("behavior","")=="burrower"
static func aquatic_resident(a:Dictionary,p:Dictionary={})->bool:
	if p.is_empty():p=get_profile(a)
	return p.get("body","")=="aquatic" and int(p.get("swim_depth",0))>0
static func swim_depth(a:Dictionary)->int:
	# Explicit ecological capabilities, not inferred from a Pokemon's type.
	return int(get_profile(a).get("swim_depth",0))
static func dive_depth(a:Dictionary)->float:
	return float(get_profile(a).get("dive_depth",0))
static func same_family(a:Dictionary,b:Dictionary)->bool:
	return get_profile(a).get("tribe_family","")!="" and get_profile(a).get("tribe_family","")==get_profile(b).get("tribe_family","")
static func social_mode(a:Dictionary)->String:
	return str(get_profile(a).get("social_mode","loose"))
static func solitary(a:Dictionary)->bool:
	return social_mode(a)=="solitary" or (social_mode(a) in ["pack","family"] and a.get("nature","")=="LONELY" and posmod(hash(str(int(a.get("personal_id",0)))+":solitary"),100)<35)
static func territoriality(a:Dictionary)->float:
	return float(get_profile(a).get("territoriality",15))/100.0
static func offspring(a:Dictionary)->String:
	return str(get_profile(a).get("offspring",""))
static func flies(a:Dictionary)->bool:
	return bool(get_profile(a).get("fly",false)) and not a.is_egg
static func hovers(a:Dictionary)->bool:
	return capability(a,"hover") and not a.get("is_egg",false)
static func air_support(a:Dictionary)->bool:
	return flies(a) or hovers(a)
static func digs(a:Dictionary)->bool:
	return capability(a,"dig")
static func airborne(a:Dictionary)->bool:
	if not air_support(a) or not a.alive or int(a.hp)<=0 or a.attached!="": return false
	if a.has("space_airborne"): return bool(a.space_airborne)
	if not flies(a): return false
	return a.activity in ["fly","seek_play","chase","aerial_show","play_flight","dance","emerge","takeoff","race_fly","glide","dive","pull_up","formation_fly"]
static func mobile(a:Dictionary)->bool:
	return biological_mobile(a) and not a.has("underground")
static func biological_mobile(a:Dictionary)->bool:
	return not a.has("containment") and bool(get_profile(a).get("mobile",false)) and not a.is_egg and a.alive and int(a.hp)>0
static func asset(a:Dictionary)->String:
	if a.get("battle_transform",{}).get("species",a.species_id)==HumanSpecies.ID:return "player"
	return str(a.get("battle_transform",{}).get("species",a.species_id))+("_shiny" if a.get("battle_transform",{}).get("shiny",a.shiny) else "")
static func clearance(a:Dictionary)->float:
	return (0.30 if a.is_egg else float(get_profile(a).get("clearance",0.0)))*Size.scale(a)
static func adult_lifespan_minutes(a:Dictionary)->int:
	var span:Array=get_profile(a).get("lifespan",[180,121])
	return (int(span[0])+posmod(int(a.personal_id),int(span[1])))*1440
static func has_part(a:Dictionary,part:String)->bool:
	if preload("res://runtime/ecology/ecology_human_skill.gd").is_actor(a):return part in get_profile(a).parts
	return a.get("body_shape",{}).get("parts",{}).has(part) or part in declaration(a.get("battle_transform",{}).get("species",a.get("species_id",""))).get("parts",[])
# Low-energy soft vegetation/root fallback; berries remain universal.
# These families are modeled as flexible plant/omnivore feeders, not
# every Pokemon or every carnivore. Root/leaf reserves are real grass stock.
const SOFT_PLANT_FAMILIES=["diglett","rattata","sandshrew","eevee","clefairy","jigglypuff","mankey","lickitung","paras","bulbasaur","squirtle","tangela","oddish","bellsprout","exeggcute"]
static func grass_nutrition(a:Dictionary,p:Dictionary={})->float:
	if p.is_empty():p=get_profile(a)
	if p.get("body","")=="aquatic" or p.get("meat_diet","")=="carnivore":return 0.0
	if p.get("diet","")=="grass" or p.get("diet","")=="tree" and p.get("grazes",false):return 3.0
	return 2.0 if p.get("tribe_family","") in SOFT_PLANT_FAMILIES and p.get("diet","") in ["tree","seed","fruit","root_light"] else 0.0
static func capability(a:Dictionary,key:String)->bool:
	if key=="grazes":return grass_nutrition(a)>0.0
	if key=="dig": return bool(get_profile(a).get("dig",false)) or bool(get_profile(a).get("dig_capable",false))
	return bool(get_profile(a).get(key,false))
static func stage(a:Dictionary,kind:String)->bool:
	return get_profile(a).get("life_stage","")==kind
static func larva_ready(a:Dictionary)->bool:
	var p:=get_profile(a)
	return stage(a,"larva") and a.level>=p.evolution_level and a.reserve>=p.reserve_requirement and a.leaf_eaten>=ceili(float(p.leaf_requirement)*Size.demand(a,p))
static var localized_names:Dictionary={}
static func name_of(id:String)->String:
	if id==HumanSpecies.ID:return "人类"
	if localized_names.is_empty():
		var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_catalog.json"))
		if raw is Dictionary:
			for key in raw.get("tables",{}).get("species",{}):
				var row:Dictionary=raw.tables.species[key]
				localized_names[key]=str(row.get("real_name",key))
	return str(localized_names.get(id,localized_names.get(id.trim_suffix("_shiny"),declaration(id).get("name",id))))
static func asset_group(id:String)->String:
	return str(FAMILY.get(id.trim_suffix("_shiny"),{}).get("asset_group",""))

# Physical composition, not elemental type. Unlisted living bodies keep
# their original organic yield; later species can declare body_material.
const BODY_MATERIAL={"MAGNEMITE":"metal","MAGNETON":"metal","MAGNEZONE":"metal","VOLTORB":"metal","ELECTRODE":"metal","GEODUDE":"stone","GRAVELER":"stone","GOLEM":"stone","ONIX":"stone","STEELIX":"metal","GRIMER":"sludge","MUK":"sludge","GASTLY":"none","HAUNTER":"none","GENGAR":"none","PORYGON":"none"}
static func body_material(a:Dictionary)->String:
	if a.has("projection"):return "none"
	return str(get_profile(a).get("body_material",BODY_MATERIAL.get(a.get("species_id",""),"organic")))

static func egg_food(predator:Dictionary,prey:Dictionary)->bool:
	return prey.get("is_egg",false) and prey_for(predator,prey)
# The two modes share one pair of live profiles. Defense may request their
# union without evaluating the same anatomy and diet twice.
static func prey_for(predator:Dictionary,prey:Dictionary,threat:bool=false,include_hunt:bool=false)->bool:
	if predator.has("containment") or prey.has("containment"):return false
	if predator.get("uid","")!="" and predator.get("uid")==prey.get("uid",""):return false
	var profile:=get_profile(predator);var food:=get_profile(prey)
	var tag:String=food.get("prey_tag","")
	var family:String=profile.get("tribe_family","")
	if threat and not (family!="" and family==food.get("tribe_family","")) and predator.get("species_id","")!=prey.get("species_id","") and tag!="" and tag in profile.get("threat_tags",[]):return true
	if threat and not include_hunt:return false
	if prey.has("projection") or str(food.get("body_material",BODY_MATERIAL.get(prey.get("species_id",""),"organic")))!="organic":return false
	if prey.get("is_egg",false):
		return not predator.get("is_egg",false) and predator.get("uid","")!=prey.get("uid","") and (profile.get("meat_diet","") in ["carnivore","omnivore"] or not profile.get("hunt_tags",[]).is_empty())
	if tag!="" and tag in profile.get("hunt_tags",[]):return true
	if profile.get("meat_diet","")!="carnivore":return false
	if (profile.get("body","")=="aquatic" and int(profile.get("swim_depth",0))>0)!=(food.get("body","")=="aquatic" and int(food.get("swim_depth",0))>0):return false
	var prey_mass:=float(food.get("native_weight_hg",0))*Size.mass_ratio(prey,food)
	var hunter_mass:=float(profile.get("native_weight_hg",0))*Size.mass_ratio(predator,profile)
	return prey_mass>0 and prey_mass<=hunter_mass*0.5
static func hunts(a:Dictionary)->bool:
	var p:=get_profile(a)
	return not p.get("hunt_tags",[]).is_empty() or p.get("meat_diet","")=="carnivore"
