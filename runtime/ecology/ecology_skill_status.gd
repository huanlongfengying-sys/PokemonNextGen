extends RefCounted
## DISCHARGE's native 30% paralysis chance, scaled by the electric share.
## The existing PokemonIndividual status/status_turns are the sole owner.
## Ecology adaptation: six biological ticks; no second status clock.
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const TICKS:=6
const FUNCTIONS={"BurnTarget":"BURN","PoisonTarget":"POISON","FreezeTarget":"FROZEN","ParalyzeTarget":"PARALYSIS","SleepTarget":"SLEEP"}
const DURATIONS={"BURN":12,"POISON":12,"FROZEN":3,"PARALYSIS":6,"SLEEP":3}
const POWDERS=["POISONPOWDER","SLEEPPOWDER","STUNSPORE"]
## Generic material contact has a bounded independent chance; the named
## move catalog still supplies the exact behavior of legacy recipes.
const INNATE={
	"CAPABILITY_BURN":["BURN","FIRE",30],
	"CAPABILITY_POISON":["POISON","POISON",30],
	"CAPABILITY_FREEZE":["FROZEN","ICE",10],
	"CAPABILITY_PARALYZE":["PARALYSIS","ELECTRIC",30],
	"CAPABILITY_SLEEP":["SLEEP","GRASS",30]
}
static func spec(w,move:String)->Dictionary:
	if INNATE.has(move):
		var info:Array=INNATE[move]
		return {"status":info[0],"type":info[1],"chance":info[2],"duration":DURATIONS[info[0]],"contact_only":false}
	if not w.individual.catalog.has_record("moves",move): return {}
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	var status:String=FUNCTIONS.get(row.get("function_code",""),"")
	if status=="": return {}
	return {"status":status,"type":row.type,"chance":100 if int(row.category)==2 else int(row.get("effect_chance",0)),"duration":DURATIONS[status],"contact_only":int(row.category)==2}
static func immune(status:String,move:String,types:Array,ability:String,item:String)->bool:
	if (move in POWDERS or move=="CAPABILITY_SLEEP") and ("GRASS" in types or ability=="OVERCOAT" or item=="SAFETYGOGGLES"): return true
	match status:
		"BURN": return "FIRE" in types or ability in ["WATERVEIL","WATERBUBBLE"]
		"POISON": return "POISON" in types or "STEEL" in types or ability=="IMMUNITY"
		"FROZEN": return "ICE" in types or ability=="MAGMAARMOR"
		"PARALYSIS": return "ELECTRIC" in types or ability=="LIMBER"
		"SLEEP": return ability in ["INSOMNIA","VITALSPIRIT","SWEETVEIL"]
	return true
static func immobile(a:Dictionary)->bool:
	return a.get("status") in ["SLEEP","FROZEN"]
static func slow(a:Dictionary)->float:
	return 0.0 if immobile(a) else 0.5 if a.get("status")=="PARALYSIS" else 1.0
static func actual_effect(w,a:Dictionary,b:Dictionary,m:Dictionary,hit:int,contact_share:int=100)->Dictionary:
	var recipe:Dictionary=m.attack.get("program",{})
	if recipe.is_empty() or not b.alive or b.hp<=0 or not Stamina.valid_cost(m.attack,recipe.base): return {}
	var row:=spec(w,recipe.base)
	if row.is_empty() or row.contact_only!=(hit==0): return {}
	var share:int=int(recipe.mix.get(row.type,0)); var chance:=floori(float(row.chance)*share*contact_share/10000.0)
	var ability:String=w.Realtime.TransformSkill.ability(b); var types:Array=w.Realtime.TransformSkill.types(w,b)
	var blocked:bool=immune(row.status,recipe.base,types,ability,b.held_item) or (row.status=="PARALYSIS" and row.type=="ELECTRIC" and "GROUND" in types)
	var roll:int=w.rng.randi_range(1,100); var before:String=b.status
	var applied:bool=not blocked and before=="NONE" and roll<=chance
	if applied: b.status=row.status; b.status_turns=row.duration
	return {"move":recipe.base,"status":row.status,"share":share,"contact_share":contact_share,"chance":chance,"roll":roll,"immune":blocked,"before":before,"applied":applied,"duration":row.duration,"ability":ability,"item":b.held_item,"hit":hit}
