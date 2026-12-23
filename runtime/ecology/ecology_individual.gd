extends RefCounted
const Reproduction=preload("res://runtime/ecology/ecology_reproduction.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## One flat canonical PokemonIndividual state, extended by ecology fields.
## No second battle-stat ledger. Shared formulas and validation are authoritative.
const Catalog=preload("res://runtime/pokemon_catalog.gd")
const Individual=preload("res://runtime/pokemon_individual.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const DATA="res://runtime/ecology/data/individual_catalog.json"
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
var catalog:=Catalog.new()
var ready:=false
var rodents_ready:=false
var kanto_ready:=false
var speed_cache:Dictionary={}
# Static source definitions, not simulation state. Each model gets a deep
# copy of mutable tables, so no world can change another world's catalog.
static var source_cache:Dictionary={}
static var source_lock:=Mutex.new()
static func source_data(path:String)->Variant:
	source_lock.lock()
	if not source_cache.has(path):
		var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
		if raw is Dictionary:source_cache[path]=raw
	var data:Variant=source_cache.get(path)
	source_lock.unlock()
	return data

func load_family(kanto:bool=false)->bool:
	if ready and (not kanto or kanto_ready): return true
	if ready and kanto: return load_kanto()
	var data:Variant=source_data(DATA)
	if not data is Dictionary or data.get("schema")!=1 or not data.get("tables") is Dictionary: return false
	for id in data.tables.get("species",{}):
		if not Profiles.FAMILY.has(id): return false
	var legacy:Variant=source_data("res://runtime/ecology/data/legacy_items.json")
	if not legacy is Dictionary or legacy.get("schema")!=1 or not legacy.get("items") is Dictionary or legacy.items.is_empty():return false
	catalog.tables=data.tables.duplicate(true)
	# Definitions are shared immutable source data; only the per-world
	# index is copied. Never duplicate 7k full records for distant regions.
	catalog.tables.items.merge(legacy.items,true)
	preload("res://runtime/ecology/ecology_skill_items.gd").install_holdable(legacy.items)
	Vitals.species_table.merge(catalog.tables.species,true); ready=true
	return load_kanto() if kanto else true

func load_kanto()->bool:
	if kanto_ready: return true
	if not ready and not load_family(): return false
	var data:Variant=source_data("res://runtime/ecology/data/kanto_catalog.json")
	if not data is Dictionary or data.get("schema")!=1 or not data.get("tables") is Dictionary: return false
	if data.tables.get("species",{}).size()!=151 or data.get("founder_roots",[]).size()!=79: return false
	for id in data.tables.species:
		if not Profiles.FAMILY.has(id) or data.tables.species[id].get("species")!=id or int(data.tables.species[id].get("form",-1))!=0: return false
	for table in ["species","moves","abilities","items"]:
		catalog.tables[table].merge(data.tables.get(table,{}).duplicate(true),true)
	var berries:Variant=source_data("res://runtime/ecology/data/berry_catalog.json")
	if berries is Dictionary:
		for id in berries.get("rows",{}):catalog.tables.items[id]=berries.rows[id].item.duplicate(true)
		for id in berries.get("apricorns",{}):catalog.tables.items[id]=berries.apricorns[id].item.duplicate(true)
		for id in berries.get("special_items",{}):catalog.tables.items[id]=berries.special_items[id].item.duplicate(true)
	catalog.tables.items.merge(preload("res://runtime/ecology/ecology_meat.gd").material_items(),true)
	catalog.tables.items.merge(preload("res://runtime/ecology/ecology_player_survival.gd").item_rows(),true)
	catalog.tables.items.merge(preload("res://runtime/ecology/ecology_player_equipment.gd").item_rows(),true)
	if not Profiles.HumanSpecies.install(catalog):return false
	for id in Profiles.BattleForms.ROWS:
		var f:Dictionary=Profiles.BattleForms.ROWS[id]
		var row:Dictionary=catalog.get_record("species",f.species).duplicate(true)
		row.id=id;row.form=int(id.get_slice("_",1));row.types=f.types.duplicate();row.base_stats=f.base_stats.duplicate();row.height=f.height;row.weight=f.weight
		if not f.has("gmax_move"):row.abilities=[f.ability];row.hidden_abilities=[f.ability]
		catalog.tables.species[id]=row
	Vitals.species_table.merge(catalog.tables.species,true)
	kanto_ready=true
	return true

func selected_native(table:String,ids:Array)->Dictionary:
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(Catalog.ROOT.path_join(table+".dat.json")))
	var result:Dictionary={}
	if not raw is Dictionary: return result
	var data:Dictionary=raw.get("data",{})
	for pair in data.get("$hash",[]):
		if not pair is Array or pair.size()!=2 or not pair[1] is Dictionary: continue
		var id:String=str(Catalog.decode(pair[1].get("id","")))
		if id in ids: result[id]=Catalog.decode(pair[1])
	return result

func load_rodents()->bool:
	if rodents_ready: return true
	if not load_family(): return false
	var rows:Dictionary={}
	var ids:Array=[]
	for id in Profiles.FAMILY:
		if Profiles.FAMILY[id].behavior=="burrower": ids.append(id)
	var path:="res://runtime/ecology/data/rodent_catalog.json"
	if FileAccess.file_exists(path):
		var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary or parsed.get("schema")!=1 or not parsed.get("tables") is Dictionary: return false
		rows=parsed.tables
	else:
		# Native editor-only fallback. The preparation script emits the
		# exact compact slice for exports, without copying the full database.
		var species:=selected_native("species",ids)
		if species.size()!=ids.size(): return false
		var moves:Array=[]; var abilities:Array=[]
		for s in species.values():
			for m in s.moves:
				if m[1] not in moves: moves.append(m[1])
			for id in s.abilities+s.hidden_abilities:
				if id not in abilities: abilities.append(id)
		rows={"species":species,"moves":selected_native("moves",moves),"abilities":selected_native("abilities",abilities)}
	for id in ids:
		if not rows.get("species",{}).has(id): return false
		var s:Dictionary=rows.species[id]
		if s.get("species")!=id or int(s.get("form",-1))!=0: return false
		for m in s.moves:
			if not rows.get("moves",{}).has(m[1]) and not catalog.has_record("moves",m[1]): return false
		for ability in s.abilities+s.hidden_abilities:
			if not rows.get("abilities",{}).has(ability) and not catalog.has_record("abilities",ability): return false
	for table in ["species","moves","abilities"]: catalog.tables[table].merge(rows.get(table,{}),true)
	Vitals.species_table.merge(catalog.tables.species,true)
	rodents_ready=true
	return true

func unit(a:Dictionary)->RefCounted:
	var p:=Individual.new(catalog); p.state=a; return p

func stats(a:Dictionary)->Dictionary:
	return unit(a).stats()

# Exact formula dependencies, not a saved or separately advanced stat.
func speed_stat(a:Dictionary)->float:
	if a.has("special_form_id"):return float(Individual.stats_for_species(a,Profiles.BattleForms.ROWS[a.special_form_id]).SPEED)
	if a.get("battle_transform",{}).get("stats",{}).has("SPEED"): return float(a.battle_transform.stats.SPEED)
	var prior:Dictionary=speed_cache.get(a.uid,{})
	var sig:Array=prior.get("sig",[])
	if sig.size()!=5 or sig[0]!=a.species_id or sig[1]!=a.level or sig[2]!=a.get("stat_nature",a.nature) or sig[3]!=a.iv.SPEED or sig[4]!=a.ev.SPEED:
		sig=[a.species_id,a.level,a.get("stat_nature",a.nature),a.iv.SPEED,a.ev.SPEED]
		prior={"sig":sig,"value":float(stats(a).SPEED)}; speed_cache[a.uid]=prior
	return float(prior.value)

func species(a:Dictionary)->Dictionary:
	return catalog.get_record("species",str(a.get("species_id","")))

func migrate(a:Dictionary,legacy:bool,fresh:bool=false)->Dictionary:
	if not load_family(): return {}
	var old:=a.duplicate(true)
	if not Size.valid(old) or not Reproduction.valid(old) or not valid_aptitude(old) or not Partner.valid(old): return {}
	if not preload("res://runtime/ecology/ecology_skill_items.gd").valid_berry_memory(old):return {}
	if not legacy:
		if old.has("species") or old.has("egg") or not Individual.new(catalog).validate(old): return {}
		if old.get("custody") not in ["wild","trainer"]: return {}
		if old.has("inherited_moves"):
			var spec:=species(old)
			for id in old.inherited_moves:
				if not catalog.has_record("moves",id) or (id not in spec.get("egg_moves",[]) and not spec.get("moves",[]).any(func(m):return m[1]==id)):return {}
		if old.has("birth_moves"):
			var spec:Dictionary=catalog.get_record("species",old.birth_moves.species)
			if spec.is_empty() or old.get("parents",[]).size()!=2:return {}
			for id in old.birth_moves.moves:
				if not catalog.has_record("moves",id) or (id not in spec.get("egg_moves",[]) and not spec.get("moves",[]).any(func(m):return m[1]==id)):return {}
		if old.custody=="wild" and (old.ball!="" or old.original_trainer!=""): return {}
		if old.custody=="trainer" and (old.ball=="" or old.original_trainer==""): return {}
		if old.has("health") and not Vitals.migrate(old): return {}
		if not old.has("native_move_repertoire"):
			remember_level_moves(old)
		return old
	if old.has("species_id") or old.has("is_egg"): return {}
	var exact:String=old.get("species",""); var egg:bool=old.get("egg",false)
	var r:=RandomNumberGenerator.new(); r.seed=hash(str(old.uid)+":"+str(int(old.personal_id)))
	var p:=Individual.new(catalog)
	var options:Dictionary={"gender":old.gender}
	if not fresh: options.shiny=false # pre-unification trial did not record shininess
	if not p.create(exact,int(old.level),str(old.uid),r,options): return {}
	var out:=p.snapshot()
	for k in old:
		if k not in ["species","egg"]: out[k]=old[k]
	out.custody="wild"; out.ball=""; out.personal_id=int(old.personal_id)
	out.is_egg=egg; out.egg_steps=remaining_egg_steps(out) if egg else 0
	# Fresh wild individuals may carry the same ability slots as bred
	# individuals. Separate identity-seeded draw does not disturb world RNG.
	if fresh and not egg and exact!="HUMAN":
		out.ability=wild_ability(species(out),str(out.uid),int(out.personal_id),out.ability)
	if egg: out.moves=[]
	remember_level_moves(out)
	if not out.alive: out.hp=0
	if not p.validate(out) or not Vitals.migrate(out,fresh): return {}
	return out

static func wild_ability(row:Dictionary,uid:String,personal_id:int,fallback:String="")->String:
	var normal:Array=row.get("abilities",[])
	var hidden:Array=row.get("hidden_abilities",[])
	var ability_rng:=RandomNumberGenerator.new();ability_rng.seed=hash(uid+":wild-ability:"+str(personal_id))
	if not hidden.is_empty() and ability_rng.randf()<0.02:return hidden[ability_rng.randi_range(0,hidden.size()-1)]
	return normal[ability_rng.randi_range(0,normal.size()-1)] if not normal.is_empty() else fallback

# One canonical move array: level learning is knowledge acquisition, not
# replacing a move in a turn-based four-slot loadout.
func remember_level_moves(a:Dictionary)->void:
	a.native_move_repertoire=true
	if a.is_egg or a.species_id=="HUMAN":return
	var p:=unit(a)
	for row in species(a).get("moves",[]):
		if int(row[0])<=int(a.level):
			p.learn_move(str(row[1]))

func remaining_egg_steps(a:Dictionary)->int:
	# Imported step count is projected from the existing ecology incubation clock;
	# wild incubation is not a separate walking-step timer.
	var duration:float=Reproduction.incubation(a)
	return maxi(1,ceili(int(species(a).hatch_steps)*maxf(0.0,duration-float(a.stage_age))/duration))

func update_level(a:Dictionary,level:int)->bool:
	if level<=int(a.level): return true
	var p:=Individual.new(catalog)
	if not p.restore(a): return false
	var target:int=Individual.exp_at(level,str(species(a).growth_rate))
	if target<0: return false
	var learned:Array=p.gain_experience(target-int(p.state.exp))
	for m in learned:p.learn_move(m)
	if int(p.state.level)!=level or not p.validate(p.state): return false
	a.clear(); a.merge(p.state,true); return true

func add_experience(a:Dictionary,amount:int)->bool:
	if amount<=0 or a.is_egg or not a.alive: return false
	var p:=Individual.new(catalog)
	if not p.restore(a): return false
	var old_level:int=p.state.level
	var learned:Array=p.gain_experience(amount)
	for m in learned:p.learn_move(m)
	for i in range(int(p.state.level)-old_level): p.change_happiness("levelup")
	if not p.validate(p.state): return false
	# Do not replace active ecology session/route dictionaries during a
	# completed movement or resource callback.
	for field in ["exp","level","hp","moves","happiness"]: a[field]=p.state[field]
	return true

func evolve(a:Dictionary,target:String,level:int)->bool:
	if a.get("held_item","")=="EVERSTONE" and a.get("base_species","") not in NextGenPokemonEvolution.EVERSTONE_EXCEPTIONS:return false
	var original:=a.duplicate(true)
	var p:=Individual.new(catalog)
	if not p.restore(original): return false
	var candidate:=p.state
	if not update_level(candidate,level) or not p.change_species(target): return false
	remember_level_moves(p.state)
	if not p.validate(p.state): return false
	a.clear(); a.merge(p.state,true); return true

func hatch(a:Dictionary)->bool:
	var p:=Individual.new(catalog)
	if not p.restore(a): return false
	p.state.is_egg=false; p.state.egg_steps=0
	remember_level_moves(p.state)
	if not p.state.get("inherited_moves",[]).is_empty():
		p.state.birth_moves={"species":p.state.species_id,"moves":p.state.inherited_moves.duplicate()}
	for id in p.state.get("inherited_moves",[]):
		if p.state.moves.any(func(m):return m.id==id):continue
		p.learn_move(id)
	p.state.erase("inherited_moves")
	if not p.validate(p.state): return false
	a.clear(); a.merge(p.state,true); return true

const APTITUDES=["learning","energy","reaction","fertility"]
static func aptitude(a:Dictionary,k:String)->float:
	return float(a.get("birth_aptitude",{}).get(k,50))
static func valid_aptitude(a:Dictionary)->bool:
	# Optional innate adaptation: absent in all historical saves. The two
	# small integer alleles are selected at conception, never by training.
	if a.has("birth_acclimation"):
		var inherited:Variant=a.birth_acclimation
		if not inherited is Dictionary or inherited.is_empty() or inherited.size()>2 or a.get("parents",[]).size()!=2:return false
		for k in inherited:
			var n:Variant=inherited[k]
			if k not in ["cold","heat"] or not (n is int or n is float) or not is_finite(float(n)) or n!=floor(float(n)) or n<1 or n>5:return false
	if a.has("birth_aptitude"):
		var v:Variant=a.birth_aptitude
		if not v is Dictionary or v.size()!=APTITUDES.size():return false
		for key in APTITUDES:
			var x:Variant=v.get(key)
			if not (x is int or x is float) or not is_finite(float(x)) or x!=floorf(float(x)) or x<0 or x>100:return false
	if a.has("birth_moves"):
		var p:Variant=a.birth_moves
		if a.get("is_egg",false) or not p is Dictionary or p.size()!=2 or not p.get("species") is String or not p.get("moves") is Array or p.moves.is_empty() or p.moves.size()>4:return false
		var seen:Dictionary={}
		for id in p.moves:
			if not id is String or id=="" or seen.has(id):return false
			seen[id]=true
	if a.has("inherited_moves"):
		if not a.get("is_egg",false) or not a.inherited_moves is Array or a.inherited_moves.size()>4:return false
		var seen:Dictionary={}
		for id in a.inherited_moves:
			if not id is String or id=="" or seen.has(id):return false
			seen[id]=true
	return true
func inherit(a:Dictionary,parents:Array)->bool:
	if (not a.is_egg and not (a.species_id=="HUMAN" and int(a.get("age",-1))==0 and a.get("parents",[]).size()==2)) or parents.size()!=2:return false
	var candidate:=a.duplicate(true)
	var r:=RandomNumberGenerator.new();r.seed=hash(str(a.uid)+":inherit:"+str(a.personal_id))
	var pool:Array=Individual.STATS.duplicate()
	for i in range(3):
		var index:=r.randi_range(0,pool.size()-1);var stat:String=pool[index];pool.remove_at(index)
		candidate.iv[stat]=parents[r.randi_range(0,1)].iv[stat]
	# The remaining IVs are fresh native draws. Rare mutations affect
	# aptitude, not accumulated battle records.
	candidate.birth_aptitude={}
	for k in APTITUDES:
		var v:float=(aptitude(parents[0],k)+aptitude(parents[1],k))*0.5+r.randfn(0.0,12.0)
		if r.randf()<0.04:v=r.randf_range(0,100)
		candidate.birth_aptitude[k]=clampi(roundi(v),0,100)
	# Independent seed: enabling adaptation cannot reroll the old IV,
	# ability, gender, nature, or egg-move draw. Acquired tolerance is NOT
	# copied: sustained parental exposure only changes a small mutation
	# probability at conception. Existing inherited alleles segregate.
	var thermal_rng:=RandomNumberGenerator.new();thermal_rng.seed=hash(str(a.uid)+":acclimation:"+str(a.personal_id))
	var acclimation:Dictionary={}
	for key in ["cold","heat"]:
		var allele:int=int(parents[thermal_rng.randi_range(0,1)].get("birth_acclimation",{}).get(key,0))
		var exposure:=0.0
		for parent in parents:exposure+=clampf(float(parent.get("practice_minutes",{}).get("life:"+key,0))/2880.0,0.0,1.0)*0.5
		if thermal_rng.randf()<0.02+0.08*exposure:allele=clampi(allele+thermal_rng.randi_range(1,2),0,5)
		if allele>0:acclimation[key]=allele
	candidate.erase("birth_acclimation")
	if not acclimation.is_empty():candidate.birth_acclimation=acclimation
	var mother:Dictionary=parents[0] if parents[0].gender=="FEMALE" else parents[1]
	var row:=species(candidate)
	var normal:Array=row.get("abilities",[]);var hidden:Array=row.get("hidden_abilities",[])
	# Reuse the native ability-slot inheritance policy across evolution
	# stages, where the same slot can have a different ability name.
	var maternal:=species(mother)
	var hidden_slot:int=maternal.get("hidden_abilities",[]).find(mother.ability)
	var normal_slot:int=maternal.get("abilities",[]).find(mother.ability)
	if hidden_slot>=0 and normal_slot<0 and hidden_slot<hidden.size() and r.randf()<0.60:candidate.ability=hidden[hidden_slot]
	elif normal_slot>=0 and not normal.is_empty() and r.randf()<0.80:candidate.ability=normal[mini(normal_slot,normal.size()-1)]
	elif not normal.is_empty():candidate.ability=normal[r.randi_range(0,normal.size()-1)]
	if not hidden.is_empty() and r.randf()<0.03:candidate.ability=hidden[r.randi_range(0,hidden.size()-1)]
	if r.randf()<0.45:
		candidate.nature=parents[r.randi_range(0,1)].nature;candidate.stat_nature=candidate.nature
	var known:Array=[]
	for parent in parents:known.append(parent.moves.map(func(m):return m.id))
	var latent:Array=[]
	# Reuse native egg-move and shared level-up legality, as in pokemon_eggs.gd.
	for id in row.get("egg_moves",[]):
		if (id in known[0] or id in known[1]) and catalog.has_record("moves",id) and id not in latent:latent.append(id)
	for m in row.get("moves",[]):
		if int(m[0])>1 and m[1] in known[0] and m[1] in known[1] and m[1] not in latent and catalog.has_record("moves",m[1]):latent.append(m[1])
	if candidate.is_egg and not latent.is_empty():candidate.inherited_moves=latent.slice(0,4)
	var p:=unit(candidate);candidate.hp=p.stats().HP
	if not p.validate(candidate) or not valid_aptitude(candidate):return false
	a.clear();a.merge(candidate,true);return true

func damage(a:Dictionary,amount:int)->bool:
	if amount<=0 or a.is_egg or not a.alive or int(a.hp)<=0: return false
	a.hp=maxi(0,int(a.hp)-amount)
	if a.hp==0: a.status="NONE"; a.status_turns=0; a.hp_residual=0.0
	return true

func rest_recovery(w,a:Dictionary)->void:
	Vitals.recover(w,a)
