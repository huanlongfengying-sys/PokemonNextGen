extends "res://tools/qa_world_market_dec13.gd"
const F=preload("res://runtime/ecology/ecology_human_family.gd")
func run():
 var region:="6,3";var w=Session.create_at_epoch(region,720*96)
 if not ck(w!=null,"actual urban world"):done();return
 var pair:Array=[];var home:Dictionary={}
 for row in w.totals.get("kanto_urban_v1",[]):
  if row.use=="\u4f4f\u5b85":home=row;break
 if not ck(not home.is_empty(),"actual housing"):done();return
 var box:=Rect2i(int(home.rect[0]),int(home.rect[1]),int(home.rect[2]),int(home.rect[3])).grow(-1)
 for y in range(box.position.y,box.end.y):
  for x in range(box.position.x,box.end.x):
   var q:=Vector2i(x,y);var r:=q+Vector2i.RIGHT
   if not box.has_point(r) or not w.walkable(q) or not w.walkable(r):continue
   if not w.SpatialMotion.player_clear(w,q,q) or not w.SpatialMotion.player_clear(w,r,r):continue
   var first:String=w.spawn("HUMAN",q,"FEMALE",false,[],false)
   if first=="":continue
   var second:String=w.spawn("HUMAN",r,"MALE",false,[],false)
   if second=="":continue
   pair=[w.animals[first],w.animals[second]];break
  if not pair.is_empty():break
 if not ck(pair.size()==2,"two native adults at real residence"):done();return
 var a:Dictionary=pair[0];var b:Dictionary=pair[1]
 w.minute=720
 for resident in pair:
  resident.age=2880;resident.stage_age=2880;resident.hunger=0.0;resident.thirst=0.0;resident.energy=100.0;resident.sleep_pressure=0.0;resident.stress=0.0;resident.last_breed=-1
  resident.human_mind.home={"region":region,"cell":home.entry.duplicate()}
  resident.human_due=w.minute
 var npc=w.HumanNPC
 npc.wait_for_change(w,a)
 b.human_due=w.minute+30
 npc.notify_change(w,"human_storage_transfer","",{"owner":Settlement.owner(a)})
 ck(a.human_due==w.minute+5 and not a.human_mind.has("idle_review") and b.human_due==w.minute+30,"only affected inventory owner wakes")
 npc.notify_change(w,"human_craft_mentored",a.uid,{"teacher":b.uid})
 ck(b.human_due==w.minute+30,"a notification cannot shorten a committed work interval")
 a.human_due=w.minute;b.human_due=w.minute
 var scores:Dictionary={"trade":1.0}
 scores.shop=1.0
 var order:Array=npc.Brain.rank_work(a,region,w.minute,scores)
 ck(order.size()==2 and str(order[0])=="shop" and str(order[1])=="trade","mixed string keys break equal ranks deterministically")
 ck(not F.household_ready(w,a,b),"empty pantry and absent bond reject family growth")
 var previous_energy:float=a.energy
 ck(F.household_contact(w,a,b) and a.energy<previous_energy and a.relationships.has(b.uid),"real household contact pays time and energy through diplomacy")
 ck(not F.household_contact(w,a,b),"contact cannot repeat within same hour")
 var original_contacts:int=a.relationships[b.uid].contact_minutes
 var no_birth=func(_x,_y,_p):return ""
 for i in range(6):
  w.minute+=60
  var contact_budget:Dictionary={a.uid:true,b.uid:true}
  F.tick(w,contact_budget,no_birth)
  ck(contact_budget.is_empty(),"scheduled real social visit pays both slots "+str(i))
 ck(a.relationships[b.uid].contact_minutes==original_contacts+30 and b.relationships[a.uid].contact_minutes==30 and w.Tribes.bond(a,b,w.minute) and w.Tribes.bond(b,a,w.minute),"natural paid contact builds mutual bond without injected relationship")
 stock(w,a,{"ORANBERRY":5,"ECO_CANTEEN_FULL":1});stock(w,b,{"ORANBERRY":5,"ECO_CANTEEN_FULL":1})
 w.minute+=60
 print("FAMILY_GATES ",F.adult_ready(w,a)," ",F.adult_ready(w,b)," home=",a.human_mind.home," cells=",a.cell,b.cell," contact=",w.Tribes.Diplomacy.available(w,a,b)," bond=",w.Tribes.bond(a,b,w.minute),w.Tribes.bond(b,a,w.minute)," social=",w.Tribes.Traits.willing(a,b,"social"),w.Tribes.Traits.willing(b,a,"social")," indoor=",w.Entities.Buildings.indoor(w,w.pos(a.cell))," bag=",w.HumanNPC.E.counts(w,Settlement.owner(a)))
 if not ck(F.household_ready(w,a,b),"established household and actual finite stock qualify"):done();return
 var seed:=1
 while true:
  w.rng.seed=seed
  var clone:=RandomNumberGenerator.new();clone.seed=w.rng.seed;clone.state=w.rng.state
  if clone.randf()<0.35:break
  seed+=1
 var ids:Dictionary={a.uid:true,b.uid:true}
 var spawn=func(x,y,p):return w.spawn("HUMAN",p,"FEMALE",false,[x.uid,y.uid])
 var start:int=w.animals.size()
 F.tick(w,ids,spawn)
 if not ck(a.human_mind.has("family_expectation") and ids.is_empty() and w.animals.size()==start,"scheduled growth pays adult effort, no instant population grant"):done();return
 ck(a.energy<100 and b.energy<100,"effort paid")
 ck(w.spawn("HUMAN",w.pos(a.cell)+Vector2i.DOWN,"MALE",false,[a.uid,b.uid])=="","cannot bypass due date")
 var saved:Dictionary=w.snapshot()
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(saved)))!=null,"family schedule survives native reload")
 w.minute=int(a.human_mind.family_expectation.due)
 var coarse:Dictionary=w.snapshot();var ledger=Macro.Ledger.new(coarse,region)
 ck(ledger.load_identity(),"same remote identity")
 var aa:Dictionary=coarse.animals[a.uid];var bb:Dictionary=coarse.animals[b.uid]
 var budget:Dictionary={a.uid:5,b.uid:5}
 Macro.human_settlement_work(coarse,ledger,budget)
 ck(not ledger.human_move.is_valid(),"remote family transaction releases movement callback")
 ledger.minute+=5
 Macro.human_settlement_work(coarse,ledger,{a.uid:5})
 ck(not ledger.human_move.is_valid(),"non-hourly idle transaction retains no callback cycle")
 ledger.minute-=5
 var children:Array=coarse.animals.values().filter(func(c):return c.get("parents",[])==[a.uid,b.uid])
 ck(children.size()==1 and not aa.human_mind.has("family_expectation"),"remote due birth creates exactly one live resident")
 F.tick(w,{a.uid:true,b.uid:true},spawn)
 var local:Array=w.animals.values().filter(func(c):return c.get("parents",[])==[a.uid,b.uid])
 if not ck(local.size()==1,"native due birth creates exactly one live resident"):done();return
 var c:Dictionary=local[0]
 var legacy=preload("res://runtime/ecology/ecology_world_legacy.gd")
 var entries:Array=w.totals.get(legacy.HISTORY_KEY,[]).filter(func(e):return e.kind=="human_birth" and e.uid==c.uid)
 ck(entries.size()==1 and entries[0].parents==c.parents and legacy.valid(w.totals,w.minute),"actual birth records canonical genealogy")
 var remote_entries:Array=coarse.totals.get(legacy.HISTORY_KEY,[]).filter(func(e):return e.kind=="human_birth")
 ck(remote_entries.size()==1 and remote_entries[0].parents==c.parents,"remote birth uses the same historical receipt")
 var corrupted:Dictionary=w.totals.duplicate(true)
 for e in corrupted[legacy.HISTORY_KEY]:
  if e.kind=="human_birth":e.parents=[c.uid,c.uid]
 ck(not legacy.valid(corrupted,w.minute),"reject malformed pedigree in historical record")
 ck(not c.is_egg and c.age==0 and c.level==1 and c.parents==[a.uid,b.uid] and c.birth_aptitude.size()==4,"native live identity, pedigree and genetics")
 ck(F.Human.child(c) and not Settlement.eligible(w,c) and not w.Tribes.mature(c) and w.Profiles.Size.scale(c)<w.Profiles.Size.scale(a),"juvenile body and no adult labor")
 ck(w.Trainer.money(w,Settlement.owner(c))==0 and w.Trainer.bag(w,Settlement.owner(c)).counts.is_empty(),"no free cash or inventory")
 ck(not a.human_mind.has("family_expectation") and w.spawn("HUMAN",w.pos(a.cell)+Vector2i.DOWN,"MALE",false,[a.uid,b.uid])=="","birth cannot repeat")
 c.hunger=55.0;c.thirst=0.0;c.energy=90.0;c.human_due=w.minute
 a.hunger=0.0;a.thirst=0.0;a.energy=90.0
 var old:int=w.Trainer.bag(w,Settlement.owner(a)).quantity("ORANBERRY")
 ck(F.provision(w,a,c) and c.hunger<55 and w.Trainer.bag(w,Settlement.owner(a)).quantity("ORANBERRY")==old-1,"caregiver uses original finite food stock")
 w.minute+=5
 c.hunger=0.0;c.thirst=55.0;a.thirst=0.0
 stock(w,a,{"ECO_CANTEEN_FULL":1})
 ck(F.provision(w,a,c) and c.thirst<55 and w.Trainer.bag(w,Settlement.owner(a)).quantity("ECO_CANTEEN")==1 and w.Trainer.bag(w,Settlement.owner(c)).quantity("ECO_CANTEEN")==0,"finite drink consumed and original vessel returned")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"birth and actual care restore")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(coarse)))!=null,"remote birth restores")
 c.age=F.Human.MATURITY;c.stage_age=c.age
 ck(not F.Human.child(c) and w.Tribes.mature(c),"same UID matures by age")
 var source:=Settlement.owner(a);var heir:=Settlement.owner(c)
 w.trainers[source].money=37
 w.die(a,"starvation")
 ck(w.Trainer.money(w,source)==0 and w.Trainer.money(w,heir)==37,"adult child inherits the actual wallet once")
 var estate:Dictionary=w.snapshot()
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(estate)))!=null,"wallet succession restores")
 var proof:Array=estate.events.filter(func(e):return e.kind=="human_wallet_succession" and e.uid==a.uid)
 if ck(proof.size()==1,"one succession receipt"):
  var replay:Array=estate.events.duplicate()
  replay.append(proof[0])
  ck(not w.Trainer.valid_money(w,estate.trainers,estate.animals,replay),"reject replayed succession")
  estate.trainers[heir].money+=1
  ck(not w.Trainer.valid_money(w,estate.trainers,estate.animals,estate.events),"reject minted inheritance")
 visit_test()
 done()

