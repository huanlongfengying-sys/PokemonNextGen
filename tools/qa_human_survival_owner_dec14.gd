extends "res://tools/qa_world_market_dec13.gd"
func run():
 var region:="7,5";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"native map"):done();return
 w.minute=600
 var src:Dictionary={};var at:=Vector2i(-1,-1)
 for r in w.resources.values():
  if r.kind!="seed" or r.stock<=0:continue
  for d in w.DIRS:
   var q:Vector2i=w.pos(r.cell)+d
   if w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q):src=r;at=q;break
  if not src.is_empty():break
 if not ck(not src.is_empty(),"finite native food contact"):done();return
 var uid:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 if not ck(uid!="","native resident"):done();return
 var a:Dictionary=w.animals[uid]
 a.age=2880;a.stage_age=2880;a.energy=80.0;a.hunger=80.0;a.thirst=0.0;a.stress=0.0;a.sleep_pressure=0.0;a.human_due=w.minute
 w.player_obstacle=Vector2i(-1,-1)
 ck(not w.HumanNPC.near_player(w,a),"off-camera detailed resident without party")
 ck(w.HumanNPC.wants_work(w,a),"urgent human owner admitted beyond camera")
 var prior:int=src.stock
 a.activity="observe"
 # Existing carried meal has priority and is actually consumed.
 stock(w,a,{"ECO_COOKED_FRUIT":1})
 w.HumanNPC.advance(w,{uid:true},{})
 ck(w.Trainer.bag(w,Settlement.owner(a)).quantity("ECO_COOKED_FRUIT")==0 and a.hunger<80,"off-camera scheduler consumes actual carried meal")
 ck(src.stock==prior,"no fictitious seed debit")
 a.hunger=80.0;a.human_due=w.minute
 ck(w.HumanNPC.seed_within(w,a,1) and src.stock<prior,"real adjacent seed paid")
 a.hunger=80.0;a.human_due=w.minute
 var goal:Vector2i=at+w.DIRS[0]
 if not w.inside(goal):goal=at
 a.forage_search={"goal":w.xy(goal),"until":w.minute+60,"history":[]}
 w.FoodSearch.continue_search(w,a,{"forage_goal":w.xy(goal)})
 ck(not a.forage_search.has("goal") and not a.has("rt_walk"),"old animal scouting route hands back to human owner")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native owner and paid intake restore")
 done()
