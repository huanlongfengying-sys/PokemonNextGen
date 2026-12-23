extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func row_state(d)->Dictionary:
 var out:Dictionary={}
 for id in d.resident_resource_ids:
  var row:Dictionary=d.resident_resource_rows[d.resident_resource_ids[id]]
  out[id]=[row.vertices,row.uv,row.tint,row.params.get("billboard_origin"),row.params.get("billboard_anchor"),row.resident_active]
 return out
func donor_state(v)->Dictionary:
 var out:Dictionary={}
 for id in v.plants:
  var s:Sprite2D=v.plants[id];var n:Node2D=s.get_parent()
  out[id]=[n.transform,n.visible,n.get_parent().name,s.texture,s.transform,s.visible,s.modulate,s.self_modulate,s.region_enabled,s.region_rect,s.frame_coords,s.hframes,s.vframes,n.z_index]
 return out
func direct_donor_proof():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.input_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 g.orbit_set_pose(0.0,0.74)
 g.set_process(false);g.set_physics_process(false)
 var v=g.ecology_view;var w=g.ecology
 var before:Dictionary=w.snapshot();var ref:Dictionary={};var times:Array=[];var same:=true
 for mode in [false,true]:
  for s in v.plants.values():s.get_parent().free()
  v.plants.clear();v.tree_geometry.clear();v.resource_admitted.clear();v.resource_local.clear();v.resident_resource_stamp.clear();v.resource_gpu_dirty.clear()
  v.direct_parked_donors_enabled=mode
  var t:=Time.get_ticks_usec();v.make_resources();times.append(Time.get_ticks_usec()-t)
  var got:=donor_state(v)
  if not mode:ref=got
  else:same=ref==got
 var result:Dictionary={"donors":ref.size(),"direct":v.direct_parked_donor_count,"same":same,"times_us":times,"snapshot_same":before==w.snapshot()}
 print("DIRECT_DONOR_PROOF ",JSON.stringify(result))
 root.remove_child(g);g.free();quit(0 if same and result.snapshot_same and result.direct>0 else 1)
func run():
 if "--direct-donor-proof" in OS.get_cmdline_user_args():await direct_donor_proof();return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.orbit_set_pose(0.0,0.74)
 g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(6):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var w=g.ecology;var v=g.ecology_view;var d=g.native_orbit_depth
 var origin:int=w.presentation_topology_revision
 var old_make_full:int=v.resource_make_full_scans
 var old_make_delta:int=v.resource_make_delta_visits
 var no_missing:=true
 for pose in [0.0,0.8,1.6,2.4]:
  g.orbit_set_pose(pose,0.74,true);v.embedded_visual_tick(0.0);d.sync()
  for r in v.visible_resources():
   if r.kind!="water" and not v.plants.has(r.id):no_missing=false

 var errors:=[0,0];var samples:=[0,0];var times:=[0,0];var state_errors:=0;var row_errors:=0
 var noops:=0;var old_full:int=d.resident_full_reconciles;var old_dirty:int=d.resident_dirty_updates
 # No geometry change: physics rebuild is real, renderer should do no
 # full reconcile. Force old path with its original navigation epoch.
 for i in range(6):
  w._rebuild_geometry()
  if w.presentation_topology_revision==origin:noops+=1
  var before:Dictionary=w.snapshot()
  d.profile_enabled=true
  v.presentation_topology_enabled=true;d.resident_topology_delta_enabled=true
  var t:=Time.get_ticks_usec();d.sync();times[1]+=Time.get_ticks_usec()-t
  var candidate:Dictionary=row_state(d);var a:=await capture(d)
  v.presentation_topology_enabled=false;d.resident_topology_delta_enabled=false
  t=Time.get_ticks_usec();d.sync();times[0]+=Time.get_ticks_usec()-t
  var b:=await capture(d)
  if candidate!=row_state(d):row_errors+=1
  for j in range(2):
   for y in range(0,b[j].get_height(),4):
    for x in range(0,b[j].get_width(),4):
     var c:Color=a[j].get_pixel(x,y);var e:Color=b[j].get_pixel(x,y);samples[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:errors[j]+=1
  if before!=w.snapshot():state_errors+=1
  v.presentation_topology_enabled=true;d.resident_topology_delta_enabled=true
  d.resident_resource_stamp=v.resource_membership_stamp()
 # Real topology additions and removals; no global redraw allowed.
 var at:Vector2i=g.cell
 var id:="qa:resident:topology"
 w.add_resource(id,"flower",at,4)
 var added:int=w.presentation_topology_revision
 v.make_resources();d.sync()
 var add_ok:bool=v.plants.has(id) and d.resident_resource_ids.has(id) and added>origin
 var make_delta_ok:bool=v.resource_make_full_scans==old_make_full and v.resource_make_delta_visits>old_make_delta and no_missing
 # Moving an existing donor, without increasing the entity count,
 # must also update its native physical origin.
 w.resources[id].cell=w.xy(at+Vector2i.RIGHT)
 w._rebuild_geometry()
 v.resource_scope_stamp.clear();v.update_resource_scope(true);d.sync()
 var moved:Dictionary=d.resident_resource_rows[d.resident_resource_ids[id]]
 var move_ok:bool=Vector2(moved.params.billboard_origin.x,moved.params.billboard_origin.y)==Vector2(at+Vector2i.RIGHT)*32.0 and w.presentation_topology_revision>added
 var moved_revision:int=w.presentation_topology_revision
 w.resources[id]=w.resources[id].duplicate(true)
 w._rebuild_geometry()
 var replace_ok:bool=w.presentation_topology_revision>moved_revision and w.presentation_changes_since(moved_revision).has(id)
 v.update_resource_scope(true);d.sync()
 w.resources.erase(id);w._rebuild_geometry()
 v.prune_far_resources();d.sync()
 var remove_ok:bool=not v.plants.has(id) and not d.resident_resource_ids.has(id) and w.presentation_topology_revision>added
 print("PRESENTATION_TOPOLOGY_AB ",JSON.stringify({"noops":noops,"errors":errors,"samples":samples,"state_errors":state_errors,"row_errors":row_errors,"times_us":times,"addition":add_ok,"make_delta":make_delta_ok,"make_delta_visits":v.resource_make_delta_visits-old_make_delta,"all_local_donors":no_missing,"removal":remove_ok,"move":move_ok,"replacement":replace_ok,"delta_visits":d.resident_topology_delta_visits,"full_reconciles":d.resident_full_reconciles-old_full,"dirty_updates":d.resident_dirty_updates-old_dirty}))
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if noops==6 and errors==[0,0] and row_errors==0 and state_errors==0 and make_delta_ok and add_ok and remove_ok and move_ok and replace_ok and times[1]<times[0] else 1)

