extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
func run():
 var w:=S.create_at_epoch("7,5",720*96)
 if w==null:quit(2);return
 var v=load("res://runtime/ecology/caterpie_lab.tscn").instantiate();v.world=w;v.embedded=true;v.save_enabled=false;v.simulation_enabled=false
 v.render_region=Rect2i(0,0,w.map_width,w.map_height)
 v.player_cell=Vector2i(w.map_width/2,w.map_height/2)
 w.set_meta("presentation_continuous",true);w.set_meta("presentation_pitch",0.74);w.set_meta("presentation_yaw",0.0)
 root.add_child(v);await process_frame
 v.player.position=v.feet(v.player_cell);v.reorient_view();var before:Dictionary=w.snapshot()
 var samples:=0;var bad:=0;var pose_checks:=0;var scope_changes:=0
 for i in range(12):
  w.set_meta("presentation_yaw",float(i)*TAU/12.0);w.set_meta("presentation_pitch",[0.74,0.35,0.12][i%3]);v.player.position=v.feet(v.player_cell)
  v.refresh_sections();v.reproject_orbit_entities()
  var area:Rect2=v.camera_pixel_rect();var cast:Vector2=v.resource_shadow_axis();var base:=H.base_grid(w);var edits:Dictionary=w.totals.get("surface_height_edits",{})
  for id in v.plants:
   if not w.resources.has(id):continue
   var r:Dictionary=w.resources[id];var sprite:Sprite2D=v.plants[id];var n:Node2D=sprite.get_parent();var p:Vector2i=w.pos(r.cell)
   var h:=H.read_height(w,p,base,edits);var expected:=H.plane_project(w,Vector2(p)*32.0)+H.view_anchor(w,Vector2(16,32))-Vector2(0,roundi(H.display_elevation(h)))
   var plain:bool=v.resource_plain_root(r,n)
   if ((n.visible or not plain) and n.position.distance_to(expected)>0.002) or n.visible!=v.resource_in_scope(r,sprite,area,cast,null,expected if plain else null):bad+=1
   samples+=1
  var was:Dictionary={}
  for id in v.plants:was[id]=v.plants[id].get_parent().visible
  v.update_resource_scope(true)
  for id in was:
   if v.plants[id].get_parent().visible!=was[id]:scope_changes+=1
  pose_checks+=1
 var same:bool=w.snapshot()==before
 print("RESOURCE_PROJECTION_RESULT ",JSON.stringify({"poses":pose_checks,"samples":samples,"bad":bad,"scope_changes":scope_changes,"snapshot_same":same,"display":DisplayServer.get_name()}))
 root.remove_child(v);v.free();quit(0 if same and pose_checks==12 and samples>0 and bad==0 and scope_changes==0 else 1)
