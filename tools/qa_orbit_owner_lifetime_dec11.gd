extends SceneTree
const D=preload("res://runtime/ecology/ecology_orbit_depth.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func motion_state(v,n:Node2D)->Array:
 var out:Array=[n.position,n.z_index]
 for k in ["physical_height","render_elevation","render_world_point","target_position","target_height","rt_phase","rt_stun","rt_phased","rt_program","rt_travel","rt_life_walk"]:
  out.append(n.get_meta(k,null) if n.has_meta(k) else null)
 return out
func run():
 var owner:=Node2D.new();root.add_child(owner)
 var d:=D.new();owner.add_child(d)
 var n:=Sprite2D.new();owner.add_child(n);n.visibility_layer=5
 var id:=n.get_instance_id()
 d.suppress(n);d.finish_frame()
 ck(d.suppressed.has(id) and n.visibility_layer==D.MASK and d.proxies.is_empty(),"volume donor hidden without proxy")
 d.seen.clear();d.suppress(n);d.finish_frame()
 ck(d.suppressed.has(id) and n.visibility_layer==D.MASK,"same volume remains hidden after next frame")
 d.seen.clear();d.finish_frame()
 ck(not d.suppressed.has(id) and n.visibility_layer==5,"retired volume donor restores original layer")
 for i in range(128):
  var s:=Sprite2D.new();owner.add_child(s);d.suppress(s);s.free();d.finish_frame()
 ck(d.suppressed.is_empty(),"destroyed donor records removed without retained references")
 d.suppress(n);d.finish_frame();d.seen[id]=true;d.finish_frame()
 ck(d.suppressed.has(id) and n.visibility_layer==D.MASK,"unchanged static terrain cache retains suppression")
 d.seen.clear();d.finish_frame()
 ck(n.visibility_layer==5 and d.suppressed.is_empty(),"static terrain out of scope restores original layer")
 owner.free()
 var w:=S.create_at_epoch("7,5",720*96)
 if w==null:quit(2);return
 var v=load("res://runtime/ecology/caterpie_lab.tscn").instantiate();v.world=w;v.embedded=true;v.save_enabled=false;v.simulation_enabled=false
 v.render_region=Rect2i(0,0,w.map_width,w.map_height)
 var chosen:Dictionary={};var point:=Vector2i.ZERO
 for a in w.animals.values():
  if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a) or w.Profiles.air_support(a):continue
  for dir in w.DIRS:
   if w.Motor.queue_ground(w,a,w.pos(a.cell)+dir,"crawl"):chosen=a;point=w.pos(a.cell);break
  if not chosen.is_empty():break
 if chosen.is_empty():quit(2);return
 v.player_cell=point
 w.set_meta("presentation_continuous",true);w.set_meta("presentation_pitch",0.74);w.set_meta("presentation_yaw",0.0)
 root.add_child(v);await process_frame
 v.player.position=v.feet(point);v.reorient_view()
 var before:Dictionary=w.snapshot();var tested:=0;var bad:=0
 for i in range(12):
  w.set_meta("presentation_yaw",float(i)*TAU/12.0);w.set_meta("presentation_pitch",[0.74,0.35,0.12][i%3])
  v.player.position=v.feet(point);v.refresh_sections();v.reproject_orbit_entities()
  if not v.actors.has(chosen.uid):continue
  var actor:Node2D=v.actors[chosen.uid];var first:=motion_state(v,actor)
  v.sync_realtime_actors(true);v.orbit_depth_actors()
  if not v.actors.has(chosen.uid) or motion_state(v,v.actors[chosen.uid])!=first:
   if bad==0:print("POSE_DIFF ",first," -> ",motion_state(v,v.actors[chosen.uid]) if v.actors.has(chosen.uid) else [])
   bad+=1
  tested+=1
 ck(tested==12 and bad==0,"actual queued moving body pose matches duplicate reference pass across 12 views")
 ck(w.snapshot()==before,"world unchanged by ownership and pose presentation")
 print("ORBIT_OWNER_LIFETIME ",JSON.stringify({"checks":checks,"failures":failures,"poses":tested,"bad":bad}))
 root.remove_child(v);v.free();quit(0 if failures.is_empty() else 1)

