extends RefCounted
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const P=preload("res://runtime/ecology/ecology_kanto_parcels.gd")
const VERSION="kanto_urban_v1"
const Style=preload("res://runtime/ecology/ecology_kanto_style.gd")
const OWNER="trainer:public_works"
# All facilities are ordinary native structures. This is a blueprint table,
# not another simulation or a second inventory.
const TYPES={
 "住宅":{"wall":"wood","floor":"wood","roof":"wood","items":["BED","TABLE","CHAIR","CHEST"]},
 "商业":{"wall":"brick","floor":"stone","roof":"brick","items":["TABLE","SHELF","CABINET","CHAIR"]},
 "医疗":{"wall":"brick","floor":"stone","roof":"steel","items":["HEAL_MACHINE","PC","BED","CHAIR"],"power":true},
 "道馆":{"wall":"stone","floor":"stone","roof":"steel","items":["NOTICE_BOARD","CHAIR","TRAINING_TARGET","TRAINING_TARGET"]},
 "研究所":{"wall":"brick","floor":"stone","roof":"steel","items":["PC","INCUBATOR","ELECTRONICS","CHAIR"],"power":true},
 "工业":{"wall":"steel","floor":"stone","roof":"steel","items":["ANVIL","BENCH","CHEST","SMELTER"]},
 "矿业":{"wall":"stone","floor":"stone","roof":"stone","items":["ANVIL","CHEST","BENCH"]},
 "补给":{"wall":"wood","floor":"wood","roof":"wood","items":["CHEST","SHELF","TABLE"]},
 "训练":{"wall":"stone","floor":"stone","roof":"wood","items":["NOTICE_BOARD","BED","BENCH"]},
 "联盟":{"wall":"stone","floor":"stone","roof":"steel","items":["NOTICE_BOARD","PC","HEAL_MACHINE","TRAINING_TARGET"],"power":true},
 "交通":{"wall":"brick","floor":"stone","roof":"steel","items":["NOTICE_BOARD","CHAIR","TABLE"]},
 "港口":{"wall":"wood","floor":"wood","roof":"steel","items":["NOTICE_BOARD","CHEST","BENCH"]},
 "纪念塔":{"wall":"stone","floor":"stone","roof":"stone","items":["NOTICE_BOARD"]},
 "西尔佛":{"wall":"steel","floor":"stone","roof":"steel","items":["PC","TM_WRITER","ELECTRONICS"],"power":true},
 "商场":{"wall":"brick","floor":"stone","roof":"steel","items":["SHELF","CABINET","TABLE","CHAIR"]},
 "娱乐":{"wall":"wood","floor":"wood","roof":"wood","items":["TABLE","CHAIR","MIRROR"]},
 "发电":{"wall":"steel","floor":"stone","roof":"steel","items":["BATTERY","SOLAR_PANEL","WIRE"],"power":true},
 "河道":{"wall":"stone","floor":"stone","roof":"steel","items":["NOTICE_BOARD","BENCH"]},
 "河港":{"wall":"wood","floor":"wood","roof":"steel","items":["NOTICE_BOARD","CHEST"]},
 "北桥":{"wall":"stone","floor":"stone","roof":"wood","items":["NOTICE_BOARD"]},
 "海角":{"wall":"stone","floor":"stone","roof":"wood","items":["NOTICE_BOARD"]}}
const LANDMARK_USES={"oak_lab":"研究所","bill_lab":"研究所","power_plant":"发电","pokemon_tower":"纪念塔","silph":"西尔佛","department_store":"商场","ss_anne":"港口","cinnabar_lab":"研究所","indigo":"联盟"}
const NATURAL_MARKS=["mt_moon","cerulean_cave","rock_tunnel","diglett_cave","seafoam","victory","safari","viridian_forest"]
static func add(w,p:Vector2i,t:String,opened:bool=false,finish:String="")->String:
 var B=w.Entities.Buildings
 if not B.TYPES.has(t) or not w.inside(p) or w.water_cells.has(w.key(p)):return ""
 if not B.layer_from(w.resources,p,B.layer(t)).is_empty():return ""
 var id:String=B.placement_id(w,p,t)
 if w.resources.has(id):return ""
 w.add_resource(id,"structure",p,1)
 w.resources[id].erase("environment")
 w.resources[id].building=B.initial_state(t,w.minute,OWNER)
 if opened:w.resources[id].building.open=true
 if finish!="" and Style.permitted(B.base_type(w.resources[id]),finish):w.resources[id].building.finish=finish
 return id
