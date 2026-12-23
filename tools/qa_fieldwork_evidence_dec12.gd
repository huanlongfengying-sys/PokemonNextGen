extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
const T=preload("res://runtime/ecology/ecology_thermal_tracks.gd")
const R=preload("res://runtime/ecology/ecology_relationships.gd")
var failures:Array=[]
var checks:=0
func ck(ok:bool,label:String)->bool:
 checks+=1;print("EVIDENCE ",label," ",ok)
 if not ok:failures.append(label)
 return ok
func _initialize():call_deferred("run")
func done():
 print("EVIDENCE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native world without scene"):done();return
 # Find three genuinely existing walkable trace surfaces along one heading.
 var origin:Dictionary={};var second:Dictionary={};var rival:Dictionary={}
 var stand:=Vector2i(-1,-1);var heading:=Vector2i.ZERO
 var by_kind:Array=[]
 for k in ["mud","sand","litter"]:by_kind.append_array(w.resource_kind_index.get(k,[]))
 for id in by_kind:
  var row:Dictionary=w.resources[id];var p:Vector2i=w.pos(row.cell)
  if not w.walkable(p) or w.resource_at(p)!=id:continue
  for d in w.DIRS:
   if not w.inside(p-d) or not w.walkable(p-d) or not w.SpatialMotion.player_clear(w,p-d,p-d):continue
   var near:Array=[]
   for j in by_kind:
    if j==id:continue
    var q:Vector2i=w.pos(w.resources[j].cell);var delta:=q-p
    if delta.x*d.x+delta.y*d.y>0 and w.distance(p,q)<=8:near.append(j)
   near.sort_custom(func(a,b):return w.distance(p,w.pos(w.resources[a].cell))<w.distance(p,w.pos(w.resources[b].cell)))
   if near.size()<2:continue
   origin=row;rival=w.resources[near[0]];second=w.resources[near[1]];heading=d;stand=p-d;break
  if not origin.is_empty():break
 if not ck(not origin.is_empty(),"real local trail surfaces"):done();return
 var uid:String=w.spawn("RATTATA",stand,"MALE",false,[],true)
 var other:String=w.spawn("RATTATA",w.pos(rival.cell),"FEMALE",false,[],true)
 if not ck(uid!="" and other!="","two actual same-species bodies"):done();return
 var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[other]
 w.minute=60
 var weather:Dictionary=w.Climate.daily(w)
 # Controlled climate cache fixture, not a fabricated live event.
 weather.weather="rain";w.set_meta("climate_day_cache",weather)
 a.wound=5.0;a.bleeding=2.0;a.direction=6 if heading.x>0 else 4 if heading.x<0 else 2 if heading.y>0 else 8
 a.energy=100.0;w.motion_grid.clear()
 var started:bool=w.Motor.queue_ground(w,a,w.pos(origin.cell),"crawl")
 for i in range(300):
  if not a.has("rt_walk"):break
  w.Motor.advance_walk(w,a)
 var trace:Dictionary=origin.environment.get("track",{})
 if not ck(started and w.pos(a.cell)==w.pos(origin.cell) and not trace.is_empty(),"physical movement writes evidence"):done();return
 ck(trace.source==uid and trace.blood and T.track_lifetime(origin)==int(T.base_track_lifetime(origin)/2),"actual bleeding and rain recorded")
 var f=F.new()
 var r:Dictionary={"kind":"trail","id":origin.id,"p":w.pos(origin.cell),"token":T.token(trace)}
 b.direction=a.direction
 T.track(w,b,rival)
 w.minute+=5;T.track(w,a,second)
 var successor:Dictionary=f.trail_successor(w,r,trace)
 ck(successor.get("id","")==second.id and successor.get("certain",false),"nearer different individual never joins exact trail")
 var old:Dictionary=second.environment.track.duplicate(true)
 second.environment.track.erase("source")
 successor=f.trail_successor(w,r,trace)
 ck(successor.get("id","")==second.id and not successor.get("certain",true),"legacy trace gives uncertain lead")
 second.environment.track=old
 var old_token:String=T.token(trace)
 T.track(w,b,origin)
 ck(T.token(origin.environment.track)!=old_token,"replacement invalidates old clue even with matching species")
 origin.environment.track=trace
 var life:int=T.track_lifetime(origin)
 ck(T.fresh(origin,int(trace.minute)+life-1) and not T.fresh(origin,int(trace.minute)+life),"same expiry boundary")
 var invalid:Dictionary=origin.duplicate(true);invalid.environment.track.life=9999
 ck(not T.track_valid(w,invalid,w.minute),"forged lifetime rejected")
 invalid=origin.duplicate(true);invalid.environment.track.blood="yes"
 ck(not T.track_valid(w,invalid,w.minute),"forged blood flag rejected")
 # Existing relationship owner persists real positive and negative experience.
 if not w.trainers.has(w.Trainer.PLAYER):w.Trainer.register(w,w.Trainer.PLAYER,0)
 w.player_perception_enabled=true
 R.interaction(a,w.Trainer.PLAYER,"aid",1,w.minute)
 R.interaction(b,w.Trainer.PLAYER,"interrupted_hunt",-1,w.minute)
 var p:Vector2i=w.pos(a.cell)
 w.Defense.clear(w,a,"fixture")
 w.Defense.clear(w,b,"fixture")
 w.Defense.player_approach(w,a,p+Vector2i.RIGHT*3,p+Vector2i.RIGHT*2)
 ck(not w.Defense.active(a) and R.interaction_attitude(a,w.Trainer.PLAYER,w.minute)==1,"helped individual no longer startles at ordinary approach")
 var q:Vector2i=w.pos(b.cell)
 var d:=Vector2i.RIGHT if w.inside(q+Vector2i.RIGHT*5) else Vector2i.LEFT
 w.Defense.player_approach(w,b,q+d*5,q+d*4)
 ck(w.Defense.active(b) and b.defense.kind=="player" and R.interaction_attitude(b,w.Trainer.PLAYER,w.minute)==-1,"interrupted individual remembers threat at greater distance")
 ck(w.Trainer.relation(a,w.Trainer.PLAYER).trust==2 and w.Trainer.relation(b,w.Trainer.PLAYER).trust==0,"separate lived relationship outcomes")
 var memory:Dictionary=a.memories.back()
 ck(memory.kind=="trainer_interaction" and memory.data.reason=="aid","existing individual memory ledger")
 ck(R.interaction_attitude(a,w.Trainer.PLAYER,w.minute+4320)==0,"temporary vigilance memory expires without erasing earned trust")
 # Actor memories and evidence survive the real validator.
 w.remove_meta("climate_day_cache")
 var snap:Dictionary=w.snapshot()
 var restored:=S.restore_native("7,5",snap)
 ck(restored!=null,"full native region restore")
 if restored!=null:
  ck(restored.resources[origin.id].environment.track==trace and R.interaction_attitude(restored.animals[uid],w.Trainer.PLAYER,w.minute)==1,"evidence and lived experience retained")
 done()

