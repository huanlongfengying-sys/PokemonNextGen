extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const B=preload("res://runtime/ecology/ecology_berries.gd")
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const U=preload("res://runtime/ecology/ecology_player_survival.gd")
const BagView=preload("res://runtime/ecology/ecology_player_bag.gd")
var checks:=0
var failures:Array=[]
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func _initialize():call_deferred("run")
func give(w,id:String,n:int=1)->bool:
 var b=T.bag(w,T.PLAYER)
 if not b.add(id,n):return false
 w.trainers[T.PLAYER].bag=b.snapshot();return true
func site(w,id:String)->Array:
 for y in range(4,w.map_height-4):
  for x in range(4,w.map_width-4):
   var p:=Vector2i(x,y)
   if not B.can_plant(w,id,p):continue
   for d in w.DIRS:
    var q:Vector2i=p+d
    if w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q):return [p,q]
 return []
func run():
 var w:=S.create_at_epoch("7,5",720*96)
 if w==null:quit(2);return
 T.register(w,T.PLAYER)
 var crops:Dictionary=w.individual.source_data("res://runtime/ecology/data/berry_catalog.json").medicinal_crops
 ck(crops.size()==7,"seven exact source varieties")
 var native_count:=0;var rare_count:=0
 for r in w.resources.values():
  if B.is_plant(r) and B.medicinal(B.id_of(r)):
   native_count+=1
   if B.id_of(r)!="APRIPLUM":rare_count+=1
 var biome:String=w.get_meta("regional_climate",{}).get("biome","")
 print("NATIVE_MEDICINAL_BIOME ",biome," count ",native_count)
 ck(rare_count==0 and native_count==(1 if biome in ["forest","wetland"] else 0),"new region respects biome-specific finite base crop, no rare variants")
 var plants:Array=[]
 for id in crops:
  var d:Dictionary=crops[id]
  var seed:String=d.seed
  ck(B.plantable(seed) and not B.plantable(id) and not B.wild_food(id),"seed only / no food bypass "+id)
  give(w,seed)
  var coords:=site(w,seed)
  if coords.is_empty():ck(false,"plant site "+id);continue
  var p:Vector2i=coords[0];var at:Vector2i=coords[1]
  var soil:Dictionary=w.Entities.soil_at(w,p);var before:int=soil.fertility
  ck(not B.plant_selected(w,seed,at,at,T.PLAYER) and T.bag(w,T.PLAYER).quantity(seed)==1,"invalid site no debit "+id)
  ck(B.plant_selected(w,seed,at,p,T.PLAYER) and T.bag(w,T.PLAYER).quantity(seed)==0 and soil.fertility==before-3,"actual plant transaction "+id)
  var r:Dictionary=w.resources.get("shrub:berry_%d_%d"%[p.x,p.y],{})
  if r.is_empty():continue
  soil.moisture=80;soil.fertility=80
  var art_ok:=true;var stages:Dictionary={}
  for i in range(4*int(d.stage_hours)):
   var stage:=B.stage(r)
   if not stages.has(stage):
    var tex:=B.texture(r)
    art_ok=art_ok and tex!=null and tex.get_width()>0
    stages[stage]=true
   B.hourly(w,r,soil)
  var yield_count:int=r.environment.products.fruit
  var pending:bool=r.environment.get("medicinal_mix_pending",false)
  ck(yield_count>=int(d.yield_min)+int(pending) and yield_count<=int(d.yield_max)+int(pending) and B.stage(r)==4 and B.plant_valid(w,r),"real hourly growth "+id)
  ck(art_ok and stages.size()==4 and B.texture(r)!=null,"all five authentic growth stage images "+id)
  var harvested:=0;var expected_mix:String=r.environment.get("medicinal_mix","")
  while r.environment.products.fruit>0:
   var drop:=B.harvest(w,r,at,T.PLAYER,99)
   if drop=="":break
   var pile:Dictionary=w.resources[drop]
   var output:=B.id_of(pile)
   ck(output==id or output==expected_mix,"exact source output "+output)
   harvested+=B.pickup(w,pile,w.pos(pile.cell),T.PLAYER)
  ck(harvested==yield_count and r.environment.products.fruit==0,"all physical fruit credits "+id)
  plants.append([r,at])
 ck(B.mix_for("APRIPLUM",49)=="" and B.mix_for("APRIPLUM",50)=="APRIPLUM_YELLOW" and B.mix_for("APRIPLUM",75)=="APRIPLUM_BLUE" and B.mix_for("APRIPLUM_BLUE",99)=="APRIPLUM_DREAM" and B.mix_for("APRIPLUM_ROYAL",99)=="APRIPLUM_AMIDA","exact original mix thresholds")
 # Prove a real mixed plant, not only the probability helper.
 var mix_coords:Array=[]
 for y in range(4,w.map_height-4):
  for x in range(4,w.map_width-4):
   var p:=Vector2i(x,y);var key:="shrub:berry_%d_%d"%[x,y]
   if B.mix_for("APRIPLUM",posmod(hash(key+":"+str(w.rng.seed)+":APRIPLUM"),100))=="" or not B.can_plant(w,"APRIPLUM_SEED",p):continue
   for d in w.DIRS:
    var q:Vector2i=p+d
    if w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q):mix_coords=[p,q];break
   if not mix_coords.is_empty():break
  if not mix_coords.is_empty():break
 ck(not mix_coords.is_empty(),"real site for original mixed seed")
 if not mix_coords.is_empty():
  give(w,"APRIPLUM_SEED")
  var p:Vector2i=mix_coords[0];var at:Vector2i=mix_coords[1]
  ck(B.plant_selected(w,"APRIPLUM_SEED",at,p,T.PLAYER),"mixed seed planted through same owner")
  var mixed:Dictionary=w.resources["shrub:berry_%d_%d"%[p.x,p.y]]
  var expected:String=mixed.environment.medicinal_mix
  var soil:Dictionary=w.Entities.soil_at(w,p);soil.moisture=80;soil.fertility=80
  for i in range(48):B.hourly(w,mixed,soil)
  ck(expected!="" and mixed.environment.medicinal_mix_pending and B.art_key(mixed).ends_with(expected) and B.texture(mixed)!=null,"real mixed crop and original combined mature art")
  var count_before:int=T.bag(w,T.PLAYER).quantity(expected)
  var n:int=mixed.environment.products.fruit
  var first:=B.harvest(w,mixed,at,T.PLAYER,99)
  ck(first!="" and B.id_of(w.resources[first])=="APRIPLUM" and B.pickup(w,w.resources[first],w.pos(w.resources[first].cell),T.PLAYER)==n-1,"base crop real stock collected first")
  var second:=B.harvest(w,mixed,at,T.PLAYER,99)
  ck(second!="" and B.id_of(w.resources[second])==expected and B.pickup(w,w.resources[second],w.pos(w.resources[second].cell),T.PLAYER)==1 and T.bag(w,T.PLAYER).quantity(expected)==count_before+1 and not mixed.environment.medicinal_mix_pending,"exact mixed crop extra collected once")
 if not plants.is_empty():
  var r:Dictionary=plants[0][0];var at:Vector2i=plants[0][1];var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
  r.environment.berry_progress=1;soil.moisture=0
  B.hourly(w,r,soil)
  ck(r.environment.medicinal_withered and r.environment.products.fruit==1 and B.texture(r)!=null,"dry crop withers and original art")
  var drop:=B.harvest(w,r,at,T.PLAYER,1)
  ck(drop!="" and B.id_of(w.resources[drop])=="WITHERED_APRIPLUM" and B.pickup(w,w.resources[drop],w.pos(w.resources[drop].cell),T.PLAYER)==1,"withered crop actual pickup")
  ck(not r.environment.medicinal_withered and r.environment.berry_progress==0,"withered cycle resets once")
 give(w,"WITHERED_APRIPLUM",1);give(w,"ECO_SOIL",1)
 var gear:=E.fresh();var needs:=U.fresh()
 var compost:=E.complete(w,gear,needs,"legacy_apriplum_compost",false,T.PLAYER,site(w,"APRIPLUM_SEED")[1])
 ck(compost.ok and T.bag(w,T.PLAYER).quantity("APRIPLUM_COMPOST")==1,"withered fruit actual compost recipe")
 ck(E.complete(w,gear,needs,"legacy_apriplum_soil",false,T.PLAYER,site(w,"APRIPLUM_SEED")[1]).ok and T.bag(w,T.PLAYER).quantity("ECO_COMPOST")==1,"existing soil amendment inventory")
 var bag:=BagView.new();root.add_child(bag);await process_frame
 give(w,"APRIPLUM_SEED")
 bag.open_with(w);bag.set_pocket(2);bag.selected="APRIPLUM_SEED";bag.show_detail()
 ck(bag.plant_action.visible and not bag.eat_action.visible,"actual seed UI planting action")
 bag.selected="APRIPLUM";bag.show_detail()
 ck(not bag.plant_action.visible and not bag.eat_action.visible,"fruit UI avoids duplicate seed path")
 bag.queue_free();await process_frame
 var restored:=S.restore_native("7,5",JSON.parse_string(JSON.stringify(w.snapshot())))
 ck(restored!=null and T.bag(restored,T.PLAYER).snapshot()==T.bag(w,T.PLAYER).snapshot(),"real regional restore crop and inventory")
 print("LEGACY_CROPS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"crops":crops.size(),"display":DisplayServer.get_name()}))
 quit(0 if failures.is_empty() else 1)

