extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const C=O.Macro
func _initialize():call_deferred("run")
func reference(w,rect:Rect2i)->Array:
 var out:Array=[]
 for y in range(rect.position.y,rect.end.y):
  for x in range(rect.position.x,rect.end.x):
   var p:=Vector2i(x,y);var id:String=w.resource_at(p)
   if id!="" and C.Entity.solid(w.resources[id]):out.append([p,id])
 return out
func roots(w,p:Vector2i)->Array:
 var out:Array=[]
 for y in range(-2,3):
  for x in range(-2,3):
   var q:=p+Vector2i(x,y)
   if w.resources.get(w.resource_at(q),{}).get("kind","")=="tree":out.append(q)
 return out
func run():
 var w:=S.create_at_epoch("7,5",360*96)
 if w==null:quit(2);return
 var l:=C.Ledger.new(O.ledger_state(w),"7,5",w)
 var before:Dictionary=w.snapshot();var samples:=0;var bad:=0;var old_us:=0;var new_us:=0
 var rng:=RandomNumberGenerator.new();rng.seed=1211
 var queries:Array=[]
 for i in range(1000):
  var p:=Vector2i(rng.randi_range(0,w.map_width-1),rng.randi_range(0,w.map_height-1))
  queries.append(Rect2i(p-Vector2i(2,2),Vector2i(5,5)))
 for i in range(4):
  for area in queries:
   var t:=Time.get_ticks_usec();var a:=reference(l,area);old_us+=Time.get_ticks_usec()-t
   t=Time.get_ticks_usec();var b:=l.solid_candidates(area);new_us+=Time.get_ticks_usec()-t
   if a!=b or l.crown_roots(area.position+Vector2i(2,2))!=roots(l,area.position+Vector2i(2,2)):bad+=1
   samples+=1
 var same:bool=w.snapshot()==before
 var changed:=false
 for r in w.resources.values():
  if r.kind!="tree" or not r.has("environment") or r.environment.get("natural_dead",false) or not C.Entity.solid(r):continue
  var p:=w.pos(r.cell);var area:=Rect2i(p-Vector2i.ONE,Vector2i(3,3));var first:=l.solid_candidates(area)
  if not first.has([p,r.id]):continue
  var health:float=r.environment.health;r.environment.health=0.0
  if l.solid_candidates(area)!=reference(l,area) or l.solid_candidates(area).has([p,r.id]):bad+=1
  r.environment.health=health
  if l.solid_candidates(area)!=first:bad+=1
  changed=true;break
 var inserted:=false
 for y in range(3,w.map_height-3):
  for x in range(3,w.map_width-3):
   var p:=Vector2i(x,y)
   if not w.walkable(p) or w.resource_at(p)!="":continue
   var area:=Rect2i(p-Vector2i.ONE,Vector2i(3,3));var first:=l.solid_candidates(area)
   l.add_resource("qa_shared_rock","rock",p,120)
   if l.solid_candidates(area)!=reference(l,area) or not l.solid_candidates(area).has([p,"qa_shared_rock"]):bad+=1
   w.resources.erase("qa_shared_rock");l._rebuild_geometry()
   if l.solid_candidates(area)!=first:bad+=1
   inserted=true;break
  if inserted:break
 print("LEDGER_SOLID_RESULT ",JSON.stringify({"samples":samples,"bad":bad,"old_us":old_us,"new_us":new_us,"snapshot_same":same,"dynamic_health":changed,"add_remove":inserted,"borrowed":l.geometry_owner!=null}))
 quit(0 if samples==4000 and bad==0 and same and changed and inserted and l.geometry_owner!=null else 1)

