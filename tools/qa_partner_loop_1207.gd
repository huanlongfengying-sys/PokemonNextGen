extends "res://tools/qa_partner_loop_1205.gd"
func site()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty():check(false,"site placement");return
 var owner:String=w.Trainer.PLAYER;w.Trainer.register(w,owner,10);w.Trainer.bind(w,a,owner,"POKEBALL",false)
 a.trainer_mode="follow";a.direction=6;a.relationships[owner]={"affinity":30,"trust":20,"contact_minutes":60,"last_contact":w.minute}
 var selected:Dictionary={}
 for r in w.resources.values():
  var at:Vector2i=w.pos(r.cell)
  if w.distance(p,at)<=4 and w.Habitat.sight_clear(w,w.Birds.Life.Perception.eye(w,a),Vector3(at.x*32.0,at.y*32.0,8.0)):
   selected=r;break
 if selected.is_empty():check(false,"physical resource near fixture");return
 var at:Vector2i=w.pos(selected.cell)
 var result:=w.Experience.shared_observation(w,owner,at,{},"shared site",at,selected.id)
 print("SITE ",selected.id," ",result)
 check(result==[a.uid] and Partner.count(a,owner,"company")==1,"physical site observed and paid once")
 check(w.Experience.shared_observation(w,owner,at,{},"repeat",at,selected.id).is_empty(),"site uses same company cooldown")
 check(clone(w)!=null,"site receipt save restore")
func run()->void:
 new_loop();site();print("PARTNER_LOOP_SITE ",checks," ",failures);quit(0 if failures.is_empty() else 1)
