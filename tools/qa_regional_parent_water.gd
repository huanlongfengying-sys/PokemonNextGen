extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures.append(label)
 print("PARENT_WATER ","PASS " if ok else "FAIL ",label)
func balance(w:S.W)->bool:
 return w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells)
func counts(w:S.W)->Dictionary:
 var out:Dictionary={}
 for r in w.Entities.Basins.rows(w):out[r.id]=r.stock
 return out
func only_debit(w:S.W,before:Dictionary,id:String,n:int)->bool:
 return w.Entities.Basins.rows(w).all(func(r):return r.stock==int(before[r.id])-(n if r.id==id else 0))
func place(w:S.W,a:Dictionary,p:Vector2i)->void:
 # Explicit isolated initial/return contact fixture. No stock, receipt or
 # feeding completion is manufactured. Native methods must still validate.
 w.detach(a)
 for k in ["rt_position","rt_space","rt_walk","rt_air","space_destination"]:a.erase(k)
 a.cell=w.xy(p);a.space_airborne=false;a.flight_level=0
 w.motion_grid.clear()
func bank_fixture(w:S.W,a:Dictionary)->Dictionary:
 for r in w.Entities.Basins.rows(w):
  if r.stock<5:continue
  for q in w.resource_cells(a,r,false):
   var site:Dictionary=w.Motor.Contact.water_site(w,a,q,w.water_cells)
   if site.get("water_id","")!=r.id or not w.SpatialMotion.landing_clear(w,a,q):continue
   return {"id":r.id,"goal":q,"site":site}
 return {}
func contact(w:S.W,a:Dictionary,target:Dictionary)->void:
 place(w,a,target.goal);a.rt_position=w.Motor.pack(target.site.stand)
 a.direction=target.site.direction
func spawn_near(w:S.W,species:String,p:Vector2i,gender:String,parents:Array=[])->Dictionary:
 var uid:=w.spawn(species,p,gender,false,parents,true)
 return w.animals.get(uid,{})
func enter_fixture(w:S.W,a:Dictionary,c:Dictionary)->bool:
 place(w,a,w.pos(c.portals[0].surface))
 var ok:=w.Caves.enter(w,a,c.id,0)
 if not ok:print("ENTRY_DIAG ",a.uid," ready=",w.Caves.surface_ready(w,a)," exits=",w.Caves.outgoing_waits(w,c,a.uid)," open=",c.portals[0].open," width=",w.Caves.required_width(a)," portal=",c.portals[0].width," fits=",w.Caves.fits(c,w.Caves.pos(c.portals[0].inside),w.Caves.required_width(a))," occupied=",w.Caves.occupied(w,c.id,w.Caves.pos(c.portals[0].inside),a.uid)," pos=",w.Motor.point(a))
 return ok
func cave_route(w:S.W,a:Dictionary,p:Vector2i)->bool:
 for i in range(100):
  if w.Caves.pos(a.underground.cell)==p and not a.underground.has("motion"):return true
  w.Caves.request_move(w,a,p)
  for j in range(120):w.Caves.advance(w,a)
 return false
