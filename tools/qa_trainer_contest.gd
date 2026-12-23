extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 w.minute=720
 var at:=Vector2i(-1,-1)
 for y in range(8,78):
  for x in range(8,78):
   var q:=Vector2i(x,y)
   var sites:Array=[q,q+Vector2i(1,0),q+Vector2i(0,2),q+Vector2i(2,2),q+Vector2i(1,2),q+Vector2i(2,0)]
   if sites.all(func(p):return w.walkable(p) and w.resource_at(p)=="" and w.SpatialMotion.player_clear(w,p,p) and not w.animals.values().any(func(v):return w.distance(w.pos(v.cell),p)<3)):
    at=q;break
  if at.x>=0:break
 if not ck(at.x>=0,"legal real venue"):done();return
 var h1:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 var h2:String=w.spawn("HUMAN",at+Vector2i(1,0),"FEMALE",false,[],true)
 var p1:String=w.spawn("PINSIR",at+Vector2i(0,2),"MALE",false,[],true)
 var p2:String=w.spawn("PINSIR",at+Vector2i(2,2),"FEMALE",false,[],true)
 if not ck(h1!="" and h2!="" and p1!="" and p2!="","four native identities"):done();return
 var a:Dictionary=w.animals[h1];var b:Dictionary=w.animals[h2]
 var x:Dictionary=w.animals[p1];var y:Dictionary=w.animals[p2]
 for v in [a,b,x,y]:
  v.energy=100.0;v.hunger=0.0;v.thirst=0.0;v.sleep_pressure=0.0;v.stress=0.0;v.activity="rest";v.social=20.0
 for v in [a,b]:
  v.age=2880;v.stage_age=2880
  v.human_mind.occupation={"region":region,"role":"trainer","door":v.cell.duplicate()}
 if "--resident" in OS.get_cmdline_user_args():
  a.human_mind.occupation.role="resident"
  b.human_mind.occupation.role="industry"
 for pair in [[a,b],[x,y]]:
  for i in [0,1]:pair[i].relationships[pair[1-i].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 if "--recruit" in OS.get_cmdline_user_args():
  for pair in [[a,x],[b,y]]:
   var who:String=w.HumanNPC.owner(pair[0])
   pair[0].human_due=w.minute
   pair[0].human_mind.occupation.role="resident"
   pair[1].relationships[who]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
   stock(w,pair[0],{"POKEBALL":1})
  Session.configure_remote_habitat(w)
  if not ck([h1,h2,p1,p2].all(func(id):return w.animals.has(id) and not w.habitat_records.has(id)),"detached recruitment keeps visible candidates"):done();return
  for pair in [[a,x],[b,y]]:
   var who:String=w.HumanNPC.owner(pair[0])
   if not ck(w.HumanNPC.roster_work(w,pair[0]) and w.Trainer.team(w,who)==[pair[1].uid] and w.Trainer.bag(w,who).quantity("POKEBALL")==0,"real recruitment spends one ball"):done();return
  Session.configure_remote_habitat(w)
 else:
  w.Trainer.bind(w,x,w.HumanNPC.owner(a),"POKEBALL",false,false)
  w.Trainer.bind(w,y,w.HumanNPC.owner(b),"POKEBALL",false,false)
 if "--resident" in OS.get_cmdline_user_args():
  var scope=preload("res://runtime/ecology/ecology_habitat_owner.gd").interaction_scope(w)
  ck(scope.ids.has(h1) and scope.ids.has(h2),"both distant owners retain physical executor")
  ck(w.RegionalMigration.travelling_trainer(w,a),"party qualifies without profession")
 x.activity="rest";y.activity="rest"
 for v in [x,y]:
  v.size_value=0.5
  print("PET ",v.uid," hp=",v.hp," energy=",v.energy," age=",v.age," active=",w.Climate.active(w,v)," ready=",w.Realtime.native_ready(v)," supported=",w.Realtime.supported(v)," continue=",w.Combat.can_continue(v,false,true)," rest=",w.Injury.needs_rest(v)," cooldown=",v.get("spar_retry")," nursery=",w.Tribes.protected_nursery(w,w.pos(v.cell))," moves=",v.moves)
 ck(w.HumanNPC.contest_offer(w,a,b,p2).is_empty(),"cannot command another trainer party")
 print("CONTEST_GATES ",w.Tribes.Diplomacy.available(w,a,b)," ",Settlement.eligible(w,a)," ",Settlement.eligible(w,b)," ",w.Combat.trainer_challenge_ready(w,x)," ",w.Combat.trainer_challenge_ready(w,y)," ",w.HumanNPC.contest_offer(w,a,b,p1))
 if not ck(w.HumanNPC.rival_work(w,a),"native scheduled rival starts agreed trainer duel"):done();return
 var sid:String=w.duel_of(p1)
 if not ck(sid!="" and w.duel_of(p2)==sid and w.duels[sid].trainer_bout==w.HumanNPC.owner(a),"original combat and party authority"):done();return
 ck(not w.HumanNPC.contest_start(w,a,b,p1),"no double start")
 for i in range(400):
  if not w.duels.has(sid) or w.duels[sid].phase=="realtime":break
  w.Combat.tick(w);w.advance_realtime(0.1)
 if not ck(w.duels.has(sid) and w.duels[sid].phase=="realtime","actual realtime combat begins"):done();return
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"active competition save restores")
 var hits:=0
 for i in range(2400):
  w.advance_realtime(w.Motor.DT)
  if not w.duels.has(sid):break
 var actions:Array=w.events.filter(func(e):return e.kind=="battle_action" and e.data.get("session")==sid and int(e.data.get("damage",0))>0)
 ck(not actions.is_empty(),"actual damage receipts")
 if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
 var receipts:Array=w.recent_events("trainer_contest_finished").filter(func(e):return e.data.get("session")==sid)
 ck(receipts.size()==1,"one real outcome settlement")
 if not receipts.is_empty():
  var winner:String=receipts[0].data.winner
  print("CONTEST_OUTCOME ",receipts[0].data," damage=",actions.size())
  ck(winner=="" or (winner==h1 and y.hp==0) or (winner==h2 and x.hp==0),"no false victory")
 ck(a.human_mind.memories.any(func(m):return m.task.begins_with("contest_") and m.task!="contest_start") and b.human_mind.memories.any(func(m):return m.task.begins_with("contest_") and m.task!="contest_start"),"both actual resident memories")
 var history:Array=w.totals.get(Legacy.HISTORY_KEY,[]).filter(func(e):return e.kind=="trainer_contest_finished" and e.id==sid)
 ck(history.size()==1 and history[0].other==h2 and Legacy.valid(w.totals,w.minute),"actual competition survives in canonical world chronicle")
 if not history.is_empty():
  var forged:Dictionary=w.totals.duplicate(true)
  for row in forged[Legacy.HISTORY_KEY]:
   if row.kind=="trainer_contest_finished":row.owner="unknown"
  ck(not Legacy.valid(forged,w.minute),"chronicle rejects fabricated winner identity")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"terminal outcome save restores")
 done()
