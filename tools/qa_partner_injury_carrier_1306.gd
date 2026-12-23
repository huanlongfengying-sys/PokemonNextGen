extends "res://tools/qa_partner_cohort_injury_1301.gd"
func run()->void:
 var args:=OS.get_cmdline_user_args()
 var lethal_case:bool="--case=1304" in args
 var low_target:bool=lethal_case or "--case=1305" in args
 for move in ["PECK","GUST"]:
  var w:=fresh();var p:=point(w);var a:=make(w,p,"SPEAROW","KEENEYE","PECK");var b:=make(w,p+Vector2i.RIGHT,"CATERPIE","SHIELDDUST","TACKLE")
  if a.is_empty() or b.is_empty():check(false,"placement");continue
  # Two valid controlled attackers share one physical damage/medical owner.
  if move=="GUST":
   # Butterfree legitimately learns the ranged move.
   a=make(w,p+Vector2i.DOWN,"BUTTERFREE","COMPOUNDEYES","GUST")
   if a.is_empty():check(false,"ranged placement");continue
  w.individual.update_level(a,15 if lethal_case else 9);a.hp=Vitals.maximum(a);w.individual.update_level(b,5 if low_target else 20);b.hp=Vitals.maximum(b)
  var recipe:=RT.Program.native_recipe(w,move);var before:int=b.hp;var paid:float=a.energy
  var n:=C.attack(w,a,b,recipe,"cohort:00000001",true)
  print("CARRIER_INJURY ",move," ",recipe.get("carrier")," levels=",[a.level,b.level]," damage=",n," hp=",before," -> ",b.hp," wound=",b.get("wound",0)," sp energy=",paid," -> ",a.energy)
  check((lethal_case or b.hp>0) and n>=ceili(before*0.24) and before-b.hp==n and a.energy<paid and (b.get("wound",0)>0)==(move=="PECK"),"actual paid physical or ranged outcome "+move)
  check(clone(w)!=null,"carrier result restores "+move)
 print("CARRIER_RESULT ",checks," ",failures);quit(0 if failures.is_empty() else 1)


