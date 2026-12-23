extends "res://tools/qa_formal_buildings_dec09.gd"
## Only the newly wired player context-menu -> main SpecialBattle.max_soup
## transaction, with an actual owned, visible original-world Pokemon.
## No duplicate battle/Gmax effects suite and no production save writes.

func partner_near(g,species:String)->String:
	var w=g.ecology
	var home:Vector2i=g.cell
	for delta in [Vector2i(2,0),Vector2i(-2,0),Vector2i(0,2),Vector2i(0,-2),Vector2i(1,1),Vector2i(-1,-1),Vector2i(3,0),Vector2i(0,3)]:
		var p:Vector2i=home+delta
		if not w.inside(p) or w.region_id(p)!=w.region_id(home) or not w.walkable(p) or w.resource_at(p)!="" or not w.SpatialMotion.player_clear(w,p,p):continue
		var uid:String=w.spawn(species,p,"MALE")
		if uid=="":continue
		var a:Dictionary=w.animals[uid]
		a.energy=100.0;a.hunger=10.0;a.thirst=10.0;a.stress=0.0;a.activity="rest"
		w.Trainer.bind(w,a,w.Trainer.PLAYER,"POKEBALL",false)
		if w.Trainer.contact(w,w.Trainer.PLAYER,home,a,4):return uid
	return ""

func select_soup(g,uid:String)->void:
	# Invoke the real popup's id_pressed callback through the same selected
	# entry. It is the public player action; only main SpecialBattle changes
	# the actual factor or spends MAXSOUP.
	g.trainer_menu_target=uid
	g.trainer_menu_rows=[{"kind":"max_soup","value":""}]
	g.trainer_context_selected(0)

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	check(w!=null and w.initialized and g.native_avatar.active(),"native formal scene and player already initialized in memory")
	if w==null:root.remove_child(g);g.free();result();return
	var owner:String=w.Trainer.PLAYER
	var uid:String=partner_near(g,"PIKACHU")
	check(uid!="" and w.Trainer.owned(w.animals.get(uid,{}),owner),"real Pikachu visible at native player contact distance and owned by original trainer")
	if uid=="":root.remove_child(g);g.free();result();return
	var a:Dictionary=w.animals[uid]
	check(w.Realtime.TransformSkill.SpecialBattle.gmax_form(a)=="PIKACHU_900" and w.Trainer.contact(w,owner,g.cell,a,4),"main owner recognizes physically present eligible Gmax species")
	var bag=w.Trainer.bag(w,owner)
	var before:int=bag.quantity("MAXSOUP")
	check(bag.add("MAXSOUP",2),"only test setup provides two actual imported MAXSOUP inside original bag")
	w.trainers[owner].bag=bag.snapshot()
	g.input_enabled=true
	check(g.trainer_input_ready() and not g.primary_panel_open(),"original player input dispatcher is active, no modal or battle window")
	var initially:bool=a.get("gigantamax_factor",false)
	select_soup(g,uid)
	check(not initially and a.get("gigantamax_factor",false) and w.Trainer.bag(w,owner).quantity("MAXSOUP")==before+1,"real player popup action calls owner max_soup and spends one soup to train native factor")
	check(g.live_save_dirty and g.ecology_view.interaction_notice.contains("超极巨资质"),"successful native training marks original save dirty and shows player feedback")
	var receipts:Array=w.recent_events("gigantamax_factor_changed")
	check(receipts.any(func(e):return e.uid==uid and e.data.get("trainer","")==owner and e.data.get("before",true)==false and e.data.get("after",false)==true),"single original authoritative factor-change receipt with exact trainer and UID")
	check(g.apply_snapshot(g.snapshot()),"original formal journal accepts newly trained factor and consumed native soup")
	w=g.ecology;a=w.animals[uid]
	check(a.get("gigantamax_factor",false) and w.Trainer.bag(w,owner).quantity("MAXSOUP")==before+1,"native loaded Pikachu preserves one-factor truth without a second ledger")
	select_soup(g,uid)
	check(not a.get("gigantamax_factor",false) and w.Trainer.bag(w,owner).quantity("MAXSOUP")==before,"explicit second target action uses main owner to toggle factor OFF, costs another actual soup")
	check(g.apply_snapshot(g.snapshot()),"explicit untraining through original player input also persists")
	w=g.ecology
	check(not w.animals[uid].get("gigantamax_factor",false) and w.Trainer.bag(w,owner).quantity("MAXSOUP")==before,"native snapshot preserves removed factor and consumed soup")
	var planted=w.Trainer.bag(w,owner)
	check(planted.add("MAXSOUP",1),"single original soup reserved for invalid target checks")
	w.trainers[owner].bag=planted.snapshot()
	var unknown:String=partner_near(g,"CATERPIE")
	check(unknown!="" and w.Realtime.TransformSkill.SpecialBattle.gmax_form(w.animals.get(unknown,{}))=="","native contact with ineligible Caterpie exists but has no Gmax form")
	if unknown!="":select_soup(g,unknown)
	check(w.Trainer.bag(w,owner).quantity("MAXSOUP")==before+1 and not w.animals.get(unknown,{}).get("gigantamax_factor",false),"ineligible species is refused without consuming soup or fabricating flag")
	# The original Trainer contact gate also rejects remote selected Pokémon.
	var isolated:Dictionary=w.animals[uid]
	var home:Array=isolated.cell.duplicate()
	isolated.cell=w.xy(g.cell+Vector2i(20,20))
	select_soup(g,uid)
	check(w.Trainer.bag(w,owner).quantity("MAXSOUP")==before+1 and not isolated.get("gigantamax_factor",false),"remote target cannot consume original player's soup")
	isolated.cell=home
	check(g.apply_snapshot(g.snapshot()),"refused invalid operations leave original trainer bag and save valid")
	print("CAVE_MAX_SOUP_PLAYER_ENTRY ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
