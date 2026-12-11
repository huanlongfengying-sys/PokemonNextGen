extends SceneTree
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
var checks:=0
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:fails.append(label)
 print("AUTO_WATER ","PASS " if ok else "FAIL ",label)
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology
 var start:=Vector2i(14,8)
 ck(g.load_map(w.region_id(start),start,2),"replay reported stuck position")
 if g.cell!=start:g.free();quit(1);return
 var first_map:int=g.map_id
 var first_region:String=g.region_active
 var q:Dictionary={}
 var before:=Time.get_ticks_usec()
 var local_water:=0;var other_water:=0
 for raw in w.water_cells.values():
  var p:Vector2i=w.pos(raw)
  if not w.Entities.potable_at(w,p) or w.Entities.Basins.at(w,p).get("stock",0)<=0:continue
  if g.in_bounds(p,g.current):local_water+=1
  else:other_water+=1
 print("AUTO_WATER_SOURCE ",JSON.stringify({"local_water_cells":local_water,"other_water_cells":other_water,"region":first_region,"map":first_map,"start":w.xy(start),"dims":[w.map_width,w.map_height]}))
 for i in range(10000):
  q=g.auto_player.search(g,"water",w.map_width+w.map_height,true)
  if not q.get("pending",false):break
  if i%20==0:await process_frame
 ck(not q.is_empty() and not q.get("pending",false),"full connected area returns actual supply or border plan")
 print("AUTO_WATER_PLAN ",JSON.stringify({"kind":q.get("kind",""),"uid":q.get("uid",""),"stand":str(q.get("stand","")),"steps":q.get("route",[]).size(),"search_ms":float(Time.get_ticks_usec()-before)/1000.0}))
 g.player_survival.thirst=64.0;g.player_survival.hunger=0.0;g.player_survival.energy=90.0
 g.auto_button.pressed.emit();g.set_ecology_speed(10.0);g.ecology_clock_enabled=true
 var begun:=Time.get_ticks_msec();var next_report:=begun;var moved:=false;var crossed:=false;var drank:=false
 var min_hp:=100.0
 while Time.get_ticks_msec()-begun<70000:
  await process_frame
  w=g.ecology
  moved=moved or g.cell!=start;crossed=crossed or g.map_id!=first_map or g.region_active!=first_region
  min_hp=minf(min_hp,float(g.player_survival.hp))
  if Time.get_ticks_msec()>=next_report:
   print("AUTO_WATER_LIVE ",JSON.stringify({"seconds":float(Time.get_ticks_msec()-begun)/1000.0,"cell":w.xy(g.cell),"region":g.region_active,"map":g.map_id,"needs":g.player_survival,"status":g.auto_player.status,"task":g.auto_player.task.get("kind",""),"goal":g.auto_player.goal,"nav":str(g.player_nav_goal)}));next_report+=5000
  drank=w.events.any(func(e):return e.kind=="player_drank" and int(e.data.get("amount",0))>0)
  if drank and g.player_survival.thirst<=22.0:break
  if g.player_survival.hp<=0 or not g.auto_player.enabled:break
 g.ecology_clock_enabled=false
 ck(moved,"trainer really walks from stuck tile")
 ck(drank and g.player_survival.thirst<=22.0,"drinks finite actual water at 10x")
 ck(min_hp>0 and g.auto_player.enabled,"no artificial revive or forced disable")
 print("AUTO_WATER_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"crossed":crossed,"min_hp":min_hp,"needs":g.player_survival,"last_cell":w.xy(g.cell),"region":g.region_active,"map":g.map_id}))
 g.free();quit(0 if fails.is_empty() else 1)
