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

 # Live formal scene, real menu command and ordinary realtime clock.
 w.individual.update_level(b,25);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0;b.energy=100.0;b.skill_clock=H.Stamina.create()
 g.ecology_view.sync_actors(false);await process_frame
 var n:Node2D=g.ecology_view.actors.get(uid)
 var opened:=false
 if is_instance_valid(n):
  var screen:Vector2=n.get_global_transform_with_canvas()*Vector2(0,-float(n.get_meta("physical_height",0.0))-8.0)
  opened=g.trainer_context(screen,true)
 check(opened,"actual target context menu")
 var index:int=g.trainer_menu_rows.find_custom(func(row):return row.kind=="human" and row.value=="kick") if opened else -1
 check(index>=0,"actual kick menu entry")
 if index<0:g.free();result();return
 var old:int=b.hp
 var start_tick:int=w.minute
 var before:int=w.events.size()
 g.trainer_menu.id_pressed.emit(index);g.trainer_menu.hide()
 check(g.human_fight.active(),"menu starts real engagement")
 g.set_ecology_speed(10.0);g.ecology_clock_enabled=true
 var time:=Time.get_ticks_msec();var got_hit:=false
 while Time.get_ticks_msec()-time<6000:
  await process_frame
  if w.events.slice(before).any(func(e):return e.kind=="player_skill_result" and e.data.damage>0):got_hit=true;break
  if not g.human_fight.active():break
 check(got_hit and b.hp<old,"actual frame-loop kick damages native target")
 check(g.human_fight.active() and w.get_meta("human_hostile_uid","")==uid,"actual enemy owns behavior slot")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://.motion-unification/human-hostility-dec09/kick-live.png")
 # Take real legal walking steps away, not a teleport or coordinate edit.
 var first:Vector2i=w.pos(b.cell)
 var retreat_from:Vector2i=g.cell
 var moved:=0
 for i in range(3):
  var dirs:Array=g.STEPS.keys()
  dirs.sort_custom(func(a,c):return w.distance(g.cell+g.STEPS[a],w.pos(b.cell))>w.distance(g.cell+g.STEPS[c],w.pos(b.cell)))
  for d in dirs:
   var q:Vector2i=g.cell+g.STEPS[d]
   if not g.in_bounds(q,g.current) or not w.walkable(q) or w.distance(q,w.pos(b.cell))<=w.distance(g.cell,w.pos(b.cell)):continue
   if g.request_step(d,false):moved+=1;break
  await process_frame
 check(moved>=2 and g.cell!=retreat_from,"player retreats by native walking")
 time=Time.get_ticks_msec()
 var chased:=false;var returned:=false
 while Time.get_ticks_msec()-time<10000:
  await process_frame
  var events:Array=w.events.slice(before)
  chased=chased or events.any(func(e):return e.kind=="player_opponent_pursued" and e.uid==uid)
  returned=events.filter(func(e):return e.kind=="player_opponent_hit" and e.uid==uid).size()>=2
  if chased and returned:break
  if not g.human_fight.active():break
 var events:Array=w.events.slice(before)
 var counters:Array=events.filter(func(e):return e.kind=="player_opponent_released")
 var hits:Array=events.filter(func(e):return e.kind=="player_opponent_hit")
 check(chased and w.pos(b.cell)!=first,"enemy actual native motor chase after player walks")
 check(counters.size()>=2 and hits.size()>=2 and g.player_survival.hp<100.0,"enemy repeats paid attacks through real frame loop")
 check(w.minute>start_tick,"actual ecological clock advanced")
 check(counters.all(func(e):return H.Stamina.valid_cost(e.data.payment,e.data.payment.program.base)),"native counter payment receipts valid")
 print("HOSTILITY_LIVE_DIAG ",JSON.stringify({"target_before":old,"target_after":b.hp,"player_hp":g.player_survival.hp,"counter_releases":counters.size(),"hits":hits.size(),"chased":chased,"player_steps":moved,"opponent_start":w.xy(first),"opponent_end":b.cell,"game_minutes":w.minute-start_tick,"engaged":g.human_fight.active(),"events":events.filter(func(e):return e.kind.begins_with("player_opponent") or e.kind=="player_skill_result")}))
 g.ecology_clock_enabled=false;g.human_fight.clear()
 check(not w.has_meta("human_hostile_uid"),"behavior slot released on combat cleanup")
 g.free();result()
