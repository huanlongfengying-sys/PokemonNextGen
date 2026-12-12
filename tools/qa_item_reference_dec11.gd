extends RefCounted
## Explicit effect dispatch. Unknown imported items are NOT consumed.
const ALL_STATUS := ["SLEEP","POISON","TOXIC","BURN","PARALYSIS","FROZEN"]
const HP_ITEMS := {"POTION":20,"SUPERPOTION":60,"HYPERPOTION":120,"MAXPOTION":999999,"FRESHWATER":30,"SODAPOP":50,"LEMONADE":70,"MOOMOOMILK":100,"BERRYJUICE":20,"ORANBERRY":10,"ENERGYPOWDER":60,"ENERGYROOT":120}
const STATUS_ITEMS := {"ANTIDOTE":["POISON","TOXIC"],"PECHABERRY":["POISON","TOXIC"],"BURNHEAL":["BURN"],"RAWSTBERRY":["BURN"],"PARALYZEHEAL":["PARALYSIS"],"PARLYZHEAL":["PARALYSIS"],"CHERIBERRY":["PARALYSIS"],"AWAKENING":["SLEEP"],"CHESTOBERRY":["SLEEP"],"ICEHEAL":["FROZEN"],"ASPEARBERRY":["FROZEN"],"FULLHEAL":ALL_STATUS,"LUMBERRY":ALL_STATUS,"HEALPOWDER":ALL_STATUS,"LAVACOOKIE":ALL_STATUS,"OLDGATEAU":ALL_STATUS,"CASTELIACONE":ALL_STATUS,"LUMIOSEGALETTE":ALL_STATUS,"SHALOURSABLE":ALL_STATUS,"BIGMALASADA":ALL_STATUS}
const EV_ITEMS := {"HPUP":"HP","PROTEIN":"ATTACK","IRON":"DEFENSE","CALCIUM":"SPECIAL_ATTACK","ZINC":"SPECIAL_DEFENSE","CARBOS":"SPEED"}
const FEATHERS := {"HEALTHFEATHER":"cool","MUSCLEFEATHER":"tough","RESISTFEATHER":"beauty","GENIUSFEATHER":"smart","CLEVERFEATHER":"cute","SWIFTFEATHER":"sheen"}
const POWER_ITEMS := {"POWERWEIGHT":"HP","POWERBRACER":"ATTACK","POWERBELT":"DEFENSE","POWERLENS":"SPECIAL_ATTACK","POWERBAND":"SPECIAL_DEFENSE","POWERANKLET":"SPEED"}
const EV_BERRIES := {"POMEGBERRY":"HP","KELPSYBERRY":"ATTACK","QUALOTBERRY":"DEFENSE","HONDEWBERRY":"SPECIAL_ATTACK","GREPABERRY":"SPECIAL_DEFENSE","TAMATOBERRY":"SPEED"}
const MOCHI := {"HEALTHMOCHI":"HP","MUSCLEMOCHI":"ATTACK","RESISTMOCHI":"DEFENSE","GENIUSMOCHI":"SPECIAL_ATTACK","CLEVERMOCHI":"SPECIAL_DEFENSE","SWIFTMOCHI":"SPEED"}
const FORM_ITEMS := ["GRACIDEA","REDNECTAR","YELLOWNECTAR","PINKNECTAR","PURPLENECTAR","REVEALGLASS","PRISONBOTTLE"]
const EXP_CANDIES := {"EXPCANDYXS":100,"EXPCANDYS":800,"EXPCANDYM":3000,"EXPCANDYL":10000,"EXPCANDYXL":30000}

static func result(ok: bool, reason: String, extra: Dictionary = {}) -> Dictionary:
	return {"ok":ok,"reason":reason}.merged(extra,true)

