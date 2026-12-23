extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
func norm(w)->Dictionary:return JSON.parse_string(JSON.stringify(w.snapshot()))
func run():
 var mode:="cpu"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--case="):mode=arg.trim_prefix("--case=")
 if mode not in ["cpu","event","lazy","deferred"]:quit(2);return
 var solid:bool=mode in ["lazy","deferred"]
 var id:="7,5";var w:=S.create_at_epoch(id,720*96)
 if w==null:print("MODEL FAIL");quit(2);return
 var p:=Vector2i(-1,-1)
 for y in range(8,w.map_height-8):
  for x in range(8,w.map_width-8):
   var q:=Vector2i(x,y)
   if [q,q+Vector2i.RIGHT,q+Vector2i(2,0),q+Vector2i(3,0),q+Vector2i.DOWN].all(func(z):return w.walkable(z) and w.SpatialMotion.player_clear(w,z,z)):p=q;break
  if p.x>=0:break
 if p.x<0:print("ARENA FAIL");quit(2);return
 var aid:=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
 var bid:=w.spawn("PINSIR",p+Vector2i.RIGHT,"MALE",false,[],true)
 if aid=="" or bid=="":print("SPAWN FAIL ",p," ",aid," ",bid);quit(2);return
 for uid in [aid,bid]:
  var a:Dictionary=w.animals[uid]
  w.individual.update_level(a,40);a.hp=w.Vitals.maximum(a);a.energy=98.0;a.size_value=0.5;a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.stress=0.0;a.sleep_pressure=0.0
 var hit:bool=w.hit(w.animals[aid],w.animals[bid],1,false,{"hostile":true});var fight:bool=w.Realtime.Group.start_hostile(w,[aid,bid]);print("ADMISSION ",hit," ",fight," ",p," ",w.animals[aid].hp," ",w.animals[bid].hp)
 if not hit or not fight:quit(2);return
 var state:=norm(w);var known:Dictionary={}
 var a:=S.restore_native(id,state);w=null
 var b:=S.restore_native(id,state)
 if a==null or b==null:print("RESTORE FAIL");quit(2);return
 if mode=="event":
  a.event_motor_queue_enabled=false;b.event_motor_queue_enabled=true
 else:
  a.set_meta("exact_lazy_solid_support",mode=="deferred");a.set_meta("exact_combat_sense_reuse",solid)
  b.set_meta("exact_lazy_solid_support",true);b.set_meta("exact_combat_sense_reuse",true)
  if mode=="deferred":a.set_meta("exact_deferred_height_support",false)
 var bad:=0;var samples:=0;var old_us:=0;var new_us:=0;var clock_bad:=0
 var rng:=RandomNumberGenerator.new();rng.seed=121226
 var actors:Array=a.animals.values()
 # Same-state direct query comparison for all channels, directions,
 # current climate and real terrain across different species.
 for i in range(4000):
  var x:Dictionary=actors[rng.randi_range(0,actors.size()-1)]
  var bx:Dictionary=b.animals[x.uid]
  var old:bool;var new:bool
  if solid:
   var p0:Vector3=a.Motor.point3(a,x)
   var p1:Vector3=p0+Vector3(rng.randf_range(-22,22),rng.randf_range(-22,22),rng.randf_range(-8,8) if i%4==0 else 0.0)
   var t:=Time.get_ticks_usec();old=a.SpatialMotion.solid_clear(a,x,p0,p1);old_us+=Time.get_ticks_usec()-t
   t=Time.get_ticks_usec();new=b.SpatialMotion.solid_clear(b,bx,p0,p1);new_us+=Time.get_ticks_usec()-t
  else:
   var y:Dictionary=actors[rng.randi_range(0,actors.size()-1)]
   var by:Dictionary=b.animals[y.uid]
   var t:=Time.get_ticks_usec();old=a.Realtime.Cognition.visible(a,x,y);old_us+=Time.get_ticks_usec()-t
   t=Time.get_ticks_usec();new=b.Realtime.Cognition.visible(b,bx,by);new_us+=Time.get_ticks_usec()-t
  bad+=int(old!=new);samples+=1
 var old_motion:=0;var new_motion:=0;var checked:=0;var attacks:=0
 for i in range(24):
  for world in ([a,b] if i%2==0 else [b,a]):
   var t:=Time.get_ticks_usec();world.advance_realtime(0.5)
   if world==a:old_motion+=Time.get_ticks_usec()-t
   else:new_motion+=Time.get_ticks_usec()-t
  var x:=norm(a);var y:=norm(b)
  if x!=y:
   clock_bad+=1;print("DIFF ",i," ",x.keys().filter(func(k):return x[k]!=y.get(k)));break
  checked+=1
 attacks=a.recent_events("battle_action").size()
 var row:Dictionary={"equal_snapshots":checked,"clock_mismatch":clock_bad,"old_execution_us":old_motion,"new_execution_us":new_motion,"attack_receipts":attacks,"clock":S.clock(a)}
 if solid:row.merge({"solid_samples":samples,"solid_mismatch":bad,"eager_solid_us":old_us,"lazy_solid_us":new_us})
 else:row.merge({"sense_samples":samples,"sense_mismatch":bad,"old_sense_us":old_us,"new_sense_us":new_us})
 if mode=="event":row.merge({"old_scans":a.activity_queue_scans,"new_scans":b.activity_queue_scans,"event_reuses":b.event_motor_queue_reuses})
 print({"cpu":"CPU_EXECUTION_AB ","event":"EVENT_MOTOR_AB ","lazy":"LAZY_SUPPORT_AB ","deferred":"DEFERRED_SUPPORT_AB "}[mode],JSON.stringify(row))
 quit(0 if bad==0 and clock_bad==0 and checked==24 and attacks>0 else 1)