static func apply(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,contact_share:int=100)->Dictionary:
	var p:Dictionary=m.attack.get("program",{})
	if p.is_empty() or not b.alive or b.hp<=0 or not Stamina.valid_cost(m.attack,p.base): return {}
	if p.base!="DISCHARGE" and spec(w,p.base).is_empty(): return {}
	var serial:int=int(w.totals.get("hit_serial",0))
	var found:bool=w.recent_events("hit").any(func(e):return e.uid==b.uid and e.data.serial==serial and e.data.attacker==a.uid and e.data.session==s.id and e.data.move==p.base and e.data.rt.attack==m.attack.id)
	if not found: return {}
	if p.base!="DISCHARGE": return actual_effect(w,a,b,m,serial,contact_share)
	var immune:bool="ELECTRIC" in w.individual.species(b).types or b.ability=="LIMBER"
	var share:int=int(p.mix.get("ELECTRIC",0))
	var chance:int=floori(30.0*share/100.0)
	var before:String=b.status; var roll:int=w.rng.randi_range(1,100)
	var applied:bool=not immune and before=="NONE" and roll<=chance
	if applied: b.status="PARALYSIS"; b.status_turns=TICKS
	w.event("skill_paralysis",b.uid,{"source":a.uid,"session":s.id,"attack":int(m.attack.id),"hit":serial,"share":share,"chance":chance,"roll":roll,"immune":immune,"before":before,"applied":applied,"ability":b.ability})
	return {}
