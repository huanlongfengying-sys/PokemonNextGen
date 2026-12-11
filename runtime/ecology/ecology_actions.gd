extends RefCounted
## Presentation-only action vocabulary. Never awards resources or changes HP.
## Distinct clips use body pose, direction, displacement and timed secondary FX.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Primitives=preload("res://runtime/ecology/ecology_pose_primitives.gd")
const TASK_NAMES={"leaf_push":"推叶","leaf_toss":"抛叶","leaf_pick":"拾叶","leaf_balance":"顶叶平衡","leaf_carry":"搬运落叶","leaf_collect":"收集巢材","nest_deposit":"放下巢材","flower_watch":"赏花","pond_watch":"观水","branch_rest":"枝上小憩","dawn_watch":"观晨光","stretching":"舒展身体","solo_call":"独自鸣叫","call":"鸣叫","answer":"应答","listen":"倾听","scent_trail":"循花香探索","scent_check":"辨认花香","tree_circuit":"树间巡游","branch_step":"攀枝","shore_walk":"岸边巡游","shore_step":"沿岸爬行","glide_course":"滑翔路线","glide":"滑翔","dive_course":"俯冲练习","dive":"俯冲","pull_up":"拉升","obstacle_course":"绕树路线","obstacle_step":"绕障爬行","mirror_game":"模仿游戏","mirror_bow":"模仿俯身","mirror_twist":"模仿转身","call_response":"鸣叫应答","formation_flight":"编队飞行","formation_fly":"保持队形","leaf_pass":"传递落叶","leaf_receive":"接叶","splash_game":"同伴戏水","splash":"溅水","nest_build":"构筑巢穴"}
const CLIPS={"absorb_charge":[1.1,"center","spark",8],"absorb_gas":[1.15,"mouth","air",6],"absorb_life_energy":[1.2,"mouth","air",5],"absorb_root_light":[1.5,"center","spark",5],"absorb_fruit":[0.95,"mouth","leaf",4],"eat_meat":[0.95,"mouth","dust",3],"eat_waste":[0.95,"mouth","",0],
	"swim":[0.65,"foot","water",7],"hover":[0.65,"center","",0],"water_dive":[0.85,"center","water",6],"rock_climb":[0.8,"foot","dust",4],
	"rest":[1.3,"center","",0],"crawl":[0.48,"foot","dust",4],"fly":[0.55,"wing","air",4],"climb":[0.8,"foot","leaf",7],"land":[0.7,"foot","dust",7],"takeoff":[0.65,"wing","air",7],
	"eat_seed":[0.8,"mouth","leaf",4],"feed_chick":[0.95,"mouth","heart",4],"eat_leaf":[0.8,"mouth","leaf",9],"nectar":[0.9,"mouth","nectar",8],"drink":[0.9,"mouth","water",8],"sleep":[1.8,"center","air",3],"wake":[0.65,"center","spark",5],"groom":[1.2,"center","dust",9],"spin":[1.25,"mouth","silk",12],"pupa":[1.8,"center","air",2],"emerge":[1.3,"wing","spark",15],"hatch":[1.2,"center","spark",12],
	"dance":[1.2,"center","music",8],"hop":[0.85,"foot","dust",7],"roll":[0.95,"foot","leaf",9],"sunbathe":[1.5,"center","spark",3],"sniff":[1.1,"mouth","nectar",5],"observe":[1.1,"center","question",4],"aerial_show":[1.3,"wing","air",8],"watch":[1.2,"center","question",3],"chat":[0.95,"mouth","heart",5],"chase":[0.48,"foot","dust",6],"play_crawl":[0.8,"foot","music",8],"play_flight":[0.9,"wing","music",8],"seek_play":[0.5,"foot","dust",4],"play_leaf":[1.05,"mouth","leaf",8],"startle":[0.65,"center","question",7],"sad":[1.3,"center","water",4],"tired":[1.1,"center","air",3],"happy":[0.85,"center","music",7],"hurt":[0.6,"hit","impact",12],"knockdown":[0.9,"hit","dust",12],"dead":[1.2,"center","dust",8],"lunge":[0.8,"mouth","impact",10],"slash":[0.8,"hit","impact",12],"fatal_hit":[1.1,"hit","impact",22]}
