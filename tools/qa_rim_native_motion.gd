extends SceneTree
const Spatial=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 if not ClassDB.class_exists("NextGenMotionNative"):
  var status:=GDExtensionManager.load_extension("res://runtime/native/ecology_motion/ecology_motion.gdextension")
  print("NATIVE_LOAD ",status)
 if not ClassDB.class_exists("NextGenMotionNative"):quit(1);return
 var w:=W.new()
 w.configure_kanto_test_profile(true); w.formal_predation_enabled=true; w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true;w.bird_family_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;w.setup()
 if not w.KantoTrialMap.install_founders(w):quit(1);return
 var rng:=RandomNumberGenerator.new();rng.seed=20261206
 var checks:=0;var bad:=0;var before_us:=0;var after_us:=0
 var all_cases:Array=[]
 for a in w.animals.values():
  if not w.visible_body(a):continue
  var f:=Spatial.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Spatial.airborne(a))
  for i in range(4):
   var t:=f+Vector3(rng.randf_range(-40,40),rng.randf_range(-40,40),rng.randf_range(-8,8))
   var entries:=Spatial.sweep_context(w,a,f,t)
   all_cases.append([a,f,t,entries])
 # Deliberately crowded synthetic pure-math cases, including moves that
 # separate overlapping bodies. No actual world state or receipt is altered.
 for i in range(3000):
  var a:Dictionary=w.animals.values()[i%w.animals.size()]
  var f:=Vector3(rng.randf_range(-100,100),rng.randf_range(-100,100),rng.randf_range(-30,30))
  var t:=f+Vector3(rng.randf_range(-60,60),rng.randf_range(-60,60),rng.randf_range(-40,40))
  var entries:Array=[]
  for k in range(i%8+1):
   var bp:=f+Vector3(rng.randf_range(-45,45),rng.randf_range(-45,45),rng.randf_range(-30,30))
   var bt:=bp+Vector3(rng.randf_range(-25,25),rng.randf_range(-25,25),rng.randf_range(-25,25)) if k%2==0 else bp
   var e:=Vector3(rng.randf_range(1,25),rng.randf_range(1,25),rng.randf_range(1,25))
   var other:=Vector3(rng.randf_range(2,30),rng.randf_range(2,45),rng.randf_range(1,1000))
   entries.append([bp,bp,bt,e,other,k%2==0])
  all_cases.append([a,f,t,entries])
 for item in all_cases:
  var time:=Time.get_ticks_usec()
  var expected:=Spatial.script_body_permits(item[0],item[1],item[2],item[3])
  before_us+=Time.get_ticks_usec()-time
  time=Time.get_ticks_usec()
  var native:=Spatial.native_body_permits(item[0],item[1],item[2],item[3],true)
  after_us+=Time.get_ticks_usec()-time
  checks+=1
  if expected!=native:
   bad+=1
   if bad<=5:print("NATIVE_MISMATCH ",checks," expected=",expected," native=",native," case=",item)
  expected=Spatial.projection_permits(item[0],item[1],item[2],item[3])
  native=Spatial.native_body_permits(item[0],item[1],item[2],item[3],false)
  checks+=1
  if expected!=native:
   bad+=1
   if bad<=5:print("NATIVE_PROJECTION_MISMATCH ",checks," expected=",expected," native=",native)
 print("NATIVE_COMPARE checks=",checks," mismatches=",bad," script_ms=",before_us/1000.0," native_ms=",after_us/1000.0," native_loaded=",Spatial.native_available())
 quit(0 if bad==0 and checks>=6000 else 1)
