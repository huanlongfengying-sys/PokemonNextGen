extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="7,5";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native regional world"):done();return
 var seed:="APRIPLUM_ROYAL_SEED";var berries=w.Entities.Berries
 if not ck(berries.plantable(seed) and not berries.wild_food(seed),"actual rare medicinal seed not edible"):done();return
 var coords:Array=[]
 for y in range(5,w.map_height-5):
  for x in range(5,w.map_width-5):
   var p:=Vector2i(x,y)
   if not berries.can_plant(w,seed,p):continue
   var soil:Dictionary=w.Entities.soil_at(w,p)
   if soil.moisture<40 or soil.fertility<30:continue
   for d in w.DIRS:
    var q:Vector2i=p+d
    if w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q):coords=[p,q];break
   if not coords.is_empty():break
  if not coords.is_empty():break
 if not ck(coords.size()==2,"actual fertile crop site"):done();return
 w.minute=600
 var uid:String=w.spawn("HUMAN",coords[1],"MALE",false,[],true)
 if not ck(uid!="","native farmer"):done();return
 var a:Dictionary=w.animals[uid]
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0;a.social=0.0
 var who:=Settlement.owner(a)
 stock(w,a,{seed:1,"ORANBERRY":6})
 # The new staple work must consume a food seed before a rare luxury crop,
 # while preserving the original nonfood seed and ordinary cultivation rules.
 var staple_world=Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))
 if not ck(staple_world!=null,"staple scenario loads original world"):done();return
 var farmer:Dictionary=staple_world.animals[uid]
 stock(staple_world,farmer,{"ORANBERRY":100})
 var pantry=staple_world.Trainer.bag(staple_world,who)
 var before_seed:int=pantry.quantity("ORANBERRY")
 print("STAPLE_RESERVE ",staple_world.HumanNPC.Brain.food_budget(staple_world,farmer,pantry.snapshot(),staple_world.HumanNPC.E.GOODS))
 ck(staple_world.HumanNPC.farm(staple_world,farmer,true),"staple cultivation takes native action")
 if not ck(not farmer.human_mind.get("crops",[]).is_empty(),"staple produces physical crop"):done();return
 var staple:Dictionary=staple_world.resources[farmer.human_mind.crops[0]]
 ck(berries.id_of(staple)=="ORANBERRY" and staple_world.Trainer.bag(staple_world,who).quantity("ORANBERRY")==before_seed-1 and staple_world.Trainer.bag(staple_world,who).quantity(seed)==1,"food seed consumed, rare seed untouched")
 ck(staple.environment.products.fruit==0 and farmer.energy==98.0,"no free harvest or labor")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(staple_world.snapshot())))!=null,"staple crop restores")
 var baseline:Dictionary=w.snapshot()
 var ledger=Macro.Ledger.new(baseline,region)
 var budget:Dictionary={uid:0}
 Macro.human_settlement_work(baseline,ledger,budget)
 ck(baseline.trainers[who].bag.get(seed,0)==1,"no remote labor means no planting")
 budget[uid]=5
 Macro.human_settlement_work(baseline,ledger,budget)
 var remote:Dictionary=baseline.animals[uid]
 ck(budget[uid]==0 and baseline.trainers[who].bag.get(seed,0)==0 and remote.human_mind.get("crops",[]).size()==1,"dormant paid original crop planting")
 if remote.human_mind.get("crops",[]).is_empty():done();return
 var crop_id:String=remote.human_mind.crops[0]
 var crop:Dictionary=baseline.resources[crop_id]
 ck(berries.id_of(crop)=="APRIPLUM_ROYAL" and remote.human_mind.crop_region==region and remote.energy==98.0,"rare variety and regional provenance, energy paid")
 ck(baseline.events.any(func(e):return e.kind=="remote_human_farm" and e.uid==uid and e.data.minutes==5),"actual remote farm time receipt")
 var restored=Session.restore_native(region,JSON.parse_string(JSON.stringify(baseline)))
 if not ck(restored!=null,"planted rare crop persists through native reload"):done();return
 # Same actor uses the same native cultivation executor near the player.
 ck(w.HumanNPC.farm(w,a) and a.human_mind.crops.size()==1 and w.Trainer.bag(w,who).quantity(seed)==0,"near farmer spends original rare seed")
 var planted:Dictionary=w.resources[a.human_mind.crops[0]]
 var grown_soil:Dictionary=w.Entities.soil_at(w,w.pos(planted.cell))
 var hours:int=4*int(berries.rows()[berries.id_of(planted)].stage_hours)
 var prior_soil:int=grown_soil.fertility
 for i in range(hours):
  w.minute+=60
  berries.hourly(w,planted,grown_soil)
 var fruit:int=planted.environment.products.fruit
 ck(fruit>0 and grown_soil.fertility<prior_soil and berries.stage(planted)==4,"original hourly growth consumes actual soil fertility")
 if fruit<=0:done();return
 # The same real mature plant is then collected by a dormant resident.
 var state:Dictionary=w.snapshot()
 var grown=Macro.Ledger.new(state,region)
 var work:Dictionary={uid:5}
 var old_count:int=state.trainers[who].bag.get("APRIPLUM_ROYAL",0)
 ck(not Settlement.eligible(grown,grown.animals[uid]),"ripe nighttime crop respects normal rest window")
 Macro.human_settlement_work(state,grown,work)
 ck(work[uid]==5 and state.resources[planted.id].environment.products.fruit==fruit,"no nighttime farming or free labor")
 grown.minute=int(grown.minute/1440)*1440+600
 state.minute=grown.minute
 Macro.human_settlement_work(state,grown,work)
 ck(work[uid]==0 and state.resources[planted.id].environment.products.fruit<fruit and state.trainers[who].bag.get("APRIPLUM_ROYAL",0)>old_count,"dormant harvest produces actual bag fruit and debits plant")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"harvest stock persists in original native world")
 # A new region with the same coordinate-named plants cannot inherit stewardship.
 var prior_list:Array=a.human_mind.crops.duplicate()
 a.human_mind.crop_region="99,99"
 a.energy=40.0
 w.HumanNPC.farm(w,a)
 ck(not prior_list.is_empty() and a.human_mind.crops.is_empty() and a.human_mind.crop_region==region,"old region crop references not reused locally")
 done()
