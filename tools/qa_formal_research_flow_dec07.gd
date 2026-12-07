extends "res://tools/qa_formal_wild_end.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
func make_actor(w,p:Vector2i)->Dictionary:
	var uid:String=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	a.size_value=0.0;a.nature="JOLLY";a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.entertainment=0.0;a.social=25.0;a.stress=0.0;a.sleep_pressure=0.0
	var u=w.individual.unit(a);u.learn_move("TACKLE",0);u.learn_move("SHADOWBALL");u.learn_move("STRINGSHOT");a.merge(u.state,true)
	return a
func rest(w,a:Dictionary,b:Dictionary,p:Vector2i)->void:
	w.minute=maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0)))+5
	for x in [a,b]:
		x.activity="rest";x.energy=98.0;x.hunger=5.0;x.thirst=5.0;x.sleep_pressure=0.0;x.stress=0.0;x.entertainment=0.0
		x.hp=RT.Vitals.maximum(x);x.hp_residual=0.0
		for key in ["rt_position","rt_walk","rt_space","skill_clock","wound","bleeding"]:x.erase(key)
	a.cell=w.xy(p);b.cell=w.xy(p+Vector2i.RIGHT)
func begin(w,a:Dictionary,b:Dictionary,trainer:String="")->String:
	if not Combat.start(w,a.uid,b.uid,trainer=="",trainer):return ""
	var sid:String=w.duel_of(a.uid)
	for i in range(24):
		Combat.tick(w)
		w.advance_realtime(0.5)
		if not w.duels.has(sid):break
		if w.duels[sid].phase=="realtime":return sid
	return ""
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var pos:=Vector2i(-1,-1)
	for y in range(game.cell.y-4,game.cell.y+5):
		for x in range(game.cell.x-4,game.cell.x+5):
			var q:=Vector2i(x,y)
			if w.distance(game.cell,q)<2 or w.distance(game.cell,q)>4:continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.RIGHT+Vector2i.DOWN].all(func(t):return w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(game.cell)) and [q,q+Vector2i.RIGHT].all(func(t):return w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(t.x*32.0,t.y*32.0,8))):
				pos=q;break
		if pos.x>=0:break
	check(pos.x>=0,"legal nearby training venue")
	if pos.x<0:result();return
	var a:=make_actor(w,pos);var b:=make_actor(w,pos+Vector2i.RIGHT)
	check(not a.is_empty() and not b.is_empty(),"actual formal actors")
	if a.is_empty() or b.is_empty():result();return
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	game.ecology_view.sync_actors(false);game.ecology_view.selected=a.uid;game.player_research_button.pressed.emit();await process_frame
	var ed=game.ecology_view.skill_editor
	check(is_instance_valid(ed) and ed.visible,"research opened for actual actor")
	if not is_instance_valid(ed) or not ed.visible:result();return
	ed.set_recipe(recipe);ed.refresh();ed.get_ok_button().pressed.emit();await process_frame
	check(a.get("skill_research",{}).get("recipe",{})==recipe,"advanced actual research submission")
	if not a.has("skill_research"):result();return
	check(P.configure(w,b,hold),"partner uses real learned recipe")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}),"legal practice partner chain")
	for round in range(4):
		if a.skill_research.hits>=P.MASTERY_HITS:break
		if round>0:rest(w,a,b,pos)
		var sid:=begin(w,a,b)
		if sid=="":print("PRACTICE_GATES ",Combat.eligible(w,a,true)," ",Combat.eligible(w,b,true)," ",Combat.venue(w,a,b)," duel=",w.duel_of(a.uid)," state=",w.duels.get(w.duel_of(a.uid),{}).get("phase","")," activity=",a.activity,"/",b.activity);break
		for i in range(1600):
			w.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid) or a.skill_research.hits>=P.MASTERY_HITS:break
		if w.duels.has(sid):Combat.finish(w,sid,"interrupted")
		print("PRACTICE ",round," ",a.skill_research.hits,"/",a.skill_research.trials)
	check(a.skill_research.hits>=P.MASTERY_HITS,"mastery from real paid practice")
	if a.skill_research.hits<P.MASTERY_HITS:result();return
	rest(w,a,b,pos)
	check(T.register(w,T.PLAYER,10),"native bag")
	T.bind(w,a,T.PLAYER,"POKEBALL",false)
	check(T.owned(a,T.PLAYER),"native ownership")
	a.relationships[T.PLAYER]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	game.ecology_view.selected=b.uid;game.player_party_refresh()
	var pick:Button=game.player_party_row.get_child(0).get_child(0)
	pick.pressed.emit();game.player_research_button.pressed.emit();await process_frame
	ed=game.ecology_view.skill_editor
	check(ed.visible and ed.actor.get("uid","")==a.uid,"party portrait selects research actor instead of stale wild target")
	if not ed.visible or ed.actor.get("uid","")!=a.uid:result();return
	print("EQUIP_GATE ",ed.visible," button ",ed.equip_button.visible," eligible ",Combat.eligible(w,a)," status ",a.status," activity ",a.activity," hp ",a.hp," cell ",game.cell,"/",a.cell," notice ",game.ecology_view.interaction_notice," attached ",a.attached," research ",a.skill_research," editor actor ",ed.actor.get("uid","")," preview ",ed.preview.text)
	check(ed.visible and (ed.equip_button.visible if not a.skill_research.equipped else ed.preview.text.contains("\u5df2\u88c5\u5907")),"mastery unlocks equip or reports native auto-equipment")
	if not a.skill_research.equipped and ed.equip_button.visible:ed.equip_button.pressed.emit()
	ed.hide()
	check(a.skill_research.equipped,"native mastered recipe remains equipped")
	var custom:="recipe:"+P.recipe_key(recipe)
	check(custom in game.player_skill_ids(a),"custom command visible in native move IDs")
	var sid:=begin(w,a,b,T.PLAYER)
	check(sid!="","actual trainer battle")
	if sid=="":result();return
	game.ecology_view.selected=b.uid;game.trainer_cursor=0;game.ecology_view.sync_actors(false);game.trainer_panel_update()
	check(is_instance_valid(game.trainer_panel) and game.trainer_panel.visible,"actual battle HUD")
	if not is_instance_valid(game.trainer_panel):result();return
	check(game.trainer_panel_hp.value==a.hp and absf(game.trainer_panel_sp.value-a.energy)<0.1 and game.trainer_panel_portrait.texture!=null,"actual HP SP and original sprite")
	var button:Button
	for child in game.trainer_panel_buttons.get_child(0).get_children():
		if child.get_meta("move_id","")==custom:button=child;break
	check(is_instance_valid(button) and not button.disabled,"custom skill button")
	if DisplayServer.get_name()!="headless":
		await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.motion-unification/acceptance-dec07-0708/research-flow-gpu.png")
	var stock:Dictionary=w.trainers[T.PLAYER].bag.duplicate(true)
	var before_goal:Vector2i=game.player_nav_goal
	game.player_bag_toggle();await process_frame
	check(game.player_bag_open() and w.duels.has(sid),"bag opens during existing native battle")
	var e:=InputEventMouseButton.new();e.position=Vector2(850,500);e.button_index=MOUSE_BUTTON_RIGHT;e.pressed=true
	game._unhandled_input(e)
	check(game.player_nav_goal==before_goal and w.duels.has(sid),"bag blocks world click-through")
	game.player_bag_toggle();await process_frame
	check(not game.player_bag_open() and w.trainers[T.PLAYER].bag==stock and w.duels.has(sid),"bag closes without inventory change or combat reset")
	game.trainer_panel_update()
	if is_instance_valid(button):button.pressed.emit()
	print("COMMAND_GATE hear=",w.Realtime.Command.hear(w,T.PLAYER,game.cell,a)," at=",game.cell," actor=",a.cell," queue=",game.trainer_input_queue," notice=",game.ecology_view.interaction_notice," order=",w.duels[sid].rt.motors[a.uid].get("trainer_order",{}))
	check(w.duels[sid].rt.motors[a.uid].get("trainer_order",{}).get("move","")==custom,"actual HUD mouse submits custom order")
	var released:=false
	for i in range(400):
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="trainer_order_executed" and e.uid==a.uid and e.data.session==sid and e.data.get("move","")==recipe.base):released=true;break
		if not w.duels.has(sid):break
	check(released,"actual custom order executes with native motor")
	check(w.events.any(func(ev):return ev.uid==a.uid and ev.kind=="rt_move_released" and ev.data.get("session")==sid and ev.data.get("move")==recipe.base and w.Realtime.Stamina.valid_cost(ev.data,recipe.base)),"paid custom release in same encounter")
	if w.duels.has(sid):
		var retreat:Dictionary=game.trainer_battle_action("tactic","withdraw")
		check(retreat.ok,"legal retreat tactic")
		for i in range(2400):
			w.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid):break
	check(not w.duels.has(sid),"native encounter resolves without forced finish")
	game.trainer_panel_update()
	check(not game.trainer_panel.visible,"combat HUD hides after native finish")
	check(a.skill_research.equipped and T.owned(a,T.PLAYER) and w.trainers[T.PLAYER].bag==stock,"research ownership and inventory persist after combat")
	check(clone(w)!=null,"finished world restores through canonical snapshot")
	root.remove_child(game);game.free();result()
