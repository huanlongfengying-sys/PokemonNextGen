extends "res://tools/qa_formal_wild_end.gd"
func order(g,id:String,kind:String)->bool:
	g.ecology_view.sync_actors(false)
	var node:Node2D=g.ecology_view.actors.get(id)
	if not is_instance_valid(node):return false
	var screen:Vector2=node.get_global_transform_with_canvas()*Vector2(0,-float(node.get_meta("physical_height",0.0))-8.0)
	if not g.trainer_context(screen,true):return false
	var i:int=g.trainer_menu_rows.find_custom(func(row):return row.kind=="human" and row.value==kind)
	if i<0:g.trainer_menu.hide();return false
	g.trainer_menu.id_pressed.emit(i);g.trainer_menu.hide();return true
func numbers(g,amount:float,element:String)->int:
	var n:=0
	for parent in [g.actor_layer,g.ecology_view.actor_layer]:
		for node in parent.get_children():
			if node is Label and node.get_meta("damage_amount",-1)==amount and node.get_meta("damage_element","")==element:n+=1
	return n
func run()->void:
	Engine.max_fps=60
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720
	var stand:=Vector2i(-1,-1);var point:=Vector2i(-1,-1);var away:=Vector2i(-1,-1)
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var p:=Vector2i(x,y)
			for d in w.DIRS:
				var q:Vector2i=p+d;var r:Vector2i=p-d
				if [p,q,r].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(z)==w.region_id(p)):
					stand=p;point=q;away=r;break
			if stand.x>=0:break
		if stand.x>=0:break
	check(stand.x>=0,"actual clear arena with retreat cell")
	if stand.x<0:result();return
	check(g.load_map(w.region_id(stand),stand,2),"formal scene loaded at real site")
	var id:String=w.spawn("CATERPIE",point,"MALE",false,[],true)
	check(id!="","native target admitted")
	if id=="":result();return
	var b:Dictionary=w.animals[id]
	w.individual.update_level(b,18);b.hp=w.Vitals.maximum(b);b.size_value=0.5;b.energy=98.0;b.hunger=0.0;b.thirst=0.0;b.sleep_pressure=0.0;b.activity="rest"
	var old:int=b.hp;var player_hp:float=g.player_survival.hp
	await process_frame
	check(order(g,id,"punch"),"real right-click punch")
	var deadline:=Time.get_ticks_msec()+2500
	while g.human_fight.cast.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	check(not g.human_fight.cast.is_empty(),"ordinary frame loop launches paid cast")
	if g.human_fight.cast.is_empty():result();return
	var paid:Dictionary=g.human_fight.cast
	check(not w.HabitatOwner.eligible(w,b,{}) and not w.LiveArchive.can_archive(w,b),"engaged actor protected from both archive paths")
	check(order(g,id,"kick") and g.human_fight.queued=="kick","second actual menu order queues kick")
	var seen_windup:=false;var seen_dash:=false;var num_hit:=false;var num_player:=false;var trace:Dictionary={}
	var phases:Dictionary={}
	deadline=Time.get_ticks_msec()+9000
	g.ecology_clock_enabled=true
	while Time.get_ticks_msec()<deadline:
		await process_frame
		var node:Node2D=g.ecology_view.actors.get(id)
		if is_instance_valid(node):
			var phase:String=node.get_meta("rt_phase","")
			phases[phase]=true
			seen_windup=seen_windup or phase=="windup"
			seen_dash=seen_dash or phase=="dash"
		for e in w.recent_events("hit"):
			if e.uid!=id or e.data.get("attacker")!="human:player":continue
			if numbers(g,e.data.amount,"FIGHTING")>0:
				num_hit=true
				if trace.is_empty():
					trace=e
					if DisplayServer.get_name()!="headless":
						await RenderingServer.frame_post_draw
						root.get_texture().get_image().save_png("res://qa_reports/human_combat_live_hit_dec09.png")
		for e in w.recent_events("player_opponent_hit"):
			if e.uid==id and e.data.amount>0 and numbers(g,e.data.amount,"NORMAL")>0:num_player=true
		if num_hit and num_player and seen_windup and seen_dash and w.recent_events("player_skill_result").size()>=2:break
	g.ecology_clock_enabled=false
	var hits:Array=w.recent_events("hit").filter(func(e):return e.uid==id and e.data.get("attacker")=="human:player")
	var actions:Array=w.recent_events("player_skill_result")
	print("LIVE_DIAG ",phases," hits=",hits.map(func(e):return [e.data.move,e.data.amount])," actions=",actions.map(func(e):return [e.data.program.base,e.data.reason,e.data.damage])," hp=",b.hp," player=",g.player_survival.hp," minute=",w.minute)
	check(actions.size()>=2 and actions[0].data.program.base=="CAPABILITY_PART_HAND" and actions[1].data.program.base=="CAPABILITY_PART_FOOT","queued strike executes separately in actual frame loop")
	check(not hits.is_empty() and b.hp<old and b.get("impact_pain",0)>0,"native damage receipt and injury")
	check(num_hit,"ordinary hit produces one native floating damage number")
	check(seen_windup and seen_dash,"native renderer observes enemy windup and attack phase")
	check(g.player_survival.hp<player_hp and num_player,"actual counter and player floating damage")
	check(w.player_combat_hit(b,paid,5,paid.get("contact_point",Vector2.ZERO))==0,"stale paid cast cannot hit twice")
	if not hits.is_empty():
		var e:Dictionary=hits[0].duplicate(true);e.data.player_contact.payment.stamina_cost+=1
		check(not w.Combat.valid_receipts(w,[e],w.animals,w.totals,w.minute),"forged contact payment rejected")
	# The actor is still hostile. A real keyboard movement must change
	# physical position and cause native pursuit, not a free teleport.
	if g.human_fight.active() and b.hp>0:
		var dir:=away-stand
		var d:int=6 if dir.x>0 else 4 if dir.x<0 else 2 if dir.y>0 else 8
		var original:Vector2=w.Motor.point(b)
		g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
		check(g.request_step(d,true),"actual player moves away during fight")
		deadline=Time.get_ticks_msec()+7000
		while Time.get_ticks_msec()<deadline and w.Motor.point(b).distance_to(original)<8.0:await process_frame
		check(w.recent_events("player_opponent_pursued").any(func(e):return e.uid==id) and w.Motor.point(b).distance_to(original)>=8.0,"enemy actually pursues via native movement")
		g.ecology_clock_enabled=false
	g.human_fight.clear()
	check(not w.has_meta("human_paid_cast") and not w.has_meta("human_combat_motor") and not w.has_meta("human_hostile_uid"),"combat authority and visual state released")
	await process_frame
	check(clone(w)!=null,"native world restores player-origin hit receipts")
	root.remove_child(g);g.free();result()
