extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
func _initialize()->void:call_deferred("run")
func run()->void:
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.region_async_enabled=false
 root.add_child(game);await process_frame
 var start:=Time.get_ticks_usec();var fail:Array=[];var goal:=S.clock(game.ecology)+480
 while not S.advance_toward(game.ecology,goal,0):pass
 for i in range(200000):
  game.pump_region_background(0.4)
  if game.region_background_commits>=47:break
  if i%10==0:await process_frame
  if Time.get_ticks_usec()-start>420000000:break
 var pop:int=game.ecology.animals.size();var total_bytes:=0;var states:Dictionary={game.region_active:game.ecology.snapshot()}
 for id in game.region_dormant:
  var state:Variant=S.decode(game.region_dormant[id])
  if not state is Dictionary or S.snapshot_clock(state)!=goal:fail.append("clock "+id);continue
  if not state.animals.values().any(func(a):return a.age>=5):fail.append("age "+id)
  total_bytes+=game.region_dormant[id].length();pop+=state.animals.size();states[id]=state
 if game.region_dormant.size()!=47:fail.append("all 47 dormant")
 if not S.identity_directory(states).get("ok",false):fail.append("global unique identities")
 if game.region_visited.size()!=1:fail.append("visited flags")
 states.clear()
 print("REGION48 first regions=",game.region_dormant.size()+1," population=",pop," commits=",game.region_background_commits," bytes=",total_bytes," sec=",float(Time.get_ticks_usec()-start)/1000000," fail=",fail)
 if fail.is_empty():
  var id:=S.next_remote(game.region_active,game.region_dormant,game.region_epoch,goal,game.region_clock_cache)
  if id!="":fail.append("false clock debt")
  var new_goal:=goal+480
  while not S.advance_toward(game.ecology,new_goal,0):pass
  for i in range(200000):
   game.pump_region_background(0.4)
   if game.region_background_commits>=94:break
   if i%10==0:await process_frame
   if Time.get_ticks_usec()-start>840000000:break
  for k in game.region_dormant:
   if S.snapshot_clock(S.decode(game.region_dormant[k]))!=new_goal:fail.append("second clock "+k)
  if game.region_background_commits!=94:fail.append("94 commits")
  print("REGION48 second commits=",game.region_background_commits," sec=",float(Time.get_ticks_usec()-start)/1000000," fail=",fail)
 var state:Dictionary=game.snapshot()
 if not S.validate_envelope(state.regional_world,state.ecology):fail.append("full 48-region native envelope")
 print("REGION48_RESULT ",fail)
 game.free()
 quit(0 if fail.is_empty() else 1)
