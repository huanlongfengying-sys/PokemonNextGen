extends RefCounted
## Pure recursive descriptors, derived from the existing paid material ledger.
## No new mass, energy, or mutable material owner.
const KEYS=["density","suspension","opacity","emission","diffusion","fracture","fluidity","buoyancy"]
const BASIS={
 "neutral":["VFX_FLASH",20,0,10,15,10,0,0,0],
 "heat":["FIRE",5,55,15,95,80,0,0,80],
 "liquid":["WATER",65,0,20,5,35,0,100,0],
 "charge":["ELECTRIC",0,0,5,100,80,0,0,0],
 "biomass":["GRASS",50,0,80,0,5,40,0,0],
 "cold":["ICE",5,0,10,20,60,0,0,0],
 "impulse":["FIGHTING",0,0,5,20,65,0,0,0],
 "toxic":["POISON",35,35,65,8,50,0,70,20],
 "grain":["GROUND",75,20,80,0,35,60,10,0],
 "air":["FLYING",0,100,0,0,100,0,0,40],
 "force":["PSYCHIC",0,0,10,70,40,0,0,0],
 "fiber":["BUG",25,0,70,0,5,30,0,0],
 "stone":["ROCK",90,0,95,0,0,90,0,0],
 "phase":["GHOST",0,70,35,45,60,0,0,40],
 "dense":["DRAGON",55,0,50,70,30,30,0,0],
 "noise":["DARK",0,0,15,20,75,0,0,0],
 "metal":["STEEL",100,0,100,10,0,45,0,0],
 "stable":["FAIRY",15,0,20,65,15,0,0,0],
 "@vapor":["VFX_STEAM",8,100,52,0,90,0,0,85],
 "@soot":["VFX_SMOKE",15,100,88,0,85,0,0,65],
 "@aerosol":["POISON",10,100,70,0,85,0,0,45],
 "@dust":["GROUND",28,100,76,0,75,35,0,10]
}
# Existing reaction products are declarative graph nodes, not renderer
# branches. Coefficients are fictional gameplay units, not SI values.
const NODES={
 "steam":{"inputs":{"liquid":1,"heat":1},"appearance":"@vapor"},
 "smoke":{"inputs":{"biomass":1,"heat":1},"appearance":"@soot"},
 "toxic_cloud":{"inputs":{"air":1,"toxic":1},"appearance":"@aerosol"},
 "dust":{"inputs":{"air":1,"grain":1},"appearance":"@dust"},
 "charged_water":{"inputs":{"liquid":2,"charge":3}},
 "ice":{"inputs":{"liquid":1,"cold":3},"set":{"density":80,"fluidity":0,"fracture":90,"diffusion":5}},
 "charged_metal":{"inputs":{"metal":2,"charge":3}},
 "bound_water":{"inputs":{"liquid":3,"force":1},"set":{"diffusion":8,"fluidity":55}},
 "wet_fiber":{"substrate":"fiber","inputs":{"fiber":3,"liquid":1}},
 "charged_fiber":{"substrate":"wet_fiber","inputs":{"wet_fiber":2,"charge":3}},
 "frozen_fiber":{"substrate":"wet_fiber","inputs":{"wet_fiber":2,"ice":3}},
 "wet_organic":{"substrate":"biomass","inputs":{"biomass":3,"liquid":1}},
 "charged_organic":{"substrate":"wet_organic","inputs":{"wet_organic":2,"charge":3}},
 "frozen_organic":{"substrate":"wet_organic","inputs":{"wet_organic":2,"ice":3}}
}
static var cache:Dictionary={}
static var mix_cache:Dictionary={}
static var layer_cache:Dictionary={}
static func fingerprint(materials:Dictionary)->String:
 var keys:Array=materials.keys();keys.sort()
 var out:PackedStringArray=[]
 for k in keys:out.append(str(k)+":"+str(int(materials[k])))
 return ",".join(out)
