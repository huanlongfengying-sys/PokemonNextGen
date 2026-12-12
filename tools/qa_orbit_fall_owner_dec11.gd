extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_terrain.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func _initialize():call_deferred("run")
func run():
 var w:=S.model(S.Atlas.ANCHOR);w.setup();w.minute=720
 var p:=Vector2i(-1,-1);var direction:=Vector2i.ZERO;var bank:=Vector2i(-1,-1)
 for value in w.water_cells.values():
  var q:Vector2i=w.pos(value);var d:=T.fall_direction(w,q)
  if d==Vector2i.ZERO:continue
  for dy in range(-8,9):
   for dx in range(-8,9):
    var b:=q+Vector2i(dx,dy)
    if w.inside(b) and w.walkable(b):bank=b;break
   if bank.x>=0:break
  if bank.x>=0:p=q;direction=d;break
 if p.x<0:quit(2);return
 w.set_meta("presentation_continuous",true);w.set_meta("presentation_yaw",PI/2.0-Vector2(direction).angle());w.set_meta("presentation_pitch",0.74)
 var v=load("res://runtime/ecology/caterpie_lab.tscn").instantiate();v.world=w;v.embedded=true;v.save_enabled=false;v.simulation_enabled=false;v.player_cell=bank;v.render_region=Rect2i(0,0,w.map_width,w.map_height)
 root.add_child(v);await process_frame
 v.player.position=v.feet(bank);v.reorient_view();v.sync_water_state();v.sync_orbit_mesh()
 var before:Dictionary=w.snapshot()
 var k:=Vector2i(floori(float(p.x)/v.SECTION_SIZE),floori(float(p.y)/v.SECTION_SIZE))
 var faces:=0;var vertices:=0
 for node in v.orbit_mesh.chunks.get(k,[]):
  if node.texture!=v.texture("height_waterfall") or node.get_meta("face_direction",Vector2.ZERO)!=Vector2(direction):continue
  if not node.visible:continue
  var arrays:Array=node.get_meta("orbit_mesh_arrays",[])
  if arrays.is_empty():continue
  faces+=1;vertices+=arrays[Mesh.ARRAY_VERTEX].size()
 var candidates:Dictionary=v.waterfall_candidates.duplicate()
 for i in range(8):v.sync_waterfall_visibility()
 var ok:bool=candidates.has(p) and faces>0 and vertices>0 and v.height_waterfall_layer.get_used_cells().is_empty() and v.waterfall_specs.is_empty() and candidates==v.waterfall_candidates and before==w.snapshot()
 print("ORBIT_FALL_OWNER ",JSON.stringify({"ok":ok,"cell":str(p),"direction":str(direction),"faces":faces,"vertices":vertices,"fallback_tiles":v.height_waterfall_layer.get_used_cells().size(),"fallback_specs":v.waterfall_specs.size(),"snapshot_same":before==w.snapshot(),"display":DisplayServer.get_name()}))
 root.remove_child(v);v.free();quit(0 if ok else 1)

