extends SceneTree
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const L=A.Layout
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failed:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failed.append(label);print("FAIL ",label)
func finish():
 print("KANTO_LAYOUT_RESULT ",JSON.stringify({"checks":checks,"failures":failed}))
 quit(0 if failed.is_empty() else 1)
func run():
 ck(A.WIDTH==8 and A.HEIGHT==6 and A.ANCHOR=="3,3" and A.initial_uid(A.ANCHOR)==1,"frozen original namespaces")
 var cells:Dictionary={}
 for k in L.SITES:
  var spec:Dictionary=L.SITES[k]
  for id in spec.cells:
   var p:=A.point(id)
   ck(A.valid_id(id) and L.BOUNDS.has_point(p) and not cells.has(id) and L.site_at(p)==k,"unique cell "+id)
   cells[id]=k
   var meta:=A.planned_location(id)
   ck(meta.site==k and meta.planned_biome==spec.biome and meta.status=="planned","authoritative planning accessor "+id)
   ck(A.owns_counter(id,A.initial_uid(id)),"existing namespace "+id)
  # Every site's primary reservation is contiguous.
  var visited:Dictionary={spec.cells[0]:true};var queue:Array=[spec.cells[0]]
  while not queue.is_empty():
   var p:=A.point(queue.pop_front())
   for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
    var id:=A.key(p+d)
    if id in spec.cells and not visited.has(id):visited[id]=true;queue.append(id)
  # Separate sea/road patches intentionally share a land-use type.
  if spec.kind in ["settlement","facility","cave","dungeon","wilderness"]:ck(visited.size()==spec.cells.size(),"contiguous planned site "+k)
 ck(cells.size()==90 and L.BOUNDS.size==Vector2i(9,10),"whole Kanto reservation")
 var reservations:Dictionary={}
 for k in L.RESERVES:
  var row:Dictionary=L.RESERVES[k];var q:Array=row.rect
  var rect:=Rect2i(q[0],q[1],q[2],q[3])
  ck(L.WORLD_PLAN.encloses(rect),"reserve in world window "+k)
  for y in range(rect.position.y,rect.end.y):
   for x in range(rect.position.x,rect.end.x):
    var p:=Vector2i(x,y);var id:=A.key(p)
    ck(not cells.has(id) and not reservations.has(id) and L.reserve_at(p)==k,"nonoverlap reserved cell "+id)
    reservations[id]=k
  if row.has("gate"):
   var gate:=A.point(row.gate);var peer:=A.point(row.peer)
   ck(L.BOUNDS.has_point(gate) and rect.has_point(peer) and A.neighbor(row.gate,peer-gate)==row.peer,"physical adjacent interface "+k)
 ck(reservations.size()+cells.size()==480,"entire 24x20 planning window")
 for n in range(1,26):
  var route:Array=L.ROUTES[str(n)]
  ck(route.size()>=2 and route.all(func(id):return cells.has(id)),"numbered route "+str(n))
  for i in range(1,route.size()):
   ck(A.neighbor(route[i-1],A.point(route[i])-A.point(route[i-1]))==route[i],"route continuity "+str(n))
 var file:=FileAccess.open("res://imported/map_index.json",FileAccess.READ)
 var legacy:Dictionary={}
 if file!=null:
  var parsed:Variant=JSON.parse_string(file.get_as_text())
  if parsed is Array:
   for r in parsed:
    if r.get("exists",false):legacy[int(r.id)]=true
 for k in L.LANDMARKS:
  var row:Dictionary=L.LANDMARKS[k]
  ck(cells.get(row.cell)==row.site and k in L.markers(A.point(row.cell)),"landmark belongs to site "+k)
  for id in row.legacy:ck(legacy.has(id),"donor map exists "+str(id))
 ck(A.valid_id("80,-70") and A.owns_counter("80,-70",A.initial_uid("80,-70")) and A.planned_location("80,-70").is_empty(),"unbounded world remains procedural")
 var majors:Array=["kanto","johto","hoenn","sinnoh","unova","kalos","alola","galar","paldea"]
 ck(majors.all(func(id):return L.WORLD_REGIONS.has(id)),"nine main regions reserved")
 ck(L.WORLD_REGIONS.size()==21,"all named major and extension reservations")
 var ids:Array=L.WORLD_REGIONS.keys()
 for i in range(ids.size()):
  var id:String=ids[i];var r:=L.region_rect(id)
  ck(r.has_area() and A.valid_id(A.key(r.position)) and A.valid_id(A.key(r.end-Vector2i.ONE)),"legal native rectangle "+id)
  ck(L.major_region_at(r.position)==id and L.major_region_at(r.end-Vector2i.ONE)==id,"native world lookup "+id)
  ck(A.owns_counter(A.key(r.position),A.initial_uid(A.key(r.position))),"canonical UID "+id)
  for j in range(i+1,ids.size()):
   ck(not r.intersects(L.region_rect(ids[j])),"disjoint majors "+id+"/"+str(ids[j]))
  for k in L.RESERVES:
   var local:Array=L.RESERVES[k].rect
   if id==k:continue
   ck(not r.intersects(Rect2i(local[0],local[1],local[2],local[3])),"preserve local reserve "+id+"/"+k)
 ck(L.region_rect("kanto")==L.BOUNDS and L.WORLD_REGIONS.sinnoh.aliases.size()==1,"Kanto preserved and Hisui shared")
 for link in L.WORLD_LINKS:
  ck(L.WORLD_REGIONS.has(link[0]) and L.WORLD_REGIONS.has(link[1]) and L.region_rect(link[0]).has_point(A.point(link[3])) and L.region_rect(link[1]).has_point(A.point(link[4])),"geographic endpoints "+str(link))
 ck(A.planned_location("48,0").site=="unova" and A.planned_location("48,0").status=="reserved","Unova reservation actual atlas lookup")
 # The formal UI uses exactly the same registry, no alternate map model.
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var before:Dictionary=g.ecology.snapshot()
 g.toggle_region_atlas();await process_frame
 ck(is_instance_valid(g.region_panel) and g.region_panel.visible,"formal atlas displayed")
 var content:VBoxContainer=g.region_panel.get_child(0)
 var grid:GridContainer
 var switch:Button
 for child in content.get_children():
  if child is GridContainer:grid=child
  if child is HBoxContainer:switch=child.get_child(0)
 ck(is_instance_valid(grid) and grid.get_child_count()==90 and grid.columns==9,"actual full atlas 90 cells")
 if is_instance_valid(grid):
  ck(grid.get_child(3*9+3).get_child(0).text.contains("常磐森林"),"anchor named forest on plan")
  ck(grid.get_child(8*9).get_child(0).text.contains("真新镇"),"Pallet at actual planned coordinate")
  ck(grid.get_child(4*9+6).tooltip_text.contains("西尔佛"),"landmark and original ecology tooltip")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  ck(root.get_texture().get_image().save_png("res://qa_reports/kanto_layout_gpu_dec13.png")==OK,"GPU screenshot")
 if is_instance_valid(switch):
  var world_button:Button=switch.get_parent().get_child(1)
  world_button.pressed.emit();await process_frame;await process_frame
  var world_grid:GridContainer
  var back:Button
  for child in g.region_panel.get_child(0).get_children():
   if child is GridContainer:world_grid=child
   if child is Button and child.text=="返回区域地图":back=child
  ck(is_instance_valid(world_grid) and world_grid.get_child_count()==21,"actual global reservation view")
  if is_instance_valid(world_grid):
   ck(world_grid.get_children().any(func(c):return c.get_child(0).text.contains("合众")),"Unova visible in game")
  if DisplayServer.get_name()!="headless":
   await RenderingServer.frame_post_draw
   ck(root.get_texture().get_image().save_png("res://qa_reports/world_reserve_gpu_dec13.png")==OK,"GPU world reservation screenshot")
  ck(is_instance_valid(back),"back to Kanto")
  if is_instance_valid(back):back.pressed.emit();await process_frame
  for child in g.region_panel.get_child(0).get_children():
   if child is HBoxContainer:switch=child.get_child(0)
  switch.pressed.emit();await process_frame
  var local_grid:GridContainer
  for child in g.region_panel.get_child(0).get_children():
   if child is GridContainer:local_grid=child
  ck(is_instance_valid(local_grid) and local_grid.get_child_count()==49,"original local atlas retained")
 ck(g.ecology.snapshot()==before,"planning view does not mutate native world")
 finish()
