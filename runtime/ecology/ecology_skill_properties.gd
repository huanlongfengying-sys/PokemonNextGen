extends RefCounted
## A material property descriptor is a derived value, not another SP
## account. Integer weighted means preserve the original paid allocation.
## Reaction dispatch follows the existing GopherSand/Sandspiel pattern.
const Graph=preload("res://runtime/ecology/ecology_material_graph.gd")
const KEYS=["heat","moisture","conductivity","cohesion","rigidity","toxicity","porosity"]
const LIMITS={"material_heat":100,"material_moisture":100,"material_conductivity":100,"material_cohesion":100,"material_rigidity":100,"material_toxicity":100,"material_porosity":100,"material_density":100,"material_suspension":100,"material_opacity":100,"material_emission":100,"material_diffusion":100,"material_fracture":100,"material_fluidity":100,"material_buoyancy":100}
# Local fictional gameplay parameters, not real material measurements.
const TABLE={
	"neutral":[20,0,5,20,10,0,0],"heat":[100,0,5,5,0,0,0],"liquid":[20,100,45,25,0,0,0],
	"charge":[30,0,100,5,0,0,0],"biomass":[20,30,15,55,30,0,85],"cold":[0,0,5,5,0,0,0],
	"impulse":[20,0,5,5,0,0,0],"toxic":[20,20,10,15,5,100,0],"grain":[20,5,5,15,40,0,30],
	"air":[20,0,0,0,0,0,0],"force":[20,0,0,40,0,0,0],"fiber":[20,5,5,90,10,0,95],
	"stone":[20,0,5,60,95,0,10],"phase":[20,0,0,0,0,0,0],"dense":[50,0,25,80,45,0,0],
	"noise":[20,0,5,0,0,0,0],"metal":[20,0,95,75,95,0,0],"stable":[20,0,10,85,30,0,0],
	"steam":[80,85,15,5,0,0,0],"toxic_cloud":[20,30,10,5,0,90,0],"smoke":[65,0,5,5,0,15,0],
	"dust":[20,5,5,10,10,0,20],"charged_water":[30,100,95,25,0,0,0],"ice":[0,90,10,60,85,0,0],
	"charged_metal":[40,0,100,75,95,0,0],"bound_water":[20,100,45,65,5,0,0],
	"wet_fiber":[20,90,65,85,10,0,75],"charged_fiber":[35,85,100,80,15,0,65],"frozen_fiber":[0,80,15,35,90,0,20],
	"wet_organic":[20,85,45,55,25,0,70],"charged_organic":[35,80,90,45,25,0,55],"frozen_organic":[0,75,10,40,80,0,20]
}
# Each row consists of a selector for each reactant and a product.
# Selectors can be based on a tag or a physical property, or both.
# Order is deterministic: absorb moisture, then conduct/freeze/heat.
const RULES=[
	{"a":{"kind":"liquid"},"b":{"family":"fiber","min":{"porosity":80}},"out":"wet_fiber"},
	{"a":{"kind":"liquid"},"b":{"family":"biomass","min":{"porosity":80}},"out":"wet_organic"},
	{"a":{"kind":"charge"},"b":{"family":"fiber","min":{"moisture":60,"conductivity":50},"max":{"rigidity":50,"conductivity":99}},"out":"charged_fiber"},
	{"a":{"kind":"charge"},"b":{"family":"biomass","min":{"moisture":60,"conductivity":40},"max":{"rigidity":50,"conductivity":89}},"out":"charged_organic"},
	{"a":{"kind":"cold"},"b":{"family":"fiber","min":{"moisture":60},"max":{"rigidity":60}},"out":"frozen_fiber"},
	{"a":{"kind":"cold"},"b":{"family":"biomass","min":{"moisture":60},"max":{"rigidity":60}},"out":"frozen_organic"},
	{"a":{"kind":"heat"},"b":{"family":"fiber","min":{"rigidity":80,"moisture":60}},"out":"wet_fiber"},
	{"a":{"kind":"heat"},"b":{"family":"biomass","min":{"rigidity":80,"moisture":60}},"out":"wet_organic"}
]
static func family(kind:String)->String:
	return Graph.substrate(kind)
static func known(kind:String)->bool:
	return TABLE.has(kind) or not Graph.decode(kind).is_empty()
