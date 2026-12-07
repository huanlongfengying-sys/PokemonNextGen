extends SceneTree
const World=preload("res://runtime/ecology/caterpie_world.gd")
const Formal=preload("res://runtime/formal_ecology.gd")
const Ordinary=preload("res://runtime/overworld.gd")
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures.append(label)
func make_world()->RefCounted:
 var w=World.new()
 w.spatial_motion_enabled=true
 w.size_variation_enabled=true
 w.realtime_combat_enabled=true
 w.continuous_ground_enabled=true
 w.continuous_space_enabled=true
 w.setup(20261205)
 return w
func steps(w)->int:
 return int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)
func run()->void:
 var formal=Formal.new()
 var ordinary=Ordinary.new()
 formal.autosave_enabled=false
 ordinary.autosave_enabled=false
 formal.ecology=make_world()
 ordinary.ecology=make_world()
 check(formal.ecology.initialized and ordinary.ecology.initialized,"actual native worlds initialized")
 check(formal.ecology_time_multiplier==10.0 and ordinary.ecology_time_multiplier==1.0,"formal x10 only; ordinary unchanged")
 var fa:=steps(formal.ecology)
 var oa:=steps(ordinary.ecology)
 for i in range(8):
  formal._process(0.1)
  ordinary._process(0.1)
 var fd:=steps(formal.ecology)-fa
 var od:=steps(ordinary.ecology)-oa
 print("CLOCK_STEPS formal=",fd," ordinary=",od," minute=",formal.ecology.minute)
 check(fd==480 and od==48 and fd==od*10,"same real interval executes tenfold native fixed steps")
 check(formal.ecology.minute==5 and ordinary.ecology.minute==0,"native ecological minute boundary advanced")
 check(formal.step_duration==ordinary.step_duration,"player step duration unchanged")
 formal.ecology_clock_enabled=false
 var before:=steps(formal.ecology)
 formal._process(0.1)
 check(steps(formal.ecology)==before,"clock disabled still respected")
 formal.free(); ordinary.free()
 print("FORMAL_ECOLOGY_10X failures=",failures.size())
 quit(0 if failures.is_empty() else 1)
