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
 # Controlled fault injection: use the genuine submerged route and
 # set its validated oxygen counter immediately before exhaustion.
 var cap:int=w.Profiles.get_profile(a).respiration.reserve_ticks
 var before:=w.Vitals.percent(a)
 a.rt_space.breath_used=cap-1
 var c:=clone(w)
 check(c!=null,"near-exhaustion submerged snapshot valid")
 w.Motor.advance_space(w,a)
 check(w.Vitals.percent(a)<before and w.events.any(func(e):return e.kind=="dive_hypoxia" and e.uid==a.uid),"oxygen depletion changes canonical HP")
 if c!=null:
  c.Motor.advance_space(c,c.animals[a.uid])
  check(JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(c.snapshot())),"",true),"hypoxia deterministically resumes")
 if a.has("rt_space"):
  var bad:=w.snapshot(); bad.animals[a.uid].rt_space.breath_used=cap+3601
  var x:=clone(w)
  check(x!=null and not x.restore(bad),"oversized oxygen debt rejected")
 print("HYPOXIA082_QA ",checks," failed=",failed); quit(1 if failed else 0)
func _initialize()->void: call_deferred("run")