const EXTRA={"courtship":[1.6,"wing","heart",10],"hide":[1.0,"foot","leaf",8],"play_water":[0.85,"foot","water",13],"bathe":[1.2,"center","water",14],"companion":[1.5,"center","heart",4],"pupa_sense":[1.0,"center","question",3],"pupa_rest":[1.8,"center","air",3],"pupa_react":[0.7,"center","question",5],"egg":[1.2,"center","spark",2],"stretch":[0.9,"center","spark",4],"greet":[0.8,"mouth","heart",5],"flinch":[0.4,"hit","impact",6],"shake":[0.8,"center","dust",8],"search_failed":[1.25,"center","question",3]}
const COLORS={"dust":"bca88b","air":"c9e6df","leaf":"85b756","nectar":"f8d46c","water":"83d3f4","silk":"f8f6e4","spark":"f8f5c9","music":"e8b8e9","question":"c6d8f5","heart":"f2a4ac","impact":"c16b66"}
const GAMES={"game_ready":[0.8,"foot","dust",5],"game_search":[1.0,"mouth","leaf",7],"game_found":[1.0,"center","music",9],"race_run":[0.42,"foot","dust",8],"race_fly":[0.42,"wing","air",8],"nest_build":[1.35,"mouth","leaf",7],"bite":[0.8,"mouth","",0],"gust":[0.8,"wing","",0],"guard":[0.8,"center","",0],"silk_cast":[0.8,"mouth","",0],"corpse":[1.0,"center","",0]}
const TASKS={"leaf_push":[0.85,"mouth","leaf",3],"leaf_toss":[1.05,"mouth","leaf",4],"leaf_pick":[0.75,"mouth","",0],"leaf_balance":[1.4,"center","",0],"leaf_carry":[0.7,"foot","dust",2],"nest_deposit":[1.1,"mouth","leaf",4],"flower_watch":[1.5,"mouth","",0],"pond_watch":[1.6,"center","",0],"branch_rest":[1.8,"center","",0],"dawn_watch":[1.6,"center","spark",2],"call":[1.1,"mouth","music",3],"answer":[0.9,"mouth","music",3],"listen":[1.3,"center","",0],"scent_check":[1.1,"mouth","nectar",3],"branch_step":[0.95,"foot","leaf",3],"shore_step":[0.85,"foot","dust",2],"glide":[1.2,"wing","air",3],"dive":[1.0,"wing","air",4],"pull_up":[0.9,"wing","air",3],"obstacle_step":[0.8,"foot","dust",2],"mirror_bow":[1.0,"center","",0],"mirror_twist":[1.2,"center","",0],"formation_fly":[0.8,"wing","air",3],"leaf_pass":[0.8,"mouth","",0],"leaf_receive":[0.85,"mouth","",0],"splash":[0.95,"foot","water",9]}
const RODENT_ACTIONS={"burrow_dig":[0.7,"foot","dust",8],"rodent_sniff":[0.85,"mouth","",0],"rodent_carry":[0.5,"foot","",0],"rodent_nibble":[0.7,"mouth","leaf",4]}
const BIRD_ACTIONS={"bank_turn":[0.65,"wing","air",3],"preen":[1.2,"mouth","",0],"dust_bath":[1.4,"foot","dust",9],"beak_rub":[1.1,"mouth","leaf",3],"chick_beg":[0.85,"mouth","",0],"alarm_call":[0.75,"mouth","",0],"nest_guard":[1.2,"center","",0]}
static func clip_for(action:String)->Array:
	if action=="throw":return [0.42,"center","",0]
	if RODENT_ACTIONS.has(action): return RODENT_ACTIONS[action]
	if BIRD_ACTIONS.has(action): return BIRD_ACTIONS[action]
	return CLIPS.get(action,EXTRA.get(action,GAMES.get(action,TASKS.get(action,CLIPS.rest))))
static func action_ids()->Array:
	return CLIPS.keys()+EXTRA.keys()+GAMES.keys()+TASKS.keys()+BIRD_ACTIONS.keys()+RODENT_ACTIONS.keys()
