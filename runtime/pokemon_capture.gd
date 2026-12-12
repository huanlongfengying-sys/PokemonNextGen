class_name NextGenPokemonCapture
extends RefCounted
## Native catch math. No wild encounters are created by this module.
const BALLS := ["POKEBALL","GREATBALL","ULTRABALL","MASTERBALL","SAFARIBALL","SPORTBALL","NETBALL","DIVEBALL","NESTBALL","REPEATBALL","TIMERBALL","LUXURYBALL","PREMIERBALL","DUSKBALL","HEALBALL","QUICKBALL","CHERISHBALL","FASTBALL","LEVELBALL","LUREBALL","HEAVYBALL","LOVEBALL","FRIENDBALL","MOONBALL","DREAMBALL","BEASTBALL","HISUIANPOKEBALL","HISUIANGREATBALL","HISUIANULTRABALL","HISUIANHEAVYBALL","LEADENBALL","GIGATONBALL","FEATHERBALL","WINGBALL","JETBALL","STRANGEBALL","ORIGINBALL","XZ_XENOBALL","XZ_OLDBALL","XZ_TERRORBALL","XZ_SILVABALL","XZ_GEOBALL","HOPEBALL","SHINYBALL","HYPERBALL","PERFECTAMETHYSTBALL","FORESTBALL","VOLCANOBALL","STORMBALL","FORTRESSBALL","COLLECTORBALL","TITANBALL","CHORUSBALL","SACREDBALL","CHALLENGEBALL","CLOCKBALL","AEGISBALL","CURSEDBALL","IN_MASTERBALL2","IN_NUZLOCKEBALL","IN_DELTABALL","IN_SNOREBALL","IN_ANCIENTBALL","GIGABALL"]
const HOPE_TYPE_BALLS := {"FORESTBALL":[3.5,["GRASS","BUG"]],"VOLCANOBALL":[3.0,["GROUND","FIRE","ROCK"]],"STORMBALL":[3.5,["FLYING","ELECTRIC"]],"FORTRESSBALL":[3.5,["ICE","STEEL"]],"AEGISBALL":[3.5,["STEEL","GHOST"]]}

static func compatible_ball(species:Dictionary,ball:String)->bool:
	var required:String=species.get("required_capture_ball","")
	return required=="" or required==ball

