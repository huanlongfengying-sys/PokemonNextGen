class_name NextGenPokemonEvolution
extends RefCounted
## Rules taken from native_113_000_Evolution. Unknown extensions fail closed.
const EVERSTONE_EXCEPTIONS := ["ASHCATERPIE","ASHMETAPOD","ASHPIDGEOTTO","ASHCHARMANDER","ASHCHARMELEON"]
const HELD_RULES := ["HoldItem","HoldItemMale","HoldItemFemale","DayHoldItem","NightHoldItem","HoldItemHappiness","HappinessHoldItem","TradeItem"]

static func known_move(p: NextGenPokemonIndividual, value: String, by_type: bool=false) -> bool:
	for move in p.state.moves:
		if not by_type and move.id==value: return true
		if by_type and p.catalog.get_record("moves",str(move.id)).get("type")==value: return true
	return false

static func eligible(p: NextGenPokemonIndividual, row: Array, trigger: String, ctx: Dictionary) -> bool:
	if row.size()<4 or bool(row[3]) or p.state.is_egg: return false
	if p.state.held_item=="EVERSTONE" and p.state.base_species not in EVERSTONE_EXCEPTIONS: return false
	if not p.catalog.has_record("species",str(row[0])): return false
	var method:=str(row[1]); var arg:Variant=row[2]; var s:=p.state
	var time:=str(ctx.get("time","")); var day:=time in ["day","morning","afternoon","evening"]; var night:=time=="night"
	if trigger=="item":
		if str(arg)!=str(ctx.get("item","")): return false
		match method:
			"Item": return true
			"ItemMale": return s.gender=="MALE"
			"ItemFemale": return s.gender=="FEMALE"
			"ItemDay": return day
			"ItemNight": return night
			"ItemHappiness": return s.happiness>=220
		return false
	if trigger=="trade":
		if not ctx.get("trade_completed",false): return false
		match method:
			"Trade": return true
			"TradeMale": return s.gender=="MALE"
			"TradeFemale": return s.gender=="FEMALE"
			"TradeDay": return day
			"TradeNight": return night
			"TradeItem": return s.held_item==arg
			"TradeSpecies": return s.base_species==arg and ctx.get("other_held_item","EVERSTONE")!="EVERSTONE"
		return false
	if trigger=="battle_end": return method=="BattleDealCriticalHit" and int(ctx.get("critical_hits",-1))>=int(arg)
	if trigger=="event":
		return method=="Event" and ctx.has("event_number") and int(ctx.event_number)==int(arg)
	if trigger!="level" or not ctx.get("level_up",false): return false
	var meets_level:bool=(arg is int or arg is float) and s.level>=int(arg)
	match method:
		"Level","Ninjask": return meets_level
		"LevelMale": return meets_level and s.gender=="MALE"
		"LevelFemale": return meets_level and s.gender=="FEMALE"
		"LevelDay": return meets_level and day
		"LevelNight": return meets_level and night
		"LevelMorning": return meets_level and time=="morning"
		"LevelAfternoon": return meets_level and time=="afternoon"
		"LevelEvening": return meets_level and time=="evening"
		"LevelRain": return meets_level and ctx.get("weather","") in ["Rain","Fog"]
		"LevelSun": return meets_level and ctx.get("weather","")=="Sun"
		"LevelSnow": return meets_level and ctx.get("weather","")=="Hail"
		"LevelSandstorm": return meets_level and ctx.get("weather","")=="Sandstorm"
		"LevelNoWeather": return meets_level and ctx.get("weather","")=="None"
		"LevelCycling": return meets_level and ctx.get("bicycle",false)
		"LevelSurfing": return meets_level and ctx.get("surfing",false)
		"LevelDiving": return meets_level and ctx.get("diving",false)
		"LevelDarkness": return meets_level and ctx.get("dark_map",false)
		"LevelDarkInParty": return meets_level and "DARK" in ctx.get("party_types",[])
		"AttackGreater": return meets_level and p.stats().ATTACK>p.stats().DEFENSE
		"DefenseGreater": return meets_level and p.stats().ATTACK<p.stats().DEFENSE
		"AtkDefEqual": return meets_level and p.stats().ATTACK==p.stats().DEFENSE
		"Silcoon": return meets_level and ((int(s.personal_id)>>16)&65535)%10<5
		"Cascoon": return meets_level and ((int(s.personal_id)>>16)&65535)%10>=5
		"Happiness": return s.happiness>=220
		"MaxHappiness": return s.happiness==255
		"HappinessMale": return s.happiness>=220 and s.gender=="MALE"
		"HappinessFemale": return s.happiness>=220 and s.gender=="FEMALE"
		"HappinessDay": return s.happiness>=220 and day
		"HappinessNight": return s.happiness>=220 and night
		"HappinessMove": return s.happiness>=220 and known_move(p,str(arg))
		"HappinessMoveType": return s.happiness>=220 and known_move(p,str(arg),true)
		"HappinessHoldItem","HoldItemHappiness": return s.happiness>=220 and s.held_item==arg
		"HoldItem": return s.held_item==arg
		"HoldItemMale": return s.held_item==arg and s.gender=="MALE"
		"HoldItemFemale": return s.held_item==arg and s.gender=="FEMALE"
		"DayHoldItem": return s.held_item==arg and day
		"NightHoldItem": return s.held_item==arg and night
		"HasMove": return known_move(p,str(arg))
		"HasMoveType": return known_move(p,str(arg),true)
		"HasInParty": return arg in ctx.get("party_species",[])
		"Beauty": return s.contest.beauty>=int(arg)
		"Location": return ctx.has("map") and int(ctx.map)==int(arg)
		"LocationFlag": return arg in ctx.get("map_flags",[])
		"Region": return ctx.has("region") and int(ctx.region)==int(arg)
		"InsurgenceUnhappiness": return s.happiness<=30
		"CollectItems": return int(ctx.get("inventory",{}).get(str(arg),0))>=99
		"CollectItems2": return int(ctx.get("inventory",{}).get(str(arg),0))>=50
		"LevelUseMoveCount": return int(s.get("evolution_progress",{}).get("moves",{}).get(str(arg),0))>=20
		"LevelWalk": return int(s.get("evolution_progress",{}).get("steps",0))>=int(arg)
	return false

static func candidates(p: NextGenPokemonIndividual, trigger: String, ctx: Dictionary) -> Array:
	var result:Array=[]
	for row in p.species_record().get("evolutions",[]):
		if row is Array and eligible(p,row,trigger,ctx): result.append({"target":str(row[0]),"method":str(row[1]),"parameter":row[2]})
	return result

static func apply(p: NextGenPokemonIndividual, target: String, trigger: String, ctx: Dictionary) -> Dictionary:
	for candidate in candidates(p,trigger,ctx):
		if candidate.target!=target: continue
		if not p.change_species(target): return {"ok":false,"reason":"invalid_evolution"}
		if candidate.method in HELD_RULES: p.state.held_item=""
		if candidate.method=="LevelWalk": p.state.evolution_progress.steps=0
		if candidate.method=="LevelUseMoveCount": p.state.evolution_progress.moves.erase(str(candidate.parameter))
		var moves:Array=[]
		for row in p.species_record().get("moves",[]):
			if int(row[0]) in [0,int(p.state.level)] and str(row[1]) not in moves: moves.append(str(row[1]))
		return {"ok":true,"reason":"evolved","target":target,"method":candidate.method,"parameter":candidate.parameter,"learnable_moves":moves}
	return {"ok":false,"reason":"evolution_condition_not_met"}
