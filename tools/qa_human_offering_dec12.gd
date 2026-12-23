extends SceneTree
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
var bad:Array=[]
var checks:=0
func ck(ok:bool,s:String)->bool:
 checks+=1;print("OFFER ",s," ",ok)
 if not ok:bad.append(s)
 return ok
func _initialize():call_deferred("run")
func done(g):
 print("OFFER_RESULT ",JSON.stringify({"checks":checks,"failures":bad}))
 root.remove_child(g);g.free();quit(0 if bad.is_empty() else 1)
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
 g.set_process(false);g.set_physics_process(false)
 var w=g.ecology;var h:Dictionary=g.native_avatar.body(g);var f=g.fieldwork
 var at:=Vector2i(-1,-1);var base:Vector2i=g.cell
 for y in range(maxi(4,base.y-12),mini(w.map_height-4,base.y+13)):
  for x in range(maxi(4,base.x-12),mini(w.map_width-7,base.x+13)):
   var p:=Vector2i(x,y);var good:=true
   for i in range(-1,6):
    var q:=p+Vector2i.RIGHT*i
    if not w.walkable(q) or w.resource_at(q)!="" or not w.SpatialMotion.player_clear(w,q,q) or w.region_id(q)!=w.region_id(p):good=false;break
   if not good:continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"actual clear ground"):done(g);return
 h.cell=w.xy(at);h.erase("rt_position");w.motion_grid.clear();g.native_avatar.sync_view(g);h.energy=100.0
 var id:String=w.spawn("RATTATA",at+Vector2i.RIGHT*4,"MALE",false,[],true)
 if not ck(id!="","native wild subject"):done(g);return
 var a:Dictionary=w.animals[id];a.nature="TIMID";a.stress=60.0;a.hunger=60.0;a.energy=100.0
 var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
 bag.add("ORANBERRY",3);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
 var start:int=bag.quantity("ORANBERRY");var state:Dictionary=f.state.duplicate(true)
 var row={"kind":"offering","id":id,"p":w.pos(a.cell),"token":""}
 var result:Dictionary=f.perform(w,h,row)
 var e:Array=w.recent_events("wild_offering_placed")
 if not ck(result.ok and not e.is_empty(),"physical offer via unified executor"):done(g);return
 var r:Dictionary=w.resources[e.back().data.resource]
 ck(r.stock==1 and r.source=="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ORANBERRY")==start-1,"bag debit equals loose fruit")
 ck(w.Trainer.relation(a,w.Trainer.PLAYER).trust==0 and f.state==state,"no reward for just dropping fruit")
 var snap:Dictionary=g.snapshot()
 ck(g.apply_snapshot(snap),"actual loose fruit survives formal save")
 w=g.ecology;h=g.native_avatar.body(g);f=g.fieldwork;a=w.animals[id];r=w.resources[r.id]
 # Physical consumption fixture: move the native hungry animal to
 # actual adjacent food; it is not auto-fed by the offering.
 var p:Vector2i=w.pos(r.cell)
 a.cell=w.xy(p+Vector2i.RIGHT);a.erase("rt_position");w.motion_grid.clear()
 a.hunger=60.0
 var hunger:float=a.hunger
 var ok:bool=w.Entities.Berries.eat(w,a,r)
 ck(ok and r.stock==0 and a.hunger<hunger,"native berry consumption")
 ck(w.Trainer.relation(a,w.Trainer.PLAYER).trust==2 and f.consume(g)==1 and f.insight("bond")==1,"actual visible donor rewarded")
 ck(not w.Defense.human_contact_allowed(w,a,w.Trainer.PLAYER,w.pos(h.cell)),"one berry does not tame a timid stranger")
 ck(not w.Entities.Berries.eat(w,a,r) and f.consume(g)==0,"cannot consume twice")
 w.minute+=60
 var placed:String=w.Entities.Berries.offer(w,h,w.pos(a.cell))
 ck(placed!="" and w.resources[placed].stock==1,"same physical pile reusable")
 if placed!="":
  var q:Dictionary=w.resources[placed]
  var previous:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ORANBERRY")
  ck(w.Entities.Berries.pickup(w,q,w.pos(h.cell),w.Trainer.PLAYER)==1 and q.stock==0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ORANBERRY")==previous+1,"real pickup conservation, no duplicate fruit")
 # Actual motor entry should detect nearby wary animal even without the old
 # coordinate-only player observer enabled.
 w.Defense.clear(w,a,"fixture")
 h.cell=w.xy(at);h.erase("rt_position")
 a.cell=w.xy(at+Vector2i.RIGHT*3);a.erase("rt_position")
 w.motion_grid.clear();w.motion_index_cache={}
 var entered:bool=w.Motor.queue_ground(w,h,at+Vector2i.RIGHT,"crawl")
 for i in range(240):
  if not h.has("rt_walk"):break
  w.Motor.advance_walk(w,h)
 ck(entered and w.pos(h.cell)==at+Vector2i.RIGHT and a.get("defense",{}).get("source")==h.uid,"real native player cell-entry triggers actual intruder defense")
 done(g)