static func rate_for(p: NextGenPokemonIndividual,ball: String,ctx: Dictionary) -> float:
	var species:=p.species_record(); var s:=p.state
	var rate:=float(species.get("catch_rate",0)); var types:Array=species.get("types",[])
	var ultra:bool="UltraBeast" in species.get("flags",[])
	if ultra and ball!="BEASTBALL": rate/=10.0
	else:
		match ball:
			"GREATBALL","SPORTBALL": rate*=1.5
			"ULTRABALL": rate*=2.0
			"GIGABALL": rate=floor(rate*3.0)
			"SAFARIBALL": rate*=1.5 if ctx.get("safari",false) else 1.0
			"NETBALL":
				if "BUG" in types or "WATER" in types: rate*=3.5
			"DIVEBALL":
				if ctx.get("environment","")=="Underwater": rate*=3.5
			"NESTBALL":
				if s.level<=30: rate*=maxf((41.0-float(s.level))/10.0,1.0)
			"REPEATBALL":
				if s.base_species in ctx.get("owned_species",[]): rate*=3.5
			"TIMERBALL": rate*=minf(1.0+0.3*maxi(0,int(ctx.get("turn",0))),4.0)
			"DUSKBALL":
				if ctx.get("night_or_cave",false): rate*=3.0
			"QUICKBALL":
				if int(ctx.get("turn",-1))==0: rate*=5.0
			"FASTBALL":
				if int(species.base_stats.SPEED)>=100: rate*=4.0
				rate=minf(rate,255)
			"LEVELBALL":
				var level:=int(ctx.get("max_active_level",0))
				if level>=int(s.level)*4: rate*=8
				elif level>=int(s.level)*2: rate*=4
				elif level>int(s.level): rate*=2
				rate=minf(rate,255)
			"LUREBALL":
				if ctx.get("fishing",false): rate*=5
				rate=minf(rate,255)
			"HEAVYBALL":
				# Preserve source behavior: native code reads base SPEED rather than weight.
				if rate<=0: return 0.0
				var weight:=int(species.base_stats.SPEED)
				if weight>=3000: rate+=30
				elif weight>=2000: rate+=20
				elif weight<1000: rate-=20
				rate=clampf(rate,1,255)
			"LOVEBALL":
				for active in ctx.get("active_party",[]):
					if active.get("base_species")==s.base_species and active.get("gender") in ["MALE","FEMALE"] and s.gender in ["MALE","FEMALE"] and active.gender!=s.gender: rate*=8; break
				rate=minf(rate,255)
			"MOONBALL":
				if family_uses_moonstone(p): rate*=4
				rate=minf(rate,255)
			"DREAMBALL":
				if s.status=="SLEEP": rate*=4
			"BEASTBALL": rate*=5.0 if ultra else 0.1
			"HISUIANPOKEBALL": rate*=1.1
			"HISUIANGREATBALL": rate*=1.6
			"HISUIANULTRABALL": rate*=2.6
			"HISUIANHEAVYBALL": rate*=2.0 if int(species.base_stats.SPEED)<=50 else 1.0
			"LEADENBALL": rate*=3.0 if int(species.base_stats.SPEED)<=50 else 2.0
			"GIGATONBALL": rate*=4.0 if int(species.base_stats.SPEED)<=50 else 3.0
			"FEATHERBALL": rate*=2.0 if ctx.get("airborne",false) or int(species.base_stats.SPEED)>=100 else 1.0
			"WINGBALL": rate*=3.0 if ctx.get("airborne",false) or int(species.base_stats.SPEED)>=100 else 2.0
			"JETBALL": rate*=4.0 if ctx.get("airborne",false) or int(species.base_stats.SPEED)>=100 else 3.0
			"XZ_XENOBALL": rate*=5.0
			"XZ_OLDBALL": rate*=2.0
			"XZ_TERRORBALL":
				if "GHOST" in types or "DARK" in types or "POISON" in types: rate*=3.0
			"XZ_SILVABALL":
				if "GRASS" in types or "FLYING" in types or "BUG" in types: rate*=3.0
			"XZ_GEOBALL":
				if "GROUND" in types or "ROCK" in types or "FIRE" in types: rate*=3.0
			"HYPERBALL": rate*=4.0
			"CURSEDBALL": rate*=7.0
			"SHINYBALL":
				if s.shiny: rate*=5.0
			"SACREDBALL":
				if s.status=="NONE": rate*=3.5
			"CHALLENGEBALL":
				if int(s.hp)*2>int(p.stats().HP): rate*=4.0
			"CLOCKBALL":
				if int(ctx.get("turn",0))%2==1: rate*=3.5
			"TITANBALL":
				if int(species.base_stats.SPEED)<=70: rate*=4.0
			"COLLECTORBALL":
				if s.base_species not in ctx.get("owned_species",[]): rate*=2.5
			"CHORUSBALL": rate*=minf(1+0.5*int(ctx.get("hope_chorus",0)),4.0)
			"HOPEBALL": rate=rate+4.0 if s.base_species=="MIDLIGHT" else rate*3.0 if s.base_species=="GARDEVOIRH" else 0.0
			"PERFECTAMETHYSTBALL": rate=rate*7000000.0 if s.base_species=="GARDEVOIRH" else 0.0
			"IN_NUZLOCKEBALL": rate=floor(rate*2.5)
			"IN_DELTABALL":
				if ctx.get("original_delta",false): rate*=4.0
			"IN_ANCIENTBALL":
				if ctx.get("insurgence_legendary",false): rate*=8.0
		if HOPE_TYPE_BALLS.has(ball):
			var rule:Array=HOPE_TYPE_BALLS[ball]
			for type in rule[1]:
				if type in types: rate*=float(rule[0]); break
	if ctx.get("safari",false) and ball!="SAFARIBALL": rate/=10.0
	return rate

