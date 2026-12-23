extends "res://tools/qa_world_market_dec13.gd"
const U=preload("res://runtime/ecology/ecology_kanto_urban.gd")
func run():
 var region:=""
 for y in range(10):
  for x in range(9):
   var id:=Session.Atlas.key(Vector2i(x,y))
   if not Session.Atlas.PlanGeo.enabled(id):continue
   var rows:Array=preload("res://runtime/ecology/ecology_kanto_services.gd").local(id)
   if rows.any(func(r):return r.use=="住宅") and rows.any(func(r):return U.JOBS.has(r.use)):
    region=id;break
  if region!="":break
 if not ck(region!="","real atlas district with housing and employment"):done();return
 print("CITY_REGION ",region)
 var w=Session.create_at_epoch(region,600*96)
 if not ck(w!=null,"native region with actual urban structures"):done();return
 var residents:Array=w.animals.values().filter(func(a):return a.species_id=="HUMAN" and a.alive)
 var capacity:int=0
 for row in w.totals[U.VERSION]:capacity+=U.resident_capacity(row)
 ck(residents.size()>1 and residents.size()<=capacity and w.totals[U.RESIDENTS]==residents.size(),"bounded actual native city population")
 ck(residents.all(func(a):return w.trainers.has(Settlement.owner(a)) and w.Trainer.money(w,Settlement.owner(a))==0 and w.Trainer.bag(w,Settlement.owner(a)).counts.is_empty()),"no created wallets or free stock")
 ck(residents.all(func(a):return a.human_mind.occupation.region==region and w.walkable(w.pos(a.cell))),"native jobs and physical spawn cells")
 var prior:int=w.animals.size()
 ck(U.populate(w)==0 and w.animals.size()==prior,"founders cannot respawn")
 var copy=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
 if not ck(copy!=null and U.populate(copy)==0,"native restore retains founding marker and actors"):done();return
 var worker:Dictionary={}
 for a in residents:
  if a.human_mind.occupation.role!="resident":worker=a;break
 if not ck(not worker.is_empty(),"actual specialist resident"):done();return
 var B=w.Entities.Buildings;var who:=Settlement.owner(worker)
 var row:Dictionary={}
 for r in w.totals[U.VERSION]:
  if w.pos(r.door)==w.pos(worker.human_mind.occupation.door):row=r;break
 if not ck(not row.is_empty(),"assigned real facility"):done();return
 worker.energy=100.0;worker.hunger=0.0;worker.thirst=0.0;worker.sleep_pressure=0.0
 var gate:Dictionary=B.layer_at(w,w.pos(row.door),2)
 print("CITY_COMMUTE_INITIAL ",worker.uid," at=",worker.cell," door=",row.door," entry=",row.entry," front=",row.front," rect=",row.rect," residents=",residents.map(func(a):return [a.uid,a.cell,a.human_mind.occupation.role]))
 var box:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3]))
 for i in range(90):
  if box.grow(-1).has_point(w.pos(worker.cell)) and w.distance(w.pos(worker.cell),w.pos(row.door))>1:break
  if worker.has("rt_walk"):
   for tick in range(100):
    if not worker.has("rt_walk"):break
    w.Motor.advance_walk(w,worker,2)
  else:
   var ok:bool=w.HumanNPC.urban_access(w,worker,row)
   if i<12 or i==89:print("CITY_COMMUTE_STEP ",i," ",ok," at=",worker.cell," route=",worker.get("rt_walk",{})," open=",gate.building.open)
 ck(gate.building.open and box.grow(-1).has_point(w.pos(worker.cell)) and w.distance(w.pos(worker.cell),w.pos(row.door))>1,"resident walks through real public door into assigned building")
 w.minute=660
 w.HumanNPC.urban_work(w,worker)
 ck(w.recent_events("urban_work_arrival").any(func(e):return e.uid==worker.uid),"actual employment arrival recorded without salary mint")
 var peers:Array=residents.filter(func(a):return a.uid!=worker.uid and a.human_mind.occupation.door==row.door)
 if not peers.is_empty():
  var second:Dictionary=peers[0]
  second.energy=100.0;second.hunger=0.0;second.thirst=0.0;second.sleep_pressure=0.0
  for i in range(100):
   if box.grow(-1).has_point(w.pos(second.cell)) and w.distance(w.pos(second.cell),w.pos(row.door))>1:break
   if second.has("rt_walk"):
    for tick in range(100):
     if not second.has("rt_walk"):break
     w.Motor.advance_walk(w,second,2)
   else:w.HumanNPC.urban_access(w,second,row)
  ck(box.grow(-1).has_point(w.pos(second.cell)) and w.distance(w.pos(second.cell),w.pos(row.door))>1 and second.cell!=worker.cell,"second resident uses same door without collision or removing first worker")

 # Explicit vacancy fixture: change only existing assignments in this
 # isolated QA world. No deletion, money, material or live population edits.
 var original_role:String=worker.human_mind.occupation.role
 var resident_job:Dictionary={"region":region,"door":worker.human_mind.home.cell.duplicate(),"role":"resident"}
 worker.human_mind.occupation=resident_job.duplicate(true)
 if not peers.is_empty():
  ck(not w.HumanNPC.vacant_workplaces(w,worker).any(func(r):return r.door==row.door),"living incumbent prevents vacancy")
 for peer in peers:peer.human_mind.occupation=resident_job.duplicate(true)
 ck(w.HumanNPC.vacant_workplaces(w,worker).any(func(r):return r.door==row.door),"unoccupied public workplace becomes eligible")
 var before_money:int=w.Trainer.money(w,who);var before_count:int=w.animals.size()
 var before_bag:Dictionary=w.Trainer.bag(w,who).counts.duplicate(true)
 worker.energy=100.0;worker.hunger=0.0;worker.thirst=0.0;worker.sleep_pressure=0.0
 var detached:=w.snapshot();var ledger=Macro.Ledger.new(detached,region)
 ck(ledger.load_identity(),"detached vacancy uses native identity")
 ck(w.HumanNPC.vacant_work(w,worker) and worker.human_mind.occupation.role==original_role and worker.human_mind.occupation.door==row.door,"actual arrived resident assumes vacant job")
 ck(w.HumanNPC.vacant_work(ledger,detached.animals[worker.uid]) and detached.animals[worker.uid].human_mind.occupation==worker.human_mind.occupation,"far and near vacancy resolve same job")
 ck(w.Trainer.money(w,who)==before_money and w.Trainer.bag(w,who).counts==before_bag and w.animals.size()==before_count,"vacancy creates no cash goods or residents")
 ck(not w.HumanNPC.vacant_work(w,worker),"already assigned worker cannot duplicate appointment")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(detached)))!=null,"detached appointment persists")

 ck(w.Trainer.trade_price(w,"ECO_CIRCUIT",true)==150 and w.Trainer.trade_price(w,"ECO_MOTOR",true)==240,"component catalog uses actual trade pricing")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"city commute and original bodies persist")
 done()
