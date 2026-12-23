extends "res://tools/qa_fieldwork_six_native_dec12.gd"
const Transfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(12,75):
  for x in range(12,75):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.RIGHT,p+Vector2i.DOWN*2,p+Vector2i.LEFT*3].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.region_id(q)==w.region_id(p)):continue
   if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<10):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"clear native egg site"):done();return
 var hid:String=w.spawn("HUMAN",at+Vector2i.RIGHT,"MALE",false,[],true)
 var mom:String=w.spawn("RATTATA",at+Vector2i.DOWN*2,"FEMALE",false,[],true)
 var dad:String=w.spawn("RATTATA",at+Vector2i.LEFT*3,"MALE",false,[],true)
 var uid:String=w.spawn("RATTATA",at,"FEMALE",true,[mom,dad],true)
 if not ck(not [hid,mom,dad,uid].has(""),"native egg with inherited identity"):done();return
 var a:Dictionary=w.animals[uid];var h:Dictionary=w.animals[hid];var who:String=w.HumanNPC.owner(h)
 h.energy=100.0
 var bag=w.Trainer.bag(w,who);bag.add("POKEBALL",2);w.trainers[who].bag=bag.snapshot()
 var count:int=bag.quantity("POKEBALL")
 ck(not w.Trainer.adopt_egg(w,h,a),"live parents prevent adoption")
 w.die(w.animals[mom],"fixture");w.die(w.animals[dad],"fixture")
 w.motion_grid.clear();w.motion_index_cache={}
 var original:Dictionary={"iv":a.iv.duplicate(true),"parents":a.parents.duplicate(),"pid":a.personal_id,"age":a.stage_age}
 var f=F.new();var lead:Dictionary=row(f,w,w.pos(h.cell),"exposed_egg",uid,who)
 ck(not lead.is_empty(),"actual exposed egg lead")
 ck(not lead.is_empty() and f.perform(w,h,lead).ok,"observation first")
 var fresh:Dictionary=row(f,w,w.pos(h.cell),"adopt_egg",uid,who)
 ck(not fresh.is_empty(),"observation does not suppress adoption opportunity")
 var out:Dictionary=f.perform(w,h,fresh) if not fresh.is_empty() else {"ok":false}
 if not ck(out.ok and w.Trainer.incubating(a),"fieldwork transfers actual egg ownership"):print(out);done();return
 ck(w.Trainer.bag(w,who).quantity("POKEBALL")==count-1 and uid in w.Trainer.team(w,who),"exact reserved ball and existing party slot")
 ck(a.iv==original.iv and a.parents==original.parents and a.personal_id==original.pid and a.stage_age==original.age,"no regenerated genes or age")
 ck(not w.Trainer.release_actor(w,who,w.pos(h.cell),uid) and not w.Trainer.set_mode(w,who,uid,"follow"),"egg cannot fight or be released")
 ck(not w.Trainer.adopt_egg(w,h,a) and w.Trainer.bag(w,who).quantity("POKEBALL")==count-1,"no duplicate adoption")
 var copy:=S.restore_native("7,5",w.snapshot())
 if not ck(copy!=null,"incubating owned egg native restore"):done();return
 # Use the actual biological scheduler instead of calling a second timer.
 var before:int=a.stage_age
 w.begin_biology();w.advance_biology()
 ck(a.stage_age==before+5,"existing biological scheduler advances incubation once")
 a.shiny=true;a.stage_age=w.Reproduction.incubation(a)-5;a.age=a.stage_age;a.egg_steps=w.individual.remaining_egg_steps(a)
 w.begin_biology();w.advance_biology()
 ck(not a.is_egg and a.shiny and w.Trainer.contained(a) and a.containment.clock=="paused","native hatch transitions to reserved ball")
 ck(w.Trainer.bag(w,who).quantity("POKEBALL")==count-1 and a.iv==original.iv and a.personal_id==original.pid,"hatch costs no second ball and preserves identity")
 ck(w.recent_events("trainer_egg_hatched").any(func(e):return e.uid==uid),"actual hatch receipt")
 ck(S.restore_native("7,5",w.snapshot())!=null,"hatched native restore")
 ck(w.Trainer.release_actor(w,who,w.pos(h.cell),uid),"actual newborn release")
 ck(not w.Trainer.contained(a) and w.Trainer.owned(a,who),"released newborn remains owned")
 done()

