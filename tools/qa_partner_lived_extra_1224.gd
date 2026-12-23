extends "res://tools/qa_partner_lived_1223.gd"
const PERC=preload("res://runtime/ecology/ecology_perception.gd")
func gift_and_talent()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"PIKACHU","STATIC","THUNDERSHOCK");var b:=make(w,p+Vector2i.RIGHT,"PIKACHU","STATIC","THUNDERSHOCK")
 if a.is_empty() or b.is_empty():check(false,"social placement");return
 prepare(w,a,"company",0);prepare(w,b,"company",0);a.trainer_mode="free";b.trainer_mode="free"
 a.hunger=30;b.hunger=25;b.social=25;b.direction=4
 var bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add("ORANBERRY",2);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
 var old:float=b.social;var before:float=a.hunger
 var ok:=w.Entities.Berries.feed_from_bag(w,"ORANBERRY",a.uid,w.Trainer.PLAYER)
 print("ATTENTION ",ok," food ",before," -> ",a.hunger," witness ",old," -> ",b.social," ",w.recent_events("partner_attention_sought"))
 check(ok and a.hunger<before and b.social<old and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ORANBERRY")==1,"paid feeding creates witnessed attention")
 check(clone(w)!=null,"social attention restores")
 var genes:Dictionary=a.birth_aptitude.duplicate(true)
 a.birth_aptitude.reaction=85;var low:=PERC.acuity(a);var low_range:=PERC.range_px(w,a)
 a.birth_aptitude.reaction=100;var high:=PERC.acuity(a);var high_range:=PERC.range_px(w,a)
 a.birth_aptitude=genes
 print("TALENT ",low," ",high," physical vision ",low_range," ",high_range)
 check(high>low and high_range>low_range,"rare innate reaction affects existing real visual range")
func independent_research()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"GROWLITHE","INTIMIDATE","BITE");var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","IMMUNITY","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"research placement");return
 learn(a,w,"EMBER");a.entertainment=0.0;a.age=2000;a.nature="BRAVE"
 var P=RT.Program
 var untargeted:bool="--untargeted" in OS.get_cmdline_user_args()
 var proposed:bool=P.prepare_autonomous(w,a) if untargeted else P.prepare_autonomous(w,a,b)
 print("SELF_PROPOSE ",proposed," ",a.get("skill_research",{})," ",w.recent_events("partner_research_proposed"))
 check(proposed and a.has("skill_research") and not w.recent_events("partner_research_proposed").is_empty() and a.skill_research.hits==0,"autonomous original proposal no fake mastery")
 if not proposed:return
 w.individual.update_level(b,40);b.hp=Vitals.maximum(b)
 var s:=duel(w,a,b)
 check(not s.is_empty(),"research accepted real encounter")
 if s.is_empty():return
 RT.Command.bind_direct(w,b.uid)
 for i in range(2400):
  if not w.duels.has(s.id) or a.skill_research.hits>=P.MASTERY_HITS:break
  w.advance_realtime(Motor.DT)
 if untargeted:print("SELF_CONTACTS ",results(w).filter(func(e):return e.uid==a.uid).map(func(e):return [e.data.get("effect"),e.data.get("rt",{}).get("reason"),e.data.get("damage"),e.data.get("stamina_cost")]))
 print("SELF_RESULT ",a.skill_research," invention=",LT.lived(a,"invention")," research=",LT.lived(a,"research"))
 check(a.skill_research.hits>=P.MASTERY_HITS and LT.lived(a,"invention")==1,"paid autonomous recipe reaches real breakthrough")
 if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
 if a.skill_research.hits>=P.MASTERY_HITS:check(P.equip(w,a,true),"legal equipment only after mastery")
 check(clone(w)!=null,"research life evidence restore")
func run()->void:
 gift_and_talent();independent_research()
 print("NEW_EXTRA ",checks," ",failures);quit(0 if failures.is_empty() else 1)
