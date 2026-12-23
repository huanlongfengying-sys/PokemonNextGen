extends SceneTree
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Legacy=preload("res://runtime/ecology/ecology_world_legacy.gd")
const Survival=preload("res://runtime/ecology/ecology_player_survival.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var fails:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
 checks+=1
 print("LEGACY ",ok," ",label)
 if not ok:fails.append(label)
 return ok
func done():
 print("LEGACY_RESULT ",JSON.stringify({"checks":checks,"failures":fails}))
 quit(0 if fails.is_empty() else 1)
func run():
 var w:Session.W=null
 var region:=""
 var r:Dictionary={}
 var at:=Vector2i(-1,-1)
 # Rare geology is deliberately not guaranteed in every region. Search the
 # existing atlas in order without overriding stock, seeds or exposure.
 for y in range(Session.Atlas.HEIGHT):
  for x in range(Session.Atlas.WIDTH):
   var id:=Session.Atlas.key(Vector2i(x,y))
   if id==Session.Atlas.ANCHOR:continue
   w=Session.create_at_epoch(id,0)
   if w==null:continue
   for row in w.resources.values():
    if Legacy.inclusion(w,row)=="" or not Survival.safe_work(w,row):continue
    for d in w.DIRS:
     var p:Vector2i=w.pos(row.cell)+d
     if w.walkable(p) and not Legacy.local_clue(w,p).is_empty():r=row;at=p;break
    if not r.is_empty():break
   if not r.is_empty():region=id;break
   w=null
  if not r.is_empty():break
 if not ck(w!=null,"native regional world"):done();return
 for choices in Legacy.INCLUSIONS.values():
  for item in choices:ck(w.individual.catalog.has_record("items",item),"imported catalog "+item)
 print("ORE_REGION ",region," COUNTS ",w.resource_kind_index.get("ore",[]).size())
 if not ck(not r.is_empty(),"naturally generated finite ore with rare inclusion"):done();return
 ck(not Legacy.local_clue(w,at).is_empty(),"actual nearby mineral clue")
 var rare:=Legacy.inclusion(w,r)
 var source_stock:int=r.stock
 var material:=Survival.material_item(w,r)
 var owner:String=w.Trainer.PLAYER
 w.Trainer.register(w,owner,0)
 var needs:Dictionary=Survival.fresh()
 var bag=w.Trainer.bag(w,owner)
 bag.add(rare,bag.capacity(rare));w.trainers[owner].bag=bag.snapshot()
 while int(r.stock)>8:
  needs.energy=100.0
  if not ck(Survival.gather(w,needs,r,at,false).ok,"ordinary native mining"):done();return
 var remaining:int=r.stock;var energy:float=needs.energy
 ck(not Survival.gather(w,needs,r,at,false).ok and r.stock==remaining and needs.energy==energy,"full rare stack rejects without payment")
 bag=w.Trainer.bag(w,owner);bag.remove(rare,bag.quantity(rare));w.trainers[owner].bag=bag.snapshot()
 needs.energy=100.0
 var result:Dictionary=Survival.gather(w,needs,r,at,false)
 ck(result.ok and result.treasure==rare and r.stock==0,"native mining releases one finite rare item")
 bag=w.Trainer.bag(w,owner)
 ck(bag.quantity(rare)==1 and bag.quantity(material)==source_stock-1,"physical units conserved, no free extra material")
 ck(not Survival.gather(w,needs,r,at,false).ok and w.Trainer.bag(w,owner).quantity(rare)==1,"depleted deposit cannot be farmed")
 ck(Legacy.inclusion(w,r)=="" and Legacy.nearby_history(w,at).any(func(e):return e.kind=="treasure_extracted"),"spent site persists as nearby history")
 var state:Dictionary=w.snapshot()
 ck(Legacy.valid(state.totals,w.minute),"archive snapshot is valid")
 var bad:Dictionary=state.totals.duplicate(true);bad[Legacy.HISTORY_KEY][0].minute=w.minute+1
 ck(not Legacy.valid(bad,w.minute),"future forged history rejected")
 var ledger=Macro.Ledger.new(state,region)
 ledger.event("overlord_ascended","",{"cell":w.xy(at)})
 ck(state.totals[Legacy.HISTORY_KEY].back().kind=="overlord_ascended","dormant ledger shares historical archive")
 var a:Dictionary={}
 for i in range(300):
  Legacy.record(a,{"minute":i,"kind":"skill_mastered","uid":"test","data":{}})
 ck(a[Legacy.HISTORY_KEY].size()==256 and a[Legacy.HISTORY_KEY][0].minute==44,"bounded archive retains latest significant history")
 var exposed:Dictionary={}
 for ore in w.resources.values():
  if ore.kind=="ore" and ore.stock>0 and ore.capacity>=4 and Legacy.inclusion(w,ore)=="":exposed=ore;break
 if ck(not exposed.is_empty(),"ordinary deposit for erosion fixture"):
  var p:Vector2i=w.pos(exposed.cell)
  Legacy.expose(w,{"minute":w.minute,"kind":"surface_eroded","data":{"cell":w.xy(p)}})
  ck(Legacy.inclusion(w,exposed)!="","erosion event exposes finite existing mineral")
  ck(w.totals.get(Legacy.EXPOSED_KEY,{}).has(exposed.id),"environmental provenance persisted")
 var important:Dictionary={}
 Legacy.record(important,{"minute":0,"kind":"overlord_ascended","uid":"historic","data":{}})
 for i in range(1,300):
  Legacy.record(important,{"minute":i,"kind":"human_parley","uid":"routine","data":{}})
 ck(important[Legacy.HISTORY_KEY].size()==256 and important[Legacy.HISTORY_KEY][0].kind=="overlord_ascended","routine activity cannot evict major world history")
 var center:=Vector2i(-1,-1)
 for y in range(5,80):
  for x in range(5,80):
   var p:=Vector2i(x,y)
   if w.walkable(p) and w.Entities.Buildings.safe_cell(w,p+Vector2i.RIGHT,"ECO_BUILD_TENT") and w.Entities.Buildings.safe_cell(w,p+Vector2i.LEFT,"ECO_BUILD_BENCH") and w.Entities.Buildings.safe_cell(w,p+Vector2i.UP,"ECO_BUILD_CHEST"):
    center=p;break
  if center.x>=0:break
 if not ck(center.x>=0,"actual legal camp site"):done();return
 bag=w.Trainer.bag(w,owner)
 for item in ["ECO_BUILD_TENT","ECO_BUILD_BENCH","ECO_BUILD_CHEST"]:bag.add(item)
 w.trainers[owner].bag=bag.snapshot();needs.energy=100.0
 ck(w.Entities.Buildings.place(w,needs,"ECO_BUILD_TENT",center+Vector2i.RIGHT,center),"native tent placement")
 ck(Legacy.camp(w,center).level==1,"temporary camp derived from real tent")
 ck(w.Entities.Buildings.place(w,needs,"ECO_BUILD_BENCH",center+Vector2i.LEFT,center),"native workbench placement")
 ck(w.Entities.Buildings.place(w,needs,"ECO_BUILD_CHEST",center+Vector2i.UP,center),"native chest placement")
 ck(Legacy.camp(w,center).level==2,"actual facilities turn camp into living base")
 ck(Legacy.nearby_history(w,center).any(func(e):return e.kind=="player_built"),"building provenance visible on site")
 ck(Legacy.camp(w,center).builders.get(owner,0)==3,"actual builder provenance")
 var restored=Session.restore_native(region,w.snapshot())
 if ck(restored!=null,"native snapshot reload"):
  ck(restored.resources[r.id].stock==0 and restored.Trainer.bag(restored,owner).quantity(rare)==1,"reloaded extraction conserved")
  ck(Legacy.camp(restored,center).builders.get(owner,0)==3,"reloaded building provenance")
 if not exposed.is_empty():
  var npc_at:=Vector2i(-1,-1)
  for d in w.DIRS:
   var q:Vector2i=w.pos(exposed.cell)+d
   if w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.pos(a.cell)==q):npc_at=q;break
  if ck(npc_at.x>=0 and Survival.safe_work(w,exposed),"NPC safe mining site"):
   var uid:String=w.spawn("HUMAN",npc_at,"MALE",false,[],true)
   if ck(uid!="","real competing human NPC"):
    var npc:Dictionary=w.animals[uid];var who:String=w.HumanNPC.owner(npc);var prize:=Legacy.inclusion(w,exposed)
    for i in range(20):
     if exposed.stock<=0:break
     npc.energy=100.0
     if not w.HumanNPC.prospect(w,npc):break
    ck(exposed.stock==0 and w.Trainer.bag(w,who).quantity(prize)==1,"NPC prospecting consumes actual deposit and owns prize")
    ck(not Survival.gather(w,needs,exposed,npc_at,false).ok,"player cannot take NPC exhausted treasure")
 var alt:=Vector2i(-1,-1)
 for y in range(20,100):
  for x in range(20,100):
   var q:=Vector2i(x,y)
   if w.distance(center,q)<25 or w.walkable(q)==false:continue
   if w.Entities.Buildings.safe_cell(w,q+Vector2i.RIGHT,"ECO_BUILD_MAT") and w.Entities.Buildings.safe_cell(w,q+Vector2i.LEFT,"ECO_BUILD_BENCH") and w.Entities.Buildings.safe_cell(w,q+Vector2i.UP,"ECO_BUILD_CABINET") and w.Entities.Buildings.safe_cell(w,q+Vector2i.DOWN,"ECO_BUILD_LOOM"):
    alt=q;break
  if alt.x>=0:break
 if ck(alt.x>=0,"alternate actual camp site"):
  var inventory=w.Trainer.bag(w,owner)
  var items:Array=["ECO_BUILD_MAT","ECO_BUILD_BENCH","ECO_BUILD_CABINET","ECO_BUILD_LOOM"]
  for item in items:inventory.add(item)
  w.trainers[owner].bag=inventory.snapshot();needs.energy=100.0
  var dirs:Array=[Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]
  for i in range(items.size()):
   ck(w.Entities.Buildings.place(w,needs,items[i],alt+dirs[i],alt),"alternate physical facility "+items[i])
  ck(Legacy.camp(w,alt).level==3,"different sleep storage and production facilities compose into same tier")
  var box:Dictionary=w.Entities.Buildings.nearby(w,alt,"ECO_BUILD_CABINET")
  box.building.storage_policy={"deposit":false,"any_item":true,"receipt":""}
  box.building.storage={"NUGGET":1}
  ck(w.Entities.Buildings.valid(w,box,w.minute),"generic storage policy validates without ancient builder")
  ck(w.Entities.Buildings.transfer(w,box,alt,"NUGGET",1,false),"generic one-way container uses normal inventory transfer")
  ck(not w.Entities.Buildings.transfer(w,box,alt,"NUGGET",1,true),"generic one-way container refuses manual deposit")
  var original:Dictionary=w.Entities.Buildings.nearby(w,center,"ECO_BUILD_CHEST")
  original.building.storage={"ECO_WOOD":1}
  ck(not w.Entities.Buildings.storage_move(w,original,box,"ECO_WOOD") and original.building.storage.ECO_WOOD==1,"automated deposit respects same policy")
 done()
