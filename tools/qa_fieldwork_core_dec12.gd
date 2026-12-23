extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Core=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
const Rules=preload("res://runtime/ecology/ecology_fieldwork_rules.gd")
var failed:Array=[]
var count:=0
func ck(ok:bool,desc:String)->bool:
 count+=1;print("CORE ",desc," ",ok)
 if not ok:failed.append(desc)
 return ok
func done():
 print("CORE_RESULT ",JSON.stringify({"checks":count,"failures":failed}))
 quit(0 if failed.is_empty() else 1)
func _initialize():call_deferred("run")
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native regional model, no scene or player"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(4,mini(80,w.map_height-3)):
  for x in range(4,mini(80,w.map_width-4)):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.RIGHT,p+Vector2i.RIGHT*2].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.region_id(q)==w.region_id(p)):continue
   if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<4):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"legal actual ground"):done();return
 var hid:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 var bid:String=w.spawn("CATERPIE",at+Vector2i.RIGHT,"FEMALE",false,[],true)
 if not ck(hid!="" and bid!="","native NPC and wild individual"):done();return
 var h:Dictionary=w.animals[hid];var b:Dictionary=w.animals[bid]
 var who:String=w.HumanNPC.owner(h)
 var f=Core.new();var independent=Core.new()
 h.energy=100.0;h.hunger=10.0;b.hp=1;b.hp_residual=0.0;b.wound=5.0;b.bleeding=2.0
 w.motion_grid.clear()
 var bag=w.Trainer.bag(w,who)
 bag.add("POTION",1);w.trainers[who].bag=bag.snapshot()
 var r={"kind":"aid","id":bid,"p":w.pos(b.cell),"token":""}
 var original:Dictionary=f.state.duplicate(true)
 var fake:Dictionary=h.duplicate(true)
 ck(not f.perform(w,fake,r,{"medicine":true}).ok and f.state==original,"forged noncanonical actor rejected")
 # Successful aid regression starts with established trust; independent
 # stranger rejection is covered by the territory suite.
 w.Relations.interaction(b,who,"aid",1,w.minute)
 w.Defense.clear(w,b,"fixture")
 var hp:int=b.hp;var energy:float=h.energy
 var res:Dictionary=f.perform(w,h,r,{"medicine":true})
 print("NPC_AID ",res.message)
 ck(res.ok and b.hp>hp and b.bleeding==0,"same native heal and injury transition without scene")
 ck(w.Trainer.bag(w,who).quantity("POTION")==0 and not w.trainers.has(w.Trainer.PLAYER),"NPC owns actual debit, no player dependency")
 ck(h.energy<energy and h.hunger>10.0 and f.insight("aid")==1 and f.local_repute(w)==1,"native metabolism and common growth")
 ck(w.Trainer.relation(b,who).trust==4 and w.Trainer.relation(b,w.Trainer.PLAYER).trust==0,"same relationship effect, correct owner")
 var state:Dictionary=f.state.duplicate(true)
 ck(not f.perform(w,h,r).ok and state==f.state,"duplicate action rejected")
 ck(independent.state.practice==[0,0,0] and independent.state.repute==0,"independent trainer state")
 var count_before:int=w.totals.get("bleeding_stopped",0)
 ck(not w.Injury.stop_bleeding(w,b) and w.totals.get("bleeding_stopped",0)==count_before,"shared stop-bleeding idempotent")
 var scout:Dictionary={"kind":"scout","id":bid,"p":w.pos(b.cell),"token":""}
 # The current native wild-contact cooldown is 60 minutes after aid.
 w.minute+=60
 var contact:Dictionary=f.perform(w,h,scout)
 ck(contact.ok and f.insight("scout")==1,"same contact action")
 var contacts:Array=w.recent_events("trainer_contact")
 if not ck(not contacts.is_empty(),"real direct contact emitted after cooldown"):done();return
 var e:Dictionary=contacts.back()
 var receipt:Dictionary=Rules.receipt(w,e,who,hid)
 ck(not receipt.is_empty() and f.consume_rows(w,[receipt])==0,"native event and explicit action use same settlement key")
 ck(Rules.receipt(w,e,w.Trainer.PLAYER,hid).is_empty(),"receipt denies other owner")
 ck(f.valid(JSON.parse_string(JSON.stringify(f.state))),"model-only progression persists with existing schema")
 done()