static func tick(w,a:Dictionary)->void:
	if not a.alive or a.hp<=0 or not DURATIONS.has(a.status) or int(a.status_turns)<=0: return
	var status:String=a.status
	if status in ["BURN","POISON"]:
		var before:float=float(a.hp)+float(a.hp_residual)
		Vitals.harm(w,a,2.0 if status=="BURN" else 3.0)
		w.event("skill_status_damage",a.uid,{"status":status,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":Vitals.maximum(a)})
		if a.hp==0: w.Motor.knockout_air(w,a); return
	a.status_turns=int(a.status_turns)-1
	if a.status_turns==0:
		a.status="NONE"
		w.event("skill_paralysis_recovered" if status=="PARALYSIS" else "skill_status_recovered",a.uid,{} if status=="PARALYSIS" else {"status":status})
static func stalled(w,s:Dictionary,a:Dictionary)->bool:
	if immobile(a): return true
	if a.status!="PARALYSIS": return false
	var roll:int=w.rng.randi_range(1,100)
	if roll>25: return false
	w.event("skill_paralysis_stalled",a.uid,{"session":s.id,"tick":int(s.rt.ticks),"roll":roll})
	return true
static func valid_effect(w,p:Variant,recipe:Dictionary,types:Array)->bool:
	if not p is Dictionary or p.size()!=13 or p.get("move")!=recipe.get("base") or not p.get("applied") is bool or not p.get("immune") is bool or not p.get("before") is String or not p.get("ability") is String or not p.get("item") is String: return false
	var row:=spec(w,recipe.base)
	if row.is_empty() or p.get("status")!=row.status: return false
	for k in ["share","contact_share","chance","roll","duration","hit"]:
		if not Stamina.integer(p.get(k)): return false
	if p.share!=recipe.mix.get(row.type,0) or p.contact_share<10 or p.contact_share>100 or p.chance!=floori(float(row.chance)*p.share*p.contact_share/10000.0) or p.roll<1 or p.roll>100 or p.duration!=row.duration or p.hit<0 or row.contact_only!=(p.hit==0): return false
	var blocked:bool=immune(row.status,recipe.base,types,p.ability,p.item) or (row.status=="PARALYSIS" and row.type=="ELECTRIC" and "GROUND" in types)
	return p.immune==blocked and p.applied==(not blocked and p.before=="NONE" and p.roll<=p.chance)
static func valid_new_history(w,actors:Dictionary,events:Array,now:int)->bool:
	var hits:Dictionary={}; var live:Dictionary={}; var first:=0; var used:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="hit":
			if first==0: first=int(d.serial)
			hits[int(d.serial)]=e
			if d.get("hp_after",1)==0: live.erase(e.uid)
		elif e.kind=="battle_action" and d.get("rt",{}).has("status_effect"):
			var p:Variant=d.rt.status_effect
			var target:String=d.target
			var species:Dictionary=w.individual.catalog.get_record("species",str(d.get("target_body_species",d.body_species)))
			if not actors.has(target) or species.is_empty() or not d.get("program") is Dictionary or not valid_effect(w,p,d.program,species.types) or d.rt.reason!="contact": return false
			if p.contact_share!=int(d.rt.get("air_contact",d.rt.get("carrier",{})).get("share",100)): return false
			if p.hit>0:
				if d.damage<=0 or used.has(int(p.hit)): return false
				used[int(p.hit)]=true
				if p.hit>=first and first>0:
					var h:Dictionary=hits.get(int(p.hit),{})
					if h.is_empty() or h.uid!=target or h.data.attacker!=e.uid or h.data.move!=d.move or h.data.session!=d.session or h.data.rt.attack!=d.rt.attack or h.data.amount!=d.damage: return false
			elif (d.effect=="status")!=p.applied or d.damage!=0: return false
			if p.applied: live[target]={"status":p.status,"until":int(e.minute)+int(p.duration)*5}
		elif e.kind=="battle_action" and d.get("rt",{}).has("payload_status"):
			var p:Dictionary=d.rt.payload_status
			if not actors.has(d.target) or not w.Realtime.Program.has_payload(d.get("program",{})): return false
			if p.applied: live[d.target]={"status":p.status,"until":int(e.minute)+int(p.duration)*5}
		elif e.kind=="world_field_pulse" and d.get("effects",{}).get("payload_status",{}).get("applied",false):
			var p:Dictionary=d.effects.payload_status
			if not actors.has(d.target): return false
			live[d.target]={"status":p.status,"until":int(e.minute)+int(p.duration)*5}
		elif e.kind in ["ecology_knockout","regional_transfer_out","regional_transfer_in"]:
			live.erase(e.uid)
		elif e.kind=="skill_status_damage":
			if not actors.has(e.uid) or d.get("status") not in ["BURN","POISON"] or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap): return false
			if absf(float(d.after)-maxf(0,float(d.before)-float(d.cap)*(0.02 if d.status=="BURN" else 0.03)))>0.00001: return false
		elif e.kind in ["skill_status_recovered","skill_paralysis_recovered"]:
			if not actors.has(e.uid): return false
			if live.has(e.uid):
				var expected:Dictionary=live[e.uid]
				if e.minute!=expected.until or expected.status!=(d.get("status") if e.kind=="skill_status_recovered" else "PARALYSIS"): return false
				live.erase(e.uid)
		elif e.kind=="skill_item_consumed" and d.get("status_after")=="NONE" and d.get("status_before")!="NONE":
			live.erase(e.uid)
	for uid in live:
		var a:Dictionary=actors[uid]; var state:Dictionary=live[uid]
		if a.hp>0 and state.until>now and (a.status!=state.status or int(a.status_turns)!=(state.until-now)/5): return false
	return true
static func valid_history(w,actors:Dictionary,events:Array,now:int)->bool:
	var hits:Dictionary={}; var consumed:Dictionary={}; var latest:Dictionary={}; var floor_serial:=0
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="hit":
			if floor_serial==0: floor_serial=int(d.serial)
			hits[int(d.serial)]=e
		elif e.kind=="skill_paralysis":
			if not actors.has(e.uid) or not actors.has(d.get("source")) or d.source==e.uid or d.size()!=11 or not d.get("session") is String or not d.get("before") is String or not d.get("ability") is String or not d.get("applied") is bool or not d.get("immune") is bool: return false
			for k in ["attack","hit","share","chance","roll"]:
				if not Stamina.integer(d.get(k)): return false
			if d.attack<1 or d.attack>6 or d.hit<1 or d.share<0 or d.share>100 or int(d.share)%5!=0 or d.chance!=floori(30.0*d.share/100.0) or d.roll<1 or d.roll>100 or d.applied!=(not d.immune and d.before=="NONE" and d.roll<=d.chance) or consumed.has(int(d.hit)): return false
			consumed[int(d.hit)]=true
			if d.hit>=floor_serial and floor_serial>0:
				var hit:Dictionary=hits.get(int(d.hit),{})
				if hit.is_empty() or hit.uid!=e.uid or hit.minute!=e.minute or hit.data.attacker!=d.source or hit.data.session!=d.session or hit.data.move!="DISCHARGE" or hit.data.hp_after<=0 or hit.data.rt.attack!=d.attack or hit.data.rt.get("area",{}).get("mix",{}).get("ELECTRIC",0)!=d.share: return false
				var species:Dictionary=w.individual.catalog.get_record("species",str(hit.data.get("target_body_species",hit.data.body_species)))
				if species.is_empty() or d.immune!=("ELECTRIC" in species.types or d.ability=="LIMBER"): return false
			if d.applied: latest[e.uid]=int(e.minute)
		elif e.kind=="battle_action" and (d.get("rt",{}).get("status_effect",{}).get("status")=="PARALYSIS" and d.rt.status_effect.applied or d.get("rt",{}).get("payload_status",{}).get("status")=="PARALYSIS" and d.rt.payload_status.applied):
			latest[d.target]=int(e.minute)
		elif e.kind=="world_field_pulse" and d.get("effects",{}).get("payload_status",{}).get("status")=="PARALYSIS" and d.effects.payload_status.applied:
			latest[d.target]=int(e.minute)
		elif e.kind=="skill_item_consumed" and d.get("status_after")=="NONE":
			latest.erase(e.uid)
		elif e.kind in ["regional_transfer_out","regional_transfer_in"]:
			latest.erase(e.uid)
		elif e.kind=="skill_paralysis_recovered":
			if not actors.has(e.uid) or not d.is_empty(): return false
			if latest.has(e.uid) and e.minute!=int(latest[e.uid])+TICKS*5: return false
			latest.erase(e.uid)
		elif e.kind=="skill_paralysis_stalled":
			if not actors.has(e.uid) or d.size()!=3 or not d.get("session") is String or not Stamina.integer(d.get("tick")) or d.tick<1 or d.tick>1500 or not Stamina.integer(d.get("roll")) or d.roll<1 or d.roll>25: return false
	for uid in latest:
		var a:Dictionary=actors[uid]
		if a.status=="PARALYSIS" and (int(a.status_turns)!=TICKS-floori(float(now-latest[uid])/5.0) or a.status_turns<=0): return false
	return true
