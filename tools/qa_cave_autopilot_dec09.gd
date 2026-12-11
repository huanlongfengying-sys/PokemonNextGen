extends SceneTree
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:failures.append(label)
 print("CAVE_AUTO ","PASS " if ok else "FAIL ",label)
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.step_duration=0.04
 root.add_child(g);await process_frame
 var w=g.ecology
 var cave:Dictionary={};var entry:Dictionary={}
 for c in w.caves.values():
  if c.kind!="mountain":continue
  for e in c.portals:
   if e.open and not e.get("aquatic",false):
    if g.load_map(w.Caves.cave_map(c.id),w.pos(e.inside),2):
     cave=c;entry=e;break
  if not cave.is_empty():break
 ck(not cave.is_empty(),"native cave load")
 if cave.is_empty():g.free();quit(1);return
 g.player_survival.energy=35.0;g.player_survival.sleep_pressure=75.0
 g.auto_button.pressed.emit()
 ck(g.auto_player.enabled,"actual cave HUD button enables autopilot")
 g.auto_player.tick(g,1.0)
 ck(g.player_survival.activity=="sleep" and g.is_cave_map(g.map_id),"cave sleep using real survival activity")
 g.player_survival.activity="awake";g.player_survival.energy=95.0;g.player_survival.sleep_pressure=0.0;g.player_survival.hunger=80.0
 var origin:Vector2i=g.cell;var from:Vector2i=origin
 for d in w.DIRS:
  if g.request_step({Vector2i.RIGHT:6,Vector2i.LEFT:4,Vector2i.UP:8,Vector2i.DOWN:2}[d],false):from=g.cell;break
 ck(from!=origin,"actual interior walk from exit")
 g.auto_player.cooldown=0;g.auto_player.tick(g,1.0)
 ck(g.player_nav_goal==origin or g.player_nav_goal.x>=0,"autopilot plans physical route to open portal")
 var t:=Time.get_ticks_msec()
 while g.is_cave_map(g.map_id) and Time.get_ticks_msec()-t<12000:
  await process_frame
 ck(g.is_ecology_map(g.map_id) and g.auto_player.enabled,"autopilot walks out, remains enabled on surface")
 # Test finite cave drinking at a genuine connected river bank, with water
 # transferred by the existing hydrology owner; no artificial water grant.
 g.auto_player.reset(g,false)
 var wet:Dictionary={};var bank:=Vector2i(-1,-1)
 for c in w.caves.values():
  if c.get("river",{}).is_empty():continue
  w.Caves.river_flow(w,c)
  if c.river.stock<5:continue
  for key in c.river.banks:
   var q:Vector2i=w.Caves.point(key)
   if g.load_map(w.Caves.cave_map(c.id),q,2):wet=c;bank=q;break
  if not wet.is_empty():break
 ck(not wet.is_empty(),"native funded river bank")
 if not wet.is_empty():
  var stock:int=wet.river.stock;g.player_survival.thirst=64.0;g.player_survival.hunger=0.0
  g.auto_button.pressed.emit();g.auto_player.tick(g,1.0)
  ck(g.auto_player.enabled and g.player_survival.thirst<64.0 and int(wet.river.stock)<stock and is_equal_approx(64.0-float(g.player_survival.thirst),minf(64.0,8.0*(stock-int(wet.river.stock)))),"real cave drink debits conserved river water")
  if DisplayServer.get_name()!="headless":
   await process_frame;await RenderingServer.frame_post_draw
   root.get_texture().get_image().save_png("res://.motion-unification/autopilot-cave-dec09/cave-auto.png")
 var saved:Dictionary=w.snapshot()
 ck(preload("res://runtime/ecology/ecology_kanto_region_session.gd").restore_native(g.region_active,JSON.parse_string(JSON.stringify(saved)))!=null,"native cave water ledger restoration")
 print("CAVE_AUTO_RESULT ",JSON.stringify({"checks":checks,"fails":failures}))
 g.free();quit(0 if failures.is_empty() else 1)
