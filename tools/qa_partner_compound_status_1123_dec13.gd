extends "res://tools/qa_partner_cycles_dec12.gd"
func run()->void:
 for ability in ["SHEERFORCE","POISONPOINT"]:trial(ability)
 print("BRANCH_STATUS_RESULT ",checks," failures=",failures)
 quit(0 if failures.is_empty() else 1)
func trial(ability:String)->void:
 var w:=fresh();var p:=point(w)
 var a:=make(w,p,"NIDOQUEEN",ability,"POISONSTING")
 var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","THICKFAT","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"placement");return
 b.nature="BRAVE";b.contest.smart=0
 var raw:Dictionary={"carrier":"compound","mix":{"POISON":100},"split":[{"carrier":"ball","angle":0,"share":60,"payload":[{"kind":"damage","share":70},{"kind":"status","technique":"CAPABILITY_POISON","share":30}]},{"carrier":"ball","angle":10,"share":40,"payload":[{"kind":"damage","share":100}]}]}
 if "--line-first" in OS.get_cmdline_user_args():
  raw.split[0].carrier="line";raw.split[1].angle=0
 var recipe:=RT.Program.compile(raw)
 print("BRANCH_CONFIG ",ability," ",recipe)
 if not check_recipe(w,a,recipe):return
 var s:=duel(w,a,b)
 check(not s.is_empty(),"native paid encounter "+ability)
 if s.is_empty():return
 RT.Command.bind_direct(w,b.uid)
 var receipt:Dictionary={}
 for i in range(720):
  if not w.duels.has(s.id):break
  w.advance_realtime(Motor.DT)
  for e in results(w):
   if e.uid==a.uid and e.data.rt.has("payload_status") and e.data.rt.has("payload_budget") and e.data.rt.payload_budget.branch==0:receipt=e.data;break
  if not receipt.is_empty():break
 print("BRANCH_STATUS_RECEIPT ",ability," ",JSON.stringify(receipt))
 check(not receipt.is_empty(),"actual mixed lane contact "+ability)
 if receipt.is_empty():return
 var status:Dictionary=receipt.rt.payload_status
 check(receipt.damage>0 and Stamina.valid_cost(receipt,receipt.move),"real damage and one release payment "+ability)
 check((status.get("suppressed","")=="SHEERFORCE")== (ability=="SHEERFORCE") and (ability!="SHEERFORCE" or not status.applied),"lane-local secondary policy "+ability)
 check(clone(w)!=null,"canonical partial compound history restore "+ability)
func check_recipe(w,a:Dictionary,recipe:Dictionary)->bool:
 var ok:bool=not recipe.is_empty() and RT.Program.knows(w,a,recipe) and RT.Program.configure(w,a,recipe,"grammar")
 print("LEGAL_DIAG ",RT.Program.Capability.profile_for(a,w)," knows=",RT.Program.knows(w,a,recipe));check(ok,"legal compound configuration")
 return ok