static func primitive(kind:String,basis:Dictionary)->Dictionary:
 if not basis.has(kind):return {}
 var row:Array=basis[kind]
 if row.size()!=KEYS.size()+1:return {}
 var values:Dictionary={}
 for i in range(KEYS.size()):values[KEYS[i]]=int(row[i+1])
 return {"values":values,"channels":{str(row[0]):100.0}}
static func combine(parts:Dictionary,ds:Dictionary)->Dictionary:
 var values:Dictionary={};var channels:Dictionary={};var all:=0.0
 var keys:Array=parts.keys();keys.sort()
 for k in keys:
  var amount:float=float(parts[k])
  if not is_finite(amount) or amount<=0 or not ds.has(k):return {}
  var d:Dictionary=ds[k];all+=amount
  for key in KEYS:values[key]=float(values.get(key,0.0))+amount*float(d.values[key])
  for art in d.channels:channels[art]=float(channels.get(art,0.0))+amount*float(d.channels[art])
 if all<=0:return {}
 for key in values:values[key]=float(values[key])/all
 for art in channels:channels[art]=float(channels[art])/all
 return {"values":values,"channels":channels}
static func resolve(kind:String,basis:Dictionary,nodes:Dictionary,memo:Dictionary,visiting:Dictionary={},depth:int=0)->Dictionary:
 if depth>=32 or visiting.has(kind):return {}
 if memo.has(kind):return memo[kind]
 if basis.has(kind):
  var leaf:=primitive(kind,basis)
  if not leaf.is_empty():memo[kind]=leaf
  return leaf
 if not nodes.has(kind):return {}
 visiting[kind]=true
 var node:Dictionary=nodes[kind];var parts:Dictionary=node.get("inputs",{});var ds:Dictionary={}
 for k in parts:
  var d:=resolve(k,basis,nodes,memo,visiting,depth+1)
  if d.is_empty():visiting.erase(kind);return {}
  ds[k]=d
 var result:=combine(parts,ds)
 if result.is_empty():visiting.erase(kind);return {}
 if node.has("appearance"):
  var appearance:=resolve(str(node.appearance),basis,nodes,memo,visiting,depth+1)
  if appearance.is_empty():visiting.erase(kind);return {}
  result=appearance.duplicate(true)
 for k in node.get("set",{}):
  if k not in KEYS:visiting.erase(kind);return {}
  result.values[k]=clampf(float(node.set[k]),0.0,100.0)
 visiting.erase(kind);memo[kind]=result
 return result
static func substrate(kind:String,nodes:Dictionary=NODES)->String:
 var seen:Dictionary={}
 while nodes.has(kind) and nodes[kind].has("substrate"):
  if seen.has(kind) or seen.size()>=32:return ""
  seen[kind]=true;kind=str(nodes[kind].substrate)
 return kind
# Self-contained canonical composition; no generated material registry.
const MAX_PARTS:=12
const MAX_RATIO:=4096
static func gcd(a:int,b:int)->int:
 while b!=0:
  var c:=a%b;a=b;b=c
 return absi(a)
static func encode(parts:Dictionary)->String:
 if parts.size()<2 or parts.size()>MAX_PARTS:return ""
 var keys:Array=parts.keys();keys.sort()
 var divisor:=0;var total:=0
 for k in keys:
  if not (BASIS.has(k) and not str(k).begins_with("@") or NODES.has(k)) or int(parts[k])<=0:return ""
  divisor=gcd(divisor,int(parts[k]));total+=int(parts[k])
 if divisor<=0 or total/divisor>MAX_RATIO:return ""
 var tokens:PackedStringArray=[]
 for k in keys:tokens.append(str(k)+"="+str(int(parts[k])/divisor))
 return "~"+"+".join(tokens)
static func decode(kind:String)->Dictionary:
 if not kind.begins_with("~") or kind.length()>512:return {}
 var tokens:=kind.substr(1).split("+")
 if tokens.size()<2 or tokens.size()>MAX_PARTS:return {}
 var parts:Dictionary={}
 for token in tokens:
  var pair:=token.split("=")
  if pair.size()!=2 or not pair[1].is_valid_int() or pair[0] in parts:return {}
  var n:=int(pair[1])
  if n<=0 or n>MAX_RATIO:return {}
  parts[pair[0]]=n
 return parts if encode(parts)==kind else {}
