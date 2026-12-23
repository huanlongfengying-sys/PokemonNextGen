extends "res://tools/qa_ecology_tribe_duties.gd"
func run()->void:
 var f:=scenario();var w:Model=f.w;var g:Dictionary=f.g
 var a:Dictionary=f.leader;var b:Dictionary=f.peer
 var home:Vector2i=w.pos(a.cell);g.territory=w.xy(home)
 var candidates:Array=[]
 for r in w.resources.values():
  if r.kind!="flower" or r.stock<=0:continue
  var p:Vector2i=w.pos(r.cell);var distance:int=w.distance(home,p)
  if distance>=6 and distance<=12:candidates.append(r)
 check(not candidates.is_empty(),"real food destination outside hazardous territory")
 if candidates.is_empty():quit(1);return
 # Use the actual hot-cell contact memory, not a fabricated quest goal.
 w.Defense.remember_hazard(w,a,home,"fire")
 check(w.Defense.hazard_memory(w,a,home) and not w.Defense.hazard_memory(w,b,home),"only exposed individual knows hazard")
 w.minute+=15;w.Defense.remember_hazard(w,a,home,"fire")
 check(w.Defense.relocation_due(w,a),"repeated real danger qualifies relocation")
 check(w.Defense.risk_cost(w,a,home)>w.Defense.risk_cost(w,a,home+Vector2i.RIGHT*20),"danger decreases with distance")
 w.Tribes.plan_duty(w,g,"patrol")
 var mission:Dictionary=g.get("mission",{})
 check(mission.get("kind")=="migration" and mission.get("slots",{}).size()==2,"actual tribe planner chooses whole-group migration")
 if mission.get("kind")!="migration":print("DIAG ",mission," candidates ",candidates.size());quit(1);return
 var old:Array=g.territory.duplicate();var slots:Dictionary=mission.slots.duplicate(true);var target:Array=mission.center.duplicate()
 check(old==g.territory and old!=target and not w.Defense.hazard_memory(w,a,w.pos(target)),"old territory retained during journey")
 var moved:=drive(w,g)
 check(moved>0 and receipt(w,"tribe_mission_finished","migration") and g.territory==target and a.cell==slots[a.uid] and b.cell==slots[b.uid],"territory changes only after both actual arrivals")
 check(w.Tribes.valid(w.tribes,w.animals,w.minute,w.next_tribe),"real relocated tribe validates")
 print("HAZARD_TRIBE_QA ",checks," failed=",failed)
 quit(0 if failed.is_empty() else 1)

