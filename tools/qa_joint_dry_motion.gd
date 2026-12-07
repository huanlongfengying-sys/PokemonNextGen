extends SceneTree
# In-memory differential test. Never touches the official save.
const Model=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void: call_deferred("run")
func make()->Model:
 var w:=Model.new(); w.configure_kanto_test_profile(true); w.formal_predation_enabled=true; w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; return w
func run()->void:
 var w:=make(); w.setup()
 if not w.KantoTrialMap.install_founders(w): quit(1); return
 var ground:=0; var air:=0
 for a in w.animals.values():
  if not w.Profiles.mobile(a) or a.attached!="" or a.has("underground"): continue
  if w.Profiles.flies(a) and air<16:
   var p:=w.pos(a.cell)
   if w.Motor.queue_space(w,a,Vector3(p.x*32.0,p.y*32.0,36.0),p,0,true,"fly"): air+=1
  elif ground<32:
   for d in w.DIRS:
    var p:=w.pos(a.cell)+d
    if w.walkable(p) and w.Motor.queue_ground(w,a,p,"seek_play"):
     ground+=1; break
  if ground>=32 and air>=16: break
 var s:=JSON.parse_string(JSON.stringify(w.snapshot())) as Dictionary
 var a:=make(); var b:=make()
 if not a.restore(s.duplicate(true)) or not b.restore(s.duplicate(true)): print("MIXED_RESTORE_FAIL"); quit(1);return
 a.exact_grid_reuse_enabled=false; b.exact_grid_reuse_enabled=true
 var t:=Time.get_ticks_usec(); a.advance_realtime(1.0); var old:=Time.get_ticks_usec()-t
 t=Time.get_ticks_usec(); b.advance_realtime(1.0); var new:=Time.get_ticks_usec()-t
 var exact:bool=a.snapshot()==b.snapshot() and a.rt_subtick==b.rt_subtick
 print("JOINT_DRY_DIFF ground=",ground," air=",air," exact=",exact," baseline_ms=",old/1000.0," optimized_ms=",new/1000.0)
 quit(0 if exact and air>=1 and ground>=12 else 1)