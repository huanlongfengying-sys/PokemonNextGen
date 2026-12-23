extends SceneTree
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Legacy=preload("res://runtime/ecology/ecology_world_legacy.gd")
const D=preload("res://runtime/ecology/ecology_human_diplomacy.gd")
var failed:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
 checks+=1;print("RELIC_DIPLOMACY ",ok," ",label)
 if not ok:failed.append(label)
 return ok
func done():
 print("RELIC_DIPLOMACY_RESULT ",JSON.stringify({"checks":checks,"failures":failed}))
 quit(0 if failed.is_empty() else 1)
func run():
 var w=Session.create_at_epoch("0,0",0)
 if not ck(w!=null,"native region"):done();return
 ck(w.totals.get(Legacy.CACHE_KEY,false),"one-time generation marker")
 var cache:Dictionary={}
 for r in w.resources.values():
  if r.get("building",{}).get("builder")==Legacy.CACHE_BUILDER:cache=r;break
 if cache.is_empty():
  # Force generation only in this isolated fixture; production probability unchanged.
  w.totals.erase(Legacy.CACHE_KEY)
  var id:=Legacy.install_relic(w,true);cache=w.resources.get(id,{})
 if not ck(not cache.is_empty(),"finite physical cache placed on real land"):done();return
 var id:String=cache.id;var prize:String=cache.building.storage.keys()[0]
 ck(prize in Legacy.RELICS and w.individual.catalog.has_record("items",prize),"original item catalog")
 ck(Legacy.install_relic(w,true)=="" and cache.building.storage[prize]==1,"no respawn")
 var at:=Vector2i(-1,-1)
 for d in w.DIRS:
  var p:Vector2i=w.pos(cache.cell)+d
  if w.walkable(p):at=p;break
 if not ck(at.x>=0,"physical cache access"):done();return
 ck(Legacy.relic_clue(w,at).get("id")==id,"local visible treasure clue")
 ck(w.Entities.Buildings.valid(w,cache,w.minute),"native building validator")
 w.Trainer.register(w,w.Trainer.PLAYER,0)
 ck(w.Entities.Buildings.transfer(w,cache,at,prize,1,false),"original storage transaction")
 ck(cache.building.storage.is_empty() and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(prize)==1,"physical inventory conserved")
 ck(not w.Entities.Buildings.transfer(w,cache,at,prize,1,false),"no repeat extraction")
 ck(not w.Entities.Buildings.transfer(w,cache,at,prize,1,true),"relic chest cannot farm history by redeposit")
 ck(Legacy.nearby_history(w,at).any(func(r):return r.kind=="relic_recovered"),"actual discovery becomes historical evidence")
 var bulletin:Array=Legacy.incident_rows(w.totals,w.minute,Vector2i(w.map_width,w.map_height))
 ck(bulletin.any(func(r):return r.kind=="relic_recovered" and w.pos(r.cell)==w.pos(cache.cell) and r.item==prize and not r.has("uid")),"actual paid relic discovery is historical evidence, not live tracking")
 var restored=Session.restore_native("0,0",w.snapshot())
 ck(restored!=null and restored.resources[id].building.storage.is_empty(),"native save reload retains spent cache")
 var legal:=[]
 for y in range(6,70):
  for x in range(6,70):
   var p:=Vector2i(x,y)
   if [p,p+Vector2i.RIGHT,p+Vector2i.RIGHT*2,p+Vector2i.RIGHT*3].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<=2)):
    legal=[p,p+Vector2i.RIGHT,p+Vector2i.RIGHT*2,p+Vector2i.RIGHT*3];break
  if not legal.is_empty():break
 if not ck(legal.size()==4,"actual diplomatic meeting site"):done();return
 var actors:Array=[]
 for p in legal:
  var uid:String=w.spawn("HUMAN",p,"MALE",false,[],true)
  if not ck(uid!="","canonical human body"):done();return
  var actor:Dictionary=w.animals[uid]
  actor.stage_age=2880;actor.age=2880;actor.energy=100.0;actor.stress=0.0;actor.social=0.0
  actor.hunger=0.0;actor.thirst=0.0;actor.sleep_pressure=0.0
  actors.append(actor)
 var a:Dictionary=actors[0];var b:Dictionary=actors[1];var c:Dictionary=actors[2];var d:Dictionary=actors[3]
 w.set_meta("direct_control_uid",a.uid)
 ck(D.available(w,a,b),"real physical meeting")
 ck(D.organize(w,a,b)=="","strangers cannot instantly found faction")
 ck(not D.parley(w,a.duplicate(true),b),"forged noncanonical actor denied")
 for i in range(6):
  w.minute=60*i
  a.energy=100.0;b.energy=100.0
  ck(D.parley(w,a,b),"paid mutual negotiation "+str(i))
  ck(not D.parley(w,a,b),"same-hour repeat blocked")
 ck(D.negotiated(a,b,w.minute),"earned mutual willingness")
 var group:=D.organize(w,a,b)
 if ck(group!="","canonical tribe created by negotiation"):
  ck(w.tribes[group].members.size()==2 and w.Tribes.group_of(w,a.uid)==group,"one canonical membership")
  ck(D.organize(w,a,c)=="","unfamiliar third party cannot be recruited")
  ck(D.organize(w,a,b)=="","no duplicate membership")
  for i in range(6):
   w.minute+=60;c.energy=100.0;d.energy=100.0
   ck(D.parley(w,c,d),"rival group negotiation "+str(i))
  var rival:=D.organize(w,c,d)
  if ck(rival!="" and rival!=group,"second independent group"):
   # Set already-elected leaders to exercise the diplomacy predicate
   # independently of the existing election scheduling.
   var g:Dictionary=w.tribes[group];var h:Dictionary=w.tribes[rival]
   g.leader=a.uid;g.leader_since=w.minute;h.leader=c.uid;h.leader_since=w.minute
   ck(not D.truce(w,g,h),"unfamiliar leaders have no truce")
   for i in range(12):
    w.minute+=60;a.energy=100.0;c.energy=100.0
    ck(D.parley(w,a,c),"cross-group negotiation "+str(i))
   ck(D.truce(w,g,h),"mutual leader trust establishes territorial truce")
   ck(not w.Tribes.Strategy.encounter(w,a,c),"strategic hostility respects truce")
   ck(D.organize(w,a,c)=="","truce does not merge sovereign groups")
   ck(D.depart(w,a) and w.Tribes.group_of(w,a.uid)=="" and w.Tribes.group_of(w,b.uid)==group,"leave uses canonical registry")
   ck(not D.truce(w,g,h),"leader departure ends personal truce")
   ck(D.organize(w,a,c)==rival and w.Tribes.group_of(w,a.uid)==rival,"join existing group using canonical registry")
 ck(Legacy.valid(w.totals,w.minute),"history valid after diplomacy")
 done()
