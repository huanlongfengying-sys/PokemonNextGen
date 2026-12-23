extends "res://tools/qa_partner_close_1234.gd"
func seam_outing()->void:
 var w:=fresh();var p:=Vector2i(-1,-1)
 for y in range(4,w.map_height-4):
  var q:=Vector2i(w.SEAM_X-3,y)
  if range(-1,10).all(func(x):return w.walkable(q+Vector2i(x,0))):p=q;break
 if p.x<0:check(false,"walkable shared-model seam");return
 var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty():check(false,"seam placement");return
 prepare(w,a,"company",0);a.trainer_mode="free";a.trainer_anchor=w.xy(p);a.entertainment=0.0;a.age=2000;a.nature="BRAVE"
 # Choose a normal clock day for which the existing deterministic
 # exploration direction is east, without modifying the UID.
 for i in range(32):
  w.minute=1440*(i+1)
  if w.DIRS[posmod(hash(a.uid+":"+str(int(w.minute/1440))),w.DIRS.size())]==Vector2i.RIGHT:break
 var started:=w.Experience.excursion_tick(w,a)
 check(started,"autonomous seam route admitted")
 if not started:return
 var record:=w.Experience.excursion_memory(a);print("SEAM_GOAL ",p," ",record)
 var original_region:int=w.region_id(p);var crossed:=false;var old_energy:float=a.energy
 for i in range(6500):
  w.advance_realtime(Motor.DT)
  if w.region_id(w.pos(a.cell))!=original_region:crossed=true
  if not a.has("rt_walk") and not a.has("rt_space"):w.Experience.excursion_tick(w,a)
  if w.Experience.excursion_memory(a).data.phase in ["returned","interrupted"]:break
 var phase:String=w.Experience.excursion_memory(a).data.phase
 print("SEAM_RETURN ",crossed," phase=",phase," cell=",a.cell," energy=",a.energy)
 check(crossed and phase=="returned" and w.region_id(w.pos(a.cell))==original_region and a.energy<old_energy,"same-model actual reciprocal physical seam")
 check(clone(w)!=null,"seam outing restores")
func actual_escape()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE");var b:=make(w,p+Vector2i.RIGHT,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"escape placement");return
 var hit:=w.hit(b,a,ceili(Vitals.maximum(a)*0.3),false,{"hostile":true,"move":"TACKLE"})
 check(hit and LT.fear(a,b.uid,w.minute)>0.2,"actual hostile injury")
 if not hit:return
 RT.Command.bind_direct(w,b.uid)
 var old:Vector2i=w.pos(a.cell);var start_fear:=LT.fear(a,b.uid,w.minute)
 for i in range(3500):
  w.advance_realtime(Motor.DT)
  if not a.has("rt_walk") and not a.has("rt_space") and w.Defense.active(a):w.Defense.tick(w,a)
  if not w.Defense.active(a) and LT.lived(a,"escape")>0:break
 print("REAL_ESCAPE ",old," -> ",a.cell," fear=",start_fear," -> ",LT.fear(a,b.uid,w.minute)," escape=",LT.lived(a,"escape")," ",w.recent_events("danger_ended"))
 check(w.distance(old,w.pos(a.cell))>=2 and LT.lived(a,"escape")==1 and LT.fear(a,b.uid,w.minute)<start_fear,"actual movement to safety reduces trauma")
 check(clone(w)!=null,"real escape history restores")
func run()->void:
 seam_outing();actual_escape();print("SEAM_ESCAPE ",checks," ",failures);quit(0 if failures.is_empty() else 1)
