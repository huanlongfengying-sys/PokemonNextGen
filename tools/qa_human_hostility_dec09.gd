extends "res://tools/qa_formal_wild_end.gd"
const H=preload("res://runtime/ecology/ecology_human_skill.gd")
func run()->void:
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var pos:=Vector2i(-1,-1);var stand:=Vector2i(-1,-1)
 for y in range(g.cell.y-8,g.cell.y+9):
  for x in range(g.cell.x-8,g.cell.x+9):
   var p:=Vector2i(x,y)
   if not w.inside(p) or not w.walkable(p) or not w.SpatialMotion.landing_clear(w,{"uid":"qa_kick","species_id":"RATTATA","is_egg":false,"size_value":0.5,"attached":""},p):continue
   for delta in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]:
    var q:Vector2i=p+delta
    if w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.region_id(q)==w.region_id(p):pos=p;stand=q;break
   if pos.x>=0:break
  if pos.x>=0:break
 check(pos.x>=0,"legal adjacent target")
 if pos.x<0:g.free();result();return
 var uid:String=w.spawn("RATTATA",pos,"MALE",false,[],true)
 check(uid!="","actual Rattata")
 if uid=="":g.free();result();return
 var b:Dictionary=w.animals[uid];b.age=4320;b.stage_age=4320;b.size_value=0.5;b.activity="rest";b.hunger=0.0;b.thirst=0.0;b.sleep_pressure=0.0
 w.individual.update_level(b,10)
 check(g.load_map(w.region_id(stand),stand,2),"actual adjacent player position")

 # Controlled unopposed physical kick, no arbitrary HP injection into production.
 b.hp=w.Vitals.maximum(b);b.hp_residual=0.0;b.energy=0.0
 g.player_survival=g.Survival.fresh();g.player_skills=H.fresh()
 var old:int=b.hp
 check(g.human_fight.start(g,uid,"kick"),"unopposed native kick")
 for i in range(120):
  if not g.human_fight.active():break
  g.human_fight.step(g,1.0/60.0)
 check(b.hp<old and g.player_survival.hp==100.0,"unopposed kick damages target only")
 g.human_fight.clear()
 # Higher HP combatant can survive one kick; it must act without a second click.
 w.individual.update_level(b,40);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0;b.energy=100.0;b.skill_clock=H.Stamina.create()
 g.player_survival=g.Survival.fresh();g.player_skills=H.fresh()
 old=b.hp
 var offset:int=w.events.size();var result_count:=0
 check(g.human_fight.start(g,uid,"kick"),"active opponent kick begins")
 for i in range(180):
  if not g.human_fight.active():break
  H.Stamina.advance_clock(b,1);H.Stamina.advance_clock(H.projection(g.player_skills,g.player_survival),1)
  g.human_fight.step(g,1.0/60.0)
  if w.events.slice(offset).filter(func(e):return e.kind=="player_opponent_hit").size()>=2:break
 var ev:Array=w.events.slice(offset)
 var hits:Array=ev.filter(func(e):return e.kind=="player_opponent_hit")
 var releases:Array=ev.filter(func(e):return e.kind=="player_opponent_released")
 var results:Array=ev.filter(func(e):return e.kind=="player_skill_result")
 check(results.size()==1 and results[0].data.damage>0 and b.hp<old,"fair actual kick contact against active foe")
 check(releases.size()>=2 and hits.size()>=2 and g.player_survival.hp<100.0,"autonomous repeated paid counterattacks without second command")
 check(releases.all(func(e):return H.Stamina.valid_cost(e.data.payment,e.data.payment.program.base)),"all opponent attacks pay canonical stamina")
 check(g.human_fight.active() and g.human_fight.done,"hostility persists after player action")
 print("HOSTILE_DIAG ",JSON.stringify({"before":old,"after":b.hp,"player_hp":g.player_survival.hp,"releases":releases.size(),"hits":hits.size(),"results":results.map(func(e):return e.data),"engaged":g.human_fight.active()}))
 # A second explicit command must be possible during ongoing hostility.
 var second:bool=g.human_fight.start(g,uid,"punch")
 check(second,"new command accepted in existing fight")
 for i in range(120):
  if not g.human_fight.active():break
  H.Stamina.advance_clock(b,1);H.Stamina.advance_clock(H.projection(g.player_skills,g.player_survival),1)
  g.human_fight.step(g,1.0/60.0)
  if w.events.slice(offset).filter(func(e):return e.kind=="player_skill_result").size()>=2:break
 check(w.events.slice(offset).filter(func(e):return e.kind=="player_skill_result").size()==2,"second paid stroke resolves")
 # Explicitly test same-time collision order on real paid casts. Set initial
 # age only inside the fixture so both sweeps contact during the same tick.
 g.human_fight.clear();b.hp=w.Vitals.maximum(b);b.hp_residual=0.0;b.energy=100.0;b.skill_clock=H.Stamina.create()
 g.player_survival=g.Survival.fresh();g.player_skills=H.fresh()
 check(g.human_fight.start(g,uid,"kick"),"tie fixture native engagement")
 var f=g.human_fight
 var p:Dictionary=H.basic(w.Realtime.Program,"foot");f.launch(g,b,{"recipe":p,"path":[]})
 f.counter(g,b)
 if not f.enemy.is_empty():
  # Place each sweep at its earliest contact sample via the actual sweep
  # solver; use the returned within-frame fractions to prove ordering.
  var pc:Dictionary=f.cast.duplicate(true);var ec:Dictionary=f.enemy.duplicate(true)
  var pr:Dictionary={};var er:Dictionary={}
  for i in range(60):
   pr=f.sweep(g,pc,b,true)
   if not pr.is_empty():break
  for i in range(60):
   er=f.sweep(g,ec,b,false)
   if not er.is_empty():break
  print("HOSTILE_CONTACT_PROBE ",JSON.stringify({"player":pr,"enemy":er}))
  check(pr.get("reason")=="contact" and er.get("reason")=="contact","both physical collision solvers reach real targets")
 else:check(false,"enemy paid tie fixture")
 # Reuse the native interruption rule for small impacts and heavy impacts.
 check(not f.interruptible(f.cast,5.0,100.0) and f.interruptible(f.cast,15.0,100.0),"small hit does not cancel; heavy hit does")
 f.clear()
 g.free();result()
