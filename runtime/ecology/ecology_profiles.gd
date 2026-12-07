extends RefCounted
const Size=preload("res://runtime/ecology/ecology_size.gd")
## Data-driven body, diet and daily rhythm for the current family. Other
## species must supply an explicit profile instead of inheriting type guesses.
const Registry=preload("res://runtime/ecology/ecology_species_registry.gd")
const FAMILY:Dictionary=Registry.PROFILES
static func get_profile(a:Dictionary)->Dictionary:
	return FAMILY.get(a.get("species_id",""),{})
static func bird(a:Dictionary)->bool:
	return get_profile(a).get("body","")=="bird"
static func rodent(a:Dictionary)->bool:
	return get_profile(a).get("behavior","")=="burrower"
static func aquatic_resident(a:Dictionary)->bool:
	return get_profile(a).get("body","")=="aquatic" and swim_depth(a)>0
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
	return str(a.get("battle_transform",{}).get("species",a.species_id))+("_shiny" if a.get("battle_transform",{}).get("shiny",a.shiny) else "")
static func clearance(a:Dictionary)->float:
	return (0.30 if a.is_egg else float(get_profile(a).get("clearance",0.0)))*Size.scale(a)
static func adult_lifespan_minutes(a:Dictionary)->int:
	var span:Array=get_profile(a).get("lifespan",[180,121])
	return (int(span[0])+posmod(int(a.personal_id),int(span[1])))*1440
static func has_part(a:Dictionary,part:String)->bool:
	return part in FAMILY.get(a.get("battle_transform",{}).get("species",a.get("species_id","")),{}).get("parts",[])
static func capability(a:Dictionary,key:String)->bool:
	if key=="dig": return bool(get_profile(a).get("dig",false)) or bool(get_profile(a).get("dig_capable",false))
	return bool(get_profile(a).get(key,false))
static func stage(a:Dictionary,kind:String)->bool:
	return get_profile(a).get("life_stage","")==kind
static func larva_ready(a:Dictionary)->bool:
	var p:=get_profile(a)
	return stage(a,"larva") and a.level>=p.evolution_level and a.reserve>=p.reserve_requirement and a.leaf_eaten>=ceili(float(p.leaf_requirement)*Size.demand(a,p))
static func name_of(id:String)->String:
	return str(FAMILY.get(id,{}).get("name",id))
static func asset_group(id:String)->String:
	return str(FAMILY.get(id.trim_suffix("_shiny"),{}).get("asset_group",""))

static func prey_for(predator:Dictionary,prey:Dictionary,threat:bool=false)->bool:
	if predator.has("containment") or prey.has("containment"): return false
	var tag:String=get_profile(prey).get("prey_tag","")
	var profile:Dictionary=get_profile(predator)
	if same_family(predator,prey) or predator.get("species_id","")==prey.get("species_id",""): return false
	if tag!="" and tag in profile.get("threat_tags" if threat else "hunt_tags",[]): return true
	if threat or profile.get("meat_diet","")!="carnivore": return false
	var food:Dictionary=get_profile(prey)
	if not bool(food.get("mobile",false)): return false
	if aquatic_resident(predator)!=aquatic_resident(prey): return false
	return int(food.get("native_weight_hg",0))>0 and int(food.native_weight_hg)*2<=int(profile.get("native_weight_hg",0)) and str(food.get("life_stage","")) not in ["pupa","egg"]
static func hunts(a:Dictionary)->bool:
	return not get_profile(a).get("hunt_tags",[]).is_empty() or get_profile(a).get("meat_diet","")=="carnivore"
