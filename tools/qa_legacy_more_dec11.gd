extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const V=preload("res://runtime/ecology/ecology_vitals.gd")
const I=preload("res://runtime/ecology/ecology_skill_items.gd")
const Transfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const TV=preload("res://runtime/ecology/ecology_trade_view.gd")
var checks:=0
var fails:Array=[]
func ck(ok:bool,label:String)->void:
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:fails.append(label)
func _initialize():call_deferred("run")
func site(w)->Vector2i:
 for y in range(5,w.map_height-5):
  for x in range(5,w.map_width-5):
   var q:=Vector2i(x,y)
   if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):return q
 return Vector2i(-1,-1)
func give(w,who:String,id:String,n:int=1)->bool:
 var b=T.bag(w,who)
 if b==null or not b.add(id,n):return false
 w.trainers[who].bag=b.snapshot();return true
func run():
 var w:=S.create_at_epoch("7,5",720*96)
 if w==null or not w.initialized:quit(2);return
 T.register(w,T.PLAYER)
 var p:=site(w);var uid:=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
 var a:Dictionary=w.animals[uid];T.bind(w,a,T.PLAYER,"POKEBALL",true)
 for fruit in w.individual.source_data("res://runtime/ecology/data/legacy_apriplum.json").fruits:
  var f:=T.apriplum_rule(w,fruit)
  give(w,T.PLAYER,fruit)
  a.hp=1;a.hp_residual=-0.25;a.status="POISON";a.status_turns=3
  var seed_before:int=T.bag(w,T.PLAYER).quantity(f.seed)
  var r:=T.use_party_item(w,T.PLAYER,uid,fruit)
  ck(r.ok and a.hp==ceili(minf(float(V.maximum(a)),0.75+float(f.hp))) and T.bag(w,T.PLAYER).quantity(fruit)==0 and T.bag(w,T.PLAYER).quantity(f.seed)==seed_before+1 and a.status==("NONE" if f.cure else "POISON"),"source fruit "+fruit+" hp and seed")
 give(w,T.PLAYER,"APRIPLUM")
 a.hp=V.maximum(a);a.hp_residual=0.0
 var before:Dictionary=T.bag(w,T.PLAYER).snapshot()
 ck(not T.use_party_item(w,T.PLAYER,uid,"APRIPLUM").ok and T.bag(w,T.PLAYER).snapshot()==before,"no effect fruit does not produce seed")
 give(w,T.PLAYER,"APRIPLUM_SEED",998)
 a.hp=1
 var orig:=a.duplicate(true);before=T.bag(w,T.PLAYER).snapshot()
 ck(not T.use_party_item(w,T.PLAYER,uid,"APRIPLUM").ok and T.bag(w,T.PLAYER).snapshot()==before and a==orig,"full seed bag rolls back healing and stock")
 give(w,T.PLAYER,"DREAM_CANDY")
 var old_ability:String=a.ability
 ck(T.use_party_item(w,T.PLAYER,uid,"DREAM_CANDY").ok and a.ability!=old_ability,"dream candy cycles native ability")
 give(w,T.PLAYER,"EVERSTONE");give(w,T.PLAYER,"THUNDERSTONE")
 ck(T.use_party_item(w,T.PLAYER,uid,"EVERSTONE").ok and not T.use_party_item(w,T.PLAYER,uid,"THUNDERSTONE").ok and a.species_id=="PIKACHU" and T.bag(w,T.PLAYER).quantity("THUNDERSTONE")==1,"everstone blocks item evolution")
 ck(not w.individual.evolve(a,"RAICHU",int(a.level)),"single identity transition also blocks everstone")
 ck(T.use_party_item(w,T.PLAYER,uid,"","take").ok,"everstone removed")
 give(w,T.PLAYER,"LIGHTBALL")
 ck(T.use_party_item(w,T.PLAYER,uid,"LIGHTBALL").ok and I.passive(w,a,"ATTACK",30)==60 and I.passive(w,a,"SPECIAL_ATTACK",35)==70 and I.passive(w,a,"DEFENSE",40)==40,"light ball exact species stats")
 ck(T.use_party_item(w,T.PLAYER,uid,"","take").ok,"light ball returned")
 var target:Dictionary=a.duplicate(true);target.uid="not_actor";target.held_item=""
 var aliases:=0
 for id in I.TYPE_BOOST:
  if not w.individual.catalog.has_record("items",id):continue
  a.held_item=id
  ck(I.supported(id) and I.type_factor(a,I.TYPE_BOOST[id],w)==1.2 and I.type_factor(a,"TYPE_UNKNOWN",w)==1.0,"typed boost "+id)
  aliases+=1
 a.held_item="EXPERTBELT";target.held_item="PRISMPENDANT"
 ck(is_equal_approx(I.effectiveness_factor(w,a,target,2),0.4) and I.effectiveness_factor(w,a,target,1)==1.0,"super-effective only expert and prism factor")
 a.held_item=""
 # Native common/uncommon/rare rolls and guaranteed identical pools.
 var rolls:=RandomNumberGenerator.new();rolls.seed=7
 var sample={"wild_item_common":["A"],"wild_item_uncommon":["B"],"wild_item_rare":["C"]}
 var counts:Dictionary={}
 for i in range(100):
  var drop:=I.wild_pool_item(sample,i,rolls);counts[drop]=int(counts.get(drop,0))+1
 ck(counts=={"A":50,"B":5,"C":1,"":44},"exact old 50/5/1 threshold distribution")
 ck(I.wild_pool_item({"wild_item_common":["A"],"wild_item_uncommon":["A"],"wild_item_rare":["A"]},99,rolls)=="A","identical source pools guarantee held item")
 var holders:=0
 var corpse:Dictionary={}
 var corpse_at:=Vector2i(-1,-1)
 for actor in w.animals.values():
  if not actor.alive or actor.custody!="wild" or actor.held_item=="":continue
  var row:Dictionary=w.individual.species(actor)
  var ids:Array=row.get("wild_item_common",[])+row.get("wild_item_uncommon",[])+row.get("wild_item_rare",[])
  ck(actor.held_item in ids,"real founder held item "+actor.species_id+" / "+actor.held_item)
  holders+=1
  if corpse.is_empty() and actor.attached=="" and not actor.has("underground") and not w.SpatialMotion.airborne(actor):
   for d in w.DIRS:
    var q:Vector2i=w.pos(actor.cell)+d
    if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.Habitat.sight_clear(w,Vector3(q.x*32.0,q.y*32.0,8),Vector3(w.Motor.point(actor).x,w.Motor.point(actor).y,8)):
     corpse=actor;corpse_at=q;break
 ck(holders>0 and not corpse.is_empty(),"real initial population carries finite native items")
 if not corpse.is_empty():
  var loot:String=corpse.held_item
  ck(not w.Meat.collect_held(w,corpse,corpse_at,"",T.PLAYER),"cannot loot living actor")
  var count:int=T.bag(w,T.PLAYER).quantity(loot)
  w.die(corpse,"qa_natural_death")
  ck(w.Meat.collect_held(w,corpse,corpse_at,"",T.PLAYER) and corpse.held_item=="" and T.bag(w,T.PLAYER).quantity(loot)==count+1,"actual dead body yields its existing item")
  ck(not w.Meat.collect_held(w,corpse,corpse_at,"",T.PLAYER) and T.bag(w,T.PLAYER).quantity(loot)==count+1,"one body cannot duplicate loot")
 ck(I.supported("NUGGET") and not I.has_effect("NUGGET") and not I.supported("FLYITEM") and not I.supported("DMIF_FUSIONBALL"),"physical carry separated from effects and important items")
 give(w,T.PLAYER,"NUGGET")
 ck(T.use_party_item(w,T.PLAYER,uid,"NUGGET","held").ok and a.held_item=="NUGGET" and T.use_party_item(w,T.PLAYER,uid,"","take").ok,"unported non-key physical possession and return")
 # Actual regional NPC, not an invented merchant stock owner.
 var human_uid:=w.spawn("HUMAN",p,"MALE",false,[],true)
 if human_uid=="":quit(2);return
 var human:Dictionary=w.animals[human_uid];var who:String=w.HumanNPC.owner(human)
 var at:=Vector2i(-1,-1)
 for d in w.DIRS:
  var q:Vector2i=w.pos(human.cell)+d
  if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and T.trade_owner(w,q,human_uid)==who:at=q;break
 ck(at.x>=0,"actual reachable human")
 if at.x<0:quit(2);return
 w.player_obstacle=at
 # Finite fixture stock and money, no grant path in production.
 give(w,who,"ECO_WOOD",5);give(w,T.PLAYER,"ECO_STONE",10);give(w,who,"POTION",2)
 w.trainers[T.PLAYER].money=1000;w.trainers[who].money=300
 var player_before:Dictionary=T.bag(w,T.PLAYER).snapshot()
 var npc_before:Dictionary=T.bag(w,who).snapshot()
 var q:=T.trade_quote(w,at,human_uid,"ECO_WOOD",2,"ECO_STONE",4)
 ck(q.ok and q.net==12 and T.bag(w,T.PLAYER).snapshot()==player_before and T.bag(w,who).snapshot()==npc_before,"pure price quote / finite inventories")
 var result:=T.trade(w,at,human_uid,"ECO_WOOD",2,"ECO_STONE",4)
 ck(result.ok and T.bag(w,T.PLAYER).quantity("ECO_WOOD")==2 and T.bag(w,T.PLAYER).quantity("ECO_STONE")==6 and T.bag(w,who).quantity("ECO_WOOD")==3 and T.bag(w,who).quantity("ECO_STONE")==4 and T.money(w,T.PLAYER)==988 and T.money(w,who)==312,"barter plus money difference conserves goods and money")
 ck(T.trade(w,at,human_uid,"POTION",1,"",0).ok and T.bag(w,T.PLAYER).quantity("POTION")==1 and T.bag(w,who).quantity("POTION")==1 and T.money(w,T.PLAYER)+T.money(w,who)==1300,"native-price purchase")
 ck(T.trade(w,at,human_uid,"",0,"POTION",1).ok and T.bag(w,T.PLAYER).quantity("POTION")==0 and T.bag(w,who).quantity("POTION")==2 and T.money(w,T.PLAYER)+T.money(w,who)==1300,"native-price resale")
 before=T.bag(w,T.PLAYER).snapshot();npc_before=T.bag(w,who).snapshot()
 var balance:=T.money(w,T.PLAYER)
 ck(not T.trade(w,at,human_uid,"ECO_WOOD",999,"",0).ok and T.money(w,T.PLAYER)==balance and T.bag(w,T.PLAYER).snapshot()==before and T.bag(w,who).snapshot()==npc_before,"unaffordable offer atomic")
 ck(not T.trade(w,Vector2i(-1,-1),human_uid,"ECO_WOOD",1,"",0).ok,"distance enforced")
 ck(T.trade_price(w,"DMIF_FUSIONBALL",true)==0 and T.trade_price(w,"FLYITEM",true)==0,"fusion and key items excluded")
 # Verify the retained transaction receipts, including tamper rejection.
 ck(T.valid_money(w,w.trainers,w.animals,w.events),"canonical money receipt chain")
 var bad:Array=w.events.duplicate(true)
 for e in bad:
  if e.kind=="trainer_trade":e.data.after[0]+=1;break
 ck(not T.valid_money(w,w.trainers,w.animals,bad),"forged money receipt rejected")
 var restored:=S.restore_native("7,5",JSON.parse_string(JSON.stringify(w.snapshot())))
 ck(restored!=null and T.money(restored,T.PLAYER)==balance and T.bag(restored,T.PLAYER).snapshot()==before and T.bag(restored,who).snapshot()==npc_before,"real regional snapshot trade restored")
 var dest:=S.create_at_epoch("8,5",720*96)
 var exit_point:=site(dest)
 var crossing:=Transfer.prepare(w,dest,"7,5","8,5","trainer","",exit_point,at)
 ck(crossing.ok,"actual regional transfer after trade "+str(crossing.get("reason","")))
 if crossing.ok:
  ck(not crossing.source.trainers.has(T.PLAYER) and T.money(crossing.destination,T.PLAYER)==balance and T.money(crossing.source,who)+T.money(crossing.destination,T.PLAYER)==1300,"wallet follows player without duplication")
  var back:=Transfer.prepare(crossing.destination,crossing.source,"8,5","7,5","trainer","",at,exit_point)
  ck(back.ok and T.money(back.destination,T.PLAYER)==balance and T.bag(back.destination,T.PLAYER).snapshot()==before,"round trip retains both sides and wallet receipt chain")
 print("MORE_ITEMS_RESULT ",JSON.stringify({"checks":checks,"failures":fails,"typed":aliases,"founder_holders":holders,"display":DisplayServer.get_name()}))
 quit(0 if fails.is_empty() else 1)

