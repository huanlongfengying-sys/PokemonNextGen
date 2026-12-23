extends "res://tools/qa_partner_growth_dec13.gd"
func test_target(species:String,ability:String,expect_escape:bool)->void:
 var w:=fresh();var p:=point(w)
 var a:=make(w,p,"ABRA","INNERFOCUS","TELEPORT")
 var b:=make(w,p+Vector2i.RIGHT*2,species,ability,"TACKLE")
 if a.is_empty() or b.is_empty():check(false,"fixture placement");return
 learn(a,w,"SHADOWBALL")
 b.nature="BRAVE";b.contest.smart=0
 var s:=duel(w,a,b)
 check(not s.is_empty(),"native encounter "+species)
 if s.is_empty():return
 RT.Command.bind_direct(w,b.uid)
 var chosen:=RT.Program.autonomous_native(w,s,a)
 print("TARGET_DECISION ",species," ",JSON.stringify(chosen))
 check(chosen.get("base","")==("TELEPORT" if expect_escape else "SHADOWBALL"),"target-aware option "+species)
 var receipt:Dictionary={}
 for i in range(450):
  if not w.duels.has(s.id):break
  w.advance_realtime(Motor.DT)
  for e in results(w):
   if e.uid==a.uid and e.data.move==chosen.get("base",""):receipt=e.data;break
  if not receipt.is_empty():break
 print("TARGET_RECEIPT ",species," ",JSON.stringify(receipt))
 check(not receipt.is_empty() and Stamina.valid_cost(receipt,receipt.move),"paid native decision "+species)
 if not receipt.is_empty():check(receipt.rt.has("space") if expect_escape else receipt.damage>0,"actual motion or damage "+species)
 check(clone(w)!=null,"restore native result "+species)
func run()->void:
 test_target("SNORLAX","THICKFAT",true)
 test_target("NIDOQUEEN","POISONPOINT",false)
 print("TARGET_AWARE ",checks," ",failures)
 quit(0 if failures.is_empty() else 1)
