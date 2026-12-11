extends SceneTree
const M=preload("res://runtime/ecology/ecology_mineral_catalog.gd")
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
var failed:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 print("MINERAL_QA ", "PASS " if ok else "FAIL ",label)
 if not ok:failed+=1
func run()->void:
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology
 if w==null:quit(2);return
 check(w.initialized,"actual formal world")
 var bad:=0
 for r in w.resources.values():
  if not w.inside(w.pos(r.cell)):bad+=1
 check(bad==0,"generated all resources in bounds")
 w.add_resource("qa_invalid_rock","rock",Vector2i(-1,10),1)
 check(not w.resources.has("qa_invalid_rock"),"reject out-of-map coordinates")
 var cells:Array[Vector2i]=[]
 for y in range(5,25):
  for x in range(5,45):
   var p:=Vector2i(x,y)
   if w.walkable(p) and w.resource_at(p)=="" and w.walkable(p+Vector2i.RIGHT) and not w.Caves.near_portal(w,p,2):
    if cells.all(func(q):return w.distance(q,p)>2):cells.append(p)
   if cells.size()>=5:break
  if cells.size()>=5:break
 check(cells.size()>=5,"legal isolated deposit fixture sites")
 if cells.size()<5:quit(1);return
 var ids:Dictionary={}
 for i in range(100):
  var id:="ore:qa_mineral_%d"%i
  var kind:=M.type_of(id)
  if not ids.has(kind):ids[kind]=id
  if ids.size()==5:break
 var i:=0
 var before:Dictionary={}
 for kind in M.ROWS:
  var id:String=ids[kind];var p:Vector2i=cells[i];i+=1
  w.add_resource(id,"ore",p,48)
  var r:Dictionary=w.resources[id]
  var row:Dictionary=M.ROWS[kind]
  check(w.SpecialFood.mineral_type(id)==kind and w.Entities.art(r)==row.art and S.material_item(w,r)==row.item,"same nutrition, art and item "+kind)
  check(w.individual.catalog.has_record("items",row.item) and UI.item_icon(row.item)!=null and B.storable(w,row.item),"catalog, original icon, storage "+kind)
  var bag=S.bag(w);var count:int=bag.quantity(row.item);var stock:int=r.stock
  var needs:=S.fresh()
  var got:Dictionary=S.gather(w,needs,r,p+Vector2i.RIGHT,false)
  check(got.get("ok",false) and got.get("item","")==row.item and got.get("amount",0)>0 and r.stock==stock-got.get("amount",0) and S.bag(w).quantity(row.item)==count+got.get("amount",0),"paid collection and inventory "+kind)
  before[row.item]=S.bag(w).quantity(row.item)
 var bag=S.bag(w);check(bag.restore(bag.snapshot()) and before.keys().all(func(id):return bag.quantity(id)==before[id]),"bag restore preserves mineral IDs")
 check(M.ROWS.quartz.item!="ECO_STONE" and M.ROWS.clay.item!="ECO_STONE","non-stone minerals stay distinct")
 var view=g.ecology_view
 check(is_instance_valid(view),"actual ecology renderer")
 if is_instance_valid(view):
  var p:Vector2i=view.render_region.position
  var node:=Node2D.new();node.position=view.feet(p)
  var sprite:=Sprite2D.new();node.add_child(sprite)
  var r:Dictionary={"id":"qa_visual_rock","kind":"rock","environment":{"health":100.0,"size":1.6,"variant":0}}
  view.configure_entity(r,sprite,node)
  var center:=node.position+sprite.position
  var half:=sprite.get_meta("entity_geometry")*0.5 as Vector2
  var bounds:=Rect2(Vector2(view.render_region.position*32),Vector2(view.render_region.size*32))
  check(center.x-half.x>=bounds.position.x and center.y-half.y>=bounds.position.y,"edge rock sprite entirely inside render bounds")
  node.free()
 print("MINERAL_QA_RESULT ",checks-failed,"/",checks)
 root.remove_child(g);g.free();quit(int(failed>0))

