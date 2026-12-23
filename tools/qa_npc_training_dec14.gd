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
 var continuity:="--continuity" in OS.get_cmdline_user_args()
 a.human_mind.occupation={"region":region,"role":"resident" if continuity else "trainer","door":a.cell.duplicate()}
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
 if "--labor" in OS.get_cmdline_user_args():
  var move:Dictionary=P.compile({"carrier":"part_contact","part":"claw","mix":{"NORMAL":100}})
  if not ck(not move.is_empty() and P.knows(w,p,move) and not move.has("part"),"canonical learned actuator"):done();return
  p.skill_research={"recipe":move,"hits":P.MASTERY_HITS-1}
  ck(not B.practiced_contact(w,p,"gather"),"no mastery from incomplete trials")
  p.skill_research.hits+=1
  ck(B.practiced_contact(w,p,"gather") and B.practiced_contact(w,p,"break") and B.practiced_contact(w,p,"repair"),"one mastered contact supports three jobs")
  ck(B.worker_grade(w,p,cell,w.pos(a.cell),who,"gather")==1,"physical eligibility and mastery combined")
  var material:String=B.TYPES[B.type_of(r)].salvage
  stock(w,a,{material:1})
  r.building.hp=1
  a.energy=60.0
  p.relationships[a.uid]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":w.minute}
  var far=Macro.Ledger.new(w.snapshot(),region)
  if not ck(far.load_identity(),"detached worker catalog"):done();return
  var slots:Dictionary={uid:0}
  far.set_meta("labor_budget",slots)
  ck(B.worker(far,cell,far.pos(a.cell),who,"repair").is_empty(),"unpaid partner excluded")
  slots[uid]=5
  for world in [w,far]:
   var person:Dictionary=world.animals[trainer_uid]
   var target:Dictionary=world.resources[r.id]
   ck(N.restore_site(world,person,B.type_of(target),cell,target,N.E.counts(world,who),5,null)==5 and target.building.hp==31,"actual assisted repair")
   ck(world.animals[uid].energy<100.0 and person.energy<60.0 and not N.E.counts(world,who).has(material),"both participants and material paid")
  ck(slots[uid]==0 and p.energy==far.animals[uid].energy and a.energy==far.animals[trainer_uid].energy,"same labor and single remote charge")
  p.energy=1.0
  ck(B.worker_grade(w,p,cell,w.pos(a.cell),who,"gather")==-1,"mastery cannot replace energy")
  done();return
 var recipe:Dictionary=N.training_choice(w,p)
 if not ck(not recipe.is_empty() and P.knows(w,p,recipe) and P.target_recipe(recipe),"selected from true species abilities and known skills"):done();return
 print("TRAINING_GATE ",a.cell," ",p.cell," ",r.cell," eligible=",Settlement.eligible(w,a)," contact=",w.Trainer.contact(w,who,w.pos(a.cell),p,6)," near=",B.near(w,r,w.pos(a.cell))," recipe=",recipe," native=",w.has_method("advance_realtime")," power=",P.attack_power(w,recipe)," owner=",w.Trainer.owned(p,who))
 var ev:int=p.ev.ATTACK+p.ev.SPECIAL_ATTACK;var energy:float=p.energy;var hp:int=r.building.hp
 var remote=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
 if not ck(remote!=null,"remote training starts from legal native snapshot"):done();return
 Session.configure_remote_habitat(remote)
 if not ck(remote.animals.has(trainer_uid) and remote.animals.has(uid) and remote.HumanNPC.wants_work(remote,remote.animals[trainer_uid]),"detached region retains real trainer and party, native scheduler eligible"):done();return
 var remote_start:int=Session.clock(remote)
 var remote_goal:int=remote_start+60*96
 var calls:=0
 while Session.clock(remote)<remote_goal and calls<100:
  Session.advance_remote_toward(remote,remote_goal,0,2)
  calls+=1
  if remote.animals[uid].get("skill_research",{}).get("hits",0)>0:break
 var rp:Dictionary=remote.animals[uid]
 print("REMOTE_TRAINING ",Session.clock(remote)-remote_start," ",rp.cell," ",rp.get("skill_research",{})," ",remote.animals[trainer_uid].human_mind," ",remote.animals[trainer_uid].activity)
 ck(rp.get("skill_research",{}).get("hits",0)>0 and remote.resources[r.id].building.hp<hp and remote.recent_events("skill_target_contact").any(func(e):return e.uid==uid),"detached native clock executes actual paid training hit")
 ck(rp.ev.ATTACK+rp.ev.SPECIAL_ATTACK>ev and remote.recent_events("partner_training_gain").any(func(e):return e.uid==uid and e.data.trainer==who),"detached training grants same real EV and ownership receipt")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(remote.snapshot())))!=null,"detached training snapshot passes original validation")
 if continuity:
  for cycle in range(24):
   var goal:int=Session.clock(remote)+60*96
   var reached:=false
   for attempt in range(120):
    reached=Session.advance_remote_toward(remote,goal,0,2) if cycle%2==0 else Session.advance_native_toward(remote,goal,0)
    if reached:break
   if not ck(reached,"hour "+str(cycle+1)+" reached exact boundary"):done();return
   var member:Dictionary=remote.animals[uid]
   var resumed=Session.restore_native(region,Session.decode(Session.encode(remote.snapshot())))
   if not ck(resumed!=null and Session.clock(resumed)==goal and resumed.Trainer.team(resumed,who)==[uid] and resumed.animals.has(trainer_uid),"same owner, team and time after switch"):done();return
   var saved:Dictionary=resumed.animals[uid]
   ck(saved.ev.size()==member.ev.size() and member.ev.keys().all(func(k):return saved.ev.has(k) and float(saved.ev[k])==float(member.ev[k])) and is_equal_approx(saved.energy,member.energy) and saved.get("skill_research",{}).get("hits",0)==member.get("skill_research",{}).get("hits",0) and resumed.Trainer.bag(resumed,who).snapshot()==remote.Trainer.bag(remote,who).snapshot(),"training, energy and goods survive switch")
   remote=resumed
  done();return
 # Native physical training scheduler; advance actual motion and carrier
 # through the original engine, not direct fake hit/EV updates.
 for attempt in range(80):
  if p.get("skill_research",{}).get("hits",0)>0:break
  if p.has("rt_walk"):
   for i in range(160):
    if not p.has("rt_walk"):break
    w.Motor.advance_walk(w,p,2)
  elif a.has("rt_walk"):
   for i in range(160):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:
   var work:bool=N.training_work(w,a)
   if attempt<5:print("TRAINING_STEP ",attempt," ",work," ",p.get("skill_research",{})," body=",p.cell," ",p.get("rt_walk",{})," trainer=",a.cell," ",a.get("rt_walk",{}))
   if P.target_cast_active(w,uid):
    for i in range(150):
     if not P.target_cast_active(w,uid):break
     w.advance_realtime(w.Motor.DT)
 ck(p.get("skill_research",{}).get("hits",0)>0 and p.energy<energy and r.building.hp<hp,"NPC training produces actual physical paid target hit")
 ck(p.ev.ATTACK+p.ev.SPECIAL_ATTACK>ev and w.recent_events("partner_training_gain").any(func(e):return e.uid==uid and e.data.trainer==who),"same aptitude and partner experience gain for actual NPC owner")
 ck(w.recent_events("skill_target_contact").any(func(e):return e.uid==uid),"original target contact receipt")
 var copy=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
 print("TRAINING_RESTORE ",copy!=null," EV ",p.ev," ",copy.animals[uid].ev if copy!=null else {}," valid_research=",P.valid_research_receipts(w.animals,w.events)," position=",w.Motor.valid_position(w,p)," partner=",P.Partner.valid(p,w.minute))
 ck(copy!=null and copy.animals[uid].skill_research.hits==p.skill_research.hits and p.ev.keys().all(func(k):return int(copy.animals[uid].ev[k])==int(p.ev[k])),"original UID research and actual EV persist")
 done()
