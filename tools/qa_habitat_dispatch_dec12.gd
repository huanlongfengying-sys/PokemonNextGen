extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
func _initialize():call_deferred("run")
func run():
 var id:="7,5"
 var a:=S.create_at_epoch(id,360*96)
 if a==null:quit(2);return
 var baseline:Dictionary=JSON.parse_string(JSON.stringify(a.snapshot()))
 a=S.restore_native(id,baseline)
 var b:=S.restore_native(id,baseline)
 if b==null:quit(2);return
 for w in [a,b]:
  w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
  O.admit(w)
 b.habitat_dispatch_enabled=false
 var equal:=true;var mismatch:=[]
 var ta:=0;var tb:=0
 for i in range(16):
  var t:=Time.get_ticks_usec();a.tick();ta+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();b.tick();tb+=Time.get_ticks_usec()-t
  var x:=JSON.stringify(a.snapshot(),"",true);var y:=JSON.stringify(b.snapshot(),"",true)
  if x!=y:
   # Canonical JSON numeric roundtrip normalizes native int/float fields.
   var xx:Dictionary=JSON.parse_string(x);var yy:Dictionary=JSON.parse_string(y)
   if xx!=yy:
    equal=false;mismatch.append([i,xx.keys().filter(func(k):return xx[k]!=yy.get(k))])
    if mismatch.size()==1:
     print("FIRST_EVENT_DIFF ",JSON.stringify(xx.events.filter(func(e):return e not in yy.events).slice(0,3))," VS ",JSON.stringify(yy.events.filter(func(e):return e not in xx.events).slice(0,3)))
 print("HABITAT_DISPATCH ",JSON.stringify({"equal":equal,"mismatch":mismatch,"skips":a.habitat_dispatch_skips,"reference_scans":b.habitat_dispatch_scans,"actual_scans":a.habitat_dispatch_scans,"reference_ms":tb/1000.0,"actual_ms":ta/1000.0,"population":a.total_population(),"restore":S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))!=null}))
 quit(0 if equal and a.habitat_dispatch_skips>0 and a.habitat_dispatch_scans<b.habitat_dispatch_scans else 1)

