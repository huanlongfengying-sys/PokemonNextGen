extends "res://tools/qa_world_market_dec13.gd"
const A=preload("res://runtime/ecology/ecology_adventure.gd")
const Services=preload("res://runtime/ecology/ecology_kanto_services.gd")
func run():
 var site:String="pewter"
 var team:bool="--team" in OS.get_cmdline_user_args()
 for arg in OS.get_cmdline_user_args():
  if arg in A.GYMS:site=arg
 var region:=""
 for id in A.Atlas.Layout.SITES[site].cells:
  if Services.local(id).any(func(r):return r.use=="\u9053\u9986"):region=id;break
 if not ck(region!="","existing atlas gym district"):done();return
 var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native real gym region"):done();return
 w.minute=720
 var room:Dictionary={}
 for r in w.totals.get("kanto_urban_v1",[]):
  if r.use=="\u9053\u9986":room=r;break
 if not ck(not room.is_empty(),"actual gym room"):done();return
 var box:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3])).grow(-1)
 var at:=Vector2i(-1,-1)
 for yy in range(box.position.y,box.end.y-2):
  for xx in range(box.position.x,box.end.x-2):
   var q:=Vector2i(xx,yy)
   var sites:Array=[q,q+Vector2i(1,0),q+Vector2i(0,2),q+Vector2i(2,2)]
   if sites.all(func(p):return box.has_point(p) and w.walkable(p) and w.SpatialMotion.player_clear(w,p,p) and not w.animals.values().any(func(v):return w.distance(w.pos(v.cell),p)<2)):
    at=q;break
  if at.x>=0:break
 print("ADVENTURE_VENUE ",region," ",room," ",at)
 if not ck(at.x>=0,"legal real interior combat venue"):done();return
 var h1:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 var h2:String=w.spawn("HUMAN",at+Vector2i(1,0),"FEMALE",false,[],true)
 var p1:String=w.spawn("PINSIR",at+Vector2i(0,2),"MALE",false,[],true)
 var p2:String=w.spawn("PINSIR",at+Vector2i(2,2),"FEMALE",false,[],true)
 if not ck(h1!="" and h2!="" and p1!="" and p2!="","four legal native actors"):done();return
 var a:Dictionary=w.animals[h1];var b:Dictionary=w.animals[h2]
 var x:Dictionary=w.animals[p1];var y:Dictionary=w.animals[p2]
 for h in [a,b]:
  h.age=2880;h.stage_age=2880
  h.human_mind.occupation={"region":region,"role":"trainer","door":room.door.duplicate()}
  h.human_due=w.minute
 for v in [a,b,x,y]:
  v.energy=100.0;v.hunger=0.0;v.thirst=0.0;v.sleep_pressure=0.0;v.stress=0.0;v.activity="rest";v.social=20.0
 for pair in [[a,b],[x,y]]:
  for i in [0,1]:pair[i].relationships[pair[1-i].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 var owner:String=w.HumanNPC.owner(a)
 var other:String=w.HumanNPC.owner(b)
 # Real recruitment from an already familiar wild individual. The relation
 # is a fixture precondition; no production code injects it.
 x.relationships[owner]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
 stock(w,a,{"POKEBALL":1,"REVIVE":1})
 stock(w,b,{"POKEBALL":1,"REVIVE":1})
 y.relationships[other]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
 ck(w.HumanNPC.roster_work(w,a) and w.Trainer.owned(x,owner) and w.Trainer.bag(w,owner).quantity("POKEBALL")==0,"first actual resident partner joins for a real ball")
 ck(w.HumanNPC.roster_work(w,b) and w.Trainer.owned(y,other) and w.Trainer.bag(w,other).quantity("POKEBALL")==0,"real gym trainer obtains actual party")
 for v in [x,y]:
  v.activity="rest";v.size_value=0.5
 w.individual.update_level(x,12);x.hp=w.Vitals.maximum(x);x.hp_residual=0.0
 w.individual.update_level(y,5);y.hp=w.Vitals.maximum(y);y.hp_residual=0.0
 var p3:=""
 var p4:=""
 if team:
  for h in [a,b]:
   var fresh:=""
   for yy in range(box.position.y,box.end.y):
    for xx in range(box.position.x,box.end.x):
     var pt:=Vector2i(xx,yy)
     if w.distance(w.pos(h.cell),pt)>5 or not w.walkable(pt) or not w.SpatialMotion.player_clear(w,pt,pt) or w.animals.values().any(func(v):return w.distance(w.pos(v.cell),pt)<2):continue
     fresh=w.spawn("PINSIR",pt,"MALE",false,[],false)
     if fresh!="":break
    if fresh!="":break
   if not ck(fresh!="","actual legal reserve body"):done();return
   var reserve:Dictionary=w.animals[fresh]
   var who:String=w.HumanNPC.owner(h)
   reserve.relationships[who]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
   stock(w,h,{"POKEBALL":1})
   reserve.size_value=0.5;reserve.activity="rest";reserve.energy=100.0;reserve.hunger=0.0;reserve.thirst=0.0;reserve.sleep_pressure=0.0;reserve.stress=0.0
   w.individual.update_level(reserve,12 if h.uid==h1 else 4)
   reserve.hp=w.Vitals.maximum(reserve);reserve.hp_residual=0.0
   if not ck(w.Trainer.join(w,who,w.pos(h.cell),fresh),"real reserve joins with paid ball"):done();return
   if h.uid==h1:p3=fresh
   else:p4=fresh
  for first in [p1,p3]:
   for second in [p2,p4]:
    for pair in [[first,second],[second,first]]:
     w.animals[pair[0]].relationships[pair[1]]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 # The fixture challenger has no assigned gym post; the leader does.
 a.human_mind.occupation.door=a.cell.duplicate()
 ck(A.progress(a).is_empty() and A.valid(a,w.minute),"legacy player without credentials is valid")
 ck(A.official(w,a,b).get("site")==site,"real on-shift trainer's actual ace qualifies")
 print("ADVENTURE_GATES ",w.Tribes.Diplomacy.available(w,a,b)," ",w.Combat.trainer_challenge_ready(w,x)," ",w.Combat.trainer_challenge_ready(w,y)," ",A.official(w,a,b)," ",w.HumanNPC.contest_offer(w,a,b,p1,true))
 if not ck(w.HumanNPC.contest_start(w,a,b,p1,true),"official encounter starts native battle"):done();return
 var sid:String=w.duel_of(p1)
 ck(A.progress(a).get("badges",{}).is_empty(),"no badge on admission")
 ck(A.active_host(w,b).get("uid")==h1,"native host is committed to this challenger")
 for i in range(400):
  if not w.duels.has(sid) or w.duels[sid].phase=="realtime":break
  w.tick_autonomous_combat();w.advance_realtime(0.1)
 if not ck(w.duels.has(sid) and w.duels[sid].phase=="realtime","native real-time battle"):done();return
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
 ck(restored!=null,"active official battle restores")
 if restored!=null:
  w=restored;a=w.animals[h1];b=w.animals[h2];x=w.animals[p1];y=w.animals[p2]
 for i in range(2400):
  w.advance_realtime(w.Motor.DT)
  if not w.duels.has(sid):break
 if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
 if team:
  if not ck(y.hp==0 and x.hp>0 and A.progress(a).get("badges",{}).is_empty(),"first actual KO does not award badge before whole roster"):done();return
  var pending:Dictionary=a.human_mind.get("challenge",{})
  ck(not pending.is_empty() and A.remaining(pending,"second")==[p4] and pending.session=="","native KO eliminates only defeated opponent")
  var forged:Dictionary=a.duplicate(true)
  forged.human_mind.challenge.rounds.append(forged.human_mind.challenge.rounds[0].duplicate(true))
  ck(not A.valid(forged,w.minute),"duplicate native round is invalid")
  var mid=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
  if not ck(mid!=null,"between-round roster and knockout persist"):done();return
  w=mid;a=w.animals[h1];b=w.animals[h2];x=w.animals[p1];y=w.animals[p2]
  # A separate body spar, if created by the ecology, is interrupted by its
  # genuine native owner. No HP/energy/cooldown reset for either roster.
  for h in [a,b]:
   var body_id:String=w.duel_of(h.uid)
   if body_id!="":w.Combat.finish(w,body_id,"interrupted")
  var next_x:Dictionary=w.animals[p3];var next_y:Dictionary=w.animals[p4]
  for member in [next_x,next_y]:
   print("RESERVE_DIAG ",JSON.stringify({"uid":member.uid,"hp":member.hp,"energy":member.energy,"hunger":member.hunger,"thirst":member.thirst,"activity":member.activity,"leisure":member.leisure_id,"social":member.play_partner,"courtship":member.courtship,"spar_retry":member.get("spar_retry",0),"duel":w.duel_of(member.uid),"injury":member.get("injury",{}),"defense":member.get("defense",{}),"reserved":A.reserved(w,member),"walk":member.get("rt_walk",{}),"native_ready":w.Realtime.native_ready(member)}))
  print("SERIES_RESERVES ",next_x.cell," ",next_y.cell," ready ",w.Combat.trainer_challenge_ready(w,next_x)," ",w.Combat.trainer_challenge_ready(w,next_y)," scope ",A.official(w,a,b)," offer ",w.HumanNPC.contest_offer(w,a,b,p3,true))
  for i in range(8):
   if not w.HumanNPC.contest_offer(w,a,b,p3,true).is_empty():break
   if not w.HumanNPC.prepare_challenge(w,a,b,false,p3):break
   for tick in range(480):
    if not next_y.has("rt_walk"):break
    w.Motor.advance_walk(w,next_y,2)
  print("SERIES_AFTER_APPROACH ",next_x.cell," ",next_y.cell," offer ",w.HumanNPC.contest_offer(w,a,b,p3,true))
  if not ck(w.HumanNPC.contest_start(w,a,b,p3,true),"fresh party member starts actual next bout"):done();return
  sid=w.duel_of(p3)
  for i in range(400):
   if not w.duels.has(sid) or w.duels[sid].phase=="realtime":break
   w.tick_autonomous_combat();w.advance_realtime(0.1)
  if not ck(w.duels.has(sid) and w.duels[sid].phase=="realtime","second round reaches native realtime"):done();return
  for i in range(2400):
   w.advance_realtime(w.Motor.DT)
   if not w.duels.has(sid):break
  ck(next_y.hp==0 and next_x.hp>0 and a.human_mind.get("challenge",{}).is_empty(),"second actual KO closes challenge")
 var proof:Dictionary=A.progress(a).get("badges",{}).get(site,{})
 print("ADVENTURE_OUTCOME ",A.progress(a)," hp ",x.hp," ",y.hp)
 ck(not proof.is_empty() and proof.session==sid and proof.opponent==h2 and proof.defeated==(p4 if team else p2) and y.hp==0 and x.hp>0,"earned one gym credential only after actual KO")
 ck(A.progress(a).get("rivals",{}).get(h2,{}).get("wins",0)==(2 if team else 1) and A.progress(b).get("rivals",{}).get(h1,{}).get("losses",0)==(2 if team else 1),"persistent wins and losses for both rivals")
 ck(A.official(w,a,b).is_empty(),"cannot repeat first gym credential")
 ck(not b.human_mind.has("hosted_challenge"),"finished series releases host commitment")
 ck(w.totals.get(Legacy.HISTORY_KEY,[]).any(func(row):return row.kind=="trainer_credential_earned" and row.uid==h1 and row.id==sid),"actual badge in existing world chronicle")
 var bad:Dictionary=a.duplicate(true)
 if not proof.is_empty():
  bad.human_mind.competition.badges[site].region="1,0"
  ck(not A.valid(bad,w.minute),"reject badge assigned to wrong geographic site")
 ck(A.valid(a,w.minute) and A.valid(b,w.minute),"native credential structure validates")
 # Revive a real defeated creature using only the existing finite item.
 # Native ecology may independently start a human spar while the two
 # Pokemon are fighting. The medical job must not bypass that gate.
 var body_bout:String=w.duel_of(b.uid)
 if body_bout!="":
  ck(not w.HumanNPC.recovery_work(w,b) and y.hp==0,"cannot revive while trainer body is independently fighting")
  w.Combat.finish(w,body_bout,"interrupted")
 if b.leisure_id!="":
  ck(not w.HumanNPC.recovery_work(w,b) and y.hp==0,"existing leisure owns body until normal cancellation")
  w.Leisure.remove(w,b,"medical_work")
 b.energy=100.0;b.hunger=0.0;b.thirst=0.0;b.sleep_pressure=0.0;b.activity="rest"
 print("HUMAN_RECOVERY_STATE ",JSON.stringify({"alive":b.alive,"hp":b.hp,"custody":b.custody,"age":b.age,"rest":w.Climate.rest_window(w,b),"walk":b.get("rt_walk",{}),"space":b.get("rt_space",{}),"air":b.get("rt_air",{}),"defense":b.get("defense",{}),"duel":w.duel_of(b.uid),"leisure":b.leisure_id,"partner":b.play_partner,"courtship":b.courtship,"direct":w.get_meta("direct_control_uid",""),"region_journey":b.get("region_journey",{}),"energy":b.energy,"hunger":b.hunger,"thirst":b.thirst,"sleep":b.sleep_pressure}))
 print("RECOVERY_GATES ",Settlement.eligible(w,b)," contact ",w.Trainer.contact(w,other,w.pos(b.cell),y,3)," pos ",b.cell," ",y.cell," bag ",w.Trainer.bag(w,other).snapshot()," hp ",y.hp," alive ",y.alive)
 for i in range(4):
  if y.hp>0:break
  var acted:bool=w.HumanNPC.recovery_work(w,b)
  print("RECOVERY_ACTION ",acted," ",b.cell," ",y.cell," ",y.hp)
  if not acted:break
  for step in range(480):
   if not b.has("rt_walk"):break
   w.Motor.advance_walk(w,b,2)
 ck(y.hp>0 and w.Trainer.bag(w,other).quantity("REVIVE")==0,"losing trainer actually revives defeated partner")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"credential, rivalry and recovery survive save reload")
 done()
