extends "res://tools/qa_ecology_realtime_tackle.gd"
const Field=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
func large()->Model:
 var w:=Model.new(); w.configure_kanto_test_profile(true); w.environment_enabled=true; w.caves_enabled=true; w.bird_family_enabled=true; w.rodent_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.setup(); w.minute=480; return w
func native_actor(w:Model,species:String,p:Vector2i)->Dictionary:
 var id:=w.spawn(species,p,"FEMALE",false,[],true)
 if id=="": return {}
 var a:Dictionary=w.animals[id]; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.activity="rest"; return a
func run()->void:
 var w:=large(); var at:=point(w); var a:=add_actor(w,at,0.3); var origin:=Motor.point(a)
 check(w.Rampage.toggle(w,a.uid,true),"G enabled")
 check(w.Rampage.target(w,a,w.rampage_ids[a.uid]).is_empty(),"no visible target")
 check(w.Rampage.tick_actor(w,a) and (a.has("rt_walk") or a.has("rt_space")),"G plans actual exploration without enemy")
 for i in range(90): w.advance_realtime(Motor.DT)
 check(Motor.point(a).distance_to(origin)>1.0,"G moved physically")
 a.hunger=70.0
 check(not w.Rampage.tick_actor(w,a) and not w.Rampage.may_engage(w,a),"hunger preempts search")
 w.Rampage.toggle(w,a.uid,false)
 var bird:=native_actor(w,"PIDGEOTTO",Vector2i(42,40)); var mate:=native_actor(w,"PIDGEOTTO",Vector2i(46,40)); var prey:=native_actor(w,"CATERPIE",Vector2i(75,40))
 check(not bird.is_empty() and not mate.is_empty() and not prey.is_empty(),"legal birds and foreign prey")
 if bird.is_empty() or mate.is_empty() or prey.is_empty(): quit(1); return
 bird.hunger=50.0; mate.hunger=50.0
 w.home_ranges={"pidgey":{"center":bird.cell.duplicate(),"radius":12,"occupied_hours":6,"last":w.minute,"claimed":true},"caterpie":{"center":prey.cell.duplicate(),"radius":12,"occupied_hours":6,"last":w.minute,"claimed":true}}
 check(w.Birds.start_raid(w,bird),"solo raid chooses foreign prey habitat")
 check(w.Birds.start_raid(w,mate) and mate.bird_survey.center==bird.bird_survey.center,"second hungry hunter shares expedition destination")
 var before:=Motor.point3(w,bird)
 check(w.Birds.hunt_tick(w,bird),"real hunt scheduler starts foreign journey")
 for i in range(90): w.advance_realtime(Motor.DT)
 check(Motor.point3(w,bird).distance_to(before)>1.0,"hunter physically departs")
 check(w.events.any(func(e):return e.kind=="bird_raid_departure" and e.uid==mate.uid and e.data.leader==bird.uid),"group join receipt references actual leader")
 var f=Field.new()
 var seen:Dictionary={}
 var origin_cell:Vector2i=w.pos(mate.cell)
 for y in range(-8,9):
  for x in range(-8,9):
   var q:=origin_cell+Vector2i(x,y)
   if not w.inside(q) or not w.walkable(q) or w.distance(q,origin_cell)<7 or w.distance(q,origin_cell)>10:continue
   if not w.Trainer.physical_contact(w,q,mate,10) or not w.Trainer.physical_contact(w,q,bird,18):continue
   for row in f.scan(w,q):
    if row.kind=="raid" and row.id==mate.uid:seen=row;break
   if not seen.is_empty():break
  if not seen.is_empty():break
 check(not seen.is_empty(),"two real raid participants produce a local encounter")
 var c:=large(); check(c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"raid survey snapshot restores")
 mate.erase("bird_survey")
 check(not f.scan(w,origin_cell).any(func(r):return r.kind=="raid" and r.id==mate.uid),"ended raid is no longer a live lead")
 print("ACTIVE_SEARCH_RAID checks=",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)
