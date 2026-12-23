extends SceneTree
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
var failures:Array=[]
var checks:=0
func ck(ok:bool,label:String)->bool:
 checks+=1;print("GROWTH ",label," ",ok)
 if not ok:failures.append(label)
 return ok
func _initialize():call_deferred("run")
func give(w,owner:String,id:String,n:int)->bool:
 var bag=T.bag(w,owner)
 if bag==null or not bag.add(id,n):return false
 w.trainers[owner].bag=bag.snapshot();return true
func done(g):
 print("GROWTH_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 g.set_process(false);g.set_physics_process(false)
 var w=g.ecology;var f=g.fieldwork
 var at:Vector2i=g.cell;var uid:=""
 for d in w.DIRS:
  var p:Vector2i=at+d*2
  if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
  uid=w.spawn("HUMAN",p,"MALE",false,[],true)
  if uid!="" and T.trade_owner(w,at,uid)!="":break
  uid=""
 if not ck(uid!="","actual nearby human resident"):done(g);return
 var npc:Dictionary=w.animals[uid];var other:String=w.HumanNPC.owner(npc)
 give(w,other,"POTION",3);give(w,T.PLAYER,"ECO_QUARTZ",10);give(w,T.PLAYER,"ECO_FIBER",8)
 w.trainers[T.PLAYER].money=1000;w.trainers[other].money=500
 var xp:int=g.native_avatar.body(g).exp
 var before:int=T.money(w,T.PLAYER)+T.money(w,other)
 var trade:=T.trade(w,at,uid,"POTION",1,"ECO_QUARTZ",1)
 ck(trade.ok and w.fieldwork_receipts.size()==1,"real trade publishes one growth receipt")
 ck(f.consume(g)==1 and f.insight("trade")==1 and f.consume(g)==0,"single consumption, no replay")
 ck(T.money(w,T.PLAYER)+T.money(w,other)==before and T.bag(w,T.PLAYER).quantity("POTION")==1,"wallet and stock conservation")
 ck(T.trade(w,at,uid,"POTION",1,"ECO_QUARTZ",1).ok and f.consume(g)==0,"repeated trade does not farm knowledge")
 var t0:Dictionary=T.relation(npc,T.PLAYER).duplicate()
 var message:String=f.npc_rumor(g,uid)
 print("RUMOR_STRANGER ",message)
 ck(f.insight("scout")==1 and T.relation(npc,T.PLAYER).trust>t0.trust and not message.contains("听说过"),"normal conversation creates actual relationship")
 w.minute+=5
 # Controlled reputation fixture; three points earned through prior fieldwork.
 f.credit(w,"aid",3)
 t0=T.relation(npc,T.PLAYER).duplicate()
 message=f.npc_rumor(g,uid)
 print("RUMOR_KNOWN ",message)
 ck(message.contains("听说过") and T.relation(npc,T.PLAYER).trust>=t0.trust+4,"regional reputation changes resident response and trust")
 ck(f.insight("scout")==1,"repeat greeting within day pays no practice")
 var prev:int=f.insight("camp")
 g.player_survival.energy=100.0
 var crafted:=E.complete(w,g.player_equipment,g.player_survival,"cord")
 ck(crafted.ok and f.consume(g)==1 and f.insight("camp")==prev+1 and T.bag(w,T.PLAYER).quantity("ECO_FIBER")==4,"actual craft pays practice after resource debit")
 g.player_survival.energy=100.0
 ck(E.complete(w,g.player_equipment,g.player_survival,"cord").ok and f.consume(g)==0,"repeat recipe no farming")
 ck(not E.complete(w,g.player_equipment,g.player_survival,"cord").ok and f.consume(g)==0,"failed recipe no growth")
 ck(g.native_avatar.body(g).exp==xp,"practice does not duplicate canonical level EXP")
 # The real nest owner decays an existing complete nest; revisit reflects change.
 var tree:Dictionary={}
 for r in w.resources.values():
  if r.kind=="tree" and r.stock>=4 and w.distance(at,w.pos(r.cell))<=18 and not r.has("nest") and w.Nests.can_accept(w,r):
   tree=r;break
 if not ck(not tree.is_empty(),"actual tree for follow-up"):done(g);return
 var nest:Dictionary=w.Nests.choose(w,tree,true);nest.materials=4;tree.stock-=4
 f.remember_site(w,tree,nest)
 ck(f.nest_notice(w,tree,nest).contains("没有明显变化"),"unchanged nest observation")
 w.minute+=2880;w.Nests.hourly(w)
 ck(nest.materials==3 and f.nest_notice(w,tree,nest).contains("4 → 3"),"real nest decay changes follow-up")
 ck(f.valid(f.state),"expanded progression validation")
 var state:Dictionary=f.state.duplicate(true)
 var saved:Dictionary=g.snapshot()
 ck(saved.fieldwork==state,"save contains progress and site memory")
 var bad:Dictionary=state.duplicate(true);bad.sites["invalid"]=[99,"",false]
 ck(not f.valid(bad),"invalid nest memory rejected")
 # No old receipts replay on replacement/load.
 ck(g.apply_snapshot(saved) and g.fieldwork.state==state and g.fieldwork.consume(g)==0,"actual restore preserves progression without replay")
 done(g)

