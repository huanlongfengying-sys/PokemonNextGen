extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_kanto_floors.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
const O=preload("res://runtime/ecology/ecology_building_orbit.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,name_:String)->bool:
 checks+=1
 if not ok:failures.append(name_)
 print("PASS " if ok else "FAIL ",name_)
 return ok
func done():
 print("TOWERS_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func run():
 var regions={"0,0":"indigo","0,8":"oak_lab","0,9":"cinnabar_lab","3,5":"department_store","5,7":"ss_anne","6,4":"silph","7,2":"power_plant","8,0":"bill_lab","8,3":"pokemon_tower"}
 for id in regions:
  var w=S.create(id,720,0)
  if not ck(w!=null,"native landmark region "+id):continue
  var mark:String=regions[id]
  var tower:Dictionary=w.totals.get(F.KEY,{}).get(mark,{})
  if F.COUNTS[mark]==1:
   ck(tower.is_empty(),"single-storey demand "+mark)
   ck(S.restore_native(id,w.snapshot())!=null,"native reload "+mark)
   w=null;await process_frame;continue
  if not ck(not tower.is_empty() and tower.count==F.COUNTS[mark] and tower.ids.size()==tower.count-1,"all floor instances "+mark):continue
  ck(B.type_of(B.layer_at(w,w.pos(tower.anchor),2))==F.STAIR and w.walkable(w.pos(tower.anchor)),"ground staircase "+mark)
  for cid in tower.ids:
   var c:Dictionary=w.caves[cid]
   ck(F.valid_floor(w,c,w.caves,w.totals) and not w.Caves.path(c,w.pos(c.interior.down),w.pos(c.interior.up),20.0).is_empty(),"connected "+F.name_of(c))
   ck(c.interior.decor.values().all(func(art):return B.texture(art)!=null) and B.texture(c.interior.floor_art)!=null,"native art "+cid)
  var r:=Rect2i(tower.rect[0],tower.rect[1],tower.rect[2],tower.rect[3])
  var roof:Dictionary=B.layer_at(w,r.get_center(),0)
  var faces:Array=O.geometry(w,roof,B.texture(B.art(roof,w.minute)))
  ck(faces.any(func(face):return face.points.any(func(p):return p.z>=48.0*int(tower.count))),"exterior height "+mark)
  var snap:Dictionary=w.snapshot()
  var restored=S.restore_native(id,snap)
  ck(restored!=null,"native reload "+mark)
  if mark=="silph":
   var old:Dictionary=snap.duplicate(true)
   var rec:Dictionary=old.totals[F.KEY][mark]
   var first:Dictionary=old.caves[rec.ids[0]]
   var ids:Array=[]
   for i in range(10):ids.append(F.id_for(i))
   rec.ids=ids;rec.count=11
   for i in range(10):
    old.caves[ids[i]]=F.make(w,mark,first.interior.name,i+2,11,w.pos(rec.anchor),Vector2i(19,15),ids[i],ids[i-1] if i>0 else "",ids[i+1] if i<9 else "")
   ck(S.restore_native(id,old)!=null,"historical eleven-storey snapshot compatibility")
  w=null;restored=null;snap.clear()
  await process_frame
 done()
