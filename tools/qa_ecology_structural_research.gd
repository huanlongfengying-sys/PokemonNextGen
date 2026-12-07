extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=P.Payload.Chemistry
func run()->void:
 var w:=fixture();var ab:=pair(w,1.0,0.0);var a:Dictionary=ab[0];var b:Dictionary=ab[1]
 var u=w.individual.unit(a)
 u.learn_move("BUGBITE",0);u.learn_move("WATERGUN",1);u.learn_move("EARTHQUAKE");u.learn_move("SHADOWBALL");a.merge(u.state,true)
 u=w.individual.unit(b);u.learn_move("SHADOWBALL");b.merge(u.state,true)
 var rng:=RandomNumberGenerator.new();rng.seed=6061216
 var drafts:=0;var found:Dictionary={}
 for i in range(240):
  var next:=P.GrammarResearch.build_any(rng,w,a,P,16,[])
  if next.is_empty():continue
  if next.get("structural",false):
   drafts+=1
   check(P.valid_program(next) and P.knows(w,a,next),"autonomous structural draft valid")
   if found.is_empty():found=next
 check(drafts>0,"unprompted grammar generator finds structural combinations")
 # Deterministic capability fixture also exercises material mutation
 # without forcing the structural option on the candidate.
 var p:Dictionary={"base":"BUGBITE","carrier":"part_contact","mix":{"WATER":50,"GROUND":50},"payload":[{"kind":"damage","share":100}]}
 var candidate:=P.GrammarResearch.material_variant(rng,w,a,P,p)
 print("STRUCT_RESEARCH_DIAG moves=",a.moves," known=",P.energy_types(w,a)," candidate=",candidate," direct=",P.compile(p.merged({"materialize":true,"structural":true}))," found=",found)
 check(candidate.get("structural",false) and P.knows(w,a,candidate),"actual grammar mutation infers structural option")
 # Use a known contact condition that is satisfied by the generated
 # physical property. Keep the generated structural flag and mixture.
 if candidate.get("structural",false):
  candidate.erase("condition")
  candidate.payload=[{"kind":"damage","share":100,"when":{"op":"gte","metric":"material_density","value":50}}]
  check(P.configure(w,a,candidate),"native generated structure configured")
 else:quit(1);return
 check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"target hold")
 var session:=start(w,a,b);check(not session.is_empty(),"actual battle")
 if session.is_empty():quit(1);return
 var restored:Model=null;var receipt:Dictionary={}
 for i in range(1000):
  w.advance_realtime(Motor.DT)
  if restored!=null:restored.advance_realtime(Motor.DT)
  elif releases(w).any(func(e):return e.uid==a.uid):restored=clone(w)
  for e in results(w):
   if e.uid==a.uid and e.data.rt.has("payload_budget"):receipt=e.data;break
  if not receipt.is_empty() or not w.duels.has(session.id):break
 check(not receipt.is_empty() and receipt.damage>0 and Stamina.valid_cost(receipt,"BUGBITE"),"real paid HP contact")
 if not receipt.is_empty():
  var product:=C.contact_material(candidate,{},C.contact_tick(receipt.rt.body))
  check(product=={"~grain=1+liquid=1":100} and C.Properties.properties(product).material_density==70,"actual unregistered material at contact")
  check(receipt.rt.payload_budget.rows.size()==1,"native condition uses structural properties")
 check(restored!=null and norm(restored.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact native contact replay and restore")
 print("STRUCTURAL_RESEARCH checks=",checks," failed=",failures," generated=",drafts)
 quit(0 if failures.is_empty() else 1)
