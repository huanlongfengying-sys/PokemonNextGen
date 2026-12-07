extends RefCounted
## Data-driven pair reactions adapted from GopherSand reaction dispatch
## and Sandspiel material transitions. Values are integer portions of
## an existing paid SP source, not new HP, SP or physical mass.
const Operations=preload("res://runtime/ecology/ecology_skill_operations.gd")
const ELEMENT=Operations.ENERGY_MATERIAL
const Properties=preload("res://runtime/ecology/ecology_skill_properties.gd")
const FORMS={"steam":"cloud","toxic_cloud":"cloud","smoke":"cloud","dust":"cloud","charged_water":"ball","ice":"ball","charged_metal":"ball","bound_water":"ball"}
## Rule order is explicit, deterministic and independent of caster order.
## Pair inputs convert one unit each, preserving both owners. A product
## remains a legal reactant in a later rule/collision.
const RULES=[
	{"a":{"kind":"heat"},"b":{"kind":"liquid"},"out":"steam","retain_product":true},
	{"a":{"kind":"cold"},"b":{"kind":"steam"},"out":"liquid","retain_product":true},
	{"a":{"kind":"heat"},"b":{"kind":"ice"},"out":"liquid","retain_product":true},
	{"a":{"kind":"cold"},"b":{"kind":"liquid"},"out":"ice","retain_product":true},
	{"a":{"kind":"heat"},"b":{"kind":"cold"},"out":"neutral","retain_product":true},
	{"a":{"kind":"charge"},"b":{"kind":"liquid"},"out":"charged_water","retain_product":true},
	{"a":{"kind":"charge"},"b":{"kind":"metal"},"out":"charged_metal","retain_product":true},
	{"a":{"kind":"air"},"b":{"kind":"toxic"},"out":"toxic_cloud","retain_product":true},
	{"a":{"kind":"air"},"b":{"kind":"grain"},"out":"dust","retain_product":true},
	{"a":{"kind":"air"},"b":{"kind":"stone"},"out":"dust","retain_product":true},
	{"a":{"kind":"heat"},"b":{"kind":"biomass"},"out":"smoke","retain_product":true},
	{"a":{"kind":"heat"},"b":{"kind":"fiber"},"out":"smoke","retain_product":true},
	{"a":{"kind":"force"},"b":{"kind":"liquid"},"out":"bound_water","retain_product":true},
	{"a":{"kind":"air"},"b":{"kind":"steam"},"out":"steam","retain_product":true},
	{"a":{"kind":"air"},"b":{"kind":"smoke"},"out":"smoke","retain_product":true},
	{"a":{"kind":"cold"},"b":{"kind":"charged_water"},"out":"ice","retain_product":true},
	{"a":{"kind":"heat"},"b":{"kind":"bound_water"},"out":"steam","retain_product":true},
	{"a":{"kind":"stable"},"b":{"kind":"noise"},"out":"neutral","retain_product":true},
	{"a":{"kind":"impulse"},"b":{"kind":"stone"},"out":"grain","retain_product":true}
]
static func total(m:Dictionary)->int:
	var n:=0
	for k in m: n+=int(m[k])
	return n
static func valid(m:Variant)->bool:
	if not m is Dictionary or m.is_empty() or m.size()>32: return false
	for k in m:
		var v:Variant=m[k]
		if not k is String or not Properties.known(k) or not (v is int or v is float) or not is_finite(float(v)) or v<=0 or v>100000 or int(v)!=v: return false
	return total(m)<=100000
static func allocate(weights:Dictionary,n:int)->Dictionary:
	var out:Dictionary={}; var keys:Array=weights.keys(); keys.sort()
	var all:=total(weights)
	if all<=0 or n<=0: return out
	var prior:=0; var cumulative:=0
	for key in keys:
		cumulative+=int(weights[key])
		var value:=floori(float(n)*cumulative/all)
		if value>prior: out[key]=value-prior
		prior=value
	return out
static func material(mix:Dictionary,n:int)->Dictionary:
	var weights:Dictionary={}
	for element in mix:
		if ELEMENT.has(element): weights[ELEMENT[element]]=int(mix[element])
	return allocate(weights,n)
