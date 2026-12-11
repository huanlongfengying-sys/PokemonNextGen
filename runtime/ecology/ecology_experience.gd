extends RefCounted
## Only the canonical PokemonIndividual owns EXP and level. This module
## converts completed physical receipts into fractional EXP, never levels.
const SCALE:=1000000
const LEVEL_GAP:=0.8
const MATURITY:=0.96
const FOOD:Dictionary={"leaf":[2.5,5],"seed":[14.0,5],"nectar":[18.0,10],"water":[0.5,1],"pupal_reserve":[18.0,10]}
const ACTIVITY:Dictionary={"play_completed":true,"game_completed":true,"leisure_completed":true,"exercise_completed":true,"feed_chick":true,"courtship_completed":true,"nest_material":true,"region_crossed":true}
const CATEGORIES=["play","exercise","care","explore","escape","spar"]
static func gap_factor(level:int,source:int)->float:
	return pow(LEVEL_GAP,maxi(0,level-source))
static func maturity_factor(level:int)->float:
	return pow(MATURITY,maxi(0,level-10))
static func strength_band(level:int)->String:
	if level>=80: return "神兽级实力"
	if level>=50: return "霸主级实力"
	if level>=30: return "首领级实力"
	if level>=20: return "精英级实力"
	if level>=10: return "成熟级实力"
	return "基础成长"
static func effective(level:int,source:int,base:float,early_life:bool=false)->float:
	# Juvenile nutrition is fully useful through Lv10. From Lv11 onward
	# the grace source loses one rank per level until actual food quality
	# takes over; high-level food remains meaningfully different.
	var source_rank:int=maxi(10,source) if early_life and level<=10 else maxi(20-level,source) if early_life else source
	return maxf(0.0,base)*gap_factor(level,source_rank)*maturity_factor(level)
static func eligible(a:Dictionary)->bool:
	return a.get("alive",false) and not a.get("is_egg",true) and int(a.get("hp",0))>0 and int(a.get("level",100))<100 and not a.has("projection")
static func grant(w,a:Dictionary,source:int,base:float,reason:String,early_life:bool=false,proof:Dictionary={})->int:
	if not eligible(a) or not is_same(w.animals.get(a.uid,{}),a) or source<1 or source>100 or not is_finite(base) or base<=0: return 0
	var level:int=a.level; var old:int=a.exp
	var raw:=effective(level,source,base,early_life)
	var micro:=roundi(raw*SCALE)+int(a.get("exp_fraction",0))
	var whole:=floori(float(micro)/SCALE)
	var fraction:=micro%SCALE
	if whole>0 and not w.individual.add_experience(a,whole): return 0
	a.exp_fraction=0 if a.level>=100 else fraction
	var credited:int=int(a.exp)-old
	if credited>0:
		if w.duel_of(a.uid)=="": w.Realtime.Program.prune_chain(w,a)
		w.totals.exp_earned=int(w.totals.get("exp_earned",0))+credited
		w.event("experience_gained",a.uid,{"reason":reason,"source_level":source,"base":base,"before":old,"after":a.exp,"levels":[level,a.level],"amount":credited,"proof":proof})
	return credited
static func nutrition(w,a:Dictionary,kind:String,amount:float,source_level:int=0)->int:
	if not FOOD.has(kind) or not is_finite(amount) or amount<=0 or not is_same(w.animals.get(a.uid,{}),a): return 0
	w.Waste.intake(w,a,kind,amount*w.Profiles.Size.demand(a,w.Profiles.get_profile(a)))
	var row:Array=FOOD[kind]
	return grant(w,a,source_level if source_level>0 else int(row[1]),amount*float(row[0]),"nutrition:"+kind,true,{"amount":amount})
static func repetition(w,a:Dictionary,category:String)->float:
	var day:=floori(float(w.minute)/1440.0)
	var usage:Dictionary=a.get("exp_activity",{})
	if usage.get("day",-1)!=day: usage={"day":day,"counts":{}}
	var n:int=usage.counts.get(category,0)
	usage.counts[category]=mini(64,n+1)
	a.exp_activity=usage
	return pow(0.8,n)
