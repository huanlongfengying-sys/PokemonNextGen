extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 var sites:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y);var row:Array=[p,p+Vector2i.RIGHT*2,p+Vector2i.DOWN*2]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q) and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<3)):
    sites=row;break
  if not sites.is_empty():break
 if not ck(sites.size()==3,"real workshop and customer positions"):done();return
 w.minute=600
 var people:Array=[]
 for p in sites:
  var uid:String=w.spawn("HUMAN",p,"MALE",false,[],false)
  if not ck(uid!="","real native resident"):done();return
  var a:Dictionary=w.animals[uid]
  a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
  people.append(a)
 var m:Dictionary=people[0];var producer:Dictionary=people[1];var consumer:Dictionary=people[2]
 var N=w.HumanNPC;var T=w.Trainer;var mo:=Settlement.owner(m);var po:=Settlement.owner(producer);var co:=Settlement.owner(consumer)
 m.human_mind.occupation={"region":region,"role":"merchant","door":m.cell.duplicate()}
 if "--resident" in OS.get_cmdline_user_args():m.human_mind.occupation.role="resident"
 consumer.human_mind.aim="ECO_BUILD_FLOOR"
 var raw:int=T.stock_price(T.trade_price(w,"ECO_WOOD",true),6,0);var sale:int=T.stock_price(T.trade_price(w,"ECO_PLANK",true),2,0)
 stock(w,producer,{"ECO_WOOD":6});w.trainers[mo].money=raw*4;w.trainers[co].money=sale
 var funds:int=raw*4+sale
 w.player_obstacle=w.pos(m.cell)
 N.execute(w,m)
 ck(T.bag(w,mo).quantity("ECO_WOOD")==4 and T.money(w,po)==raw*4,"native merchant purchases actual input")
 var state:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(state,region);var budget:Dictionary={m.uid:5}
 ledger.minute=660;state.minute=660
 Macro.human_farm_work(state,ledger,budget)
 ck(int(state.trainers[mo].bag.get("ECO_PLANK",0))==0,"insufficient dormant craft minutes cannot create output")
 for minute in [720,780]:
  ledger.minute=minute;state.minute=minute;budget={m.uid:10}
  Macro.human_farm_work(state,ledger,budget)
  ck(budget[m.uid]==(5 if minute==720 else 0),"partial work carries forward and only unpaid minutes are charged")
 ck(state.trainers[mo].bag.get("ECO_WOOD",0)==2 and state.trainers[mo].bag.get("ECO_PLANK",0)==2,"remote manufacturing consumes raw stock and preserves reserve")
 # Consumer explicitly needs the actual output for floor construction.
 ledger.minute=840;state.minute=840;budget={consumer.uid:5,m.uid:5}
 Macro.human_farm_work(state,ledger,budget)
 ck(state.trainers[co].bag.get("ECO_PLANK",0)==1 and state.trainers[mo].bag.get("ECO_PLANK",0)==1,"remote buyer purchases manufactured good")
 ck(state.trainers[mo].money==sale and state.trainers[po].money==raw*4 and state.trainers[co].money==0,"remote actual sale proceeds conserved")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"remote processed stock and sale survive native restore")
 for minute in [660,720]:
  w.minute=minute;m.human_due=w.minute
  N.execute(w,m)
  if not ck(m.human_job.get("recipe","")=="plank","near occupation starts real timed craft"):done();return
  ck(T.bag(w,mo).quantity("ECO_PLANK")<2,"no premature output")
  w.minute=int(m.human_job.due);N.finish(w,m)
 ck(T.bag(w,mo).quantity("ECO_WOOD")==2 and T.bag(w,mo).quantity("ECO_PLANK")==2,"near raw stock and manufactured output match remote")
 w.minute=840;m.human_due=w.minute;consumer.human_due=w.minute
 N.execute(w,consumer)
 ck(T.bag(w,co).quantity("ECO_PLANK")==1 and T.money(w,mo)==sale and sale>raw,"real manufactured sale yields positive unit value added")
 ck(T.money(w,mo)+T.money(w,po)+T.money(w,co)==funds,"whole supply chain wallet conservation")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"near processing and native wallet journal restore")
 done()