static func remaining(row:Dictionary,mix:Dictionary,materialize:bool=false)->Dictionary:
	var seed:Dictionary=row.get("resume",{})
	if int(row.get("reaction_interval",0))>0:
		var p:Dictionary={"mix":mix,"materialize":materialize,"reaction_interval":int(row.reaction_interval),"structural":row.get("structural",false)}
		return allocate(contact_material(p,seed,maxi(0,int(row.age)-1)),int(row.units))
	if seed.has("materials"): return allocate(seed.materials,int(row.units))
	return compose(mix,int(row.units),row.get("structural",false)) if materialize else material(mix,int(row.units))
static func count(sources:Dictionary,kind:String)->int:
	var n:=0
	for key in sources: n+=int(sources[key].get(kind,0))
	return n
static func transform(sources:Dictionary,kind:String,out:String,n:int)->void:
	if kind==out: return
	var keys:Array=sources.keys(); keys.sort()
	for key in keys:
		var m:Dictionary=sources[key]; var take:=mini(n,int(m.get(kind,0)))
		if take<=0: continue
		m[kind]=int(m[kind])-take
		if m[kind]==0: m.erase(kind)
		m[out]=int(m.get(out,0))+take
		n-=take
		if n==0: break
static func react(rows:Array)->Dictionary:
	var sources:Dictionary={}; var prior:=false; var extended:=false;var structural:=false
	for row in rows:
		if not row.get("reaction_enabled",false) or not valid(row.get("materials")) or total(row.materials)!=row.units: return {}
		sources[row.key]=row.materials.duplicate(true)
		prior=prior or row.get("resume",{}).has("materials") or row.get("materialize",false)
		extended=extended or row.get("materialize",false)
		structural=structural or row.get("structural",false) or row.materials.keys().any(func(k):return str(k).begins_with("~"))
	var events:=convert_materials(sources,extended,structural)
	if events.is_empty() and not prior: return {}
	return {"sources":sources,"reactions":events}
static func convert_materials(sources:Dictionary,extended:bool,structural:bool=false)->Array:
	var events:Array=Properties.convert(sources,count,transform) if extended else []
	events.append_array(Properties.convert(sources,count,transform,0,RULES))
	if structural:
		for i in range(MAX_STAGES):
			var step:=Properties.assemble(sources,count,transform)
			if step.is_empty():break
			events.append_array(step)
	return events
static func compose(mix:Dictionary,n:int,structural:bool=false)->Dictionary:
	var sources:Dictionary={"source":material(mix,n)}
	convert_materials(sources,true,structural)
	return sources.source
## GopherSand's processed-cell/lifetime idea adapted to deterministic
## stages of paid material units. A stage applies one existing rule;
## products remain reactants for the next stage. No free environmental mass.
const MAX_STAGES:=12
static func next_stage(materials:Dictionary,structural:bool=false)->Dictionary:
	var sources:Dictionary={"source":materials.duplicate(true)}
	var events:=Properties.convert(sources,count,transform,1)
	if events.is_empty():events=Properties.convert(sources,count,transform,1,RULES)
	if events.is_empty() and structural:events=Properties.assemble(sources,count,transform)
	return {"materials":sources.source,"reactions":events}
static func stages(p:Dictionary,n:int=100)->Array:
	return stages_from(material(p.mix,n),p.get("structural",false))
static var stage_cache:Dictionary={}
static func stages_from(initial:Dictionary,structural:bool=false)->Array:
	var key:=Properties.Graph.fingerprint(initial)+":"+str(structural)
	if stage_cache.has(key):return stage_cache[key].duplicate(true)
	var m:=initial; var out:Array=[m]
	for i in range(MAX_STAGES):
		var step:=next_stage(m,structural or m.keys().any(func(k):return str(k).begins_with("~")))
		if step.reactions.is_empty(): break
		m=step.materials; out.append(m)
	if stage_cache.size()>=128:stage_cache.clear()
	stage_cache[key]=out.duplicate(true)
	return out