static func activity(w,a:Dictionary,kind:String,d:Dictionary)->void:
	if not eligible(a) or not ACTIVITY.has(kind) or w.duel_of(a.uid)!="": return
	var base:=0.0; var level:=10; var category:="play"
	match kind:
		"play_completed","game_completed","leisure_completed":
			if d.get("role","performer")=="watcher": return
			var minutes:float=clampf(float(d.get("minutes",0)),0.0,180.0)
			var strenuous:bool=str(d.get("mode","")) in ["chase","race","hop","roll","tree_circuit","glide_course","dive_course","obstacle_course","formation_flight","stretching"]
			category="exercise" if strenuous else "play"
			base=minutes*(1.0 if strenuous else 0.5)
			level=15 if strenuous else 10
		"exercise_completed":
			if d.get("session","")!="": return # same leisure session pays once on completion
			if not d.get("route") is Array or d.route.size()<2: return
			category="exercise"; level=15; base=minf(20.0,float(d.route.size())*2.0)
		"feed_chick":
			category="care"; level=15; base=clampf(float(d.get("amount",0)),0.0,5.0)*2.0
		"courtship_completed":
			category="care"; level=10; base=10.0
		"nest_material":
			category="care"; level=15; base=clampf(float(d.get("amount",0)),0.0,10.0)
		"region_crossed":
			var region:String=str(d.get("to",""))
			if region=="" or not w.inside(w.pos(a.cell)) or str(w.region_id(w.pos(a.cell)))!=region: return
			var seen:Array=a.get("exp_regions",[])
			if region in seen: return
			seen.append(region); a.exp_regions=seen
			category="explore"; level=10; base=20.0
	if base<=0: return
	grant(w,a,level,base*repetition(w,a,category),kind,true,{"category":category})
	if kind=="play_completed" and w.animals.has(d.get("partner")):
		var partner:Dictionary=w.animals[d.partner]
		if eligible(partner) and partner.get("play_partner","")==a.uid and int(partner.get("play_minutes",0))==int(d.minutes):
			grant(w,partner,level,base*repetition(w,partner,category),kind,true,{"category":category,"partner":a.uid})
static func escape(w,a:Dictionary,d:Dictionary)->void:
	if not eligible(a) or d.get("kind") not in ["enemy","predator","hit"] or not w.animals.has(d.get("source")): return
	var foe:Dictionary=w.animals[d.source]
	if not d.get("origin") is Array or d.origin.size()!=2: return
	if d.phase!="hidden" and w.distance(w.pos(d.origin),w.pos(a.cell))<2: return
	if d.get("countered",false): return # actual combat settlement owns reward
	grant(w,a,int(foe.level),maxf(5.0,float(w.individual.species(foe).base_exp)*float(foe.level)/25.0)*repetition(w,a,"escape"),"escape",false,{"enemy":foe.uid})
static func settle_combat(w,s:Dictionary,result:String)->void:
	# Called only at removal of an authoritative session. A second finish
	# cannot pay; no experience on attack starts, misses or fake victories.
	if result not in ["knockout","round_limit","interrupted"]: return
	if s.get("group",false):
		settle_group(w,s); return
	var rows:Dictionary={}
	for e in w.events:
		if e.kind!="battle_action" or e.data.get("session")!=s.id or e.uid not in s.ids or e.data.get("target") not in s.ids or e.data.get("effect") not in ["damage","combo"]: continue
		var amount:int=int(e.data.get("combo_damage",e.data.get("damage",0)))
		if amount<=0: continue
		var row:Dictionary=rows.get(e.uid,{"damage":0,"ko":false})
		row.damage+=amount; row.ko=bool(row.ko) or int(e.data.hp_after)==0
		rows[e.uid]=row
	# Freeze pre-settlement opponent levels before either participant grows.
	var levels:Dictionary={}; var records:Dictionary={}; var max_hp:Dictionary={}
	for uid in s.ids:
		levels[uid]=int(w.animals[uid].level); records[uid]=w.individual.species(w.animals[uid])
		max_hp[uid]=int(w.individual.stats(w.animals[uid]).HP)
	for uid in s.ids:
		if not rows.has(uid): continue
		var a:Dictionary=w.animals[uid]; var foe_id:String=s.ids[1] if uid==s.ids[0] else s.ids[0]
		var b:Dictionary=w.animals[foe_id]; var row:Dictionary=rows[uid]
		if not eligible(a): continue
		var won:bool=result=="knockout" and row.ko and int(b.hp)==0
		var hostile:bool=s.has("predator") or s.has("defender") or s.has("bird_conflict") or s.has("rampage")
		var base:float=float(records[foe_id].base_exp)*float(levels[foe_id])/5.0
		if not won:
			base*=0.35*minf(1.0,float(row.damage)/maxf(1.0,float(max_hp[foe_id])))
		if not hostile: base*=0.65*repetition(w,a,"spar")
		grant(w,a,int(levels[foe_id]),base,"battle_victory" if won else "battle_practice",false,{"session":s.id,"enemy":foe_id,"damage":row.damage})
		if won:
			var p=w.individual.unit(a)
			for stat in records[foe_id].get("evs",{}):
				p.add_ev(str(stat),floori(float(records[foe_id].evs[stat])*gap_factor(int(levels[uid]),int(levels[foe_id]))))
