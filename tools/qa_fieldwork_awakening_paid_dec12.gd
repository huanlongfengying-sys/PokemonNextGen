extends "res://tools/qa_ecology_skill_autonomous122.gd"
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
func run()->void:
 var w:=fixture();var duo:=pair(w,0.0,0.0);var a:Dictionary=duo[0];var b:Dictionary=duo[1]
 for v in duo:
  var u=w.individual.unit(v);u.learn_move("SHADOWBALL");u.learn_move("STRINGSHOT");u.learn_move("GUST");v.merge(u.state,true)
  v.age=3000;v.entertainment=25.0;v.activity_saturation.exercise=0.0
 # Legal original composite as a controlled grammar-origin test case.
 # No successful hit or mastery receipt is injected.
 var seed:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"split":[{"angle":-5,"share":50},{"angle":5,"share":50}],"multi":true,"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}
 check(P.configure(w,a,seed,"grammar"),"known composed grammar-origin research fixture")
 check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}),"nonlethal partner chain")
 var f=F.new()
 check(not f.scan(w,w.pos(a.cell)).any(func(r):return r.kind=="awakening"),"no mastery before actual trials")
 check(mastery(w,a,b),"real paid practice earns mastery")
 var rows:Array=w.recent_events("skill_mastered").filter(func(e):return e.uid==a.uid)
 check(not rows.is_empty(),"real mastery receipt exists")
 if not rows.is_empty():
  var e:Dictionary=rows.back()
  var observed:=false
  var center:Vector2i=w.pos(a.cell)
  for y in range(-8,9):
   for x in range(-8,9):
    var q:=center+Vector2i(x,y)
    if not w.inside(q) or not w.walkable(q) or w.distance(q,center)<7 or w.distance(q,center)>8:continue
    if f.scan(w,q).any(func(r):return r.kind=="awakening" and r.id==a.uid):observed=true;break
   if observed:break
  check(f.event_live(w,"awakening",a,e,center) and observed,"actual mastered technique yields visible encounter")
  var invalid:Dictionary=e.duplicate(true);invalid.data.recipe={}
  check(not f.event_live(w,"awakening",a,invalid,center),"forged mastery rejected")
  var before:Dictionary=a.skill_research.duplicate(true)
  a.skill_research.hits=0
  check(not f.event_live(w,"awakening",a,e,center),"unmastered technique rejected")
  a.skill_research=before
  check(clone(w)!=null,"real paid mastery restores")
 print("AWAKENING_RESULT ",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)

