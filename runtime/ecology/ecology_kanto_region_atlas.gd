extends RefCounted
## One deterministic Kanto-scale geographic atlas, no town/route restoration.
## Local maps use the existing formal ecology model; no terrain-only resource owner.
const Layout=preload("res://runtime/ecology/ecology_world_layout.gd")
const PlanGeo=preload("res://runtime/ecology/ecology_kanto_geography.gd")
const WIDTH:=8
const HEIGHT:=6
const ANCHOR:="3,3"
const ANCHOR_ORIGIN:=Vector2(3,3)
const SEED:=20261203
const GEOGRAPHY="world_geography_v3"
const SEA_LEVEL:=0.43
const UID_BLOCK:=1000000
const LOCAL_WIDTH:=192
const LOCAL_HEIGHT:=144
# Preserve the original 48 namespaces verbatim. The coordinate-addressed
# extension uses an independent exact-JSON integer band, not discovery order.
const EXT_BASE:=4503599627370496
const EXT_BLOCK:=100000
const EXT_RADIUS:=100000
const EXT_SIDE:=200001
const BIOMES={
 "coast":{"name":"海岸海域","trees":13,"flowers":22,"grass":22,"rocks":12,"ponds":30,"water_size":0.75,"population":44},
 "forest":{"name":"温带林地","trees":36,"flowers":42,"grass":16,"rocks":6,"ponds":72,"water_size":1.0,"population":64},
 "grassland":{"name":"开阔草原","trees":13,"flowers":55,"grass":82,"rocks":4,"ponds":36,"water_size":0.75,"population":48},
 "wetland":{"name":"湿地水泽","trees":22,"flowers":32,"grass":24,"rocks":3,"ponds":95,"water_size":1.55,"population":56},
 "highland":{"name":"丘陵山地","trees":16,"flowers":22,"grass":18,"rocks":36,"ponds":48,"water_size":0.85,"population":36},
 "lowland":{"name":"低地疏林","trees":24,"flowers":38,"grass":32,"rocks":10,"ponds":58,"water_size":1.05,"population":48}
}
const EXTRA_BIOMES={
 "rainforest":{"name":"热带雨林","trees":105,"flowers":45,"grass":22,"rocks":5,"ponds":85,"water_size":1.3,"population":72},
 "savanna":{"name":"稀树草原","trees":9,"flowers":28,"grass":105,"rocks":6,"ponds":24,"water_size":0.7,"population":48},
 "desert":{"name":"荒漠","trees":2,"flowers":5,"grass":8,"rocks":12,"ponds":8,"water_size":0.5,"population":24},
 "taiga":{"name":"寒带森林","trees":55,"flowers":12,"grass":30,"rocks":10,"ponds":45,"water_size":0.85,"population":48},
 "tundra":{"name":"苔原","trees":0,"flowers":8,"grass":26,"rocks":12,"ponds":35,"water_size":0.75,"population":28},
 "snow":{"name":"冰雪原","trees":0,"flowers":0,"grass":5,"rocks":14,"ponds":20,"water_size":0.65,"population":18},
 "ocean":{"name":"远洋","trees":0,"flowers":0,"grass":0,"rocks":0,"ponds":0,"water_size":0.0,"population":64},
 "volcanic":{"name":"火山地带","trees":5,"flowers":8,"grass":12,"rocks":42,"ponds":25,"water_size":0.65,"population":30}
}
static func key(p:Vector2i)->String:return "%d,%d"%[p.x,p.y]
static func point(id:String)->Vector2i:return Vector2i(int(id.get_slice(",",0)),int(id.get_slice(",",1)))
static func valid_id(id:Variant)->bool:
 if not id is String or id.count(",")!=1:return false
 if not id.get_slice(",",0).is_valid_int() or not id.get_slice(",",1).is_valid_int():return false
 if absi(int(id.get_slice(",",0)))>EXT_RADIUS or absi(int(id.get_slice(",",1)))>EXT_RADIUS:return false
 var q:=point(id)
 return key(q)==id
static func legacy_id(id:String)->bool:
 if not valid_id(id):return false
 var q:=point(id)
 return q.x>=0 and q.y>=0 and q.x<WIDTH and q.y<HEIGHT
