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
	check(uid!="" and foe!="","actual status encounter")
	if uid=="" or foe=="":result();return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	prepare(w,a,b,owner)
	var bag=w.Trainer.bag(w,owner)
	check(bag.add("ZRING") and bag.add("NORMALIUMZ") and bag.add("SNORLIUMZ"),"actual imported Z items")
	w.trainers[owner].bag=bag.snapshot()
	var sid:String=begin(w,uid,foe,owner)
	check(sid!="","status native encounter")
	if sid=="":result();return
	check(Special.z_choice(w,w.duels[sid],a,owner,w.Realtime.Program.native_recipe(w,"SMOKESCREEN")).get("boost")=={"evasion":1},"Z Smokescreen rule")
	var order:Dictionary=g.trainer_battle_action("z_move","SMOKESCREEN",foe,"always",uid)
	print("STATUS_ORDER_DIAG ",order," owner ",a.trainer_id," energy ",a.energy," stress ",a.stress," venue ",w.Realtime.Program.venue_permits(w.duels[sid],"SMOKESCREEN")," native cost ",w.Realtime.Stamina.COSTS.has("SMOKESCREEN"))
	check(order.get("ok",false),"actual Z Smokescreen command")
	var reached:bool=advance_to(w,uid,sid)
	check(reached,"Z status terminal settlement")
	if reached and w.duels.has(sid):
		var changes:Array=w.events.filter(func(e):return e.kind=="z_power_released" and e.uid==uid)
		check(changes.size()==1 and changes[0].data.changes.size()==1 and changes[0].data.changes[0].axis=="evasion","paid evasion stage receipt")
		check(w.Realtime.Secondary.stage(w.duels[sid],w.duels[sid].rt.motors[uid],"EVASION")==1.0,"actual Z evasion stage")
		check(g.apply_snapshot(g.snapshot()),"Z status stage restored")
		w=g.ecology
		if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
	else:result();return
	var sn:=""
	for at:Vector2i in cells:
		if w.distance(at,w.pos(w.animals[foe].cell))<2 or w.distance(at,w.pos(w.animals[foe].cell))>4:continue
		sn=w.spawn("SNORLAX",at,"MALE")
		if sn!="":break
	check(sn!="","native Snorlax")
	if sn=="":result();return
	a=w.animals[sn];b=w.animals[foe];prepare(w,a,b,owner)
	w.individual.update_level(a,60);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	sid=begin(w,sn,foe,owner)
	check(sid!="","exclusive native encounter")
	if sid=="":result();return
	var p:Dictionary=w.Realtime.Program.native_recipe(w,"GIGAIMPACT")
	var z:Dictionary=Special.z_choice(w,w.duels[sid],a,owner,p)
	check(z.get("move")=="PULVERIZINGPANCAKE" and z.get("power")==210,"exclusive species crystal move qualification")
	check(Special.z_definition(w,w.animals[uid],p,"SNORLIUMZ").is_empty(),"wrong species rejected")
	check(g.trainer_battle_action("z_move","GIGAIMPACT",foe,"always",sn).get("ok",false),"actual exclusive Z command")
	reached=advance_to(w,sn,sid)
	check(reached,"exclusive paid native settlement")
	var hits:Array=w.events.filter(func(e):return e.kind=="z_power_settled" and e.uid==sn)
	print("EXCLUSIVE_RECEIPTS ",hits)
	check(hits.size()==1 and hits[0].data.damage>0 and hits[0].data.conversion.move=="PULVERIZINGPANCAKE","actual exclusive damaging hit")
	check(g.apply_snapshot(g.snapshot()),"exclusive Z native snapshot")
	result()

func prepare(w,a:Dictionary,b:Dictionary,owner:String)->void:
	for actor in [a,b]:
		actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
		actor.hp=w.Vitals.maximum(actor);actor.hp_residual=0.0
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,40);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,75);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0

func begin(w,uid:String,foe:String,owner:String)->String:
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	return w.duel_of(uid) if w.Realtime.Group.start(w,[uid,foe],true,[edge]) else ""

func advance_to(w,uid:String,sid:String)->bool:
	for tick in range(1200):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="z_power_settled" and e.uid==uid and e.data.session==sid):return true
	return false
