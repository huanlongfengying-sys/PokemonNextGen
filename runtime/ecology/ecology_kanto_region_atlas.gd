extends RefCounted
## One deterministic Kanto-scale geographic atlas, no town/route restoration.
## Local maps use the existing formal ecology model; no terrain-only resource owner.
const WIDTH:=8
const HEIGHT:=6
const ANCHOR:="3,3"
const SEED:=20261203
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
static func tile(id:String,seed_value:int=SEED)->Dictionary:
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