func run()->void:
 var w:=S.create_at_epoch("4,3",0)
 if w==null:ck(false,"regional model");quit(1);return
 var c:Dictionary={}
 for row in w.caves.values():
  if row.kind=="burrow":c=row;break
 ck(not c.is_empty(),"native burrow exists")
 if c.is_empty():quit(1);return
 var p:=w.pos(c.portals[0].surface)
 var mother:=spawn_near(w,"RATTATA",p,"FEMALE")
 var father:=spawn_near(w,"RATTATA",p,"MALE")
 if mother.is_empty() or father.is_empty():ck(false,"native parents");quit(1);return
 # Controlled legal small-body fixture for the existing narrow burrow.
 mother.size_value=0.001
 father.size_value=0.001
 ck(w.Profiles.Size.valid(mother) and w.Caves.required_width(mother)<=c.portals[0].width,"compatible parent body without widening cave")
 var child:=spawn_near(w,"RATTATA",p,"FEMALE",[mother.uid,father.uid])
 ck(not child.is_empty() and enter_fixture(w,child,c),"native child enters nursery")
 if not child.has("underground"):quit(1);return
 var nursery:=Vector2i(-1,-1)
 for k in c.tiles:
  if c.tiles[k].room=="nursery":nursery=w.Caves.point(k);break
 ck(nursery.x>=0 and cave_route(w,child,nursery),"child actual cave route")
 child.rodent_nursery=c.id;child.stage_age=0;child.thirst=60
 ck(w.Rodents.dependent(child),"dependent native child")
 var target:=bank_fixture(w,mother)
 ck(not target.is_empty(),"real local shore contact")
 if target.is_empty():quit(1);return
 contact(w,mother,target)
 var before:=counts(w)
 var wrong:Dictionary={}
 for r in w.Entities.Basins.rows(w):
  if r.id!=target.id:wrong={"id":r.id,"goal":target.goal};break
 ck(not wrong.is_empty() and not w.Caves.collect_supply(w,mother,wrong,child.uid) and counts(w)==before,"wrong basin rejected without debit")
 ck(w.Caves.collect_supply(w,mother,target,child.uid) and mother.get("cave_food",{}).get("kind")=="water","actual cave parent collects water")
 ck(only_debit(w,before,target.id,3) and balance(w),"exact local debit, carried water conserved")
 ck(not w.Caves.needs_exit(w,child),"dependent child does not block water carrier")
 child.thirst=80
 ck(w.Caves.needs_exit(w,child) and w.Caves.outgoing_waits(w,c,mother.uid),"severe independent need retains exit priority")
 child.thirst=60
 ck(not w.Rodents.deliver(w,mother,child,c),"outside carrier cannot feed through cave wall")
 ck(enter_fixture(w,mother,c),"carrier enters native cave")
 if not mother.has("underground"):quit(1);return
 var prior:float=child.thirst
 for i in range(100):
  if not mother.has("cave_food"):break
  w.Rodents.deliver(w,mother,child,c)
  for j in range(120):w.Caves.advance(w,mother)
 ck(not mother.has("cave_food") and child.thirst<prior and child.get("rodent_feeds",0)==1 and balance(w),"actual underground feeding and conservation")
 ck(not w.Rodents.deliver(w,mother,child,c),"cannot reuse consumed supply")
 # Bird fixture has native parent and child, real branch assignment.
 var bird:=spawn_near(w,"PIDGEY",p,"MALE")
 var hen:=spawn_near(w,"PIDGEY",p,"FEMALE")
 var chick:=spawn_near(w,"PIDGEY",p,"MALE",[bird.uid,hen.uid]) if not bird.is_empty() and not hen.is_empty() else {}
 ck(not chick.is_empty(),"native bird family fixture")
 if chick.is_empty():quit(1);return
 # Native attachment at a real tree, starting pose only, no created resource.
 var nest:Dictionary={}
 for r in w.resources.values():
  if r.kind!="tree" or not r.occupants.is_empty():continue
  for q in w.available_cells(r,false):
   if not w.SpatialMotion.landing_clear(w,chick,q):continue
   place(w,chick,q)
   var prior_space:=w.continuous_space_enabled
   w.continuous_space_enabled=false
   var attached:=w.attach(chick,r.id)
   w.continuous_space_enabled=prior_space
   if attached:nest=r;break
  if not nest.is_empty():break
 ck(not nest.is_empty(),"native branch attachment")
 if nest.is_empty():quit(1);return
 chick.bird_home=nest.id;chick.stage_age=0;chick.thirst=60
 bird.hunger=0;bird.thirst=0;bird.energy=90
 target=bank_fixture(w,bird)
 ck(not target.is_empty(),"bird actual shore site")
 if target.is_empty():quit(1);return
 contact(w,bird,target)
 # Use the native chooser, not a forced receipt or prefilled carried pack.
 var chosen:=w.nearest(bird,"water")
 if not chosen.is_empty():
  var site:Dictionary=w.Motor.Contact.water_site(w,bird,chosen.goal,w.water_cells)
  if not site.is_empty():contact(w,bird,{"goal":chosen.goal,"site":site,"id":chosen.id})
 before=counts(w)
 var received:=w.Birds.feed_child(w,bird,chick)
 var pack:Dictionary=bird.get("bird_carry",{})
 ck(received and pack.get("kind")=="water","actual bird collection")
 ck(not pack.is_empty() and only_debit(w,before,pack.get("resource",""),int(pack.get("amount",0))) and balance(w),"bird water local debit and carried conservation")
 if pack.is_empty():quit(1);return
 # Isolated return pose at real nest, native attachment and actual feeding.
 for q in w.available_cells(nest,false):
  if not w.SpatialMotion.landing_clear(w,bird,q):continue
  place(w,bird,q)
  var prior_space:=w.continuous_space_enabled
  w.continuous_space_enabled=false
  var attached:=w.attach(bird,nest.id)
  w.continuous_space_enabled=prior_space
  if attached:break
 prior=chick.thirst
 ck(bird.attached==nest.id and w.Birds.feed_child(w,bird,chick) and not bird.has("bird_carry") and chick.thirst<prior and balance(w),"native bird feeding, water conserved")
 print("PARENT_WATER_RESULT ",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)
