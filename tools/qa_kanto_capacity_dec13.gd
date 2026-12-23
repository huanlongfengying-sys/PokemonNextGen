extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const P=preload("res://runtime/ecology/ecology_player_survival.gd")
const R=preload("res://runtime/ecology/ecology_kanto_biomes.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String)->bool:
 checks+=1
 if not ok:failures.append(msg)
 print("PASS " if ok else "FAIL ",msg)
 return ok
func finish():
 print("CAPACITY_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func run():
 var w=S.create("0,8",0,0)
 if not ck(w!=null,"actual Pallet landscape"):finish();return
 var B=w.Entities.Berries
 var H=w.Entities.Heightfield
 var farm:=Vector2i(-1,-1);var at:=Vector2i(-1,-1)
 for y in range(4,w.map_height-4):
  for x in range(4,w.map_width-4):
   var p:=Vector2i(x,y)
   if H.reserved_public(w,p) or not w.walkable(p) or w.resource_at(p)!="" or B.root_near(w,p)!="":continue
   if not B.can_plant(w,"ORANBERRY",p):continue
   for d in w.DIRS:
    var q:Vector2i=p+d
    if w.walkable(q) and w.resource_at(q)=="":farm=p;at=q;break
   if farm.x>=0:break
  if farm.x>=0:break
 if not ck(farm.x>=0,"root-free cultivable soil"):finish();return
 var bag=P.bag(w,"trainer:player")
 if not ck(bag!=null and bag.add("ORANBERRY",1),"existing inventory seed"):finish();return
 w.trainers["trainer:player"].bag=bag.snapshot()
 var before:int=w.Entities.soil_at(w,farm).fertility
 if not ck(B.plant_selected(w,"ORANBERRY",at,farm,"trainer:player"),"native planting without nearby tree"):finish();return
 var r:Dictionary=w.resources["shrub:berry_%d_%d"%[farm.x,farm.y]]
 ck(r.source=="" and w.Entities.soil_at(w,farm).fertility==before-3 and P.bag(w,"trainer:player").quantity("ORANBERRY")==0,"finite seed and soil debit")
 ck(not B.plant_selected(w,"ORANBERRY",at,farm,"trainer:player"),"no duplicate planting")
 var soil:Dictionary=w.Entities.soil_at(w,farm)
 for i in range(4*int(B.rows()["ORANBERRY"].stage_hours)+1):
  if r.environment.products.fruit>0:break
  B.hourly(w,r,soil)
 var fruit:int=r.environment.products.fruit
 var pile:String=B.harvest(w,r,at,"trainer:player",1)
 ck(fruit>0 and pile!="" and r.environment.products.fruit==fruit-1,"actual crop growth and harvest")
 if pile!="":ck(B.pickup(w,w.resources[pile],at,"trainer:player")==1 and P.bag(w,"trainer:player").quantity("ORANBERRY")==1,"harvest to same bag")
 ck(S.restore_native("0,8",w.snapshot())!=null,"root-free crop survives native snapshot")
 w=S.create("6,1",0,0)
 if not ck(w!=null,"native wetland"):finish();return
 var found:=false
 for rid in w.resource_kind_index.get("aquatic",[]):
  var a:Dictionary=w.resources[rid]
  if not P.fiber_source(w,a):continue
  for d in w.DIRS:
   var bank:Vector2i=w.pos(a.cell)+d
   if not w.walkable(bank) or w.water_cells.has(w.key(bank)):continue
   var previous:int=a.stock
   var n:int=P.fiber(w,P.fresh(),a,bank)
   if n<=0:continue
   found=ck(a.stock==previous-n and P.bag(w,"trainer:player").quantity("ECO_FIBER")==n and w.totals.habitat049_aquatic_used==n,"shore harvest debits aquatic stock and credits existing fiber")
   break
  if found:break
 if not found:ck(false,"reachable aquatic plant")
 ck(w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil),"aquatic material conservation")
 ck(S.restore_native("6,1",w.snapshot())!=null,"harvested watershed native reload")
 var sources:Dictionary=S.Gen.founder_water_sources(w)
 ck(not sources.is_empty(),"finite basin food budget")
 for basin in sources:
  var row:Dictionary=sources[basin]
  ck(row.supply.size()==4 and S.Gen.water_diet_budget_ok(row.supply,{}),"four native food channels "+basin)
 # Test the real finite trophic transaction against original BFS order.
 var more=w.Entities.More
 var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
 var tested:=false;var empty_case:Dictionary={}
 for rid in w.resource_kind_index.get("aquatic",[]):
  var target:Dictionary=w.resources[rid]
  var kind:String=more.water_food_kind(w,target)
  if kind not in ["plankton","benthos"]:continue
  var allowed:Array=["algae","plant"] if kind=="plankton" else ["algae","plant","plankton"]
  var here:Vector2i=w.pos(target.cell)
  var donor:Dictionary={}
  for q in reach.water_routes(w,here,{},6):
   var candidate:Dictionary=w.resources.get(w.resource_at(q),{})
   if candidate.get("kind")=="aquatic" and candidate.id!=target.id and candidate.stock>=3 and more.water_food_kind(w,candidate) in allowed:donor=candidate;break
  if target.stock==target.capacity:
   target.stock-=1;more.log_flow(w,"aquatic","used",1)
  if donor.is_empty():
   if empty_case.is_empty():empty_case=target
   continue
  if not tested:
   var donor_before:int=donor.stock;var before_target:int=target.stock
   tested=ck(more.grow_microfauna(w,target) and donor.stock==donor_before-2 and target.stock==before_target+1,"same first reachable donor, actual 2:1 conversion")
 if not tested:ck(false,"native trophic donor exists")
 if not empty_case.is_empty():
  var here:Vector2i=w.pos(empty_case.cell);var t:=Time.get_ticks_usec()
  for i in range(200):reach.water_routes(w,here,{},6)
  var baseline:=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();var changed:=false
  for i in range(200):changed=more.grow_microfauna(w,empty_case) or changed
  var elapsed:=Time.get_ticks_usec()-t
  print("NO_DONOR_BENCH ",JSON.stringify({"iterations":200,"bfs_us":baseline,"filtered_us":elapsed}))
  ck(not changed,"no imaginary food without donor")
 ck(more.valid(w,w.resources,w.water_cells,w.totals,true,w.soil),"trophic stock conservation")
 ck(S.restore_native("6,1",w.snapshot())!=null,"trophic transaction restore")
 finish()
