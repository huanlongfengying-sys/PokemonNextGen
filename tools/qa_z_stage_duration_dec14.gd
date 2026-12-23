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


	var pair:=actors(w,cells,"SQUIRTLE",owner,"CHANSEY")
	check(not pair.is_empty(),"native pair")
	if pair.is_empty():result();return
	var uid:String=pair[0];var foe:String=pair[1]
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	learn(w,a,"SHELLSMASH");learn(w,a,"PROTECT");learn(w,b,"GROWL")
	var bag=w.Trainer.bag(w,owner)
	bag.add("ZRING");bag.add("NORMALIUMZ");w.trainers[owner].bag=bag.snapshot()
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native group")
	var sid:String=w.duel_of(uid)
	if not w.duels.has(sid):result();return
	var s:Dictionary=w.duels[sid]
	var m:Dictionary=s.rt.motors[uid]
	check(g.trainer_battle_action("move","SHELLSMASH",foe,"always",uid).ok,"paid Shell Smash command")
	for tick in range(150):
		w.advance_realtime(w.Motor.DT)
		if not w.duels.has(sid):break
		if not m.get("body_boost",{}).is_empty() or w.Realtime.Secondary.stage(s,m,"SPEED")>0:break
	var before:Dictionary=w.Realtime.Secondary.stage_parts(s,m)
	print("BEFORE ",before)
	check(w.Realtime.Secondary.stage_vector(s,m).ATTACK>0 and w.Realtime.Secondary.stage_vector(s,m).DEFENSE<0,"actual mixed positive and negative stages")
	if before.is_empty():result();return
	var old:String=w.get_meta("direct_control_uid","")
	check(w.Realtime.Command.bind_direct(w,foe),"native opponent control")
	var o:Dictionary={}
	for tick in range(100):
		o=w.Realtime.Command.issue_direct(w,foe,"move","GROWL",uid)
		if o.ok:break
		w.advance_realtime(w.Motor.DT)
	check(o.ok,"native Growl order")
	for tick in range(130):
		w.advance_realtime(w.Motor.DT)
		if not w.duels.has(sid) or not m.get("sound_debuff",{}).is_empty():break
	check(not m.get("sound_debuff",{}).is_empty(),"native acoustic debuff")
	w.Realtime.Command.bind_direct(w,old)
	for tick in range(100):
		o=g.trainer_battle_action("z_move","PROTECT",foe,"always",uid)
		if o.ok:break
		w.advance_realtime(w.Motor.DT)
	check(o.ok,"native Z Protect")
	var receipt:Dictionary={}
	for tick in range(180):
		w.advance_realtime(w.Motor.DT)
		for e in w.events:
			if e.uid==uid and e.kind=="z_power_released" and e.data.get("session")==sid:receipt=e.data
		if not receipt.is_empty():break
	check(receipt.has("stage_reset"),"new stage reset witness")
	if not receipt.has("stage_reset"):result();return
	var reset:Dictionary=receipt.stage_reset
	var after:Dictionary=w.Realtime.Secondary.stage_parts(s,m)
	print("RESET ",reset," AFTER ",after)
	check(reset.has("parts") and reset.before.DEFENSE<0 and reset.after.DEFENSE==0,"negative defense cleared")
	check(reset.before.ATTACK>0 and reset.after.ATTACK==reset.before.ATTACK,"positive net attack unchanged")
	check(reset.after.SPEED==reset.before.SPEED and reset.after.SPEED>0,"positive speed unchanged")
	check(after.get("sound_debuff",{})==reset.parts.get("sound_debuff",{}),"unrelated sound timer unchanged")
	for key in reset.parts:
		if after.has(key):check(after[key].until==reset.parts[key].until,"original deadline "+key)
	check(g.apply_snapshot(g.snapshot()),"formal restore of precise deadlines")
	w=g.ecology
	if w.duels.has(sid):
		s=w.duels[sid];m=s.rt.motors[uid]
		check(w.Realtime.Secondary.stage_parts(s,m)==after,"restored components identical")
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
