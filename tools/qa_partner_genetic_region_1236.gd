extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
var fail:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 print("HISTORY_", "PASS " if ok else "FAIL ",label)
 if not ok:fail.append(label)
func run()->void:
 var a:=S.create("4,3",0,0);var b:=S.create("5,3",0,0)
 var p:=Vector2i(-1,-1)
 for y in range(10,120):
  for x in range(10,170):
   var q:=Vector2i(x,y)
   if a.walkable(q) and a.walkable(q+Vector2i.RIGHT) and a.SpatialMotion.player_clear(a,q,q+Vector2i.RIGHT):p=q;break
  if p.x>=0:break
 var first:=a.spawn("CATERPIE",p,"MALE");var second:=a.spawn("CATERPIE",p+Vector2i.RIGHT,"FEMALE")
 ck(first!="" and second!="","native pair on legal ground")
 if first=="" or second=="":quit(1);return
 var actor:Dictionary=a.animals[first];var victim:Dictionary=a.animals[second]
 var before:int=victim.hp
 ck(a.hit(actor,victim,1,false),"real native damage path")
 ck(victim.hp==before-1 and a.events.any(func(e):return e.kind=="hit" and e.data.attacker==first),"actual hit receipt")
 ck(a.Trainer.register(a,a.Trainer.PLAYER,10),"register native trainer")
 for i in range(40):a.Relations.contact(actor,a.Trainer.PLAYER,5,a.minute,true)
 ck(a.Trainer.join(a,a.Trainer.PLAYER,p,first),"actual voluntary join after hit")
 ck(a.Trainer.recall(a,a.Trainer.PLAYER,p,first),"actual recall after hit")
 var receipt_count:int=a.events.filter(func(e):return e.kind=="hit").size()
 var t:=T.prepare(a,b,"4,3","5,3","trainer","",Vector2i(1,70),p)
 print("HISTORY_TX ",t.get("reason","ok"))
 ck(t.ok,"completed native combat history permits transfer")
 if not t.ok:quit(1);return
 ck(not t.source.animals.has(first) and t.destination.animals.has(first),"only one active individual")
 ck(t.source.regional_history.has(first) and t.source.events.filter(func(e):return e.kind=="hit").size()==receipt_count,"actual historical witness and unchanged hit receipt")
 var states:Dictionary={"4,3":t.source.snapshot(),"5,3":t.destination.snapshot()}
 var directory:=S.identity_directory(states)
 ck(directory.get("ok",false),"global witness matches actual owner")
 ck(S.restore_native("4,3",S.decode(S.encode(states["4,3"])),directory.known)!=null,"historical source JSON reload")
 var forged:Dictionary=states.duplicate(true);forged["4,3"].regional_history[first].actor.personal_id+=1
 ck(not S.identity_directory(forged).get("ok",false),"false identity witness rejected")
 var gene_forgery:Dictionary=states.duplicate(true);gene_forgery["4,3"].regional_history[first].actor.birth_acclimation={"heat":2}
 ck(not S.identity_directory(gene_forgery).get("ok",false),"immutable genetic witness rejects mismatch")
 var compact:Dictionary={}
 for id in gene_forgery:compact[id]=S.compact_directory_state(gene_forgery[id])
 ck(not S.identity_directory(compact).get("ok",false),"compact directory keeps inherited variant proof")
 var broken:Dictionary=states["4,3"].duplicate(true);broken.regional_history.erase(first)
 ck(S.restore_native("4,3",broken,directory.known)==null,"history without actual witness rejected")
 var back:=T.prepare(t.destination,t.source,"5,3","4,3","trainer","",p,p,directory.known)
 print("HISTORY_BACK ",back.get("reason","ok"))
 ck(back.ok and back.destination.animals.has(first) and not back.destination.regional_history.has(first),"return restores live owner and removes departed witness")
 if back.ok:ck(S.identity_directory({"4,3":back.destination.snapshot(),"5,3":back.source.snapshot()}).get("ok",false),"return global identity valid")
 print("HISTORY_RESULT ",checks," failed=",fail)
 quit(0 if fail.is_empty() else 1)