static func plan_room(w,lot:Dictionary,use:String,mark:String)->Dictionary:
 var B=w.Entities.Buildings
 var r:=P.rect_of(lot)
 var entry:Vector2i=w.pos(lot.entrance)
 var front:Vector2i=w.pos(lot.front)
 var d:=entry-front
 var axis:=Vector2i(-d.y,d.x)
 var site:=A.Layout.site_at(A.point(w.get_meta("region_id","")))
 var palette:=Style.palette(site,use,mark)
 var box:=Style.footprint(r,d,use,mark)
 var corner:=box.position
 var center:=box.get_center()
 var door:=center
 if d.x>0:door.x=corner.x
 elif d.x<0:door.x=box.end.x-1
 elif d.y>0:door.y=corner.y
 else:door.y=box.end.y-1
 var spec:Dictionary=TYPES[use]
 var material=preload("res://runtime/ecology/ecology_material_catalog.gd")
 var wall:=material.variant_id("wall",spec.wall)
 var floor:=material.variant_id("floor",spec.floor)
 var roof:=material.variant_id("roof",spec.roof)
 var door_type:=material.variant_id("door","wood" if spec.wall=="wood" else "steel")
 var ids:Array=[]
 # Three-tile wide paved entry court, kept inside the reserved plot.
 var path:=entry
 while path!=door:
  for i in range(-1,2):
   var q:=path+axis*i
   if r.has_point(q) and not box.has_point(q):
    var id:=add(w,q,"ECO_BUILD_ROAD")
    if id!="":ids.append(id)
  if d.x!=0 and path.y!=door.y:path.y+=signi(door.y-path.y)
  elif d.y!=0 and path.x!=door.x:path.x+=signi(door.x-path.x)
  elif path.x!=door.x:path.x+=signi(door.x-path.x)
  elif path.y!=door.y:path.y+=signi(door.y-path.y)
 var depth:=box.size.x if d.x!=0 else box.size.y
 var width:=box.size.y if d.x!=0 else box.size.x
 var back:=center+d*(depth/2-1)
 for y in range(box.position.y,box.end.y):
  for x in range(box.position.x,box.end.x):
   var p:=Vector2i(x,y)
   var v:=p-center
   var cross:=v.x*axis.x+v.y*axis.y
   var along:=v.x*d.x+v.y*d.y
   var id:=add(w,p,floor)
   if id!="":ids.append(id)
   var boundary:=x==box.position.x or y==box.position.y or x==box.end.x-1 or y==box.end.y-1
   if boundary:
    var corner_cell:=absi(cross)==width/2 and absi(along)==depth/2
    var window:=not corner_cell and (posmod(cross+along,2)==0) and p!=door
    var t:=door_type if p==door else "ECO_BUILD_WINDOW" if window else wall
    id=add(w,p,t,false,palette.window if window else "")
    if id!="":ids.append(id)
   # Eaves cover the wall line as well as the interior. The room owner
   # still excludes wall cells from the walkable sealed interior.
   var skylight:bool=not boundary and spec.get("power",false) and along==depth/2-1
   var rt:="ECO_BUILD_ROOF_GLASS" if skylight else roof
   id=add(w,p,rt,false,"" if skylight else palette.roof)
   if id!="":
    ids.append(id)
    var rise:=Style.roof_rise(p,center,d,depth,use,mark)
    if rise.any(func(n):return n>0):w.resources[id].building.roof_rise=rise
 # Keep the whole center aisle free. A rear service row remains connected
 # to the original finite electricity ledger, not a decorative power flag.
 var inside:=door+d
 var placed:Array=[]
 # Real columns carry long-span roofs, without blocking the central aisle.
 # A native support spacing of <=4 means every roof tile can still trace
 # its existing bounded support path.
 if width>=13 or depth>=11:
  var col:=material.variant_id("column",spec.wall if spec.wall in ["stone","wood","brick","steel"] else "stone")
  for along in range(-depth/2+2,depth/2-1,3):
   for cross in [-3,3]:
    var p:Vector2i=center+d*along+axis*cross
    if not box.grow(-1).has_point(p):continue
    var id:=add(w,p,col)
    if id!="":ids.append(id);placed.append(col)
 var power_items:Array=[]
 for name in spec.items:
  var t:String="ECO_BUILD_"+name
  if B.TYPES.has(t) and B.TYPES[t].get("power","")!="" and t not in power_items:power_items.append(t)
 if spec.get("power",false):
  var electrical:Array=[]
  for i in range(-width/2+1,width/2):electrical.append(back+axis*i)
  var devices:Array=["ECO_BUILD_SOLAR_PANEL","ECO_BUILD_BATTERY"]
  if use in ["研究所","西尔佛"] and electrical.size()>=7:devices.push_front("ECO_BUILD_SOLAR_PANEL")
  for t in power_items:
   if t not in devices:devices.append(t)
  for i in range(mini(electrical.size(),devices.size())):
   var id:=add(w,electrical[i],devices[i])
   if id!="":ids.append(id);placed.append(devices[i])
 var slots:Array=[]
 for along in range(-depth/2+1,depth/2):
  for cross in [-width/2+1,width/2-1]:
   slots.append(center+d*along+axis*cross)
 # Alternate left and right work areas; all devices have an aisle neighbor.
 for name in spec.items:
  var t:String="ECO_BUILD_"+name
  if not B.TYPES.has(t) or B.TYPES[t].get("power","")!="":continue
  for p in slots:
   if p==inside or not B.layer_from(w.resources,p,2).is_empty():continue
   var id:=add(w,p,t)
   if id!="":ids.append(id);placed.append(t);break
 # Native benches and seating in larger public spaces, with a clear lobby.
 if use in ["医疗","联盟"] and placed.count("ECO_BUILD_CHAIR")<1:
  var seating:Array=[center-d+axis*2]
  for p in seating:
   if box.grow(-1).has_point(p) and B.layer_from(w.resources,p,2).is_empty():
    var id:=add(w,p,"ECO_BUILD_CHAIR")
    if id!="":ids.append(id);placed.append("ECO_BUILD_CHAIR")
 var sign_pos:=entry+axis*2
 if not r.has_point(sign_pos) or box.has_point(sign_pos):sign_pos=entry-axis
 if r.has_point(sign_pos) and not box.has_point(sign_pos):add(w,sign_pos,"ECO_BUILD_SIGN",false,"city_medical_sign" if use=="医疗" else "")
 return {"use":use,"landmark":mark,"sign":w.xy(sign_pos),"rect":[box.position.x,box.position.y,box.size.x,box.size.y],"door":w.xy(door),"entry":lot.entrance,"front":lot.front,"pieces":ids.size(),"devices":placed,"style":palette.roof}
