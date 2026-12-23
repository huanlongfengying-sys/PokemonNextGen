extends "res://tools/qa_building_components_dec10.gd"
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
const Region=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var p:=site(g)
 check(p.x>=0,"actual legal building site")
 if p.x<0:root.remove_child(g);g.free();result();return
 var bag=T.bag(w,T.PLAYER);bag.add("ECO_BUILD_WALL",1);bag.add("ECO_BUILD_ROOF",1);w.trainers[T.PLAYER].bag=bag.snapshot()
 var wall:=install(g,"WALL",p,p+Vector2i.LEFT)
 var roof:=install(g,"ROOF",p+Vector2i.RIGHT,p+Vector2i(1,1))
 check(not wall.is_empty() and not roof.is_empty(),"paid wall and supported roof")
 if wall.is_empty() or roof.is_empty():root.remove_child(g);g.free();result();return
 var id:String=roof.id;var rp:Vector2i=w.pos(roof.cell)
 check(stand(g,p+Vector2i.LEFT),"actual dismantle position")
 for i in range(30):
  if not w.resources.has(wall.id):break
  g.player_survival.energy=100.0
  B.operate(w,g.player_survival,wall,g.cell,"demolish")
 check(not w.resources.has(wall.id) and not w.resources.has(id),"removal of real supporting wall collapses roof")
 var history:Array=w.recent_events("building_roof_collapsed")
 var f=F.new()
 check(history.any(func(e):return e.data.id==id),"real collapse receipt")
 if not history.is_empty():
  var e:Dictionary=history.back()
  var lead:Dictionary=f.site_row(w,"ruin",e)
  check(lead.get("id")==id and lead.get("p")==rp,"actual visible ruin location")
  for d in w.DIRS:
   if stand(g,rp+d):break
  var hero:Dictionary=g.native_avatar.body(g)
  hero.energy=100.0
  check(f.perform(w,hero,lead).ok,"actual ruin observation")
 check(clone(w)!=null,"post-collapse native save")
 root.remove_child(g);g.free()
 # A real region with cave-connected fresh water, as in the existing
 # cave river end-to-end suite.
 var r:=Region.create_at_epoch("0,6",0);var cave:Dictionary={}
 for c in r.caves.values():
  r.Caves.seep(r,c);r.Caves.river_flow(r,c)
  if c.has("river") and c.river.stock>0:
   cave=c;break
 check(not cave.is_empty(),"actual underground river")
 if not cave.is_empty():
  r.Caves.RiverLife.links(r,cave)
  var opened:Array=r.recent_events("cave_waterway_opened")
  check(not opened.is_empty(),"native waterway opening receipt")
  if not opened.is_empty():
   var lead:Dictionary=f.site_row(r,"waterway",opened.back())
   check(not lead.is_empty() and cave.portals.any(func(e):return e.get("aquatic",false) and e.open and r.pos(e.surface)==lead.p),"actual waterway entrance")
   if not lead.is_empty():
    for e in cave.portals:
     if r.pos(e.surface)==lead.p:e.open=false
    check(f.site_row(r,"waterway",opened.back()).is_empty(),"closed waterway cancels lead")
 result()

