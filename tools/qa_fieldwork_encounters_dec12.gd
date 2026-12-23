extends SceneTree
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
var failed:Array=[]
var checks:=0
func ck(ok:bool,k:String)->bool:
 checks+=1;print("ENCOUNTER ",k," ",ok)
 if not ok:failed.append(k)
 return ok
func _initialize():call_deferred("run")
func done(g):
 print("ENCOUNTER_RESULT ",JSON.stringify({"checks":checks,"failures":failed}))
 root.remove_child(g);g.free();quit(0 if failed.is_empty() else 1)
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 g.set_process(false);g.set_physics_process(false)
 var w=g.ecology;var f=g.fieldwork;var h:Dictionary=g.native_avatar.body(g)
 var p:Vector2i=g.cell;var at:=Vector2i(-1,-1)
 for y in range(p.y-12,p.y+13):
  for x in range(p.x-12,p.x+13):
   var q:=Vector2i(x,y)
   if [q,q+Vector2i.RIGHT,q+Vector2i.RIGHT*2].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(z)==w.region_id(q)):
    at=q;break
  if at.x>=0:break
 if not ck(at.x>=0,"actual local ground"):done(g);return
 h.cell=w.xy(at);h.erase("rt_position");w.motion_grid.clear();g.native_avatar.sync_view(g);h.energy=100.0
 var uid:String=w.spawn("CATERPIE",at+Vector2i.RIGHT,"MALE",false,[],true)
 if not ck(uid!="","native wild body"):done(g);return
 var a:Dictionary=w.animals[uid]
 w.individual.update_level(a,7);a.hp=w.Vitals.maximum(a)
 ck(w.evolve(a,"METAPOD",7),"native evolution completed")
 var rows:Array=f.scan(w,at)
 var e:Dictionary={}
 for row in rows:
  if row.kind=="evolution" and row.id==uid:e=row
 if not ck(not e.is_empty(),"real evolution receipt becomes encounter"):done(g);return
 var r:Dictionary=f.perform(w,h,e)
 ck(r.ok and f.insight("scout")==1,"same executor rewards observed native evolution")
 ck(not f.perform(w,h,e).ok,"duplicate witness blocked")
 var fake:Dictionary=e.duplicate();fake.token="999999"
 ck(not f.perform(w,h,fake).ok,"forged event refused")
 w.minute+=35
 ck(not f.scan(w,at).any(func(row):return row.kind=="evolution" and row.id==uid),"expired event vanishes")
 var id:String=w.spawn("RATTATA",at+Vector2i.RIGHT*2,"FEMALE",false,[],true)
 if not ck(id!="","real reunion subject"):done(g);return
 var b:Dictionary=w.animals[id]
 w.Relations.interaction(b,w.Trainer.PLAYER,"aid",1,w.minute)
 w.minute+=5
 var reun:Dictionary={}
 for row in f.scan(w,at):
  if row.kind=="reunion" and row.id==id:reun=row
 ck(not reun.is_empty(),"lived experience creates reunion")
 if not reun.is_empty():
  var prior:int=f.insight("scout")
  ck(f.perform(w,h,reun).ok and w.Trainer.relation(b,w.Trainer.PLAYER).trust==4,"reunion uses real greeting")
  f.consume(g)
  ck(f.insight("scout")==prior+1,"no double reward from greeting receipt")
 # Actual native death, item on real body. Fixture equips one item before death.
 b.held_item="POTION";w.die(b,"fixture")
 h.cell=w.xy(w.pos(b.cell)+Vector2i.LEFT);h.erase("rt_position");w.motion_grid.clear();g.native_avatar.sync_view(g);h.energy=100.0
 var loot:Dictionary={}
 for row in f.scan(w,g.cell):
  if row.kind=="salvage" and row.id==id:loot=row
 ck(not loot.is_empty(),"real remains and held item discoverable")
 if not loot.is_empty():
  var before:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity("POTION")
  ck(f.perform(w,h,loot).ok and b.held_item=="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("POTION")==before+1,"native item conservation")
  ck(not f.perform(w,h,loot).ok,"no repeated corpse reward")
 # A/B exact selection across unchanged real view queries, not a frame-rate claim.
 var spawned:=0
 for y in range(at.y-6,at.y+7):
  for x in range(at.x-6,at.x+7):
   if spawned>=24:break
   var site:=Vector2i(x,y)
   if w.distance(site,at)<4 or not w.inside(site) or not w.walkable(site) or not w.SpatialMotion.player_clear(w,site,site):continue
   var sid:String=w.spawn(["RATTATA","CATERPIE","PIDGEY"][spawned%3],site,"MALE",false,[],true)
   if sid!="":spawned+=1
  if spawned>=24:break
 print("BENCH_POP ",spawned," / ",w.animals.size())
 var full:=0;var sparse:=0;var full_us:=0;var sparse_us:=0;var same:=true
 for i in range(24):
  var q:Vector2i=at+Vector2i(i%6-3,i/6-2)
  f.exact_scan_pruning=false;f.exact_contact_memo=false
  var t:=Time.get_ticks_usec();var aa:Array=f.scan(w,q);full_us+=Time.get_ticks_usec()-t;full+=f.scan_contacts
  f.exact_scan_pruning=true;f.exact_contact_memo=true
  t=Time.get_ticks_usec();var bb:Array=f.scan(w,q);sparse_us+=Time.get_ticks_usec()-t;sparse+=f.scan_contacts
  same=same and aa==bb
 ck(same,"24 exact A/B local encounter results")
 ck(sparse<=full,"line-of-sight checks do not increase")
 print("ENCOUNTER_PERF ",JSON.stringify({"poses":24,"full_contacts":full,"pruned_contacts":sparse,"full_us":full_us,"pruned_us":sparse_us}))
 ck(f.valid(f.state),"save schema unchanged")
 done(g)

