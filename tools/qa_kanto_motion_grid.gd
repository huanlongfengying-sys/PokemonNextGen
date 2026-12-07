extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures.append(label)
func make()->W:
 var w:=W.new(); w.configure_kanto_test_profile(true); w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; return w
func run()->void:
 var w:=make(); w.setup(); check(w.KantoTrialMap.install_founders(w),"actual 296 founders")
 var movers:=0
 # Establish real normal movement jobs, not invented trajectories.
 for a in w.animals.values():
  if not w.Profiles.mobile(a) or a.attached!="" or a.has("underground"): continue
  var p:=w.pos(a.cell)
  for d in w.DIRS:
   var q:Vector2i=p+d
   if not w.walkable(q) or not w.SpatialMotion.landing_clear(w,a,q): continue
   if w.Motor.queue_ground(w,a,q,"crawl"):
    movers+=1; break
  if movers>=32: break
 check(movers>=12,"real moving actors in multiple regions")
 var raw:=w.snapshot(); var c:=make()
 check(c.restore(JSON.parse_string(JSON.stringify(raw))),"detached equivalent world restores")
 if not c.initialized: quit(1); return
 # Compare grid candidate rows with exhaustive local-context rows at all current physical positions and a forward sweep.
 var index:=w.SpatialMotion.grid_build(w); var mismatches:=0; var samples:=0; var candidate_sum:=0
 for a in w.animals.values():
  if not w.visible_body(a): continue
  var p:=w.Motor.point3(w,a)
  for q in [p,p+Vector3(8,0,0),p+Vector3(0,8,0),p+Vector3(0,0,8)]:
   var old:=w.SpatialMotion.sweep_context(w,a,p,q)
   var new:=w.SpatialMotion.grid_query(index,a,p,q,w.SpatialMotion.cached_shape(w,a)[0])
   samples+=1; candidate_sum+=new.size()
   if old.size()!=new.size() or old.any(func(e):return e not in new): mismatches+=1
 check(mismatches==0,"all physical and projected candidates retained in "+str(samples)+" sweeps")
 print("GRID_CANDIDATES avg=",float(candidate_sum)/maxi(1,samples)," population=",w.animals.size())
 var baseline:=make(); check(baseline.restore(JSON.parse_string(JSON.stringify(raw))),"baseline restored from same detached snapshot")
 check(baseline.snapshot()==c.snapshot(),"both starting authoritative worlds identical")
 w=baseline
 w.motion_grid_enabled=false; c.motion_grid_enabled=true
 var t:=Time.get_ticks_usec(); w.advance_realtime(1.0); var slow:float=(Time.get_ticks_usec()-t)/1000.0
 t=Time.get_ticks_usec(); c.advance_realtime(1.0); var fast:float=(Time.get_ticks_usec()-t)/1000.0
 print("GRID_PERF baseline_ms=",slow," index_ms=",fast," movers=",movers," animals=",w.animals.size())
 var x:=w.snapshot(); var y:=c.snapshot()
 if x!=y:
  for key in x:
   if x[key]==y.get(key): continue
   print("DIFFERENT ",key)
   if key=="animals":
    var shown:=0
    for uid in x.animals:
     if x.animals[uid]==y.animals.get(uid): continue
     for k in x.animals[uid]:
      if x.animals[uid][k]!=y.animals.get(uid,{}).get(k):
       print("DIFF_ACTOR ",uid," ",k," ",str(x.animals[uid][k]).left(150)," != ",str(y.animals.get(uid,{}).get(k)).left(150)); shown+=1
      if shown>=8: break
     if shown>=8: break
   elif key=="totals":
    for k in x.totals:
     if x.totals[k]!=y.totals.get(k): print("DIFF_TOTAL ",k," ",x.totals[k]," != ",y.totals.get(k))
 check(x==y,"same authoritative full snapshot after 60 fixed steps")
 check(c.motion_grid.is_empty(),"transient grid discarded outside movement phase")
 print("KANTO_MOTION_GRID failures=",failures)
 quit(0 if failures.is_empty() else 1)
