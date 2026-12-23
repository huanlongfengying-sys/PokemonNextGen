extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 var cells:Array=[]
 for y in range(5,85):
  for x in range(5,85):
   var p:=Vector2i(x,y);var row:Array=[p,p+Vector2i.RIGHT,p+Vector2i.DOWN*2]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q)):
    cells=row;break
  if not cells.is_empty():break
 if not ck(cells.size()==3,"actual adjacent family sites"):done();return
 w.minute=600
 var residents:Array=[]
 for p in cells:
  var id:String=w.spawn("HUMAN",p,"MALE",false,[],false)
  if not ck(id!="","native individual resident"):done();return
  var a:Dictionary=w.animals[id]
  a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
  residents.append(a)
 var a:Dictionary=residents[0];var b:Dictionary=residents[1];var stranger:Dictionary=residents[2]
 for h in [a,b]:
  h.human_mind.home={"region":region,"cell":w.xy(cells[0])}
 stranger.human_mind.home={"region":region,"cell":w.xy(cells[2])}
 for pair in [[a,b],[b,a]]:
  pair[0].relationships[pair[1].uid]={"affinity":80,"trust":80,"contact_minutes":120,"last_contact":w.minute}
 var own:=Settlement.owner(a);var donor:=Settlement.owner(b);var other:=Settlement.owner(stranger)
 stock(w,b,{"ORANBERRY":3})
 a.hunger=65.0;stranger.hunger=65.0
 ck(Settlement.same_household(w,a,b) and not Settlement.same_household(w,stranger,b),"trusted same-home household only")
 ck(Settlement.buy_need(w,stranger,false)=="" and w.Trainer.bag(w,donor).quantity("ORANBERRY")==3,"unrelated poor resident cannot confiscate food")
 var state:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(state,region)
 var budget:Dictionary={a.uid:5,b.uid:0,stranger.uid:5}
 Macro.human_settlement_work(state,ledger,budget)
 ck(state.trainers[donor].bag.get("ORANBERRY",0)==3 and budget[a.uid]==5,"remote household donor needs paid time")
 budget[b.uid]=5
 Macro.human_settlement_work(state,ledger,budget)
 ck(state.trainers[donor].bag.get("ORANBERRY",0)==2 and state.animals[a.uid].hunger<65.0 and budget[a.uid]==0 and budget[b.uid]==0,"remote household shares finite food and labor")
 ck(state.events.any(func(e):return e.kind=="household_supply" and e.uid==b.uid),"household receipt rather than fake trade")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"dormant household native reload")
 w.player_obstacle=cells[0]
 w.HumanNPC.execute(w,a)
 ck(a.hunger<65.0 and w.Trainer.bag(w,own).quantity("ORANBERRY")==0 and w.Trainer.bag(w,donor).quantity("ORANBERRY")==2,"near household actual consumption")
 w.minute+=5;a.hunger=65.0
 ck(Settlement.buy_need(w,a,false)=="" and w.Trainer.bag(w,donor).quantity("ORANBERRY")==2,"family food reserve cannot be drained")
 ck(w.Trainer.money(w,own)==0 and w.Trainer.money(w,donor)==0 and w.Trainer.valid_money(w,w.trainers,w.animals,w.events),"no invented family cash")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native household ownership persists")
 done()
