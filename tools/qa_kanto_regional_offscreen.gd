extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failed.append(label);print("REMOTE_FAIL ",label)
 else:print("REMOTE_PASS ",label)
func run()->void:
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
 root.add_child(game);await process_frame
 ck(game.ecology!=null and game.region_dormant.is_empty(),"one active initial region")
 if game.ecology==null:quit(1);return
 var goal:=S.clock(game.ecology)+480
 while not S.advance_toward(game.ecology,goal,0):pass
 ck(game.ecology.minute==5,"native active world advances")
 var start:=Time.get_ticks_usec()
 while Time.get_ticks_usec()-start<90000000:
  game.pump_region_background(0.4)
  if game.region_background_commits>=2:break
  await process_frame
  OS.delay_msec(2)
 ck(game.region_background_commits>=2,"two actual low-frequency remote commits")
 ck(game.region_visited.size()==1 and game.region_dormant.size()>=2,"unvisited regions exist before player entry")
 for id in game.region_dormant:
  var saved:Dictionary=S.decode(game.region_dormant[id])
  ck(S.snapshot_clock(saved)==goal,"remote actual clock "+id)
  ck(saved.animals.values().any(func(a):return a.age>=5),"remote age progressed "+id)
  ck(saved.animals.values().any(func(a):return a.hunger>30 or a.thirst>20),"remote needs progressed "+id)
 var state:Dictionary=game.snapshot()
 ck(state.regional_world.version==2 and state.regional_world.visited.size()==1,"epoch and visited persisted")
 ck(S.validate_envelope(state.regional_world,state.ecology),"full native envelope validation")
 ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(state))),"formal combined restore")
 ck(game.region_dormant==state.regional_world.dormant and game.region_visited.size()==1,"unvisited states retained")
 game.free()
 print("REGIONAL_OFFSCREEN ",checks," failed=",failed)
 quit(0 if failed.is_empty() else 1)
