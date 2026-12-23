extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func _initialize():call_deferred("run")
func run():
 var id:="4,3";var w:=S.create(id,720,0);var species:="ODDISH";var parents:Array=[]
 for r in w.resources.values():
  if r.kind not in ["grass","shrub","seed","tree"] or r.stock<=0:continue
  var p:=w.pos(r.cell);var sites:Array=[]
  for y in range(-3,4):
   for x in range(-3,4):
    var q:=p+Vector2i(x,y)
    if w.walkable(q) and w.animals.values().all(func(a):return w.distance(w.pos(a.cell),q)>2):sites.append(q)
  if sites.size()<6:continue
  for j in range(6):
   var uid:String=w.spawn(species,sites[j],"MALE" if j%2 else "FEMALE",false,[],true)
   if uid=="":continue
   var a:Dictionary=w.animals[uid];a.age=28800;a.stage_age=28800;a.energy=98.0;a.hunger=2.0;a.thirst=2.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest";parents.append(a)
  if parents.size()>=2:break
 if parents.size()<2:print("NO_FIXTURE");quit(1);return
 for a in parents:
  for b in parents:
   if a.uid==b.uid:continue
   a.relationships[b.uid]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":w.minute}
 var first:=w.snapshot();var births:=0;var mismatch:=0;var attempts:=0;var total_old:=0;var total_new:=0
 for j in range(8):
  var a:Dictionary=first.duplicate(true);var b:Dictionary=first.duplicate(true);var x:=C.Ledger.new(a,id);var y:=C.Ledger.new(b,id);x.individual=w.individual;y.individual=w.individual
  x.set_meta("exact_full_candidate_sort",false);y.set_meta("exact_full_candidate_sort",true)
  for k in range(j):x.rng.randf();y.rng.randf()
  var stamp:=Time.get_ticks_usec();var old:=C.breed(a,x,id,C.index(a),40);total_old+=Time.get_ticks_usec()-stamp
  stamp=Time.get_ticks_usec();var new:=C.breed(b,y,id,C.index(b),40);total_new+=Time.get_ticks_usec()-stamp
  var equal:=JSON.stringify(a,"",true)==JSON.stringify(b,"",true) and x.rng.state==y.rng.state and old==new
  mismatch+=int(not equal);births+=new;attempts+=b.events.filter(func(e):return e.kind=="breeding_attempt").size()
  if new>0:
   b.rng_state=str(y.rng.state);print("BIRTH_RESTORE ",S.restore_native(id,JSON.parse_string(JSON.stringify(b)))!=null)
  print("ACTIVE_BREED_AB ",j," ",old," ",new," equal=",equal)
 print("ACTIVE_BREED_TOTAL ",JSON.stringify({"parents":parents.size(),"attempts":attempts,"births":births,"mismatch":mismatch,"old_us":total_old,"new_us":total_new}));quit(0 if mismatch==0 and births>0 else 1)
