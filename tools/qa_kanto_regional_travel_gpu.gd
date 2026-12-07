extends SceneTree
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
const Store=preload("res://runtime/realtime_save.gd")
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failed.append(label);print("TRAVEL_FAIL ",label)
 else:print("TRAVEL_PASS ",label)
func norm(v:Variant)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func make_scene():
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
 root.add_child(game)
 return game
func screenshot(path:String)->bool:
 await RenderingServer.frame_post_draw
 return root.get_texture().get_image().save_png(path)==OK
func place_exit(game,delta:Vector2i)->bool:
 var edge:=A.boundary_entry(game.ecology,-delta,0.5)
 if edge.x<0:return false
 var inside:=edge-delta
 if not game.load_map(W.region_id(inside),inside,6 if delta.x>0 else 4 if delta.x<0 else 2 if delta.y>0 else 8):return false
 var d:int=6 if delta.x>0 else 4 if delta.x<0 else 2 if delta.y>0 else 8
 return game.request_step(d,false) and game.cell==edge
func wait_travel(game)->void:
 for i in range(3600):
  if game.region_pending.is_empty():return
  await process_frame
func run()->void:
 var game=make_scene()
 await process_frame
 ck(game.ecology!=null and game.ecology.animals.size()==296 and game.region_active==A.ANCHOR,"original ecology preserved")
 if game.ecology==null:quit(1);return
 var original_ids:Array=game.ecology.animals.keys();original_ids.sort()
 game.toggle_region_atlas()
 ck(game.region_panel.visible,"actual world atlas visible")
 ck(await screenshot("res://.codex-maker/kanto_world_atlas.png"),"actual GPU atlas")
 game.toggle_region_atlas()
 ck(place_exit(game,Vector2i.RIGHT),"actual native walk onto east edge")
 var before:Dictionary=game.ecology.snapshot()
 var before_clock:=S.clock(game.ecology)
 ck(game.request_step(6,false),"actual step crosses into adjacent new region")
 await wait_travel(game);await process_frame
 ck(game.region_active=="4,3" and game.ecology.map_width==192 and game.ecology.map_height==144,"independent generated map")
 if game.region_active!="4,3":quit(1);return
 ck(game.region_dormant.size()==1 and game.region_dormant.has(A.ANCHOR) and norm(JSON.parse_string(game.region_dormant[A.ANCHOR]))==norm(before),"whole original region persisted once")
 ck(S.clock(game.ecology)==before_clock and game.ecology.animals.size()>0,"same absolute clock on entry")
 ck(game.ecology.animals.keys().all(func(uid):return uid not in original_ids),"new globally disjoint UID namespace")
 ck(await screenshot("res://.codex-maker/kanto_region_entry.png"),"actual local map GPU")
 var first_ids:Array=game.ecology.animals.keys();first_ids.sort()
 var prior_min:int=game.ecology.minute
 var wanted:int=S.clock(game.ecology)+game.ecology.realtime_clock_steps()
 for i in range(12):
  var remaining:int=wanted-S.clock(game.ecology)
  if remaining<=0:break
  game.ecology.advance_realtime(maxf(0.000000001,float(remaining)*game.ecology.Motor.DT-game.ecology.rt_fraction))
 while game.ecology.biology_pending():game.ecology.advance_biology()
 ck(game.ecology.minute>=prior_min+5,"actual local biological progression")
 var target_clock:=S.clock(game.ecology)
 var local_after:Dictionary=game.ecology.snapshot()
 ck(place_exit(game,Vector2i.LEFT),"actual native walk onto west edge")
 ck(game.request_step(4,false),"actual step requests return")
 ck(not game.region_pending.is_empty(),"inactive region has explicit clock debt")
 await wait_travel(game);await process_frame
 ck(game.region_active==A.ANCHOR and S.clock(game.ecology)==target_clock and game.region_dormant.has("4,3"),"native catchup returns at shared clock")
 if game.region_active!=A.ANCHOR:quit(1);return
 var returned_ids:Array=game.ecology.animals.keys();returned_ids.sort()
 ck(returned_ids==original_ids,"no first-map respawn on return")
 ck(norm(JSON.parse_string(game.region_dormant["4,3"]))==norm(local_after),"second region native snapshot retained")
 var state:Dictionary=game.snapshot()
 ck(S.validate_envelope(state.regional_world,state.ecology),"native multi-region envelope valid")
 var bad:Dictionary=state.duplicate(true);bad.regional_world.dormant[A.ANCHOR]=bad.regional_world.dormant["4,3"]
 ck(not S.validate_envelope(bad.regional_world,bad.ecology),"active region duplicate refused")
 var forged:Dictionary=state.duplicate(true);forged.regional_world.dormant["4,3"]=JSON.stringify(before)
 ck(not S.validate_envelope(forged.regional_world,forged.ecology),"cross-region UID forgery rejected")
 ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(state))),"actual formal scene reloads combined journal")
 ck(game.region_active==A.ANCHOR and norm(game.snapshot())==norm(state),"full JSON roundtrip unchanged")
 ck(place_exit(game,Vector2i.RIGHT),"return to visited region by walking")
 ck(game.request_step(6,false),"visited region transition")
 await wait_travel(game);await process_frame
 ck(game.region_active=="4,3" and game.region_dormant.has(A.ANCHOR),"visited region restores without generation")
 var actual_ids:Array=game.ecology.animals.keys();actual_ids.sort()
 ck(first_ids==actual_ids,"second region IDs preserved")
 var actual:Dictionary=game.ecology.snapshot()
 for k in local_after:
  if norm(actual.get(k))!=norm(local_after[k]):
   print("TRAVEL_DIFF ",k)
   if local_after[k] is Dictionary and actual.get(k) is Dictionary:
    for id in local_after[k]:
     if norm(actual[k].get(id))!=norm(local_after[k][id]):
      print("TRAVEL_FIRST_DIFF ",k," ",id," before=",str(local_after[k][id]).substr(0,1800)," actual=",str(actual[k].get(id)).substr(0,1800));break
   else:print("TRAVEL_FIRST_DIFF ",k," before=",str(local_after[k]).substr(0,300)," actual=",str(actual.get(k)).substr(0,300))
 ck(norm(actual)==norm(local_after),"second region physical state preserved")
 ck(S.clock(game.ecology)==target_clock,"world clock consistent")
 game.toggle_region_atlas()
 ck(await screenshot("res://.codex-maker/kanto_world_visited.png"),"visited atlas GPU")
 game.toggle_region_atlas()
 game.free();await process_frame
 print("REGIONAL_TRAVEL_GPU ",checks," failed=",failed)
 quit(0 if failed.is_empty() else 1)
