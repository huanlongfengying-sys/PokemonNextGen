extends "res://tools/qa_environment046.gd"
func run()->void:
 var w:=fixture(); var a:Dictionary={}; var goal:=Vector2i(-1,-1)
 for p0 in w.banks:
  var p:Vector2i=p0
  for d in w.DIRS:
   var q:=p+d*2
   if E.water_depth(w,q)<2 or E.water_depth(w,p+d)<1: continue
   a=animal(w,"RATICATE",p)
   if a.is_empty(): continue
   if w.Motor.queue_dive(w,a,q): goal=q; break
   w.animals.erase(a.uid); a={}
  if goal.x>=0: break
 check(goal.x>=0,"declared swimmer enters genuine dive route")
 if goal.x<0: quit(1); return
 var start:=w.pos(a.cell); var observed:=false
 for i in range(2400):
  if not a.has("rt_space"): break
  w.Motor.advance_space(w,a)
  if int(a.get("rt_space",{}).get("breath_used",0))>10:
   observed=true; break
 check(observed and w.Motor.point3(w,a).z<0,"breath used only during actual underwater transit")
 var c:=clone(w); check(c!=null,"submerged respiratory state restores")
 if c!=null:
  var bad:=w.snapshot(); bad.animals[a.uid].rt_space.breath_used=-1
  check(not c.restore(bad),"negative oxygen use rejected")
  for i in range(2400):
   if not a.has("rt_space"): break
   w.Motor.advance_space(w,a); c.Motor.advance_space(c,c.animals[a.uid])
  check(not a.has("rt_space") and w.pos(a.cell)==start and w.Motor.point3(w,a).z==0,"reaches shore through real route")
  var x:=JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true); var y:=JSON.stringify(JSON.parse_string(JSON.stringify(c.snapshot())),"",true)
  if x!=y:
   var f:=FileAccess.open("res://.motion-unification/cap080-resp-original.json",FileAccess.WRITE); f.store_string(x); f.close()
   f=FileAccess.open("res://.motion-unification/cap080-resp-restored.json",FileAccess.WRITE); f.store_string(y); f.close()
  check(x==y,"respiratory resume deterministic")
  check(not a.has("rt_space") and a.alive,"no persistent duplicate oxygen bar")
 print("RESP080_QA ",checks," failed=",failed); quit(1 if failed else 0)
func _initialize()->void: call_deferred("run")

