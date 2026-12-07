extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
 var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
 var unit=w.individual.unit(a); unit.learn_move("STRINGSHOT"); unit.learn_move("EMBER"); a.merge(unit.state,true)
 var net:=P.native_recipe(w,"STRINGSHOT"); var fire:=P.native_recipe(w,"EMBER")
 var plan:Dictionary={"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","recipe":fire}]}
 var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
 scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
 await process_frame
 scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
 var ed=scene.skill_editor
 check(is_instance_valid(ed) and ed.visible,"actual chain editor opened")
 if not is_instance_valid(ed): scene.free(); quit(1); return
 ed.chain_mode.select(0); ed.chain_length.value=2
 ed.select_meta(ed.chain_recipes[0],net); ed.select_meta(ed.chain_recipes[1],fire)
 ed.refresh_chain()
 check(ed.chain_draft()==plan and not ed.chain_submit.disabled,"actual ordered recipes selected")
 ed.chain_submit.pressed.emit(); ed.hide()
 check(a.get("skill_chain",{})==plan,"known native chain admitted by UI")
 var nested:Dictionary={"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","mode":"selector","steps":[{"when":"wounded","recipe":fire},{"when":"always","recipe":net}]}]}
 check(not P.configure_chain(w,a,nested),"current nested selector capability absent (expected refusal)")
 var eight:=plan.duplicate(true); eight.steps=[]
 for j in range(8): eight.steps.append({"when":"always","recipe":net if j%2==0 else fire})
 check(P.configure_chain(w,a,eight),"eight-step plan admitted")
 var ninth:=eight.duplicate(true); ninth.steps.append({"when":"always","recipe":net})
 check(not P.configure_chain(w,a,ninth),"over-bound ninth step rejected")
 check(P.configure_chain(w,a,plan),"two-step real execution plan restored")
 var bad:=plan.duplicate(true); bad.steps[1].recipe.mix={"ICE":100}
 check(not P.configure_chain(w,a,bad),"unlearned custom technique refused")
 var s:=start(w,a,b); check(not s.is_empty(),"real spar starts")
 if s.is_empty(): quit(1); return
 var copy:Model=null; var observed:Array=[]
 for i in range(1200):
  w.advance_realtime(Motor.DT)
  if copy==null and releases(w).size()>0:
   copy=clone(w); check(copy!=null,"mid-chain snapshot restores")
  elif copy!=null: copy.advance_realtime(Motor.DT)
  observed=results(w).filter(func(e):return e.uid==a.uid and e.data.has("program"))
  if observed.size()>=2 or not w.duels.has(s.id): break
 print("CHAIN_RESULTS ",JSON.stringify(observed))
 check(observed.size()>=2 and observed[0].data.move=="STRINGSHOT" and observed[1].data.move=="EMBER","ordered actual paid terminal actions")
 check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"deterministic chain continuation")
 check(clone(w)!=null,"completed history restores")
 var w2:=fixture(); var pair2:=pair(w2); var c:Dictionary=pair2[0]; var u=w2.individual.unit(c); u.learn_move("STRINGSHOT"); u.learn_move("EMBER"); c.merge(u.state,true)
 var selector:Dictionary={"mode":"selector","steps":[{"when":"wounded","recipe":net},{"when":"always","recipe":fire}]}
 check(P.configure_chain(w2,c,selector),"selector accepted")
 var s2:=start(w2,c,pair2[1]); check(not s2.is_empty(),"selector spar starts")
 if not s2.is_empty():
  for i in range(300):
   w2.advance_realtime(Motor.DT)
   if releases(w2).any(func(e):return e.uid==c.uid): break
  var rr:=releases(w2).filter(func(e):return e.uid==c.uid)
  check(not rr.is_empty() and rr[0].data.move=="EMBER","false guard skipped by actual release")
  var forged:=w2.snapshot(); forged.animals[c.uid].skill_chain.steps[1].recipe.mix={"ICE":100}; var test:=clone(w2)
  check(test!=null and not test.restore(forged),"forged plan rejected")
 scene.free()
 print("CHAIN078_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
