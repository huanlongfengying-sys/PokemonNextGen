extends "res://tools/qa_fieldwork_six_native_dec12.gd"
const Region=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run():
 var w:=S.create_at_epoch("0,6",0)
 if not ck(w!=null,"native region"):done();return
 var c:Dictionary={}
 var target:=Vector2i(-1,-1)
 var blocked:=Vector2i(-1,-1)
 for cave in w.caves.values():
  if cave.kind!="mountain":continue
  var mouth:Vector2i=w.pos(cave.portals[0].inside)
  for k in cave.tiles.keys():
   var tile:Dictionary=cave.tiles[k];var p:Vector2i=w.Caves.point(k)
   if tile.room!="passage" or p.distance_to(mouth)>4.0 or cave.portals.any(func(e):return e.inside==w.xy(p)) or int(tile.get("mineral",0))>0 or w.Caves.occupied(w,cave.id,p):continue
   cave.tiles.erase(k)
   var connected:bool=w.Caves.connected_tiles(cave,mouth,1.0).size()==cave.tiles.size()
   cave.tiles[k]=tile
   if connected:target=p
   else:blocked=p
   if target.x>=0 and blocked.x>=0:break
  if target.x>=0:c=cave;break
 if c.is_empty():
  # Real cave fixture with a one-cell side alcove carved through the same
  # native geometry primitive; no synthetic event or replacement graph.
  for cave in w.caves.values():
   if cave.kind!="mountain":continue
   var mouth:Vector2i=w.pos(cave.portals[0].inside)
   for k in cave.tiles:
    var p:Vector2i=w.Caves.point(k)
    if p.distance_to(mouth)>3.0:continue
    for d in w.DIRS:
     var q:Vector2i=p+d
     if not w.Caves.bounds(cave).grow(-1).has_point(q) or cave.tiles.has(w.key(q)):continue
     target=q;c=cave;break
    if not c.is_empty():break
   if not c.is_empty():break
  if not c.is_empty():w.Caves.carve(c,target,"passage",32)
 if not ck(not c.is_empty(),"real mountain passage"):done();return
 var key:String=w.key(target)
 var tile:Dictionary=c.tiles[key];tile.stability=5
 var before:int=c.tiles.size()
 w.Caves.weather_passages(w,c,false)
 ck(c.tiles.size()==before and tile.stability==5,"ordinary day does not collapse mountain")
 var storm:=-1
 for day in range(1,120):
  if w.Climate.daily(w,day*1440).weather=="storm":storm=day*1440;break
 if not ck(storm>=0,"actual storm day"):done();return
 w.minute=storm
 w.Caves.weather_passages(w,c,w.Climate.daily(w).weather=="storm")
 ck(not c.tiles.has(key) and c.tiles.size()==before-1,"storm changes native cave geometry")
 ck(w.recent_events("cave_rockfall").any(func(e):return e.data.cave==c.id and e.data.cell==w.xy(target)),"native rockfall receipt")
 ck(w.Caves.connected_tiles(c,w.pos(c.portals[0].inside),1.0).size()==c.tiles.size(),"all remaining cave tiles connected")
 ck(S.restore_native("0,6",w.snapshot())!=null,"actual changed cave restores")
 if blocked.x>=0 and c.tiles.has(w.key(blocked)):
  c.tiles[w.key(blocked)].stability=1
  w.Caves.weather_passages(w,c,true)
  ck(c.tiles.has(w.key(blocked)),"sole connecting passage preserved")
 done()

