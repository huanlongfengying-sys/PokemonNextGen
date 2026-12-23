extends "res://tools/qa_fieldwork_six_native_dec12.gd"
func run():
 var w:=S.create_at_epoch("0,6",0)
 if not ck(w!=null,"native water-connected region"):done();return
 var cave:Dictionary={}
 for c in w.caves.values():
  w.Caves.seep(w,c);w.Caves.river_flow(w,c)
  if c.has("river") and c.river.stock>0:cave=c;break
 if not ck(not cave.is_empty(),"native underground river"):done();return
 w.Caves.RiverLife.links(w,cave)
 var opened:Array=w.recent_events("cave_waterway_opened")
 if not ck(not opened.is_empty(),"native opening receipt"):done();return
 var f=F.new();var e:Dictionary=opened.back();var lead:Dictionary=f.site_row(w,"waterway",e)
 ck(not lead.is_empty(),"actual waterway is discoverable")
 ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"actual water remains conserved")
 if not lead.is_empty():
  var c:Dictionary=w.caves[lead.id]
  for portal in c.portals:
   if portal.get("aquatic",false) and w.pos(portal.surface)==lead.p:
    portal.open=false
    ck(f.site_row(w,"waterway",e).is_empty(),"closed waterway removes lead")
    portal.open=true;break
 ck(S.restore_native("0,6",w.snapshot())!=null,"native waterway survives save")
 done()