static func settle_group(w,s:Dictionary)->void:
	var rows:Dictionary={}
	for e in w.events:
		var d:Dictionary=e.data
		if e.kind!="hit" or d.get("session")!=s.id or d.get("attacker") not in s.ids or e.uid not in s.ids: continue
		var key:String=d.attacker+"|"+e.uid
		rows[key]=int(rows.get(key,0))+int(d.amount)
	var levels:Dictionary={}; var caps:Dictionary={}; var species:Dictionary={}
	for uid in s.ids:
		levels[uid]=int(w.animals[uid].level); caps[uid]=int(w.individual.stats(w.animals[uid]).HP); species[uid]=w.individual.species(w.animals[uid])
	for uid in s.ids:
		var a:Dictionary=w.animals[uid]
		if not eligible(a): continue
		for foe in s.ids:
			var amount:int=int(rows.get(uid+"|"+foe,0))
			if amount<=0: continue
			var base:float=float(species[foe].base_exp)*float(levels[foe])/5.0*0.35*minf(1.0,float(amount)/maxf(1.0,float(caps[foe])))*0.65*repetition(w,a,"spar")
			grant(w,a,int(levels[foe]),base,"battle_practice",false,{"session":s.id,"enemy":foe,"damage":amount})
static func valid(w,a:Dictionary,now:int)->bool:
	if a.has("move_memory"):
		if not a.move_memory is Dictionary or a.move_memory.size()>100: return false
		for move in a.move_memory:
			var row:Variant=a.move_memory[move]
			if (not w.Realtime.Program.Capability.internal(str(move)) and not w.individual.catalog.has_record("moves",str(move))) or not row is Dictionary or row.size()!=4: return false
			for k in ["seen","hit","avoided","last_serial"]:
				if not w.Combat.integral(row.get(k)) or row[k]<0: return false
			if row.seen<1 or row.seen>10000 or row.hit+row.avoided>row.seen or row.last_serial<row.seen: return false
	if a.has("exp_fraction") and (not w.Combat.integral(a.exp_fraction) or a.exp_fraction<0 or a.exp_fraction>=SCALE or (a.level>=100 and a.exp_fraction!=0)): return false
	if a.has("exp_activity"):
		var d:Variant=a.exp_activity
		if not d is Dictionary or not w.Combat.integral(d.get("day")) or d.day<0 or d.day>floori(float(now)/1440.0) or not d.get("counts") is Dictionary: return false
		for k in d.counts:
			if k not in CATEGORIES or not w.Combat.integral(d.counts[k]) or d.counts[k]<1 or d.counts[k]>64: return false
	if a.has("exp_regions"):
		if not a.exp_regions is Array or a.exp_regions.size()>2: return false
		var seen:Dictionary={}
		for r in a.exp_regions:
			if r not in [str(w.WEST_ID),str(w.EAST_ID)] or seen.has(r): return false
			seen[r]=true
	return true
static func move_familiarity(a:Dictionary,move:String)->float:
	var row:Dictionary=a.get("move_memory",{}).get(move,{})
	var evidence:=float(row.get("seen",0))+0.5*float(row.get("hit",0))+0.75*float(row.get("avoided",0))
	var smart:=clampf(float(a.get("contest",{}).get("smart",0))/255.0,0,1)
	return 1.0-exp(-evidence/(20.0-12.0*smart))
static func observe_move(a:Dictionary,move:String,serial:int,hit:bool,avoided:bool)->bool:
	if serial<=0 or a.is_egg or move=="" or (hit and avoided): return false
	var ledger:Dictionary=a.get("move_memory",{})
	if not ledger.has(move) and ledger.size()>=100:
		var oldest:="";var first:=9223372036854775807
		for k in ledger:
			if int(ledger[k].last_serial)<first:first=int(ledger[k].last_serial);oldest=k
		ledger.erase(oldest)
	var row:Dictionary=ledger.get(move,{"seen":0,"hit":0,"avoided":0,"last_serial":0})
	if serial<=int(row.last_serial): return false
	row.last_serial=serial
	if int(row.seen)<10000:
		row.seen=int(row.seen)+1
		if hit: row.hit=int(row.hit)+1
		if avoided: row.avoided=int(row.avoided)+1
	ledger[move]=row; a.move_memory=ledger
	return true
