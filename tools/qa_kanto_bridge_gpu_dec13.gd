extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_transport.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,name_:String)->bool:
 checks+=1
 if not ok:failures.append(name_)
 print("PASS " if ok else "FAIL ",name_)
 return ok
func finish():
 print("BRIDGE_GPU_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func crossing(w)->Array:
 var B=w.Entities.Buildings;var H=w.Entities.Heightfield
 var bridges:Dictionary={}
 for r in w.resources.values():
  if B.type_of(r)==T.BRIDGE:bridges[w.pos(r.cell)]=true
 var best:Array=[]
 for p in bridges:
  for d in w.DIRS:
   var bank:Vector2i=p+d
   if not w.inside(bank) or w.water_cells.has(w.key(bank)) or not w.walkable(bank) or not H.edge_allowed(w,bank,p):continue
   var paths:Dictionary={p:[bank,p]};var q:Array=[p];var i:=0
   while i<q.size():
    var at:Vector2i=q[i];i+=1
    for step in w.DIRS:
     var next:Vector2i=at+step
     if not w.inside(next) or not w.walkable(next) or not H.edge_allowed(w,at,next):continue
     if bridges.has(next):
      if not paths.has(next):paths[next]=paths[at]+[next];q.append(next)
     elif not w.water_cells.has(w.key(next)) and next.distance_to(bank)>3 and paths[at].size()+1>best.size():
      best=paths[at]+[next]
 return best
func run():
 var w=S.create("6,1",0,0)
 if not ck(w!=null,"actual Cerulean region"):finish();return
 var path:=crossing(w)
 if not ck(path.size()>=5,"continuous native bridge between dry banks "+str(path)):finish();return
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.legacy_avatar_fixture=true
 root.add_child(game)
 for i in range(8):await process_frame
 var start:Vector2i=path[0]
 game.ecology=w;game.region_active="6,1"
 if not ck(game.load_map(w.region_id(start),start,6),"formal scene loads bridge approach"):finish();return
 if not ck(game.native_avatar.activate(game),"real native player body at bank"):finish();return
 game.native_avatar.sync_control(game)
 var a:Dictionary=game.native_avatar.body(game)
 var pre:float=a.energy
 var steps:=0
 for i in range(1,path.size()):
  var d:Vector2i=path[i]-path[i-1]
  var dir:=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
  if not ck(game.request_step(dir,false),"actual movement admitted "+str(path[i])):break
  for j in range(300):
   w.advance_realtime(w.Motor.DT);game.native_avatar.sync_view(game)
   if not game.native_avatar.moving:break
  if not ck(game.cell==path[i],"actual canonical body reached "+str(path[i])):break
  steps+=1
  if i==int(path.size()/2) and DisplayServer.get_name()!="headless":
   game.camera.reset_smoothing()
   for j in range(8):await process_frame
   await RenderingServer.frame_post_draw
   ck(root.get_texture().get_image().save_png("res://qa_reports/kanto_bridge_gpu_dec13.png")==OK,"actual GPU bridge screenshot")
 ck(steps==path.size()-1 and game.cell==path[-1] and not w.water_cells.has(w.key(game.cell)),"actual bank to bank walking")
 ck(a.energy<pre,"physical movement paid energy")
 ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water remains conserved after traversal")
 var restored=S.restore_native("6,1",w.snapshot())
 ck(restored!=null,"native bridge/player snapshot reload")
 root.remove_child(game);game.free();finish()
