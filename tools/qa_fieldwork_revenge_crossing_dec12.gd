extends "res://tools/qa_building_components_dec10.gd"
const Region=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Cohort=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Transfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
func run()->void:
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var h:Dictionary=g.native_avatar.body(g)
 var first:String=g.region_active;var second:String=Region.Atlas.neighbor(first,Vector2i.RIGHT)
 var d:=Region.create_at_epoch(second,Region.clock(w))
 if d==null:check(false,"native adjacent region");result();return
 var entry:=Vector2i(-1,-1);var exit:=Vector2i(-1,-1)
 for y in range(d.map_height):
  var q:Vector2i=d.RegionalMigration.edge_cell(d,h,Vector2i.LEFT,y)
  if d.SpatialMotion.landing_clear(d,h,q):entry=q;break
 for y in range(8,w.map_height-8):
  var q:Vector2i=w.RegionalMigration.edge_cell(w,h,Vector2i.RIGHT,y)
  if not w.SpatialMotion.player_clear(w,q,q) or not w.walkable(q) or not w.walkable(q+Vector2i.LEFT*3) or w.resource_at(q+Vector2i.LEFT*3)!="":continue
  if stand(g,q):exit=q;break
 check(exit.x>=0 and entry.x>=0,"legal region boundary")
 if exit.x<0 or entry.x<0:result();return
 var uid:String=w.spawn("ARBOK",exit+Vector2i.LEFT*3,"MALE",false,[],true)
 var other:String=w.spawn("ARBOK",exit+Vector2i.LEFT*10,"FEMALE",false,[],true)
 if uid=="" or other=="":check(false,"native rivals");result();return
 var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[other]
 for actor in [a,b]:
  actor.nature="BRAVE";actor.age=4320;actor.stage_age=4320;actor.energy=100.0;actor.hunger=5.0;actor.thirst=5.0
  w.individual.update_level(actor,60);actor.hp=w.Vitals.maximum(actor)
  w.Relations.interaction(actor,T.PLAYER,"hostile_injury",-4,w.minute)
 w.motion_grid.clear();w.motion_index_cache={}
 check(w.Defense.human_visible(w,a,h) and not w.Defense.human_visible(w,b,h),"only nearby rival sees actual crossing")
 w.Defense.human_notice(w,a,h)
 check(w.Defense.active(a),"active personal grievance")
 var tx:=Transfer.prepare(w,d,first,second,"trainer",h.uid,entry,exit,g.region_known_ids())
 check(tx.ok,"atomic player crossing "+str(tx.get("reason","")))
 if not tx.ok:root.remove_child(g);g.free();result();return
 var s=tx.source;var dest=tx.destination;var follower:Dictionary=s.animals[uid]
 check(follower.has("region_journey") and not s.RegionalMigration.pursuit_memory(follower).is_empty(),"witness receives real edge journey")
 check(not s.animals[other].has("region_journey") and not s.animals.has(h.uid),"distant rival does not follow")
 if not follower.has("region_journey"):root.remove_child(g);g.free();result();return
 var snapshot:Dictionary=s.snapshot()
 var known:Dictionary=g.region_known_ids()
 var hungry:=Region.restore_native(first,snapshot,known)
 if hungry!=null:
  var starving:Dictionary=hungry.animals[uid];starving.hunger=90.0
  check(not hungry.RegionalMigration.tick(hungry,starving) and not starving.has("region_journey"),"hunger overrides vengeance")
 else:check(false,"witness journey restores")
 var remote:Dictionary=snapshot.duplicate(true);var ledger:=Cohort.Ledger.new(remote,first)
 var ra:Dictionary=remote.animals[uid];var remote_before:Vector2i=ledger.pos(ra.cell)
 var paid:float=ra.energy
 for i in range(8):
  if s.RegionalMigration.ready(ledger,ra):break
  ledger.minute+=5;remote.minute=ledger.minute
  Cohort.migrate(remote,ledger,ra,5)
 check(s.RegionalMigration.ready(ledger,ra) and ledger.pos(ra.cell)!=remote_before and ra.energy<paid,"remote cohort pays real route toward witnessed edge")
 var start:Vector2i=s.pos(follower.cell)
 var pos_before:Vector2i=start
 var admitted:bool=s.RegionalMigration.tick(s,follower)
 check(admitted and (follower.has("rt_walk") or follower.has("rt_space") or s.RegionalMigration.ready(s,follower)),"existing native navigation admitted")
 for i in range(2000):
  if follower.has("rt_walk"):s.Motor.advance_walk(s,follower)
  elif follower.has("rt_space"):s.Motor.advance_space(s,follower)
  elif s.RegionalMigration.ready(s,follower):break
  else:s.RegionalMigration.tick(s,follower)
 check(s.RegionalMigration.ready(s,follower) and s.pos(follower.cell)!=pos_before,"actual physical boundary reached")
 if s.RegionalMigration.ready(s,follower):
  var cross:=Transfer.prepare(s,dest,first,second,"wild",uid,Vector2i.ZERO,Vector2i.ZERO,g.region_known_ids())
  check(cross.ok,"native wild transfer "+str(cross.get("reason","")))
  if cross.ok:
   var rival:Dictionary=cross.destination.animals[uid]
   check(not cross.source.animals.has(uid) and not rival.has("region_journey") and rival.relationships.has(T.PLAYER),"one identity crosses with original memory")
   check(cross.destination.recent_events("regional_transfer_in").any(func(e):return e.uid==uid),"actual arrival receipt")
 root.remove_child(g);g.free();result()

