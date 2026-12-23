extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 var sites:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y);var row:Array=[p,p+Vector2i.RIGHT]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q)):
    sites=row;break
  if not sites.is_empty():break
 if not ck(sites.size()==2,"native adjacent students"):done();return
 w.minute=600
 var people:Array=[]
 for p in sites:
  var uid:String=w.spawn("HUMAN",p,"MALE",false,[],true)
  if not ck(uid!="","native resident"):done();return
  var a:Dictionary=w.animals[uid]
  a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
  a.human_mind.traits.curiosity=0.8;a.human_mind.traits.sociability=0.0
  people.append(a)
 var teacher:Dictionary=people[0];var student:Dictionary=people[1]
 var N=w.HumanNPC;var Brain=N.Brain;var E=N.E
 var t:=Settlement.owner(teacher);var learner:=Settlement.owner(student)
 stock(w,teacher,{"ECO_WOOD":2})
 stock(w,student,{"ECO_WOOD":1})
 # Same native relationship owner as gameplay; use actual contact receipts.
 for pair in [[teacher,student],[student,teacher]]:
  for i in range(5):w.Relations.contact(pair[0],pair[1].uid,0,w.minute,true)
 ck(not N.study(w,student),"no real workshop experience cannot be taught")
 var view:=Vector2i(-1,-1)
 for y in range(3,12):
  for x in range(3,12):
   var q:=Vector2i(x,y)
   if w.distance(q,sites[0])>=4 and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):view=q;break
  if view.x>=0:break
 w.player_obstacle=view
 for i in range(2):
  teacher.human_due=w.minute
  N.execute(w,teacher,"ECO_BUILD_FLOOR")
  ck(teacher.human_job.get("recipe","")=="plank","ordinary dependency planner starts actual plank job")
  if teacher.human_job.is_empty():done();return
  w.minute=int(teacher.human_job.due);N.finish(w,teacher)
 ck(Brain.craft_experience(teacher.human_mind,"plank")==2 and w.Trainer.bag(w,t).quantity("ECO_PLANK")==2 and w.Trainer.bag(w,t).quantity("ECO_WOOD")==0,"mastery evidence from distinct paid actual work")
 w.minute=660
 teacher.human_due=w.minute;student.human_due=w.minute
 # Fixture trust represents prior social contact; no lesson or skill is seeded.
 for pair in [[teacher,student],[student,teacher]]:
  pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 var before:Dictionary=w.snapshot()
 var ledger=Macro.Ledger.new(before,region)
 var budget:Dictionary={student.uid:5,teacher.uid:0}
 Macro.human_settlement_work(before,ledger,budget)
 ck(not Brain.knows_lesson(before.animals[student.uid].human_mind,"plank") and budget[student.uid]==5,"remote teacher without free minutes cannot teach")
 budget[teacher.uid]=5
 Macro.human_settlement_work(before,ledger,budget)
 ck(Brain.knows_lesson(before.animals[student.uid].human_mind,"plank") and budget[student.uid]==0 and budget[teacher.uid]==0,"dormant lesson consumes both budgets")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(before)))!=null,"dormant learned craft survives native reload")
 var orig:int=E.station_duration(w,w.pos(student.cell),E.RECIPES.plank,learner)
 ck(N.study(w,student) and Brain.knows_lesson(student.human_mind,"plank") and Brain.craft_experience(student.human_mind,"plank")==0,"direct paid knowledge transfer without fabricated mastery")
 ck(N.craft_duration(w,student,"plank")==maxi(5,ceili(orig*0.9)),"learned technique reduces real work duration")
 ck(not N.study(w,student),"repeat lesson cooldown and no duplicated lesson")
 w.minute=675;student.human_due=w.minute
 N.execute(w,student,"ECO_PLANK")
 ck(student.human_job.get("recipe","")=="plank" and int(student.human_job.get("due",0))-w.minute==maxi(5,ceili(orig*0.9)),"ordinary scheduler uses learned duration")
 if not student.human_job.is_empty():
  w.minute=int(student.human_job.due);N.finish(w,student)
 ck(w.Trainer.bag(w,learner).quantity("ECO_PLANK")==1 and w.Trainer.bag(w,learner).quantity("ECO_WOOD")==0,"student still pays entire original recipe")
 ck(not student.human_mind.has("talents") or student.human_mind.talents.is_empty(),"no forbidden supernatural powers")
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
 ck(restored!=null and Brain.knows_lesson(restored.animals[student.uid].human_mind,"plank"),"lesson and practical production survive native restore")
 done()
