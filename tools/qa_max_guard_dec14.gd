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
	
	if den.is_empty():result();return
	var mouth:Vector2i=w.pos(den.portals[0].surface)
	if not stand(g,mouth) or not g.mountain_portal():check(false,"den setup");result();return
	
	if not g.mountain_portal():check(false,"den exit setup");result();return
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	
	if cells.size()<2:result();return


	var baseline:Dictionary=g.snapshot()
	var success:=false
	for attempt in range(6):
		if attempt>0:
			if not g.apply_snapshot(baseline):break
			w=g.ecology
		var uid:="";var chosen:=Vector2i.ZERO
		for j in range(cells.size()):
			var at:Vector2i=cells[(j+attempt*3)%cells.size()]
			uid=w.spawn("SQUIRTLE",at,"MALE")
			if uid!="":chosen=at;break
		var foe:=""
		for at:Vector2i in cells:
			if w.distance(at,chosen)<2 or w.distance(at,chosen)>4:continue
			foe=w.spawn("CATERPIE",at,"FEMALE")
			if foe!="":break
		if uid=="" or foe=="":continue
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		for actor in [a,b]:
			actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20;actor.held_item=""
		w.Trainer.bind(w,a,owner,"POKEBALL",false)
		a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
		w.individual.update_level(a,30);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
		w.individual.update_level(b,30);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
		var bag=w.Trainer.bag(w,owner);bag.add("DYNAMAXBANDS");w.trainers[owner].bag=bag.snapshot()
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		if not w.Realtime.Group.start(w,[uid,foe],true,[edge]):continue
		var sid:String=w.duel_of(uid)
		var start:Dictionary=g.trainer_battle_action("dynamax","","","always",uid)
		if not start.ok:print("MAX_GUARD_SETUP ",start);continue
		var order:Dictionary=g.trainer_battle_action("move","PROTECT",foe,"always",uid)
		if not order.ok:print("MAX_GUARD_ORDER ",order);continue
		var receipt:Dictionary={}
		for tick in range(600):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.kind=="battle_action" and e.uid==uid and e.data.get("max_conversion",{}).get("move")=="MAXGUARD":receipt=e.data;break
			if not receipt.is_empty():break
			if w.duels.has(sid):
				var m:Dictionary=w.duels[sid].rt.motors[uid]
				if m.phase=="ready" and not m.has("trainer_order") and Special.state(w,a).get("kind")=="dynamax":
					g.trainer_battle_action("move","PROTECT",foe,"always",uid)
		if receipt.is_empty():print("NO_INTERCEPT ",attempt);continue
		check(start.ok and order.ok,"real player Max Guard order")
		check(receipt.effect=="defense" and receipt.rt.reason=="intercept" and receipt.rt.has("guard"),"paid native guard intercept")
		var blocked:Array=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==foe and e.data.get("rt",{}).get("guard",{})==receipt.rt.guard)
		check(blocked.size()==1 and blocked[0].data.damage==0,"same incoming attack blocked")
		check(receipt.max_conversion.power==0 and receipt.max_conversion.base=="PROTECT","actual Max Guard conversion")
		check(Special.max_count(w.duels[sid],uid)>0,"real action limit consumed")
		check(g.apply_snapshot(g.snapshot()),"Max Guard native history restored")
		success=true;break
	check(success,"at least one true interception")
	result()