static func natural_landmarks(w)->void:
 if w.totals.has("kanto_landmarks_v1"):return
 var id:String=w.get_meta("region_id","")
 var rows:Dictionary={}
 for mark in A.Layout.markers(A.point(id)):
  if not mark in NATURAL_MARKS:continue
  if mark in ["safari","viridian_forest"]:continue
  var cave:Dictionary={}
  for c in w.caves.values():
   if c.kind=="mountain" and not c.portals.is_empty():
    cave=c;break
  if cave.is_empty() and w.caves.size()<w.Caves.capacity(w):
   var mid:=Vector2i(w.map_width/2,w.map_height/2)
   var best:=INF;var found:=Vector2i(-1,-1)
   for y in range(5,w.map_height-5,3):
    for x in range(5,w.map_width-5,3):
     var p:=Vector2i(x,y)
     if not w.walkable(p) or w.water_cells.has(w.key(p)) or w.Entities.Heightfield.public_margin(w,p,2) or not w.Caves.clear_surface(w,p):continue
     if w.DIRS.any(func(d):return not w.walkable(p+d) or not w.Entities.Heightfield.edge_allowed(w,p,p+d)):continue
     var score:=p.distance_squared_to(mid)
     if score<best:best=score;found=p
   if found.x>=0:
    var key:String=w.Caves.MOUNTAIN_ID
    if not w.caves.has(key):
     cave=w.Caves.make(key,"mountain",[w.xy(found)])
     w.Caves.enlarge(cave);w.caves[key]=cave
  if not cave.is_empty():rows[mark]={"cave":cave.id,"entrance":cave.portals[0].surface.duplicate()}
 w.totals["kanto_landmarks_v1"]=rows
static func label_at(w,p:Vector2i)->String:
 for row in w.totals.get(VERSION,[]):
  if w.pos(row.sign)==p or w.pos(row.door)==p:
   return A.Layout.LANDMARKS[row.landmark].label if row.landmark!="" else row.use
 return ""
static func install(w)->void:
 if w.totals.has(VERSION):return
 var id:String=w.get_meta("region_id","")
 var lots:Array=w.totals.get(P.VERSION,[])
 var rows:Array=[]
 for lot in lots:
  var use:String=lot.use
  var mark:String=lot.get("landmark","")
  if not TYPES.has(use):continue
  var row:=plan_room(w,lot,use,mark)
  preload("res://runtime/ecology/ecology_kanto_floors.gd").install(w,row)
  rows.append(row)
 w.totals[VERSION]=rows
 preload("res://runtime/ecology/ecology_kanto_landscape.gd").install(w,rows,lots,add)
 natural_landmarks(w)
 if not rows.is_empty():w._rebuild_geometry()


