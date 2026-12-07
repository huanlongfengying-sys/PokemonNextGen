extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## One flat canonical PokemonIndividual state, extended by ecology fields.
## No second battle-stat ledger. Shared formulas and validation are authoritative.
const Catalog=preload("res://runtime/pokemon_catalog.gd")
const Individual=preload("res://runtime/pokemon_individual.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const DATA="res://runtime/ecology/data/individual_catalog.json"
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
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
	catalog.tables=data.tables.duplicate(true); Vitals.species_table.merge(catalog.tables.species,true); ready=true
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
	if not Size.valid(old): return {}
	if not legacy:
		if old.has("species") or old.has("egg") or not Individual.new(catalog).validate(old): return {}
		if old.get("custody") not in ["wild","trainer"]: return {}
		if old.custody=="wild" and (old.ball!="" or old.original_trainer!=""): return {}
		if old.custody=="trainer" and (old.ball=="" or old.original_trainer==""): return {}
		if old.has("health") and not Vitals.migrate(old): return {}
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
	if egg: out.moves=[]
	if not out.alive: out.hp=0
	if not p.validate(out) or not Vitals.migrate(out,fresh): return {}
	return out

func remaining_egg_steps(a:Dictionary)->int:
	# Imported step count is projected from the existing ecology incubation clock;
	# wild incubation is not a separate walking-step timer.
	var duration:float=Profiles.get_profile(a).get("birth_minutes",1440)
	return maxi(1,ceili(int(species(a).hatch_steps)*maxf(0.0,duration-float(a.stage_age))/duration))

func update_level(a:Dictionary,level:int)->bool:
	if level<=int(a.level): return true
	var p:=Individual.new(catalog)
	if not p.restore(a): return false
	var target:int=Individual.exp_at(level,str(species(a).growth_rate))
	if target<0: return false
	var learned:Array=p.gain_experience(target-int(p.state.exp))
	for m in learned:
		if p.state.moves.size()<4: p.learn_move(m)
		else: p.learn_move(m,0)
	if int(p.state.level)!=level or not p.validate(p.state): return false
	a.clear(); a.merge(p.state,true); return true

func add_experience(a:Dictionary,amount:int)->bool:
	if amount<=0 or a.is_egg or not a.alive: return false
	var p:=Individual.new(catalog)
	if not p.restore(a): return false
	var old_level:int=p.state.level
	var learned:Array=p.gain_experience(amount)
	for m in learned:
		if p.state.moves.size()<4: p.learn_move(m)
		else:
			var slot:=0
			# Preserve the only currently implemented real-time attack until
			# the other learned moves have actual combat adapters.
			if p.state.moves[0].id=="TACKLE" and m!="TACKLE": slot=1
			p.learn_move(m,slot)
	for i in range(int(p.state.level)-old_level): p.change_happiness("levelup")
	if not p.validate(p.state): return false
	# Do not replace active ecology session/route dictionaries during a
	# completed movement or resource callback.
	for field in ["exp","level","hp","moves","happiness"]: a[field]=p.state[field]
	return true

func evolve(a:Dictionary,target:String,level:int)->bool:
	var original:=a.duplicate(true)
	var p:=Individual.new(catalog)
	if not p.restore(original): return false
	var candidate:=p.state
	if not update_level(candidate,level) or not p.change_species(target): return false
	for row in species(p.state).moves:
		if int(row[0])==0:
			if p.state.moves.size()<4: p.learn_move(str(row[1]))
			else: p.learn_move(str(row[1]),0)
	if not p.validate(p.state): return false
	a.clear(); a.merge(p.state,true); return true

func hatch(a:Dictionary)->bool:
	var p:=Individual.new(catalog)
	if not p.restore(a): return false
	p.state.is_egg=false; p.state.egg_steps=0
	for row in species(p.state).moves:
		if int(row[0])<=1 and p.state.moves.size()<4: p.learn_move(str(row[1]))
	if not p.validate(p.state): return false
	a.clear(); a.merge(p.state,true); return true

func inherit(a:Dictionary,parents:Array)->bool:
	if not a.is_egg or parents.size()!=2: return false
	var candidate:=a.duplicate(true)
	var r:=RandomNumberGenerator.new(); r.seed=hash(str(a.uid)+":inherit:"+str(a.personal_id))
	var pool:Array=Individual.STATS.duplicate()
	for i in range(3):
		var index:=r.randi_range(0,pool.size()-1); var stat:String=pool[index]; pool.remove_at(index)
		candidate.iv[stat]=parents[r.randi_range(0,1)].iv[stat]
	var p:=unit(candidate); candidate.hp=p.stats().HP
	if not p.validate(candidate): return false
	a.clear(); a.merge(candidate,true); return true

func damage(a:Dictionary,amount:int)->bool:
	if amount<=0 or a.is_egg or not a.alive or int(a.hp)<=0: return false
	a.hp=maxi(0,int(a.hp)-amount)
	if a.hp==0: a.status="NONE"; a.status_turns=0; a.hp_residual=0.0
	return true

func rest_recovery(w,a:Dictionary)->void:
	Vitals.recover(w,a)
