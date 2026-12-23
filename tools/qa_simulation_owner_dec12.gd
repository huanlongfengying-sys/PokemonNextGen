extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Owner=preload("res://runtime/ecology/ecology_simulation_owner.gd")
func _initialize():call_deferred("run")
func norm(w)->Dictionary:return JSON.parse_string(JSON.stringify(w.snapshot()))
func run():
 var id:="7,5";var w:=S.create_at_epoch(id,720*96)
 if w==null:quit(2);return
 var p:=Vector2i(-1,-1)
 for y in range(8,w.map_height-8):
  for x in range(8,w.map_width-8):
   var q:=Vector2i(x,y)
   if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN].all(func(z):return w.walkable(z) and w.SpatialMotion.player_clear(w,z,z)):p=q;break
  if p.x>=0:break
 if p.x<0:quit(2);return
 var aid:=w.spawn("PIKACHU",p,"FEMALE",false,[],true);var bid:=w.spawn("PINSIR",p+Vector2i.RIGHT,"MALE",false,[],true)
 if aid=="" or bid=="":quit(2);return
 for uid in [aid,bid]:
  var a:Dictionary=w.animals[uid]
  w.individual.update_level(a,40);a.hp=w.Vitals.maximum(a);a.energy=98.0;a.size_value=0.5;a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.stress=0.0;a.sleep_pressure=0.0
 if not w.hit(w.animals[aid],w.animals[bid],1,false,{"hostile":true}) or not w.Realtime.Group.start_hostile(w,[aid,bid]):quit(2);return
 var state:=norm(w);var a:=S.restore_native(id,state);w=null
 var b:=S.restore_native(id,state)
 if a==null or b==null:quit(2);return
 var o:=Owner.new();var diffs:=0;var steps:=0;var frames:=0;var checks:=0;var max_ms:=0.0
 for i in range(24):
  a.advance_realtime(0.5)
  b.rt_fraction+=0.5
  if not o.start(b,0):o.shutdown();quit(2);return
  var r:Dictionary={}
  while r.is_empty():
   frames+=1;await process_frame;r=o.poll()
  steps+=int(r.steps);max_ms=maxf(max_ms,float(r.elapsed_usec)/1000.0)
  if norm(a)!=norm(b):
   diffs+=1;print("DIFF ",i," ",norm(a).keys().filter(func(k):return norm(a)[k]!=norm(b).get(k)));break
  checks+=1
 print("SIMULATION_OWNER_AB ",JSON.stringify({"checks":checks,"diffs":diffs,"steps":steps,"worker_jobs":o.jobs,"launches":o.launches,"main_frames_while_worker":frames,"worker_max_ms":max_ms,"combat_receipts":b.recent_events("battle_action").size()}))
 var ok:bool=diffs==0 and checks==24 and steps==720 and o.launches==1 and b.recent_events("battle_action").size()>0
 o.shutdown();quit(0 if ok else 1)

