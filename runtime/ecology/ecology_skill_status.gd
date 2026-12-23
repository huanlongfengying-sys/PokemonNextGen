extends RefCounted
## DISCHARGE's native 30% paralysis chance, scaled by the electric share.
## The existing PokemonIndividual status/status_turns are the sole owner.
## Ecology adaptation: six biological ticks; no second status clock.
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const TICKS:=6
const FUNCTIONS={"BurnTarget":"BURN","PoisonTarget":"POISON","BadPoisonTarget":"TOXIC","FreezeTarget":"FROZEN","ParalyzeTarget":"PARALYSIS","ParalyzeTargetIfNotTypeImmune":"PARALYSIS","SleepTarget":"SLEEP"}
const DURATIONS={"BURN":12,"POISON":12,"TOXIC":12,"FROZEN":3,"PARALYSIS":6,"SLEEP":3}
const POWDERS=["POISONPOWDER","SLEEPPOWDER","STUNSPORE"]
const CONTACT=preload("res://runtime/ecology/ecology_skill_registry.gd").STATUS_CONTACT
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
	var extra:Dictionary=preload("res://runtime/ecology/ecology_skill_registry.gd").STATUS_RULES.get(move,{})
	if not extra.is_empty():return {"status":extra.status,"type":extra.type,"chance":extra.chance,"duration":DURATIONS.get(extra.status,0),"contact_only":false,"trigger":extra.get("trigger","")}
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
		"POISON","TOXIC": return "POISON" in types or "STEEL" in types or ability=="IMMUNITY"
		"FROZEN": return "ICE" in types or ability=="MAGMAARMOR"
		"PARALYSIS": return "ELECTRIC" in types or ability=="LIMBER"
		"SLEEP": return ability in ["INSOMNIA","VITALSPIRIT","SWEETVEIL"]
	return true
static func immobile(a:Dictionary)->bool:
	return a.get("status") in ["SLEEP","FROZEN"]
