extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func check_pair(a:S.W,b:S.W,steps:int,tier:int)->bool:
 var goal:=S.clock(a)+steps
 var t:=Time.get_ticks_usec()
 while not S.advance_toward(a,goal,0):pass
 var old:=Time.get_ticks_usec()-t;t=Time.get_ticks_usec()
 while not S.advance_remote_toward(b,goal,0,tier):pass
 var new:=Time.get_ticks_usec()-t
 if a.snapshot()!=b.snapshot():
  var aa:=a.snapshot();var bb:=b.snapshot()
  for k in aa:
   if aa[k]!=bb.get(k):
    print("SPAN_DIFF ",k)
    if k=="animals":
     for uid in aa.animals:
      if aa.animals[uid]!=bb.animals.get(uid):
       for f in aa.animals[uid]:
        if aa.animals[uid][f]!=bb.animals[uid].get(f):print("ACTOR_DIFF ",uid," ",f," ",aa.animals[uid][f]," ",bb.animals[uid].get(f))
       break
  return false
 print("SPAN_PAIR steps=",steps," tier=",tier," population=",a.animals.size()," batched=",b.remote_event_steps," actor_steps=",b.remote_event_actor_steps," old_ms=",old/1000.0," new_ms=",new/1000.0)
 return true
func run()->void:
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
 root.add_child(game);await process_frame
 if game.ecology==null:quit(1);return
 var id:="8,3";var origin:=S.create_at_epoch(id,0)
 if origin==null:quit(1);return
 var found:=false
 for a in origin.animals.values():
  if not origin.Profiles.mobile(a) or origin.Profiles.aquatic_resident(a) or not origin.Motor.ground_actor(a):continue
  for d in origin.DIRS:
   if origin.Motor.queue_ground(origin,a,origin.pos(a.cell)+d,"crawl"):
    if not origin.Motor.remote_motion_plan(origin,a,4).is_empty():
     found=true;break
    a.erase("rt_walk")
  if found:break
 if not found:print("NO_LEGAL_WALK");quit(1);return
 var data:Dictionary=JSON.parse_string(JSON.stringify(origin.snapshot()))
 var a:=S.restore_native(id,data);var b:=S.restore_native(id,data)
 if a==null or b==null:quit(1);return
 if not check_pair(a,b,4,2) or b.remote_event_steps<2:print("NO_EVENT_SPAN");quit(1);return
 for i in range(4):
  if not check_pair(a,b,480,2):quit(1);return
 var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))
 if restored==null:print("SPAN_RESTORE_FAIL");quit(1);return
 print("REMOTE_EVENT_ACCEPTANCE tier0=",S.remote_tier("3,3","4,3")," tier1=",S.remote_tier("3,3","5,3")," tier2=",S.remote_tier("3,3","8,3"))
 root.remove_child(game);game.free();quit(0)
