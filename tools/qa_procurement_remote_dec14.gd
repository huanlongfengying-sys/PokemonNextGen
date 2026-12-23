extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 w.minute=600
 var resource:Dictionary={};var stand:=Vector2i(-1,-1);var player:=Vector2i(-1,-1)
 for r in w.resources.values():
  if r.kind!="ore" or r.stock<8 or not w.HumanNPC.S.safe_work(w,r):continue
  var item:String=w.HumanNPC.S.material_item(w,r)
  if item not in w.HumanNPC.PROCUREMENT_ITEMS or w.Trainer.trade_price(w,item,true)<=0:continue
  for d in w.DIRS:
   var q:Vector2i=w.pos(r.cell)+d
   if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
   for f in w.DIRS:
    var t:Vector2i=q+f
    if w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.distance(t,w.pos(r.cell))>1:
     resource=r;stand=q;player=t;break
   if not resource.is_empty():break
  if not resource.is_empty():break
 if not ck(not resource.is_empty(),"natural ore and adjacent legal seller/customer sites"):done();return
 var id:String=w.spawn("HUMAN",stand,"MALE",false,[],false)
 if not ck(id!="","native merchant"):done();return
 var a:Dictionary=w.animals[id];var who:=Settlement.owner(a)
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.sleep_pressure=0.0;a.stress=0.0
 a.human_mind.occupation={"region":region,"role":"merchant","door":a.cell.duplicate()}
 w.Trainer.register(w,w.Trainer.PLAYER,0)
 var item:String=w.HumanNPC.S.material_item(w,resource)
 var old:int=resource.stock
 if not ck(w.HumanNPC.request_procurement(w,player,id,item,1),"actual player order from contact"):done();return
 ck(not w.RegionalMigration.market_due(w,a),"outstanding order prevents voluntary merchant departure")
 var state:Dictionary=w.snapshot()
 state.trainers.erase(w.Trainer.PLAYER)
 var ledger=Macro.Ledger.new(state,region)
 var budget:Dictionary={id:0}
 Macro.human_farm_work(state,ledger,budget)
 ck(state.resources[resource.id].stock==old and state.trainers[who].bag.is_empty(),"no dormant labor means no free order supply")
 budget[id]=5
 Macro.human_farm_work(state,ledger,budget)
 ck(budget[id]==0 and state.trainers[who].bag.get(item,0)>0 and state.resources[resource.id].stock<old,"paid dormant merchant takes actual finite ore")
 ck(state.animals[id].human_mind.procurement.item==item and state.trainers[who].get("money",0)==0,"order remains unpaid until player buys")
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))
 ck(restored!=null and restored.animals[id].human_mind.procurement.item==item and restored.Trainer.bag(restored,who).quantity(item)>0,"native reload retains exact merchant and fulfilled stock")
 done()
