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
	if not stand(g,mouth) or not g.mountain_portal() or not g.mountain_portal():check(false,"den discovery setup");result();return
	
	
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	
	if cells.size()<2:result();return


	var baseline:Dictionary=g.snapshot()
	for row in [["SNORLAX","GIGAIMPACT","SNORLIUMZ","PULVERIZINGPANCAKE"],["WEEDLE","STRINGSHOT","BUGINIUMZ","Z-STRINGSHOT"],["PIKACHU","AGILITY","PSYCHIUMZ","Z-AGILITY"],["KOFFING","HAZE","ICIUMZ","Z-HAZE"],["SQUIRTLE","PROTECT","NORMALIUMZ","Z-PROTECT"],["CHANSEY","SOFTBOILED","NORMALIUMZ","Z-SOFTBOILED"]]:
		if not OS.get_cmdline_user_args().is_empty() and row[0] not in OS.get_cmdline_user_args():continue
		if not g.apply_snapshot(baseline):check(false,"baseline");break
		w=g.ecology
		var pair:=actors(w,cells,row[0],owner,"CHANSEY")
		check(not pair.is_empty(),"native pair "+row[0])
		if pair.is_empty():continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		learn(w,a,row[1])
		learn(w,b,"GROWL")
		var bag=w.Trainer.bag(w,owner)
		check(bag.add("ZRING") and bag.add(row[2]),"real bag crystal "+row[2])
		w.trainers[owner].bag=bag.snapshot()
		if row[0] in ["KOFFING","CHANSEY"]:a.hp=maxi(1,int(a.hp*0.5))
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native group "+row[0])
		var sid:String=w.duel_of(uid)
		if not w.duels.has(sid):continue
		if row[0] in ["PIKACHU","SQUIRTLE","CHANSEY"]:
			var old:String=w.get_meta("direct_control_uid","")
			check(w.Realtime.Command.bind_direct(w,foe),"native opponent control")
			var o:Dictionary=w.Realtime.Command.issue_direct(w,foe,"move","GROWL",uid)
			check(o.ok,"actual Growl intent")
			for tick in range(150):
				if not w.duels.has(sid):break
				w.advance_realtime(w.Motor.DT)
				var v:Dictionary=w.duels[sid].rt.motors[uid]
				if not v.get("sound_debuff",{}).is_empty():break
			check(w.duels.has(sid) and not w.duels[sid].rt.motors[uid].get("sound_debuff",{}).is_empty(),"real acoustic debuff")
			w.Realtime.Command.bind_direct(w,old)
		var o:Dictionary=g.trainer_battle_action("z_move",row[1],foe,"always",uid)
		check(o.ok,"actual Z intent "+row[3])
		if not o.ok:print(o);continue
		var paid:Dictionary={};var receipt:Dictionary={}
		for tick in range(800):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.uid!=uid or e.data.get("session")!=sid:continue
				if e.kind=="z_power_released" and e.data.conversion.move==row[3]:paid=e.data
				if e.kind=="z_power_settled" and e.data.conversion.move==row[3]:receipt=e.data
			if not receipt.is_empty():break
		check(not paid.is_empty() and not receipt.is_empty(),"native paid terminal "+row[3])
		print("Z_FORMAL ",row[3]," ",paid," ",receipt)
		if receipt.is_empty():continue
		match row[0]:
			"SNORLAX":check(receipt.damage>0,"Pancake actual contact")
			"WEEDLE":check(paid.changes.any(func(x):return x.axis=="speed" and x.delta==1),"String Shot Z speed")
			"PIKACHU":check(paid.get("stage_reset",{}).get("before",{}).get("ATTACK",0)<0 and paid.stage_reset.after.ATTACK==0,"Z removes real sound debuff")
			"KOFFING":check(paid.get("heal",{}).get("after",0)==w.Vitals.maximum(a) and paid.heal.before<paid.heal.after,"Z full heal")
			"SQUIRTLE":
				check(paid.get("stage_reset",{}).get("before",{}).get("ATTACK",0)<0 and paid.stage_reset.after.ATTACK==0,"Z Protect removes real sound debuff")
				check(w.events.any(func(e):return e.uid==uid and e.kind=="battle_action" and e.data.get("session")==sid and e.data.get("move")=="PROTECT" and e.data.get("rt",{}).get("reason")=="intercept"),"real Protect intercept")
			"CHANSEY":
				check(paid.get("stage_reset",{}).get("before",{}).get("ATTACK",0)<0 and paid.stage_reset.after.ATTACK==0,"Z Soft-Boiled removes real sound debuff")
				check(a.hp>w.Vitals.maximum(a)*0.5,"paid native recovery")
		check(g.apply_snapshot(g.snapshot()),"formal snapshot "+row[3])
		w=g.ecology
		if w.duels.has(sid):
			check(not g.trainer_battle_action("z_move",row[1],foe,"always",uid).ok,"once per battle "+row[3])
			w.Combat.finish(w,sid,"interrupted")
	result()
func learn(w,a:Dictionary,move:String)->void:
	if a.moves.any(func(x):return x.id==move):return
	var u=w.individual.unit(a)
	u.learn_move(move,0 if a.moves.size()>=4 else -1)
	a.merge(u.state,true)
func actors(w,cells:Array,species:String,owner:String,target_species:String="CATERPIE")->Array:
	var uid:="";var chosen:=Vector2i.ZERO
	for at:Vector2i in cells:
		uid=w.spawn(species,at,"GENDERLESS" if species=="MEW" else "FEMALE" if species=="CHANSEY" else "MALE")
		if uid!="":chosen=at;break
	if uid=="":return []
	var foe:=""
	for at:Vector2i in cells:
		if w.distance(at,chosen)<2 or w.distance(at,chosen)>4:continue
		foe=w.spawn(target_species,at,"FEMALE")
		if foe!="":break
	if foe=="":return []
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for actor in [a,b]:
		actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
		if actor.held_item!="":actor.held_item=""
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,35);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,55 if target_species=="CHANSEY" else 95);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	return [uid,foe]
