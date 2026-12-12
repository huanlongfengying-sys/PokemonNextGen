extends SceneTree
const T=preload("res://runtime/ecology/ecology_trainer.gd")
var count:=0
var fail:=0
func ck(ok:bool,s:String)->void:
	count+=1
	if not ok:fail+=1
	print("PASS " if ok else "FAIL ",s)
func _initialize()->void:call_deferred("run")
func key(k:int)->void:
	var e:=InputEventKey.new();e.keycode=k;e.pressed=true;Input.parse_input_event(e)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	key(KEY_TAB);await process_frame
	ck(game.player_bag_open(),"actual Tab event opens bag")
	if not game.player_bag_open():quit(1);return
	var v=game.player_bag_view
	ck(T.bag(w,T.PLAYER).quantity("POKEBALL")==10,"one native starter inventory")
	ck(v.list.item_count==1 and v.list.get_item_metadata(0)=="POKEBALL","actual native ball entry")
	ck(v.background.texture==game.PlayerUI.texture("bag/bg_3") and v.bag_art.texture!=null and v.list.get_item_icon(0)!=null,"original background, bag sprite and item texture")
	var b=T.bag(w,T.PLAYER)
	for id in ["ORANBERRY","POKEBALL","FIRESTONE"]:ck(b.add(id,2),"controlled inventory fixture "+id)
	w.trainers[T.PLAYER].bag=b.snapshot()
	var before:Dictionary=w.trainers[T.PLAYER].bag.duplicate(true)
	v.refresh()
	ck(v.list.item_count==1 and str(v.list.get_item_text(0)).ends_with("12"),"live native inventory refresh")
	v.list.deselect_all();v.refresh()
	ck(v.list.get_selected_items().is_empty(),"unchanged inventory does not rebuild list")
	w.trainers[T.PLAYER].bag["POKEBALL"]=13;v.refresh()
	ck(str(v.list.get_item_text(0)).ends_with("13"),"in-place authoritative stock change refreshes")
	w.trainers[T.PLAYER].bag["POKEBALL"]=12;v.refresh()
	key(KEY_RIGHT);await process_frame
	ck(v.pocket==4,"right key switches pocket")
	key(KEY_LEFT);await process_frame
	ck(v.pocket==3,"left key switches pocket")
	v.set_pocket(5);ck(v.list.item_count==1 and v.list.get_item_metadata(0)=="ORANBERRY","actual berry pocket")
	v.set_pocket(9);ck(v.list.item_count==0,"ninth pocket empty without granting items")
	v.set_pocket(1);ck(v.list.item_count==1 and v.list.get_item_metadata(0)=="FIRESTONE" and v.list.get_item_icon(0)!=null,"native stone with actual art")
	v.set_pocket(3)
	var idx:int=-1
	for i in range(v.list.item_count):
		if v.list.get_item_metadata(i)=="POKEBALL":idx=i
	ck(idx>=0,"ball visible")
	if idx>=0:
		v.list.select(idx);v.list.item_selected.emit(idx)
		await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.motion-unification/formal-bag-recheck-dec07.png")
		v.action.pressed.emit()
	ck(not game.player_bag_open() and game.player_ball_choice=="POKEBALL","real ball selection returns to world")
	ck(w.trainers[T.PLAYER].bag==before,"view/select does not consume or duplicate stock")
	key(KEY_TAB);await process_frame
	ck(game.player_bag_open() and w.trainers[T.PLAYER].bag==before,"reopen no new items")
	key(KEY_TAB);await process_frame
	ck(not game.player_bag_open() and not v.is_processing(),"Tab closes and disables refresh")
	key(KEY_TAB);await process_frame
	ck(game.player_bag_open() and v.is_processing(),"Tab reopens and enables refresh")
	key(KEY_ESCAPE);await process_frame
	ck(not game.player_bag_open(),"Escape closes")
	root.remove_child(game);game.free()
	print("FORMAL_BAG_QA ",count-fail,"/",count);quit(0 if fail==0 else 1)
