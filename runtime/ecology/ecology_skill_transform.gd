extends RefCounted
## Battle-only projection. The canonical individual, HP, mass, genes, age,
## inventory and ecology profile are never replaced. Expanding compatible
## bodies only: the original envelope must fit whenever the form ends.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const SpecialBattle=preload("res://runtime/ecology/ecology_special_battle.gd")
const STATS=["ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]
const ENERGY_TYPES=["NORMAL","FIRE","WATER","ELECTRIC","GRASS","ICE","FIGHTING","POISON","GROUND","FLYING","PSYCHIC","BUG","ROCK","GHOST","DRAGON","DARK","STEEL","FAIRY"]
const IMMUTABLE=["MULTITYPE","STANCECHANGE","SCHOOLING","COMATOSE","SHIELDSDOWN","DISGUISE","RKSYSTEM","BATTLEBOND","POWERCONSTRUCT","GULPMISSILE","ICEFACE","ASONE","ZERO TO HERO","TERASHIFT"]
static func valid_types(value:Variant)->bool:
	return value is Array and value.size() in [0,1,2] and value.all(func(t):return t in ENERGY_TYPES) and (value.size()<2 or value[0]!=value[1])
static func trait_state(w,a:Dictionary)->Dictionary:
	return {"types":types(w,a).duplicate(),"ability":ability(a)}
static func valid_trait_value(p:Variant)->bool:
	return p is Dictionary and p.size()==2 and valid_types(p.get("types")) and p.get("ability") is String and not p.ability.is_empty()
static func traceable(id:String)->bool:
	return id not in IMMUTABLE+["","NONE","TRACE","IMPOSTER","NEUTRALIZINGGAS","ILLUSION","WONDERGUARD"]
static func trace_entry(w,s:Dictionary,a:Dictionary)->void:
	if ability(a,w)!="TRACE" or a.has("battle_trait") or a.has("battle_transform"):return
	var special:=SpecialBattle.state(w,a)
	if not special.is_empty() and special.get("kind")!="mega":return
	for uid in s.ids:
		if uid==a.uid or s.rt.get("retired",{}).has(uid) or not w.Realtime.Group.opposing(s,a.uid,uid):continue
		var b:Dictionary=w.animals[uid]
		var id:=ability(b,w)
		if not b.alive or b.hp<=0 or not traceable(id) or not w.Realtime.Cognition.visible(w,a,b):continue
		var projection:Dictionary={"session":s.id,"move":"TRACE","attack":0,"types":types(w,a).duplicate(),"ability":id}
		a.battle_trait=projection
		w.event("ability_trace",a.uid,{"source":uid,"source_species":shape(b),"species":shape(a),"projection":projection.duplicate(true)})
		w.Relations.remember(a,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":"TRACE","detail":id}})
		return
static func trait_next(spec:Dictionary,prior:Dictionary,other:Dictionary)->Dictionary:
	var out:=prior.duplicate(true)
	match str(spec.get("mode","")):
		"type_set":out.types=[spec.value]
		"type_copy":out.types=other.types.duplicate()
		"type_remove":out.types.erase(spec.value)
		"ability_set":
			if prior.ability not in IMMUTABLE:out.ability=spec.value
		"ability_copy","ability_swap":
			if prior.ability not in IMMUTABLE and other.ability not in IMMUTABLE and other.ability!="NONE" and (spec.mode!="ability_swap" or prior.ability!="NONE"):out.ability=other.ability
	return out
static func trait_permits(s:Dictionary,a:Dictionary,b:Dictionary)->bool:
	return not s.get("group",false) and not s.has("cave") and not a.has("battle_transform") and not b.has("battle_transform") and not s.rt.get("special_forms",{}).has(a.uid) and not s.rt.get("special_forms",{}).has(b.uid)
static func trait_apply(w,s:Dictionary,a:Dictionary,b:Dictionary,spec:Dictionary,move:String,attack:int)->Dictionary:
	var recipient:Dictionary=a if spec.recipient=="self" else b
	var counterpart:Dictionary=b if spec.recipient=="self" else a
	var before:=trait_state(w,recipient);var other:=trait_state(w,counterpart)
	var after:=trait_next(spec,before,other) if trait_permits(s,a,b) else before.duplicate(true)
	var changed:=after!=before
	var swap:bool=spec.mode=="ability_swap"
	var other_after:=trait_next(spec,other,before) if swap and changed else other.duplicate(true)
	var other_wake:bool=swap and other_after!=other and other_after.ability=="INSOMNIA" and counterpart.status=="SLEEP"
	if swap and other_after!=other:
		counterpart.battle_trait={"session":s.id,"move":move,"attack":attack,"types":other_after.types.duplicate(),"ability":other_after.ability}
		if other_wake:counterpart.status="NONE";counterpart.status_turns=0
	var wake:bool=changed and after.ability=="INSOMNIA" and recipient.status=="SLEEP"
	if changed:
		recipient.battle_trait={"session":s.id,"move":move,"attack":attack,"types":after.types.duplicate(),"ability":after.ability}
		if wake:recipient.status="NONE";recipient.status_turns=0
	var receipt:Dictionary={"before":before,"other":other,"after":after,"changed":changed,"woke":wake}
	if swap:receipt.merge({"other_after":other_after,"other_woke":other_wake})
	return receipt
static func valid_trait_receipt(p:Dictionary,spec:Dictionary)->bool:
	if p.size()!=(7 if spec.mode=="ability_swap" else 5) or not p.get("changed") is bool or not p.get("woke") is bool:return false
	for k in ["before","other","after"]:
		if not valid_trait_value(p.get(k)):return false
	if spec.mode=="ability_swap" and (not valid_trait_value(p.get("other_after")) or p.other_after!=trait_next(spec,p.other,p.before) or not p.get("other_woke") is bool or p.other_woke and p.other_after.ability!="INSOMNIA"):return false
	return p.after==trait_next(spec,p.before,p.other) and p.changed==(p.after!=p.before) and (not p.woke or p.changed and p.after.ability=="INSOMNIA")

static func conversion_source(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	if not trait_permits(s,a,b):return {}
	if move=="CAMOUFLAGE":
		var k:String=w.Realtime.Program.EnvironmentSkill.active(s,"terrain").get("kind","")
		var type:String={"grass":"GRASS","electric":"ELECTRIC","misty":"FAIRY","psychic":"PSYCHIC"}.get(k,"NORMAL")
		if k=="" and w.environment_enabled and w.Entities.liquid_at(w,w.pos(a.cell)):type="WATER"
		if type in types(w,a) and types(w,a).size()==1:return {}
		return {"move":"CAMOUFLAGE","element":type,"serial":0,"type":type}
	if move=="CONVERSION":
		for slot in a.moves:
			var r:Dictionary=w.individual.catalog.get_record("moves",str(slot.id))
			var element:String=r.get("type","")
			if element in ENERGY_TYPES and element not in types(w,a):return {"move":slot.id,"element":element,"serial":0,"type":element}
		return {}
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i];var d:Dictionary=e.data
		if e.kind!="battle_action" or e.uid!=b.uid or d.get("session")!=s.id or d.get("target")!=a.uid or d.get("damage",0)<=0:continue
		var element:String=w.individual.catalog.get_record("moves",str(d.move)).get("type","")
		if d.get("program",{}).get("mix",{}).size()!=1 or d.program.mix.get(element,0)!=100:return {}
		for t in ENERGY_TYPES:
			if t not in types(w,a) and w.Combat.effectiveness_types([t],element)<1.0:return {"move":d.move,"element":element,"serial":int(d.serial),"type":t}
		return {}
	return {}
static func conversion(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String,attack:int)->Dictionary:
	var source:=conversion_source(w,s,a,b,move)
	if source.is_empty():return {}
	var spec:Dictionary={"recipient":"self","mode":"type_set","value":source.type}
	return {"uid":a.uid,"source":source,"trait":trait_apply(w,s,a,b,spec,move,attack)}
static func valid_conversion_shape(row:Dictionary,move:String)->bool:
	var source:Variant=row.get("source")
	if row.size()!=3 or not source is Dictionary or source.size()!=4 or not source.get("move") is String or source.get("element") not in ENERGY_TYPES or source.get("type") not in ENERGY_TYPES or not Stamina.integer(source.get("serial")) or (source.serial!=0 if move in ["CONVERSION","CAMOUFLAGE"] else source.serial<1):return false
	return row.get("trait") is Dictionary and row.trait.get("changed",false) and not row.trait.get("woke",true) and valid_trait_receipt(row.trait,{"mode":"type_set","value":source.type}) and (source.type==source.element if move in ["CONVERSION","CAMOUFLAGE"] else true)
static func shape(a:Dictionary)->String:
	return Profiles.form_shape(a)
static func tera_state(w,a:Dictionary)->Dictionary:
	var p:=SpecialBattle.state(w,a)
	return p if p.get("kind")=="tera" else {}
static func types(w,a:Dictionary)->Array:
	var special:=tera_state(w,a)
	if not special.is_empty():return special.original.duplicate() if special.type=="STELLAR" else [special.type]
	return a.get("battle_trait",{}).get("types",w.individual.catalog.get_record("species",shape(a)).get("types",[]))
static func raw_ability(a:Dictionary)->String:
	if a.has("special_form_id") and not Profiles.BattleForms.ROWS.get(a.special_form_id,{}).has("gmax_move"):return str(a.get("battle_trait",{}).get("ability",Profiles.BattleForms.ROWS.get(a.special_form_id,{}).get("ability",a.get("ability","NONE"))))
	return str(a.get("battle_trait",{}).get("ability",a.get("battle_transform",{}).get("ability",a.get("ability","NONE"))))
## Query the finite current battle roster, never the entire ecology.
## The inherited/projected ability is not rewritten by suppression.
static func gas_source(s:Dictionary,actors:Dictionary)->String:
	if s.get("phase","")!="realtime":return ""
	var retired:Dictionary=s.get("rt",{}).get("retired",{})
	for uid in s.ids:
		var other:Dictionary=actors.get(uid,{})
		if other.get("alive",false) and other.get("hp",0)>0 and not retired.has(uid) and raw_ability(other)=="NEUTRALIZINGGAS":return uid
	return ""
static func ability(a:Dictionary,w=null)->String:
	var id:=raw_ability(a)
	if w==null or id in IMMUTABLE or id in ["NEUTRALIZINGGAS","NONE"]:return id
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	if s.is_empty() or s.get("rt",{}).get("retired",{}).has(a.uid):return id
	return "NONE" if gas_source(s,w.animals)!="" else id
static func stat(a:Dictionary,key:String,base:float)->float:
	if a.has("special_form_id"):return float(preload("res://runtime/pokemon_individual.gd").stats_for_species(a,Profiles.BattleForms.ROWS.get(a.special_form_id,{})).get(key,base))
	return float(a.get("battle_transform",{}).get("stats",{}).get(key,base))
static func recipes(w,s:Dictionary,a:Dictionary,b:Dictionary)->Array:
	var out:Array=[]
	var probe:Dictionary=a
	if a.species_id=="DITTO":
		probe=a.duplicate(false)
		probe.battle_transform={"species":b.species_id}
	for slot in b.moves:
		var p:Dictionary=w.Realtime.CopySkill.native_recipe(w,slot.id)
		if not p.is_empty() and w.Realtime.CopySkill.usable(w,s,probe,{"recipe":p}) and not out.has(p): out.append(p)
		if out.size()>=4:break
	return out
static func compatible_body(a:Dictionary,b:Dictionary)->bool:
	if Profiles.get_profile(a).body==Profiles.get_profile(b).body:return true
	# Ditto can assume a larger grounded envelope without changing its
	# ecological locomotion. Air, water and burrow transitions are still
	# owned by their physical solvers; never teleport a transformed body.
	return a.species_id=="DITTO" and not Profiles.air_support(b) and not Profiles.aquatic_resident(b) and not a.has("rt_air") and not b.has("rt_air") and not b.has("underground") and b.species_id!="HUMAN"
static func offer(w,s:Dictionary,a:Dictionary)->Dictionary:
	if s.get("group",false) or s.has("cave") or s.has("predator") or s.has("defender") or s.has("bird_conflict") or a.has("body_shape") or a.has("battle_transform") or a.has("battle_trait") or not SpecialBattle.state(w,a).is_empty(): return {}
	if not w.spatial_motion_enabled or not w.size_variation_enabled: return {}
	var uid:String=w.Realtime.Group.opponent(s,a.uid)
	var b:Dictionary=w.animals[uid]
	if not b.alive or b.hp<=0 or b.has("body_shape") or b.has("battle_transform") or b.has("battle_trait") or not SpecialBattle.state(w,b).is_empty() or not compatible_body(a,b): return {}
	if not w.Realtime.Cognition.visible(w,a,b): return {}
	var moves:=recipes(w,s,a,b)
	if moves.is_empty(): return {}
	var stats:Dictionary={}
	var native:Dictionary=w.individual.stats(b)
	for k in STATS: stats[k]=int(native[k])
	var p:Dictionary={"source":uid,"species":b.species_id,"shiny":b.shiny,"ability":b.ability,"stats":stats,"recipes":moves}
	var probe:Dictionary=a.duplicate(false); probe.battle_transform=p
	var before:=Body.collision_volume(a); var after:=Body.collision_volume(probe)
	if after.x+0.001<before.x or after.y+0.001<before.y or after.z+0.001<before.z: return {}
	var pos:=Motor.point3(w,a)
	if not w.SpatialMotion.solid_clear(w,probe,pos,pos) or w.SpatialMotion.collision_count(w,probe,pos,true)>0: return {}
	return p
static func imposter(w,s:Dictionary,a:Dictionary)->bool:
	if a.ability!="IMPOSTER" or a.species_id!="DITTO" or s.get("phase")!="realtime" or s.rt.ticks!=0 or s.rt.launched!=0:return false
	var p:=offer(w,s,a)
	if p.is_empty():return false
	p.attack=0;p.tick=0;p.session=s.id
	a.battle_transform=p.duplicate(true)
	w.event("ability_imposter",a.uid,{"form":p.duplicate(true)})
	return true
static func apply(w,s:Dictionary,a:Dictionary,m:Dictionary)->Dictionary:
	if not Stamina.valid_cost(m.attack,"TRANSFORM"): return {}
	var p:=offer(w,s,a)
	if p.is_empty() or not same_offer(w,p,m.attack.get("transform_offer",{})): return {}
	p.attack=int(m.attack.id); p.tick=int(s.rt.ticks); p.session=s.id
	a.battle_transform=p.duplicate(true)
	return p
static func same_offer(w,a:Dictionary,b:Dictionary)->bool:
	if a.size()!=6 or b.size()!=6: return false
	for k in ["source","species","shiny","ability"]:
		if a.get(k)!=b.get(k): return false
	if not b.get("stats") is Dictionary or not b.get("recipes") is Array or a.stats.size()!=b.stats.size() or a.recipes.size()!=b.recipes.size(): return false
	for k in STATS:
		if a.stats[k]!=b.stats.get(k): return false
	for i in range(a.recipes.size()):
		if not w.Realtime.Program.same_recipe(a.recipes[i],b.recipes[i]): return false
	return true
static func selected(w,s:Dictionary,a:Dictionary)->Dictionary:
	var form:Dictionary=a.get("battle_transform",{})
	if form.is_empty(): return {}
	var fallback:Dictionary={}
	for p in form.recipes:
		if not Stamina.available(a,p.base) or not w.Realtime.CopySkill.usable(w,s,a,{"recipe":p}) or not w.Realtime.Program.executable(w,s,a,p):continue
		if w.Realtime.Program.attack_power(w,p)>0.0:return p
		if fallback.is_empty():fallback=p
	return fallback
static func valid(w,p:Variant)->bool:
	if not p is Dictionary or p.size()!=9 or not p.get("source") is String or p.source.is_empty() or not p.get("species") in Profiles.FAMILY or not p.get("shiny") is bool or not p.get("ability") is String or not p.get("stats") is Dictionary or p.stats.size()!=5 or not p.get("recipes") is Array or p.recipes.is_empty() or p.recipes.size()>4 or not p.get("session") is String or not p.session.begins_with("spar:"): return false
	for k in ["attack","tick"]:
		if not Stamina.integer(p.get(k)) or p[k]<0: return false
	if (p.attack==0)!=(p.tick==0):return false
	if p.attack>6 or p.tick>1500: return false
	var species:Dictionary=w.individual.catalog.get_record("species",p.species)
	if species.is_empty() or p.ability not in species.abilities+species.hidden_abilities: return false
	for k in STATS:
		if not Stamina.integer(p.stats.get(k)) or p.stats[k]<1 or p.stats[k]>1000: return false
	var seen:Dictionary={}
	for r in p.recipes:
		if not r is Dictionary or not w.Realtime.Program.same_recipe(r,w.Realtime.CopySkill.native_recipe(w,str(r.get("base","")))) or seen.has(r.base): return false
		seen[r.base]=true
	return true
## Replay trait projections from the existing battle action history, never
## modify inherited species/ability or accept a detached trait on restore.
static func valid_traits(w,duels:Dictionary,actors:Dictionary,events:Array)->bool:
	var grants:Dictionary={};var prior_actions:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="ability_trace":
			var p:Dictionary=d.get("projection",{})
			if p.size()!=5 or p.get("move")!="TRACE" or p.get("attack")!=0 or not p.get("session") is String or not traceable(str(p.get("ability",""))) or not actors.has(e.uid) or not actors.has(d.get("source")) or d.source==e.uid:return false
			var species:Dictionary=w.individual.catalog.get_record("species",str(d.get("species","")))
			var other:Dictionary=w.individual.catalog.get_record("species",str(d.get("source_species","")))
			if species.is_empty() or other.is_empty() or "TRACE" not in species.abilities+species.hidden_abilities or p.types!=species.types:return false
			var source_trait:Dictionary=grants.get(p.session+"|"+d.source,{})
			if p.ability not in other.abilities+other.hidden_abilities and source_trait.get("ability")!=p.ability:return false
			var key:String=p.session+"|"+e.uid
			if grants.has(key):return false
			grants[key]=p
		if e.kind=="battle_action" and d.get("rt",{}).get("field_condition",{}).get("kind")=="conversion":
			var f:Dictionary=d.rt.field_condition
			if not preload("res://runtime/ecology/ecology_skill_environment.gd").valid_receipt(f,d) or not actors.has(e.uid):return false
			var row:Dictionary=f.support[0];var source:Dictionary=row.source
			var k:String=d.session+"|"+e.uid
			var before:Dictionary=row.trait.before
			if grants.has(k):
				if before.types!=grants[k].types or before.ability!=grants[k].ability:return false
			else:
				var species:Dictionary=w.individual.catalog.get_record("species",d.body_species)
				if species.is_empty() or before.types!=species.types or before.ability not in species.abilities+species.hidden_abilities:return false
			if d.move!="CAMOUFLAGE" and source.element!=w.individual.catalog.get_record("moves",source.move).get("type"):return false
			if d.move=="CAMOUFLAGE":
				if source.move!="CAMOUFLAGE" or source.type not in ["NORMAL","GRASS","ELECTRIC","FAIRY","PSYCHIC","WATER"]:return false
			elif d.move=="CONVERSION":
				if not actors[e.uid].moves.any(func(slot):return slot.id==source.move):return false
			else:
				var prior:Dictionary=prior_actions.get(int(source.serial),{})
				if prior.is_empty() or prior.uid!=d.target or prior.data.target!=e.uid or prior.data.session!=d.session or prior.data.move!=source.move or prior.data.damage<=0 or w.Combat.effectiveness_types([source.type],source.element)>=1.0:return false
			grants[k]={"session":d.session,"move":d.move,"attack":d.rt.attack,"types":row.trait.after.types,"ability":row.trait.after.ability}
		if e.kind=="battle_action" and d.has("serial"):prior_actions[int(d.serial)]=e
		if e.kind in ["battle_action","skill_area_contact"] and d.get("rt",{}).get("secondary",{}).get("kind")=="trait":
			var p:Dictionary=d.rt.secondary
			if not w.Realtime.Secondary.valid_action(d):return false
			if not p.has("trait"):continue
			var spec:Dictionary=w.Realtime.Secondary.rule(d.move)
			var self_target:bool=spec.recipient=="self"
			var uid:String=e.uid if self_target else d.target
			var oid:String=d.target if self_target else e.uid
			if not actors.has(uid) or not actors.has(oid):return false
			var before:Dictionary=p.trait.before;var other:Dictionary=p.trait.other
			for pair in [[uid,before,d.body_species if self_target else d.get("target_body_species",d.body_species)],[oid,other,d.get("target_body_species",d.body_species) if self_target else d.body_species]]:
				var k:String=d.session+"|"+pair[0]
				if grants.has(k):
					if pair[1].types!=grants[k].types or pair[1].ability!=grants[k].ability:return false
				else:
					var species:Dictionary=w.individual.catalog.get_record("species",pair[2])
					if species.is_empty() or pair[1].types!=species.types or pair[1].ability not in species.abilities+species.hidden_abilities:return false
			if p.applied:
				grants[d.session+"|"+uid]={"session":d.session,"move":d.move,"attack":d.rt.attack,"types":p.trait.after.types,"ability":p.trait.after.ability}
				if spec.mode=="ability_swap":grants[d.session+"|"+oid]={"session":d.session,"move":d.move,"attack":d.rt.attack,"types":p.trait.other_after.types,"ability":p.trait.other_after.ability}
		if e.kind in ["battle_action","skill_area_contact","skill_paralysis","skill_combo_status"]:
			var r:Dictionary=d.get("rt",{})
			var status_rows:Array=r.get("payload_status_attempts",[])
			if status_rows.is_empty() and r.has("payload_status"):status_rows=[r.payload_status]
			for row in status_rows+[r.get("status_effect",{}),d if e.kind=="skill_paralysis" else {}]:
				if row.is_empty():continue
				var uid:String=e.uid if e.kind=="skill_paralysis" or r.has("magic_coat") else d.target
				var prior:Dictionary=grants.get(d.session+"|"+uid,{})
				if row.has("trait_types") and (prior.is_empty() or row.trait_types!=prior.types):return false
				if not prior.is_empty() and (row.get("trait_types",[])!=prior.types or row.get("ability")!=prior.ability):return false
	for uid in actors:
		var a:Dictionary=actors[uid]
		if not a.has("battle_trait"):continue
		var p:Variant=a.battle_trait
		if not p is Dictionary or p.size()!=5 or not duels.has(p.get("session")) or uid not in duels[p.session].ids or a.has("battle_transform") or not valid_types(p.get("types")) or not Stamina.integer(p.get("attack")) or grants.get(p.session+"|"+uid,{})!=p:return false
	for s in duels.values():
		if s.phase!="realtime":continue
		for uid in s.ids:
			if actors[uid].get("battle_trait",{})!=grants.get(s.id+"|"+uid,{}):return false
	return true
static func valid_history(w,duels:Dictionary,actors:Dictionary,events:Array)->bool:
	if not SpecialBattle.valid_history(w,duels,actors,events) or not valid_traits(w,duels,actors,events):return false
	var grants:Dictionary={}; var releases:Dictionary={}; var floor_serial:=0
	for e in events:
		if e.kind=="battle_action": floor_serial=int(e.data.serial); break
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="ability_imposter":
			var p:Variant=d.get("form")
			if not valid(w,p) or p.attack!=0 or p.tick!=0 or not actors.has(e.uid) or not actors.has(p.source) or e.uid==p.source or actors[e.uid].species_id!="DITTO":return false
			var key:String=p.session+"|"+e.uid
			if grants.has(key):return false
			grants[key]=p
		if e.kind=="battle_action" and d.get("rt",{}).has("transform"):
			var p:Variant=d.rt.transform
			var key:String=d.session+"|"+e.uid
			if d.move!="TRANSFORM" or d.effect!="transform" or not valid(w,p) or p.session!=d.session or p.source!=d.target or p.tick!=d.rt.tick or p.attack!=d.rt.attack or p.species!=d.body_species or grants.has(key) or not actors.has(e.uid) or not actors.has(p.source): return false
			grants[key]=p
		if e.kind in ["rt_move_released","battle_action"] and d.has("transform_origin"):
			var p:Variant=d.transform_origin
			var key:String=d.session+"|"+e.uid
			if not valid(w,p) or p.session!=d.session or not d.has("program") or not p.recipes.any(func(r):return w.Realtime.Program.same_recipe(r,d.program)): return false
			var attack:int=int(d.attack if e.kind=="rt_move_released" else d.rt.attack)
			var tick:int=int(d.tick if e.kind=="rt_move_released" else d.rt.tick)
			if attack<=p.attack or tick<p.tick: return false
			if grants.has(key) and grants[key]!=p: return false
			if not grants.has(key) and duels.has(d.session): return false
			var release_key:String=d.session+":"+str(attack)
			if e.kind=="rt_move_released": releases[release_key]=p
			elif releases.has(release_key) and releases[release_key]!=p: return false
		if e.kind in ["hit","battle_action"] and d.has("rt") and d.has("body_species"):
			var source:String=d.attacker if e.kind=="hit" else e.uid
			var victim:String=e.uid if e.kind=="hit" else d.target
			for pair in [[source,d.body_species],[victim,d.get("target_body_species",d.body_species)]]:
				var key:String=d.session+"|"+pair[0]
				if grants.has(key) and pair[1]!=grants[key].species: return false
	for uid in actors:
		var a:Dictionary=actors[uid]
		if not a.has("battle_transform"): continue
		var p:Variant=a.battle_transform
		if not valid(w,p) or not duels.has(p.session) or uid not in duels[p.session].ids or p.source not in duels[p.session].ids or p.source==uid or grants.get(p.session+"|"+uid,{})!=p or a.has("body_shape") or a.has("underground"): return false
		var source:Dictionary=actors[p.source]
		if source.species_id!=p.species or source.shiny!=p.shiny or source.ability!=p.ability or not compatible_body(a,source) or p.attack==0 and a.ability!="IMPOSTER": return false
		var native:Dictionary=w.individual.stats(source)
		for k in STATS:
			if p.stats[k]!=native[k]: return false
		var original:Dictionary=a.duplicate(false); original.erase("battle_transform")
		var before:=Body.collision_volume(original); var after:=Body.collision_volume(a)
		if after.x+0.001<before.x or after.y+0.001<before.y or after.z+0.001<before.z: return false
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]; var p:Dictionary=actors[uid].get("battle_transform",{})
			if p!=grants.get(s.id+"|"+uid,{}): return false
			if m.attack.has("transform_origin") and (p.is_empty() or m.attack.transform_origin!=p): return false
			if m.attack.has("transform_offer"):
				var offer:Variant=m.attack.transform_offer
				if not offer is Dictionary or offer.get("source") not in s.ids or offer.source==uid or m.attack.get("program",{}).get("base")!="TRANSFORM": return false
				var b:Dictionary=actors[offer.source]; var stats:Dictionary={}; var native:Dictionary=w.individual.stats(b)
				for k in STATS: stats[k]=int(native[k])
				var expected:Dictionary={"source":b.uid,"species":b.species_id,"shiny":b.shiny,"ability":b.ability,"stats":stats,"recipes":recipes(w,s,actors[uid],b)}
				if not same_offer(w,expected,offer): return false
	return true
