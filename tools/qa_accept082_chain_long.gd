extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
 var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
 for x in actors:
  var u=w.individual.unit(x); u.learn_move("STRINGSHOT"); u.learn_move("EMBER"); x.merge(u.state,true)
 var net:=P.native_recipe(w,"STRINGSHOT"); var fire:=P.native_recipe(w,"EMBER")
 var plan:Dictionary={"mode":"sequence","steps":[]}
 for i in range(6): plan.steps.append({"when":"always","recipe":net})
 plan.steps.append({"when":"always","recipe":fire}); plan.steps.append({"when":"always","recipe":net})
 check(P.configure_chain(w,a,plan),"eight instruction sequence accepted")
 check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","recipe":net}]}),"nonlethal partner")
 var s:=start(w,a,b)
 check(not s.is_empty(),"real spar starts")
 if s.is_empty(): quit(1); return
 for i in range(1600):
  if not w.duels.has(s.id): break
  w.advance_realtime(Motor.DT)
 var rr:=results(w).filter(func(e):return e.uid==a.uid and e.data.get("session","")==s.id)
 print("CHAIN_LONG_082 launches=",releases(w).size()," paid_actions=",rr.size()," max_launches=",RT.MAX_LAUNCHES," actor_moves=",rr.map(func(e):return e.data.move))
 check(not w.duels.has(s.id),"real bout ended")
 check(rr.size()>=8 and rr.any(func(e):return e.data.move=="EMBER"),"all eight instructions execute in admitted sequence")
 print("CHAIN_LONG_082_QA ",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)
