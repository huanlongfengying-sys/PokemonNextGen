extends "res://tools/qa_partner_natural_challenge_1110_dec13.gd"
const INPUT_PATH="res://qa_reports/partner_natural_challenge_1119_dec13.json"
const OUTPUT_PATH="res://qa_reports/partner_natural_care_battle_1124_dec13.json"
func run():
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(INPUT_PATH));var uid:String=doc.uid
 var g=load("res://tools/qa_partner_input_trace_scene_1117.gd").new();g.autosave_enabled=false;g.ecology_clock_enabled=true
 root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
 if not g.apply_snapshot(doc.state):print("RESTORE_REJECTED");quit(4);return
 await settle(g)
 var w=g.ecology;var a:Dictionary=w.animals[uid];var slot:=party_slot(g,uid)
 if slot==null:quit(5);return
 # Compare real input after selecting the party. The mouse is moved away
 # from the tooltip before continuing; no UI state or actor is fabricated.
 await click(g,slot.get_child(0));await create_timer(1.0).timeout
 var focused:=await open_field(g)
 print("PARTY_FIELD_BEFORE ",focused)
 if focused:g.trainer_menu.hide();await process_frame
 var motion:=InputEventMouseMotion.new();motion.position=root.get_visible_rect().size*Vector2(0.5,0.35);motion.global_position=motion.position;root.push_input(motion,true);await process_frame
 var neutral:=await open_field(g);print("PARTY_FIELD_AFTER ",neutral)
 if neutral:g.trainer_menu.hide();await process_frame
 var serial:int=w.totals.battle_serial;var result:Dictionary={};var started:=false
 for i in range(6):
  if not a.alive or a.hp<=0:break
  print("CARE_STATE ",JSON.stringify({"minute":w.minute,"hunger":a.hunger,"energy":a.energy,"hp":a.hp,"actor":a.cell,"player":g.cell,"ready":w.Combat.trainer_challenge_ready(w,a),"bag":T.bag(w,T.PLAYER).snapshot()}))
  if a.hunger>=27.0:
   var bag=T.bag(w,T.PLAYER)
   if not bag.counts.keys().any(func(id):return w.Entities.Berries.wild_food(id) and bag.quantity(id)>0):
    if await seek_visible(g,"fruit"):await seek_visible(g,"fruit")
   bag=T.bag(w,T.PLAYER)
   if bag.counts.keys().any(func(id):return w.Entities.Berries.wild_food(id) and bag.quantity(id)>0):
    var old:float=a.hunger;await feed(g,uid)
    print("CARE_FOOD ",old," -> ",a.hunger," bag=",T.bag(w,T.PLAYER).snapshot())
    if a.hunger>=old and T.bag(w,T.PLAYER).counts.keys().any(func(id):return w.Entities.Berries.wild_food(id)):await feed(g,uid)
  if a.alive and w.Combat.trainer_challenge_ready(w,a):
   if await try_visible(g,uid):started=true;break
   if await seek_visible(g,"scout"):
    if await try_visible(g,uid):started=true;break
   if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
   await walk(g,g.cell+Vector2i(5 if i%2==0 else -5,-3));await settle(g)
  else:
   if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
   await create_timer(0.5).timeout
 if started:
  var until:=Time.get_ticks_msec()+22000
  while Time.get_ticks_msec()<until and a.alive and a.hp>0:
   await process_frame
   for e in w.recent_events("battle_action"):
    if e.uid==uid and int(e.data.serial)>serial and w.Realtime.Program.same_recipe(e.data.get("program",{}),a.skill_research.recipe) and e.data.get("damage",0)>0:result=e.data;break
   if not result.is_empty() or w.duel_of(uid)=="" or w.Vitals.percent(a)<20:break
 print("NATURAL_CARE_BATTLE ",JSON.stringify({"started":started,"receipt":result,"minute":w.minute,"uid":uid,"hp":a.hp,"energy":a.energy,"hunger":a.hunger,"food":Partner.count(a,T.PLAYER,"food"),"cell":g.cell}))
 await shot("natural_care_battle_1124");write_journal(g,uid,OUTPUT_PATH)
 quit(0 if not result.is_empty() else 1)
