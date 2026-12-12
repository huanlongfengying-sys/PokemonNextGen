extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
func run():
 var w:=S.model(S.Atlas.ANCHOR);w.setup()
 if not w.KantoTrialMap.install_founders(w):quit(2);return
 var before:Dictionary=w.snapshot()
 var rng:=RandomNumberGenerator.new();rng.seed=1211
 var samples:=0;var bad:=0;var stopped:=0
 var records:Array=w.animals.values()
 for i in range(48):
  # Isolated key-admission fixture. No synthetic job is executed or saved.
  var a:Dictionary={}
  for j in range(records.size()):
   var row:Dictionary=records[j].duplicate(false)
   row.erase("rt_walk");row.erase("rt_space")
   if rng.randf()<float(i%8)/7.0:row.rt_walk={} if j%4!=0 else {"cohort_departure":0}
   if rng.randf()<float(i%6)/5.0:row.rt_space={}
   a[row.uid]=row
  var original:Dictionary=w.animals;w.animals=a
  var full:=Vector2i.ZERO
  for row in a.values():
   if (row.has("rt_walk") and not row.rt_walk.has("cohort_departure")) or row.has("rt_space"):full.x+=1
   if row.has("rt_space"):full.y+=1
  bad+=int(w.work_motion_counts()!=full)
  for reserve in [0,8]:
   for spatial in [false,true]:
    var stop:=Vector2i(w.WORK_MOTION_LIMIT-reserve,w.WORK_SPACE_LIMIT-reserve if spatial else 2147483647)
    var count:=w.work_motion_counts(stop)
    var expected:=full.x>=stop.x or full.y>=stop.y
    var actual:=count.x>=stop.x or count.y>=stop.y
    bad+=int(expected!=actual)
    stopped+=int(count!=full)
    samples+=1
  w.animals=original
 var same:bool=w.snapshot()==before
 print("MOTOR_GATE_RESULT ",JSON.stringify({"samples":samples,"bad":bad,"stopped":stopped,"population":records.size(),"same":same}))
 quit(0 if bad==0 and samples==192 and stopped>0 and same else 1)

