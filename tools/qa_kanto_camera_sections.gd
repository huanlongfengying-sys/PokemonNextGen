extends SceneTree
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures.append(label)
func run()->void:
 var start:=Time.get_ticks_msec()
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false
 game.ecology_clock_enabled=false
 game.input_enabled=false
 root.add_child(game)
 await process_frame
 if not is_instance_valid(game.ecology_view):
  check(false,"actual formal render initialization"); quit(1); return
 var v=game.ecology_view
 var w=game.ecology
 var terrain:TileMapLayer=v.get_node("Terrain")
 var old_tiles:int=terrain.get_used_cells().size()
 var old_plants:int=v.plants.size()
 var before:Dictionary=w.snapshot()
 print("CAMERA_START ms=",Time.get_ticks_msec()-start," tiles=",old_tiles," plants=",old_plants," all_resources=",w.resources.size()," all_animals=",w.animals.size()," sections=",v.loaded_sections.size())
 check(v.streaming() and old_tiles>0 and old_tiles<10000 and old_tiles<w.map_width*w.map_height/5,"actual formal scene renders only local sections")
 check(old_plants<w.resources.size()/4 and preload("res://tools/qa_formal_founder_policy.gd").valid(w),"offscreen resources absent from scene but population intact")
 var old_cells:Rect2i=v.visual_region()
 check(terrain.get_cell_source_id(v.camera_cells().position)>=0,"visible camera terrain loaded")
 var calls:int=0; var max_calls:int=0
 var scans:int=v.visibility_scans
 start=Time.get_ticks_usec()
 for i in range(60):
  v.embedded_visual_tick(1.0/60.0)
  calls+=v.animation_calls_last
  max_calls=maxi(max_calls,v.animation_calls_last)
 print("CAMERA_RENDER_60_MS ",(Time.get_ticks_usec()-start)/1000.0," animation_calls=",calls," max_per_frame=",max_calls," scans=",v.visibility_scans-scans)
 check(v.visibility_scans-scans<=12 and max_calls<w.animals.size(),"no full population animation or per-frame visibility scan")
 # Move the camera by a legal map transition to a distant region (isolated fixture).
 var distant:=Vector2i(200,160)
 var found:=false
 for y in range(145,175):
  for x in range(195,220):
   var q:=Vector2i(x,y)
   if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):
    distant=q; found=true; break
  if found: break
 check(found and game.load_map(w.region_id(distant),distant,2),"actual distant camera/map transition")
 await process_frame
 v=game.ecology_view
 terrain=v.get_node("Terrain")
 v.embedded_visual_tick(0.2)
 var new_tiles:int=terrain.get_used_cells().size()
 check(new_tiles>0 and new_tiles<10000 and not v.visual_region().intersects(old_cells),"distant sections loaded; original sections absent")
 var all_local:=true
 for id in v.plants:
  if not v.visual_region().grow(2).has_point(w.pos(w.resources[id].cell)): all_local=false
 check(all_local and terrain.get_cell_source_id(old_cells.position)==-1,"old resource and terrain draw objects unloaded")
 # Scroll the real Camera2D within the same live renderer towards an actual founder.
 var resident:Dictionary={}
 for a in w.animals.values():
  if a.alive and w.visible_body(a) and w.region_id(w.pos(a.cell))==game.map_id and w.distance(w.pos(a.cell),distant)>45:
   resident=a; break
 check(not resident.is_empty(),"actual distant resident exists")
 if not resident.is_empty():
  var goal:Vector2i=w.pos(resident.cell)
  game.player.position=game.feet(goal); v.player.position=game.player.position; v.player_cell=goal
  game.camera.force_update_scroll()
  for frame in range(180):
   await process_frame
   v.embedded_visual_tick(1.0/60.0)
   if v.actors.has(resident.uid):break
  v.embedded_visual_tick(0.2)
  check(v.actors.has(resident.uid) and v.animation_calls_last>0,"real on-camera resident loads and animates")
  var active:int=v.actors.size(); var visible_calls:int=0; var high:int=0; var scan0:int=v.visibility_scans
  var t:=Time.get_ticks_usec()
  for i in range(60):
   v.embedded_visual_tick(1.0/60.0); visible_calls+=v.animation_calls_last; high=maxi(high,v.animation_calls_last)
  print("CAMERA_POPULATED_60_MS ",(Time.get_ticks_usec()-t)/1000.0," visible_calls=",visible_calls," max_frame=",high," active=",active," scans=",v.visibility_scans-scan0)
  check(visible_calls>0 and high<w.animals.size() and v.visibility_scans-scan0<=12,"populated camera uses local animations and bounded visibility scans")
  game.player.position=game.feet(distant); v.player.position=game.player.position; v.player_cell=distant
  game.camera.force_update_scroll()
  for frame in range(180):
   await process_frame
   v.embedded_visual_tick(1.0/60.0)
   if not v.actors.has(resident.uid):break
  v.embedded_visual_tick(0.2)
  check(not v.actors.has(resident.uid),"same renderer releases offscreen resident")
 check(w.snapshot()==before,"camera rendering does not mutate ecology world")
 print("CAMERA_END tiles=",new_tiles," plants=",v.plants.size()," sections=",v.loaded_sections.size()," animals=",w.animals.size())
 root.remove_child(game); game.free()
 print("KANTO_CAMERA_SECTIONS failures=",failures)
 quit(0 if failures.is_empty() else 1)
