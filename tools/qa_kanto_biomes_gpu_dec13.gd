extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const R=preload("res://runtime/ecology/ecology_kanto_biomes.gd")
const M=preload("res://runtime/ecology/ecology_mineral_catalog.gd")
const P=preload("res://runtime/ecology/ecology_player_survival.gd")
var n:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String)->bool:
 n+=1
 print("PASS " if ok else "FAIL ",msg)
 if not ok:failures.append(msg)
 return ok
func finish():
 print("BIOME_GPU_RESULT ",JSON.stringify({"checks":n,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func run():
 var w=S.create("4,0",0,0)
 if not ck(w!=null,"mountain native"):finish();return
 var mined:=false
 for r in w.resources.values():
  if r.kind!="ore" or r.stock<12 or not P.safe_work(w,r):continue
  for d in w.DIRS:
   var at:Vector2i=w.pos(r.cell)+d
   if not w.walkable(at):continue
   var b=P.bag(w,"trainer:player")
   if b==null:continue
   var item:String=M.ROWS[M.type_of(r.id)].item
   var before:int=r.stock
   var old:int=b.quantity(item)
   var result:=P.gather(w,P.fresh(),r,at,false)
   if result.ok:
    mined=ck(result.item==item and r.stock==before-result.amount and P.bag(w,"trainer:player").quantity(item)==old+result.amount,"real ore to native inventory "+item)
    break
  if mined:break
 if not mined:ck(false,"mining completed")
 ck(S.restore_native("4,0",w.snapshot())!=null,"mined region reload")
 w=S.create("2,3",0,0)
 if not ck(w!=null,"forest native"):finish();return
 var berry:=false
 var B=w.Entities.Berries
 for r in w.resources.values():
  if r.kind!="shrub" or not B.is_plant(r) or B.id_of(r) not in ["SITRUSBERRY","LUMBERRY"]:continue
  for d in w.DIRS:
   var at:Vector2i=w.pos(r.cell)+d
   if not w.walkable(at) or w.resource_at(at)!="":continue
   var soil:Dictionary=w.soil[w.key(w.pos(r.cell))]
   for i in range(4*int(B.rows()[B.id_of(r)].stage_hours)+1):
    if r.environment.products.fruit>0:break
    B.hourly(w,r,soil)
   var before:int=r.environment.products.fruit
   var pile:String=B.harvest(w,r,at,"",1)
   if pile!="":
    berry=ck(w.resources[pile].berry_id==B.id_of(r) and r.environment.products.fruit==before-1,"native growth and harvest "+B.id_of(r))
    break
  if berry:break
 if not berry:ck(false,"specialty fruit harvest completed")
 ck(S.restore_native("2,3",w.snapshot())!=null,"forest reload")
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.legacy_avatar_fixture=true
 root.add_child(game)
 for i in range(8):await process_frame
 var at:=Vector2i(-1,-1)
 for y in range(10,w.map_height-10):
  for x in range(10,w.map_width-10):
   var p:=Vector2i(x,y)
   if w.walkable(p) and w.SpatialMotion.player_clear(w,p,p):at=p;break
  if at.x>=0:break
 game.ecology=w;game.region_active="2,3";w.minute=720
 if not ck(at.x>=0 and game.load_map(w.region_id(at),at,6) and game.native_avatar.activate(game),"formal forest scene"):finish();return
 game.camera.reset_smoothing();game.refresh_climate_visual()
 for i in range(15):await process_frame
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  ck(root.get_texture().get_image().save_png("res://qa_reports/kanto_biomes_forest_dec13.png")==OK,"forest capture")
 game.toggle_region_atlas()
 for i in range(10):await process_frame
 var panels:Array=game.region_panel.find_children("*","PanelContainer",true,false)
 var active:=false;var unknown:=false;var landmark:=false
 for p in panels:
  if p.tooltip_text.contains("2,3") or p.tooltip_text.contains("\u5b9e\u9645\u91ce\u751f"):
   if p.tooltip_text.contains("\u5b9e\u9645\u91ce\u751f"):active=true;p.mouse_entered.emit()
  if p.tooltip_text.contains("\u672a\u5b9e\u5730"):unknown=true
  if p.tooltip_text.contains("\u5730\u6807"):landmark=true
 ck(panels.size()==90 and active and unknown and landmark,"90 map cells with live and unknown detail")
 for i in range(6):await process_frame
 var rect:Rect2=game.region_panel.get_global_rect()
 ck(rect.end.x<=root.size.x and rect.end.y<=root.size.y,"atlas fits viewport")
 print("MAP_SIZE ",rect," viewport ",root.size)
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  ck(root.get_texture().get_image().save_png("res://qa_reports/kanto_biomes_atlas_dec13.png")==OK,"atlas capture")
 finish()
