extends SceneTree
const D=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
 root.add_child(game);await process_frame
 var w=game.ecology
 if w==null or not w.initialized:quit(1);return
 game.set_process(false)
 var start:=Time.get_ticks_msec()
 var checkpoint:=0
 while w.minute<60 and Time.get_ticks_msec()-start<60000:
  w.advance_realtime(1.0)
  if w.minute<checkpoint or w.biology_pending():continue
  checkpoint=w.minute+20
  var c:=D.new()
  c.configure_kanto_test_profile(true);c.formal_predation_enabled=true;c.environment_enabled=true;c.caves_enabled=true;c.rodent_family_enabled=true;c.bird_family_enabled=true;c.spatial_motion_enabled=true;c.size_variation_enabled=true;c.realtime_combat_enabled=true;c.continuous_ground_enabled=true;c.continuous_space_enabled=true
  var raw:Variant=JSON.parse_string(JSON.stringify(w.snapshot()))
  var ok:=c.restore(raw)
  print("RIM_RESTORE_CHECK minute=",w.minute," sub=",w.rt_subtick," duels=",w.duels.size()," result=",ok)
  if not ok:
   for id in w.duels:
    print("RIM_DUEL ",id," actors=",w.duels[id].ids," phase=",w.duels[id].phase)
   root.remove_child(game);game.free();quit(1);return
 root.remove_child(game);game.free();quit(0)
