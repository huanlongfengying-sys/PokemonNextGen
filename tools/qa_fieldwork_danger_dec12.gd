extends "res://tools/qa_ecology_active_search_raid.gd"
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
func succession_case()->void:
 var w:=Model.new();w.setup();w.minute=1900;w.spatial_motion_enabled=true
 for resource in w.resources.values():resource.occupants.clear()
 w.animals.clear();w.tribes.clear()
 var p:=Vector2i(-1,-1)
 for y in range(10,25):
  for x in range(7,25):
   var t:=Vector2i(x,y)
   if w.walkable(t) and w.walkable(t+Vector2i(3,0)) and w.walkable(t+Vector2i(0,3)) and w.walkable(t+Vector2i(3,3)):p=t;break
  if p.x>=0:break
 check(p.x>=0,"native tribe terrain")
 if p.x<0:return
 var members:Array=[]
 for q in [p,p+Vector2i(3,0)]:
  var uid:String=w.spawn("BUTTERFREE",q,"FEMALE")
  if uid=="":break
  var a:Dictionary=w.animals[uid]
  a.stage_age=1440;a.age=1440;a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=95.0;a.social=85.0;a.entertainment=90.0;a.stress=0.0
  members.append(a)
 check(members.size()==2,"native mature tribe actors")
 if members.size()!=2:return
 for i in range(2):
  members[i].relationships[members[1-i].uid]={"affinity":80,"trust":80,"contact_minutes":180,"last_contact":w.minute}
 var id:String=w.Tribes.create(w,members[0],members[1])
 check(id!="","actual native tribe forms")
 if id=="":return
 var g:Dictionary=w.tribes[id]
 w.Tribes.elect(w,g);w.minute+=120;w.Tribes.elect(w,g)
 check(g.leader!="","native election resolves")
 if g.leader=="":return
 var challenger:Dictionary=members[1] if members[0].uid==g.leader else members[0]
 check(w.Tribes.challenge(w,g,challenger.uid),"actual leadership challenge enters combat")
 var sid:String=g.get("challenge",{}).get("session","")
 if sid=="":return
 var f=F.new()
 var e:Dictionary=w.recent_events("tribe_challenge").back()
 var found:Dictionary={}
 var observer:=p
 for y in range(-4,5):
  for x in range(-4,5):
   var q:=p+Vector2i(x,y)
   if not w.inside(q) or not w.walkable(q):continue
   var best:Dictionary={}
   f.scan_events(w,q,18,best)
   if best.has("succession"):found=best.succession;observer=q;break
  if not found.is_empty():break
 check(not found.is_empty() and found.id==challenger.uid,"actual leadership duel becomes visible encounter")
 w.Combat.finish(w,sid,"interrupted")
 check(not f.event_live(w,"succession",challenger,e,observer),"ended leadership duel invalidates encounter")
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
 check(at.x>=0,"native hunting terrain")
 if at.x<0:quit(1);return
 var prey:=native_actor(w,"CATERPIE",at)
 var a:=native_actor(w,"PIDGEOTTO",at+Vector2i.LEFT*2)
 var b:=native_actor(w,"PIDGEOTTO",at+Vector2i.RIGHT*2)
 check(not prey.is_empty() and not a.is_empty() and not b.is_empty(),"native three wild bodies")
 if prey.is_empty() or a.is_empty() or b.is_empty():quit(1);return
 for v in [a,b]:
  w.individual.update_level(v,30);v.hp=Vitals.maximum(v);v.hunger=70.0;v.energy=100.0;v.thirst=5.0;v.size_value=0.1;v.age=4320
 prey.size_value=0.95;w.individual.update_level(prey,18);prey.hp=Vitals.maximum(prey)
 w.motion_grid.clear();w.motion_index_cache={}
 for v in [a,b]:
  var dir:=Vector2i.LEFT if v.uid==a.uid else Vector2i.RIGHT
  v.cell=w.xy(at+dir*w.Combat.spacing(v,prey,dir));v.erase("rt_position")
 var center:=at+Vector2i.DOWN*8
 check(w.Birds.Life.survey_start(w,a,center,"raid") and w.Birds.Life.survey_start(w,b,center,"raid"),"native group expedition")
 w.motion_grid.clear();w.motion_index_cache={}
 check(w.Birds.hunt_tick(w,a),"native hunt admission")
 var sid:String=w.duel_of(prey.uid)
 check(sid!="" and w.duels[sid].get("pack_prey")==prey.uid,"actual predation group")
 if sid=="" or w.duels[sid].get("pack_prey")!=prey.uid:quit(1);return
 var f=F.new()
 var receipt:Dictionary=w.recent_events("pack_hunt_started").back()
 var hunter:Dictionary=w.animals[receipt.uid]
 var stand:=Vector2i(-1,-1)
 for y in range(-4,5):
  for x in range(-4,5):
   var p:=at+Vector2i(x,y)
   if not w.inside(p) or not w.walkable(p) or w.resource_at(p)!="" or not w.SpatialMotion.player_clear(w,p,p):continue
   if not [a,b,prey].all(func(v):return w.Trainer.physical_contact(w,p,v,5)):continue
   stand=p;break
  if stand.x>=0:break
 check(stand.x>=0,"all hunters and prey physically observable")
 if stand.x<0:quit(1);return
 var hid:String=w.spawn("HUMAN",stand,"MALE",false,[],true)
 check(hid!="","actual human actor")
 if hid=="":quit(1);return
 var hero:Dictionary=w.animals[hid]
 var who:String=w.HumanNPC.owner(hero)
 hero.energy=100.0
 prey.hp=maxi(1,floori(Vitals.maximum(prey)*0.25));prey.shiny=true
 w.motion_grid.clear();w.motion_index_cache={}
 var best:Dictionary={}
 f.scan_events(w,stand,18,best)
 check(best.has("last_stand") and best.has("rare_hunted"),"one native pack receipt supports both danger variants")
 if not best.has("rare_hunted"):quit(1);return
 var lead:Dictionary=best.rare_hunted
 var row:Dictionary=lead.duplicate();row.source=row.kind;row.kind="break_hunt"
 var before:int=prey.hp
 w.individual.update_level(hero,1);hero.hp=Vitals.maximum(hero)
 var low:Dictionary=f.perform(w,hero,row)
 check(not low.ok and w.duels.has(sid) and prey.hp==before and hero.energy==100.0,"weak intervention does not settle or debit")
 w.individual.update_level(hero,100);hero.hp=Vitals.maximum(hero)
 # Deliberately weaken existing hunters after admission, without healing prey.
 for v in [a,b]:
  v.hp=maxi(1,floori(Vitals.maximum(v)*0.15));v.energy=15.0
 var forged:Dictionary=row.duplicate();forged.token="forged"
 check(not f.perform(w,hero,forged).ok and w.duels.has(sid),"forged event rejected")
 var outcome:Dictionary=f.perform(w,hero,row)
 print("DANGER_RESULT ",outcome.message," hp=",prey.hp," active=",w.duels.has(sid)," owner=",who)
 check(outcome.ok and not w.duels.has(sid),"actual native combat interrupted")
 check(prey.alive and prey.hp==before and not a.has("bird_hunt") and not b.has("bird_hunt"),"original prey and wounds preserved, hunting claims cleared")
 check(hero.energy<100 and f.local_repute(w)==2,"ordinary fieldwork transaction pays energy and credits reputation")
 check(not f.perform(w,hero,row).ok,"stale rescue rejected")
 best={};f.scan_events(w,stand,18,best)
 check(not best.has("last_stand") and not best.has("rare_hunted"),"ended battle no longer presents danger")
 # Native death and meat creation, with a controlled historical kill receipt.
 prey.caught_by=a.uid;prey.predation_consumed=true
 w.die(prey,"predation",a.uid)
 w.event("hunt_kill",a.uid,{"prey":prey.uid,"session":sid})
 check(not w.visible_body(prey) and not prey.alive and prey.has("meat"),"predation hides body sprite but preserves ground meat ledger")
 check(f.visible_remains(w,stand,prey),"actual rendered ground meat discoverable")
 best={};f.scan_events(w,stand,18,best)
 check(best.has("kill_site"),"real dead prey ledger supplies kill-site lead")
 if best.has("kill_site"):
  var site:Dictionary=best.kill_site
  check(site.id==prey.uid and site.p==w.pos(prey.cell),"site anchored to original remains rather than hunter")
  a.cell=w.xy(at+Vector2i.DOWN*30);a.erase("rt_position")
  best={};f.scan_events(w,stand,18,best)
  check(best.has("kill_site"),"site remains discoverable after hunter departs")
  prey.meat.lots.clear();prey.erase("body_remains");prey.held_item=""
  check(f.site_event(w,site).is_empty(),"depleted ground material cancels kill-site lead")
 succession_case()
 print("DANGER_QA ",checks," failures=",failures)
 quit(0 if failures.is_empty() else 1)
