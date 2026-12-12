extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const V=preload("res://runtime/ecology/ecology_vitals.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const U=preload("res://runtime/ecology/ecology_player_survival.gd")
const View=preload("res://runtime/ecology/ecology_player_bag.gd")
var failures:Array=[]
var checks:=0
func ck(ok:bool,label:String)->void:
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func _initialize():call_deferred("run")
func site(w)->Vector2i:
 for y in range(5,w.map_height-5):
  for x in range(5,w.map_width-5):
   var q:=Vector2i(x,y)
   if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):return q
 return Vector2i(-1,-1)
func give(w,owner:String,id:String,n:int=1)->bool:
 var b=T.bag(w,owner)
 if b==null or not b.add(id,n):return false
 w.trainers[owner].bag=b.snapshot();return true
func run():
 var w:=S.create_at_epoch("7,5",720*96)
 if w==null or not w.initialized:quit(2);return
 ck(T.register(w,T.PLAYER),"native bag")
 var data:=T.pack_data(w)
 ck(data.packs.size()==36 and data.pools.size()==18,"36 old handlers / 18 attributes")
 var results:=0
 for id in data.packs:
  var rule:Dictionary=data.packs[id]
  give(w,T.PLAYER,id)
  var before:Dictionary=T.bag(w,T.PLAYER).snapshot()
  var r:=T.open_machine_pack(w,T.PLAYER,id)
  var b=T.bag(w,T.PLAYER)
  var n:=0;var exact:bool=r.ok and b.quantity(id)==0
  for out in r.get("outputs",{}):
   var qty:int=r.outputs[out];n+=qty
   if out not in data.pools[rule.type] or b.quantity(out)!=int(before.get(out,0))+qty:exact=false
  ck(exact and n==int(rule.count),"native pack "+id)
  results+=n
 ck(results==72,"72 exact machine debits/credits")
 # Force every result of one full stack to fail without advancing RNG.
 var full_owner:="trainer:pack_full";T.register(w,full_owner)
 for id in data.pools.NORMAL:give(w,full_owner,id,999)
 give(w,full_owner,"NORMALPACK2")
 var before_full:Dictionary=T.bag(w,full_owner).snapshot()
 var rng_state:int=w.rng.state
 ck(not T.open_machine_pack(w,full_owner,"NORMALPACK2").ok and w.rng.state==rng_state and T.bag(w,full_owner).snapshot()==before_full,"full bag atomic RNG and stock rollback")
 var p:=site(w)
 if p.x<0:quit(2);return
 var uid:=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
 if uid=="":quit(2);return
 var a:Dictionary=w.animals[uid];T.bind(w,a,T.PLAYER,"POKEBALL",true)
 give(w,T.PLAYER,"THUNDERSTONE");give(w,T.PLAYER,"FIRESTONE");give(w,T.PLAYER,"ALORASTONE")
 var bag_before:Dictionary=T.bag(w,T.PLAYER).snapshot()
 ck(not T.use_party_item(w,T.PLAYER,uid,"FIRESTONE").ok and T.bag(w,T.PLAYER).snapshot()==bag_before,"wrong stone untouched")
 ck(not T.use_party_item(w,T.PLAYER,uid,"ALORASTONE").ok and T.bag(w,T.PLAYER).snapshot()==bag_before,"missing exact regional form rejected")
 var view:=View.new();root.add_child(view);await process_frame
 view.open_with(w);view.set_pocket(1)
 var ix:=-1
 for i in range(view.list.item_count):
  if view.list.get_item_metadata(i)=="THUNDERSTONE":ix=i;break
 ck(ix>=0,"stone in actual bag UI")
 if ix>=0:
  view.list.select(ix);view.list.item_selected.emit(ix);view.action.pressed.emit()
  var i:=view.item_targets.get_item_index(0)
  ck(i>=0 and view.item_targets.get_item_metadata(i).mode=="evolve","actual evolution target menu")
  if i>=0:view.item_targets.id_pressed.emit(0);view.item_targets.hide()
 ck(a.species_id=="RAICHU" and a.uid==uid and T.contained(a) and T.bag(w,T.PLAYER).quantity("THUNDERSTONE")==0,"real evolution retains original actor UID and pays stone")
 ck(not w.evolve(a,"PIKACHU",int(a.level),"THUNDERSTONE"),"direct world evolution cannot bypass real item/debit")
 view.close();root.remove_child(view);view.free()
 # Use each other currently installed exact item edge in a separate
 # trainer's real bag; no expanded species are fabricated.
 var total:=1
 for edge in w.kanto_catalog.native_evolution_edges:
  if edge[2]!="Item" or edge[3] in ["ALORASTONE","GALARSTONE"] or not w.individual.catalog.has_record("species",edge[1]) or edge[0]=="PIKACHU" or edge[1] in w.KantoTrialMap.RETIRED_SPECIES:continue
  var id:=str(edge[0]);var target:=str(edge[1]);var item:=str(edge[3])
  var owner:="trainer:stone_"+str(total);T.register(w,owner)
  var gender:="GENDERLESS" if w.individual.catalog.get_record("species",id).gender_ratio=="Genderless" else "MALE" if w.individual.catalog.get_record("species",id).gender_ratio=="AlwaysMale" else "FEMALE"
  var spawn_at:=p
  if w.Profiles.declaration(id).get("body","")=="aquatic":
   spawn_at=Vector2i(-1,-1)
   for raw in w.water_cells.values():
    var wet:=w.pos(raw)
    if w.Entities.liquid_at(w,wet) and w.Entities.Basins.supports(w,{"species_id":id},wet):spawn_at=wet;break
  var actor_uid:=w.spawn(id,spawn_at,gender,false,[],true)
  if actor_uid=="":
   ck(false,"spawn "+id);continue
  var actor:Dictionary=w.animals[actor_uid]
  T.bind(w,actor,owner,"POKEBALL",true)
  give(w,owner,item)
  var r:=T.use_party_item(w,owner,actor_uid,item)
  ck(r.ok and actor.species_id==target and actor.uid==actor_uid and T.bag(w,owner).quantity(item)==0,"item evolution "+id+" -> "+target+" via "+item+" "+str(r.reason))
  total+=1
 ck(total==20,"all twenty currently installed exact item evolution edges")
 print("STONE_CASES ",total)
 # Existing special medicine and contest-food effects.
 for item in ["SUPERHOT","MACHOBRACE","FRESHSTARTMOCHI","REDPOKEBLOCK1","ORANBERRY","REVIVE"]:give(w,T.PLAYER,item)
 a.happiness=0
 ck(T.use_party_item(w,T.PLAYER,uid,"SUPERHOT").ok and a.happiness==60,"tropical drink original happiness effect")
 ck(T.use_party_item(w,T.PLAYER,uid,"MACHOBRACE").ok and a.happiness==110,"secret training machine original effect")
 var ivs:Dictionary=a.iv.duplicate()
 var pre_rng:int=w.rng.state
 ck(T.use_party_item(w,T.PLAYER,uid,"FRESHSTARTMOCHI").ok and a.iv!=ivs and w.rng.state!=pre_rng,"native random IV effect")
 var sheen:float=a.contest.sheen
 ck(T.use_party_item(w,T.PLAYER,uid,"REDPOKEBLOCK1").ok and a.contest.sheen>sheen,"native contest food")
 ck(T.use_party_item(w,T.PLAYER,uid,"ORANBERRY","held").ok and a.held_item=="ORANBERRY","explicit berry hold")
 ck(T.use_party_item(w,T.PLAYER,uid,"","take").ok and T.bag(w,T.PLAYER).quantity("ORANBERRY")==1,"berry hold can be returned")
 V.harm(w,a,100.0)
 ck(a.hp==0 and a.has("ko_recover_at"),"real living KO")
 ck(T.use_party_item(w,T.PLAYER,uid,"REVIVE").ok and a.hp>0 and not a.has("ko_recover_at") and a.activity=="rest","revive clears KO without changing UID")
 # Existing building and equipment owners, using real bench and finite
 # QA material inputs. No user save is touched.
 var needs:=U.fresh();var gear:=E.fresh()
 give(w,T.PLAYER,"ECO_BUILD_BENCH")
 var at:=Vector2i(-1,-1);var bench:=Vector2i(-1,-1)
 for y in range(6,w.map_height-6):
  for x in range(6,w.map_width-6):
   var q:=Vector2i(x,y)
   if not w.Entities.Buildings.safe_cell(w,q,"ECO_BUILD_BENCH"):continue
   for d in w.DIRS:
    var n:Vector2i=q+d
    if w.walkable(n) and w.SpatialMotion.player_clear(w,n,n):bench=q;at=n;break
   if at.x>=0:break
  if at.x>=0:break
 ck(at.x>=0 and w.Entities.Buildings.place(w,needs,"ECO_BUILD_BENCH",bench,at),"real constructed bench")
 w.player_obstacle=at
 for id in ["legacy_potion","legacy_antidote","legacy_pokeball","legacy_greatball","legacy_ultraball","legacy_honey"]:
  var r:Dictionary=E.RECIPES[id]
  for k in r["in"]:give(w,T.PLAYER,k,int(r["in"][k]))
  var stock:Dictionary=T.bag(w,T.PLAYER).snapshot()
  var old_energy:float=needs.energy
  var made:=E.complete(w,gear,needs,id,false,T.PLAYER,at)
  var b=T.bag(w,T.PLAYER)
  var exact:bool=made.ok and b.quantity(r.out)==int(stock.get(r.out,0))+int(r.quantity)
  for k in r["in"]:exact=exact and b.quantity(k)==int(stock[k])-int(r["in"][k])
  ck(exact and is_equal_approx(needs.energy,old_energy-float(r.energy)),"real crafting "+id+" "+str(made.get("reason","")))
 var bstate:Dictionary=T.bag(w,T.PLAYER).snapshot();var ep:float=needs.energy
 ck(not E.complete(w,gear,needs,"legacy_ultraball",false,T.PLAYER,at).ok and T.bag(w,T.PLAYER).snapshot()==bstate and needs.energy==ep,"no materials no crafted ball")
 # Real context and existing capture math on a native wild body.
 var wild_uid:=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
 var wild:Dictionary=w.animals[wild_uid]
 var ctx:=T.capture_context(w,T.PLAYER,wild)
 ck(ctx.turn==0 and "RAICHU" in ctx.owned_species and ctx.active_party.is_empty(),"real owned party and first throw context")
 var old_minute:int=w.minute
 w.minute=0
 var night:=T.capture_context(w,T.PLAYER,wild)
 var unit=w.individual.unit(wild)
 var base:float=T.Capture.rate_for(unit,"POKEBALL",night)
 ck(night.night_or_cave and T.Capture.rate_for(unit,"DUSKBALL",night)==base*3 and T.Capture.rate_for(unit,"QUICKBALL",night)==base*5,"real night and first throw modifiers")
 ck(T.Capture.rate_for(unit,"GIGABALL",night)==floor(base*3) and T.throw_supported("GIGABALL") and not T.throw_supported("DMIF_FUSIONBALL"),"source exact giga multiplier / fusion excluded")
 w.minute=old_minute
 give(w,T.PLAYER,"IN_DELTABALL")
 var before_ball:Dictionary=T.bag(w,T.PLAYER).snapshot()
 ck(not T.begin_throw(w,T.PLAYER,p,wild_uid,"IN_DELTABALL").ok and T.bag(w,T.PLAYER).snapshot()==before_ball,"unavailable story ball not charged")
 # Actual swept projectile, using a close unobstructed contact site.
 var captured:=false
 wild.hp=1;wild.hp_residual=0.0;wild.energy=1.0;wild.status="SLEEP";wild.status_turns=2
 give(w,T.PLAYER,"HEALBALL",4)
 for d in w.DIRS:
  var here:Vector2i=w.pos(wild.cell)+d*2
  if not w.walkable(here) or not w.SpatialMotion.player_clear(w,here,here) or T.capture_reason(w,T.PLAYER,here,wild)!="":continue
  var token:=T.begin_throw(w,T.PLAYER,here,wild_uid,"HEALBALL")
  if not token.ok:continue
  var contact:=T.ball_contact(w,token,token.origin,token.aim)
  var result:=T.settle_throw(w,token,contact.get("uid","")==wild_uid)
  if result.get("caught",false):captured=true;break
 ck(captured and wild.hp==V.maximum(wild) and wild.hp_residual==0 and wild.energy==100 and wild.status=="NONE" and T.contained(wild),"real swept heal ball captures and restores original UID")
 bstate=T.bag(w,T.PLAYER).snapshot()
 var restored:=S.restore_native("7,5",JSON.parse_string(JSON.stringify(w.snapshot())))
 ck(restored!=null and restored.animals[uid].species_id=="RAICHU" and T.bag(restored,T.PLAYER).snapshot()==bstate,"actual regional save restore all transactions")
 print("LEGACY_EFFECTS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"packs":36,"pack_rewards":results,"stones":total,"recipes":6,"display":DisplayServer.get_name()}))
 quit(0 if failures.is_empty() else 1)

