extends "res://tools/qa_partner_natural_challenge_1110_dec13.gd"
const LOOP_RESTORE="res://qa_reports/partner_playable_natural_1207.json"
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LOOP_RESTORE));var uid:String=doc.uid
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
 if not g.apply_snapshot(doc.state):print("RESTORE_REJECTED");quit(4);return
 await settle(g)
 var w=g.ecology;var a:Dictionary=w.animals[uid];var old:Dictionary=doc.state.ecology.animals[uid]
 var record:=Partner.owner_row(a,T.PLAYER,"company")
 var same:bool=a.uid==old.uid and a.personal_id==old.personal_id and a.iv==old.iv and a.birth_aptitude==old.birth_aptitude and a.size_value==old.size_value and a.ability==old.ability
 var rows:Array=w.recent_events("partner_shared_observation")
 var tree:Dictionary=w.resources.get("tree:geo_6_8",{})
 var slot:=party_slot(g,uid)
 if slot==null:quit(5);return
 mouse(root,slot.get_child(0).get_global_rect().get_center(),MOUSE_BUTTON_RIGHT);await settle(g)
 var panel=g.ecology_view.inspector
 print("CLOSURE_REOPENED ",JSON.stringify({"same_identity":same,"count":Partner.count(a,T.PLAYER,"company"),"record":record,"receipts":rows,"tree_exists":not tree.is_empty(),"tree_nest":tree.get("nest",{}),"history":panel.history.text,"panel_visible":panel.visible}))
 if panel.visible:await shot("partner_closure_reopened_1240")
 quit(0 if same and Partner.count(a,T.PLAYER,"company")==2 and rows.any(func(e):return e.uid==uid and e.data.target=="tree:geo_6_8") and not tree.is_empty() and panel.visible and panel.history.text.contains("共同相处 ×2") else 1)


