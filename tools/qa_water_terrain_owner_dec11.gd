extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_terrain.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const R=preload("res://runtime/ecology/ecology_region_surface.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func reference_pattern(w,mask:Dictionary,p:Vector2i)->int:
 var n:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i.UP)))
 var s:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i.DOWN)))
 var e:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i.RIGHT)))
 var v:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i.LEFT)))
 var nw:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i(-1,-1))))
 var ne:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i(1,-1))))
 var sw:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i(-1,1))))
 var se:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i(1,1))))
 match int(n)+int(s)*2+int(e)*4+int(v)*8:
  15:return int(not nw)+2*int(not ne)+4*int(not se)+8*int(not sw)
  7:return 16+int(not ne)+2*int(not se)
  14:return 20+int(not se)+2*int(not sw)
  11:return 24+int(not sw)+2*int(not nw)
  13:return 28+int(not nw)+2*int(not ne)
  3:return 32
  12:return 33
  6:return 34+int(not se)
  10:return 36+int(not sw)
  9:return 38+int(not nw)
  5:return 40+int(not ne)
  2:return 42
  4:return 43
  1:return 44
  8:return 45
  _:return 46
func ref(w,p:Vector2i,live:bool)->Array:
 var depth:int=w.Entities.water_depth(w,p)
 var alt:=4 if live and w.Entities.frozen_at(w,p) else 5 if live and w.Entities.Basins.medium(w,p)=="fresh" and not w.Entities.potable_at(w,p) else depth
 if alt==depth and w.totals.get("world_geography_v3",false) and w.Entities.Basins.medium(w,p)=="marine":alt=20+clampi(ceili(float(w.Entities.water_column(w,p))/16.0),1,8)
 return [0,reference_pattern(w,w.water_cells,p)+2,alt,depth]
func run():
 var pattern_samples:=0;var pattern_bad:=0;var old_us:=0;var new_us:=0
 var samples:=0;var bad:=0;var falls:=0;var preview_bad:=0;var preview_samples:=0
 for id in ["7,5","4,3","3,2","3,3"]:
  var w:=S.create_at_epoch(id,720*96) if id!=S.Atlas.ANCHOR else S.model(id)
  if id==S.Atlas.ANCHOR:w.setup();w.minute=720
  if w==null or not w.initialized:quit(2);return
  w.set_meta("presentation_continuous",true)
  # All 256 neighbourhood bitsets and four discrete turns plus orbit.
  var center:=Vector2i(10,10)
  for turn in range(5):
   w.set_meta("presentation_continuous",turn==4);w.set_meta("presentation_turn",turn%4)
   for bits in range(256):
    var mask:Dictionary={};var offsets:=[Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(1,1)]
    for j in range(8):
     if bits&(1<<j):mask[w.key(center+offsets[j])]=true
    var stamp:=Time.get_ticks_usec();var expected:=reference_pattern(w,mask,center);old_us+=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec();var actual:=T.mask_pattern(w,mask,center);new_us+=Time.get_ticks_usec()-stamp
    pattern_samples+=1;pattern_bad+=int(expected!=actual)
  w.set_meta("presentation_continuous",true);w.set_meta("presentation_turn",0)
  var before:Dictionary=w.snapshot()
  for value in w.water_cells.values():
   var p:Vector2i=w.pos(value)
   for live in [true,false]:
    if T.water_spec(w,p,live)!=ref(w,p,live) or T.ground_spec(w,p,true,true,live)!=ref(w,p,live):bad+=1
    samples+=1
   var d:=T.fall_direction(w,p);var old:=Vector2i.ZERO
   if H.height(w,p)>H.MAX_WALK_RISE and w.Entities.liquid_at(w,p):
    var q:=H.down(w,p)
    if q!=Vector2i.ZERO and w.inside(p+q) and H.height(w,p)-H.height(w,p+q)>H.MAX_WALK_RISE:old=q
   if d!=old:bad+=1
   falls+=int(d!=Vector2i.ZERO)
  var area:=Rect2i(Vector2i.ZERO,Vector2i(w.map_width,w.map_height)).intersection(Rect2i(0,0,64,64))
  var payload:=R.capture(w,R.rect_data(area))
  var bytes:=Marshalls.base64_to_raw(payload.specs).decompress_dynamic(area.get_area()*5,FileAccess.COMPRESSION_GZIP)
  for y in range(area.size.y):
   for x in range(area.size.x):
    var p:=Vector2i(x,y);var at:=(y*area.size.x+x)*5
    if w.water_cells.has(w.key(p)):
     var spec:=ref(w,p,true)
     for i in range(4):
      if bytes[at+i]!=spec[i]:preview_bad+=1
     var d:=T.fall_direction(w,p)
     if bytes[at+4]!=(0 if d==Vector2i.ZERO else R.MeshView.DIRS.find(d)+1):preview_bad+=1
     preview_samples+=1
  ck(before==w.snapshot(),"capture and material query leave "+id+" unchanged")
 ck(pattern_samples==5120 and pattern_bad==0,"all stencil bitsets and orientations exact")
 print("WATER_STENCIL_PROOF ",JSON.stringify({"samples":pattern_samples,"bad":pattern_bad,"old_us":old_us,"new_us":new_us}))
 ck(samples>0 and bad==0 and falls>0,"all real water and cliff direction samples match original rule")
 ck(preview_samples>0 and preview_bad==0,"neighbor preview uses identical live water specification")
 print("WATER_OWNER_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"samples":samples,"bad":bad,"falls":falls,"preview_samples":preview_samples,"preview_bad":preview_bad}))
 quit(0 if failures.is_empty() else 1)

