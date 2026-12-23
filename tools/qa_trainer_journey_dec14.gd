extends "res://tools/qa_world_market_dec13.gd"
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const M=T.M
const A=preload("res://runtime/ecology/ecology_adventure.gd")
func walk_to(w,a:Dictionary,goal:Vector2i)->bool:
 for n in range(28):
  if w.pos(a.cell)==goal and not a.has("rt_walk"):return true
  if not a.has("rt_walk"):
   var path:Array=w.route(w.pos(a.cell),goal,false,w.ground_blockers(a.uid))
   if path.is_empty() or not w.Motor.queue_ground(w,a,path[0],"crawl"):return false
  for tick in range(480):
   if not a.has("rt_walk"):break
   w.Motor.advance_walk(w,a,1)
  if a.has("rt_walk"):return false
 return w.pos(a.cell)==goal
func run():
 var from:="4,3";var to:="5,3"
 var w=Session.create_at_epoch(from,720*96)
 var d=Session.create_at_epoch(to,720*96)
 if not ck(w!=null and d!=null,"two real native neighboring regions"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(8,w.map_height-8):
  var q:=Vector2i(w.map_width-6,y)
  var cells:Array=[q,q+Vector2i(0,2),q-Vector2i(2,0),q+Vector2i(-2,2),q+Vector2i(3,0),q+Vector2i(5,0),q+Vector2i(5,2)]
  if cells.all(func(p):return w.walkable(p) and w.SpatialMotion.player_clear(w,p,p) and not w.animals.values().any(func(v):return w.distance(p,w.pos(v.cell))<2)) and d.walkable(Vector2i(0,y)) and d.walkable(Vector2i(0,y+2)):
   at=q;break
 if not ck(at.x>=0,"legal real border approach and combat field"):done();return
 var h1:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 var h2:String=w.spawn("HUMAN",at+Vector2i(0,2),"FEMALE",false,[],true)
 var p1:String=w.spawn("PINSIR",at-Vector2i(2,0),"MALE",false,[],true)
 var p2:String=w.spawn("PINSIR",at+Vector2i(-2,2),"FEMALE",false,[],true)
 if not ck(h1!="" and h2!="" and p1!="" and p2!="","native actors at original sites"):done();return
 var a:Dictionary=w.animals[h1];var b:Dictionary=w.animals[h2]
 var x:Dictionary=w.animals[p1];var y:Dictionary=w.animals[p2]
 w.trainers.erase(w.HumanNPC.owner(a));a.player_avatar=true;w.Trainer.register(w,w.Trainer.PLAYER,0)
 w.set_meta("native_player_uid",h1)
 for h in [a,b]:
  h.age=2880;h.stage_age=2880;h.human_mind.occupation={"region":from,"role":"trainer","door":[-1,-1]};h.human_due=w.minute
 if "--resident" in OS.get_cmdline_user_args():b.human_mind.occupation.role="resident"
 for v in [a,b,x,y]:
  v.hunger=0.0;v.thirst=0.0;v.energy=100.0;v.sleep_pressure=0.0;v.stress=0.0;v.activity="rest"
 for pair in [[a,b],[x,y]]:
  for i in [0,1]:pair[i].relationships[pair[1-i].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 var one:String=w.HumanNPC.owner(a);var two:String=w.HumanNPC.owner(b)
 for pair in [[a,x],[b,y]]:
  var who:String=w.HumanNPC.owner(pair[0])
  pair[1].relationships[who]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
  stock(w,pair[0],{"POKEBALL":1,"REVIVE":1,"POTION":4,"MAXETHER":2,"FULLHEAL":1,"ORANBERRY":12,"ECO_DRIED_FRUIT":4,"ECO_CANTEEN_FULL":1})
  if not ck(w.Trainer.join(w,who,w.pos(pair[0].cell),pair[1].uid),"paid original recruitment"):done();return
 for v in [x,y]:v.size_value=0.5
 w.individual.update_level(x,12);x.hp=w.Vitals.maximum(x)
 w.individual.update_level(y,5);y.hp=w.Vitals.maximum(y)
 if not ck(w.HumanNPC.contest_start(w,a,b,p1),"native first rival contest"):done();return
 var sid:String=w.duel_of(p1)
 for i in range(3200):
  if not w.duels.has(sid):break
  if w.duels[sid].phase!="realtime":w.tick_autonomous_combat()
  w.advance_realtime(w.Motor.DT)
 if not ck(not w.duels.has(sid) and A.rivalry_score(a,b)>0 and A.rivalry_score(b,a)>0,"actual contest creates both rivalry records"):done();return
 print("JOURNEY_AFTER_BOUT ",x.hp," ",y.hp," ",A.progress(a)," ",A.progress(b))
 for pair in [[a,x],[b,y]]:
  var who:String=w.HumanNPC.owner(pair[0]);var member:Dictionary=pair[1]
  if member.hp==0:
   if not ck(w.Trainer.use_party_item(w,who,member.uid,"REVIVE").ok,"actual finite revival before departure"):done();return
  if member.hp<w.Vitals.maximum(member):w.Trainer.use_party_item(w,who,member.uid,"POTION")
  if not ck(w.Trainer.recall(w,who,w.pos(pair[0].cell),member.uid),"actual physical recall to existing ball"):done();return
 var rival_record:Dictionary=A.progress(b).duplicate(true)
 var hero_record:Dictionary=A.progress(a).duplicate(true)
 var bteam:Array=w.Trainer.team(w,two)
 var before_money:int=w.Trainer.money(w,two)
 var before_bag:Dictionary=w.Trainer.bag(w,two).snapshot()
 var old_energy:float=b.energy
 # Same production migration choice. Fixture trait only enables the
 # career choice; no fabricated rivalry, battle, reward or destination.
 b.human_mind.traits.ambition=0.7
 b.human_due=w.minute
 # Independently exercise the ordinary route before any pursuit memory.
 var solo=Session.restore_native(from,JSON.parse_string(JSON.stringify(w.snapshot())))
 if not ck(solo!=null,"ordinary journey starts from a legal post-contest state"):done();return
 solo.set_meta("regional_migration_enabled",true)
 var traveller:Dictionary=solo.animals[h2]
 var start:Vector2i=solo.pos(traveller.cell)
 var destination:String=M.travel_exit(solo,traveller)
 var distance:int=M.market_distance(solo,traveller)
 ck(destination!="" and M.rival_destination(solo,traveller)=="" and M.market_due(solo,traveller,false,true,true),"independent itinerary with no witnessed destination")
 var started:bool=solo.HumanNPC.prepare_rival_trip(solo,traveller)
 for tick in range(2000):
  if not traveller.has("rt_walk"):break
  solo.Motor.advance_walk(solo,traveller,1)
 ck(started and solo.pos(traveller.cell)!=start and traveller.energy<old_energy and M.market_distance(solo,traveller)<distance,"independent route spends energy and advances toward chosen exit")
 solo=null
 # The public gym itinerary may lead elsewhere. Observe the real opponent
 # reaching this border before expecting the specific pursuit direction.
 var goal:=M.edge_cell(w,a,Vector2i.RIGHT,at.y)
 if not ck(walk_to(w,a,goal) and M.at_edge(w,a,goal,Vector2i.RIGHT),"same avatar physically walks to border"):done();return
 if not ck(M.observe_rival_departure(w,b,a,to) and M.rival_destination(w,b)==to,"visible rival establishes the route"):done();return
 if not ck(M.market_start(w,b),"travelling rival qualifies with packed real team and provisions"):done();return
 var trip:Dictionary=M.choose(w,b)
 if not ck(not trip.is_empty() and trip.to==to,"actual adjacent travel choice"):print("TRIP ",trip);done();return
 b.region_journey=trip;w.event("regional_migration_started",b.uid,trip)
 Session.configure_remote_habitat(w)
 if not ck(w.HumanNPC.native_goal(b,w.trainers) and w.animals.has(h2) and w.animals.has(p2) and not w.habitat_records.has(h2),"detached journey retains trainer and packed partner"):done();return
 if not ck(walk_to(w,b,w.pos(trip.goal)) and M.ready(w,b) and b.energy<old_energy,"rival walks to legal boundary and spends energy"):done();return
 var clock:=Session.clock(w)
 for n in range(40):
  if Session.advance_remote_toward(d,clock,0,2):break
 if not ck(Session.clock(d)==clock and not d.biology_pending(),"destination catches up to actual contest clock"):done();return
 var tx:=T.prepare(w,d,from,to,"wild",h2,Vector2i.ZERO,Vector2i(-1,-1))
 print("RIVAL_TX ",tx.get("reason","ok"))
 if not ck(tx.ok,"rival and real party atomic transfer"):done();return
 w=tx.source;d=tx.destination;a=w.animals[h1];b=d.animals[h2]
 ck(not w.animals.has(h2) and not w.animals.has(p2) and d.animals.has(p2) and d.Trainer.team(d,two)==bteam,"one original rival and one original party owner")
 ck(A.progress(b)==rival_record and d.Trainer.money(d,two)==before_money and d.Trainer.bag(d,two).snapshot()==before_bag,"rival career, wallet and bag survive crossing")
 var entry:=M.arrival(d,a,Vector2i.RIGHT,float(goal.y)/float(w.map_height-1))
 if not ck(entry.x>=0,"compatible actual destination entry"):done();return
 tx=T.prepare(w,d,from,to,"trainer",h1,entry,goal)
 print("HERO_TX ",tx.get("reason","ok"))
 if not ck(tx.ok,"same player and actual team cross region"):done();return
 w=tx.source;d=tx.destination;a=d.animals[h1];b=d.animals[h2]
 ck(A.progress(a)==hero_record and A.progress(b)==rival_record and d.Trainer.team(d,one)==[p1],"both real career records survive together")
 # Verify the rematch gate on the transferred career before advancing
 # the isolated test clock to its next eligible window. This is a
 # cooldown fixture, not a claim of three hours of natural ecology.
 ck(A.recent_rival(a,b,d.minute),"same opponent cooldown persists across region")
 var before_clock:int=d.minute
 d.minute=maxi(maxi(d.minute,int(hero_record.rivals[h2].minute)+180),maxi(int(d.animals[p1].get("spar_retry",0)),int(d.animals[p2].get("spar_retry",0))))
 if posmod(d.minute,1440)<480:d.minute+=480-posmod(d.minute,1440)
 print("REMATCH_CLOCK_FIXTURE ",before_clock," -> ",d.minute)
 var nearby:=Vector2i(-1,-1)
 for delta in d.DIRS:
  var q:Vector2i=d.pos(b.cell)+delta*2
  if d.walkable(q) and d.SpatialMotion.player_clear(d,q,q) and walk_to(d,a,q):
   nearby=q;break
 if not ck(nearby.x>=0 and d.Tribes.Diplomacy.available(d,a,b),"actual destination reunion by walking"):done();return
 if not ck(d.HumanNPC.rival_ready(d,a,b,p1),"rematch offer visible even with both parties packed"):done();return
 var old_energy2:float=b.energy
 if not ck(d.HumanNPC.prepare_rival(d,a,b,p1) and not d.Trainer.contained(d.animals[p2]) and d.animals[p2].trainer_id==two and b.energy<old_energy2,"rival preparation releases same partner using actual ball transaction"):done();return
 if not ck(d.Trainer.release_actor(d,one,d.pos(a.cell),p1),"player commands release of original partner"):done();return
 x=d.animals[p1];y=d.animals[p2]
 # Finite recovery items are used through the same canonical item program
 # as the player's inventory UI. No resetting HP or stamina.
 for pair in [[a,x],[b,y]]:
  var who:String=d.HumanNPC.owner(pair[0]);var member:Dictionary=pair[1]
  if member.energy<72:
   ck(d.Trainer.use_party_item(d,who,member.uid,"MAXETHER").ok,"post-travel finite stamina medicine")
  if member.status!="NONE":d.Trainer.use_party_item(d,who,member.uid,"FULLHEAL")
  for n in range(3):
   if d.Vitals.percent(member)>=85:break
   d.Trainer.use_party_item(d,who,member.uid,"POTION")
  print("REMATCH_MEMBER ",member.uid," hp ",d.Vitals.percent(member)," energy ",member.energy," hunger ",member.hunger," thirst ",member.thirst," status ",member.status," wound ",member.get("wound",0)," retry ",member.get("spar_retry",0)," ready ",d.Combat.trainer_challenge_ready(d,member)," hear ",d.Realtime.Command.hear(d,who,d.pos(pair[0].cell),member))
 for n in range(10):
  if not d.HumanNPC.contest_offer(d,a,b,p1).is_empty():break
  if not d.HumanNPC.prepare_rival(d,a,b,p1):break
  for step in range(480):
   if not y.has("rt_walk"):break
   d.Motor.advance_walk(d,y,1)
 print("REMATCH_OFFER ",d.HumanNPC.contest_offer(d,a,b,p1)," positions ",a.cell," ",b.cell," ",x.cell," ",y.cell)
 if not ck(d.HumanNPC.contest_start(d,a,b,p1),"same opponents start second native bout in another region"):done();return
 sid=d.duel_of(p1)
 for i in range(3200):
  if not d.duels.has(sid):break
  if d.duels[sid].phase!="realtime":d.tick_autonomous_combat()
  d.advance_realtime(d.Motor.DT)
 var hr:Dictionary=A.progress(a).rivals[h2];var rr:Dictionary=A.progress(b).rivals[h1]
 if not ck(not d.duels.has(sid) and hr.wins+hr.losses+hr.draws==2 and rr.wins+rr.losses+rr.draws==2 and d.recent_events("trainer_contest_finished").any(func(e):return e.data.session==sid),"second real result adds exactly one record on both original careers"):done();return
 print("REMATCH_OUTCOME ",hr," ",rr," hp ",x.hp," ",y.hp)

 var states:Dictionary={from:w.snapshot(),to:d.snapshot()}
 var directory:=Session.identity_directory(states)
 ck(directory.get("ok",false) and directory.owners[h1]==to and directory.owners[h2]==to and directory.owners[p1]==to and directory.owners[p2]==to,"unique world ownership of both trainers and both partners")
 ck(Session.restore_native(to,Session.decode(Session.encode(states[to])),directory.get("known",{}))!=null,"real cross-region career snapshot reload")
 done()
