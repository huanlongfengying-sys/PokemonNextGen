extends "res://tools/qa_ecology_active_search_raid.gd"
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
func run()->void:
 var w:=large()
 var at:=Vector2i(-1,-1)
 for y in range(10,75):
  for x in range(10,75):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.LEFT,p+Vector2i.RIGHT,p+Vector2i.LEFT*2,p+Vector2i.RIGHT*2,p+Vector2i.DOWN*8].all(func(q):return w.inside(q) and w.walkable(q) and w.resource_at(q)=="" and w.region_id(q)==w.region_id(p)):continue
   if w.animals.values().any(func(v):return w.distance(w.pos(v.cell),p)<10):continue
   at=p;break
  if at.x>=0:break
 check(at.x>=0,"real native ground");if at.x<0:quit(1);return
 var b:=native_actor(w,"CATERPIE",at)
 var a:=native_actor(w,"PIDGEOTTO",at+Vector2i.LEFT*2)
 var m:=native_actor(w,"PIDGEOTTO",at+Vector2i.RIGHT*2)
 check(not a.is_empty() and not m.is_empty() and not b.is_empty(),"real two hunters and prey")
 if a.is_empty() or m.is_empty() or b.is_empty():quit(1);return
 for v in [a,m]:
  w.individual.update_level(v,30);v.hp=Vitals.maximum(v);v.hunger=70.0;v.energy=100.0;v.thirst=5.0;v.size_value=0.1;v.age=4320
 b.size_value=0.95;w.individual.update_level(b,18);b.hp=Vitals.maximum(b)
 w.motion_grid.clear();w.motion_index_cache={}
 for v in [a,m]:
  var dir:=Vector2i.LEFT if v.uid==a.uid else Vector2i.RIGHT
  v.cell=w.xy(at+dir*w.Combat.spacing(v,b,dir));v.erase("rt_position")
 var center:=at+Vector2i.DOWN*8
 check(w.Birds.Life.survey_start(w,a,center,"raid") and w.Birds.Life.survey_start(w,m,center,"raid"),"native shared expedition")
 # First hunter's local scheduler must discover the real prey and enter
 # shared contact through the unchanged hunt_tick call.
 w.motion_grid.clear();w.motion_index_cache={}
 var ok:bool=w.Birds.hunt_tick(w,a)
 print("PACK_ADMISSION ",ok," ",a.get("bird_hunt",{})," ",m.get("bird_hunt",{})," ",w.duels.keys())
 var sid:String=w.duel_of(a.uid)
 check(sid!="" and w.duels[sid].get("pack_prey")==b.uid and w.duel_of(m.uid)==sid,"native hunt decision starts one group")
 if sid=="" or not w.duels[sid].has("pack_prey"):quit(1);return
 var s:Dictionary=w.duels[sid]
 check(w.Realtime.Group.opposing(s,a.uid,b.uid) and w.Realtime.Group.opposing(s,m.uid,b.uid) and not w.Realtime.Group.opposing(s,a.uid,m.uid),"two hunters no friendly fire")
 var f=F.new()
 var receipt:Dictionary=w.recent_events("pack_hunt_started").back()
 check(f.event_live(w,"pack",a,receipt,at),"pack encounter actual active session")
 var copy:=large()
 check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"active pack native save restore")
 var forged:Dictionary=w.snapshot()
 forged.duels[sid].pack_prey=a.uid
 var invalid:=large()
 check(not invalid.restore(forged),"invalid pack identity rejected")
 for i in range(3600):
  if not w.duels.has(sid):break
  w.advance_realtime(Motor.DT)
 var actions:Array=w.recent_events("rt_move_released").filter(func(e):return e.data.session==sid)
 var hits:Array=w.recent_events("hit").filter(func(e):return e.data.get("session")==sid)
 print("PACK_FINISH ",w.duels.has(sid)," prey ",b.alive," hp ",b.hp," actions ",actions.size()," hits ",hits.size())
 check(actions.any(func(e):return e.uid==a.uid) and actions.any(func(e):return e.uid==m.uid),"both hunters perform real paid actions")
 check(hits.all(func(e):return e.data.attacker==b.uid or e.uid==b.uid),"no ally damage")
 check(not w.duels.has(sid),"group hunt actually settles")
 check(not b.alive and b.has("meat") and w.recent_events("hunt_kill").filter(func(e):return e.data.get("session")==sid).size()==1,"one real kill and one carcass")
 check(not a.has("bird_hunt") and not m.has("bird_hunt"),"no stale shared claim")
 var final:=large()
 check(final.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"settled hunt saves with meat ledger")
 print("PACK_RESULT ",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)