static func coordinate_slot(id:String)->int:
 var q:=point(id)
 return (q.y+EXT_RADIUS)*EXT_SIDE+q.x+EXT_RADIUS
static func initial_uid(id:String)->int:
 return ordinal(id)*UID_BLOCK+1 if legacy_id(id) else EXT_BASE+coordinate_slot(id)*EXT_BLOCK+1
static func ordinal(id:String)->int:
 var q:=point(id)
 return 0 if id==ANCHOR else 1+q.y*WIDTH+q.x
static func noise(seed_value:int,frequency:float)->FastNoiseLite:
 var n:=FastNoiseLite.new();n.seed=seed_value;n.frequency=frequency;n.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH;n.fractal_octaves=3
 return n
static func legacy_tile(id:String,seed_value:int=SEED)->Dictionary:
 if not valid_id(id):return {}
 var q:=point(id)
 var e:=noise(seed_value,0.19);var rain:=noise(seed_value+703,0.23)
 # The old atlas is frozen; outside it use bounded world-coordinate
 # climate noise. Same seed + coordinate independent of traversal order.
 var latitude:=clampf(float(q.y)/float(HEIGHT-1),0.0,1.0)
 var elevation:=clampf(0.30+0.46*(1.0-latitude)+0.35*e.get_noise_2d(q.x,q.y),0.05,0.95)
 var moisture:=clampf(0.46+0.27*rain.get_noise_2d(q.x,q.y)+0.16*latitude-0.11*elevation,0.17,0.90)
 if not legacy_id(id):
  var blend:=clampf(float(maxi(maxi(-q.x,q.x-WIDTH+1),maxi(-q.y,q.y-HEIGHT+1)))/12.0,0.0,1.0)
  var broad:=noise(seed_value+1763,0.025)
  elevation=lerpf(elevation,clampf(0.50+0.65*e.get_noise_2d(q.x,q.y)+0.18*broad.get_noise_2d(q.x,q.y),0.05,0.95),blend)
  moisture=lerpf(moisture,clampf(0.48+0.55*rain.get_noise_2d(q.x,q.y)-0.13*elevation,0.17,0.90),blend)
 var biome:="highland" if elevation>=0.62 else "wetland" if moisture>=0.53 and elevation<0.48 else "forest" if moisture>=0.43 else "grassland" if moisture<=0.415 else "lowland"
 if (legacy_id(id) and q.y==HEIGHT-1 and q.x>=4) or (not legacy_id(id) and elevation<0.24):biome="coast"
 if id==ANCHOR:biome="forest"
 var out:Dictionary=BIOMES[biome].duplicate()
 var local_seed:int=seed_value+ordinal(id)*7919 if legacy_id(id) else posmod(seed_value+q.x*1619+q.y*31337+coordinate_slot(id)*7919,2147483647)
 out.merge({"id":id,"biome":biome,"seed":local_seed,"elevation":snappedf(elevation,0.001),"moisture":snappedf(moisture,0.001),"temperature":snappedf(23.0-8.0*elevation+3.0*latitude,0.1),"rain":clampi(roundi(24+moisture*52),20,75),"fertility":clampi(roundi(38+moisture*48-elevation*12),30,83)})
 return out
## Shared world-coordinate climate, continent and relief fields. Instantiate
## once per generation pass (thread-local); no mutable global noise cache.
static func fields(seed_value:int=SEED)->Array:
 return [noise(seed_value+831,0.085),noise(seed_value+1483,0.23),noise(seed_value+2271,0.065),noise(seed_value+3569,0.11),noise(seed_value+4093,0.19)]
static func continent(p:Vector2,f:Array)->float:
 return continent_samples(p,float(f[0].get_noise_2dv(p)),float(f[1].get_noise_2dv(p)))
static func continent_samples(p:Vector2,low:float,broad:float)->float:
 var land:=0.5+0.75*low+0.12*broad
 # Keep the original starting region on the same continent, not an
 # artificial ocean surrounding the legacy map.
 return clampf(maxf(land,0.65-p.distance_to(ANCHOR_ORIGIN)*0.07),0.0,1.0)
static func relief(p:Vector2,f:Array)->float:
 return relief_sample(float(f[1].get_noise_2dv(p)))
static func relief_sample(broad:float)->float:
 return clampf(0.48+0.88*broad,0.0,1.0)