static func kinetic_state(history:Array,elapsed:int,interval:int)->Dictionary:
	var index:=clampi(elapsed/interval,0,history.size()-1)
	var a:Dictionary=history[index]
	if index>=history.size()-1 or elapsed%interval==0:return a
	var b:Dictionary=history[index+1]
	var progress:=elapsed%interval
	var consumed:Dictionary={};var produced:Dictionary={}
	for k in a:
		var n:=int(a[k])-int(b.get(k,0))
		if n>0:consumed[k]=n
	for k in b:
		var n:=int(b[k])-int(a.get(k,0))
		if n>0:produced[k]=n
	# Both sides use the same integer transfer, bounded by the stage debit.
	var moved:=0
	var out:=a.duplicate()
	var part:Dictionary={}
	for k in consumed:
		var n:=floori(float(consumed[k])*progress/interval)
		if n>0:part[k]=n;moved+=n
	for k in part:
		out[k]=int(out[k])-int(part[k])
		if out[k]==0:out.erase(k)
	var additions:=allocate(produced,moved)
	for k in additions:out[k]=int(out.get(k,0))+int(additions[k])
	return out
static func contact_material(p:Dictionary,seed:Dictionary={},age:int=0)->Dictionary:
	if p.has("reaction_interval"):
		var history:=stages_from(seed.materials,p.get("structural",false)) if seed.has("materials") else stages(p)
		var elapsed:=maxi(age-int(seed.get("material_age",seed.get("age",0))),0) if seed.has("materials") else maxi(age,0)
		if p.get("structural",false):return kinetic_state(history,elapsed,int(p.reaction_interval))
		return history[clampi(floori(float(elapsed)/int(p.reaction_interval)),0,history.size()-1)]
	if seed.has("materials"): return seed.materials
	return compose(p.mix,100,p.get("structural",false)) if p.get("materialize",false) else material(p.mix,100)
static func properties(p:Dictionary,seed:Dictionary={},age:int=0)->Dictionary:
	return Properties.properties(contact_material(p,seed,age)) if p.has("mix") else {}
static func motion_properties(p:Dictionary,seed:Dictionary={},offset:int=0)->Dictionary:
	if not p.has("reaction_interval"): return properties(p,seed)
	return material_curves(seed.materials if seed.has("materials") else material(p.mix,100),int(p.reaction_interval),offset,p.get("structural",false))
static func material_curves(initial:Dictionary,interval:int,offset:int=0,structural:bool=false)->Dictionary:
	var history:=stages_from(initial,structural); var out:Dictionary={}
	var descriptors:Array=[]
	if structural:
		# VM curves are sampled on the same authoritative frame grid.
		for i in range(mini(720,(history.size()-1)*interval)+1):
			descriptors.append(Properties.properties(kinetic_state(history,i,interval)))
	else:
		for m in history:descriptors.append(Properties.properties(m))
	for key in Properties.LIMITS:
		var values:Array=[]
		for d in descriptors: values.append(float(d[key]))
		out[key]={"curve":values,"step":1 if structural else interval}
		if offset>0: out[key].offset=offset
	return out
static func form(chemistry:Dictionary,fallback:String)->String:
	if chemistry.is_empty(): return fallback
	var n:=0; var kind:=""; var sum:=0
	for m in chemistry.sources.values(): sum+=total(m)
	var keys:Array=FORMS.keys(); keys.sort()
	for key in keys:
		var v:=count(chemistry.sources,key)
		if v>n: n=v; kind=key
	if kind!="" and n*2>=sum:return FORMS[kind]
	var aggregate:Dictionary={}
	for m in chemistry.sources.values():
		for k in m:aggregate[k]=int(aggregate.get(k,0))+int(m[k])
	if aggregate.keys().any(func(k):return str(k).begins_with("~")):
		var v:=Properties.properties(aggregate)
		if v.material_suspension>=65:return "cloud"
		if v.material_fluidity>=50:return "ball"
	return fallback