# A bounded founding population belongs to native actors and their original
# trainer bags. This is one-time settlement initialization, NOT respawning.
const RESIDENTS="kanto_urban_residents_v1"
const JOBS={"商业":"merchant","商场":"merchant","补给":"merchant","医疗":"medical","研究所":"research","西尔佛":"research","工业":"industry","矿业":"industry","发电":"industry","道馆":"trainer","训练":"trainer","联盟":"trainer","港口":"merchant"}
static func resident_capacity(row:Dictionary)->int:
 var interior:int=maxi(1,int(row.rect[2])-2)*maxi(1,int(row.rect[3])-2)
 if row.use=="\u4f4f\u5b85":return clampi(ceili(float(interior)/18.0),2,6)
 return clampi(ceili(float(interior)/24.0),1,5) if JOBS.has(row.use) else 0
# Hiring capacity is not a founding-population grant. The league can
# sustain five distinct posts only when existing residents fill them.
static func job_capacity(row:Dictionary)->int:
 if row.use=="\u8054\u76df":
  var area:int=maxi(1,int(row.rect[2])-2)*maxi(1,int(row.rect[3])-2)
  return mini(5,maxi(resident_capacity(row),int(area/9)))
 return resident_capacity(row)
static func populate(w,protected:Vector2i=Vector2i(-100,-100))->int:
 if w.totals.has(RESIDENTS) or w.biology_pending():return 0
 var rooms:Array=w.totals.get(VERSION,[])
 if rooms.is_empty():return 0
 var region:String=w.get_meta("region_id","")
 var occupied:Array=[]
 for a in w.animals.values():
  if a.get("species_id","")=="HUMAN" and not a.get("player_avatar",false):
   if a.alive:occupied.append(w.pos(a.cell))
 # Never replace an existing resident population or resurrect extinct
 # founders. Only pre-population maps with no human history get founders.
 if not occupied.is_empty() or w.animals.values().any(func(a):return a.get("species_id","")=="HUMAN" and not a.get("player_avatar",false)):
  w.totals[RESIDENTS]=0;return 0
 var count:=0
 var homes:Array=rooms.filter(func(r):return r.use=="住宅")
 # Actual housing and workplace footprint determines founding slots.
 # No global arbitrary population cap; collision and usable ground still
 # decide whether a slot admits an actual unique resident.
 # Reserve the physical door and central approach lane of every public
 # room against initial stationary bodies. This does not remove a slot:
 # each founder still searches other legal positions around the facility.
 var passages:Dictionary={}
 for row in rooms:
  var door:Vector2i=w.pos(row.door);var cursor:Vector2i=w.pos(row.front);var d:Vector2i=w.pos(row.entry)-cursor
  passages[w.key(door)]=true;passages[w.key(door+d)]=true
  passages[w.key(door-d)]=true
  for step in range(32):
   passages[w.key(cursor)]=true
   if cursor==door:break
   if d.x!=0 and cursor.y!=door.y:cursor.y+=signi(door.y-cursor.y)
   elif d.y!=0 and cursor.x!=door.x:cursor.x+=signi(door.x-cursor.x)
   elif cursor.x!=door.x:cursor.x+=signi(door.x-cursor.x)
   elif cursor.y!=door.y:cursor.y+=signi(door.y-cursor.y)
 var sites:Array=[]
 for row in homes+rooms.filter(func(r):return JOBS.has(r.use)):
  for slot in range(resident_capacity(row)):sites.append(row)
 for row in sites:
  var front:Vector2i=w.pos(row.front)
  var choices:Array=[]
  for radius in range(1,10):
   for dy in range(-radius,radius+1):
    for dx in range(-radius,radius+1):
     if absi(dx)+absi(dy)!=radius:continue
     var p:=front+Vector2i(dx,dy)
     if not w.inside(p) or passages.has(w.key(p)) or not w.walkable(p) or w.distance(p,protected)<3 or w.Caves.near_portal(w,p,2) or occupied.any(func(q):return w.distance(p,q)<3):continue
     if not w.SpatialMotion.player_clear(w,p,p):continue
     choices.append(p)
   if not choices.is_empty():break
  if choices.is_empty():continue
  var uid:String=""
  for p in choices:
   uid=w.spawn("HUMAN",p,"FEMALE" if count%2==1 else "MALE",false,[],false)
   if uid!="":break
  if uid=="":continue
  var a:Dictionary=w.animals[uid]
  a.age=2880;a.stage_age=2880
  var home:Dictionary=homes[count%homes.size()] if not homes.is_empty() else row
  a.human_mind.home={"region":region,"cell":home.entry.duplicate()}
  a.human_mind.occupation={"region":region,"door":row.door.duplicate(),"role":JOBS.get(row.use,"resident")}
  a.human_due=w.minute+5*(count%6)
  occupied.append(w.pos(a.cell));count+=1
  w.event("urban_resident_founded",uid,{"role":a.human_mind.occupation.role,"region":region,"cell":a.cell.duplicate()})
 w.totals[RESIDENTS]=count
 return count
