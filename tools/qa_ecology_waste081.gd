extends "res://tools/qa_environment045_interactions.gd"
func _initialize()->void:
 var w:=fixture(); var a:Dictionary={}; var seed:Dictionary={}
 for r in w.resources.values():
  if r.kind!="seed" or r.stock<4: continue
  for p in w.available_cells(r,false):
   a=animal(w,"PIKACHU",p)
   if not a.is_empty(): seed=r; break
  if not a.is_empty(): break
 check(not a.is_empty(),"actual food and actor")
 if a.is_empty(): quit(1); return
 var before:int=seed.stock
 for i in range(30):
  a.hunger=65.0
  w.eat(a,"seed")
  settle(w,a)
  if int(a.get("digestive_residue",0))>=4000: break
 var amount:int=int(a.get("digestive_residue",0))
 check(amount>=2000 and int(w.totals.get("residue_generated",0))==amount,"actual intake creates residue")
 var deposited:=w.Waste.deposit(w,a)
 check(deposited,"real surface deposit")
 if not deposited: quit(1); return
 var soil:Dictionary=w.Waste.surface(w,a)
 check(not soil.is_empty() and soil.get("waste_units",0)==amount and not a.has("digestive_residue"),"actor to soil conservation")
 check(w.Waste.valid(w.animals,w.soil,w.totals,true),"whole ledger conservation")
 var c:=clone(w)
 check(c!=null,"deposited residue reload")
 if c!=null:
  var forged:=w.snapshot()
  var key:String=w.key(w.Waste.surface_cell(w,a))
  forged.soil[key].waste_units=int(forged.soil[key].get("waste_units",0))+1
  check(not c.restore(forged),"forged waste rejected")
 a.cleanliness=20.0; a.activity="rest"; a.hunger=5.0; a.thirst=5.0
 for i in range(300):
  w.minute+=5; w.Injury.tick(w,a)
  if w.Injury.infected(a): break
 check(w.Injury.infected(a),"dirty soil produces real infection without a wound")
 w.minute+=5; w.Injury.tick(w,a)
 check(float(w.totals.get("infection_health_loss",0.0))>0.0,"infection causes actual health loss")
 a.cleanliness=95.0
 for i in range(100):
  w.minute+=5; w.Injury.tick(w,a)
  if not w.Injury.infected(a): break
 check(not w.Injury.infected(a),"clean rested actor recovers")
 var fertility:int=soil.fertility
 w.Waste.hourly(w)
 check(soil.fertility>fertility and w.Waste.valid(w.animals,w.soil,w.totals,true),"actual fertility sink balances")
 print("WASTE081_QA ",checks," failed=",failed)
 quit(0 if failed==0 else 1)