static func apply_to_pokemon(id: String, p: NextGenPokemonIndividual, move_index: int = -1, context: Dictionary = {}, rng:RandomNumberGenerator=null) -> Dictionary:
	if p==null or p.state.is_empty() or p.state.is_egg: return result(false,"invalid_target")
	if id in ["SWEETHEART","CANARIBREAD"]:
		var healed:=p.heal(20 if id=="SWEETHEART" else 100)
		return result(healed,"applied" if healed else "no_effect")
	if id in ["BLUEFLUTE","POKEFLUTE","RAGECANDYBAR"]:
		var cured:=p.cure_status(ALL_STATUS if id=="RAGECANDYBAR" else ["SLEEP"])
		return result(cured,"applied" if cured else "no_effect")
	if id=="MAXHONEY":
		var revived:=p.revive(true)
		return result(revived,"applied" if revived else "no_effect")
	if MOCHI.has(id) or id=="FRESHSTARTMOCHI":
		# Native DLC plugin rewrites the six mochi to DECREASE IVs, not increase them.
		var old_hp:=int(p.stats().HP)
		if id=="FRESHSTARTMOCHI":
			if rng==null: return result(false,"rng_required")
			for stat in p.STATS: p.state.iv[stat]=rng.randi_range(0,31)
		else:
			var stat:=str(MOCHI[id])
			if int(p.state.iv[stat])==0: return result(false,"no_effect")
			p.state.iv[stat]=int(p.state.iv[stat])-1
			p.change_happiness("vitamin")
		if p.state.hp>0: p.state.hp=clampi(int(p.state.hp)+int(p.stats().HP)-old_hp,1,int(p.stats().HP))
		return result(true,"applied")
	if id in NextGenPokemonContestFood.IDS:
		var fed:=NextGenPokemonContestFood.apply(id,p)
		return result(fed,"applied" if fed else "no_effect")
	var changed:=false; var learned: Array=[]
	if HP_ITEMS.has(id): changed=p.heal(int(HP_ITEMS[id]))
	elif id=="SITRUSBERRY": changed=p.heal(maxi(1,floori(int(p.stats().HP)/4.0)))
	elif STATUS_ITEMS.has(id): changed=p.cure_status(STATUS_ITEMS[id])
	elif id=="FULLRESTORE":
		var healed:=p.heal(999999)
		var cured:=p.cure_status(ALL_STATUS)
		changed=healed or cured
	elif id in ["REVIVE","MAXREVIVE","REVIVALHERB"]: changed=p.revive(id!="REVIVE")
	elif id in ["ETHER","MAXETHER","LEPPABERRY"]:
		changed=p.restore_pp(move_index,999999 if id=="MAXETHER" else 10)
	elif id in ["ELIXIR","MAXELIXIR"]:
		for i in range(p.state.moves.size()):
			var restored:=p.restore_pp(i,999999 if id=="MAXELIXIR" else 10)
			changed=changed or restored
	elif id in ["PPUP","PPMAX"]:
		if move_index<0 or move_index>=p.state.moves.size(): return result(false,"invalid_move")
		var move: Dictionary=p.state.moves[move_index]
		var old:=int(move.pp_ups)
		if old<3 and p.max_pp(str(move.id))>1:
			var next:=3 if id=="PPMAX" else old+1
			var delta:=p.max_pp(str(move.id),next)-p.max_pp(str(move.id),old)
			move.pp_ups=next; move.pp=int(move.pp)+delta; changed=true
	elif EV_ITEMS.has(id):
		if p.state.base_species=="DITTO" or p.state.level<50: return result(false,"vitamin_requires_level_50_non_ditto")
		changed=p.change_iv(str(EV_ITEMS[id]),1)
		if changed: p.change_happiness("vitamin")
	elif POWER_ITEMS.has(id):
		changed=p.change_iv(str(POWER_ITEMS[id]),1)
		if changed: p.state.happiness=maxi(0,int(p.state.happiness)-50)
	elif id in ["SUPERHOT","MACHOBRACE"]:
		var old:=int(p.state.happiness)
		p.state.happiness=mini(255,old+(60 if id=="SUPERHOT" else 50)); changed=old!=p.state.happiness
	elif FEATHERS.has(id): changed=p.change_contest(str(FEATHERS[id]),20)
	elif EV_BERRIES.has(id):
		var stat:=str(EV_BERRIES[id]); var old:=int(p.state.ev[stat]); var old_hp:=int(p.stats().HP)
		p.state.ev[stat]=maxi(0,old-10)
		if p.state.hp>0: p.state.hp=clampi(int(p.state.hp)+int(p.stats().HP)-old_hp,1,int(p.stats().HP))
		changed=p.change_happiness("evberry") or old!=p.state.ev[stat]
	elif id in ["ABILITYCAPSULE","ABILITYPATCH"]:
		var species:=p.species_record(); var normal:Array=species.get("abilities",[]); var hidden:Array=species.get("hidden_abilities",[])
		if p.state.base_species=="ZYGARDE" or p.state.ability in hidden: return result(false,"ability_restricted")
		var next_ability:=""
		if id=="ABILITYCAPSULE" and normal.size()>=2: next_ability=str(normal[1] if p.state.ability==normal[0] else normal[0])
		elif id=="ABILITYPATCH" and not hidden.is_empty(): next_ability=str(hidden[0])
		if not next_ability.is_empty() and next_ability!=p.state.ability: p.state.ability=next_ability; changed=true
	elif id.ends_with("MINT"):
		var nature:=id.trim_suffix("MINT")
		if nature not in p.NATURES: return result(false,"effect_not_implemented")
		changed=p.state.stat_nature!=nature; p.state.stat_nature=nature
	elif id in FORM_ITEMS:
		if p.state.hp<=0: return result(false,"fainted_target")
		var species:=str(p.state.base_species); var old_form:=int(p.state.form); var form:=-1
		if id=="GRACIDEA" and species=="SHAYMIN" and old_form==0 and p.state.status!="FROZEN" and context.get("time","") in ["morning","day","afternoon","evening"]: form=1
		elif species=="ORICORIO": form=int({"REDNECTAR":0,"YELLOWNECTAR":1,"PINKNECTAR":2,"PURPLENECTAR":3}.get(id,-1))
		elif id=="REVEALGLASS" and species in ["TORNADUS","THUNDURUS","LANDORUS"] and old_form in [0,1]: form=1-old_form
		elif id=="PRISONBOTTLE" and species=="HOOPA" and old_form in [0,1]: form=1-old_form
		if form<0 or form==old_form: return result(false,"invalid_form_target")
		var exact:=p.catalog.exact_species(species,form)
		if exact.is_empty(): return result(false,"missing_exact_form")
		changed=p.change_species(str(exact.id))
	elif EXP_CANDIES.has(id) or id=="RARECANDY":
		if int(p.state.level)>=p.MAX_LEVEL: return result(false,"max_level")
		var amount:=int(EXP_CANDIES.get(id,0))
		if id=="RARECANDY": amount=p.exp_at(int(p.state.level)+1,str(p.species_record().growth_rate))-int(p.state.exp)
		var before:=int(p.state.exp)
		learned=p.gain_experience(amount)
		changed=int(p.state.exp)>before
	else: return result(false,"effect_not_implemented")
	if changed:
		match id:
			"ENERGYPOWDER","HEALPOWDER": p.change_happiness("powder")
			"ENERGYROOT": p.change_happiness("energyroot")
			"REVIVALHERB": p.change_happiness("revivalherb")
	return result(changed,"applied" if changed else "no_effect",{"learnable_moves":learned})

static func battle_recovery_supported(id:String) -> bool:
	# These handlers mutate persistent Pokémon only; battle-local stages, volatile
	# effects, Heal Block, turn consumption and AI remain with the future battle owner.
	return HP_ITEMS.has(id) or STATUS_ITEMS.has(id) or id in ["SITRUSBERRY","FULLRESTORE","REVIVE","MAXREVIVE","REVIVALHERB","ETHER","MAXETHER","LEPPABERRY","ELIXIR","MAXELIXIR"]
