extends "res://tools/qa_partner_natural_challenge_1110_dec13.gd"
func run():
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_challenge_1110_dec13.json"))
 var g=load("res://tools/qa_partner_input_trace_scene_1117.gd").new();g.autosave_enabled=false;g.ecology_clock_enabled=true
 root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
 if not g.apply_snapshot(doc.state):quit(4);return
 await settle(g)
 print("TRACE_READY ",g.is_processing_input()," can=",g.can_process()," focus=",root.gui_get_focus_owner()," windows=",root.get_children().filter(func(n):return n is Window))
 var ok:=await open_field(g)
 print("TRACE_RESULT ",ok," windows=",root.get_children().filter(func(n):return n is Window)," focus=",root.gui_get_focus_owner())
 if ok:await shot("partner_input_trace_1117")
 write_journal(g,doc.uid,"res://qa_reports/partner_input_trace_1117_dec13.json")
 quit(0 if ok else 1)
