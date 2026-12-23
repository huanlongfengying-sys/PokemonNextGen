extends "res://tools/qa_partner_playable_1146.gd"
const Inspector=preload("res://runtime/ecology/ecology_inspector.gd")
func new_loop()->void:
 var w:=fresh();var p:=point(w)
 var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE")
 var b:=make(w,p+Vector2i.RIGHT*2,"PIKACHU","STATIC","THUNDERSHOCK")
 if a.is_empty() or b.is_empty():check(false,"fixture placement");return
 var owner:String=w.Trainer.PLAYER
 w.Trainer.register(w,owner,10);w.Trainer.bind(w,a,owner,"POKEBALL",false)
 a.trainer_mode="follow";a.direction=4
 a.relationships[owner]={"affinity":30,"trust":20,"contact_minutes":60,"last_contact":w.minute}
 var energy:float=a.energy
 check(not w.Realtime.Cognition.visible(w,a,b),"target initially behind partner")
 var joined:=w.Experience.shared_observation(w,owner,p+Vector2i.DOWN,b,"shared Pikachu sight")
 check(joined==[a.uid] and a.direction==6 and w.Realtime.Cognition.visible(w,a,b) and is_equal_approx(a.energy,energy-3),"voluntary gaze then actual visible shared observation")
 check(w.Experience.shared_observation(w,owner,p+Vector2i.DOWN,b,"repeat").is_empty(),"observation cooldown unchanged")
 check(w.Experience.shared_observation(w,owner,p+Vector2i.DOWN,b.duplicate(true),"copy").is_empty(),"reject noncanonical target")
 w.minute+=180
 a.activity="sleep";check(w.Experience.shared_observation(w,owner,p+Vector2i.DOWN,b,"sleep").is_empty(),"sleeping partner not forced")
 a.activity="rest";a.hunger=30;a.thirst=20
 var bag=w.Trainer.bag(w,owner)
 bag.add("PECHABERRY",2);bag.add("CHERIBERRY",2);w.trainers[owner].bag=bag.snapshot()
 var berry:String=w.Entities.Berries.favorite_in_bag(w,a,owner)
 print("FAVORITE ",a.nature," ",berry," taste=",w.Entities.Berries.taste(a,berry))
 check(berry!="" and w.Entities.Berries.taste(a,berry)>0,"favorite from existing inventory")
 if berry!="":
  var old_hunger:float=a.hunger;var old_count:int=bag.quantity(berry)
  check(w.Entities.Berries.feed_from_bag(w,berry,a.uid,owner) and w.Trainer.bag(w,owner).quantity(berry)==old_count-1 and a.hunger<old_hunger and Partner.count(a,owner,"food")==1,"favorite consumed once, actual nutrition and bond")
 var timeline:=Inspector.experience_timeline(a,owner)
 print("TIMELINE ",timeline)
 check(timeline.size()>=3 and timeline[0].contains(Partner.LABELS.food),"timeline uses latest real milestone")
 var prior:=norm(w.snapshot());var profile:=Inspector.individual_summary(w,a)
 check(norm(w.snapshot())==prior and not profile.is_empty(),"profile and timeline read only")
 var c:=clone(w);check(c!=null and Inspector.experience_timeline(c.animals[a.uid],owner)==timeline,"chronology survives canonical save")
 if c!=null:
  var aa:Dictionary=c.animals[a.uid]
  check(c.Trainer.release_to_wild(c,owner,p,aa.uid) and Inspector.experience_timeline(aa,owner)==timeline,"former partner retains timeline after release")
func run()->void:
 new_loop()
 print("PARTNER_LOOP ",checks," ",failures)
 quit(0 if failures.is_empty() else 1)
