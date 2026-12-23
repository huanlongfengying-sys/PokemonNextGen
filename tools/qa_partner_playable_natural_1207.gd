extends "res://tools/qa_partner_natural_challenge_1110_dec13.gd"
const PLAYABLE_INPUT="res://qa_reports/partner_natural_battle_1034_dec13.json"
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var source:=qa_resume_option("--input",PLAYABLE_INPUT);var output:=qa_resume_option("--output")
 if not FileAccess.file_exists(source) or not qa_resume_output(output):quit(3);return
 var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(source))
 if not doc is Dictionary or not doc.has("uid") or not doc.has("state"):quit(3);return
 var uid:String=doc.uid
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
 root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
 if not g.apply_snapshot(doc.state):quit(4);return
 await settle(g)
 var w=g.ecology;var a:Dictionary=w.animals[uid];var prior:=Partner.count(a,T.PLAYER,"company")
 var identity:Array=[a.uid,a.personal_id,a.iv.duplicate(true),a.birth_aptitude.duplicate(true),a.size_value,a.ability]
 var slot:=party_slot(g,uid)
 if slot==null:quit(5);return
 mouse(root,slot.get_child(0).get_global_rect().get_center(),MOUSE_BUTTON_RIGHT);await settle(g)
 var panel=g.ecology_view.inspector
 print("PROFILE_GUI ",panel.visible," ",panel.individual_banner.text," ",panel.partner_banner.text)
 key(root,KEY_ESCAPE);await settle(g)
 for i in range(6):
  if not a.alive or a.hp<=0:break
  if Partner.count(a,T.PLAYER,"company")>prior:break
  if not await open_field(g):continue
  var rows:Array=g.fieldwork.rows
  print("FIELD_GUI ",rows.map(func(r):return [r.kind,r.id,r.distance,r.get("observed",false)])," distance=",w.distance(g.cell,w.pos(a.cell))," activity=",a.activity," hunger=",a.hunger," dir=",a.direction)
  var j:int=g.trainer_menu_rows.find_custom(func(r):
   if r.kind!="field" or not str(r.value).is_valid_int() or int(r.value)>=rows.size():return false
   var row:Dictionary=rows[int(r.value)]
   var rule:Dictionary=g.fieldwork.rule_for(row.kind)
   var eligible:bool=rule.get("observe",false) if "--observe-any" in OS.get_cmdline_user_args() else rule.get("run","") in ["work_nest","observe_trace","observe_portal","observe_site"]
   return eligible and not row.get("stale",false) and not row.get("observed",false))
  if j>=0:
   await select_menu(g,j);await settle(g,0.4);await wait_walk(g,Time.get_ticks_msec()+12000)
   print("FIELD_OUTCOME ",g.ecology_view.interaction_notice)
  else:
   g.trainer_menu.hide();await process_frame
   await walk(g,g.cell+Vector2i(-3,-4));await settle(g)
  await create_timer(1.2).timeout
 print("NATURAL_SHARED ",JSON.stringify({"uid":uid,"same_identity":identity==[a.uid,a.personal_id,a.iv,a.birth_aptitude,a.size_value,a.ability],"prior":prior,"after":Partner.count(a,T.PLAYER,"company"),"hp":a.hp,"energy":a.energy,"minute":w.minute,"receipts":w.recent_events("partner_shared_observation")}))
 var passed:bool=Partner.count(a,T.PLAYER,"company")>prior and identity==[a.uid,a.personal_id,a.iv,a.birth_aptitude,a.size_value,a.ability]
 if passed and not output.is_empty():write_journal(g,uid,output)
 quit(0 if passed else 1)
