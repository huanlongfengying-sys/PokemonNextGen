extends "res://tools/qa_partner_growth_dec13.gd"
func observe()->void:
 var w:=fresh();var p:=point(w)
 var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE")
 var b:=make(w,p+Vector2i.RIGHT*2,"PIKACHU","STATIC","THUNDERSHOCK")
 if a.is_empty() or b.is_empty():check(false,"observation fixture");return
 var owner:String=w.Trainer.PLAYER
 w.Trainer.register(w,owner,10);w.Trainer.bind(w,a,owner,"POKEBALL",false)
 a.trainer_mode="follow";a.direction=6
 a.relationships[owner]={"affinity":30,"trust":20,"contact_minutes":60,"last_contact":w.minute}
 print("PRE_RESTORE ",clone(w)!=null);diagnostics(w)
 var energy:float=a.energy;var prior:=Partner.count(a,owner,"company")
 var seen:=w.Experience.shared_observation(w,owner,p+Vector2i.DOWN,b,"test shared sight")
 print("SHARED ",seen," contact=",w.Trainer.contact(w,owner,p+Vector2i.DOWN,a,5)," visible=",w.Realtime.Cognition.visible(w,a,b)," energy=",a.energy)
 check(seen==[a.uid] and Partner.count(a,owner,"company")==prior+1 and is_equal_approx(a.energy,energy-3.0),"actual shared sight pays and records")
 check(w.Experience.shared_observation(w,owner,p+Vector2i.DOWN,b,"repeat").is_empty(),"same cooldown blocks duplicate")
 var c:=clone(w)
 check(c!=null and Partner.count(c.animals[a.uid],owner,"company")==prior+1,"experience survives restore")
 w.minute+=180;a.trainer_mode="stay"
 check(w.Experience.shared_observation(w,owner,p+Vector2i.DOWN,b,"stay").is_empty(),"stay is not participation")
func choose_nature(nature:String)->String:
 var w:=fresh();var p:=point(w)
 var a:=make(w,p,"ABRA","INNERFOCUS","TELEPORT")
 var b:=make(w,p+Vector2i.RIGHT*2,"NIDOQUEEN","POISONPOINT","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"temperament fixture");return ""
 learn(a,w,"PSYCHIC");a.nature=nature;b.nature="BRAVE";b.contest.smart=0
 var s:=duel(w,a,b)
 if s.is_empty():check(false,"native bout "+nature);return ""
 RT.Command.bind_direct(w,b.uid);a.hp=maxi(1,int(Vitals.maximum(a)*0.3))
 var chosen:=RT.Program.autonomous_native(w,s,a)
 for q in RT.Program.native_combat_choices(w,s,a):print("UTILITY ",q.base," ",RT.Program.native_utility(w,s,a,b,q,s.rt.motors[a.uid],true))
 print("NATURE ",nature," caution=",RT.Program.Operations.temperament_context(w,a)," chosen=",chosen.get("base",""))
 var d:Dictionary={}
 for i in range(450):
  if not w.duels.has(s.id):break
  w.advance_realtime(Motor.DT)
  for e in results(w):
   if e.uid==a.uid and e.data.move==chosen.get("base",""):d=e.data;break
  if not d.is_empty():break
 print("NATURE_RECEIPT ",nature," ",JSON.stringify(d))
 check(not d.is_empty() and Stamina.valid_cost(d,d.move),"native paid action "+nature)
 check(clone(w)!=null,"native temperament restores "+nature)
 return chosen.get("base","")
func run()->void:
 observe()
 var bold:=choose_nature("BRAVE");var timid:=choose_nature("TIMID")
 check(bold!="" and timid!="" and bold!=timid,"same situation different personality choices")
 print("PLAYABLE ",checks," ",failures)
 quit(0 if failures.is_empty() else 1)

