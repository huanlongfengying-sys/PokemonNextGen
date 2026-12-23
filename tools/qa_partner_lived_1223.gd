extends "res://tools/qa_partner_growth_dec13.gd"
const LT=preload("res://runtime/ecology/ecology_social_traits.gd")
const Inspector=preload("res://runtime/ecology/ecology_inspector.gd")
func legacy_case()->String:
 for arg in OS.get_cmdline_user_args():
  if arg in ["--case=1218","--case=1219"]:return arg.trim_prefix("--case=")
 return ""
func battle_learning()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"PIKACHU","STATIC","THUNDERSHOCK");var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","THICKFAT","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"placement");return
 var s:=duel(w,a,b)
 if s.is_empty():check(false,"admission");return
 RT.Command.bind_direct(w,b.uid)
 var r:=result_for(w,s,a,"THUNDERSHOCK",1200)
 print("LEARNED_DAMAGE ",r.get("damage",0)," ",LT.lived(a,"ranged")," ",r.get("stamina_cost",0))
 check(not r.is_empty() and r.damage>0 and LT.lived(a,"ranged")>0,"actual damage learns ranged style")
 check(clone(w)!=null,"style saves with live fight")
func trauma()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE");var b:=make(w,p+Vector2i.RIGHT,"RATTATA" if legacy_case()!="" else "EKANS","GUTS" if legacy_case()!="" else "SHEDSKIN","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"placement");return
 var damage:=ceili(Vitals.maximum(a)*0.3)
 var old:int=a.hp
 var hit:=w.hit(b,a,damage,false,{"hostile":true,"trauma":true,"move":"TACKLE"})
 print("TRAUMA ",hit," hp ",old," -> ",a.hp," fear=",LT.fear(a,b.uid,w.minute))
 check(hit and a.hp<old and LT.fear(a,b.uid,w.minute)>0.2,"real hostile damage leaves specific memory")
 check(LT.fear(a,"other",w.minute)==0.0,"fear does not spread to unrelated foe")
 check(clone(w)!=null,"trauma survives restore")
 # Recovery through the actual injury clock. This controlled fixture
 # does not synthesize the healed event.
 a.activity="rest"
 for i in range(40):
  w.minute+=5;w.Injury.tick(w,a)
  if a.wound<=0:break
 print("HEALED ",a.wound," ",LT.lived(a,"resolve"))
 check(a.wound==0 and LT.lived(a,"resolve")==1,"actual injury recovery changes lived character")
func thermal()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty():check(false,"placement");return
 var t:Dictionary=w.Profiles.get_profile(a).thermal;var signed:=float(t.tolerance)+(1.5 if legacy_case()=="1218" else 2.8)
 # Use actual ambient/body temperature in the shared coarse owner,
 # with two comparable bodies. Deliberately set a controlled initial
 # temperature; adaptation is awarded only by the thermal tick.
 a.body_temperature=clampf(float(t.optimum)+signed,0,55)
 var before:float=a.energy;var old:int=LT.lived(a,"heat")
 w.Climate.coarse_thermal(w,a,1)
 print("THERMAL ",t," body=",a.body_temperature," learned=",LT.lived(a,"heat")," energy=",a.energy)
 check(LT.lived(a,"heat")>old and a.energy<before,"thermal owner pays exposure and learns")
 check(clone(w)!=null,"thermal record saves")
func excursion()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty():check(false,"placement");return
 prepare(w,a,"company",0);a.trainer_mode="free";a.trainer_anchor=w.xy(p);a.entertainment=0.0;a.age=2000;w.minute=60 if legacy_case()=="1218" else 480
 a.nature="BRAVE"
 var old:float=a.energy;var started:=w.Experience.excursion_tick(w,a)
 print("OUTING_START ",started," ",w.Experience.excursion_memory(a)," ",a.get("rt_walk",{}))
 check(started,"actual autonomous route admitted")
 if legacy_case()=="":check(clone(w)!=null,"outbound route saves")
 if not started:return
 for i in range(6000):
  w.advance_realtime(Motor.DT)
  if not a.has("rt_walk") and not a.has("rt_space"):w.Experience.excursion_tick(w,a)
  if w.Experience.excursion_memory(a).data.phase in ["returned","interrupted"]:break
 var m:=w.Experience.excursion_memory(a)
 print("OUTING_END ",m," cell=",a.cell," energy=",a.energy," prior=",old)
 check(m.data.phase=="returned" and w.distance(w.pos(a.cell),p)<=2 and a.energy<old and LT.lived(a,"explore")==30,"physical outbound and return with payment")
 check(clone(w)!=null,"outing record saves")
func rescue()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"PIKACHU","STATIC","THUNDERSHOCK");var hero:=make(w,p+Vector2i.DOWN,"CATERPIE","SHIELDDUST","TACKLE");var b:=make(w,p+Vector2i(1,1),"RATTATA" if legacy_case()!="" else "EKANS" if "--ekans" in OS.get_cmdline_user_args() else "CATERPIE","GUTS" if legacy_case()!="" else "SHEDSKIN" if "--ekans" in OS.get_cmdline_user_args() else "SHIELDDUST","TACKLE")
 if a.is_empty() or hero.is_empty() or b.is_empty():check(false,"rescue placement");return
 prepare(w,a,"company",0);a.trainer_mode="follow";a.direction=2;w.set_meta("native_player_uid",hero.uid)
 print("RESCUE_POS ",a.cell," ",hero.cell," ",b.cell)
 var hit:=w.hit(b,hero,1,false,{"hostile":true,"move":"TACKLE"})
 check(hit,"actual attacked hero")
 var ok:=w.Experience.rescue_tick(w,a)
 print("RESCUE_START ",ok," ",hero.get("defense",{})," ",w.duel_of(a.uid))
 check(ok and w.duel_of(a.uid)!="","autonomous rescue engages actual aggressor")
 if not ok or w.duel_of(a.uid)=="":return
 var s:Dictionary=w.duels[w.duel_of(a.uid)];RT.Command.bind_direct(w,b.uid)
 var r:=result_for(w,s,a,"THUNDERSHOCK",1000)
 print("RESCUE_CONTACT ",r.get("damage",0)," ",Partner.count(a,w.Trainer.PLAYER,"rescue"))
 check(not r.is_empty() and r.damage>0 and Partner.count(a,w.Trainer.PLAYER,"rescue")==1,"real paid protective contact rewards once")
 check(clone(w)!=null,"rescue contact restores")
func run()->void:
 battle_learning();trauma();thermal();excursion();rescue()
 print("LIVED_CORE ",checks," ",failures);quit(0 if failures.is_empty() else 1)
