extends "res://tools/qa_environment046.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Water=preload("res://runtime/ecology/ecology_skill_water.gd")
func world(seed:int=20261204)->W:
 var w:=W.new(); w.configure_kanto_test_profile(); w.environment_enabled=true; w.caves_enabled=true; w.bird_family_enabled=true; w.rodent_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.setup(seed); return w
func clone(w:W)->W:
 var c:=W.new(); c.configure_kanto_test_profile(); c.environment_enabled=true; c.caves_enabled=true; c.bird_family_enabled=true; c.rodent_family_enabled=true; c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true; return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func _initialize()->void: call_deferred("run")
func run()->void:
 var w:=fixture()
 var a:Dictionary={}; var b:Dictionary={}; var found:=false
 for p0 in w.banks:
  var p:Vector2i=p0
  for d in w.DIRS:
   var q:=p+d*2
   if E.water_depth(w,q)<2 or E.water_depth(w,p+d)<1: continue
   for offset in [Vector2i(-d.y,d.x),Vector2i(d.y,-d.x)]:
    var p2:Vector2i=p+offset
    var q2:Vector2i=p2+d*2
    if not w.walkable(p2) or E.water_depth(w,q2)<2 or E.water_depth(w,p2+d)<1: continue
    w.animals.clear(); w.space_segments.clear(); w.events.clear()
    a=animal(w,"SQUIRTLE",p); b=animal(w,"SQUIRTLE",p2)
    if a.is_empty() or b.is_empty(): continue
    for actor in [a,b]:
     actor.moves=[]
     actor.stress=0.0; actor.sleep_pressure=0.0; actor.contest.smart=255; actor.nature="TIMID"; actor.relationships[a.uid if actor.uid==b.uid else b.uid]={"affinity":85,"trust":80,"contact_minutes":300,"last_contact":w.minute}
    var recipe={"carrier":"ball","mix":{"WATER":100},"vm":[{"op":"track","rate":5}],"payload":[{"kind":"damage","share":100}]}
    if not P.configure(w,a,recipe) or not P.configure(w,b,recipe): print("RECIPE REJECTED ",P.compile(recipe)); continue
    if not w.Motor.queue_dive(w,a,q) or not w.Motor.queue_dive(w,b,q2): continue
    for i in range(2400):
     if not a.has("rt_space") or not b.has("rt_space"): break
     w.Motor.advance_space(w,a); w.Motor.advance_space(w,b)
     if Water.ready(a) and Water.ready(b) and Water.segment(w,w.Motor.point3(w,a),w.Motor.point3(w,b)):
      found=true; break
    if found: break
   if found: break
  if found: break
 check(found,"two genuine submerged routes with shared liquid segment")
 if not found: quit(1); return
 print("DEPTH ",w.Motor.point3(w,a)," ",w.Motor.point3(w,b)," breath ",a.rt_space.get("breath_used",0)," ",b.rt_space.get("breath_used",0))
 check(not Water.segment(w,w.Motor.point3(w,a),Vector3(w.Motor.point3(w,b).x,w.Motor.point3(w,b).y,1)),"water boundary blocks carrier")
 var hp0:=int(a.hp)+int(b.hp)
 var air0:=int(a.rt_space.get("breath_used",0))
 var pos0:=w.Motor.point3(w,a)
 check(w.Combat.start_water(w,a,b),"real consensual underwater duel")
 var id:String=w.duel_of(a.uid)
 if id=="": print("START FAIL ",a.activity," ",b.activity," ",a.relationships," ",w.Realtime.supported(a)); quit(1); return
 var c:=clone(w)
 check(c!=null,"active underwater session reload")
 var hit:=false; var resp:=false; var paused:=true; var fired:=false
 for i in range(130):
  w.advance_realtime(w.Motor.DT)
  if c!=null: c.advance_realtime(c.Motor.DT)
  if w.duels.has(id):
   resp=resp or int(a.rt_space.get("breath_used",0))>air0
   paused=paused and w.Motor.point3(w,a).distance_to(pos0)<0.001
  for e in w.events:
   if e.kind=="skill_release": fired=true
   if e.kind=="hit" and e.data.get("rt",{}).get("water_combat",false): hit=true
  if not w.duels.has(id): break
 check(hit and int(a.hp)+int(b.hp)<hp0,"actual submerged payload reduces native HP")
 check(resp and paused,"breathing remains live while original routes pause")
 var restored:=clone(w)
 check(restored!=null,"submerged hit receipts restore")
 if c!=null:
  var x:=JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true); var y:=JSON.stringify(JSON.parse_string(JSON.stringify(c.snapshot())),"",true)
  if x!=y:
   var out:=FileAccess.open("res://.motion-unification/framework136/original.json",FileAccess.WRITE); out.store_string(x); out.close()
   out=FileAccess.open("res://.motion-unification/framework136/restored.json",FileAccess.WRITE); out.store_string(y); out.close()
  check(x==y,"deterministic underwater continuation")
 if restored!=null and hit:
  var bad:=w.snapshot()
  for e in bad.events:
   if e.kind=="hit" and e.data.get("rt",{}).get("water_combat",false): e.data.rt.source_z=1; break
  check(not restored.restore(bad),"forged cross-medium receipt rejected")
 check(not w.duels.has(id) and a.moves.is_empty() and b.moves.is_empty(),"bounded underwater combat ends without named moves")
 check(settle(w,a) and settle(w,b) and w.Motor.point3(w,a).z==0 and w.Motor.point3(w,b).z==0,"original dive routes resume to shore")
 print("SCOPE1_WATER_QA ",checks," failed=",failed)
 quit(1 if failed else 0)
