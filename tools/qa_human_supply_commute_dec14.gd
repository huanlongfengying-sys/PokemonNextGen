extends "res://tools/qa_world_market_dec13.gd"
func run():
 if "--urgent-supply" in OS.get_cmdline_user_args():urgent_supply();return
 var region:="7,5";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"real regional map"):done();return
 w.minute=605
 var at:=Vector2i(-1,-1);var dest:=Vector2i(-1,-1)
 for y in range(6,w.map_height-6):
  for x in range(6,w.map_width-6):
   var q:=Vector2i(x,y);var good:=true
   for i in range(7):
    var p:=q+Vector2i(i,0)
    if not w.walkable(p) or w.resource_at(p)!="" or not w.SpatialMotion.player_clear(w,p,p):good=false;break
   if good:at=q;dest=q+Vector2i(6,0);break
  if at.x>=0:break
 if not ck(at.x>=0,"actual six-cell traversable strip"):done();return
 var uid:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 if not ck(uid!="","native resident"):done();return
 var a:Dictionary=w.animals[uid];a.age=2880;a.stage_age=2880;a.hunger=0.0;a.thirst=0.0;a.energy=100.0;a.sleep_pressure=0.0;a.stress=0.0;a.human_due=w.minute
 a.human_mind.home={"region":region,"cell":a.cell.duplicate()}
 w.player_obstacle=Vector2i(-1,-1)
 ck(not w.HumanNPC.near_player(w,a) and w.HumanNPC.wants_work(w,a),"off-camera healthy resident retains real work owner")
 ck(not w.RemoteCohorts.eligible(w,a),"generic quiet rest cannot claim detailed human")
 stock(w,a,{"ECO_RAW_METAL":3,"ECO_CORD":1})
 ck(w.HumanNPC.supply_project(w,a,"ECO_CANTEEN",4)==0 and w.Trainer.bag(w,Settlement.owner(a)).quantity("ECO_RAW_METAL")==3,"no unpaid manufacturing")
 var before:=w.snapshot()
 # Both decisions start from precisely the same canonical state and paid budget.
 var reference:=before.duplicate(true);var candidate:=before.duplicate(true)
 var ref_ledger=Macro.Ledger.new(reference,region);var new_ledger=Macro.Ledger.new(candidate,region)
 ref_ledger.set_meta("human_route_query_reuse",false)
 ref_ledger.set_meta("remote_scoped_sweeps",false)
 var ref_budget:Dictionary={uid:12};var new_budget:Dictionary={uid:12};var query:Dictionary={}
 var ref_ok:bool=Macro.human_paid_move(reference,ref_ledger,reference.animals[uid],dest,12,ref_budget)
 var new_ok:bool=Macro.human_paid_move(candidate,new_ledger,candidate.animals[uid],dest,12,new_budget,false,query)
 ck(ref_ok and new_ok and reference==candidate and ref_budget==new_budget and query.is_empty(),"scoped route reuse preserves complete paid movement state and invalidates after commit")
 # Compare physical BFS and prefix against the exhaustive collision
 # owner with the actual local map's bodies, not a synthetic empty grid.
 var ra:Dictionary=reference.animals[uid];var ca:Dictionary=candidate.animals[uid]
 var rm:Array=Macro.movement_context(ref_ledger,ra);var cm:Array=Macro.movement_context(new_ledger,ca)
 var paths_equal:=true;var checked:=0;var old_us:=0;var new_us:=0
 for goal in [at,at+Vector2i(0,1),dest+Vector2i(0,3),dest+Vector2i(3,0),dest+Vector2i(-4,2)]:
  var stamp:=Time.get_ticks_usec();var rp:=Macro.physical_supply_path(ref_ledger,ra,[goal],12,rm);old_us+=Time.get_ticks_usec()-stamp
  stamp=Time.get_ticks_usec();var cp:=Macro.physical_supply_path(new_ledger,ca,[goal],12,cm);new_us+=Time.get_ticks_usec()-stamp
  paths_equal=paths_equal and rp==cp and Macro.swept_prefix(ref_ledger,ra,rp,rm)==Macro.swept_prefix(new_ledger,ca,cp,cm)
  checked+=1
 ck(paths_equal and checked==5 and rm.size()>4 and reference==candidate,"scoped physical supply search preserves exhaustive paths and state")
 print("SUPPLY_SWEEP_PROOF ",JSON.stringify({"queries":checked,"bodies":rm.size(),"reference_us":old_us,"candidate_us":new_us}))
 var ledger=Macro.Ledger.new(before,region)
 ck(ledger.load_identity(),"detached native ledger")
 var b:Dictionary=before.animals[uid];var budget:Dictionary={uid:12};var energy:float=b.energy
 ck(Macro.human_paid_move(before,ledger,b,dest,12,budget),"continuous coarse work travel")
 ck(w.pos(b.cell)==dest and budget[uid]==0 and b.energy<energy,"six actual edges cost twelve minutes and energy")
 ck(not Macro.human_paid_move(before,ledger,b,at,12,budget) and w.pos(b.cell)==dest,"no travel with exhausted labor")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(before)))!=null,"paid endpoint and UID restore")
 a.activity="observe";a.human_due=w.minute
 var duration:int=w.HumanNPC.supply_project(w,a,"ECO_CANTEEN")
 ck(duration>0 and not a.human_job.is_empty() and w.Trainer.bag(w,Settlement.owner(a)).quantity("ECO_CANTEEN")==0,"native manufacturing starts actual timed job")
 w.minute=int(a.human_job.due)
 w.HumanNPC.finish(w,a)
 ck(w.Trainer.bag(w,Settlement.owner(a)).quantity("ECO_CANTEEN")==1 and w.Trainer.bag(w,Settlement.owner(a)).quantity("ECO_RAW_METAL")==0,"finished native job consumes original ingredients")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"manufacturing persists")
 done()

