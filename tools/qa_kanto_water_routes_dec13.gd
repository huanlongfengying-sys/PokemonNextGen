extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
func _initialize():call_deferred("run")
func run():
 var failed:Array=[];var n:=0;var edges:Dictionary={}
 for route in [19,20,21]:
  var seq:Array=A.Layout.ROUTES[str(route)]
  for id in seq:
   if edges.has(id):continue
   var w=S.create(id,0,0)
   if w==null:failed.append("create "+id);continue
   var data:Dictionary={}
   for d in w.DIRS:
    var peer:=A.neighbor(id,d)
    var row:Array=[]
    for i in range(w.map_height if d.x!=0 else w.map_width):
     var p:=Vector2i(0 if d.x<0 else w.map_width-1,i) if d.x!=0 else Vector2i(i,0 if d.y<0 else w.map_height-1)
     row.append(w.Entities.Basins.medium(w,p)=="marine" and w.Entities.liquid_at(w,p) and w.Entities.liquid_at(w,p-d))
    data[peer]=row
   edges[id]=data
   w=null;await process_frame
  for i in range(seq.size()-1):
   var a:String=seq[i];var b:String=seq[i+1]
   var x:Array=edges.get(a,{}).get(b,[]);var y:Array=edges.get(b,{}).get(a,[])
   var count:=0
   for j in range(mini(x.size(),y.size())):
    if x[j] and y[j]:count+=1
   n+=1
   if count==0:failed.append(a+" -> "+b)
   print("SEA_ROUTE ",route," ",a," -> ",b," shared marine cells ",count)
 print("SEA_ROUTE_RESULT ",JSON.stringify({"checks":n,"failures":failed}))
 quit(0 if failed.is_empty() else 1)