static func metric(kind:String,key:String)->float:
	var idx:=KEYS.find(key)
	if idx>=0:
		if TABLE.has(kind):return float(TABLE[kind][idx])
		var parts:=Graph.decode(kind)
		var sum:=0.0;var n:=0
		for k in parts:
			sum+=float(TABLE[k][idx])*int(parts[k]);n+=int(parts[k])
		if n<=0:return -1.0
		var mean:=sum/n
		# Percolation-like wet conductive paths and particle bonding.
		# Smooth bounded interaction terms vanish at pure endpoints.
		var conductive:=0.0;var wet:=0.0;var porous:=0.0
		for k in parts:
			var weight:=float(parts[k])/n
			conductive+=weight*float(TABLE[k][2])/100.0
			wet+=weight*float(TABLE[k][1])/100.0
			porous+=weight*float(TABLE[k][6])/100.0
		if key=="conductivity":
			return clampf(mean+45.0*wet*conductive*(1.0-conductive),0.0,100.0)
		if key=="cohesion":
			return clampf(mean+80.0*wet*porous*(1.0-wet),0.0,100.0)
		return mean
	var derived:=Graph.descriptor(kind)
	return float(derived.get("values",{}).get(key,-1.0))
static func matches(kind:String,selector:Dictionary)->bool:
	if not known(kind) or (selector.has("kind") and kind!=selector.kind) or (selector.has("family") and family(kind)!=selector.family): return false
	for k in selector.get("min",{}):
		var v:=metric(kind,k)
		if v<0.0 or v<float(selector.min[k]): return false
	for k in selector.get("max",{}):
		var v:=metric(kind,k)
		if v<0.0 or v>float(selector.max[k]): return false
	return true
static var property_cache:Dictionary={}
static func properties(materials:Dictionary)->Dictionary:
	var cache_key:=Graph.fingerprint(materials)
	if property_cache.has(cache_key):return property_cache[cache_key].duplicate()
	var result:Dictionary={}; var total:=0
	for key in materials:
		if not known(key): return {}
		total+=int(materials[key])
	if total<=0: return {}
	for i in range(KEYS.size()):
		var sum:=0.0
		for key in materials: sum+=int(materials[key])*metric(key,KEYS[i])
		result["material_"+KEYS[i]]=floori(float(sum)/total)
	result.merge(Graph.metrics(materials))
	if property_cache.size()>=512:property_cache.clear()
	property_cache[cache_key]=result.duplicate()
	return result
# Complementary physical channels, not named output species. Existing
# phase transitions retain priority. These are assembly, not SI chemistry.
const ASSEMBLY=[
 {"a":{"min":{"fluidity":60}},"b":{"min":{"porosity":20,"rigidity":15},"max":{"fluidity":55}}},
 {"a":{"min":{"conductivity":90,"emission":70},"max":{"density":20}},"b":{"min":{"conductivity":20,"cohesion":15},"max":{"emission":69}}},
 {"a":{"min":{"suspension":85,"diffusion":70}},"b":{"min":{"fracture":25},"max":{"rigidity":95,"suspension":65}}},
 {"a":{"min":{"cohesion":60},"max":{"fluidity":50}},"b":{"min":{"fluidity":60},"max":{"cohesion":59}}}
]
static func assemble(sources:Dictionary,count_fn:Callable,transform_fn:Callable)->Array:
	var present:Dictionary={}
	for source in sources.values():
		for k in source:present[k]=true
	var keys:Array=present.keys();keys.sort()
	for rule in ASSEMBLY:
		for a in candidates(rule.a,keys):
			for b in candidates(rule.b,keys):
				if a==b:continue
				var out:=Graph.join(a,b)
				if out=="":continue
				var n:=mini(int(count_fn.call(sources,a)),int(count_fn.call(sources,b)))
				if n<=0:continue
				if sources.values().any(func(m):return m.size()>=32 and not m.has(out)):continue
				transform_fn.call(sources,a,out,n);transform_fn.call(sources,b,out,n)
				return [{"a":a,"b":b,"product":out,"pairs":n}]
	return []
static func candidates(selector:Dictionary,keys:Array)->Array:
	if selector.has("kind"):
		var kind:String=selector.kind
		return [kind] if matches(kind,selector) else []
	return keys.filter(func(k):return matches(k,selector))
static func convert(sources:Dictionary,count_fn:Callable,transform_fn:Callable,limit:int=0,declared:Variant=null)->Array:
	var events:Array=[]
	var keys:Array=TABLE.keys();keys.sort()
	var rules:Array=RULES if declared==null else declared
	for rule in rules:
		if not TABLE.has(rule.out):continue
		var aa:=candidates(rule.a,keys)
		var bb:=candidates(rule.b,keys)
		for a in aa:
			if int(count_fn.call(sources,a))<=0:continue
			for b in bb:
				if a==b or (b==rule.out and not rule.get("retain_product",false)):continue
				var n:=mini(int(count_fn.call(sources,a)),int(count_fn.call(sources,b)))
				if n<=0:continue
				transform_fn.call(sources,a,rule.out,n);transform_fn.call(sources,b,rule.out,n)
				events.append({"a":a,"b":b,"product":rule.out,"pairs":n})
				if limit>0 and events.size()>=limit:return events
	return events
