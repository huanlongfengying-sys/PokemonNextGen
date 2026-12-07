extends RefCounted
## Battle-only projection. The canonical individual, HP, mass, genes, age,
## inventory and ecology profile are never replaced. Expanding compatible
## bodies only: the original envelope must fit whenever the form ends.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const STATS=["ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]
static func shape(a:Dictionary)->String:
	return str(a.get("battle_transform",{}).get("species",a.species_id))
static func types(w,a:Dictionary)->Array:
	return w.individual.catalog.get_record("species",shape(a)).get("types",[])
static func ability(a:Dictionary)->String:
	return str(a.get("battle_transform",{}).get("ability",a.ability))
static func stat(a:Dictionary,key:String,base:float)->float:
	return float(a.get("battle_transform",{}).get("stats",{}).get(key,base))
static func recipes(w,s:Dictionary,a:Dictionary,b:Dictionary)->Array:
	var out:Array=[]
	for slot in b.moves:
		var p:Dictionary=w.Realtime.CopySkill.native_recipe(w,slot.id)
		if not p.is_empty() and w.Realtime.CopySkill.usable(w,s,a,{"recipe":p}) and not out.has(p): out.append(p)
	return out
static func offer(w,s:Dictionary,a:Dictionary)->Dictionary:
	if s.get("group",false) or s.has("cave") or s.has("predator") or s.has("defender") or s.has("bird_conflict") or a.has("body_shape") or a.has("battle_transform"): return {}
	if not w.spatial_motion_enabled or not w.size_variation_enabled: return {}
	var uid:String=w.Realtime.Group.opponent(s,a.uid)
	var b:Dictionary=w.animals[uid]
	if not b.alive or b.hp<=0 or b.has("body_shape") or b.has("battle_transform") or Profiles.get_profile(a).body!=Profiles.get_profile(b).body: return {}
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
	for p in form.recipes:
		if Stamina.available(a,p.base) and w.Realtime.CopySkill.usable(w,s,a,{"recipe":p}) and w.Realtime.Program.executable(w,s,a,p): return p
	return {}
static func valid(w,p:Variant)->bool:
	if not p is Dictionary or p.size()!=9 or not p.get("source") is String or p.source.is_empty() or not p.get("species") in Profiles.FAMILY or not p.get("shiny") is bool or not p.get("ability") is String or not p.get("stats") is Dictionary or p.stats.size()!=5 or not p.get("recipes") is Array or p.recipes.is_empty() or p.recipes.size()>4 or not p.get("session") is String or not p.session.begins_with("spar:"): return false
	for k in ["attack","tick"]:
		if not Stamina.integer(p.get(k)) or p[k]<1: return false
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
static func valid_history(w,duels:Dictionary,actors:Dictionary,events:Array)->bool:
	var grants:Dictionary={}; var releases:Dictionary={}; var floor_serial:=0
	for e in events:
		if e.kind=="battle_action": floor_serial=int(e.data.serial); break
	for e in events:
		var d:Dictionary=e.data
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
		if source.species_id!=p.species or source.shiny!=p.shiny or source.ability!=p.ability or Profiles.get_profile(a).body!=Profiles.get_profile(source).body: return false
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
