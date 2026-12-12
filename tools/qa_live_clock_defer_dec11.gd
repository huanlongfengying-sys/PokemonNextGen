extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
class Driver extends "res://runtime/overworld.gd":
 func _ready():pass
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func run():
 var w:=S.create_at_epoch("7,5",720*96)
 if w==null:quit(2);return
 var d:=Driver.new();d.ecology=w;d.autosave_enabled=false;d.ecology_clock_enabled=true;d.live_clock_deferred=true;d.ecology_time_multiplier=10.0
 root.add_child(d);d.set_process(false);d.set_physics_process(false)
 var before:Dictionary=w.snapshot();var base:int=d.fixed_clock_position()
 var start_debt:float=w.rt_fraction
 d._process(0.05)
 ck(absf(w.rt_fraction-start_debt-0.5)<0.00001 and d.fixed_clock_position()==base and d.live_clock_wall_usec>0,"first deferred frame admits wall-time debt without advancing world")
 var stamp:int=d.live_clock_wall_usec;var old_debt:float=w.rt_fraction
 OS.delay_msec(40);d._process(0.001)
 var expected:float=float(d.live_clock_wall_usec-stamp)/1000000.0*10.0
 ck(absf(w.rt_fraction-old_debt-expected)<0.00001 and expected>=0.4 and d.fixed_clock_position()==base,"subsequent deferred frame retains actual elapsed wall time")
 ck(w.snapshot()==before and d.live_view_elapsed==0.0 and d.live_save_elapsed==0.0,"barrier does not mutate biology or start view/save transactions")
 d.ecology_clock_enabled=false
 var held:float=w.rt_fraction
 d._process(0.1)
 ck(d.live_clock_wall_usec==0 and w.rt_fraction==held,"real player pause does not add time")
 d.ecology_clock_enabled=true;d.live_clock_deferred=true;d._process(0.01)
 ck(absf(w.rt_fraction-held-0.1)<0.00001 and d.fixed_clock_position()==base,"resume starts a new wall-time window")
 d.live_clock_deferred=false
 d._process(0.01)
 ck(d.fixed_clock_position()>base and w.rt_fraction<held+0.1,"normal driver consumes real queued steps after transaction")
 print("LIVE_CLOCK_DEFER_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"executed_steps":d.fixed_clock_position()-base,"debt":w.rt_fraction}))
 root.remove_child(d);d.free();quit(0 if failures.is_empty() else 1)