## Reflect only a newly applied, witnessed abnormality. The reflected
## setter does not call this hook again, so two Synchronize users cannot loop.
static func synchronize(w,s:Dictionary,inflicter:Dictionary,recipient:Dictionary,status:String,witness:String,serial:int)->void:
	if s.is_empty() or inflicter.uid==recipient.uid or status not in ["BURN","POISON","TOXIC","PARALYSIS"] or not inflicter.alive or inflicter.hp<=0 or recipient.hp<=0 or recipient.status!=status or inflicter.status!="NONE" or w.Realtime.TransformSkill.ability(recipient,w)!="SYNCHRONIZE":return
	var types:Array=w.Realtime.TransformSkill.types(w,inflicter)
	var id:String=w.Realtime.TransformSkill.ability(inflicter,w)
	var item:String=w.Realtime.Items.active_item(w,inflicter)
	if immune(status,"",types,id,item) or not w.Realtime.Program.EnvironmentSkill.status_guard(w,inflicter,status).is_empty():return
	inflicter.status=status;inflicter.status_turns=DURATIONS[status]
	w.event("ability_synchronize",inflicter.uid,{"source":recipient.uid,"session":s.id,"status":status,"duration":DURATIONS[status],"witness":witness,"serial":serial})
	w.Relations.remember(recipient,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":"SYNCHRONIZE"}})
static func synchronize_action(w,s:Dictionary,a:Dictionary,b:Dictionary,d:Dictionary)->void:
	var r:Dictionary=d.get("rt",{})
	var p:Dictionary=r.get("status_effect",r.get("payload_status",{}))
	if p.get("applied",false):
		synchronize(w,s,b if r.has("magic_coat") else a,a if r.has("magic_coat") else b,p.status,"action",int(d.get("serial",r.get("attack",0))))
static func slow(a:Dictionary)->float:
	return 0.0 if immobile(a) else 0.5 if a.get("status")=="PARALYSIS" else 1.0
static func actual_effect(w,a:Dictionary,b:Dictionary,m:Dictionary,hit:int,contact_share:int=100)->Dictionary:
	var recipe:Dictionary=m.attack.get("program",{})
	if recipe.is_empty() or not b.alive or b.hp<=0 or not Stamina.valid_cost(m.attack,recipe.base): return {}
	var row:=spec(w,recipe.base)
	if row.is_empty() or row.contact_only!=(hit==0): return {}
	var share:int=int(recipe.mix.get(row.type,0)); var chance:=floori(float(row.chance)*share*contact_share/10000.0)
	var serene:bool=hit>0 and w.Realtime.TransformSkill.ability(a,w)=="SERENEGRACE"
	chance=w.Realtime.Program.AbilityEffects.secondary_chance(chance,serene)
	var choice:=0
	if row.status=="TRIAD":
		choice=w.rng.randi_range(1,3);row.status=["PARALYSIS","BURN","FROZEN"][choice-1];row.duration=DURATIONS[row.status]
	var ability:String=w.Realtime.Program.AbilityEffects.defender_ability(w,a,b); var types:Array=w.Realtime.TransformSkill.types(w,b)
	var wonder:bool=hit==0 and ability=="WONDERSKIN" and a.uid!=b.uid
	if wonder:chance=mini(chance,50)
	var blocked:bool=immune(row.status,recipe.base,types,ability,w.Realtime.Items.active_item(w,b)) or (row.status=="PARALYSIS" and row.type=="ELECTRIC" and "GROUND" in types)
	var guard:Dictionary=w.Realtime.Program.EnvironmentSkill.status_guard(w,b,row.status,a)
	blocked=blocked or not guard.is_empty()
	var roll:int=w.rng.randi_range(1,100); var before:String=b.status
	var triggered:bool=row.get("trigger","")!="raised" or w.Realtime.Secondary.recent_change(w,w.Realtime.Program.EnvironmentSkill.current(w,b),b.uid,true)
	var suppressed:String=w.Realtime.Program.AbilityEffects.suppressed(w,a,b,recipe.base) if hit>0 else ""
	var conversion:Dictionary={}
	if hit==0 and recipe.base=="STUNSPORE" and before=="SLEEP":
		conversion=w.Realtime.Program.Partner.powder_witness(w,w.duels.get(w.duel_of(a.uid),{}),a,b)
	var applied:bool=not blocked and suppressed=="" and (before=="NONE" or not conversion.is_empty()) and roll<=chance and triggered
	if applied: b.status=row.status; b.status_turns=row.duration
	var out:Dictionary={"move":recipe.base,"status":row.status,"share":share,"contact_share":contact_share,"chance":chance,"roll":roll,"immune":blocked,"before":before,"applied":applied,"duration":row.duration,"ability":ability,"item":w.Realtime.Items.active_item(w,b),"hit":hit}
	if row.get("trigger","")=="raised":out.triggered=triggered
	if choice>0:out.choice=choice
	if not guard.is_empty():out.field_guard=guard
	if b.has("battle_trait"):out.trait_types=types.duplicate()
	if suppressed!="":out.suppressed=suppressed
	if wonder:out.wonder_skin=true
	if serene:out.serene_grace=true
	if not conversion.is_empty():
		out.conversion=conversion
		if applied:w.Realtime.Program.Partner.effect_used(w,w.duels[w.duel_of(a.uid)],a,b,"powder",int(conversion.serial))
	return out
static func contact_cure(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String,hit:int)->void:
	var expected:String={"SMELLINGSALTS":"PARALYSIS","WAKEUPSLAP":"SLEEP","SPARKLINGARIA":"BURN"}.get(move,"")
	if expected!="" and b.hp>0 and b.status==expected:
		w.event("skill_contact_cure",b.uid,{"source":a.uid,"session":s.id,"move":move,"hit":hit,"status":expected,"turns":int(b.status_turns)})
		b.status="NONE";b.status_turns=0
static func apply(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,contact_share:int=100)->Dictionary:
	var p:Dictionary=m.attack.get("program",{})
	if p.is_empty() or not b.alive or b.hp<=0 or not Stamina.valid_cost(m.attack,p.base): return {}
	if w.Realtime.TransformSkill.SpecialBattle.converted_attack(w,s,a,p.base):return {}
	if p.base!="DISCHARGE" and spec(w,p.base).is_empty(): return {}
	var serial:int=int(w.totals.get("hit_serial",0))
	var found:bool=w.recent_events("hit").any(func(e):return e.uid==b.uid and e.data.serial==serial and e.data.attacker==a.uid and e.data.session==s.id and e.data.move==p.base and e.data.rt.attack==m.attack.id)
	if not found: return {}
	if p.base!="DISCHARGE": return actual_effect(w,a,b,m,serial,contact_share)
	var guard:Dictionary=w.Realtime.Program.EnvironmentSkill.status_guard(w,b,"PARALYSIS",a)
	var current_types:Array=w.Realtime.TransformSkill.types(w,b);var current_ability:String=w.Realtime.Program.AbilityEffects.defender_ability(w,a,b)
	var immune:bool="ELECTRIC" in current_types or current_ability=="LIMBER" or not guard.is_empty()
	var share:int=int(p.mix.get("ELECTRIC",0))
	var chance:int=floori(30.0*share/100.0)
	var before:String=b.status; var roll:int=w.rng.randi_range(1,100)
	var applied:bool=not immune and before=="NONE" and roll<=chance
	if applied: b.status="PARALYSIS"; b.status_turns=TICKS
	var receipt:Dictionary={"source":a.uid,"session":s.id,"attack":int(m.attack.id),"hit":serial,"share":share,"chance":chance,"roll":roll,"immune":immune,"before":before,"applied":applied,"ability":current_ability}
	if b.has("battle_trait"):receipt.trait_types=current_types.duplicate()
	if not guard.is_empty():receipt.field_guard=guard;receipt.tick=int(s.rt.ticks)
	w.event("skill_paralysis",b.uid,receipt)
	if applied:synchronize(w,s,a,b,"PARALYSIS","discharge",serial)
	return {}
static func tick(w,a:Dictionary)->void:
	if not a.alive or a.hp<=0 or not DURATIONS.has(a.status) or int(a.status_turns)<=0: return
	if cure_immune(w,a):return
	var status:String=a.status
	var ability:String=w.Realtime.TransformSkill.ability(a,w)
	if ability=="SHEDSKIN":
		var roll:int=w.rng.randi_range(1,100)
		if roll<=30:
			cure(w,a,ability,roll);return
	if ability=="EARLYBIRD" and status=="SLEEP" and int(a.status_turns)>1:
		var before:int=a.status_turns
		a.status_turns=before-2
		if a.status_turns==0:a.status="NONE"
		w.event("ability_sleep_advance",a.uid,{"before":before,"after":a.status_turns,"ability":ability})
		return
	if status in ["BURN","POISON","TOXIC"] and w.Realtime.Program.AbilityEffects.indirect_allowed(w,a):
		var before:float=float(a.hp)+float(a.hp_residual)
		var stage:int=clampi(int(DURATIONS.get(status,0))-int(a.status_turns)+1,1,12)
		Vitals.harm(w,a,2.0 if status=="BURN" else 3.0 if status=="POISON" else 6.25*stage)
		var receipt:Dictionary={"status":status,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":Vitals.maximum(a)}
		if status=="TOXIC":receipt.stage=stage
		w.event("skill_status_damage",a.uid,receipt)
		if a.hp==0: w.Motor.knockout_air(w,a); return
	a.status_turns=int(a.status_turns)-1
	if a.status_turns==0:
		a.status="NONE"
		w.event("skill_paralysis_recovered" if status=="PARALYSIS" else "skill_status_recovered",a.uid,{} if status=="PARALYSIS" else {"status":status})
static func cure(w,a:Dictionary,ability:String,roll:int=0,session:String="")->void:
	if not DURATIONS.has(a.status) or a.hp<=0:return
	var status:String=a.status
	var turns:int=a.status_turns
	a.status="NONE";a.status_turns=0
	w.event("ability_status_cure",a.uid,{"ability":ability,"status":status,"turns":turns,"roll":roll,"session":session})
static func cure_immune(w,a:Dictionary)->bool:
	if not a.alive or a.hp<=0 or not DURATIONS.has(a.status):return false
	var id:String=w.Realtime.TransformSkill.ability(a,w)
	if not immune(a.status,"",[],id,""):return false
	cure(w,a,id,0,w.duel_of(a.uid))
	return true
static func stalled(w,s:Dictionary,a:Dictionary)->bool:
	if immobile(a): return true
	if not w.Realtime.Program.EnvironmentSkill.active(s,"target:attract:"+a.uid).is_empty() and w.rng.randi_range(1,100)<=50:return true
	if a.status!="PARALYSIS": return false
	var roll:int=w.rng.randi_range(1,100)
	if roll>25: return false
	w.event("skill_paralysis_stalled",a.uid,{"session":s.id,"tick":int(s.rt.ticks),"roll":roll})
	return true
static func valid_effect(w,p:Variant,recipe:Dictionary,types:Array)->bool:
	if not p is Dictionary or p.size()!=13+int(p.has("field_guard"))+int(p.has("trait_types"))+int(p.has("choice"))+int(p.has("triggered"))+int(p.has("suppressed"))+int(p.has("wonder_skin"))+int(p.has("serene_grace"))+int(p.has("conversion")) or p.get("move")!=recipe.get("base") or not p.get("applied") is bool or not p.get("immune") is bool or not p.get("before") is String or not p.get("ability") is String or not p.get("item") is String: return false
	var row:=spec(w,recipe.base)
	if row.is_empty():return false
	if row.status=="TRIAD":
		if not Stamina.integer(p.get("choice")) or p.choice<1 or p.choice>3:return false
		row.status=["PARALYSIS","BURN","FROZEN"][int(p.choice)-1];row.duration=DURATIONS[row.status]
	elif p.has("choice"):return false
	if p.get("status")!=row.status:return false
	for k in ["share","contact_share","chance","roll","duration","hit"]:
		if not Stamina.integer(p.get(k)): return false
	var expected_chance:=floori(float(row.chance)*p.share*p.contact_share/10000.0)
	if p.has("serene_grace"):
		if p.serene_grace!=true or p.hit<=0:return false
		expected_chance=w.Realtime.Program.AbilityEffects.secondary_chance(expected_chance,true)
	if p.has("wonder_skin"):
		if p.wonder_skin!=true or p.hit!=0 or p.ability!="WONDERSKIN":return false
		expected_chance=mini(expected_chance,50)
	if p.share!=recipe.mix.get(row.type,0) or p.contact_share<10 or p.contact_share>100 or p.chance!=expected_chance or p.roll<1 or p.roll>100 or p.duration!=row.duration or p.hit<0 or row.contact_only!=(p.hit==0): return false
	if p.has("trait_types"):
		if not w.Realtime.TransformSkill.valid_types(p.trait_types):return false
		types=p.trait_types
	var blocked:bool=immune(row.status,recipe.base,types,p.ability,p.item) or (row.status=="PARALYSIS" and row.type=="ELECTRIC" and "GROUND" in types)
	if p.has("field_guard"):
		if not w.Realtime.Program.EnvironmentSkill.valid_guard(p.field_guard,p.status):return false
		if p.field_guard.kind=="sun" and p.ability!="LEAFGUARD":return false
		blocked=true
	if p.has("triggered")!=(row.get("trigger","")=="raised") or p.has("triggered") and not p.triggered is bool:return false
	if p.has("suppressed") and (p.hit<=0 or p.suppressed not in ["SHEERFORCE","SHIELDDUST"] or p.suppressed=="SHIELDDUST" and p.ability!="SHIELDDUST" or p.suppressed=="SHEERFORCE" and not w.Realtime.Program.AbilityEffects.sheer_force_move(w,recipe.base)):return false
	if p.has("conversion"):
		var c:Variant=p.conversion
		if recipe.base!="STUNSPORE" or p.hit!=0 or p.before!="SLEEP" or not c is Dictionary or c.size()!=2 or not Stamina.integer(c.get("serial")) or c.serial<=0 or not Stamina.integer(c.get("turns")) or c.turns<1 or c.turns>DURATIONS.SLEEP:return false
	return p.immune==blocked and p.applied==(not blocked and not p.has("suppressed") and (p.before=="NONE" or p.has("conversion")) and p.roll<=p.chance and p.get("triggered",true))
static func valid_new_history(w,actors:Dictionary,events:Array,now:int)->bool:
	var hits:Dictionary={}; var live:Dictionary={}; var first:=0; var used:Dictionary={}
	var sync_witness:Dictionary={};var reflected:Dictionary={};var sleep_sources:Dictionary={};var powder_used:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind in ["battle_action","skill_area_contact","skill_combo_status"]:
			var r:Dictionary=d.get("rt",{});var p:Dictionary=r.get("status_effect",r.get("payload_status",{}))
			if p.get("applied",false):
				var from:String=d.target if r.has("magic_coat") else e.uid
				var to:String=e.uid if r.has("magic_coat") else d.target
				sync_witness[str(d.session)+"|action|"+str(int(d.get("serial",r.get("attack",0))))+"|"+from+"|"+to]=p.status
		if e.kind=="skill_paralysis" and d.get("applied",false):
			sync_witness[str(d.session)+"|discharge|"+str(int(d.hit))+"|"+d.source+"|"+e.uid]="PARALYSIS"
		if e.kind=="ability_contact_status":
			sync_witness[str(d.session)+"|contact|"+str(int(d.hit))+"|"+d.source+"|"+e.uid]=d.status
		if e.kind=="dynamax_effect_applied" and d.get("move") in ["GMAXVOLTCRASH","GMAXBEFUDDLE"]:
			if not load("res://runtime/ecology/ecology_special_battle.gd").valid_max_effect(d):return false
			for row in d.special:
				if not actors.has(row.uid) or row.uid==e.uid:return false
				if row.applied:
					live[row.uid]={"status":row.status,"until":int(e.minute)+int(row.duration)*5}
					sync_witness[d.session+"|max|"+str(int(d.serial))+"|"+e.uid+"|"+row.uid]=row.status
		if e.kind=="ability_synchronize":
			if not actors.has(e.uid) or not actors.has(d.get("source")) or d.source==e.uid or d.get("status") not in ["BURN","POISON","TOXIC","PARALYSIS"] or d.get("duration")!=DURATIONS[d.status] or d.get("witness") not in ["action","discharge","contact","max"] or not d.get("session") is String or not Stamina.integer(d.get("serial")) or d.serial<=0:return false
			var k:String=d.session+"|"+d.witness+"|"+str(int(d.serial))+"|"+e.uid+"|"+d.source
			if reflected.has(k) or sync_witness.has(k) and sync_witness[k]!=d.status or not sync_witness.has(k) and events.size()<500:return false
			reflected[k]=true;live[e.uid]={"status":d.status,"until":int(e.minute)+int(d.duration)*5}
		if e.kind=="hit":
			if first==0: first=int(d.serial)
			hits[int(d.serial)]=e
			if d.get("hp_after",1)==0: live.erase(e.uid)
		elif e.kind in ["battle_action","skill_area_contact","skill_combo_status"] and d.get("rt",{}).has("status_effect"):
			var p:Variant=d.rt.status_effect
			var target:String=e.uid if d.rt.has("magic_coat") else d.target
			var species:Dictionary=w.individual.catalog.get_record("species",str(d.body_species if d.rt.has("magic_coat") else d.get("target_body_species",d.body_species)))
			if not actors.has(target) or species.is_empty() or not d.get("program") is Dictionary or not valid_effect(w,p,d.program,species.types) or d.rt.reason!="contact": return false
			if p.contact_share!=int(d.rt.get("air_contact",d.rt.get("carrier",{})).get("share",100)): return false
			if p.hit>0:
				if d.damage<=0 or used.has(int(p.hit)): return false
				used[int(p.hit)]=true
				if p.hit>=first and first>0:
					var h:Dictionary=hits.get(int(p.hit),{})
					if h.is_empty() or h.uid!=target or h.data.attacker!=e.uid or h.data.move!=d.move or h.data.session!=d.session or h.data.rt.attack!=d.rt.attack or h.data.amount!=d.damage: return false
			elif (d.effect=="status")!=p.applied or d.damage!=0: return false
			if p.has("conversion"):
				var prior:Dictionary=sleep_sources.get(target,{})
				var key:String=d.session+"|"+e.uid
				if d.rt.has("magic_coat") or powder_used.has(key) or p.conversion.serial>=d.serial:return false
				if not prior.is_empty() and (prior.serial!=p.conversion.serial or prior.uid!=e.uid or prior.session!=d.session or p.conversion.turns!=DURATIONS.SLEEP-int((int(e.minute)-int(prior.minute))/5) or d.rt.tick-prior.tick>360):return false
				if prior.is_empty() and events.size()<500:return false
				if p.applied:powder_used[key]=true
			if p.applied:
				sleep_sources.erase(target)
				if p.status=="SLEEP" and d.move=="SLEEPPOWDER":sleep_sources[target]={"serial":d.serial,"uid":e.uid,"session":d.session,"minute":e.minute,"tick":d.rt.tick}
			if p.applied: live[target]={"status":p.status,"until":int(e.minute)+int(p.duration)*5}
		elif e.kind=="battle_action" and d.move=="PSYCHOSHIFT" and d.get("rt",{}).get("secondary",{}).get("applied",false):
			var q:Dictionary=d.rt.secondary.transfer
			if not w.Realtime.Secondary.valid_action(d) or not actors.has(d.target):return false
			if live.has(e.uid) and (live[e.uid].status!=q.status or live[e.uid].until!=int(e.minute)+int(q.turns)*5):return false
			live.erase(e.uid);live[d.target]={"status":q.status,"until":int(e.minute)+int(q.turns)*5}
		elif e.kind=="skill_hazard_transition" and d.get("inside",false):
			if not actors.has(e.uid):return false
			var p:Dictionary=d.field;var q:Variant=d.get("effect")
			if not q is Dictionary or q.size()!=11 or not w.Realtime.TransformSkill.valid_types(q.get("types")) or not q.get("grounded") is bool or not q.get("ability") is String or not q.get("item") is String or not q.get("guard") is Dictionary or not q.get("absorb") is bool or not Stamina.integer(q.get("cap")) or q.cap<1 or not Vitals.bounded(q.get("before"),0,q.cap) or not Vitals.bounded(q.get("after"),0,q.cap) or q.before<=0:return false
			var layers:int=p.support[0].layers
			var next:String=q.status_before
			var percent:=0.0
			if q.ability!="MAGICGUARD" and q.item!="HEAVYDUTYBOOTS":
				if p.kind=="stealth_rock":percent=12.5*w.Combat.effectiveness_types(q.types,"ROCK")
				elif p.kind=="spikes" and q.grounded:percent=[0.0,12.5,100.0/6.0,25.0][layers]
			if q.absorb!=(p.kind=="toxic_spikes" and q.grounded and "POISON" in q.types):return false
			if p.kind=="toxic_spikes" and q.grounded and not q.absorb and q.item!="HEAVYDUTYBOOTS" and next=="NONE" and q.guard.is_empty():
				var candidate:="TOXIC" if layers>=2 else "POISON"
				if not immune(candidate,p.move,q.types,q.ability,q.item):next=candidate
			if q.status_after!=next or absf(float(q.after)-maxf(0.0,float(q.before)-float(q.cap)*percent/100.0))>0.00001:return false
			if next!=q.status_before:live[e.uid]={"status":next,"until":int(e.minute)+int(DURATIONS[next])*5}
		elif e.kind=="rt_move_released" and d.get("move")=="UPROAR":
			for row in d.get("uproar",{}).get("support",[]):
				if not actors.has(row.uid):return false
				live.erase(row.uid)
		elif e.kind=="skill_target_condition_pulse" and d.get("condition",{}).get("kind")=="drowsy" and d.get("applied",false):
			if not actors.has(e.uid):return false
			live[e.uid]={"status":"SLEEP","until":int(e.minute)+15}
		elif e.kind=="battle_action" and d.get("rt",{}).get("field_condition",{}).get("kind") in ["cure_side","refresh"]:
			for row in d.rt.field_condition.support:
				if not actors.has(row.uid):return false
				live.erase(row.uid)
		elif e.kind=="battle_action" and d.get("rt",{}).get("secondary",{}).get("trait",{}).get("woke",false):
			live.erase(e.uid if w.Realtime.Secondary.on_user(d.move) else d.target)
		elif e.kind=="battle_action" and d.get("move")=="REST" and d.get("rt",{}).has("heal"):
			var p:Dictionary=d.rt.heal
			if p.get("status_after")!="SLEEP" or p.get("sleep_ticks")!=3:return false
			live[e.uid]={"status":"SLEEP","until":int(e.minute)+15}
		elif e.kind=="battle_action" and d.get("rt",{}).has("payload_status"):
			var p:Dictionary=d.rt.payload_status
			if not actors.has(d.target) or not w.Realtime.Program.has_payload(d.get("program",{})): return false
			if p.applied: live[d.target]={"status":p.status,"until":int(e.minute)+int(p.duration)*5}
		elif e.kind=="cohort_bout_action" and d.has("statistical_effects"):
			if not actors.has(d.get("target")) or not d.get("program") is Dictionary or not d.get("statistical_effects") is Dictionary:return false
			var recipe:Dictionary=d.program
			var species:Dictionary=w.individual.catalog.get_record("species",str(d.get("target_species","")))
			if species.is_empty() or d.get("model")!="statistical_exchange" or not Stamina.advanced_stage(recipe) or not Stamina.valid_cost(d,str(d.get("move",""))) or d.get("roll",1.0)>=d.get("chance",0.0) or d.get("hp_after",0)<=0:return false
			if not w.Realtime.Program.Payload.valid_status_group(w,d.statistical_effects,recipe,recipe.get("payload",[]),100,species.types,true):return false
			var p:Dictionary=d.statistical_effects.get("payload_status",{})
			if p.get("applied",false):live[d.target]={"status":p.status,"until":int(e.minute)+int(p.duration)*5}
		elif e.kind=="world_field_pulse" and d.get("effects",{}).get("payload_status",{}).get("applied",false):
			var p:Dictionary=d.effects.payload_status
			if not actors.has(d.target): return false
			live[d.target]={"status":p.status,"until":int(e.minute)+int(p.duration)*5}
		elif e.kind in ["ecology_knockout","regional_transfer_out","regional_transfer_in"]:
			live.erase(e.uid)
		elif e.kind=="skill_status_damage":
			if not actors.has(e.uid) or d.get("status") not in ["BURN","POISON","TOXIC"] or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap): return false
			var factor:float=0.02 if d.status=="BURN" else 0.03
			if d.status=="TOXIC":
				if not Stamina.integer(d.get("stage")) or d.stage<1 or d.stage>DURATIONS.TOXIC:return false
				var active:Dictionary=live.get(e.uid,{})
				if not active.is_empty() and (active.status!="TOXIC" or d.stage!=DURATIONS.TOXIC-int(active.until-e.minute)/5):return false
				factor=float(d.stage)/16.0
			elif d.has("stage"):return false
			if absf(float(d.after)-maxf(0,float(d.before)-float(d.cap)*factor))>0.00001: return false
		elif e.kind in ["skill_status_recovered","skill_paralysis_recovered"]:
			if not actors.has(e.uid): return false
			if live.has(e.uid):
				var expected:Dictionary=live[e.uid]
				if e.minute!=expected.until or expected.status!=(d.get("status") if e.kind=="skill_status_recovered" else "PARALYSIS"): return false
				live.erase(e.uid)
		elif e.kind=="ability_status_cure":
			if not actors.has(e.uid) or not DURATIONS.has(d.get("status")) or not Stamina.integer(d.get("turns")) or d.turns<=0 or d.turns>DURATIONS[d.status] or not Stamina.integer(d.get("roll")) or not d.get("session") is String:return false
			if d.ability=="SHEDSKIN":
				if d.roll<1 or d.roll>30:return false
			elif d.ability=="NATURALCURE":
				if d.roll!=0 or d.session=="":return false
			elif d.roll!=0 or not immune(d.status,"",[],d.ability,""):return false
			live.erase(e.uid)
		elif e.kind=="ability_sleep_advance":
			if not actors.has(e.uid) or d.get("ability")!="EARLYBIRD" or not Stamina.integer(d.get("before")) or not Stamina.integer(d.get("after")) or d.before<2 or d.before>3 or d.after!=d.before-2:return false
			if live.has(e.uid):
				if live[e.uid].status!="SLEEP" or live[e.uid].until-int(e.minute)!=(d.before-1)*5:return false
				if d.after==0:live.erase(e.uid)
				else:live[e.uid].until=int(e.minute)+int(d.after)*5
		elif e.kind=="ability_weather_cure":
			if not actors.has(e.uid) or d.get("ability")!="HYDRATION" or not DURATIONS.has(d.get("status")) or not d.get("session") is String or not Stamina.integer(d.get("tick")):return false
			live.erase(e.uid)
		elif e.kind=="ability_healer":
			if not actors.has(e.uid) or not actors.has(d.get("source")) or d.source==e.uid or not DURATIONS.has(d.get("status")) or not Stamina.integer(d.get("roll")) or d.roll<1 or d.roll>30 or not d.get("session") is String or not Stamina.integer(d.get("tick")) or int(d.tick)%60!=0:return false
			live.erase(e.uid)
		elif e.kind=="ability_contact_status":
			var witness:Dictionary=hits.get(int(d.get("hit",0)),{})
			if witness.is_empty() and events.size()<500 or not w.Realtime.Program.AbilityEffects.valid_contact_receipt(w,actors,e,witness):return false
			live[e.uid]={"status":d.status,"until":int(e.minute)+int(d.duration)*5}
		elif e.kind=="skill_contact_cure":
			if not actors.has(e.uid) or not Stamina.integer(d.get("hit")) or d.get("status")!={"SMELLINGSALTS":"PARALYSIS","WAKEUPSLAP":"SLEEP","SPARKLINGARIA":"BURN"}.get(d.get("move",""),"") or not Stamina.integer(d.get("turns")) or d.turns<=0 or d.turns>DURATIONS.get(d.status,0):return false
			var h:Dictionary=hits.get(int(d.hit),{})
			if h.is_empty() or h.uid!=e.uid or h.data.attacker!=d.source or h.data.move!=d.move or h.data.session!=d.session:return false
			live.erase(e.uid)
		elif e.kind=="skill_switch_replacement" and d.get("field",{}).get("kind")=="switch_heal":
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
			if not actors.has(e.uid) or not actors.has(d.get("source")) or d.source==e.uid or d.size()!=11+2*int(d.has("field_guard"))+int(d.has("trait_types")) or not d.get("session") is String or not d.get("before") is String or not d.get("ability") is String or not d.get("applied") is bool or not d.get("immune") is bool: return false
			for k in ["attack","hit","share","chance","roll"]:
				if not Stamina.integer(d.get(k)): return false
			if d.attack<1 or d.attack>6 or d.hit<1 or d.share<0 or d.share>100 or int(d.share)%5!=0 or d.chance!=floori(30.0*d.share/100.0) or d.roll<1 or d.roll>100 or d.applied!=(not d.immune and d.before=="NONE" and d.roll<=d.chance) or consumed.has(int(d.hit)): return false
			consumed[int(d.hit)]=true
			if d.hit>=floor_serial and floor_serial>0:
				var hit:Dictionary=hits.get(int(d.hit),{})
				if hit.is_empty() or hit.uid!=e.uid or hit.minute!=e.minute or hit.data.attacker!=d.source or hit.data.session!=d.session or hit.data.move!="DISCHARGE" or hit.data.hp_after<=0 or hit.data.rt.attack!=d.attack or hit.data.rt.get("area",{}).get("mix",{}).get("ELECTRIC",0)!=d.share: return false
				var species:Dictionary=w.individual.catalog.get_record("species",str(hit.data.get("target_body_species",hit.data.body_species)))
				if species.is_empty() or d.immune!=("ELECTRIC" in d.get("trait_types",species.types) or d.ability=="LIMBER" or d.has("field_guard")) or d.has("field_guard") and d.get("tick")!=hit.data.rt.tick: return false
			if d.applied: latest[e.uid]=int(e.minute)
		elif e.kind=="battle_action" and (d.get("rt",{}).get("status_effect",{}).get("status")=="PARALYSIS" and d.rt.status_effect.applied or d.get("rt",{}).get("payload_status",{}).get("status")=="PARALYSIS" and d.rt.payload_status.applied):
			latest[e.uid if d.rt.has("magic_coat") else d.target]=int(e.minute)
		elif e.kind=="world_field_pulse" and d.get("effects",{}).get("payload_status",{}).get("status")=="PARALYSIS" and d.effects.payload_status.applied:
			latest[d.target]=int(e.minute)
		elif e.kind=="ability_synchronize" and d.get("status")=="PARALYSIS":
			latest[e.uid]=int(e.minute)
		elif e.kind=="battle_action" and d.get("rt",{}).get("field_condition",{}).get("kind") in ["cure_side","refresh"]:
			for row in d.rt.field_condition.support:latest.erase(row.uid)
		elif e.kind=="battle_action" and d.get("move")=="REST" and d.get("rt",{}).has("heal"):
			latest.erase(e.uid)
		elif e.kind in ["skill_contact_cure","ability_weather_cure","ability_healer","ability_status_cure"]:latest.erase(e.uid)
		elif e.kind=="skill_switch_replacement" and d.get("field",{}).get("kind")=="switch_heal":
			latest.erase(e.uid)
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
