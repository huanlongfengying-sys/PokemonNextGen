extends "res://tools/qa_formal_buildings_dec09.gd"
const X=preload("res://runtime/ecology/ecology_cave_expeditions.gd")
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	var owner:String=w.Trainer.PLAYER
	var den:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax":den=c;break
	check(not den.is_empty(),"real dynamax cave location")
	if den.is_empty():result();return
	var mouth:Vector2i=w.pos(den.portals[0].surface)
	check(stand(g,mouth) and g.mountain_portal(),"actual den entrance")
	check(den.get("expedition",{}).get("mode")=="dynamax","native den discovered")
	check(g.mountain_portal(),"actual den exit")
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	check(cells.size()>=2,"legal den battle field")
	if cells.size()<2:result();return
	var uid:String=w.spawn("CHARMANDER",cells[0],"FEMALE")
	var foe:=""
	for at:Vector2i in cells:
		if w.distance(at,cells[0])<2 or w.distance(at,cells[0])>4:continue
		foe=w.spawn("CATERPIE",at,"MALE")
		if foe!="":break
	check(uid!="" and foe!="","native encounter actors")
	if uid=="" or foe=="":result();return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for actor in [a,b]:
		actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,40);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,75);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	var bag=w.Trainer.bag(w,owner)

	check(bag.add("ZRING") and bag.add("FIRIUMZ"),"native ring and crystal")
	w.trainers[owner].bag=bag.snapshot()
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native battle")
	var sid:String=w.duel_of(uid)
	if sid=="":result();return
	var recipe:Dictionary=w.Realtime.Program.native_recipe(w,"EMBER")
	var z:Dictionary=Special.z_choice(w,w.duels[sid],a,owner,recipe)
	check(z.get("move")=="INFERNOOVERDRIVE" and z.get("power")==100,"native 40 power Fire Z conversion")
	var r:Dictionary=g.trainer_battle_action("z_move","EMBER",foe,"always",uid)
	check(r.get("ok",false),"formal trainer Z order")
	if not r.get("ok",false):print(r);result();return
	check(g.apply_snapshot(g.snapshot()),"pending Z order restore")
	w=g.ecology;a=w.animals[uid];b=w.animals[foe]
	var reached:=false
	for tick in range(1200):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="z_power_settled" and e.uid==uid):
			reached=true;break
	check(reached,"paid native Z action settled")
	var hits:Array=w.events.filter(func(e):return e.kind=="z_power_settled" and e.uid==uid)
	print("Z_RECEIPTS ",hits)
	check(hits.size()==1 and hits[0].data.damage>0 and hits[0].data.conversion.power==100,"actual damaging Z hit")
	if w.duels.has(sid):
		check(not g.trainer_battle_action("z_move","EMBER",foe,"always",uid).ok,"second Z rejected")
		check(g.apply_snapshot(g.snapshot()),"used Z in native snapshot")
		w=g.ecology
		if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
	check(w.Trainer.bag(w,owner).quantity("FIRIUMZ")==1,"reusable crystal unchanged")
	check(g.apply_snapshot(g.snapshot()),"finished battle snapshot")
	result()
