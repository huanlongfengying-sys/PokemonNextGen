extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func one(species:String,move:String,element:String)->void:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.bird_family_enabled=true; w.rodent_family_enabled=true; w.caves_enabled=true
	w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.minute=420
	for r in w.resources.values(): r.occupants.clear()
	var p:=point(w); var actors:Array=[]
	for at in [p,p+Vector2i(3,0)]:
		var uid:=w.spawn(species,at,"FEMALE",false,[],true)
		if uid=="": break
		var a:Dictionary=w.animals[uid]
		a.activity="rest"; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.entertainment=45.0; a.social=25.0; a.stress=0.0; a.nature="JOLLY"
		var u=w.individual.unit(a); u.learn_move("TACKLE",0); u.learn_move(move); a.merge(u.state,true)
		actors.append(a)
	check(actors.size()==2,species+" actual native bodies")
	if actors.size()!=2: return
	actors[0].relationships[actors[1].uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}; actors[1].relationships[actors[0].uid]=actors[0].relationships[actors[1].uid].duplicate(true)
	var recipe={"base":move,"carrier":"part_contact","mix":{element:100}}
	for a in actors: check(P.configure(w,a,recipe),move+" actual body permission")
	var s:=start(w,actors[0],actors[1])
	check(not s.is_empty(),move+" real spar")
	if s.is_empty(): return
	for i in range(1440):
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.move==move and e.data.damage>0) or not w.duels.has(s.id): break
	var actual:=results(w).filter(func(e):return e.data.move==move and e.data.damage>0)
	check(not actual.is_empty(),move+" actual local contact")
	if actual.is_empty(): print("LOCAL_DIAG ",move," releases=",releases(w)," results=",results(w)," pos=",Motor.point(actors[0]),"/",Motor.point(actors[1]))
	if not actual.is_empty():
		var d:Dictionary=actual[0].data
		check(RT.BodySkill.valid_contact(w.animals[actual[0].uid],w.animals[d.target],move,Motor.unpack(d.rt.source),Motor.unpack(d.rt.target),d.rt.body) and Stamina.valid_cost(d,move),move+" local geometry and shared payment")
func run()->void:
	one("PIDGEY","PECK","FLYING")
	one("PIDGEY","WINGATTACK","FLYING")
	one("RATTATA","SCRATCH","NORMAL")
	one("RATTATA","IRONTAIL","STEEL")
	print("BODY_SPECIES050_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