## Applicability is derived from registered capabilities, not the artwork's
## body label. The matrix is a presentation contract, not permission to
## bypass the authoritative movement, task, feeding or breeding gates.
static func applicable(id:String,action:String)->bool:
	var p:Dictionary=Profiles.declaration(id)
	if p.is_empty(): return false
	var a:Dictionary={"species_id":id,"is_egg":false}
	var mobile:bool=p.mobile
	var wing:bool=Profiles.flies(a)
	var wet:bool=Profiles.aquatic_resident(a)
	var ground:bool=mobile and not wet and not Profiles.hovers(a)
	var larva:bool=p.life_stage=="larva"
	var pupa:bool=p.life_stage=="pupa"
	var mouth:bool="mouth" in p.parts or "beak" in p.parts
	var diet:String=p.diet
	if action in ["rest","hurt","knockdown","dead","corpse","guard","flinch","startle","sad"]: return true
	if action in ["pupa","pupa_rest","pupa_sense","pupa_react"]: return pupa
	if action in ["egg","hatch"]: return p.offspring==id and not pupa and p.get("native_egg_groups",[]).has("Undiscovered")==false
	if action=="emerge": return Profiles.FAMILY.values().any(func(x):return x.life_stage=="pupa" and x.get("evolution","")==id)
	if action.begins_with("absorb_"): return diet==action.trim_prefix("absorb_")
	if action=="eat_waste": return diet=="waste"
	if action=="eat_meat": return p.get("meat_diet","") in ["carnivore","omnivore","scavenger"] or Profiles.hunts(a)
	if action=="eat_leaf": return diet in ["tree","grass"]
	if action=="eat_seed": return diet=="seed" and not Profiles.rodent(a)
	if action=="rodent_nibble": return diet=="seed" and Profiles.rodent(a)
	if action=="nectar": return diet=="flower"
	if action=="drink": return mobile and (wet or "mouth" in p.parts)
	if action=="burrow_dig": return Profiles.digs(a)
	if action in RODENT_ACTIONS: return Profiles.rodent(a)
	if action in BIRD_ACTIONS or action=="feed_chick": return Profiles.bird(a) and (action!="chick_beg" or p.offspring==id) and (action!="bank_turn" or wing)
	if pupa: return false
	if action=="hover": return Profiles.hovers(a)
	if action=="swim": return Profiles.swim_depth(a)>0
	if action=="water_dive": return Profiles.dive_depth(a)>0
	if action in ["climb","rock_climb"]: return p.climb
	if action in ["fly","takeoff","land","aerial_show","play_flight","race_fly","glide","dive","pull_up","formation_fly"]: return wing
	if action=="gust": return wing and "wing" in p.parts
	if action=="silk_cast" or action=="spin": return larva
	if action=="bite": return mouth and mobile
	if action=="slash": return mobile and ("claw" in p.parts or "talon" in p.parts)
	if action in ["lunge","fatal_hit"]: return mobile
	if action=="courtship": return mobile and p.offspring!="" and "Undiscovered" not in p.get("native_egg_groups",[])
	if action=="nest_build": return wing or p.climb
	if action in ["leaf_push","leaf_pick","leaf_toss","leaf_balance","leaf_carry","leaf_pass","leaf_receive","nest_deposit","branch_step","obstacle_step","branch_rest","hide","game_search"]: return larva
	if action=="hop": return p.body=="worm" or Profiles.bird(a)
	if action=="roll": return p.body=="worm"
	if action in ["crawl","race_run","play_crawl","shore_step"]: return ground
	if action in ["play_water","bathe","splash","pond_watch"]: return mobile
	if action in ["groom","sniff","scent_check"]: return mobile
	if action=="sleep": return true
	if action=="wake" or action=="tired": return true
	return mobile
static func pose(action:String,age:float,a:Dictionary)->Dictionary:
	var source:String={"eat_waste":"eat_meat","absorb_charge":"sunbathe","absorb_gas":"drink","absorb_life_energy":"nectar","absorb_root_light":"sunbathe","absorb_fruit":"eat_seed"}.get(action,action)
	return Primitives.pose(source,age,float(clip_for(action)[0]),a)
