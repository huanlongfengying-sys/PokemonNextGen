extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="7,5";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native region"):done();return
 w.minute=600
 var src:Dictionary={};var at:=Vector2i(-1,-1)
 for r in w.resources.values():
  if r.kind!="seed" or r.stock<=0:continue
  for d in w.DIRS:
   var q:Vector2i=w.pos(r.cell)+d
   if w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q):src=r;at=q;break
  if not src.is_empty():break
 if not ck(not src.is_empty(),"actual finite seed source"):done();return
 var uid:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 if not ck(uid!="","actual resident body"):done();return
 var a:Dictionary=w.animals[uid]
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=70.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 var old:int=src.stock;var energy:float=a.energy;var initial:=w.snapshot()
 ck(w.HumanNPC.seed_within(w,a,1),"native emergency seed intake")
 ck(src.stock<old and a.hunger<70 and a.energy<energy and a.seed_eaten==old-src.stock,"real stock, hunger and effort")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"seed receipt native restore")
 var ledger=Macro.Ledger.new(initial,region)
 ck(ledger.load_identity(),"remote identity")
 var remote:Dictionary=initial.animals[uid];var rr:Dictionary=initial.resources[src.id]
 var f:=Macro.food_row(initial,remote,rr)
 ck(f.get("fallback",false) and f.kind=="seed","remote human shares seed policy")
 ck(Macro.consume_food(initial,ledger,remote,src.id,f,w.Profiles.get_profile(remote)),"remote original seed debit")
 ck(rr.stock==src.stock and remote.seed_eaten==a.seed_eaten,"native and remote finite seed accounting agree")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(initial)))!=null,"remote seed state restore")
 # Existing native berry plot and water container. Test inputs are finite
 # opening fixture stock, not produced by the new orchard routine.
 var crop:Dictionary={};var plot:=Vector2i(-1,-1);var stand:=Vector2i(-1,-1)
 for y in range(5,w.map_height-5):
  for x in range(5,w.map_width-5):
   var q:=Vector2i(x,y)
   if not w.Entities.Berries.can_plant(w,"ORANBERRY",q):continue
   for d in w.DIRS:
    var r:Vector2i=q+d
    if w.walkable(r) and w.resource_at(r)=="" and w.SpatialMotion.player_clear(w,r,r):plot=q;stand=r;break
   if plot.x>=0:break
  if plot.x>=0:break
 if not ck(plot.x>=0,"legal orchard location"):done();return
 var farmer_id:String=w.spawn("HUMAN",stand,"FEMALE",false,[],true)
 if not ck(farmer_id!="","native orchard worker"):done();return
 var b:Dictionary=w.animals[farmer_id];b.age=2880;b.stage_age=2880;b.energy=100.0;b.hunger=0.0;b.thirst=0.0;b.stress=0.0;b.sleep_pressure=0.0
 b.human_mind.home={"region":region,"cell":b.cell.duplicate()}
 stock(w,b,{"ORANBERRY":2,"ECO_CANTEEN_FULL":1})
 var who:=Settlement.owner(b)
 if not ck(w.Entities.Berries.plant_selected(w,"ORANBERRY",stand,plot,who),"original real berry planting"):done();return
 crop=w.resources[w.resource_at(plot)]
 var soil:Dictionary=w.Entities.soil_at(w,plot);soil.moisture=20
 var saved:=w.snapshot()
 ck(w.HumanNPC.orchard_work(w,b,4)==0 and soil.moisture==20,"insufficient labor does not irrigate")
 ck(w.HumanNPC.orchard_work(w,b,5)==5 and soil.moisture==40,"actual five-minute orchard work")
 ck(w.Trainer.bag(w,who).quantity("ECO_CANTEEN_FULL")==0 and w.Trainer.bag(w,who).quantity("ECO_CANTEEN")==1 and b.energy==98.0,"water container and effort paid")
 ledger=Macro.Ledger.new(saved,region);ck(ledger.load_identity(),"remote orchard identity")
 var rb:Dictionary=saved.animals[farmer_id];var budget:Dictionary={farmer_id:5}
 Macro.human_farm_work(saved,ledger,budget)
 ck(budget[farmer_id]==0 and saved.soil[w.key(plot)].moisture==40 and saved.trainers[who].bag.get("ECO_CANTEEN",0)==1,"dormant same irrigation and labor")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(saved)))!=null,"irrigation native restore")
 done()
