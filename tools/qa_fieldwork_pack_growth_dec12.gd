extends "res://tools/qa_ecology_active_search_raid.gd"
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
func run()->void:
 var w:=large()
 var at:=Vector2i(-1,-1)
 for y in range(10,75):
  for x in range(10,75):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.LEFT,p+Vector2i.RIGHT,p+Vector2i.UP,p+Vector2i.DOWN,p+Vector2i.DOWN*8,p+Vector2i.LEFT*2,p+Vector2i.RIGHT*2,p+Vector2i.UP*2].all(func(q):return w.inside(q) and w.walkable(q) and w.resource_at(q)=="" and w.region_id(q)==w.region_id(p)):continue
   if w.animals.values().any(func(v):return w.distance(w.pos(v.cell),p)<10):continue
   at=p;break
  if at.x>=0:break
 check(at.x>=0,"native open hunting site")
 if at.x<0:quit(1);return
 var b:=native_actor(w,"CATERPIE",at)
 var a:=native_actor(w,"PIDGEY",at+Vector2i.LEFT)
 var m:=native_actor(w,"PIDGEY",at+Vector2i.RIGHT)
 var n:=native_actor(w,"PIDGEY",at+Vector2i.UP)
 check(not a.is_empty() and not m.is_empty() and not n.is_empty() and not b.is_empty(),"real four bodies")
 if a.is_empty() or m.is_empty() or n.is_empty() or b.is_empty():quit(1);return
 b.size_value=0.95;w.individual.update_level(b,20);b.hp=Vitals.maximum(b)
 var dirs:Array=[Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]
 var actors:Array=[a,m,n]
 var center:=at+Vector2i.DOWN*8
 for i in range(actors.size()):
  var v:Dictionary=actors[i];var dir:Vector2i=dirs[i]
  w.individual.update_level(v,30);v.hp=Vitals.maximum(v);v.hunger=70.0;v.energy=100.0;v.thirst=5.0;v.size_value=0.1;v.age=4320
  v.cell=w.xy(at+dir*w.Combat.spacing(v,b,dir));v.erase("rt_position")
  if i<2:check(w.Birds.Life.survey_start(w,v,center,"raid"),"native raid")
 w.motion_grid.clear();w.motion_index_cache={}
 check(w.Birds.hunt_tick(w,a),"ordinary pursuit admission")
 var sid:String=w.duel_of(b.uid)
 check(sid!="" and w.duels[sid].get("pack_prey")==b.uid and w.duels[sid].ids.size()==3,"initial pair in true group")
 if sid=="" or not w.duels[sid].has("pack_prey"):quit(1);return
 var s:Dictionary=w.duels[sid]
 check(w.Birds.Life.survey_start(w,n,center,"raid"),"later hunter starts actual same expedition")
 check(w.Birds.hunt_tick(w,n) and w.field_requests.size()==1,"natural delayed hunter requests existing battle")
 if w.field_requests.is_empty():print("JOIN_DIAGNOSTIC ",n," ",w.duels[sid]);quit(1);return
 check(w.duel_of(n.uid)=="","no double battle membership before handoff")
 var prior_clock:int=s.rt.ticks;var pre_motors:Dictionary=s.rt.motors.duplicate(true)
 var pre_hp:Array=[a.hp,m.hp,b.hp,n.hp]
 var pre_energy:Array=[a.energy,m.energy,b.energy,n.energy]
 var pre_pos:Array=[Motor.point(a),Motor.point(m),Motor.point(b),Motor.point(n)]
 w.Realtime.Group.reconcile(w)
 var next:String=w.duel_of(b.uid)
 check(next==sid and w.duels.has(sid) and w.duel_of(n.uid)==next,"existing request expands same combat session")
 if next=="" or not w.duels[next].has("pack_prey"):quit(1);return
 var group:Dictionary=w.duels[next]
 check(group.ids==[a.uid,m.uid,b.uid,n.uid] and group.conflict_edges.size()==3,"three hunters plus one prey")
 check(s.rt.ticks==prior_clock and [a.uid,m.uid,b.uid].all(func(uid):return s.rt.motors[uid]==pre_motors[uid]) and [a.hp,m.hp,b.hp,n.hp]==pre_hp and [a.energy,m.energy,b.energy,n.energy]==pre_energy and [Motor.point(a),Motor.point(m),Motor.point(b),Motor.point(n)]==pre_pos,"handoff changes no health energy or positions")
 check(not w.Realtime.Group.opposing(group,a.uid,n.uid) and w.Realtime.Group.opposing(group,n.uid,b.uid),"only actual prey is opposed")
 check(w.field_requests.is_empty() and w.Birds.claimants(w,b.uid).size()==3,"one shared claim for each actual hunter")
 var save:Dictionary=w.snapshot()
 var copy:=large()
 check(copy.restore(JSON.parse_string(JSON.stringify(save))),"expanded group native snapshot restores")
 if not failures.is_empty():print("EARLY_FAILURE ",failures);quit(1);return
 # Existing biology census can answer all claim lookups without rescanning.
 # Compare the same derived index to full authoritative scan.
 w.begin_biology()
 check(w.biology_pending() and w.hunt_claim_index().get(b.uid,{}).size()==3,"batch index derives active claims")
 var start:=Time.get_ticks_usec()
 for i in range(1000):var ids:Dictionary=w.hunt_claim_index()
 var fast:=Time.get_ticks_usec()-start
 w.set_meta("exact_hunt_claim_index",false)
 var full:Dictionary=w.hunt_claim_index()
 start=Time.get_ticks_usec()
 for i in range(1000):var ids:Dictionary=w.hunt_claim_index()
 var slow:=Time.get_ticks_usec()-start
 w.set_meta("exact_hunt_claim_index",true)
 check(full==w.hunt_claim_index(),"derived index matches full scan")
 print("CLAIM_BENCH ",JSON.stringify({"population":w.animals.size(),"queries":1000,"indexed_us":fast,"full_us":slow}))
 # Work against the separately restored model so the biological fixture
 # does not leave a partially processed artificial minute.
 var victim:Dictionary=copy.animals[b.uid]
 for i in range(3600):
  if not copy.duels.has(next):break
  copy.advance_realtime(Motor.DT)
 check(not copy.duels.has(next) and not victim.alive and victim.has("meat"),"actual group hunt settles one native carcass")
 check(copy.recent_events("hunt_kill").filter(func(e):return e.uid in [a.uid,m.uid,n.uid] and e.data.prey==victim.uid).size()==1,"single native kill")
 print("PACK_GENERAL_RESULT ",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)

