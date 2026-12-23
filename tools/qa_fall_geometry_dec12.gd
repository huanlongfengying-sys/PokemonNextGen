extends SceneTree
const T=preload("res://runtime/ecology/ecology_terrain.gd")
func _initialize():call_deferred("run")
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.orbit_set_pose(0.0,0.74)
 for i in range(4):await process_frame
 g.set_process(false);g.set_physics_process(false)
 var v=g.ecology_view;var w=g.ecology
 var fresh:Array=[]
 for k in w.water_cells:
  var p:Vector2i=w.pos(w.water_cells[k])
  if w.Entities.Basins.medium(w,p)=="fresh":fresh.append(k)
  if fresh.size()>=3:break
 if fresh.size()<3:g.free();quit(2);return
 var fails:=0;var sparse_us:=0;var full_us:=0;var sparse_visits:=0;var full_visits:=0;var fall_visits:=[0,0];var fall_us:=[0,0]
 for i in range(4):
  var e:Dictionary=w.Entities.Basins.at(w,w.pos(w.water_cells[fresh[0]])).environment
  var e2:Dictionary=w.Entities.Basins.at(w,w.pos(w.water_cells[fresh[1]])).environment
  if not e.has("frozen"):e.frozen={}
  if not e2.has("contaminated"):e2.contaminated={}
  match i:
   0:e.frozen[fresh[0]]=w.minute+10;e2.contaminated[fresh[1]]=w.minute+10;w.AmbientTransport.add(w,w.pos(w.water_cells[fresh[2]]),"solute",100)
   1:w.minute+=15
   2:w.AmbientTransport.add(w,w.pos(w.water_cells[fresh[2]]),"solute",-100)
   3:pass
  v.sparse_water_render_enabled=true;v.exact_fall_geometry_enabled=true;v.rendered_water_height_revision=-1;v.sync_water_state()
  var f:int=v.water_render_fall_visits;var ft:=Time.get_ticks_usec();v.sync_water_state();fall_us[1]+=Time.get_ticks_usec()-ft;fall_visits[1]+=v.water_render_fall_visits-f
  var n:int=v.water_render_cell_visits;var t:=Time.get_ticks_usec();v.sync_water_state()
  sparse_us+=Time.get_ticks_usec()-t;sparse_visits+=v.water_render_cell_visits-n
  var candidate:Dictionary=v.native_ground_specs.duplicate();var falls:Dictionary=v.waterfall_candidates.duplicate()
  v.sparse_water_render_enabled=true;v.exact_fall_geometry_enabled=false;v.rendered_water_height_revision=-1;v.sync_water_state()
  f=v.water_render_fall_visits;ft=Time.get_ticks_usec();v.sync_water_state();fall_us[0]+=Time.get_ticks_usec()-ft;fall_visits[0]+=v.water_render_fall_visits-f
  v.sparse_water_render_enabled=false
  n=v.water_render_cell_visits;t=Time.get_ticks_usec();v.sync_water_state()
  full_us+=Time.get_ticks_usec()-t;full_visits+=v.water_render_cell_visits-n
  if candidate!=v.native_ground_specs or falls!=v.waterfall_candidates:fails+=1
  print("WATER_DELTA_CASE ",i," equal ",candidate==v.native_ground_specs and falls==v.waterfall_candidates)
 print("WATER_DELTA_RESULT ",JSON.stringify({"failures":fails,"sparse_visits":sparse_visits,"full_visits":full_visits,"sparse_us":sparse_us,"full_us":full_us,"water_cells":w.water_cells.size(),"fall_visits":fall_visits,"fall_us":fall_us}))
 root.remove_child(g);g.free();quit(0 if fails==0 and fall_visits[1]<fall_visits[0] else 1)

