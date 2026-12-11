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
 for energy in [0.0,100.0]:
  b.hp=w.Vitals.maximum(b);b.hp_residual=0.0;b.energy=energy;b.skill_clock=H.Stamina.create()
  g.player_survival=g.Survival.fresh();g.player_skills=H.fresh()
  var old:int=b.hp;var offset:int=w.events.size()
  check(g.human_fight.start(g,uid,"kick"),"native kick starts "+str(energy))
  for i in range(120):
   if not g.human_fight.active():break
   g.human_fight.step(g,1.0/60.0)
  var ev:Array=w.events.slice(offset).filter(func(e):return e.kind.begins_with("player_skill_") or e.kind.begins_with("player_opponent_"))
  print("KICK_PROBE ",JSON.stringify({"energy":energy,"target_before":old,"target_after":b.hp,"player_hp":g.player_survival.hp,"distance":Vector2(g.cell*32).distance_to(w.Motor.point(b)),"events":ev}))
  check(g.player_survival.energy<100.0,"kick paid native stamina")
  if energy==0.0:check(b.hp<old and g.player_survival.hp==100.0,"unopposed physical kick damages target only")
  else:check(ev.any(func(e):return e.kind=="player_skill_result"),"counter engagement produces terminal kick result")
 g.free();result()
