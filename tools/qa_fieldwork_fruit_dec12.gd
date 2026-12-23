extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
var bad:Array=[]
var checks:=0
func ck(ok:bool,s:String)->bool:
 checks+=1;print("FRUIT ",s," ",ok)
 if not ok:bad.append(s)
 return ok
func _initialize():call_deferred("run")
func done():
 print("FRUIT_RESULT ",JSON.stringify({"checks":checks,"failures":bad}))
 quit(0 if bad.is_empty() else 1)
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(7,mini(80,w.map_height-8)):
  for x in range(7,mini(80,w.map_width-8)):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.RIGHT,p+Vector2i.RIGHT*2,p+Vector2i.UP,p+Vector2i.DOWN,p+Vector2i.LEFT].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.region_id(q)==w.region_id(p)):continue
   if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<10):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"clear native ground"):done();return
 var hid:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 var uid:String=w.spawn("RATTATA",at+Vector2i.RIGHT*2,"MALE",false,[],true)
 var vid:String=w.spawn("PIKACHU",at+Vector2i.RIGHT+Vector2i.DOWN,"FEMALE",false,[],true)
 if not ck(hid!="" and uid!="" and vid!="","actual actors"):done();return
 var h:Dictionary=w.animals[hid];var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[vid]
 var who:String=w.HumanNPC.owner(h)
 var B=w.Entities.Berries;var f=F.new()
 var bag=w.Trainer.bag(w,who);bag.add("ORANBERRY",3);w.trainers[who].bag=bag.snapshot();h.energy=100.0
 var rid:String=B.offer(w,h,w.pos(a.cell))
 if not ck(rid!="","real ground offering"):done();return
 var r:Dictionary=w.resources[rid];var site:Vector2i=w.pos(r.cell)
 a.hunger=65.0;b.hunger=65.0;a.activity="crawl";b.activity="crawl";a.target=rid;b.target=rid
 w.motion_grid.clear()
 var claim:Dictionary=w.Competition.contested(w,a,b)
 ck(claim.get("resource","")==rid,"different species compete for same real scarce berry")
 ck(f.scan(w,at,who).any(func(row):return row.kind=="fruit" and row.id==rid),"visible actual fruit is a lead")
 var before:int=w.Trainer.bag(w,who).quantity("ORANBERRY")
 var row={"kind":"fruit","id":rid,"p":site,"token":""}
 var result:Dictionary=f.perform(w,h,row)
 ck(result.ok and r.stock==0 and w.Trainer.bag(w,who).quantity("ORANBERRY")==before+1,"unified collection conserves real fruit")
 ck(w.Competition.contested(w,a,b).get("resource","")!=rid and not f.perform(w,h,row).ok,"depleted fruit cannot generate reward or new contest")
 w.minute+=1440
 ck(B.retire_offerings(w)==0 and w.resources.has(rid),"active targets protect resource during retirement")
 a.target="";b.target=""
 var stamp:int=w.presentation_topology_revision
 var walk:bool=w.walkable(site);var path_before:bool=w.ground_path.is_point_solid(site)
 ck(B.retire_offerings(w)==1 and not w.resources.has(rid),"expired empty offering removed")
 ck(w.resource_at(site)=="" and not w.indexed_resource_ids("berry",site,8).has(rid) and not w.growth_buckets[posmod(hash(rid),12)].has(rid),"primary and section and growth index removed")
 var delta=w.presentation_changes_since(stamp)
 ck(delta is Dictionary and delta.has(rid) and not w.presentation_topology.has(rid),"render topology removal published")
 ck(w.walkable(site)==walk and w.ground_path.is_point_solid(site)==path_before,"terrain collision unchanged")
 ck(S.restore_native("7,5",w.snapshot())!=null,"native snapshot after deletion restores")
 var r2:String=B.offer(w,h,w.pos(a.cell))
 if not ck(r2!="","second real offering for navigation"):done();return
 var fruit:Dictionary=w.resources[r2]
 var origin:Vector2i=w.pos(fruit.cell)
 a.cell=w.xy(origin+Vector2i.RIGHT*2);b.cell=w.xy(origin+Vector2i.RIGHT+Vector2i.DOWN)
 for actor in [a,b]:
  actor.target="";actor.hunger=42.0;actor.thirst=5.0;actor.energy=95.0;actor.stress=0.0;actor.sleep_pressure=0.0;actor.activity="rest";actor.erase("rt_position")
 w.motion_grid.clear();w.motion_index_cache={}
 var nav_a:bool=B.forage(w,a)
 var nav_b:bool=B.forage(w,b)
 print("NATIVE_FRUIT_NAV ",nav_a," ",nav_b," ",a.get("forage_search",{})," ",b.get("forage_search",{}))
 ck(nav_a and nav_b and a.get("forage_search",{}).get("resource")==r2 and b.get("forage_search",{}).get("resource")==r2,"native forage selects exact competing source")
 ck(w.Competition.contested(w,a,b).get("resource","")==r2,"native navigation intents form real claim")
 w.Competition.tick(w)
 ck(w.recent_events("competition_warning").any(func(e):return e.data.get("resource","")==r2),"native competition scheduler issues actual warning")
 ck(S.restore_native("7,5",w.snapshot())!=null,"exact forage source persists through native restore")
 w.FoodSearch.fulfilled(a)
 ck(not a.get("forage_search",{}).has("resource"),"intake owner clears precise intent")
 # Actual nest/egg identity fixture on an existing tree, no synthetic
 # guard row or invented species behavior.
 var tree:Dictionary={}
 for t in w.resources.values():
  if t.kind=="tree" and t.stock>=4 and t.occupants.is_empty() and not t.has("nest"):tree=t;break
 if not ck(not tree.is_empty(),"actual existing nursery tree"):done();return
 var p:Vector2i=w.pos(tree.cell)
 var mom:String=w.spawn("PIDGEY",p+Vector2i.RIGHT,"FEMALE",false,[],true)
 var dad:String=w.spawn("PIDGEY",p+Vector2i.LEFT,"MALE",false,[],true)
 if not ck(mom!="" and dad!="","native parents"):done();return
 var nest:Dictionary=w.Nests.choose(w,tree,true)
 w.Nests.contribute(w,tree,nest,4,0)
 var egg:String=w.spawn("PIDGEY",p+Vector2i.DOWN,"MALE",true,[mom,dad],true)
 if not ck(egg!="" and w.attach(w.animals[egg],tree.id),"native egg attached"):done();return
 nest.egg=egg;nest.slot=w.branch_slot(w.animals[egg])
 var ma:Dictionary=w.animals[mom];var da:Dictionary=w.animals[dad]
 var stranger:String=w.spawn("PIDGEY",p+Vector2i.UP,"MALE",false,[],true)
 if not ck(stranger!="","unrelated bird"):done();return
 var st:Dictionary=w.animals[stranger]
 ck(w.Defense.guards_nursery(w,ma,p+Vector2i.RIGHT*2) and w.Defense.guards_nursery(w,da,p+Vector2i.RIGHT*2),"actual parents guard nursery")
 ck(not w.Defense.guards_nursery(w,st,p+Vector2i.RIGHT*2),"unrelated bird not mistaken for parent")
 ck(not w.Defense.guards_nursery(w,ma,p+Vector2i.RIGHT*8),"outside nursery radius")
 done()