# Read actual existing city checkpoint into an isolated ledger. No
# supplies injected, no saved endpoint replaced. Verify urgent movement
# does not authorize elective labor and actually pays the available time.
func urgent_supply():
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_checkpoint_dec14.json"))
 var state:Dictionary=doc.snapshot.ecology;var region:String=doc.snapshot.regional_world.active
 var ledger=Macro.Ledger.new(state,region)
 if not ck(ledger.load_identity(),"actual city identity loaded"):done();return
 var uid:="wild:caterpie:6503799628370513"
 var a:Dictionary=state.animals[uid];var old:Array=a.cell.duplicate();var hunger:float=a.hunger;var thirst:float=a.thirst;var energy:float=a.energy
 var goal:Vector2i=ledger.pos(a.cell)+Vector2i.LEFT
 var budget:Dictionary={uid:20}
 ck(not Settlement.eligible(ledger,a),"urgent resident cannot perform elective work")
 ck(not Macro.human_paid_move(state,ledger,a,goal,24,budget) and budget[uid]==20,"ordinary commute still denied")
 ck(Macro.human_survival_work(state,ledger,a,4)==0 and a.cell==old,"insufficient elapsed time denied")
 var paid:int=Macro.human_survival_work(state,ledger,a,20)
 print("URGENT_ACTUAL ",JSON.stringify({"uid":uid,"paid":paid,"before":old,"after":a.cell,"needs_before":[hunger,thirst,energy],"needs_after":[a.hunger,a.thirst,a.energy],"events":state.events.slice(-8)}))
 ck(paid>0 and paid<=20 and (a.cell!=old or a.hunger<hunger or a.thirst<thirst),"actual needy resident uses real supply or paid approach")
 ck(not ledger.human_move.is_valid(),"no leaked movement callback")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(state)))!=null,"same resident and paid state native restore")
 done()
