extends "res://tools/qa_fieldwork_six_native_dec12.gd"
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(10,75):
  for x in range(10,75):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.RIGHT,p+Vector2i.RIGHT*4,p+Vector2i.RIGHT*8,p+Vector2i.DOWN*8,p+Vector2i.UP,p+Vector2i.LEFT].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.region_id(q)==w.region_id(p)):continue
   if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<12):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"real clear ground"):done();return
 var hid:String=w.spawn("HUMAN",at+Vector2i.RIGHT*8,"MALE",false,[],true)
 var bid:String=w.spawn("ARBOK",at,"MALE",false,[],true)
 var xid:String=w.spawn("PINSIR",at+Vector2i.RIGHT*2,"MALE",false,[],true)
 var yid:String=w.spawn("SCYTHER",at+Vector2i.DOWN*8,"MALE",false,[],true)
 if not ck(not [hid,bid,xid,yid].has(""),"native subjects"):done();return
 var h:Dictionary=w.animals[hid];var boss:Dictionary=w.animals[bid];var x:Dictionary=w.animals[xid];var y:Dictionary=w.animals[yid]
 var who:String=w.HumanNPC.owner(h);h.energy=100.0
 boss.nature="BRAVE";boss.ecology_home=w.xy(at);boss.energy=100.0;boss.hunger=10.0;boss.thirst=10.0
 w.individual.update_level(boss,60);boss.hp=w.Vitals.maximum(boss)
 w.individual.update_level(x,12);x.hp=w.Vitals.maximum(x)
 w.Competition.yield_to(w,x,boss,{"kind":"territory","resource":"","center":w.xy(at)})
 ck(w.recent_events("overlord_ascended").is_empty(),"one victory cannot create overlord")
 w.minute+=720
 w.Competition.yield_to(w,y,boss,{"kind":"territory","resource":"","center":w.xy(at+Vector2i.DOWN*8)})
 ck(w.Tribes.Strategy.influence(w,boss).active and w.recent_events("overlord_ascended").size()==1,"native territorial evidence creates ascension")
 var f=F.new()
 h.cell=w.xy(at+Vector2i.RIGHT*8);h.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
 var lead:=row(f,w,w.pos(h.cell),"ascended",bid,who)
 ck(not lead.is_empty(),"visible ascension encounter")
 if not lead.is_empty():ck(f.perform(w,h,lead).ok,"actual safe observation")
 w.minute+=5
 w.Competition.yield_to(w,boss,x,{"kind":"territory","resource":"","center":w.xy(at)})
 ck(not w.Tribes.Strategy.influence(w,boss).active and w.recent_events("overlord_fallen").any(func(e):return e.uid==bid),"native loss changes overlord status")
 ck(not row(f,w,w.pos(h.cell),"fallen",bid,who).is_empty() and row(f,w,w.pos(h.cell),"ascended",bid,who).is_empty(),"old ascension expires, actual fallen appears")
 ck(w.recent_events("underdog_victory").any(func(e):return e.uid==xid),"lower-level challenger receives real withdrawal receipt")
 # Actual visible shiny fixture, no random spawn bonus or IV disclosure.
 y.shiny=true
 var pos_y:Vector2i=w.pos(y.cell)
 var seen:=false
 for d in w.DIRS:
  var q:=pos_y+d*3
  if w.inside(q) and w.walkable(q) and w.Trainer.physical_contact(w,q,y,8) and not row(f,w,q,"shiny",yid,who).is_empty():seen=true;break
 ck(seen,"existing visible shiny actor produces lead")
 # Real hostile contact (canonical model hit) and later physical pursuit.
 w.Defense.clear(w,boss,"fixture");w.Defense.clear(w,x,"fixture");w.Motor.cancel_walk(boss)
 boss.cell=w.xy(at);boss.erase("rt_position")
 h.cell=w.xy(at+Vector2i.RIGHT);h.erase("rt_position")
 w.motion_grid.clear();w.motion_index_cache={}
 boss.spar_retry=0;boss.hp=w.Vitals.maximum(boss);boss.hp_residual=0.0
 var damage:int=ceili(float(boss.hp)*0.21)
 ck(w.hit(h,boss,damage,false,{"hostile":true}),"native hostile damage")
 ck(w.Relations.interaction_record(boss,who,w.minute).get("data",{}).get("reason")=="hostile_injury","real injury creates personal grievance")
 w.Defense.clear(w,boss,"fixture")
 boss.energy=100.0;boss.hunger=10.0;boss.thirst=10.0
 # Recover after injury before making the decision; this fixture is not a
 # natural healing or elapsed-time simulation.
 boss.hp=w.Vitals.maximum(boss);boss.hp_residual=0.0
 # Isolate the pursuit stance from the earlier competitive fixture.
 w.motion_grid.clear();w.motion_index_cache={}
 var chase:=Vector2i(-1,-1)
 for yy in range(12,72):
  for xx in range(12,72):
   var p:=Vector2i(xx,yy);var q:=p+Vector2i.RIGHT*4
   if not w.walkable(p) or not w.walkable(q) or not w.SpatialMotion.landing_clear(w,boss,p) or not w.SpatialMotion.landing_clear(w,boss,p+Vector2i.RIGHT) or not w.SpatialMotion.player_clear(w,q,q):continue
   if not w.Motor.clear(w,boss,Vector2(p)*32.0,Vector2(p+Vector2i.RIGHT)*32.0):continue
   boss.cell=w.xy(p);boss.erase("rt_position")
   h.cell=w.xy(q);h.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
   if w.Defense.human_visible(w,boss,h):chase=p;break
  if chase.x>=0:break
 if not ck(chase.x>=0,"legal actor-sized pursuit stance"):done();return
 boss.ecology_home=w.xy(chase+Vector2i.DOWN*16)
 ck(w.Defense.vengeance(w,boss,who),"strong recovered individual remembers attacker")
 var policy:Dictionary=w.Defense.human_policy(w,boss,who,w.pos(h.cell))
 ck(policy.get("revenge",false),"personal grievance outside home")
 print("PURSUIT_VIS ",w.Defense.human_visible(w,boss,h)," grounded ",w.Defense.grounded(boss)," policy ",policy," hp ",boss.hp," cells ",boss.cell," ",h.cell)
 w.Defense.observe_enemies(w,boss)
 print("PURSUIT_DEF ",boss.get("defense",{}))
 var before:Vector2i=w.pos(boss.cell)
 w.Defense.tick(w,boss)
 ck(w.recent_events("wild_pursuit_step").any(func(e):return e.uid==bid and e.data.target==hid),"actual pursuit motor admitted")
 for i in range(240):
  if not boss.has("rt_walk"):break
  w.Motor.advance_walk(w,boss)
 ck(w.distance(w.pos(boss.cell),w.pos(h.cell))<w.distance(before,w.pos(h.cell)),"physical chase closes distance")
 var far:=Vector2i(-1,-1)
 for yy in range(chase.y-12,chase.y+13):
  for xx in range(chase.x-12,chase.x+13):
   var q:=Vector2i(xx,yy)
   if w.inside(q) and w.distance(q,w.pos(boss.cell))>7 and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):far=q;break
  if far.x>=0:break
 if not ck(far.x>=0,"legal distant human stance"):done();return
 h.cell=w.xy(far);h.erase("rt_position");w.motion_grid.clear()
 w.Defense.tick(w,boss)
 ck(not w.Defense.active(boss),"outside perception cannot track by hidden coordinate")
 ck(S.restore_native("7,5",w.snapshot())!=null,"native saved grievances and strategic receipts")
 done()

