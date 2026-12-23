class_name NextGenPokemonIndividual
extends RefCounted
const Catalog = preload("res://runtime/pokemon_catalog.gd")
const BattleForms=preload("res://runtime/ecology/ecology_battle_form_data.gd")
## Species/form ID is authoritative; no fallback from an unknown form to its base.
const STATS := ["HP","ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]
const NATURE_STATS := ["ATTACK","DEFENSE","SPEED","SPECIAL_ATTACK","SPECIAL_DEFENSE"]
const NATURES := ["HARDY","LONELY","BRAVE","ADAMANT","NAUGHTY","BOLD","DOCILE","RELAXED","IMPISH","LAX","TIMID","HASTY","SERIOUS","JOLLY","NAIVE","MODEST","MILD","QUIET","BASHFUL","RASH","CALM","GENTLE","SASSY","CAREFUL","QUIRKY"]
const STATUSES := ["NONE","SLEEP","POISON","BURN","PARALYSIS","FROZEN","TOXIC"]
const MAX_LEVEL := 100
const MAX_EV := 512 # Native level-scaled allocation plugin, PURIST_MODE=true
const MAX_STAT_EV := 252
var catalog: Catalog
var state: Dictionary = {}

func _init(source: Catalog) -> void:
	catalog=source

static func integral(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)==floor(float(v))

static func exp_at(level: int, growth: String) -> int:
	var n := clampi(level,1,MAX_LEVEL)
	if n==1: return 0
	var cube := n*n*n
	match growth:
		"Fast": return floori(4.0*cube/5.0)
		"Slow": return floori(5.0*cube/4.0)
		"Parabolic", "MediumSlow": return maxi(0,floori(6.0*cube/5.0-15*n*n+100*n-140))
		"Erratic":
			if n<=50: return floori(cube*(100-n)/50.0)
			if n<=68: return floori(cube*(150-n)/100.0)
			if n<=98: return floori(cube*floor((1911-10*n)/3.0)/500.0)
			return floori(cube*(160-n)/100.0)
		"Fluctuating":
			if n<=15: return floori(cube*(floor((n+1)/3.0)+24)/50.0)
			if n<=36: return floori(cube*(n+14)/50.0)
			return floori(cube*(floor(n/2.0)+32)/50.0)
		"Medium", "MediumFast": return cube
	return -1

func species_record() -> Dictionary:
	return catalog.get_record("species",str(state.get("species_id","")))

func max_pp(move_id: String, pp_ups: int = 0) -> int:
	var base := int(catalog.get_record("moves",move_id).get("total_pp",0))
	return floori(base*(5+clampi(pp_ups,0,3))/5.0)

static func hp_for(s:Dictionary,species:Dictionary)->int:
	var base:=int(species.get("base_stats",{}).get("HP",0))
	if base<=0 or not s.get("iv") is Dictionary or not s.get("ev") is Dictionary: return 0
	if base==1: return 1
	var level:=int(s.get("level",0))
	return floori((2*base+int(s.iv.get("HP",0))+floori(int(s.ev.get("HP",0))/4.0))*level/100.0)+level+10

func stats_for(s: Dictionary) -> Dictionary:
	return stats_for_species(s,catalog.get_record("species",str(s.get("species_id",""))))

static func stats_for_species(s:Dictionary,species:Dictionary)->Dictionary:
	if species.is_empty(): return {}
	var result: Dictionary = {}
	var nature_index := NATURES.find(str(s.get("stat_nature",s.get("nature","HARDY"))))
	if nature_index<0: return {}
	var boosted: String = NATURE_STATS[floori(nature_index/5.0)]
	var lowered: String = NATURE_STATS[nature_index%5]
	var level := int(s.level)
	for stat in STATS:
		if not species.base_stats.has(stat): return {}
		var base := int(species.base_stats[stat])
		var core := floori((2*base+int(s.iv[stat])+floori(int(s.ev[stat])/4.0))*level/100.0)
		if stat=="HP":
			result[stat]=hp_for(s,species)
		else:
			var value := core+5
			if boosted!=lowered:
				if stat==boosted: value=floori(value*11.0/10.0)
				elif stat==lowered: value=floori(value*9.0/10.0)
			result[stat]=value
	return result

func stats() -> Dictionary:
	return stats_for(state)

func create(exact_id: String, level: int, uid: String, rng: RandomNumberGenerator, options: Dictionary = {}) -> bool:
	if BattleForms.ROWS.has(exact_id):return false
	var species := catalog.get_record("species",exact_id)
	if species.is_empty() or uid.is_empty() or level<1 or level>MAX_LEVEL or rng==null: return false
	var growth := str(species.get("growth_rate",""))
	var exp := exp_at(level,growth)
	if exp<0: return false
	var iv: Dictionary = {}; var ev: Dictionary = {}
	for stat in STATS:
		iv[stat]=rng.randi_range(0,31)
		ev[stat]=0
	var normal: Array = species.get("abilities",[])
	var hidden: Array = species.get("hidden_abilities",[])
	var ability := str(options.get("ability",normal[0] if not normal.is_empty() else ""))
	if ability not in normal and ability not in hidden: return false
	var learned: Array = []
	for row in species.get("moves",[]):
		if row is Array and row.size()==2 and int(row[0])<=level and catalog.has_record("moves",str(row[1])):
			var move_id := str(row[1])
			learned.erase(move_id); learned.append(move_id)
	var moves: Array = []
	for i in range(maxi(0,learned.size()-4),learned.size()):
		var id := str(learned[i])
		moves.append({"id":id,"pp":max_pp(id),"pp_ups":0})
	var nature := str(options.get("nature",NATURES[rng.randi_range(0,24)]))
	var gender := roll_gender(str(species.get("gender_ratio","Genderless")),rng)
	var candidate := {"uid":uid,"species_id":exact_id,"base_species":str(species.species),"form":int(species.form),"level":level,"exp":exp,"nickname":str(options.get("nickname","")),"nature":nature,"stat_nature":nature,"ability":ability,"gender":str(options.get("gender",gender)),"shiny":bool(options.get("shiny",rng.randi_range(0,65535)<16)),"personal_id":rng.randi(),"iv":iv,"ev":ev,"hp":0,"status":"NONE","status_turns":0,"happiness":clampi(int(species.get("happiness",0)),0,255),"enjoyment":0,"contest":{"cool":0,"beauty":0,"cute":0,"smart":0,"tough":0,"sheen":0},"held_item":"","ball":"POKEBALL","moves":moves,"is_egg":false,"egg_steps":0,"original_trainer":str(options.get("original_trainer","")),"obtained_map":int(options.get("obtained_map",0))}
	var computed := stats_for(candidate)
	candidate.evolution_progress={"steps":0,"moves":{}}
	if computed.is_empty(): return false
	candidate.hp=computed.HP
	return restore(candidate)

func validate(s: Dictionary) -> bool:
	if BattleForms.ROWS.has(s.get("species_id","")):return false
	if s.has("special_form_id") and BattleForms.ROWS.get(s.special_form_id,{}).get("species","")!=s.get("species_id"):return false
	if s.has("gigantamax_factor") and (s.gigantamax_factor!=true or not BattleForms.ROWS.get(str(s.get("species_id",""))+"_900",{}).has("gmax_move")):return false
	if s.has("dynamax_level") and (not integral(s.dynamax_level) or s.dynamax_level<0 or s.dynamax_level>10 or s.get("species_id")=="HUMAN"):return false
	if s.has("dynamax_scale") and (s.dynamax_scale not in [1.5,2.0,2.5,3.0] or s.get("species_id")=="HUMAN"):return false
	if s.has("tera_type") and s.tera_type not in ["NORMAL","FIRE","WATER","ELECTRIC","GRASS","ICE","FIGHTING","POISON","GROUND","FLYING","PSYCHIC","BUG","ROCK","GHOST","DRAGON","DARK","STEEL","FAIRY","STELLAR"]:return false
	if s.has("tera_orb_spent") and (s.tera_orb_spent!=true or s.get("species_id")!="HUMAN"):return false
	var progress:Variant=s.get("evolution_progress",{"steps":0,"moves":{}})
	if not progress is Dictionary or not integral(progress.get("steps")) or progress.steps<0 or not progress.get("moves") is Dictionary: return false
	for move in progress.moves:
		if not move is String or not catalog.has_record("moves",move) or not integral(progress.moves[move]) or progress.moves[move]<0: return false
	for key in ["uid","species_id","base_species","form","level","exp","nickname","nature","stat_nature","ability","gender","shiny","personal_id","iv","ev","hp","status","status_turns","happiness","contest","held_item","ball","moves","is_egg","egg_steps","original_trainer","obtained_map"]:
		if not s.has(key): return false
	for key in ["uid","species_id","base_species","nickname","nature","stat_nature","ability","gender","status","held_item","ball","original_trainer"]:
		if not s[key] is String: return false
	if s.uid.is_empty() or s.nature not in NATURES or s.stat_nature not in NATURES or s.status not in STATUSES or s.gender not in ["MALE","FEMALE","GENDERLESS","UNKNOWN"]: return false
	if not s.shiny is bool or not s.is_egg is bool: return false
	for key in ["form","level","exp","hp","status_turns","happiness","personal_id","egg_steps","obtained_map"]:
		if not integral(s[key]) or s[key]<0: return false
	var species := catalog.get_record("species",s.species_id)
	if species.is_empty() or str(species.species)!=s.base_species or int(species.form)!=int(s.form): return false
	if s.level<1 or s.level>MAX_LEVEL or s.happiness>255 or s.personal_id>4294967295: return false
	if s.has("enjoyment"):
		if not integral(s.enjoyment) or s.enjoyment<0 or s.enjoyment>255: return false
	elif s.get("custody") not in ["wild","trainer"] or not (s.get("entertainment") is int or s.get("entertainment") is float) or not is_finite(float(s.entertainment)) or s.entertainment<0 or s.entertainment>100: return false
	if not s.contest is Dictionary: return false
	for key in ["cool","beauty","cute","smart","tough","sheen"]:
		var v:Variant=s.contest.get(key)
		if not (v is int or v is float) or not is_finite(float(v)) or v<0 or v>255: return false
	if s.ball=="":
		if s.get("custody")!="wild" or not s.original_trainer.is_empty(): return false
	elif "PokeBall" not in catalog.get_record("items",s.ball).get("flags",[]): return false
	if s.is_egg and (s.level!=1 or s.egg_steps<1) or not s.is_egg and s.egg_steps!=0: return false
	var growth := str(species.get("growth_rate",""))
	var min_exp := exp_at(int(s.level),growth)
	var max_exp := exp_at(MAX_LEVEL,growth) if s.level==MAX_LEVEL else exp_at(int(s.level)+1,growth)-1
	if min_exp<0 or s.exp<min_exp or s.exp>max_exp: return false
	if s.ability not in species.get("abilities",[]) and s.ability not in species.get("hidden_abilities",[]): return false
	if not catalog.has_record("abilities",s.ability): return false
	if not s.held_item.is_empty() and not catalog.has_record("items",s.held_item): return false
	if not s.iv is Dictionary or not s.ev is Dictionary: return false
	var total_ev := 0
	for stat in STATS:
		if not integral(s.iv.get(stat)) or not integral(s.ev.get(stat)): return false
		if s.iv[stat]<0 or s.iv[stat]>31 or s.ev[stat]<0 or s.ev[stat]>MAX_STAT_EV: return false
		total_ev+=int(s.ev[stat])
	if total_ev>MAX_EV: return false
	var computed := stats_for(s)
	if computed.is_empty() or s.hp>computed.HP: return false
	if s.hp==0 and s.status!="NONE": return false
	if s.status=="NONE" and s.status_turns!=0: return false
	if not s.moves is Array or s.moves.size()>(catalog.tables.get("moves",{}).size() if s.get("custody") in ["wild","trainer"] else 4): return false
	var seen: Dictionary = {}
	for m in s.moves:
		if not m is Dictionary or not m.get("id") is String or not integral(m.get("pp")) or not integral(m.get("pp_ups")): return false
		if seen.has(m.id) or not catalog.has_record("moves",m.id) or m.pp_ups<0 or m.pp_ups>3 or m.pp<0 or m.pp>max_pp(m.id,int(m.pp_ups)): return false
		seen[m.id]=true
	return true

func restore(s: Dictionary) -> bool:
	if not validate(s): return false
	state=s.duplicate(true)
	if not state.has("evolution_progress"): state.evolution_progress={"steps":0,"moves":{}}
	return true

func snapshot() -> Dictionary:
	return state.duplicate(true)

func display_name() -> String:
	return str(state.nickname) if not str(state.nickname).is_empty() else catalog.display_name("species",str(state.species_id))

func heal(amount: int) -> bool:
	if state.is_empty() or state.is_egg or state.hp<=0 or amount<=0: return false
	var hp := mini(int(stats().HP),int(state.hp)+amount)
	if hp==int(state.hp): return false
	state.hp=hp
	return true

func revive(full: bool = false) -> bool:
	if state.is_empty() or state.is_egg or state.hp!=0: return false
	state.hp=int(stats().HP) if full else maxi(1,floori(int(stats().HP)/2.0))
	state.status="NONE"; state.status_turns=0
	return true

func cure_status(allowed: Array) -> bool:
	if state.is_empty() or state.is_egg or state.hp<=0 or state.status=="NONE" or state.status not in allowed: return false
	state.status="NONE"; state.status_turns=0
	return true

func restore_pp(index: int, amount: int) -> bool:
	if state.is_empty() or state.is_egg or index<0 or index>=state.moves.size() or amount<=0: return false
	var m: Dictionary=state.moves[index]
	var next_pp:=mini(max_pp(m.id,int(m.pp_ups)),int(m.pp)+amount)
	if next_pp==int(m.pp): return false
	m.pp=next_pp
	return true

func add_ev(stat: String, amount: int) -> bool:
	if state.is_empty() or state.is_egg or stat not in STATS or amount<=0: return false
	var total:=0
	for value in state.ev.values(): total+=int(value)
	var gain:=mini(amount,mini(ev_stat_cap(int(state.level))-int(state.ev[stat]),ev_pool(int(state.level))-total))
	if gain<=0: return false
	var old_max:=int(stats().HP)
	state.ev[stat]=int(state.ev[stat])+gain
	if state.hp>0: state.hp=mini(int(stats().HP),int(state.hp)+int(stats().HP)-old_max)
	return true

func gain_experience(amount: int) -> Array:
	# Return newly available level-up moves; caller must decide replacement.
	if state.is_empty() or state.is_egg or amount<=0 or state.level>=MAX_LEVEL: return []
	var species:=species_record(); var growth:=str(species.growth_rate)
	var old_level:=int(state.level); var old_max:=int(stats().HP)
	state.exp=mini(exp_at(MAX_LEVEL,growth),int(state.exp)+amount)
	while state.level<MAX_LEVEL and state.exp>=exp_at(int(state.level)+1,growth): state.level=int(state.level)+1
	if state.hp>0: state.hp=mini(int(stats().HP),int(state.hp)+int(stats().HP)-old_max)
	var available: Array=[]
	for row in species.get("moves",[]):
		if int(row[0])>old_level and int(row[0])<=int(state.level) and catalog.has_record("moves",str(row[1])) and str(row[1]) not in available: available.append(str(row[1]))
	return available

static func roll_gender(ratio: String,rng: RandomNumberGenerator) -> String:
	if ratio=="Genderless": return "GENDERLESS"
	var thresholds: Dictionary={"AlwaysMale":0,"AlwaysFemale":256,"FemaleOneEighth":32,"Female25Percent":64,"Female50Percent":128,"Female75Percent":192,"FemaleSevenEighths":224}
	if not thresholds.has(ratio): return "UNKNOWN"
	return "FEMALE" if rng.randi_range(0,255)<int(thresholds[ratio]) else "MALE"

static func ev_pool(level: int) -> int:
	return mini(512,80+level*8)

static func ev_stat_cap(level: int) -> int:
	return mini(252,40+level*4)

func change_iv(stat: String, amount: int) -> bool:
	if state.is_empty() or state.is_egg or stat not in STATS or amount<=0: return false
	var old:=int(state.iv[stat]); var old_max:=int(stats().HP)
	state.iv[stat]=mini(31,old+amount)
	if old==state.iv[stat]: return false
	if state.hp>0: state.hp=clampi(int(state.hp)+int(stats().HP)-old_max,1,int(stats().HP))
	return true

func change_happiness(kind: String) -> bool:
	var gains: Dictionary={"vitamin":[3,4,5],"wing":[3,4,5],"machine":[2,3,4],"levelup":[3,6,9],"evberry":[4,7,10],"powder":[-12,-8,-4],"energyroot":[-15,-10,-5],"revivalherb":[-18,-12,-6]}
	if not gains.has(kind): return false
	var enjoyment:int=roundi(float(state.entertainment)*2.55) if state.get("custody") in ["wild","trainer"] and state.has("entertainment") else int(state.get("enjoyment",0))
	var gain:int=gains[kind][clampi(floori(enjoyment/100.0),0,2)]
	if gain>0 and state.ball=="LUXURYBALL": gain+=1
	if gain>0 and state.held_item=="SOOTHEBELL": gain=floori(gain*1.5)
	var old:=int(state.happiness)
	state.happiness=clampi(old+gain,0,255)
	return old!=state.happiness

func change_contest(stat: String, amount: float) -> bool:
	if not state.contest.has(stat): return false
	var old:=float(state.contest[stat]); state.contest[stat]=clampf(old+amount,0,255)
	return old!=state.contest[stat]

func change_species(exact_id: String) -> bool:
	var target:=catalog.get_record("species",exact_id)
	if target.is_empty() or state.is_egg or exact_id==state.species_id: return false
	var old_species:=species_record(); var next:=snapshot(); var old_hp:=int(stats().HP)
	var normal:Array=target.get("abilities",[]); var hidden:Array=target.get("hidden_abilities",[])
	var old_normal:Array=old_species.get("abilities",[]); var old_hidden:Array=old_species.get("hidden_abilities",[])
	var slot:=old_normal.find(state.ability); var hslot:=old_hidden.find(state.ability)
	if hslot>=0 and not hidden.is_empty(): next.ability=hidden[mini(hslot,hidden.size()-1)]
	elif not normal.is_empty(): next.ability=normal[clampi(slot,0,normal.size()-1)]
	else: return false
	next.species_id=exact_id; next.base_species=str(target.species); next.form=int(target.form)
	var old_growth:=str(old_species.growth_rate); var new_growth:=str(target.growth_rate)
	if old_growth!=new_growth: next.exp=exp_at(int(next.level),new_growth)
	if str(target.gender_ratio)=="Genderless": next.gender="GENDERLESS"
	elif str(target.gender_ratio)=="AlwaysMale": next.gender="MALE"
	elif str(target.gender_ratio)=="AlwaysFemale": next.gender="FEMALE"
	var new_stats:=stats_for(next)
	if new_stats.is_empty(): return false
	if int(next.hp)>0: next.hp=clampi(int(next.hp)+int(new_stats.HP)-old_hp,1,int(new_stats.HP))
	return restore(next)

func learn_move(move_id: String, replace_index: int=-1) -> bool:
	if state.is_egg or not catalog.has_record("moves",move_id): return false
	for move in state.moves:
		if move.id==move_id: return false
	var move:Dictionary={"id":move_id,"pp":max_pp(move_id),"pp_ups":0}
	if replace_index==-1 and (state.get("custody") in ["wild","trainer"] or state.moves.size()<4): state.moves.append(move)
	elif replace_index>=0 and replace_index<state.moves.size(): state.moves[replace_index]=move
	else: return false
	return true
