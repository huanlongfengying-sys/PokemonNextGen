extends "res://tools/qa_formal_wild_end.gd"
const H=preload("res://runtime/ecology/ecology_human_skill.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	check(H.valid(P,g.player_skills),"default human skill state valid")
	var a:=H.projection(g.player_skills,g.player_survival)
	var punch:=H.basic(P,"hand");var kick:=H.basic(P,"foot")
	check(not punch.is_empty() and not kick.is_empty() and P.knows(w,a,punch) and P.knows(w,a,kick),"same compiler accepts anatomical fist and foot")
	var fire:=punch.duplicate(true);fire.mix={"FIRE":100}
	check(not P.knows(w,a,fire),"human cannot generate arbitrary fire")
	var aura:=P.compile({"carrier":"ball","mix":{"FIGHTING":100}})
	check(not P.knows(w,a,aura),"untrained aura not permitted")
	var heavy:=punch.duplicate(true);heavy.output=600;heavy.brace=60
	check(not H.ready(P,a,heavy),"advanced over-budget stage denied")
	g.human_skill_button.pressed.emit();await process_frame
	var ed=g.human_editor
	check(is_instance_valid(ed) and ed.visible and ed.actor.human_skill_actor,"actual self research button opens shared editor")
	if is_instance_valid(ed):
		ed.set_recipe(punch);ed.quick_sync();ed.refresh()
		check(not ed.get_ok_button().disabled and ed.draft()==punch,"human draft is selectable")
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://qa_reports/human_skill_editor_dec09.png")
		ed.get_ok_button().pressed.emit()
		for i in range(8):
			if g.human_pending.is_empty():break
			await process_frame
		check(g.player_skills.get("skill_research",{}).get("recipe",{})==punch,"actual confirm saves player research")
		ed.hide()
	var pos:=Vector2i(-1,-1)
	var stand:=Vector2i(-1,-1)
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var q:=Vector2i(x,y)
			if not w.inside(q) or not w.walkable(q) or not w.SpatialMotion.landing_clear(w,{"uid":"qa_human","species_id":"CATERPIE","is_egg":false,"size_value":0.5,"attached":""},q):continue
			for d in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]:
				var t:Vector2i=q+d
				if w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(q):pos=q;stand=t;break
			if pos.x>=0:break
		if pos.x>=0:break
	check(pos.x>=0,"legal adjacent target site")
	if pos.x<0:result();return
	var id:String=w.spawn("CATERPIE",pos,"MALE",false,[],true)
	check(id!="","real native target")
	if id=="":result();return
	var b:Dictionary=w.animals[id];b.age=4320;b.stage_age=4320;b.energy=98.0;b.hunger=5.0;b.thirst=5.0;b.sleep_pressure=0.0;b.activity="rest";b.size_value=0.5
	w.individual.update_level(b,6)
	check(g.load_map(w.region_id(stand),stand,2),"player actually enters adjacent legal stand")
	g.ecology_view.sync_actors(false)
	var oldhp:int=b.hp
	var hp:float=g.player_survival.hp
	var old_energy:float=g.player_survival.energy
	await process_frame
	var node:Node2D=g.ecology_view.actors.get(id)
	check(is_instance_valid(node),"native target visible in ecology view")
	var opened:bool=false
	if is_instance_valid(node):
		var screen:Vector2=node.get_global_transform_with_canvas()*Vector2(0,-float(node.get_meta("physical_height",0.0))-8.0)
		opened=g.trainer_context(screen,true)
	check(opened,"native target right-click context opens")
	var punch_index:int=g.trainer_menu_rows.find_custom(func(row):return row.kind=="human" and row.value=="punch") if opened else -1
	check(punch_index>=0,"right-click menu exposes human punch")
	if punch_index>=0:
		g.trainer_menu.id_pressed.emit(punch_index);g.trainer_menu.hide()
	check(g.human_fight.active(),"formal human begins local attack through menu signal")
	for i in range(240):
		if not g.human_fight.active():break
		g.human_fight.step(g,1.0/60.0)
	check(g.player_survival.energy<old_energy,"human cast consumes same survival SP")
	var receipts:Array=w.recent_events("player_skill_result")
	check(not receipts.is_empty() and P.Stamina.valid_cost(receipts.back().data.payment,punch.base),"actual human terminal receipt carries native payment")
	check(b.hp<oldhp,"real physical contact damages native pokemon")
	check(g.player_skills.skill_research.hits==1,"real contact improves player research")
	check(g.player_survival.hp<hp and not w.recent_events("player_opponent_hit").is_empty(),"native target responds with actual paid damage")
	print("HUMAN_DIAG ",JSON.stringify(w.events.filter(func(e):return e.kind.begins_with("player_skill_") or e.kind.begins_with("player_opponent_")).slice(-10)))
	# Independent scenario boundary: the next fixture deliberately resets
	# levels, HP and skills, not a continuation of the actual fight.
	g.human_fight.clear()
	check(not w.has_meta("human_hostile_uid"),"previous isolated fight releases local decision ownership")
	var plan:Dictionary={"mode":"sequence","steps":[{"recipe":punch,"when":"always"},{"recipe":kick,"when":"always"},{"recipe":punch,"when":"always"},{"recipe":kick,"when":"always"}]}
	check(P.plan_allowed(w,H.projection(g.player_skills,g.player_survival),plan),"same behavior tree accepts alternating anatomical actions")
	g.queue_human("chain",plan);g.pump_human()
	check(g.player_skills.get("skill_chain",{})==plan,"actual shared chain saved")
	check(H.valid(P,g.player_skills),"learned recipe and chain state validates")
	# Controlled independent chain fixture: actual enemy, sufficiently high
	# HP, exhausted so the four stages can be observed without interruption.
	w.individual.update_level(b,40);b.hp=w.Vitals.maximum(b);b.energy=0.0;b.hp_residual=0.0
	g.player_survival.energy=100.0;g.player_survival.hp=100.0;g.player_skills.skill_clock=P.Stamina.create()
	var count_before:int=w.recent_events("player_skill_result").size()
	check(g.human_fight.start(g,id,"chain"),"actual chain engagement")
	for i in range(480):
		if not g.human_fight.active():break
		P.Stamina.advance_clock(H.projection(g.player_skills,g.player_survival),1)
		g.human_fight.step(g,1.0/60.0)
	var stages:Array=w.recent_events("player_skill_result").slice(count_before)
	print("HUMAN_CHAIN ",stages.map(func(e):return [e.data.path,e.data.reason,e.data.damage]))
	check(stages.size()==4 and stages.map(func(e):return e.data.path)==[[0],[1],[2],[3]] and stages.all(func(e):return P.Stamina.valid_cost(e.data.payment,e.data.program.base)),"four actual ordered individually paid stages")
	var local:=H.fresh();var needs:Dictionary=g.Survival.fresh()
	for i in range(5):
		needs.energy=100.0
		check(H.train(local,needs,"aura"),"paid aura practice "+str(i))
		check(not H.train(local,needs,"aura"),"repeat practice waits "+str(i))
		local.practice_wait=0
	check(P.knows(w,H.projection(local,needs),aura),"trained aura uses canonical ball recipe")
	check(H.valid(P,local),"trained capability state validates")
	# Controlled learned profile for real cast tests; no player save is used.
	for talent in ["psychic","viridian"]:
		for i in range(5):
			needs.energy=100.0;needs.hunger=0.0;needs.thirst=0.0;local.practice_wait=0
			H.train(local,needs,talent)
	var psi:=P.compile({"carrier":"line","mix":{"PSYCHIC":100}})
	var heal:=P.compile({"carrier":"self_heal","mix":{"GRASS":100}})
	check(P.knows(w,H.projection(local,needs),psi) and P.knows(w,H.projection(local,needs),heal),"learned psychic and recovery forms")
	var normal_state:Dictionary=g.player_skills
	g.player_skills=local
	g.player_survival.energy=100.0;g.player_survival.hp=40.0;g.player_survival.hunger=0.0;g.player_survival.thirst=0.0
	check(H.configure(P,g.player_skills,g.player_survival,heal) and g.human_fight.start(g,"","recipe"),"actual recovery recipe starts")
	for i in range(90):
		if not g.human_fight.active():break
		g.human_fight.step(g,1.0/60.0)
	check(g.player_survival.hp>40 and g.player_survival.energy<100 and local.skill_research.hits==1,"recovery consumes real stamina and heals actual player")
	g.player_survival.energy=100.0;g.player_skills.skill_clock=P.Stamina.create()
	check(H.configure(P,g.player_skills,g.player_survival,aura),"actual aura recipe configured")
	oldhp=b.hp
	check(g.human_fight.start(g,id,"recipe"),"actual ranged aura attack")
	var captured:=false
	for i in range(180):
		if not g.human_fight.active():break
		g.human_fight.step(g,1.0/60.0)
		if not captured and is_instance_valid(g.human_fight.cast.get("visual")):
			captured=true
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://qa_reports/human_skill_aura_dec09.png")
	check(b.hp<oldhp and local.skill_research.hits==1 and captured,"actual aura uses native swept carrier and visual")
	check(H.valid(P,local),"all trained capability and actual records valid")
	g.player_skills=normal_state
	check(clone(w)!=null,"ecology snapshot roundtrip after human combat")
	var snapshot:Dictionary=g.snapshot()
	check(snapshot.player_skills==g.player_skills and H.valid(P,snapshot.player_skills),"formal save envelope stores skill state")
	var invalid:=snapshot.duplicate(true);invalid.player_skills.talents={"aura":999}
	check(not g.apply_snapshot(invalid),"bad ability save rejected")
	if DisplayServer.get_name()!="headless":
		g.refresh_player_hud(1.0);await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/human_skill_hud_dec09.png")
	root.remove_child(g);g.free();result()
