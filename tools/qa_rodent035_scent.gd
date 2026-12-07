extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const R=preload("res://runtime/ecology/ecology_rodents.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1; print("PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func _initialize()->void:
 var w:=W.new()
 w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.setup(20261204)
 var f:Dictionary={}; var m:Dictionary={}
 for a in w.animals.values():
  if a.species_id=="RATTATA":
   if a.gender=="FEMALE": f=a
   else: m=a
 if f.is_empty() or m.is_empty(): quit(1); return
 w.minute=1440
 var c:Dictionary=w.caves["burrow:0001"]
 var p:Vector2i=w.pos(c.portals[0].surface)
 var q:=Vector2i(-1,-1)
 for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
  if w.walkable(p+d) and not w.route(p,p+d,false).is_empty(): q=p+d; break
 if q.x<0: quit(1); return
 for a in [f,m]:
  a.age=1440; a.stage_age=1440; a.hunger=0.0; a.thirst=0.0; a.energy=100.0; a.stress=0.0; a.social=0.0; a.cleanliness=100.0; a.burrow_home=c.id
  for k in a.contest: a.contest[k]=200
 f.cell=w.xy(p); m.cell=w.xy(q)
 R.mark_scent(w,m)
 var strength:=R.scent_strength(w,f,m)
 check(strength>0.035,"reachable real scent")
 check(R.invite_mate(w,f),"mutual invitation")
 check(f.get("rodent_visit",{}).get("partner","")==m.uid and m.get("rodent_visit",{}).get("partner","")==f.uid,"reciprocal same visit")
 var copy:=W.new(); copy.caves_enabled=true; copy.rodent_family_enabled=true; copy.bird_family_enabled=true
 check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"visit and scent full restore")
 w.minute+=245
 check(R.scent_strength(w,f,m)==0.0,"expired trace")
 check(not R.visit_valid(w,f) and not f.has("rodent_visit") and not m.has("rodent_visit"),"both ends clear expired invitation")
 print("RODENT_SCENT_QA ",checks," failed=",failures)
 quit(1 if failures else 0)