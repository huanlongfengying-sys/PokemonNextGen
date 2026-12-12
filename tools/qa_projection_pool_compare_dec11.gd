extends SceneTree
func _initialize():call_deferred("run")
func legacy(v)->void:
 var area:Rect2=v.camera_pixel_rect()
 for uid in v.actors.keys():
  if not v.world.animals.has(uid) or not v.world.visible_body(v.world.animals[uid]) or not v.actor_visible(v.world.animals[uid],area):v.release_actor(uid)
 for a in v.world.animals.values():
  if v.world.visible_body(a) and not v.actors.has(a.uid) and v.actor_visible(a,area):
   v.sync_actors(false,true);break
func run():
 var results:Array=[]
 for mode in ["legacy","current","current_scroll"]:
  var v=load("res://runtime/ecology/caterpie_lab.tscn").instantiate();v.simulation_enabled=false;v.save_enabled=false;root.add_child(v);await process_frame
  var id:String="wild:caterpie:000001";var n:Node2D=v.actors[id];var orig:Vector2=v.player.position;var before:Dictionary=v.world.snapshot()
  v.player.position=Vector2(1950,1450)
  if mode=="current_scroll":v.camera.force_update_scroll()
  if mode=="legacy":legacy(v)
  else:v.refresh_actor_visibility()
  var row:Dictionary={"mode":mode,"camera":str(v.camera_pixel_rect()),"target_retained":v.actors.has(id),"node_pooled":v.actor_pool.has(n),"node_visible":n.visible,"ids":v.actors.keys()}
  row.ids.sort()
  v.player.position=orig
  if mode=="current_scroll":v.camera.force_update_scroll()
  if mode=="legacy":legacy(v)
  else:v.refresh_actor_visibility()
  row.restored=v.actors.has(id);row.same=v.world.snapshot()==before
  results.append(row);root.remove_child(v);v.free();await process_frame
 print("POOL_COMPARE ",JSON.stringify(results))
 quit(0 if results[0].target_retained==results[1].target_retained and results[0].node_pooled==results[1].node_pooled and results[0].ids==results[1].ids and results[2].restored and not results[2].target_retained and results[2].same else 1)
