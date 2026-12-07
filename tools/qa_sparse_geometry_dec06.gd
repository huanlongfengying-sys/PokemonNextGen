extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
 root.add_child(game);await process_frame
 if game.ecology==null:quit(1);return
 var w=game.ecology
 var data:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
 var old_us:=0;var new_us:=0;var checked:=0
 for id in [game.region_active,"8,3","-1,3"]:
  if id!=game.region_active:
   var gen:=S.create_at_epoch(id,0)
   if gen==null:quit(1);return
   data=JSON.parse_string(JSON.stringify(gen.snapshot()))
  var a:=S.model(id);var b:=S.model(id)
  a.set_meta("exact_sparse_geometry",false)
  var t:=Time.get_ticks_usec()
  if not a.restore(data):print("OLD_RESTORE_FAILED ",id);quit(1);return
  old_us+=Time.get_ticks_usec()-t;t=Time.get_ticks_usec()
  if not b.restore(data):print("NEW_RESTORE_FAILED ",id);quit(1);return
  new_us+=Time.get_ticks_usec()-t
  if a.snapshot()!=b.snapshot() or a.banks!=b.banks or a.cell_index!=b.cell_index or a.resource_sections!=b.resource_sections:print("STATE_DIFF ",id);quit(1);return
  for y in range(a.map_height):
   for x in range(a.map_width):
    var p:=Vector2i(x,y)
    if a.ground_path.is_point_solid(p)!=b.ground_path.is_point_solid(p):print("GEOMETRY_DIFF ",id," ",p);quit(1);return
    checked+=1
  # Verify a previously solid cell is cleared after a rebuild.
  var found:=false
  for p in b.cell_index:
   if b.ground_path.is_point_solid(p) and not b.water_cells.has(b.key(p)):
    b.resources.erase(b.cell_index[p]);b._rebuild_geometry()
    if b.walkable(p) and b.ground_path.is_point_solid(p):print("STALE_SOLID");quit(1);return
    found=true;break
  if not found:print("NO_SOLID");quit(1);return
 print("SPARSE_GEOMETRY_EXACT cells=",checked," old_restore_ms=",old_us/1000.0," new_restore_ms=",new_us/1000.0)
 root.remove_child(game);game.free();quit(0)
