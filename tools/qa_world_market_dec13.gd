extends SceneTree
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Settlement=preload("res://runtime/ecology/ecology_human_settlement.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Legacy=preload("res://runtime/ecology/ecology_world_legacy.gd")
var failed:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
 checks+=1;print("MARKET ",ok," ",label)
 if not ok:failed.append(label)
 return ok
func done():
 print("MARKET_RESULT ",JSON.stringify({"checks":checks,"failures":failed}))
 quit(0 if failed.is_empty() else 1)
func stock(w,a:Dictionary,items:Dictionary):
 var who:=Settlement.owner(a);var bag=w.Trainer.bag(w,who)
 for item in items:bag.add(item,items[item])
 w.trainers[who].bag=bag.snapshot()
func run():
 var w=Session.create_at_epoch("1,0",0)
 if not ck(w!=null,"native map"):done();return
 var sites:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y)
   var row:Array=[p,p+Vector2i.RIGHT,p+Vector2i.DOWN,p+Vector2i(1,1)]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(q,w.pos(a.cell))<3)):
    sites=row;break
  if not sites.is_empty():break
 if not ck(sites.size()==4,"four legal adjacent sites"):done();return
 w.minute=600
 var actors:Array=[]
 for p in sites:
  var uid:String=w.spawn("HUMAN",p,"MALE",false,[],true)
  if not ck(uid!="","native resident"):done();return
  var a:Dictionary=w.animals[uid]
  a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0;a.social=0.0
  actors.append(a)
 var a:Dictionary=actors[0];var b:Dictionary=actors[1];var c:Dictionary=actors[2];var d:Dictionary=actors[3]
 for pair in [[a,b],[c,d]]:
  for k in [0,1]:pair[k].relationships[pair[1-k].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 var g:String=w.Tribes.create(w,a,b);var h:String=w.Tribes.create(w,c,d)
 if not ck(g!="" and h!="","two canonical separate settlements"):done();return
 w.tribes[g].territory=a.cell.duplicate();w.tribes[h].territory=c.cell.duplicate()
 stock(w,a,{"ECO_FIBER":10});stock(w,c,{"ECO_WOOD":4})
 var buyer:=Settlement.owner(a);var seller:=Settlement.owner(c)
 ck(w.Trainer.money(w,buyer)==0 and w.Trainer.money(w,seller)==0,"no artificially seeded wallets")
 var before:Dictionary=w.trainers.duplicate(true)
 var remote:Dictionary=w.snapshot()
 remote.tribes[g].human_work={"goal":"ECO_BUILD_BENCH","worker":a.uid,"minute":w.minute}
 var ledger=Macro.Ledger.new(remote,"1,0")
 var budget:Dictionary={a.uid:5,c.uid:5}
 Macro.human_settlement_work(remote,ledger,budget)
 ck(remote.trainers[buyer].bag.get("ECO_WOOD",0)==2 and remote.trainers[seller].bag.get("ECO_WOOD",0)==2,"remote construction planner actually barters")
 ck(budget[a.uid]==0 and budget[c.uid]==0,"remote trade pays both time budgets")
 ck(Session.restore_native("1,0",remote)!=null,"remote market native restore")
 ck(not w.Trainer.trade_between(w,a,c,"ECO_WOOD",1,"",0).ok and w.trainers==before,"unfunded sale denied atomically")
 ck(not w.Trainer.trade_between(w,a,c,"ECO_WOOD",1,"ECO_FIBER",1).ok and w.trainers==before,"imbalanced zero-cash barter denied")
 ck(Settlement.market(w,a,"ECO_WOOD",[c.uid])==c.uid,"autonomous construction-demand barter")
 # Same live region and actual geological deposit, isolated snapshot for
 # the existing low-frequency worker scheduler (not a new AI clock).
 var ore:Dictionary={};var ore_at:=Vector2i(-1,-1)
 for r in w.resources.values():
  if Legacy.inclusion(w,r)=="" or not w.HumanNPC.S.safe_work(w,r):continue
  for direction in w.DIRS:
   var q:Vector2i=w.pos(r.cell)+direction
   if w.walkable(q) and not w.animals.values().any(func(actor):return w.distance(w.pos(actor.cell),q)<2) and Legacy.local_clue(w,q,10).get("id")==r.id:
    ore=r;ore_at=q;break
  if not ore.is_empty():break
 if ck(not ore.is_empty(),"real visible remote treasure deposit"):
  var state:Dictionary=w.snapshot()
  state.animals[b.uid].cell=w.xy(ore_at);state.animals[b.uid].erase("rt_position")
  state.animals[b.uid].human_mind.traits.curiosity=1.0;state.animals[b.uid].human_due=state.minute
  state.tribes[g].human_work={"goal":"ECO_BUILD_BENCH","worker":a.uid,"minute":w.minute}
  var distant=Macro.Ledger.new(state,"1,0");var minutes:Dictionary={a.uid:5,b.uid:5}
  var old_stock:int=state.resources[ore.id].stock
  Macro.human_settlement_work(state,distant,minutes)
  ck(state.resources[ore.id].stock<old_stock and minutes[b.uid]==0,"actual dormant spare worker mines and pays labor")
  ck(Session.restore_native("1,0",state)!=null,"dormant treasure ownership survives reload")
 var x=Settlement.inventory(w,a);var y=Settlement.inventory(w,c)
 ck(x.get("ECO_WOOD",0)==2 and y.get("ECO_WOOD",0)==2 and x.get("ECO_FIBER",0)==2 and y.get("ECO_FIBER",0)==8,"finite exchanged stock and reserve conserved")
 ck(w.Trainer.money(w,buyer)==0 and w.Trainer.money(w,seller)==0,"both wallets conserved")
 ck(Settlement.market(w,a,"ECO_WOOD",[c.uid])=="","seller reserve protected")
 ck(Legacy.nearby_history(w,w.pos(a.cell)).any(func(row):return row.kind=="settlement_trade"),"actual exchange leaves historical evidence")
 ck(w.Trainer.valid_money(w,w.trainers,w.animals,w.events),"shared wallet receipt validator")
 var saved:Dictionary=w.snapshot()
 var restored=Session.restore_native("1,0",saved)
 ck(restored!=null,"native reload retains both independent settlements")
 if restored!=null:
  ck(Settlement.inventory(restored,restored.animals[a.uid])==x and Settlement.inventory(restored,restored.animals[c.uid])==y,"reloaded real stocks")
 # Physical facilities satisfy basic needs without exact original IDs.
 var built:=0;var B=w.Entities.Buildings
 w.Trainer.register(w,w.Trainer.PLAYER,0)
 var needs:Dictionary=w.HumanNPC.S.fresh()
 var facilities:Array=["ECO_BUILD_BENCH","ECO_BUILD_MAT","ECO_BUILD_CABINET","ECO_BUILD_BARREL","ECO_BUILD_FIRE","ECO_BUILD_SMELTER","ECO_BUILD_ANVIL"]
 var pack=w.Trainer.bag(w,w.Trainer.PLAYER)
 for item in facilities:pack.add(item)
 w.trainers[w.Trainer.PLAYER].bag=pack.snapshot()
 for item in facilities:
  var ok:=false
  for radius in range(4,11):
   for dy in range(-radius,radius+1):
    for dx in range(-radius,radius+1):
     if absi(dx)+absi(dy)!=radius:continue
     var p:Vector2i=w.pos(a.cell)+Vector2i(dx,dy)
     if not B.safe_cell(w,p,item):continue
     for direction in w.DIRS:
      var q:Vector2i=p+direction
      if not w.walkable(q):continue
      needs.energy=100.0
      if B.place(w,needs,item,p,q):ok=true;break
     if ok:break
    if ok:break
   if ok:break
  if ok:built+=1
 if ck(built==facilities.size(),"actual alternative facilities built"):
  w.tribes[g].erase("human_work")
  ck(Settlement.plan(w,w.tribes[g],[a.uid,b.uid]).is_empty(),"two-member settlement stops when needs fulfilled")
  var newcomer:=""
  for direction in w.DIRS:
   var q:Vector2i=w.pos(a.cell)+direction*2
   if w.walkable(q):newcomer=w.spawn("HUMAN",q,"MALE",false,[],true)
   if newcomer!="":break
  if ck(newcomer!="","additional real resident"):
   var person:Dictionary=w.animals[newcomer];person.stage_age=2880;person.age=2880
   for pair in [[person,a],[a,person]]:pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
   ck(w.Tribes.admit(w,g,person),"growing settlement recruits actual member")
   ck(Settlement.plan(w,w.tribes[g],[a.uid,b.uid]).get("goal","")=="ECO_BUILD_LOOM","population growth unlocks real production recipe")
   w.Tribes.leave(w,newcomer,"voluntary")
 # Isolated real-world copy: elected leadership, priorities and merger.
 var united=Session.restore_native("1,0",w.snapshot())
 if ck(united!=null,"management fixture restores native world"):
  var chief:Dictionary=united.animals[a.uid];var deputy:Dictionary=united.animals[b.uid]
  var rival:Dictionary=united.animals[c.uid];var resident:Dictionary=united.animals[d.uid]
  var G:Dictionary=united.tribes[g];var H:Dictionary=united.tribes[h]
  G.leader=chief.uid;G.leader_since=united.minute
  H.leader=rival.uid;H.leader_since=united.minute
  var diplomacy=united.Tribes.Diplomacy
  ck(not diplomacy.prioritize(united,deputy,"ECO_BUILD_LOOM"),"ordinary member cannot command group")
  ck(not diplomacy.prioritize(united,chief,"NOT_A_BUILDING"),"invalid project denied")
  ck(diplomacy.prioritize(united,chief,"ECO_BUILD_TRAINING_TARGET"),"leader sets real construction priority")
  ck(G.public_priority=="ECO_BUILD_TRAINING_TARGET","priority stored in original tribe")
  var saved_priority=Session.restore_native("1,0",united.snapshot())
  ck(saved_priority!=null and saved_priority.tribes[g].get("public_priority","")=="ECO_BUILD_TRAINING_TARGET","priority survives native reload")
  ck(not diplomacy.merge(united,chief,rival),"untrusted settlements cannot merge")
  for pair in [[chief,rival],[rival,chief]]:
   pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":united.minute}
  ck(not diplomacy.merge(united,chief,rival),"leaders cannot force unwilling member to merge")
  for pair in [[chief,resident],[resident,chief]]:
   pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":united.minute}
  var bags:Dictionary=united.trainers.duplicate(true)
  ck(diplomacy.merge(united,chief,rival),"two real tribes unify by individual acceptance")
  ck(not united.tribes.has(h) and united.tribes[g].members.size()==4,"one group with exactly four original members")
  ck(united.trainers==bags,"unification preserves all personal property")
  ck(united.Tribes.group_of(united,rival.uid)==g and united.Tribes.group_of(united,resident.uid)==g,"original actors retain unique membership")
  ck(Legacy.nearby_history(united,united.pos(chief.cell)).any(func(row):return row.kind=="settlement_unified" and row.other==h),"historical unification recorded")
  G.erase("human_work")
  ck(Settlement.plan(united,G,[chief.uid,deputy.uid]).get("goal","")=="ECO_BUILD_TRAINING_TARGET","leader preference selects unlocked physical project")
  ck(diplomacy.prioritize(united,chief,""),"leader restores autonomous priorities")
  ck(Session.restore_native("1,0",united.snapshot())!=null,"unified settlement reloads natively")
 var center:Vector2i=w.pos(a.cell)
 w.Tribes.leave(w,a.uid,"voluntary");w.Tribes.leave(w,b.uid,"voluntary")
 ck(not w.tribes.has(g) and w.tribes.has(h),"actual settlement dissolution leaves other groups alone")
 ck(Legacy.nearby_history(w,center).any(func(row):return row.kind=="settlement_abandoned" and row.tribe==g),"abandoned settlement site becomes discoverable history")
 ck(Session.restore_native("1,0",w.snapshot())!=null,"abandoned history survives native reload")
 done()
