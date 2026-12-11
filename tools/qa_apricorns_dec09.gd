extends "res://tools/qa_formal_buildings_dec09.gd"
const Crop=preload("res://runtime/ecology/ecology_berries.gd")
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const APROUT="res://.motion-unification/apricorns-dec09/"
func run()->void:
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology
 var crops:Dictionary={};var berry_count:=0
 for r in w.resources.values():
  if Crop.is_plant(r):
   var id:=Crop.id_of(r)
   if Crop.apricorn(id):
    if not crops.has(id):crops[id]=[]
    crops[id].append(r)
   else:berry_count+=1
 check(crops.size()==7 and crops.values().all(func(a):return a.size()==2) and berry_count==158,"seven colors two new empty plants each and all 158 food berries")
 if crops.size()!=7:result();return
 var prior_size:int=w.resources.size();Crop.install(w)
 check(w.resources.size()==prior_size,"one-time install no duplicated resources")
 var bag=T.bag(w,T.PLAYER)
 if bag==null:T.register(w,T.PLAYER,10);bag=T.bag(w,T.PLAYER)
 check(bag!=null,"canonical player inventory")
 if bag==null:result();return
 var ripe:Dictionary={}
 for id in crops:
  var r:Dictionary=crops[id][0];var e:Dictionary=r.environment
  var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
  soil.moisture=80;soil.fertility=80;e.health=100.0
  var stock:int=e.products.fruit;var fertility:int=soil.fertility
  check(stock==0 and e.berry_progress==0 and Crop.plant_valid(w,r),"empty native seedling "+id)
  for i in range(47):Crop.hourly(w,r,soil)
  check(e.products.fruit==0 and e.berry_progress==47,"not ripe before 48 suitable hours "+id)
  Crop.hourly(w,r,soil)
  check(e.products.fruit==1 and soil.fertility==fertility-1 and Crop.stage(r)==4,"one mature nut and finite soil debit "+id)
  check(Crop.texture(r)!=null and Crop.texture({"kind":"berry","berry_id":id})!=null,"tree and item art "+id)
  var young:Dictionary=crops[id][1];var ys:Dictionary=w.Entities.soil_at(w,w.pos(young.cell))
  var ym:int=ys.moisture;ys.moisture=0;var progress:int=young.environment.berry_progress
  Crop.hourly(w,young,ys);ys.moisture=ym
  check(young.environment.berry_progress==progress and young.environment.products.fruit==0,"dry soil blocks crop growth "+id)
  check(not Crop.wild_food(id) and Crop.plantable(id) and g.Buildings.storable(w,id),"nonfood plantable material "+id)
  ripe[id]=r
 var id:="REDAPRICORN";var r:Dictionary=ripe[id]
 var p:Vector2i=w.pos(r.cell);var at:=Vector2i(-1,-1)
 for d in w.DIRS:
  var q:Vector2i=p+d
  if w.walkable(q) and w.resource_at(q)=="" and stand(g,q):at=q;break
 check(at.x>=0,"native player can approach ripe tree")
 if at.x<0:result();return
 g.ecology_view.local_resource_minute=-1;g.ecology_view.make_resources()
 await process_frame
 check(g.ecology_view.plants.has(r.id),"actual rendered resource node")
 await capture("apricorn_red_ripe_dec09")
 check(menu(g,r,"resource_harvest"),"formal right-click harvest action")
 g.player_intent_tick(0.0)
 await process_frame
 var drop:Dictionary={}
 for q in w.resources.values():
  if q.kind=="berry" and Crop.id_of(q)==id and q.stock>0:drop=q;break
 check(not drop.is_empty() and r.environment.products.fruit==0 and r.environment.berry_progress==24,"harvest creates finite physical item")
 if drop.is_empty():result();return
 var old_count:int=E.counts(w).get(id,0)
 var dp:Vector2i=w.pos(drop.cell)
 if w.distance(g.cell,dp)>1:stand(g,dp)
 check(menu(g,drop,"resource_pickup"),"formal right-click pickup")
 g.player_intent_tick(0.0)
 await process_frame
 check(drop.stock==0 and E.counts(w).get(id,0)==old_count+1,"physical nut transferred into canonical inventory")
 var old:Dictionary=E.counts(w).duplicate();g.player_survival.hunger=75.0
 check(not preload("res://runtime/ecology/ecology_player_survival.gd").eat(w,g.player_survival,id) and E.counts(w)==old,"cannot eat crafting nut")
 g.player_bag_toggle();var bv=g.player_bag_view
 bv.set_pocket(6);bv.selected=id;bv.show_detail()
 check(bv.plant_action.visible and not bv.eat_action.visible and not bv.action.visible,"apricorn bag material offers planting, no eating")
 await capture("apricorn_bag_dec09")
 g.player_bag_close()
 var sow:=Vector2i(-1,-1)
 for radius in range(1,12):
  for y in range(-radius,radius+1):
   for x in range(-radius,radius+1):
    var q:=at+Vector2i(x,y)
    if not w.walkable(q) or w.resource_at(q)!="" or w.Caves.near_portal(w,q,2) or Crop.root_near(w,q)=="" or not g.Buildings.safe_cell(w,q):continue
    var s:Dictionary=w.Entities.soil_at(w,q)
    if s.moisture<25 or s.fertility<20 or s.compaction>60:continue
    for delta in w.DIRS:
     if stand(g,q+delta):sow=q;break
    if sow.x>=0:break
   if sow.x>=0:break
  if sow.x>=0:break
 check(sow.x>=0,"legal planting soil")
 if sow.x<0:result();return
 g.begin_sow(id);g.queue_build(sow);g.pump_build();g.cancel_build()
 var seed:Dictionary=w.resources.get(w.resource_at(sow),{})
 check(Crop.is_plant(seed) and Crop.id_of(seed)==id and E.counts(w).get(id,0)==old_count,"formal sow consumes one real nut")
 # Natural ripe fruit fall and remote shared hourly propagation.
 var rr:Dictionary=ripe["BLUEAPRICORN"];var rs:Dictionary=w.Entities.soil_at(w,w.pos(rr.cell))
 rr.environment.apricorn_ripe_hours=72
 var clock:int=w.minute
 # Isolated clock-aligned hourly fixture; no official save or elapsed-speed claim.
 var s:Dictionary=w.snapshot();var ledger:=Macro.Ledger.new(s,"3,3")
 var remote_r:Dictionary=s.resources[rr.id]
 ledger.minute=1440
 Crop.hourly(ledger,remote_r,s.soil[w.key(w.pos(rr.cell))])
 check(remote_r.environment.products.fruit==0 and s.resources.values().any(func(x):return x.kind=="berry" and Crop.id_of(x)=="BLUEAPRICORN" and x.stock==1),"remote shared fruit fall uses same finite physical stock")
 # Real UI craft and native timer, fixture materials only. Use remaining ripe trees.
 for col in ripe:
  if col==id:continue
  var tree:Dictionary=ripe[col];var posi:Vector2i=w.pos(tree.cell)
  var pile:String=""
  for delta in w.DIRS:
   var q:Vector2i=posi+delta
   if w.walkable(q):pile=Crop.harvest(w,tree,q,T.PLAYER,1)
   if pile!="":break
  if pile!="":
   var res:Dictionary=w.resources[pile]
   Crop.pickup(w,res,w.pos(res.cell),T.PLAYER)
 bag=T.bag(w,T.PLAYER);bag.add(id,1);bag.add("ECO_REFINED_METAL",7);bag.add("ECO_BUILD_BENCH",1);w.trainers[T.PLAYER].bag=bag.snapshot()
 var bp:=site(g)
 check(bp.x>=0 and place(g,"ECO_BUILD_BENCH",bp,bp+Vector2i(0,1)),"actual placed crafting workbench")
 if bp.x<0:result();return
 g.open_craft();await process_frame
 var cv=g.craft_view
 check(cv.recipes.item_count==E.RECIPES.size(),"all recipes in formal crafting list")
 for color in ["red","blue","yellow","green","pink","white","black"]:
  var recipe:String="apricorn_"+color
  var rr2:Dictionary=E.RECIPES[recipe]
  var ingredient:String=color.to_upper()+"APRICORN"
  var before:Dictionary=E.counts(w).duplicate();g.player_survival.energy=100.0
  check(g.Training.Capture.BALLS.has(rr2.out) and g.PlayerUI.item_icon(rr2.out)!=null,"canonical ball output and native art "+color)
  cv.selected=recipe;cv.refresh(true)
  cv.make_button.pressed.emit();g.pump_gear()
  if g.craft_job.is_empty():check(false,"workbench starts "+recipe);continue
  var deadline:int=g.craft_job.started+g.craft_job.duration
  var tries:=0
  while w.minute<deadline and tries<1000:
   w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear();tries+=1
  check(g.craft_job.is_empty() and E.counts(w).get(ingredient,0)==int(before.get(ingredient,0))-1 and E.counts(w).get("ECO_REFINED_METAL",0)==int(before.get("ECO_REFINED_METAL",0))-1 and E.counts(w).get(rr2.out,0)==int(before.get(rr2.out,0))+1,"native timed finite ball recipe "+color)
 await capture("apricorn_crafting_dec09")
 cv.hide()
 var saved:Dictionary=w.snapshot()
 var restored:=Session.restore_native("3,3",JSON.parse_string(JSON.stringify(saved)))
 check(restored!=null,"native snapshot restore of all crop and inventory changes")
 if restored!=null:
  var a:Dictionary=E.counts(w);var b:Dictionary=E.counts(restored)
  var inventory_equal:bool=a.size()==b.size() and a.keys().all(func(key):return b.has(key) and float(b[key])==float(a[key]))
  var actual:Dictionary=restored.resources.get(seed.id,{})
  var same_plant:bool=Crop.is_plant(actual) and Crop.id_of(actual)==id and restored.pos(actual.cell)==w.pos(seed.cell) and float(actual.environment.berry_progress)==float(seed.environment.berry_progress)
  print("APRICORN_RESTORE_DIAG ",JSON.stringify({"before":a,"after":b,"expected_plant":Crop.id_of(seed),"actual_plant":Crop.id_of(actual),"seed_uid":seed.id,"plant_progress":actual.get("environment",{}).get("berry_progress",-1),"inventory_equal":inventory_equal,"same_plant":same_plant}))
  check(inventory_equal and same_plant,"restored original inventory and planted nut")
  restored=null
 g.free();result()