static func world_point(id:String,p:Vector2i,size:Vector2i)->Vector2:
 return Vector2(point(id))+Vector2(float(p.x)/maxi(1,size.x-1)-0.5,float(p.y)/maxi(1,size.y-1)-0.5)
static func tile(id:String,seed_value:int=SEED,modern:bool=true,planned:bool=false,revised:bool=false)->Dictionary:
 var old:=legacy_tile(id,seed_value)
 if old.is_empty() or not modern or id==ANCHOR:return old
 var f:=fields(seed_value);var q:=Vector2(point(id))
 var land:=continent(q,f);var hills:=relief(q,f)
 var elevation:=clampf((land-SEA_LEVEL)/0.57,0.0,1.0)
 var heat:=clampf(0.5+0.48*sin(q.y*0.095)+0.32*float(f[2].get_noise_2dv(q)),0.0,1.0)
 var temperature:=lerpf(-18.0,34.0,heat)-elevation*7.0
 var rain_shadow:=maxf(0.0,continent(q-Vector2(2,0),f)-land)*0.65
 var moisture:=clampf(0.52+0.72*float(f[3].get_noise_2dv(q))+0.14*(1.0-elevation)-rain_shadow,0.04,0.98)
 var marine:=0
 for y in range(5):
  for x in range(5):
   if continent(q+Vector2(x/4.0-0.5,y/4.0-0.5),f)<SEA_LEVEL:marine+=1
 var geothermal:=clampf(0.5+float(f[4].get_noise_2dv(q)),0.0,1.0)
 var biome:="lowland"
 if marine>=23:biome="ocean"
 elif marine>0:biome="coast"
 elif geothermal>0.79 and hills>0.65:biome="volcanic"
 elif temperature< -7:biome="snow"
 elif temperature<3:biome="tundra"
 elif temperature<12 and moisture>=0.42:biome="taiga"
 elif moisture<0.25:biome="desert"
 elif temperature>=22 and moisture>=0.68:biome="rainforest"
 elif temperature>=20 and moisture<0.48:biome="savanna"
 elif moisture>0.72 and hills<0.48:biome="wetland"
 elif hills>0.76:biome="highland"
 elif moisture>=0.5:biome="forest"
 elif moisture<0.47:biome="grassland"
 var out:Dictionary=EXTRA_BIOMES.get(biome,BIOMES.get(biome,BIOMES.lowland)).duplicate()
 out.merge({"id":id,"biome":biome,"seed":old.seed,"geography":true,"elevation":elevation,"relief":hills,"moisture":moisture,"temperature":temperature,"marine_fraction":marine/25.0,"geothermal":geothermal,"rain":roundi(8+moisture*75),"rain_chance":clampf(moisture*0.92,0.04,0.93),"fertility":clampi(roundi(18+moisture*72-elevation*16),8,90)},true)
 if planned and PlanGeo.enabled(id):
  var loc:=Layout.location(point(id));var chosen:String=loc.planned_biome
  var climate:Dictionary=EXTRA_BIOMES.get(chosen,BIOMES.get(chosen,BIOMES.lowland)).duplicate()
  var h:=PlanGeo.node(point(id))
  var actual_marine:=0;var detail:=noise(SEED+9923,2.6)
  for y in range(5):
   for x in range(5):
    var p:=Vector2(point(id))+Vector2(x/4.0-0.5,y/4.0-0.5)
    if PlanGeo.signed_height(p,detail.get_noise_2dv(p),revised)<0.0:actual_marine+=1
  var wet:float={"wetland":0.82,"forest":0.71,"highland":0.50,"grassland":0.44,"lowland":0.56,"coast":0.65,"volcanic":0.35,"ocean":0.95}.get(chosen,0.55)
  climate.merge(out,true);climate.merge(EXTRA_BIOMES.get(chosen,BIOMES.get(chosen,BIOMES.lowland)),true)
  climate.merge({"biome":chosen,"marine_fraction":actual_marine/25.0,"elevation":clampf(h/80.0,0.0,1.0),"moisture":wet,"temperature":23.0-h*0.17,"rain":roundi(8+wet*75),"rain_chance":wet*0.92,"fertility":clampi(roundi(30+wet*60-maxf(0.0,h)*0.35),8,90),PlanGeo.VERSION:true,PlanGeo.COAST_REVISION:revised},true)
  return climate
 return out
