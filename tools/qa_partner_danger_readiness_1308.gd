extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_social_traits.gd")
func _initialize():call_deferred("run")
func run():
 var cp:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_regional_bounded_1131_dec13.json"));var ids:=S.identity_directory(cp.states);cp.clear()
 var branch:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_life_branches_1302.json")).branches["2,10"]
 var w:=S.restore_native("2,10",branch,ids.known)
 if w==null:quit(2);return
 var uid:="wild:caterpie:6503819628570517";var a:Dictionary=w.animals[uid];var novice:=a.duplicate(true);novice.practice_minutes.erase("life:escape")
 var lo:=w.Defense.response_radius(w,novice);var hi:=w.Defense.response_radius(w,a)
 print("READINESS ",uid," actual outcomes=",a.life_outcomes," factor=",T.danger_readiness(a)," radius=",lo," -> ",hi)
 if hi<=lo:quit(1);return
 # Use actual natural history, and a controlled legal encounter in a detached
 # copy of the same region. No history or body is modified in the saved file.
 var origin:Vector2i=Vector2i(-1,-1);var dest:Vector2i=Vector2i(-1,-1)
 for y in range(14,w.map_height-14):
  for x in range(14,w.map_width-14):
   var p:=Vector2i(x,y)
   if not w.walkable(p) or not w.SpatialMotion.landing_clear(w,a,p) or w.animals.values().any(func(b):return b.alive and w.Defense.natural_enemy(a,b) and w.distance(p,w.pos(b.cell))*32<hi+64):continue
   for dy in range(-12,13):
    for dx in range(1,13):
     var r:=Vector2i(dx,dy);var dist:=Vector2(r).length()*32
     if dist<=lo or dist>=hi:continue
     var q:=p+r
     if not w.walkable(q) or not w.SpatialMotion.landing_clear(w,a,q):continue
     if not w.Habitat.sight_clear(w,Vector3(p.x*32,p.y*32,8),Vector3(q.x*32,q.y*32,8)):continue
     origin=p;dest=q;break
    if origin.x>=0:break
   if origin.x>=0:break
  if origin.x>=0:break
 if origin.x<0:print("NO_CLEAR_LANE");quit(1);return
 var foe:String=w.spawn("PIDGEY",dest,"MALE",false,[],true)
 if foe=="":print("PREDATOR_PLACEMENT_FAIL");quit(1);return
 var b:Dictionary=w.animals[foe];w.Motor.cancel_walk(a);w.SpatialMotion.release(a);w.Defense.clear(w,a,"fixture");a.cell=w.xy(origin);a.erase("rt_position");a.activity="rest";a.direction=6;a.energy=90;a.hunger=10;a.thirst=10;w.motion_grid.clear();w.motion_index_cache={}
 if not w.Defense.senses_enemy(w,a,b):print("NO_PERCEPTION ",origin," ",dest);quit(1);return
 var old:Dictionary=a.practice_minutes.duplicate(true);a.practice_minutes.erase("life:escape")
 w.Defense.observe_enemies(w,a);var before:=w.Defense.active(a);w.Defense.clear(w,a,"fixture")
 a.practice_minutes=old;w.Defense.observe_enemies(w,a);var after:=w.Defense.active(a)
 print("READINESS_ACTUAL ",origin," ",dest," old=",before," learned=",after," source=",a.get("defense",{}).get("source",""))
 quit(0 if not before and after and a.defense.source==foe else 1)
