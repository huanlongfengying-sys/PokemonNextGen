extends "res://tools/qa_ecology_realtime_tackle.gd"
func run()->void:
 var w:=fixture(); var at:=point(w)
 var a:=add_actor(w,at,0.8); var b:=add_actor(w,at+Vector2i.RIGHT,0.2)
 check(w.Rampage.toggle(w,a.uid,true),"enable actual aggression")
 check(w.Rampage.begin(w,a,b),"real bout starts")
 var id:=w.duel_of(a.uid)
 # Controlled energy exhaustion reproduces the reported locked blue bar.
 a.energy=18.0
 for i in range(180):
  w.advance_realtime(Motor.DT)
  if w.duel_of(a.uid)=="": break
 check(w.duel_of(a.uid)=="" and a.activity=="rest","energy-starved idle combat exits")
 var state:Dictionary=w.rampage_ids[a.uid]
 check(state.recovering and not w.Rampage.may_engage(w,a),"energy recovery latch prevents immediate rematch")
 var e:float=a.energy
 var waited:=0
 while int(a.get("skill_clock",{}).get("delay",0))>0 and waited<61:
  w.advance_realtime(Motor.DT); waited+=1
 w.tick_animal(a)
 check(a.energy>e and a.activity=="sleep","real sleep scheduler restores unified energy after legitimate cooldown")
 check(not w.Rampage.begin(w,a,b),"same target cannot immediately lock combat again")
 # Observe real biological rest, not an artificial refill.
 for i in range(60):
  w.advance_realtime(float(w.realtime_clock_steps())/60.0)
  if a.energy>=w.Rampage.RESUME_ENERGY: break
 check(a.energy>=w.Rampage.RESUME_ENERGY and w.duel_of(a.uid)=="","actual energy recovery to resume threshold")
 check(w.Rampage.may_engage(w,a),"aggression can resume after recovery")
 var c:=clone(w)
 check(c!=null,"post-exhaustion snapshot restores")
 var old:=Model.new()
 old.formal_predation_enabled=true
 check(old.Birds.prey_floor(old)==0,"legacy official world uses same predation policy")
 old.formal_predation_enabled=false
 check(old.Birds.prey_floor(old)==4,"legacy isolated QA profile retains historical floor")
 print("RAMPAGE_RECOVERY checks=",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)