func visit_test():
 var region:="1,0";var w=Session.create_at_epoch(region,0)
 if not ck(w!=null,"visit native world"):return
 w.minute=720
 var site:=Vector2i(-1,-1)
 for y in range(8,78):
  for x in range(8,72):
   var at:=Vector2i(x,y)
   var good:=true
   for i in range(7):
    var p:=at+Vector2i(i,0)
    if not w.walkable(p) or w.resource_at(p)!="" or not w.SpatialMotion.player_clear(w,p,p) or w.animals.values().any(func(v):return w.distance(w.pos(v.cell),p)<3):
     good=false;break
   if good:site=at;break
  if site.x>=0:break
 if not ck(site.x>=0,"legal six-cell commute"):return
 var uid:String=w.spawn("HUMAN",site,"FEMALE",false,[],false)
 var vid:String=w.spawn("HUMAN",site+Vector2i(6,0),"MALE",false,[],false)
 if not ck(uid!="" and vid!="","two separate native households"):return
 var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[vid]
 for h in [a,b]:
  h.age=2880;h.stage_age=2880;h.energy=100.0;h.hunger=0.0;h.thirst=0.0;h.sleep_pressure=0.0;h.stress=0.0;h.last_breed=-1;h.activity="rest";h.human_due=w.minute
  h.human_mind.home={"region":region,"cell":h.cell.duplicate()}
 var spawn=func(_a,_b,_p):return ""
 var dist:int=w.distance(w.pos(a.cell),w.pos(b.cell))
 var saved:Dictionary=w.snapshot()
 var ledger=Macro.Ledger.new(saved,region)
 if not ck(ledger.load_identity(),"remote visit ledger"):return
 var budget:Dictionary={uid:20,vid:20}
 ledger.human_move=func(h,p,radius):return Macro.human_paid_move(saved,ledger,h,p,radius,budget)
 F.tick(ledger,budget,spawn,true)
 ledger.human_move=Callable()
 ck(ledger.distance(ledger.pos(saved.animals[uid].cell),ledger.pos(saved.animals[vid].cell))<dist and budget[uid]<20 and budget[vid]==20,"remote meeting spends only traveling resident's real budget")
 ck(not saved.animals[uid].relationships.has(vid),"travel alone earns no relationship")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(saved)))!=null,"remote travel snapshot restores")
 var ids:Dictionary={uid:true,vid:true}
 F.tick(w,ids,spawn)
 ck(not ids.has(uid) and ids.has(vid) and a.has("rt_walk"),"native scheduler commissions actual meeting route")
 for i in range(480):
  if not a.has("rt_walk"):break
  w.Motor.advance_walk(w,a,2)
 ck(w.distance(w.pos(a.cell),w.pos(b.cell))<=2 and a.energy<100.0,"native resident physically approaches with movement cost")
 ck(not a.relationships.has(vid),"no affinity before arrival")
 w.minute+=60
 var next:Dictionary={uid:true,vid:true}
 F.tick(w,next,spawn)
 ck(next.is_empty() and a.relationships.get(vid,{}).get("contact_minutes",0)==5 and b.relationships.get(uid,{}).get("contact_minutes",0)==5,"arrival enables paid reciprocal contact")
 ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native meeting and contact persist")
