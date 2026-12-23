extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native training region"):done();return
 var B=w.Entities.Buildings;var N=w.HumanNPC;var P=w.Realtime.Program
 var cell:=Vector2i(-1,-1)
 for y in range(8,78):
  for x in range(8,78):
   var q:=Vector2i(x,y)
   var sites:Array=[q,q+Vector2i.DOWN,q+Vector2i.RIGHT,q+Vector2i(2,0),q+Vector2i(1,1),q+Vector2i(0,2)]
   if sites.all(func(p):return w.walkable(p) and w.resource_at(p)=="" and w.SpatialMotion.player_clear(w,p,p) and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<3)):
    cell=q;break
  if cell.x>=0:break
 if not ck(cell.x>=0,"legal clear training site"):done();return
 w.minute=600
 var trainer_uid:String=w.spawn("HUMAN",cell+Vector2i.DOWN,"MALE",false,[],false)
 if not ck(trainer_uid!="","native trainer body"):done();return
 var a:Dictionary=w.animals[trainer_uid];var who:String=N.owner(a)
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.sleep_pressure=0.0;a.stress=0.0
 a.human_mind.occupation={"region":region,"role":"trainer","door":a.cell.duplicate()}
 stock(w,a,{"ECO_BUILD_TRAINING_TARGET":1})
 if not ck(B.place(w,a,"ECO_BUILD_TRAINING_TARGET",cell,w.pos(a.cell),false,who),"trainer actually builds original target"):done();return
 var r:Dictionary=B.layer_at(w,cell,2)
 var uid:=""
 for d in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP]:
  var q:Vector2i=cell+d
  if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
  uid=w.spawn("RATTATA",q,"FEMALE",false,[],false)
  if uid!="":break
 if not ck(uid!="","native Pokemon in real training range"):done();return
 var p:Dictionary=w.animals[uid];w.Trainer.bind(w,p,who,"POKEBALL",false,false)
 p.hunger=0.0;p.thirst=0.0;p.energy=100.0;p.stress=0.0;p.sleep_pressure=0.0
 var recipe:Dictionary=N.training_choice(w,p)
 if not ck(not recipe.is_empty() and P.knows(w,p,recipe) and P.target_recipe(recipe),"selected from true species abilities and known skills"):done();return

 w.minute=1440
 var sid:String=w.spawn("RATTATA",cell+Vector2i(2,0),"MALE",false,[],false)
 if not ck(sid!="","actual local student"):done();return
 var student:Dictionary=w.animals[sid]
 for body in [p,student]:
  body.hunger=0.0;body.thirst=0.0;body.energy=100.0;body.stress=0.0;body.sleep_pressure=0.0;body.activity="rest"
  body.hp=w.individual.stats(body).HP
 for pair in [[p,student],[student,p]]:
  pair[0].relationships[pair[1].uid]={"affinity":100,"trust":100,"contact_minutes":120,"last_contact":w.minute}
 ck(P.configure(w,p,recipe),"teacher uses own actual recipe")
 ck(P.mentor_compatible(w,student,recipe),"student own species compatible")
 ck(P.mentor_offer(w,student).is_empty(),"no observation no recipe")
 var observer_energy:float=student.energy
 var target_hp:int=r.building.hp
 for trial in range(4):
  w.minute+=5
  for attempt in range(60):
   var prep:String=P.target_prepare(w,p,r,who,w.pos(a.cell),true)
   if prep=="ready":
    if P.target_practice(w,p,r):break
   if prep=="blocked":break
   if p.has("rt_walk"):
    for i in range(120):
     if not p.has("rt_walk"):break
     w.Motor.advance_walk(w,p,2)
  if P.target_cast_active(w,p.uid):
   for i in range(180):
    if not P.target_cast_active(w,p.uid):break
    w.advance_realtime(w.Motor.DT)
  w.Realtime.Stamina.advance_clock(p,10000)
  print("LESSON_TRIAL ",trial," hits=",p.skill_research.hits," energy=",p.energy," eligible=",w.Combat.eligible(w,student)," visible=",w.visible_body(student))
  if trial==2:ck(P.mentor_offer(w,student).is_empty(),"single mastered demonstration insufficient")
 ck(p.skill_research.hits>=4 and r.building.hp<target_hp,"four genuine paid target hits")
 var observations:Array=w.recent_events("skill_target_observed").filter(func(e):return e.uid==sid)
 ck(observations.size()==2 and student.energy<observer_energy,"two distinct paid observations after mastery")
 var offer:Dictionary=P.mentor_offer(w,student)
 ck(not offer.is_empty(),"compatible student earns actual lesson")
 if not offer.is_empty():
  ck(P.learn_from_mentor(w,student),"native recipe learner accepts witnessed proof")
  ck(student.skill_research.hits==0 and student.skill_research.trials==0 and not student.skill_research.equipped,"no copied mastery or equip")
  ck(P.mentor_offer(w,student).is_empty(),"no repeat lesson after actual learning")
  ck(P.valid_research_receipts(w.animals,w.events),"shared receipt validator accepts real observation")
  var tampered:Array=w.events.duplicate(true)
  for e in tampered:
   if e.kind=="skill_target_observed" and e.uid==sid:
    e.data.point=[999999,999999];break
  ck(not P.valid_research_receipts(w.animals,tampered),"forged remote observation rejected")
  ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"lesson survives native JSON reload")
 # A learned recipe is preserved; the same learner may experiment only
 # after real mastery/equip, at a normal scheduled research deadline.
 ck(P.equip(w,p,true),"teacher equips genuinely mastered technique")
 var previous:Dictionary=p.skill_research.duplicate(true)
 p.entertainment=0.0
 for i in range(12):
  if w.optional_due(p,60):break
  w.minute+=5
 ck(w.Realtime.Traits.curiosity(p)>=58 and w.optional_due(p,60),"individual curiosity and normal research slot")
 var plan:Dictionary=N.training_plan(w,p)
 var draft:Dictionary=plan.get("recipe",{})
 ck(not draft.is_empty() and not P.same_recipe(draft,previous.recipe) and P.target_recipe(draft),"mastered individual chooses a novel compatible physical experiment")
 if not draft.is_empty() and not P.same_recipe(draft,previous.recipe):
  ck(P.configure(w,p,draft,plan.get("method","")),"existing program owner archives and configures new draft")
  ck(p.skill_research.hits==0 and not p.skill_research.equipped and P.records(p)[P.recipe_key(previous.recipe)].hits==previous.hits,"old mastery kept, new experiment has zero mastery")
  var prior_hp:int=r.building.hp
  for attempt in range(60):
   var prep:String=P.target_prepare(w,p,r,who,w.pos(a.cell),true)
   if prep=="ready":
    if P.target_practice(w,p,r):break
   if prep=="blocked":break
   if p.has("rt_walk"):
    for i in range(120):
     if not p.has("rt_walk"):break
     w.Motor.advance_walk(w,p,2)
  if P.target_cast_active(w,p.uid):
   for i in range(180):
    if not P.target_cast_active(w,p.uid):break
    w.advance_realtime(w.Motor.DT)
  ck(p.skill_research.hits==1 and r.building.hp<prior_hp,"new individual experiment earns actual first hit")
  ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"both mastery and new physical practice persist")
 done()
