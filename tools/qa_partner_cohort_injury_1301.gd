extends "res://tools/qa_partner_lived_1223.gd"
const C=preload("res://runtime/ecology/ecology_cohort_conflict.gd")
func run()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE");var b:=make(w,p+Vector2i.RIGHT,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"placement");quit(1);return
 w.individual.update_level(a,16);a.hp=Vitals.maximum(a);w.individual.update_level(b,5);b.hp=Vitals.maximum(b)
 var recipe:=RT.Program.native_recipe(w,"TACKLE");var before:int=b.hp;var energy:float=a.energy
 var damage:=C.attack(w,a,b,recipe,"cohort:00000001",true)
 print("COHORT_INJURY ",damage," hp=",before," -> ",b.hp," max=",Vitals.maximum(b)," wound=",b.get("wound",0)," energy=",energy," -> ",a.energy)
 check(damage>0 and b.hp>0 and before-b.hp==damage and a.energy<energy and b.get("wound",0)>0,"paid strong contact causes native persistent wound without extra damage")
 var other:=clone(w);check(other!=null,"wounded state restores")
 if other==null or b.get("wound",0)<=0:quit(1);return
 w=other;b=w.animals[b.uid];b.activity="rest";b.hunger=5;b.thirst=5;b.cleanliness=100
 for i in range(80):
  w.minute+=5;w.Injury.tick(w,b)
  if b.get("wound",0)<=0:break
 print("COHORT_RECOVERY ",b.get("wound",0)," lived=",LT.lived(b,"resolve"))
 check(b.get("wound",0)==0 and LT.lived(b,"resolve")==1,"native paid injury heals and records real experience")
 check(clone(w)!=null,"recovery restores")
 print("INJURY_RESULT ",checks," ",failures);quit(0 if failures.is_empty() else 1)
