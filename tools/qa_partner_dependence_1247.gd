extends "res://tools/qa_partner_close_1234.gd"
func dependent_reunion()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"PIKACHU","STATIC","THUNDERSHOCK");var hero:=make(w,p+Vector2i.RIGHT*4,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty() or hero.is_empty():check(false,"placement");return
 prepare(w,a,"company",3);a.trainer_mode="free";a.social=25;a.hunger=15;a.direction=6
 w.set_meta("native_player_uid",hero.uid);RT.Command.bind_direct(w,hero.uid)
 var owner:String=w.Trainer.PLAYER;var old:=w.pos(a.cell);var trust:int=a.relationships[owner].trust;var energy:float=a.energy
 var trial:Dictionary=a.relationships[owner].duplicate(true);a.relationships[owner].trust=5;a.relationships[owner].affinity=10
 check(not w.Experience.attention_tick(w,a),"low-trust same scenario refuses reunion")
 a.relationships[owner]=trial
 var ok:=false
 for i in range(30):
  if w.optional_due(a,30):break
  w.minute+=5
 ok=w.Experience.attention_tick(w,a)
 check(ok and not w.recent_events("partner_reunion_sought").is_empty(),"high relationship seeks owner without feeding")
 for i in range(3200):
  w.advance_realtime(Motor.DT)
  if not a.has("rt_walk") and not a.has("rt_space"):w.Experience.attention_tick(w,a)
  if not w.recent_events("partner_attention_arrived").is_empty():break
 print("DEPENDENT ",old," -> ",a.cell," energy=",energy," -> ",a.energy," trust=",a.relationships[owner].trust)
 check(not w.recent_events("partner_attention_arrived").is_empty() and w.pos(a.cell)!=old and a.energy<energy and a.relationships[owner].trust==trust,"physical paid reunion no trust gift")
 check(clone(w)!=null,"reunion restores")
func run()->void:
 dependent_reunion();print("DEPENDENCE_RESULT ",checks," ",failures);quit(0 if failures.is_empty() else 1)

