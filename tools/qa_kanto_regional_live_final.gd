extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failed.append(label);print("LIVE_FAIL ",label)
 else:print("LIVE_PASS ",label)
func norm(v:Variant)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func cross(game,d:int)->bool:
 var delta:Vector2i=game.STEPS[d]
 var edge:=A.boundary_entry(game.ecology,-delta,0.5)
 if edge.x<0:return false
 if not game.load_map(S.W.region_id(edge-delta),edge-delta,d):return false
 if not game.request_step(d,false) or game.cell!=edge:return false
 if not game.request_step(d,false):return false
 for i in range(6000):
  if game.region_pending.is_empty():return true
  game.pump_region_travel()
  await process_frame
 return false
func run()->void:
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.region_async_enabled=false
 root.add_child(game);await process_frame
 ck(game.ecology!=null and game.ecology.animals.size()==296,"real formal scene original 296")
 var w:S.W=game.ecology
 var edge:=A.boundary_entry(w,Vector2i.LEFT,0.5)
 var p:=edge-Vector2i(4,0)
 var member:=w.spawn("RATTATA",p-Vector2i.RIGHT,"MALE",false,[],true)
 ck(member!="" and w.Trainer.register(w,w.Trainer.PLAYER,10),"native trainer fixture")
 if member=="":quit(1);return
 for i in range(40):w.Relations.contact(w.animals[member],w.Trainer.PLAYER,5,w.minute,true)
 ck(w.Trainer.join(w,w.Trainer.PLAYER,p,member),"actual voluntary join")
 ck(w.Trainer.recall(w,w.Trainer.PLAYER,p,member),"actual recall")
 var bag:Dictionary=w.trainers[w.Trainer.PLAYER].bag.duplicate(true)
 var immutable:Dictionary=w.animals[member].duplicate(true)
 ck(await cross(game,6),"real map boundary step with party")
 ck(game.region_active=="4,3" and game.ecology.animals.has(member),"party on destination")
 if not game.ecology.animals.has(member):quit(1);return
 ck(norm(game.ecology.trainers[w.Trainer.PLAYER].bag)==norm(bag),"bag preserved")
 ck(not S.decode(game.region_dormant[A.ANCHOR]).animals.has(member),"source not duplicate")
 var state:Dictionary=game.snapshot()
 ck(S.validate_envelope(state.regional_world,state.ecology),"regional envelope with party")
 ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(state))),"real scene JSON restore with party")
 ck(await cross(game,4),"real return step with party")
 ck(game.region_active==A.ANCHOR and game.ecology.animals.has(member),"same UID on return")
 if game.ecology.animals.has(member):
  for k in ["species_id","personal_id","iv","ev","moves","hp","exp","hunger","thirst","energy","containment"]:
   ck(norm(game.ecology.animals[member].get(k))==norm(immutable.get(k)),"roundtrip "+k)
 ck(norm(game.ecology.trainers[w.Trainer.PLAYER].bag)==norm(bag),"return bag intact")
 # Remote source/destination never visited. Shortage fixture uses native
 # motor and native fixed ticks, no position teleport or UID cloning.
 var source:=S.create_at_epoch("5,3",game.region_epoch)
 var dest:=S.create_at_epoch("6,3",game.region_epoch)
 var exit_cell:=A.boundary_entry(source,Vector2i.LEFT,0.5)
 var uid:=source.spawn("RATTATA",exit_cell-Vector2i(4,0),"MALE",false,[],true)
 ck(uid!="","remote actor spawned in native fixture")
 if uid=="":quit(1);return
 var actor:Dictionary=source.animals[uid];var old_cell:Vector2i=source.pos(actor.cell)
 actor.hunger=80;source.staggered_ticklist_enabled=false
 for row in source.resources.values():
  if row.kind=="seed":row.stock=0
 ck(M.tick(source,actor),"remote autonomous decision")
 for i in range(12):
  if M.ready(source,actor):break
  var goal:=S.clock(source)+480
  while not S.advance_toward(source,goal,0):pass
 ck(M.ready(source,actor) and source.pos(actor.cell)!=old_cell,"remote actual travel to border")
 var goal:=S.clock(source)
 while not S.advance_toward(dest,goal,0):pass
 while not S.advance_toward(game.ecology,goal,0):pass
 game.region_dormant["5,3"]=S.encode(source.snapshot());game.region_clock_cache["5,3"]=goal
 game.region_dormant["6,3"]=S.encode(dest.snapshot());game.region_clock_cache["6,3"]=goal
 game.pump_region_migration(1.0)
 for i in range(6000):
  if game.region_wild_pending.is_empty():break
  game.pump_wild_transition();await process_frame
 var from:Dictionary=S.decode(game.region_dormant["5,3"]);var to:Dictionary=S.decode(game.region_dormant["6,3"])
 ck(game.region_remote_transfers==1 and not from.animals.has(uid) and to.animals.has(uid),"formal remote-to-remote real commit")
 ck(not game.region_visited.has("5,3") and not game.region_visited.has("6,3"),"unvisited status unchanged")
 state=game.snapshot()
 ck(S.validate_envelope(state.regional_world,state.ecology),"global identity after remote crossing")
 ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(state))),"formal combined reload after remote crossing")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  ck(root.get_texture().get_image().save_png("res://.codex-maker/regional_final_gpu.png")==OK,"actual GPU scene capture")
 game.free()
 print("REGIONAL_LIVE ",checks," failed=",failed)
 quit(0 if failed.is_empty() else 1)
