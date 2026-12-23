extends RefCounted
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const Style=preload("res://runtime/ecology/ecology_kanto_style.gd")
const VERSION="kanto_parcels_v1"
static func rect_of(lot:Dictionary)->Rect2i:
 var r:Array=lot.rect
 return Rect2i(r[0],r[1],r[2],r[3])
# Identical suitability tests for large landmarks and ordinary city plots.
static func candidates(w,roads:Dictionary,cells:Array,heights:PackedByteArray,width:int,depth:int)->Array:
 var H=w.Entities.Heightfield
 var result:Array=[]
 var mid:=Vector2i(w.map_width/2,w.map_height/2)
 for p in cells:
  if w.water_cells.has(w.key(p)) or (p.x+p.y)%6!=0:continue
  for d in w.DIRS:
   var size:=Vector2i(depth,width) if d.x!=0 else Vector2i(width,depth)
   var corner:Vector2i=p+d
   if d.x!=0:corner+=Vector2i(0,-width/2)
   else:corner+=Vector2i(-width/2,0)
   if d.x<0:corner.x-=depth-1
   if d.y<0:corner.y-=depth-1
   var r:=Rect2i(corner,size)
   if not Rect2i(4,4,w.map_width-8,w.map_height-8).encloses(r):continue
   var level:int=heights[corner.y*w.map_width+corner.x]
   var ok:=true
   for y in range(r.position.y,r.end.y):
    for x in range(r.position.x,r.end.x):
     var q:=Vector2i(x,y)
     if roads.has(q) or w.water_cells.has(w.key(q)) or w.resource_at(q)!="" or w.Caves.near_portal(w,q,2) or heights[q.y*w.map_width+q.x]!=level:
      ok=false;break
    if not ok:break
   if not ok or not H.edge_allowed(w,p,p+d):continue
   result.append({"rect":[r.position.x,r.position.y,r.size.x,r.size.y],"entrance":w.xy(p+d),"front":w.xy(p),"score":r.get_center().distance_squared_to(mid),"level":level})
 result.sort_custom(func(a,b):return a.score<b.score)
 return result
static func install(w)->void:
 if w.totals.has(VERSION):return
 var id:String=w.get_meta("region_id","")
 var site:=A.Layout.site_at(A.point(id))
 if site=="":return
 var spec:Dictionary=A.Layout.SITES[site]
 if spec.kind not in ["settlement","facility"]:return
 var H=w.Entities.Heightfield
 var roads:Dictionary=w.get_meta("planned_road_index",{})
 var cells:Array=roads.keys()
 cells.sort_custom(func(a,b):return a.y<b.y or (a.y==b.y and a.x<b.x))
 var heights:PackedByteArray=H.grid(w)
 var lots:Array=[]
 var demands:=preload("res://runtime/ecology/ecology_kanto_services.gd").local(id)
 # Reserve only the plots that will actually be built, not speculative
 # rectangles in every district. All remaining land stays ecological.
 for demand in demands:
  var found:=false
  for size in [Vector2i(12,12),Vector2i(12,10),Vector2i(10,10)]:
   for row in candidates(w,roads,cells,heights,size.x,size.y):
    if lots.any(func(other):return rect_of(other).grow(2).intersects(rect_of(row))):continue
    row.erase("score");row.use=demand.use
    if demand.landmark!="":row.landmark=demand.landmark
    lots.append(row);found=true;break
   if found:break
 w.totals[VERSION]=lots
