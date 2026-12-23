extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const M=T.M
const P=preload("res://runtime/ecology/ecology_partner.gd")
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 print("REUNION_","PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func run():
 var w=S.create("4,3",720,0);var d=S.create("5,3",720,0)
 var hero:Dictionary={};var a:Dictionary={};var dest:=Vector2i(-1,-1)
 for y in range(8,w.map_height-8):
  var p:=Vector2i(w.map_width-1,y)
  if not w.walkable(p) or not w.walkable(p-Vector2i.RIGHT*3) or not d.walkable(Vector2i(0,y)):continue
  var uid:String=w.spawn("HUMAN",p,"MALE")
  if uid=="":continue
  hero=w.animals[uid]
  if not M.at_edge(w,hero,p,Vector2i.RIGHT):
   w.trainers.erase(w.HumanNPC.owner(hero));w.animals.erase(uid);hero={};continue
  var probe:Dictionary=hero.duplicate(true);probe.cell=[0,y]
  if not M.at_edge(d,probe,Vector2i(0,y),Vector2i.LEFT) or not d.SpatialMotion.landing_clear(d,probe,Vector2i(0,y)):
   w.trainers.erase(w.HumanNPC.owner(hero));w.animals.erase(uid);hero={};continue
  var id:String=w.spawn("PIKACHU",p-Vector2i.RIGHT*3,"MALE")
  if id=="":
   w.trainers.erase(w.HumanNPC.owner(hero));w.animals.erase(uid);hero={};continue
  a=w.animals[id];dest=Vector2i(0,y);break
 ck(not a.is_empty() and not hero.is_empty(),"legal source and destination edge fixture")
 if a.is_empty():quit(1);return
 var uid:String=a.uid;var hero_id:String=hero.uid;var owner:String=w.Trainer.PLAYER
 w.trainers.erase(w.HumanNPC.owner(hero));hero.player_avatar=true;w.Trainer.register(w,owner,10)
 w.set_meta("native_player_uid",hero_id)
 hero.direction=6;a.direction=6;a.activity="rest";a.hunger=10;a.thirst=10;a.energy=100
 w.Trainer.bind(w,a,owner,"POKEBALL",false)
 for i in range(3):
  w.minute+=120;d.minute=w.minute;P.note(w,a,owner,"company","controlled shared history")
 a.relationships[owner]={"affinity":90,"trust":80,"contact_minutes":360,"last_contact":w.minute}
 var home:Vector2i=w.pos(hero.cell);var initial:Vector2i=w.pos(a.cell);var genes:String=JSON.stringify(a.birth_aptitude,"",true);var pid:int=a.personal_id
 ck(w.Trainer.release_to_wild(w,owner,home,uid),"real voluntary release transaction")
 ck(w.Experience.former_affection(w,a,owner) and w.Defense.human_visible(w,a,hero) and M.portable(w,a),"former partner eligible and physically witnesses human")
 var tx:=T.prepare(w,d,"4,3","5,3","trainer",hero_id,dest,home)
 print("PLAYER_TX ",tx.get("reason","ok"))
 ck(tx.ok,"native player transfer commits")
 if not tx.ok:quit(1);return
 w=tx.source;d=tx.destination;a=w.animals[uid]
 ck(a.custody=="wild" and not w.trainers.has(owner) and M.pursuit_memory(a).get("kind","")=="reunion_departure","former companion left behind with legal witnessed journey")
 if not a.has("region_journey"):quit(1);return
 print("JOURNEY ",a.region_journey," from ",a.cell)
 var energy:float=a.energy
 for i in range(4500):
  if M.ready(w,a):break
  if not a.has("rt_walk") and not a.has("rt_space"):M.tick(w,a)
  w.advance_realtime(w.Motor.DT)
  if w.biology_pending():w.advance_biology()
  if not a.alive or not a.has("region_journey"):break
 ck(M.ready(w,a) and w.pos(a.cell)!=initial and a.energy<energy,"physical departure with real energy expenditure")
 if not M.ready(w,a):print("MOVE_FAIL ",a.cell," ",a.get("region_journey",{})," ",a.get("defense",{}));quit(1);return
 var clock:=S.clock(w)
 while not S.advance_remote_toward(d,clock,0,2):pass
 var migrant:=T.prepare(w,d,"4,3","5,3","wild",uid,Vector2i.ZERO,Vector2i(-1,-1))
 print("MIGRANT_TX ",migrant.get("reason","ok"))
 ck(migrant.ok,"same native wild migration transaction")
 if not migrant.ok:quit(1);return
 w=migrant.source;d=migrant.destination;a=d.animals[uid];hero=d.animals[hero_id]
 d.set_meta("native_player_uid",hero_id);d.Realtime.Command.bind_direct(d,hero_id)
 var directory:=S.identity_directory({"4,3":w.snapshot(),"5,3":d.snapshot()})
 ck(directory.get("ok",false) and directory.owners[uid]=="5,3" and not w.animals.has(uid) and a.custody=="wild" and a.personal_id==pid and JSON.stringify(a.birth_aptitude,"",true)==genes,"one UID and unchanged inherited aptitude")
 # A real stationary observer may face a remembered individual. This is
 # a controlled initial gaze, not a teleport or a granted reward.
 d.Social.face(d,a,hero)
 var prior_trust:int=a.relationships[owner].trust
 for i in range(4500):
  if not a.has("rt_walk") and not a.has("rt_space"):d.Experience.attention_tick(d,a)
  if not d.recent_events("former_partner_reunion").is_empty():break
  d.advance_realtime(d.Motor.DT)
  if d.biology_pending():d.advance_biology()
  if not a.alive:break
 ck(not d.recent_events("former_partner_reunion").is_empty() and a.custody=="wild" and a.relationships[owner].trust==prior_trust,"actual voluntary physical reunion without automatic ownership")
 var before:int=d.Trainer.bag(d,owner).quantity("POKEBALL")
 ck(d.Trainer.join(d,owner,d.pos(hero.cell),uid) and a.trainer_id==owner and d.Trainer.bag(d,owner).quantity("POKEBALL")==before-1,"actual voluntary rejoin consumes ball")
 var states:Dictionary={"4,3":w.snapshot(),"5,3":d.snapshot()};directory=S.identity_directory(states)
 ck(directory.get("ok",false) and S.restore_native("5,3",S.decode(S.encode(states["5,3"])),directory.known)!=null,"final full destination restore")
 print("REUNION_RESULT ",failures)
 quit(0 if failures.is_empty() else 1)