static func planned_location(id:String)->Dictionary:
 return Layout.location(point(id)) if valid_id(id) else {}
static func neighbor(id:String,delta:Vector2i)->String:
 if not valid_id(id) or absi(delta.x)+absi(delta.y)!=1:return ""
 var n:=key(point(id)+delta)
 return n if valid_id(n) else ""
# Each birth allocator owns disjoint blocks even after immigrants with
# higher UIDs arrive. The UID is never renamed when crossing a boundary.
const BLOCK_STRIDE:=WIDTH*HEIGHT+1
static func uid_origin(uid:String)->String:
 if not uid.begins_with("wild:caterpie:") or not uid.get_slice(":",2).is_valid_int():return ""
 var n:=int(uid.get_slice(":",2))
 if n<1 or n>=9007199254740992 or uid!="wild:caterpie:%06d"%n:return ""
 if n>=EXT_BASE:
  var offset:=n-EXT_BASE
  var slot:int=offset/EXT_BLOCK
  if offset%EXT_BLOCK==0 or slot>=EXT_SIDE*EXT_SIDE:return ""
  var id:=key(Vector2i(slot%EXT_SIDE-EXT_RADIUS,int(slot/EXT_SIDE)-EXT_RADIUS))
  return id if not legacy_id(id) else ""
 if n%UID_BLOCK==0:return ""
 var slot:=posmod(int(n/UID_BLOCK),BLOCK_STRIDE)
 if slot==0:return ANCHOR
 var q:=Vector2i((slot-1)%WIDTH,int((slot-1)/WIDTH))
 var id:=key(q)
 return id if legacy_id(id) and id!=ANCHOR else ""
static func next_after(id:String,prior:int,largest:int)->int:
 # Foreign extension IDs cannot consume or move the destination's birth
 # namespace. Local counters are checked independently of immigrants.
 if not legacy_id(id) or largest>=EXT_BASE:return prior
 if prior>largest:return prior
 var block:=int(largest/UID_BLOCK)+1
 block+=posmod(ordinal(id)-block,BLOCK_STRIDE)
 return block*UID_BLOCK+1
static func owns_counter(id:String,n:int)->bool:
 return uid_origin("wild:caterpie:%06d"%n)==id
static func birth_available(id:String,n:int)->bool:
 return owns_counter(id,n) and owns_counter(id,n+1)
static func valid_namespace(id:String,s:Dictionary)->bool:
 if not valid_id(id) or not s.get("animals") is Dictionary:return false
 var next:Variant=s.get("next_uid",0)
 if not (next is int or next is float) or float(next)!=floor(float(next)) or next<1 or next>=9007199254740992:return false
 if not owns_counter(id,int(next)):return false
 var identities:Dictionary=s.animals.duplicate()
 if not s.get("population_retired",{}) is Dictionary:return false
 for uid in s.get("population_retired",{}):
  if identities.has(uid):return false
  identities[uid]=true
 for uid in identities:
  if not uid is String or uid_origin(uid)=="":return false
  if uid_origin(uid)==id and int(uid.get_slice(":",2))>=int(next):return false
 return true

static func dimensions(id:String)->Vector2i:
 return Vector2i(384,288) if id==ANCHOR else Vector2i(LOCAL_WIDTH,LOCAL_HEIGHT)
static func boundary_entry(w,delta:Vector2i,along:float,span:int=12)->Vector2i:
 if absi(delta.x)+absi(delta.y)!=1:return Vector2i(-1,-1)
 var extent:int=w.map_height if delta.x!=0 else w.map_width
 var base:=clampi(roundi(clampf(along,0.0,1.0)*float(extent-1)),0,extent-1)
 for radius in range(span+1):
  for sign in ([1] if radius==0 else [-1,1]):
   var v:int=base+radius*int(sign)
   if v<0 or v>=extent:continue
   var q:=Vector2i(0 if delta.x>0 else w.map_width-1,v) if delta.x!=0 else Vector2i(v,0 if delta.y>0 else w.map_height-1)
   if w.walkable(q) and w.walkable(q+delta) and w.SpatialMotion.player_clear(w,q,q+delta):return q
 return Vector2i(-1,-1)
