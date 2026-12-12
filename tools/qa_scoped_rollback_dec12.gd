extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const M=T.M
func _initialize():call_deferred("run")
func run():
 var a:=S.create_at_epoch("7,5",720*96)
 var b:=S.create_at_epoch("8,5",720*96)
 if a==null or b==null:quit(2);return
 var uid:=""
 for y in range(8,a.map_height-8):
  var q:=Vector2i(a.map_width-1,y)
  if not a.walkable(q):continue
  var id:=a.spawn("RATTATA",q,"MALE",false,[],true)
  if id=="":continue
  var x:Dictionary=a.animals[id]
  if not M.at_edge(a,x,q,Vector2i.RIGHT) or M.arrival(b,x,Vector2i.RIGHT,float(y)/(a.map_height-1)).x<0:continue
  x.region_journey={"from":"7,5","to":"8,5","goal":a.xy(q),"started":a.minute,"until":a.minute+360}
  a.event("regional_migration_started",id,x.region_journey)
  if M.ready(a,x):uid=id;break
 if uid=="":print("NO_FIXTURE");quit(2);return
 var prior:int=b.next_uid
 b.next_uid=0
 var source:=a.snapshot();var dest:=b.snapshot()
 var order:=a.animals.keys();var old:Dictionary=a.animals[uid];var ev:=a.events
 var result:=T.prepare_scoped(a,b,"7,5","8,5",uid)
 var ok:bool=not result.ok and result.reason=="scope_validation" and a.snapshot()==source and b.snapshot()==dest and a.animals.keys()==order and is_same(a.animals[uid],old) and is_same(a.events,ev)
 print("SCOPED_ROLLBACK ",ok," ",result.reason)
 b.next_uid=prior
 var committed:=T.prepare_scoped(a,b,"7,5","8,5",uid)
 var accepted:bool=committed.ok and not a.animals.has(uid) and b.animals.has(uid)
 print("SCOPED_RETRY ",accepted)
 quit(0 if ok and accepted else 1)

