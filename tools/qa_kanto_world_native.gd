extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const M=T.M
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failed.append(label);print("WORLD_FAIL ",label)
 else:print("WORLD_PASS ",label)
func run()->void:
 var w:=S.create("4,5",0,0)
 ck(w!=null,"coastal native model")
 if w==null:quit(1);return
 var sea:Dictionary={};var pond:Dictionary={}
 for row in w.Entities.Basins.rows(w):
  if row.environment.water_medium=="marine":sea=row
  else:pond=row
 ck(not sea.is_empty() and not pond.is_empty(),"marine and freshwater independent")
 var swimmer:Dictionary={}
 for a in w.animals.values():
  if w.Profiles.aquatic_resident(a) and w.Entities.Basins.medium(w,w.pos(a.cell))=="marine":swimmer=a;break
 ck(not swimmer.is_empty(),"naturally admitted marine population")
 if not swimmer.is_empty():
  var old:int=sea.stock;var other:int=pond.stock
  swimmer.thirst=90;w.drink(swimmer)
  ck(sea.stock<old and pond.stock==other and swimmer.thirst<90,"native marine drinking debits own basin")
 ck(not w.Entities.potable_at(w,w.pos(sea.cell)) and w.Entities.potable_at(w,w.pos(pond.cell)),"land potable distinction")
 ck(w.spawn("POLIWAG",w.pos(sea.cell),"MALE")=="","incompatible native spawn rejected")
 ck(S.restore_native("4,5",S.decode(S.encode(w.snapshot())))!=null,"compressed coastal native restore")
 w=null
 var a:=S.create("4,3",0,0);var b:=S.create("5,3",0,0)
 ck(a!=null and b!=null,"adjacent native regions")
 if a==null or b==null:quit(1);return
 var edge:=S.Atlas.boundary_entry(a,Vector2i.LEFT,0.5)
 var uid:=a.spawn("RATTATA",edge-Vector2i(4,0),"MALE",false,[],true)
 ck(uid!="","boundary wild native spawn")
 if uid=="":quit(1);return
 var actor:Dictionary=a.animals[uid]
 print("ACTOR ",actor.species_id," stage=",a.Profiles.stage(actor,"adult")," custody=",actor.get("custody")," quiet=",a.Trainer.quiet(a,actor)," pos=",actor.cell)
 var start_cell:Vector2i=a.pos(actor.cell);actor.hunger=80
 for row in a.resources.values():
  if row.kind=="seed":row.stock=0
 a.minute=posmod(int(actor.personal_id),12)*5;b.minute=a.minute
 ck(M.tick(a,actor),"autonomous shortage selects route")
 print("JOURNEY ",actor.get("region_journey",{}))
 for i in range(12):
  if M.ready(a,actor):break
  var goal:=S.clock(a)+480
  while not S.advance_toward(a,goal,0):pass
 while not S.advance_toward(b,S.clock(a),0):pass
 ck(a.pos(actor.cell)!=start_cell,"native physical migration movement")
 ck(M.ready(a,actor),"actual boundary departure eligible")
 var tx:=T.prepare(a,b,"4,3","5,3","wild",uid,Vector2i.ZERO,edge)
 print("WILD_TX ",tx.get("reason","ok"))
 ck(tx.ok,"wild transaction validates both native models")
 if tx.ok:
  ck(not tx.source.animals.has(uid) and tx.destination.animals.has(uid),"one original UID moves")
  ck(S.identity_directory({"4,3":tx.source.snapshot(),"5,3":tx.destination.snapshot()}).get("ok",false),"global identity ledger")
 a=null;b=null
 var c:=S.create("4,3",0,0);var d:=S.create("5,3",0,0)
 var p:=S.Atlas.boundary_entry(c,Vector2i.LEFT,0.5)-Vector2i(3,0)
 var member:=c.spawn("RATTATA",p-Vector2i.RIGHT,"MALE",false,[],true)
 ck(member!="" and c.Trainer.register(c,c.Trainer.PLAYER,10),"native trainer and actor")
 if member=="":quit(1);return
 for i in range(40):c.Relations.contact(c.animals[member],c.Trainer.PLAYER,5,c.minute,true)
 ck(c.Trainer.join(c,c.Trainer.PLAYER,p,member),"actual voluntary join and ball debit")
 ck(c.Trainer.recall(c,c.Trainer.PLAYER,p,member),"native recall")
 var bag:Dictionary=c.trainers[c.Trainer.PLAYER].bag.duplicate(true)
 var t:=T.prepare(c,d,"4,3","5,3","trainer","",S.Atlas.boundary_entry(d,Vector2i.RIGHT,0.5),p)
 print("TRAINER_TX ",t.get("reason","ok"))
 ck(t.ok,"trainer transaction validates")
 if t.ok:
  ck(not t.source.trainers.has(c.Trainer.PLAYER) and not t.source.animals.has(member) and t.destination.animals.has(member),"trainer and member unique")
  ck(t.destination.trainers[c.Trainer.PLAYER].bag==bag,"original bag unchanged")
  ck(t.destination.Trainer.contained(t.destination.animals[member]),"original containment retained")
  ck(S.identity_directory({"4,3":t.source.snapshot(),"5,3":t.destination.snapshot()}).get("ok",false),"party global identity")
  var back:=T.prepare(t.destination,t.source,"5,3","4,3","trainer","",p,p)
  ck(back.ok and back.destination.animals.has(member) and not back.source.animals.has(member),"trainer return same UID")
 print("WORLD_NATIVE ",checks," failed=",failed)
 quit(0 if failed.is_empty() else 1)