## Contact interpretation is a separate adapter, not a rewritten learned
## recipe. A material may transmit heat without carrying combustible
## fuel. Non-combustible steam therefore has no environment FIRE share.
const PRODUCTS={
	"steam":{"FIRE":50,"WATER":50},"toxic_cloud":{"POISON":100},
	"smoke":{"NORMAL":100},"dust":{"GROUND":100},"charged_water":{"WATER":50,"ELECTRIC":50},
	"ice":{"ICE":100},"charged_metal":{"STEEL":50,"ELECTRIC":50},"bound_water":{"WATER":50,"PSYCHIC":50},
	"wet_fiber":{"BUG":50,"WATER":50},"charged_fiber":{"BUG":40,"ELECTRIC":60},"frozen_fiber":{"BUG":40,"ICE":60},
	"wet_organic":{"GRASS":50,"WATER":50},"charged_organic":{"GRASS":40,"ELECTRIC":60},"frozen_organic":{"GRASS":40,"ICE":60}
}
const ENVIRONMENT={"heat":"FIRE","cold":"ICE","ice":"ICE","charge":"ELECTRIC","charged_water":"ELECTRIC","charged_metal":"ELECTRIC","toxic":"POISON","toxic_cloud":"POISON","charged_fiber":"ELECTRIC","charged_organic":"ELECTRIC","frozen_fiber":"ICE","frozen_organic":"ICE"}
static func type_weights(kind:String)->Dictionary:
	if PRODUCTS.has(kind):return PRODUCTS[kind]
	if kind.begins_with("~"):
		var parts:=Properties.Graph.decode(kind);var weights:Dictionary={}
		for k in parts:
			var t:=type_weights(k)
			for e in t:weights[e]=int(weights.get(e,0))+int(parts[k])*int(t[e])
		return allocate(weights,100)
	var type:String=str(ELEMENT.find_key(kind))
	return {type:100} if type in ELEMENT else {}
static func impact_mix(m:Dictionary)->Dictionary:
	var weights:Dictionary={}
	for kind in m:
		var types:Dictionary=type_weights(kind)
		if types.is_empty():return {}
		for t in types: weights[t]=int(weights.get(t,0))+int(m[kind])*int(types[t])
	return allocate(weights,100)
static func contact_tick(c:Dictionary)->int:
	if c.has("native"): return contact_tick(c.native)
	return maxi(0,int(c.get("attachment",{}).get("age",c.get("age",1)))-1)
static func damage_recipe(p:Dictionary,c:Dictionary)->Dictionary:
	if c.has("native"): return damage_recipe(p,c.native)
	var seed:Dictionary=c.get("resume",{})
	if not seed.has("materials") and not p.get("materialize",false): return p
	var mix:=impact_mix(contact_material(p,seed,contact_tick(c)))
	if mix.is_empty(): return p
	var out:=p.duplicate(false); out.mix=mix
	return out
static func environment_mix(p:Dictionary,seed:Dictionary,age:int=0)->Dictionary:
	if not seed.has("materials") and not p.get("materialize",false): return p.mix
	var weights:Dictionary={}; var current:=contact_material(p,seed,age)
	for k in current:
		var parts:=Properties.Graph.constituents(k)
		var distributed:=allocate(parts,int(current[k]))
		for component in distributed:
			var element:String=ENVIRONMENT.get(component,"NORMAL")
			weights[element]=int(weights.get(element,0))+int(distributed[component])
	if current.keys().any(func(k):return str(k).begins_with("~")):
		var physical:=Properties.properties(current)
		# Transfer efficiency depends on the actual composite, rather
		# than the type label. Untransmitted energy stays inert.
		var efficiency:Dictionary={"ELECTRIC":physical.material_conductivity,"FIRE":physical.material_heat,"ICE":physical.material_rigidity,"POISON":physical.material_fluidity}
		for element in efficiency:
			var previous:=int(weights.get(element,0))
			if previous<=0:continue
			var transmitted:=floori(float(previous)*float(efficiency[element])/100.0)
			weights[element]=transmitted;weights["NORMAL"]=int(weights.get("NORMAL",0))+previous-transmitted
	return allocate(weights,100)
