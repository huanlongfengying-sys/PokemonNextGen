extends "res://tools/qa_human_combat_live_dec09.gd"
func run()->void:
	Engine.max_fps=60
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	var stand:=Vector2i(-1,-1);var point:=Vector2i(-1,-1)
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var p:=Vector2i(x,y)
			for d in w.DIRS:
				var q:Vector2i=p+d*3
				var side:=Vector2i(d.y,d.x)
				if [p,p+d,p+d*2,q,q+side,q-side].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(z)==w.region_id(p)) and w.Habitat.sight_clear(w,Vector3(p.x*32.0,p.y*32.0,8),Vector3(q.x*32.0,q.y*32.0,8)):
					stand=p;point=q;break
			if stand.x>=0:break
		if stand.x>=0:break
	check(stand.x>=0,"real clear ranged lane and side steps")
	if stand.x<0:result();return
	check(g.load_map(w.region_id(stand),stand,2),"actual scene")
	var id:String=w.spawn("RATTATA",point,"MALE",false,[],true)
	check(id!="","native fast opponent")
	if id=="":result();return
	var b:Dictionary=w.animals[id]
	w.individual.update_level(b,40);b.hp=w.Vitals.maximum(b);b.size_value=0.5;b.energy=98.0;b.hunger=0.0;b.thirst=0.0;b.sleep_pressure=0.0;b.activity="rest";b.nature="TIMID"
	# Controlled learned ability fixture. Real launch still consumes SP.
	g.player_skills=g.Human.fresh();g.player_skills.talents.aura=5
	var p:Dictionary=w.Realtime.Program.compile({"carrier":"ball","mix":{"FIGHTING":100}})
	check(g.Human.configure(w.Realtime.Program,g.player_skills,g.player_survival,p),"trained ranged recipe")
	g.player_survival.energy=100.0
	await process_frame
	check(order(g,id,"recipe"),"real ranged menu input")
	var original:Vector2=w.Motor.point(b)
	var deadline:=Time.get_ticks_msec()+8000
	g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
	while Time.get_ticks_msec()<deadline and w.recent_events("player_skill_result").is_empty():
		await process_frame
	g.ecology_clock_enabled=false
	var moves:Array=w.recent_events("player_opponent_evade").filter(func(e):return e.uid==id)
	var actions:Array=w.recent_events("player_skill_result")
	print("EVADE_DIAG ",moves," travel=",w.Motor.point(b).distance_to(original)," results=",actions.map(func(e):return [e.data.reason,e.data.damage]))
	check(moves.size()==1 and w.Realtime.Stamina.valid_cost(moves[0].data.payment,"EVADE"),"one lawful paid dodge")
	check(w.Motor.point(b).distance_to(original)>8.0,"real native side displacement, no scripted immunity")
	check(not actions.is_empty(),"paid ranged attack resolves")
	g.human_fight.clear()
	root.remove_child(g);g.free();result()
