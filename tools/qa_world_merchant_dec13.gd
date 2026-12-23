extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const M=T.M
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
 checks+=1;print("MERCHANT ",ok," ",label)
 if not ok:failures.append(label)
 return ok
func done():
 print("MERCHANT_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func run():
 var s=S.create("0,0",600,0)
 if not ck(s!=null,"real source region"):done();return
 var uid:="";var p:=Vector2i(-1,-1)
 for direction in s.DIRS:
  for n in range(8,80):
   var q:Vector2i=Vector2i(0 if direction.x<0 else s.map_width-1,n) if direction.x!=0 else Vector2i(n,0 if direction.y<0 else s.map_height-1)
   if not s.walkable(q) or not s.walkable(q-direction) or s.resource_at(q)!="":continue
   uid=s.spawn("HUMAN",q,"MALE",false,[],true)
   if uid!="":p=s.pos(s.animals[uid].cell);break
  if uid!="":break
 if not ck(uid!="","actual merchant body near edge"):done();return
 var a:Dictionary=s.animals[uid];a.age=2880;a.stage_age=2880
 a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.sleep_pressure=0.0;a.stress=0.0
 a.human_mind.traits.ambition=0.6
 var owner:String=s.HumanNPC.owner(a)
 var bag=s.Trainer.bag(s,owner);bag.add("ECO_WOOD",16);bag.add("NUGGET",1);s.trainers[owner].bag=bag.snapshot();s.trainers[owner].money=250
 var neighbor:=""
 for direction in s.DIRS:
  var q:Vector2i=p+direction
  if s.walkable(q):neighbor=s.spawn("HUMAN",q,"FEMALE",false,[],false)
  if neighbor!="":break
 if ck(neighbor!="","real source trade partner"):
  var seller:Dictionary=s.animals[neighbor];seller.age=2880;seller.stage_age=2880
  var seller_owner:String=s.HumanNPC.owner(seller)
  var offered=s.Trainer.bag(s,seller_owner);offered.add("ECO_FIBER",4);s.trainers[seller_owner].bag=offered.snapshot()
  ck(s.Trainer.trade_between(s,a,seller,"ECO_FIBER",2,"",0).ok,"merchant has actual predeparture money receipt")
  # Four fiber vs zero: 10 base with one net shortage unit (+10%).
  ck(s.Trainer.money(s,owner)==228 and s.Trainer.money(s,seller_owner)==22,"predeparture cash conserved")
 ck(M.market_due(s,a),"surplus and healthy merchant qualifies")
 ck(M.market_start(s,a),"commercial journey admits original actor")
 var trip:Dictionary=M.choose(s,a)
 if not ck(not trip.is_empty(),"existing physical edge choice"):done();return
 # At the real map edge already, use only the actual legal journey target.
 a.region_journey=trip
 s.event("regional_migration_started",uid,trip)
 if s.pos(a.cell)!=s.pos(trip.goal):
  ck(not M.ready(s,a),"departure denied before physical arrival")
  # Existing route endpoint fixture; this is not a path-duration test.
  a.cell=trip.goal.duplicate();a.erase("rt_position")
 var to:String=trip.to
 # Start a separate paid dormant route on a legal inland cell.
 var test:Dictionary=s.snapshot()
 var traveler:Dictionary=test.animals[uid]
 var inward:=M.delta("0,0",to)
 var goal:Vector2i=s.pos(trip.goal)
 var start:Vector2i=goal-inward
 if ck(s.walkable(start) and s.resource_at(start)=="","real inland route fixture"):
  traveler.cell=s.xy(start);traveler.erase("rt_position")
  var ledger=Macro.Ledger.new(test,"0,0");ledger.load_identity()
  var old_energy:float=traveler.energy
  ck(Macro.migrate(test,ledger,traveler,20),"existing dormant migration executor walks commercial route")
  ck(traveler.cell==trip.goal and traveler.energy<old_energy and ledger.last_supply_minutes>0,"paid travel reaches physical edge without teleport")
  ck(M.ready(ledger,traveler),"dormant arrival is native departure-ready")
 if not ck(M.ready(s,a),"physical edge ready"):done();return
 var d=S.create(to,600,0)
 if not ck(d!=null,"real adjacent destination"):done();return
 var stock:Dictionary=s.trainers[owner].duplicate(true)
 ck(not T.prepare_scoped(s,d,"0,0",to,uid).ok,"fast path cannot strand merchant wallet")
 var tx:=T.prepare(s,d,"0,0",to,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1))
 if not ck(tx.ok,"atomic native transfer: "+str(tx.get("reason","ok"))):done();return
 var ss=tx.source;var dd=tx.destination
 ck(not ss.animals.has(uid) and dd.animals.has(uid) and not ss.trainers.has(owner),"single body and single wallet owner")
 ck(dd.trainers[owner]==stock,"all original cargo and money preserved")
 ck(ss.regional_history.has(uid) and dd.animals[uid].human_mind.memories.any(func(m):return m.task=="market_arrival"),"real trade journey becomes personal history")
 var states:Dictionary={"0,0":ss.snapshot()};states[to]=dd.snapshot()
 var directory:=S.identity_directory(states)
 ck(directory.get("ok",false) and directory.owners.get(owner)==to and directory.owners.get(uid)==to,"unique regional identity directory")
 ck(S.restore_native("0,0",states["0,0"],directory.get("known",{}))!=null and S.restore_native(to,states[to],directory.get("known",{}))!=null,"both native snapshots reload")
 var merchant:Dictionary=dd.animals[uid]
 var new_people:Array=[]
 for direction in dd.DIRS:
  var q:Vector2i=dd.pos(merchant.cell)+direction
  if not dd.walkable(q):continue
  var person:String=dd.spawn("HUMAN",q,"MALE",false,[],false)
  if person=="":continue
  var actor:Dictionary=dd.animals[person];actor.age=2880;actor.stage_age=2880;actor.energy=100.0;actor.hunger=0.0;actor.thirst=0.0;actor.sleep_pressure=0.0;actor.stress=0.0
  new_people.append(actor)
  if new_people.size()==2:break
 if ck(new_people.size()==2,"actual destination settlement bodies"):
  var buyer:Dictionary=new_people[0];var friend:Dictionary=new_people[1]
  for pair in [[buyer,friend],[friend,buyer]]:
   pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":dd.minute}
  var group:String=dd.Tribes.create(dd,buyer,friend)
  if ck(group!="","canonical destination settlement"):
   dd.tribes[group].territory=buyer.cell.duplicate()
   var buyer_owner:String=dd.HumanNPC.owner(buyer)
   dd.trainers[buyer_owner].money=500
   var before_money:int=dd.Trainer.money(dd,owner)
   var before_wood:int=dd.Trainer.bag(dd,owner).quantity("ECO_WOOD")
   ck(dd.Tribes.Settlement.market(dd,buyer,"ECO_WOOD")==uid,"destination construction market finds independent foreign merchant")
   var received:int=dd.Trainer.bag(dd,buyer_owner).quantity("ECO_WOOD")
   # Sixteen imported wood vs zero: the 25% surplus discount caps the price at 15.
   ck(received>0 and dd.Trainer.bag(dd,owner).quantity("ECO_WOOD")==before_wood-received and dd.Trainer.money(dd,owner)==before_money+15*received and dd.Trainer.money(dd,buyer_owner)==500-15*received,"actual imported cargo and cash conserved")
   states[to]=dd.snapshot()
   directory=S.identity_directory(states)
   ck(directory.get("ok",false) and S.restore_native(to,states[to],directory.known)!=null and S.restore_native("0,0",states["0,0"],directory.known)!=null,"both regional wallet journals survive postarrival sale")
 done()
