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
	for row in [["PIKACHU","THUNDERBOLT","ELECTRIUMZ","GIGAVOLTHAVOC"],["GENGAR","SHADOWBALL","GHOSTIUMZ","NEVERENDINGNIGHTMARE"]]:
		if not g.apply_snapshot(baseline):check(false,"baseline");break
		w=g.ecology
		var pair:=actors(w,cells,row[0],owner,"CHANSEY" if row[0]=="PIKACHU" else "BLASTOISE")
		if pair.is_empty():check(false,"native pair "+row[0]);continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		w.individual.update_level(a,65);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
		if not a.moves.any(func(x):return x.id==row[1]):
			var unit=w.individual.unit(a);unit.learn_move(row[1],0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
		var bag=w.Trainer.bag(w,owner);bag.add("ZRING");bag.add(row[2]);w.trainers[owner].bag=bag.snapshot()
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		if not w.Realtime.Group.start(w,[uid,foe],true,[edge]):check(false,"native group");continue
		var sid:String=w.duel_of(uid)
		check(g.trainer_battle_action("z_move",row[1],foe,"always",uid).ok,"paid Z order "+row[1])
		var receipt:Dictionary={}
		for tick in range(1000):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.kind=="battle_action" and e.uid==uid and e.data.get("z_conversion",{}).get("move")==row[3]:receipt=e.data
			if not receipt.is_empty():break
		check(receipt.get("damage",0)>0,"actual Z contact "+row[3])
		if receipt.get("damage",0)<=0:print("Z_DIAG ",receipt);continue
		check(not receipt.rt.has("secondary") and not receipt.rt.has("status_effect"),"no inherited base secondary "+row[1])
		check(g.apply_snapshot(g.snapshot()),"native Z snapshot "+row[1])
		w=g.ecology
		if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
	result()
func actors(w,cells:Array,species:String,owner:String,target_species:String="CATERPIE")->Array:
	var uid:="";var chosen:=Vector2i.ZERO
	for at:Vector2i in cells:
		uid=w.spawn(species,at,"GENDERLESS" if species=="MEW" else "MALE")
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
	w.individual.update_level(b,55 if target_species=="CHANSEY" else 70);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	return [uid,foe]
