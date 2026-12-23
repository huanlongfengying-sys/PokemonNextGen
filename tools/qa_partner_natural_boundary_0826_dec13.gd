extends "res://tools/qa_partner_natural_pursuit_0202_dec13.gd"
# Keep the natural encounter and mouse controls unchanged; wait for the
# actual queued action as well as navigation. Never overwrite older captures.
func wait_walk(g,deadline:int)->void:
	while Time.get_ticks_msec()<deadline and (g.player_nav_goal.x>=0 or g.busy or not g.player_intent.is_empty() or g.trainer_ball_flight!=null or not g.trainer_input_queue.is_empty()):await process_frame
func shot(name:String)->void:
	await super.shot(name+"_0826")
func select_menu(g,index:int)->bool:
	var pending:bool=g.ecology.biology_pending()
	var ok:bool=await super.select_menu(g,index)
	print("FIELD_CLICK_BOUNDARY ",JSON.stringify({"before_pending":pending,"queue":g.trainer_input_queue.size(),"ok":ok}))
	return ok
