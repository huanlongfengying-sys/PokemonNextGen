extends "res://tools/qa_partner_natural_standoff_0837_dec13.gd"
# Preserve the actual naturally acquired individual before the pursuit
# runner exits. No seeded partner, forced success, free materials or clock edits.
const JOURNAL="res://qa_reports/partner_natural_journal_0840_dec13.json"
const RELEASED_JOURNAL="res://qa_reports/partner_natural_released_0840_dec13.json"
func party_slot(g,uid:String)->VBoxContainer:
	for slot in g.player_party_row.get_children():
		if slot is VBoxContainer and slot.get_child(0).get_meta("party_uid","")==uid:return slot
	return null
func write_journal(g,uid:String,path:String=JOURNAL)->void:
	var a:Dictionary=g.ecology.animals[uid]
	var state:Dictionary=g.snapshot()
	var f:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if f==null:push_error("Natural journal open failed");return
	f.store_string(JSON.stringify({"uid":uid,"state":state}));f.close()
	var err:=DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))
	print("NATURAL_JOURNAL ",JSON.stringify({"ok":err==OK,"uid":uid,"species":a.species_id,"size":a.get("size_value"),"iv":a.iv,"ev":a.ev,"aptitude":a.birth_aptitude,"ability":a.ability,"nature":a.nature,"moves":a.moves,"minute":g.ecology.minute,"joined":Partner.count(a,T.PLAYER,"joined"),"contained":T.contained(a)}))
func shot(name:String)->void:
	await super.shot(name+"_journal0840")
	if not name.contains("natural_owned"):return
	var g:Node=null
	for child in root.get_children():
		if child.has_method("player_party_refresh") and child.has_method("snapshot"):g=child;break
	if g==null:return
	var ids:Array=T.team(g.ecology,T.PLAYER)
	if ids.size()!=1:return
	var uid:String=ids[0]
	write_journal(g,uid)
	# Select and inspect by actual input, then release through the same HUD.
	for i in range(5):await process_frame
	var slot:=party_slot(g,uid)
	if slot==null:return
	var pick:Button=slot.get_child(0)
	mouse(root,pick.get_global_rect().get_center(),MOUSE_BUTTON_RIGHT);await process_frame
	print("NATURAL_PARTNER_SELECTED ",g.ecology_view.selected==uid and g.ecology_view.formal_inspect_open)
	await super.shot("natural_partner_inspector_0840")
	key(root,KEY_ESCAPE);await process_frame
	slot=party_slot(g,uid)
	if slot!=null and slot.get_child_count()>1:
		var toggle:Button=slot.get_child(1)
		if T.contained(g.ecology.animals[uid]):mouse(root,toggle.get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
	await wait_walk(g,Time.get_ticks_msec()+12000)
	print("NATURAL_PARTNER_RELEASED ",not T.contained(g.ecology.animals[uid])," mode=",g.ecology.animals[uid].trainer_mode)
	await super.shot("natural_partner_release_0840")
	write_journal(g,uid,RELEASED_JOURNAL)

# Shared read-only resume options; output requires a new evidence path.
func qa_resume_option(name:String,fallback:String="")->String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name+"="):return arg.substr(name.length()+1)
	return fallback
func qa_resume_output(path:String)->bool:
	return path.is_empty() or (path.begins_with("res://qa_reports/") and path.get_file()==path.trim_prefix("res://qa_reports/") and path.ends_with(".json") and not FileAccess.file_exists(path))
