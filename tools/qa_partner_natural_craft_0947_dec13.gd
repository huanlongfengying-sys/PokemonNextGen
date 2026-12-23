extends "res://tools/qa_partner_natural_wood_0945_dec13.gd"
const CRAFTED="res://qa_reports/partner_natural_crafted_0947_dec13.json"
func modal_click(window:Window,control:Control)->void:
	var point:Vector2=control.get_global_rect().get_center()
	mouse(root,Vector2(window.position)+point,MOUSE_BUTTON_LEFT);await process_frame
func select_recipe_input(g,id:String)->bool:
	var view=g.craft_view
	await modal_click(view,view.search)
	for pressed in [true,false]:
		var e:=InputEventKey.new();e.keycode=KEY_A;e.ctrl_pressed=true;e.pressed=pressed;root.push_input(e,true)
	for ch in id:
		for pressed in [true,false]:
			var e:=InputEventKey.new();e.unicode=ch.unicode_at(0);e.pressed=pressed;root.push_input(e,true)
	await process_frame
	print("CRAFT_SEARCH ",view.search.text," items=",view.recipes.item_count," selected=",view.selected)
	if view.selected==id:return true
	var i:=-1
	for j in range(view.recipes.item_count):
		if view.recipes.get_item_metadata(j)==id:i=j;break
	if i<0:return false
	var rect:Rect2=view.recipes.get_item_rect(i)
	mouse(root,Vector2(view.position)+view.recipes.get_global_rect().position+rect.get_center(),MOUSE_BUTTON_LEFT);await process_frame
	return view.selected==id
func make(g,id:String,n:int)->bool:
	var view=g.craft_view;var E=g.Equipment;var out:String=E.RECIPES[id].out
	if not await select_recipe_input(g,id):return false
	for i in range(n):
		if not view.visible or view.make_button.disabled:print("CRAFT_BLOCKED ",view.status.text," ",g.ecology_view.interaction_notice);return false
		var before:=quantity(g,out)
		await modal_click(view,view.make_button);await process_frame
		var stop:=Time.get_ticks_msec()+22000
		while Time.get_ticks_msec()<stop and quantity(g,out)==before:await process_frame
		print("CRAFT_ITEM ",id," ",before," -> ",quantity(g,out)," minute=",g.ecology.minute," ",g.ecology_view.interaction_notice)
		if quantity(g,out)<=before:return false
	return true
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(WOOD));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	key(root,KEY_4);await settle(g)
	await click(g,g.craft_button)
	if not is_instance_valid(g.craft_view) or not g.craft_view.visible:print("CRAFT_NOT_OPEN");quit(5);return
	print("CRAFT_START ",g.ecology.minute," speed=",g.ecology_time_multiplier," bag=",T.bag(g.ecology,T.PLAYER).counts)
	var plank:=await make(g,"plank",5)
	var cloth:=false;var target:=false
	if plank:cloth=await make(g,"cloth",2)
	if cloth:
		await modal_click(g.craft_view,g.craft_view.mode_tabs.build)
		target=await make(g,"build_training_target",1)
	print("CRAFT_RESULT ",JSON.stringify({"plank":plank,"cloth":cloth,"target":target,"bag":T.bag(g.ecology,T.PLAYER).counts,"minute":g.ecology.minute}))
	await shot("natural_craft_0947")
	if g.craft_view.visible:key(root,KEY_ESCAPE);await settle(g)
	write_journal(g,uid,CRAFTED)
	quit(0 if target else 1)
