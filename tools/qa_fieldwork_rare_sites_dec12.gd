extends "res://tools/qa_fieldwork_six_native_dec12.gd"
const Flow=preload("res://runtime/ecology/ecology_surface_flow.gd")
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(10,75):
  for x in range(10,75):
   var p:=Vector2i(x,y)
   if not w.walkable(p) or w.resource_at(p)!="" or not w.walkable(p+Vector2i(5,2)) or w.resource_at(p+Vector2i(5,2))!="":continue
   if w.Caves.near_portal(w,p,8) or w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<12):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"open burrow site"):done();return
 var uid:String=w.spawn("RATTATA",at,"MALE",false,[],true)
 var hid:String=w.spawn("HUMAN",at+Vector2i.RIGHT*6,"MALE",false,[],true)
 if not ck(uid!="" and hid!="","native digger and human"):done();return
 var a:Dictionary=w.animals[uid];var h:Dictionary=w.animals[hid];var who:String=w.HumanNPC.owner(h)
 a.size_value=0.05;a.energy=100.0;a.hunger=5.0;a.thirst=5.0
 var cid:String="burrow:%04d"%w.next_cave;w.next_cave+=1
 var c:Dictionary=w.Caves.make(cid,"burrow",[w.xy(at)],uid)
 # Completed rooms are the initial fixture; only the exit is excavated
 # through six native paid five-minute work decisions.
 for p in w.Rodents.BURROW_GOALS:
  if not c.tiles.has(w.Caves.key(p)):w.Caves.carve(c,p,"passage",36)
 w.caves[cid]=c;a.burrow_home=cid
 a.cell=w.xy(at);a.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
 if not ck(w.Caves.enter(w,a,cid,0),"actual mouth entry"):done();return
 a.underground.cell=[15,2];a.underground.erase("motion")
 var energy:float=a.energy
 for i in range(6):
  w.minute+=5
  w.Rodents.build(w,a,c)
 if not ck(c.portals.size()==2 and w.recent_events("burrow_escape_opened").size()==1 and a.energy<energy,"paid native digging opens new exit"):done();return
 var e:Dictionary=w.recent_events("burrow_escape_opened").back();var p:Vector2i=w.pos(e.data.cell);var f=F.new()
 var site:=f.site_row(w,"breach",e)
 ck(not site.is_empty() and site.p==p and not w.visible_body(a),"site discoverable without exposing hidden digger")
 var lead:Dictionary={}
 for d in w.DIRS:
  var q:Vector2i=p+d
  if not w.inside(q) or not w.walkable(q):continue
  if not w.Habitat.sight_clear(w,Vector3(q.x*32,q.y*32,16),Vector3(p.x*32,p.y*32,8)):continue
  h.cell=w.xy(q);h.erase("rt_position");w.motion_grid.clear()
  lead=row(f,w,q,"breach",cid,who)
  if not lead.is_empty():break
 ck(not lead.is_empty(),"local visible entrance becomes rare encounter")
 if not lead.is_empty():
  h.energy=100.0
  ck(f.perform(w,h,lead).ok,"native fieldwork investigates real entrance")
  c.portals[1].open=false
  ck(f.site_event(w,lead).is_empty(),"closed entrance removes lead")
  c.portals[1].open=true
 # Native flood source, fill from real basin through repeated paid transfers.
 var q:Vector2i=Vector2i(-1,-1);var source:Vector2i=Vector2i.ZERO;var basin:Dictionary={}
 for r in w.Entities.Basins.rows(w):
  if r.environment.get("water_medium")=="marine" or r.stock<=0:continue
  for k in r.environment.get("basin_cells",[]):
   var pos:Vector2i=w.pos(w.water_cells[k])
   for d in w.DIRS:
    var dst:=pos+d
    if not w.inside(dst) or w.water_cells.has(w.key(dst)) or w.resource_at(dst)!="":continue
    if r.stock<30:continue
    source=pos;q=dst;basin=r;break
   if q.x>=0:break
  if q.x>=0:break
 if not ck(q.x>=0,"actual overflowing basin found"):done();return
 var start:int=basin.stock;var moved:=0
 var units:Array=Flow.prepare(basin)
 var si:int=Flow.slot(basin.environment.basin_cells,w.key(source))
 var need:=maxi(0,40-int(units[si]))
 for i in range(units.size()):
  if i==si:continue
  var n:=mini(need,int(units[i]));units[i]-=n;units[si]+=n;need-=n
  if need==0:break
 for i in range(8):moved+=Flow.spill(w,basin,source,q)
 ck(moved>=8 and start-basin.stock==moved,"conserved native spill")
 var puddle:Dictionary=w.resources.get(w.resource_at(q),{})
 ck(puddle.kind=="puddle" and puddle.stock==moved,"actual standing surface water")
 var last:Dictionary=w.recent_events("surface_spill").back()
 var flood:=f.site_row(w,"flood",last)
 ck(not flood.is_empty() and flood.p==q,"real accumulated spill generates site")
 puddle.stock=0
 ck(f.site_row(w,"flood",last).is_empty(),"drained spill no longer adventure")
 done()

