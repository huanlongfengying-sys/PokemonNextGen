extends RefCounted
## Immutable control field for Kanto v1. Samples use the same world position
## on both sides of a regional border. No saved second terrain owner.
const Layout=preload("res://runtime/ecology/ecology_world_layout.gd")
const VERSION="kanto_planned_geography_v1"
const COAST_REVISION="kanto_island_straits_v2"
# Signed elevation in native height units, sea below zero.
const LEVELS=[
 [70,66,32,32,72,64,16,16,10],
 [66,58,26,26,64,54,12,12,22],
 [58,48,25,28,42,31,12,8,45],
 [48,42,24,24,20,12,12,12,26],
 [30,26,22,22,18,10,10,10,20],
 [22,22,12,12,12,8,8,8,13],
 [18,18,10,10,10,6,6,12,10],
 [12,12,10,8,8,4,4,6,8],
 [5,-20,8,6,6,6,6,8,6],
 [12,12,4,4,-24,4,4,-26,-32]]
# Ordered drainage control points [world x, world y, bed elevation].
# Western and northern branches meet their respective coast/estuary.
const RIVERS=[
 [[1,0,56],[1,1,48],[1,2,40],[1,3,24],[1,4,16],[1,5,8],[1,6,8],[1,7,0],[1,8,-8]],
 [[5,0,48],[5,1,32],[6,1,16],[6,2,8],[7,2,8],[7,3,8],[7,4,8],[7,5,0],[7,6,0],[7,7,0],[7,8,0],[7,9,-8]],
 [[8,1,24],[8,2,16],[7,2,8]],
 [[2,2,32],[2,3,24],[1,3,24]]
]
static func enabled(id:String)->bool:
 return id!="3,3" and Layout.BOUNDS.has_point(Layout.point(id))
static func node(p:Vector2i)->float:
 if Layout.BOUNDS.has_point(p):return LEVELS[p.y][p.x]
 # Western connection to Johto and northern highlands, sea to south/east.
 if p.y<0:return 52.0 if p.x<5 else 22.0
 if p.x<0 and p.y<7:return 28.0
 return -30.0
static func signed_height(q:Vector2,detail:float,revised:bool=false)->float:
 var p:=Vector2i(q.floor());var t:=q-Vector2(p)
 var h:=lerpf(lerpf(node(p),node(p+Vector2i.RIGHT),t.x),lerpf(node(p+Vector2i.DOWN),node(p+Vector2i.ONE),t.x),t.y)
 # Small-scale detail bounded by the surrounding macro relief.
 h+=detail*lerpf(4.0,15.0,smoothstep(16.0,56.0,h))
 if revised:
  # The volcanic cone occupies one part of the island, not the town.
  h+=45.0*(1.0-smoothstep(0.09,0.40,q.distance_to(Vector2(0.0,9.14))))
  # Separate the southern islands from the mainland and each other.
  # Continuous straits are submerged at the shared region boundary,
  # with sloping shores rather than clipped rectangular island edges.
  var east:=1.0-smoothstep(4.1,4.7,q.x)
  var channel:=east*(1.0-smoothstep(0.065,0.23,absf(q.y-8.5)))
  var strait:=smoothstep(8.42,8.66,q.y)*(1.0-smoothstep(0.065,0.22,absf(q.x-1.5)))
  h=minf(h,lerpf(h,-16.0,maxf(channel,strait)))
 return h
static func segments(id:String,water:bool)->Array:
 var center:=Vector2(Layout.point(id));var out:Array=[]
 if water:
  for chain in RIVERS:
   for i in range(1,chain.size()):
    var a:=Vector2(chain[i-1][0],chain[i-1][1]);var b:=Vector2(chain[i][0],chain[i][1])
    if center.distance_to(Geometry2D.get_closest_point_to_segment(center,a,b))>1.0:continue
    out.append([a,b,float(chain[i-1][2]),float(chain[i][2])])
 else:
  for n in Layout.ROUTES:
   if int(n) in [19,20,21]:continue
   var chain:Array=Layout.ROUTES[n]
   for i in range(1,chain.size()):
    var a:=Vector2(Layout.point(chain[i-1]));var b:=Vector2(Layout.point(chain[i]))
    if center.distance_to(Geometry2D.get_closest_point_to_segment(center,a,b))>1.0:continue
    out.append([a,b,clampf(node(Vector2i(a)),0.0,32.0),clampf(node(Vector2i(b)),0.0,32.0)])
 return out
static func sample(q:Vector2,detail:float,rivers:Array,roads:Array,revised:bool=false)->Vector3:
 var h:=signed_height(q,detail,revised)
 var sea:=h<0.0
 var river:=false
 var road:=false
 for s in roads:
  var nearest:=Geometry2D.get_closest_point_to_segment(q,s[0],s[1])
  var distance:=q.distance_to(nearest)
  if distance>0.095:continue
  var fraction:float=nearest.distance_to(s[0])/s[0].distance_to(s[1])
  if not sea:
   h=lerpf(lerpf(s[2],s[3],fraction),h,smoothstep(0.018,0.095,distance))
   road=road or distance<=0.018
 for s in rivers:
  var nearest:=Geometry2D.get_closest_point_to_segment(q,s[0],s[1])
  var distance:=q.distance_to(nearest)
  if distance>0.095:continue
  var fraction:float=nearest.distance_to(s[0])/s[0].distance_to(s[1])
  var bed:=maxf(0.0,lerpf(s[2],s[3],fraction))
  # A discrete exposed stratum in steep upstream reaches creates a real
  # native waterfall; retain continuous shared region boundaries.
  if s[2]-s[3]>=16.0:bed=maxf(0.0,s[2] if fraction<0.35 else s[3])
  # Lower the native height field, rather than spawning a surface overlay.
  # Smooth banks leave the existing steep-waterfall rule in charge.
  h=minf(h,lerpf(bed,h,smoothstep(0.035,0.095,distance)))
  river=river or distance<=0.035
 return Vector3(clampf(h,0.0,80.0),1.0 if sea else 0.0,2.0 if river else 1.0 if road and not sea else 0.0)
static func border_fraction(id:String,d:Vector2i)->float:
 var p:=Vector2(Layout.point(id));var peer:=p+Vector2(d)
 if not enabled(id) or not enabled(Layout.region_id(Vector2i(peer))):return -1.0
 for chain in RIVERS:
  for i in range(1,chain.size()):
   var a:=Vector2(chain[i-1][0],chain[i-1][1]);var b:=Vector2(chain[i][0],chain[i][1])
   if (a==p and b==peer) or (a==peer and b==p):return 0.5
 return -1.0
static func downstream(id:String,d:Vector2i)->bool:
 var p:=Vector2(Layout.point(id));var peer:=p+Vector2(d)
 for chain in RIVERS:
  for i in range(1,chain.size()):
   if Vector2(chain[i-1][0],chain[i-1][1])==p and Vector2(chain[i][0],chain[i][1])==peer:return true
 return false
