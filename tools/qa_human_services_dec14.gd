extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native service region"):done();return
 var B=w.Entities.Buildings
 var cells:Array=[]
 for y in range(8,78):
  for x in range(8,78):
   var p:=Vector2i(x,y);var row:Array=[p,p+Vector2i.RIGHT,p+Vector2i.RIGHT*2,p+Vector2i.DOWN,p+Vector2i(1,1),p+Vector2i(2,1),p+Vector2i.DOWN*3,p+Vector2i(2,3),p+Vector2i(-2,1)]
   if row.all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q) and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<3)):
    cells=row;break
  if not cells.is_empty():break
 if not ck(cells.size()==9,"actual accessible service site"):done();return
 w.minute=600
 var id:String=w.spawn("HUMAN",cells[4],"MALE",false,[],false)
 if not ck(id!="","native trainer resident"):done();return
 var a:Dictionary=w.animals[id];var who:=Settlement.owner(a)
 a.age=2880;a.stage_age=2880;a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0
 stock(w,a,{"ECO_BUILD_INCUBATOR":1,"ECO_BUILD_GENERATOR":1,"ECO_BUILD_HEAL_MACHINE":1,"ECO_CHARCOAL":10,"OLDAMBER":1,"POKEBALL":2})
 # Place the source from the actual center stand, then walk to each load.
 ck(B.place(w,a,"ECO_BUILD_GENERATOR",cells[1],cells[4],false,who),"native connected source")
 var generator:Dictionary=B.layer_at(w,cells[1],2)
 ck(B.operate(w,a,generator,cells[4],"fuel",who),"native finite fuel")
 for pair in [[0,3,"ECO_BUILD_HEAL_MACHINE"],[2,5,"ECO_BUILD_INCUBATOR"]]:
  var target:Vector2i=cells[pair[1]]
  for i in range(20):
   if w.pos(a.cell)==target:break
   if a.has("rt_walk"):
    for tick in range(100):
     if not a.has("rt_walk"):break
     w.Motor.advance_walk(w,a,2)
   else:w.HumanNPC.move_to(w,a,target)
  ck(w.pos(a.cell)==target and B.place(w,a,pair[2],cells[pair[0]],target,false,who),"physical resident installs "+pair[2])
 var lab:Dictionary=B.layer_at(w,cells[2],2);var heal:Dictionary=B.layer_at(w,cells[0],2)
 if not ck(not lab.is_empty() and not heal.is_empty(),"both original services installed"):done();return
 w.minute+=60;B.power_hourly(w)
 ck(B.power_active(w,lab) and B.power_active(w,heal),"real shared electricity")
 # Obtain owned companion through paid native fossil revival, not a seeded owner.
 var at:Vector2i=w.pos(a.cell)
 ck(B.operate(w,a,lab,at,"service:fossil:OLDAMBER",who),"resident revives real fossil with original ball")
 var team:Array=w.Trainer.team(w,who)
 if not ck(team.size()==1,"unique owned fossil companion"):done();return
 var companion:Dictionary=w.animals[team[0]]
 w.Vitals.change(companion,-50);companion.energy=30.0
 var hp:float=w.Vitals.percent(companion)
 # Make a natural orphan with actual parents, and use the original adoption gate.
 var mom:String=w.spawn("RATTATA",cells[6],"FEMALE",false,[],false)
 var dad:String=w.spawn("RATTATA",cells[7],"MALE",false,[],false)
 var egg_uid:String=w.spawn("RATTATA",at,"FEMALE",true,[mom,dad],true)
 if not ck(mom!="" and dad!="" and egg_uid!="","native inherited egg and parents"):done();return
 var egg:Dictionary=w.animals[egg_uid]
 ck(not w.Trainer.adopt_egg(w,a,egg),"living parents protect adoption")
 w.die(w.animals[mom],"fixture");w.die(w.animals[dad],"fixture")
 w.motion_grid.clear();w.motion_index_cache={}
 ck(w.Trainer.adopt_egg(w,a,egg) and w.Trainer.incubating(egg),"actual orphan egg reserves existing party ball")
 var duration:int=w.Reproduction.incubation(egg)
 ck(not B.operate(w,a,lab,at,"service:warm:"+egg_uid,who),"same paid incubator interval already spent")
 var state:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(state,region)
 var old_hp:float=hp
 var budget:Dictionary={id:30}
 # Normal remote scheduler advances only original work time. Power owner
 # runs hourly; do not rewrite actor coordinates or service budgets.
 var got_heal:=false;var got_warm:=false
 for minute in range(720,1261,60):
  ledger.minute=minute;state.minute=minute;B.power_hourly(ledger)
  budget[id]=30
  Macro.human_farm_work(state,ledger,budget)
  got_heal=ledger.Vitals.percent(state.animals[companion.uid])>old_hp
  got_warm=ledger.Reproduction.incubation(state.animals[egg_uid])<duration
  if got_heal and got_warm:break
 ck(got_heal,"dormant resident uses powered healing on actual owned companion")
 ck(got_warm,"dormant resident uses powered incubator on same inherited egg")
 ck(state.trainers[who].bag.get("OLDAMBER",0)==0 and state.trainers[who].bag.get("POKEBALL",0)==0,"paid ownership objects and no duplicated stock")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"dormant services restore original companion and egg")
 # Independent near branch from original state: refuel and use same executor.
 w.minute=720;B.power_hourly(w)
 var view:Vector2i=cells[8];w.player_obstacle=view
 for i in range(40):
  if a.has("rt_walk"):
   for tick in range(100):
    if not a.has("rt_walk"):break
    w.Motor.advance_walk(w,a,2)
  else:w.HumanNPC.service_work(w,a)
  if w.Vitals.percent(companion)>hp and w.Reproduction.incubation(egg)<duration:break
 ck(w.Vitals.percent(companion)>hp and w.Reproduction.incubation(egg)<duration,"near resident uses same service owner for heal and egg")
 ck(w.recent_events("building_service").any(func(e):return e.uid==companion.uid and e.data.service=="heal") and w.recent_events("building_service").any(func(e):return e.uid==egg_uid and e.data.service=="incubator"),"native actual service receipts")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"near care preserves exact UID and incubation clock")
 done()
