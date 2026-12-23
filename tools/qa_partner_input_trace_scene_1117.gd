extends "res://runtime/formal_ecology.gd"
func _input(event:InputEvent)->void:
 if event is InputEventKey and event.keycode in [KEY_F,KEY_ESCAPE,KEY_1]:print("KEY_ENTER ",event.as_text()," pressed=",event.pressed," echo=",event.echo," busy=",busy," owner=",simulation_owner.active()," panel=",primary_panel_open())
 super._input(event)
func field_open()->void:
 print("FIELD_ENTER ",native_avatar.body(self).is_empty()," ",cell)
 super.field_open()
 print("FIELD_EXIT ",is_instance_valid(trainer_menu)," ",trainer_menu.visible if is_instance_valid(trainer_menu) else false," rows=",fieldwork.rows.size())
 if is_instance_valid(trainer_menu) and not trainer_menu.popup_hide.is_connected(trace_hide):trainer_menu.popup_hide.connect(trace_hide)
func trace_hide()->void:print("FIELD_HIDE ",Time.get_ticks_msec())
