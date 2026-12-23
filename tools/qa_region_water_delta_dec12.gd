extends SceneTree
const T=preload("res://runtime/ecology/ecology_terrain.gd")
func _initialize():call_deferred("run")
func water_state(v)->Dictionary:
 if v.direct_terrain_active():return v.native_ground_specs.duplicate()
 var layer:TileMapLayer=v.get_node("Terrain");var out:Dictionary={}
 for p in layer.get_used_cells():out[p]=[layer.get_cell_source_id(p),layer.get_cell_atlas_coords(p),layer.get_cell_alternative_tile(p)]
 return out
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 var flat:bool="--flat" in OS.get_cmdline_user_args()
 if flat:g.input_enabled=false
 root.add_child(g);await process_frame
 if not flat:g.orbit_set_pose(0.0,0.74)
 for i in range(4):await process_frame
 g.set_process(false);g.set_physics_process(false)
 var v=g.ecology_view;var w=g.ecology
 if "--scope-change" in OS.get_cmdline_user_args():
  var original:Rect2i=v.terrain_region();var layer:TileMapLayer=v.get_node("Terrain")
  var center:Vector2i=original.get_center()
  for k in w.water_cells:
   var p:Vector2i=w.pos(w.water_cells[k])
   if p.x>24 and p.y>24 and p.x<w.map_width-24 and p.y<w.map_height-24:center=p;break
  var area:=Rect2i(center-Vector2i(20,20),Vector2i(40,40))
  var reference:=0;var candidate:=0;var failures:=0;var tests:=0
  for offset in [Vector2i(0,0),Vector2i(4,0),Vector2i(8,4),Vector2i(2,8),Vector2i(0,0)]:
   var prior:=area
   var next:=Rect2i(area.position+offset,area.size)
   v.water_render_scope=Rect2i();v.water_refresh_keys(layer,prior)
   var keys:Array=v.water_refresh_keys(layer,next)
   var fall:Dictionary=v.water_render_fall_sites.duplicate()
   v.water_render_scope=Rect2i()
   var all:Array=v.water_refresh_keys(layer,next)
   if fall!=v.water_render_fall_sites:failures+=1
   var expected:Array=[]
   for k in all:
    if not prior.has_point(w.pos(w.water_cells[k])):expected.append(k)
   keys.sort();expected.sort()
   if keys!=expected:failures+=1
   candidate+=keys.size();reference+=all.size();tests+=1
  print("WATER_SCOPE_PROOF ",JSON.stringify({"tests":tests,"failures":failures,"candidate_visits":candidate,"full_visits":reference}))
  root.remove_child(g);g.free();quit(0 if failures==0 and candidate<reference else 1);return
 var fresh:Array=[]
 for k in w.water_cells:
  var p:Vector2i=w.pos(w.water_cells[k])
  if v.terrain_region().has_point(p) and w.Entities.Basins.medium(w,p)=="fresh":fresh.append(k)
  if fresh.size()>=3:break
 if fresh.size()<3:g.free();quit(2);return
 var fails:=0;var sparse_us:=0;var full_us:=0;var sparse_visits:=0;var full_visits:=0
 for i in range(6):
  var e:Dictionary=w.Entities.Basins.at(w,w.pos(w.water_cells[fresh[0]])).environment
  var e2:Dictionary=w.Entities.Basins.at(w,w.pos(w.water_cells[fresh[1]])).environment
  if not e.has("frozen"):e.frozen={}
  if not e2.has("contaminated"):e2.contaminated={}
  match i:
   0:e.frozen[fresh[0]]=w.minute+10;e2.contaminated[fresh[1]]=w.minute+10;w.AmbientTransport.add(w,w.pos(w.water_cells[fresh[2]]),"solute",100)
   1:w.minute+=15
   2:w.AmbientTransport.add(w,w.pos(w.water_cells[fresh[2]]),"solute",-100)
   3:e.frozen[fresh[0]]=w.minute+20
   4:e.frozen.erase(fresh[0]);e.contaminated[fresh[0]]=w.minute+20
   5:pass
  v.sparse_water_render_enabled=true
  var n:int=v.water_render_cell_visits;var t:=Time.get_ticks_usec();v.sync_water_state()
  sparse_us+=Time.get_ticks_usec()-t;sparse_visits+=v.water_render_cell_visits-n
  if i==5:
   n=v.water_render_cell_visits;v.sync_water_state()
   if v.water_render_cell_visits!=n:fails+=1;print("unchanged water revisited")
  var candidate:Dictionary=water_state(v);var falls:Dictionary=v.waterfall_candidates.duplicate()
  v.sparse_water_render_enabled=false
  n=v.water_render_cell_visits;t=Time.get_ticks_usec();v.sync_water_state()
  full_us+=Time.get_ticks_usec()-t;full_visits+=v.water_render_cell_visits-n
  if candidate!=water_state(v) or falls!=v.waterfall_candidates:fails+=1
  print("WATER_DELTA_CASE ",i," equal ",candidate==water_state(v) and falls==v.waterfall_candidates)
  # Restore the candidate cache before the next environmental change.
  v.sparse_water_render_enabled=true;v.sync_water_state()
 var steady:Array=[]
 for mode in [false,true]:
  v.sparse_water_render_enabled=mode;v.sync_water_state()
  var n:int=v.water_render_cell_visits;var t:=Time.get_ticks_usec()
  for i in range(20):v.sync_water_state()
  steady.append({"sparse":mode,"us":Time.get_ticks_usec()-t,"visits":v.water_render_cell_visits-n})
 print("WATER_STEADY_AB ",JSON.stringify(steady))
 if steady[1].visits!=0:fails+=1
 print("WATER_DELTA_RESULT ",JSON.stringify({"failures":fails,"sparse_visits":sparse_visits,"full_visits":full_visits,"sparse_us":sparse_us,"full_us":full_us,"water_cells":w.water_cells.size()}))
 root.remove_child(g);g.free();quit(0 if fails==0 and sparse_visits<full_visits else 1)

