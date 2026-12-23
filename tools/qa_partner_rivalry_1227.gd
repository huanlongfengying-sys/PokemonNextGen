extends "res://tools/qa_partner_lived_extra_1224.gd"
func rivalry()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE");var b:=make(w,p+Vector2i.RIGHT,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"rival placement");return
 prepare(w,a,"company",0);prepare(w,b,"company",0);friendly(a,b,w)
 var admitted:=Combat.start(w,a.uid,b.uid)
 check(admitted,"both owned partners willingly spar")
 if not admitted:return
 var sid:String=w.duel_of(a.uid)
 for i in range(1400):
  if not w.duels.has(sid):break
  w.advance_realtime(Motor.DT)
  if results(w).any(func(e):return e.uid==a.uid and e.data.get("damage",0)>0) and results(w).any(func(e):return e.uid==b.uid and e.data.get("damage",0)>0):break
 if w.duels.has(sid):Combat.finish(w,sid,"interrupted")
 print("RIVALRY ",LT.lived(a,"rivalry")," ",LT.lived(b,"rivalry")," ",a.relationships.get(b.uid,{}))
 check(LT.lived(a,"rivalry")==1 and LT.lived(b,"rivalry")==1,"reciprocal real contact creates friendly rivalry")
 check(clone(w)!=null,"rivalry saves")
func run()->void:
 rivalry();print("RIVAL_FINAL ",checks," ",failures);quit(0 if failures.is_empty() else 1)