static func constituents(kind:String)->Dictionary:
 if kind.begins_with("~"):return decode(kind)
 return {kind:1} if (BASIS.has(kind) and not kind.begins_with("@")) or NODES.has(kind) else {}
static func join(a:String,b:String)->String:
 var x:=constituents(a);var y:=constituents(b)
 if x.is_empty() or y.is_empty() or a==b:return ""
 var sx:=0;var sy:=0
 for v in x.values():sx+=int(v)
 for v in y.values():sy+=int(v)
 var parts:Dictionary={}
 for k in x:parts[k]=int(x[k])*sy
 for k in y:parts[k]=int(parts.get(k,0))+int(y[k])*sx
 var product:=encode(parts)
 return product if product!=a and product!=b else ""
static func descriptor(kind:String)->Dictionary:
 if not kind.begins_with("~"):return resolve(kind,BASIS,NODES,cache)
 if cache.has(kind):return cache[kind]
 var parts:=decode(kind)
 if parts.is_empty():return {}
 var ds:Dictionary={}
 for k in parts:ds[k]=descriptor(k)
 var result:=combine(parts,ds)
 # Particle suspension and liquid continuity have nonlinear interactions.
 # Keep actual constituent shares and density; modify derived properties only.
 var values:Dictionary=result.values
 var fluid:=float(values.fluidity)/100.0
 var solid:=float(values.fracture)/100.0
 var opacity:=float(values.opacity)/100.0
 values.fluidity=clampf(float(values.fluidity)*(1.0-0.55*solid),0.0,100.0)
 values.opacity=clampf(100.0*(opacity+0.65*opacity*(1.0-opacity)*solid),0.0,100.0)
 if cache.size()>=512:cache.clear()
 cache[kind]=result
 return result
static func mixture(materials:Dictionary)->Dictionary:
 var key:=fingerprint(materials)
 if mix_cache.has(key):return mix_cache[key]
 var ds:Dictionary={}
 for k in materials:
  var d:=descriptor(k)
  if d.is_empty():return {}
  ds[k]=d
 var result:=combine(materials,ds)
 if mix_cache.size()>=256:mix_cache.clear()
 mix_cache[key]=result
 return result
static func metrics(materials:Dictionary)->Dictionary:
 var d:=mixture(materials);var out:Dictionary={}
 if d.is_empty():return out
 for key in KEYS:out["material_"+key]=clampi(floori(float(d.values[key])+0.00001),0,100)
 return out
static func layers(materials:Dictionary,shape:String)->Array:
 var key:=fingerprint(materials)+(":"+"line" if shape=="line" else ":other")
 if layer_cache.has(key):return layer_cache[key]
 var grouped:Dictionary={}
 var keys:Array=materials.keys();keys.sort()
 for k in keys:
  var d:=descriptor(k)
  if d.is_empty():return []
  for art in d.channels:
   var n:float=float(materials[k])*float(d.channels[art])/100.0
   var a:String="VFX_FLAME" if art=="FIRE" and shape!="line" else art
   if not grouped.has(a):grouped[a]={"art":a,"units":0.0,"values":{}}
   var row:Dictionary=grouped[a];row.units+=n
   for prop in KEYS:row.values[prop]=float(row.values.get(prop,0.0))+n*float(d.values[prop])
 var rows:Array=grouped.values();var total:=0.0
 for row in rows:total+=float(row.units)
 for row in rows:
  for prop in KEYS:row.values[prop]=float(row.values[prop])/float(row.units)
  row.share=float(row.units)/maxf(total,0.0001)
 rows.sort_custom(func(a,b):return a.units>b.units if not is_equal_approx(a.units,b.units) else a.art<b.art)
 if layer_cache.size()>=256:layer_cache.clear()
 layer_cache[key]=rows
 return rows
