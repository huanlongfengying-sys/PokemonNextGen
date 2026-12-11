extends "res://tools/qa_formal_rooms_dec09.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	check(w.initialized and w.individual.catalog.has_record("species","HUMAN") and w.Profiles.FAMILY.size()==151,"extension installed without changing original Kanto registry")
	var p:=site(g)
	check(p.x>=0 and stand(g,p),"actual native site")
	if p.x<0:result();return
	var uid:String=w.spawn("HUMAN",p+Vector2i(2,0),"MALE",false,[],true)
	check(uid!="" and w.animals.has(uid),"native human admitted through ordinary species spawn")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid]
	check(w.individual.unit(a).validate(a) and w.Vitals.maximum(a)>0 and w.Profiles.has_part(a,"hand") and w.Profiles.has_part(a,"foot"),"canonical identity stats and body")
	var ball_rules=preload("res://runtime/pokemon_capture.gd")
	check(not ball_rules.compatible_ball(w.individual.species(a),"POKEBALL") and ball_rules.compatible_ball(w.individual.species(a),"HUMANBALL"),"reserved species-specific future ball compatibility")
	check(ball_rules.compatible_ball(w.individual.catalog.get_record("species","PIKACHU"),"POKEBALL"),"ordinary species ball compatibility unchanged")
	check(w.Profiles.asset(a)=="player" and g.ecology_view.animator.texture("player")!=null,"original local human atlas loads")
	g.ecology_view.sync_actors(false);await process_frame
	check(g.ecology_view.actors.has(uid),"actual human native actor rendered")
	var age:int=a.age
	w.tick()
	check(a.age==age+5 and a.hunger>0 and a.alive,"native biology owns human age and needs")
	check(w.spawn("HUMAN",p,"MALE",true)=="" ,"adult-only admission until human reproduction owner")
	var snap:Dictionary=g.snapshot()
	check(g.apply_snapshot(snap) and g.ecology.animals.has(uid) and g.ecology.animals[uid].species_id=="HUMAN","formal snapshot preserves native human identity")
	root.remove_child(g);g.free();result()
