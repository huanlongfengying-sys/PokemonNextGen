extends SceneTree
var failures:Array=[]
var checks:=0
func ck(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures.append(label)
 print("FIELD_CHAIN ",label," ",ok)
 return ok
func _initialize():call_deferred("run")
func done(g):
 print("FIELD_CHAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var f=g.fieldwork;var h:Dictionary=g.native_avatar.body(g)
 g.set_process(false);g.set_physics_process(false)
 w.minute=480
 var at:=Vector2i(-1,-1)
 for y in range(6,80):
  for x in range(6,80):
   var p:=Vector2i(x,y)
   if range(7).all(func(i):return w.walkable(p+Vector2i.RIGHT*i) and w.resource_at(p+Vector2i.RIGHT*i)=="") and w.animals.values().all(func(a):return w.distance(w.pos(a.cell),p)>8 or a.uid==h.uid):
    at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"legal physical test stand"):done(g);return
 h.cell=w.xy(at);h.erase("rt_position");w.motion_grid.clear();g.native_avatar.sync_view(g)
 var aid:String=w.spawn("PIDGEY",at+Vector2i.RIGHT,"MALE",false,[],true)
 var bid:String=w.spawn("CATERPIE",at+Vector2i.RIGHT*5,"FEMALE",false,[],true)
 if not ck(aid!="" and bid!="","native species founders"):done(g);return
 var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid]
 w.individual.update_level(a,40);a.hp=w.Vitals.maximum(a);a.hunger=65.0;a.thirst=5.0;a.energy=95.0;a.activity="rest";a.size_value=0.6
 b.hunger=5.0;b.thirst=5.0;b.energy=95.0;b.activity="rest";b.size_value=0.6
 w.motion_grid.clear()
 var started:bool=w.Birds.hunt_tick(w,a,false)
 var prey:String=a.get("bird_hunt",{}).get("prey","")
 if not ck(started and prey==bid and w.duel_of(aid)=="" and w.recent_events("hunt_started").any(func(e):return e.uid==aid),"real hunger and native hunt initiates pursuit"):
  print("HUNT_DIAG ",w.Birds.hunt_ready(w,a)," ",w.Birds.population_allows_hunt(w,a)," ",w.Profiles.prey_for(a,b)," ",a.get("bird_hunt",{}));done(g);return
 var r:Dictionary={"kind":"hunt","id":aid,"p":w.pos(a.cell),"token":prey}
 ck(f.scan(w,g.cell).any(func(e):return e.kind=="hunt" and e.id==aid),"live hunt is discoverable")
 var before:Dictionary=f.state.duplicate(true);var energy:float=h.energy
 var weak:float=f.intervention_ratio(w,h,a)
 var rejected:String=f.resolve(g,r)
 print("WEAK ",weak," ",rejected)
 ck(weak<1.0 and rejected.begins_with("猎手") and a.has("bird_hunt") and f.state==before and h.energy==energy,"weak intervention fails without credit or disturbance")
 var watch:Dictionary=r.duplicate();watch.kind="watch"
 # Observation uses a legal distant stance, not standing next to a hunter.
 var view:=Vector2i(-1,-1)
 for y in range(at.y-8,at.y+9):
  for x in range(at.x-8,at.x+9):
   var q:=Vector2i(x,y)
   if not w.inside(q) or not w.walkable(q) or w.distance(q,w.pos(a.cell))<7 or w.distance(q,w.pos(a.cell))>8:continue
   if w.Trainer.physical_contact(w,q,a,8) and w.SpatialMotion.player_clear(w,q,q):view=q;break
  if view.x>=0:break
 if not ck(view.x>=0,"legal distant observation stance"):done(g);return
 h.cell=w.xy(view);h.erase("rt_position");w.motion_grid.clear();g.native_avatar.sync_view(g)
 print("WATCH ",f.resolve(g,watch))
 ck(a.has("bird_hunt") and f.insight("watch")==1 and f.state.repute==0 and h.energy<energy,"observation learns without cancelling actual hunt")
 var once:Dictionary=f.state.duplicate(true)
 f.resolve(g,watch);ck(f.state==once,"same observation cannot farm")
 h.cell=w.xy(at);h.erase("rt_position");w.motion_grid.clear();g.native_avatar.sync_view(g)
 w.individual.update_level(h,80);h.hp=w.Vitals.maximum(h);h.energy=100.0
 var strong:float=f.intervention_ratio(w,h,a)
 print("STRONG ",strong," ",f.resolve(g,r))
 ck(strong>=1.0 and not a.has("bird_hunt") and f.local_repute(w)==2 and f.state.repute==2,"physical strength changes outcome and local reputation")
 # Real medicine item rule, debit exactly one.
 var bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add("POTION",1);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
 b.hp=1;b.hp_residual=0.0;b.bleeding=2.0
 var heal:Dictionary={"kind":"aid","id":bid,"p":w.pos(b.cell),"token":""}
 h.cell=w.xy(w.pos(b.cell)+Vector2i.DOWN);h.erase("rt_position");w.motion_grid.clear();g.native_avatar.sync_view(g)
 # The rescued animal may still be terrified of the nearby predator.
 # Separate the predator in this isolated fixture, advance the normal
 # danger-memory interval, then let native defense settle before aid.
 var far:=Vector2i(-1,-1)
 for y in range(3,mini(w.map_height-3,80)):
  for x in range(3,mini(w.map_width-3,80)):
   var q:=Vector2i(x,y)
   if w.distance(q,w.pos(b.cell))>20 and w.walkable(q) and w.resource_at(q)=="":far=q;break
  if far.x>=0:break
 if far.x>=0:
  a.cell=w.xy(far);w.Motor.cancel_walk(a);a.erase("rt_position");a.erase("rt_space");a.erase("rt_air")
  w.motion_grid.clear();w.minute+=20;w.Defense.tick(w,b)
 print("MED ",f.resolve(g,heal,false,true))
 ck(b.hp>1 and b.bleeding==0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("POTION")==0 and f.local_repute(w)==3,"native medicine consumes inventory and treats real body")
 # Native track writer, real indexed resource entities, two aligned samples.
 var p:Vector2i=g.cell
 for i in range(2):
  var rid:="qa:track:"+str(i)
  w.add_resource(rid,"mud",p+Vector2i.RIGHT*i*2,10)
  w.resources[rid].environment={}
  b.direction=6;w.Entities.Thermal.track(w,b,w.resources[rid])
 var trail:Dictionary={"kind":"trail","id":"qa:track:0","p":p,"token":w.Entities.Thermal.token(w.resources["qa:track:0"].environment.track)}
 print("TRAIL ",f.resolve(g,trail))
 ck(f.focus.get("id","")=="qa:track:1" and f.knowledge_rank("trail")==1,"native footprints lead to next real trace")
 w.minute+=200;f.hint(g)
 ck(f.focus.is_empty(),"expired trail drops focus")
 # A new terminal trace points to the injured source only if physically visible.
 var terminal:Dictionary=w.resources["qa:track:0"]
 b.hp=1;b.hp_residual=0.0;b.wound=5.0;b.bleeding=2.0
 b.cell=w.xy(p+Vector2i.RIGHT);b.erase("rt_position");b.erase("rt_air");b.erase("rt_space")
 w.motion_grid.clear()
 w.Entities.Thermal.track(w,b,terminal)
 var clue:Dictionary={"kind":"trail","id":terminal.id,"p":p,"token":w.Entities.Thermal.token(terminal.environment.track)}
 # Aid was completed earlier; advance beyond its real cooldown.
 w.minute+=1440;w.Entities.Thermal.track(w,b,terminal);clue.token=w.Entities.Thermal.token(terminal.environment.track)
 h.energy=100.0
 print("TERMINAL ",f.resolve(g,clue))
 ck(f.focus.get("id","")==bid and f.focus.get("kind","")=="aid","terminal trace links to visible injured actor")
 var live:Dictionary=f.visible_trace_end(w,p,terminal.environment.track)
 ck(live.get("id","")==bid and f.visible_trace_end(w,Vector2i(-1,-1),terminal.environment.track).is_empty(),"no omniscient terminal tracking")
 g.ecology_view.sync_tracks()
 var marker=g.ecology_view.track_views.get(terminal.id)
 ck(is_instance_valid(marker) and marker.texture!=null and marker.modulate.r>marker.modulate.g*2.0,"real footprint sprite uses injury tint")

 ck(f.valid(f.state),"extended progression schema valid")
 var other=f.state.duplicate(true);other.regional["fake"]=-1
 ck(not f.valid(other),"invalid regional reputation rejected")
 var legacy={"practice":[1,2,3],"repute":4,"known":{"aid":true},"recent":{}}
 ck(f.valid(legacy),"legacy progress accepted")
 var original:Dictionary=f.state.duplicate(true)
 f.state=legacy;f.normalize()
 ck(f.state.practice==[1,2,3] and f.state.repute==4 and f.knowledge_rank("aid")==1,"legacy knowledge upgraded")
 f.state=original
 done(g)