static func family_uses_moonstone(p: NextGenPokemonIndividual) -> bool:
	var pending:Array=[str(p.state.species_id)]; var seen:Dictionary={}
	while not pending.is_empty():
		var id:String=pending.pop_front()
		if seen.has(id): continue
		seen[id]=true
		for e in p.catalog.get_record("species",id).get("evolutions",[]):
			if not e is Array or e.size()<4: continue
			if str(e[1]).begins_with("Item") and e[2]=="MOONSTONE": return true
			if not seen.has(str(e[0])): pending.append(str(e[0]))
	return false

static func attempt(p: NextGenPokemonIndividual,ball: String,ctx: Dictionary,rng: RandomNumberGenerator) -> Dictionary:
	if ball not in BALLS: return {"ok":false,"reason":"ball_effect_not_ported"}
	if not compatible_ball(p.species_record(),ball):return {"ok":false,"reason":"incompatible_ball"}
	if rng==null or p.state.is_egg or p.state.hp<=0 or not ctx.get("wild",false) or ctx.get("capture_forbidden",true): return {"ok":false,"reason":"invalid_capture_target"}
	# Hope program locks are supplied by the region owner; never guess story flags.
	if ctx.get("hope_active",false):
		if not ctx.get("hope_capture_rules_checked",false): return {"ok":false,"reason":"hope_rules_unverified"}
		if p.state.base_species=="GARDEVOIRH" and ball not in ["HOPEBALL","PERFECTAMETHYSTBALL"]: return {"ok":false,"reason":"hope_ball_required"}
		if p.state.base_species=="MIDLIGHT" and ball!="HOPEBALL": return {"ok":false,"reason":"hope_ball_required"}
	if ball=="IN_DELTABALL" and not ctx.has("original_delta"): return {"ok":false,"reason":"delta_classification_missing"}
	if ball=="IN_ANCIENTBALL" and not ctx.has("insurgence_legendary"): return {"ok":false,"reason":"legendary_classification_missing"}
	if ball=="IN_SNOREBALL":
		if not ctx.has("can_inflict_sleep"): return {"ok":false,"reason":"battle_sleep_check_missing"}
		if ctx.can_inflict_sleep and p.state.status=="NONE": p.state.status="SLEEP"; p.state.status_turns=2
	var hp:=int(p.stats().HP); var rate:=rate_for(p,ball,ctx)
	var x:float=(3.0*hp-2.0*float(p.state.hp))*rate/(3.0*hp)
	x*=clampf(float(ctx.get("physical_resistance_multiplier",1.0)),0.35,1.9)
	if p.state.status in ["SLEEP","FROZEN"]: x*=2.5
	elif p.state.status!="NONE": x*=1.5
	x=maxf(1,floor(x))
	if ball in ["MASTERBALL","IN_MASTERBALL2"] or (ball=="SHINYBALL" and ctx.get("insurgence_active",false) and p.state.shiny) or (ball=="ORIGINBALL" and p.state.base_species in ["DIALGA","PALKIA","GIRATINA"] and p.state.form==1) or x>=255: return {"ok":true,"caught":true,"shakes":4,"critical":false}
	var y:=floori(65536.0/pow(255.0/x,0.1875)); var dex:=int(ctx.get("owned_count",0)); var mod:=0
	for n in [30,150,300,450,600]:
		if dex>n: mod+=1
	if ctx.get("catching_charm",false): mod*=2
	var critical:=floori(x*mod/12.0)
	if critical>0 and rng.randi_range(0,255)<critical:
		var caught:=rng.randi_range(0,65535)<y
		return {"ok":true,"caught":caught,"shakes":4 if caught else 0,"critical":true}
	var shakes:=0
	for i in range(4):
		if rng.randi_range(0,65535)>=y: break
		shakes+=1
	return {"ok":true,"caught":shakes==4,"shakes":shakes,"critical":false}

static func on_catch(p: NextGenPokemonIndividual,ball: String,trainer: String,map_id: int) -> void:
	p.state.ball=ball; p.state.original_trainer=trainer; p.state.obtained_map=map_id
	if ball in ["HEALBALL","IN_NUZLOCKEBALL"]:
		p.state.hp=int(p.stats().HP); p.state.status="NONE"; p.state.status_turns=0
		for move in p.state.moves: move.pp=p.max_pp(str(move.id),int(move.pp_ups))
	elif ball=="FRIENDBALL": p.state.happiness=200
