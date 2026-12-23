extends "res://tools/qa_trainer_journey_dec14.gd"
const Services=preload("res://runtime/ecology/ecology_kanto_services.gd")
func recruit(w,h:Dictionary,box:Rect2i,level:int)->String:
 var who:String=w.HumanNPC.owner(h)
 var here:Vector2i=w.pos(h.cell)
 for y in range(box.position.y,box.end.y):
  for x in range(box.position.x,box.end.x):
   var q:=Vector2i(x,y)
   if w.distance(here,q)>4 or not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q) or w.animals.values().any(func(v):return w.visible_body(v) and w.distance(w.pos(v.cell),q)<2):continue
   var uid:String=w.spawn("PINSIR",q,"MALE",false,[],false)
   if uid=="":continue
   var p:Dictionary=w.animals[uid]
   p.relationships[who]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
   p.size_value=0.5;p.activity="rest";p.energy=100.0;p.hunger=0.0;p.thirst=0.0;p.sleep_pressure=0.0;p.stress=0.0
   w.individual.update_level(p,level);p.hp=w.Vitals.maximum(p);p.hp_residual=0.0
   stock(w,h,{"POKEBALL":1})
   if not w.Trainer.join(w,who,here,uid):return ""
   if not w.Trainer.recall(w,who,here,uid):return ""
   return uid
 return ""
func run():
 var region:=""
 for id in A.Atlas.Layout.SITES.pewter.cells:
  if Services.local(id).any(func(r):return r.use=="\u9053\u9986"):region=id;break
 var w=Session.create_at_epoch(region,720*96)
 if not ck(w!=null,"native gym district"):done();return
 var room:Dictionary={}
 for r in w.totals.get("kanto_urban_v1",[]):
  if r.use=="\u9053\u9986":room=r;break
 if not ck(not room.is_empty(),"native gym building"):done();return
 var box:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3])).grow(-1)
 var at:=Vector2i(-1,-1)
 for y in range(box.position.y+2,box.end.y-2):
  for x in range(box.position.x+2,box.end.x-2):
   var q:=Vector2i(x,y)
   if [q,q+Vector2i(1,0)].all(func(p):return w.walkable(p) and w.SpatialMotion.player_clear(w,p,p) and not w.animals.values().any(func(v):return w.visible_body(v) and w.distance(w.pos(v.cell),p)<2)):
    at=q;break
  if at.x>=0:break
 if not ck(at.x>=0,"native legal interior staging cells"):done();return
 var h1:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 var h2:String=w.spawn("HUMAN",at+Vector2i(1,0),"FEMALE",false,[],true)
 if not ck(h1!="" and h2!="","native human participants"):done();return
 var a:Dictionary=w.animals[h1];var b:Dictionary=w.animals[h2]
 w.trainers.erase(w.HumanNPC.owner(a));a.player_avatar=true;w.Trainer.register(w,w.Trainer.PLAYER,0);w.set_meta("native_player_uid",h1)
 for h in [a,b]:
  h.age=2880;h.stage_age=2880;h.energy=100.0;h.hunger=0.0;h.thirst=0.0;h.sleep_pressure=0.0;h.stress=0.0;h.activity="rest";h.human_due=w.minute
 a.human_mind.occupation={"region":region,"role":"trainer","door":[-1,-1]}
 b.human_mind.occupation={"region":region,"role":"trainer","door":room.door.duplicate()}
 for pair in [[a,b],[b,a]]:pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 var first:Array=[];var second:Array=[]
 for n in range(6):
  var x:=recruit(w,a,box,15);var y:=recruit(w,b,box,4)
  if not ck(x!="" and y!="","paid pair recruitment "+str(n+1)):done();return
  first.append(x);second.append(y)
 for x in first:
  for y in second:
   for pair in [[x,y],[y,x]]:w.animals[pair[0]].relationships[pair[1]]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 if not ck(w.Trainer.team(w,w.HumanNPC.owner(a)).size()==6 and w.Trainer.team(w,w.HumanNPC.owner(b)).size()==6 and A.destinations(a).size()==9,"six actual party slots per trainer; nine real destinations"):done();return
 stock(w,b,{"POTION":3})
 var battles:Array=[]
 for round in range(6):
  var scope:Dictionary=A.official(w,a,b)
  var member:String=A.next_member(w,scope.get("first",[]))
  if not ck(not scope.is_empty() and member!="" and member not in battles,"fresh native reserve selected "+str(round+1)):done();return
  for attempt in range(16):
   if not w.HumanNPC.contest_offer(w,a,b,member,true).is_empty():break
   if not w.HumanNPC.prepare_challenge(w,a,b,false,member):break
   for p in [a,b,w.animals[member],w.animals[scope.foe]]:
    for step in range(480):
     if not p.has("rt_walk"):break
     w.Motor.advance_walk(w,p,1)
  print("SIX_DIAG ",round," offer ",w.HumanNPC.contest_offer(w,a,b,member,true)," ready ",w.Combat.trainer_challenge_ready(w,w.animals[member])," ",w.Combat.trainer_challenge_ready(w,w.animals[scope.foe])," venue ",w.Combat.venue(w,w.animals[member],w.animals[scope.foe])," hp energy ",w.animals[member].hp," ",w.animals[member].energy," ",w.animals[scope.foe].hp," ",w.animals[scope.foe].energy)
  if not ck(w.HumanNPC.contest_start(w,a,b,member,true),"native official battle "+str(round+1)):print("SIX_PREP ",scope," ",member," ",a.cell," ",b.cell," ",w.animals[member].cell," ",w.animals[scope.foe].cell);done();return
  var sid:String=w.duel_of(member)
  for i in range(3200):
   if not w.duels.has(sid):break
   if w.duels[sid].phase!="realtime":w.tick_autonomous_combat()
   w.advance_realtime(w.Motor.DT)
  if not ck(not w.duels.has(sid) and w.animals[scope.foe].hp==0 and w.animals[member].hp>0,"actual native knockout "+str(round+1)):done();return
  battles.append(member)
  if round<5:
   ck(A.progress(a).get("badges",{}).is_empty() and A.remaining(A.active_series(w,a),"second").size()==5-round,"no premature credential")
   if not w.Trainer.recall(w,w.HumanNPC.owner(a),w.pos(a.cell),member):
    print("SIX_RECALL_BLOCK ",w.animals[member].cell," ",a.cell)
   var copy=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
   if not ck(copy!=null,"between-round native save reload"):done();return
   w=copy;a=w.animals[h1];b=w.animals[h2]
 ck(second.all(func(uid):return w.animals[uid].hp==0) and battles.size()==6 and A.progress(a).get("badges",{}).has("pewter"),"all six actual opponent KOs with six distinct player partners, one earned badge")
 ck(w.Trainer.bag(w,w.HumanNPC.owner(b)).quantity("POTION")==2 and w.Trainer.bag(w,w.HumanNPC.owner(a)).quantity("POTION")==1,"real winner takes one surplus potion without minting")
 ck(w.recent_events("trainer_series_prize").size()==1,"exactly one prize receipt for completed series")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"completed six-party series reload")
 done()
