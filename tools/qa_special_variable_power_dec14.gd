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
	var cases:Array=[
		["PIKACHU","ELECTROBALL","ELECTRIUMZ",160,130,"ELECTRIC"],
		["BULBASAUR","GRASSKNOT","GRASSIUMZ",160,130,"GRASS"],
		["DROWZEE","STOREDPOWER","PSYCHIUMZ",160,130,"PSYCHIC"],
		["SQUIRTLE","BRINE","WATERIUMZ",120,120,"WATER"],
		["RATTATA","ASSURANCE","DARKINIUMZ",120,110,"DARK"]]
	for kind in (["dynamax"] if "--max-only" in OS.get_cmdline_user_args() else ["z_move","dynamax"]):
		for row in cases:
			if not OS.get_cmdline_user_args().is_empty() and row[0] not in OS.get_cmdline_user_args():continue
			if not g.apply_snapshot(baseline):check(false,"baseline");result();return
			w=g.ecology
			var pair:=actors(w,cells,row[0],owner)
			check(not pair.is_empty(),"native pair "+row[0])
			if pair.is_empty():continue
			var uid:String=pair[0];var foe:String=pair[1]
			var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
			if not a.moves.any(func(x):return x.id==row[1]):
				var u=w.individual.unit(a)
				u.learn_move(row[1],0 if a.moves.size()>=4 else -1)
				a.merge(u.state,true)
			var bag=w.Trainer.bag(w,owner)
			if kind=="z_move":bag.add("ZRING");bag.add(row[2])
			else:bag.add("DYNAMAXBANDS")
			w.trainers[owner].bag=bag.snapshot()
			var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
			w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
			check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native encounter "+row[1])
			var sid:String=w.duel_of(uid)
			if not w.duels.has(sid):continue
			var p:Dictionary=w.Realtime.Program.native_recipe(w,row[1])
			if kind=="dynamax":
				var start:Dictionary=g.trainer_battle_action("dynamax","","","always",uid)
				check(start.ok,"native Max activation "+row[1])
				if not start.ok:print(start);continue
				check(Special.max_move(w,a,p).get("power")==row[4],"pinned Max power "+row[1])
			else:check(Special.z_definition(w,a,p,row[2]).get("power")==row[3],"pinned Z power "+row[1])
			var order:Dictionary=g.trainer_battle_action("z_move" if kind=="z_move" else "move",row[1],foe,"always",uid)
			check(order.ok,"actual order "+kind+" "+row[1])
			if not order.ok:print(order);continue
			var receipt:Dictionary={}
			var conversion_key:String="z_conversion" if kind=="z_move" else "max_conversion"
			for tick in range(900):
				if not w.duels.has(sid):break
				w.advance_realtime(w.Motor.DT)
				for e in w.events:
					if e.kind=="battle_action" and e.uid==uid and e.data.get("session")==sid and e.data.get("move")==row[1] and e.data.has(conversion_key):
						receipt=e.data;break
				if not receipt.is_empty():break
			var conversion:Dictionary=receipt.get(conversion_key,{})
			var damage:int=maxi(int(receipt.get("damage",0)),int(receipt.get("area_damage",0)))
			print("POWER_NATIVE ",row[1]," ",kind," ",conversion," damage ",damage)
			if damage<=0: print("FAILED_NATIVE_TRACE ",w.events.filter(func(e):return e.uid==uid and e.kind in ["battle_action","rt_move_released","dynamax_effect_applied","battle_ended"]).slice(-12))
			check(damage>0 and conversion.get("power")==row[3 if kind=="z_move" else 4] and conversion.get("type")==row[5],"native converted contact "+row[1])
			if kind=="dynamax" and damage>0:
				check(w.events.any(func(e):return e.kind=="dynamax_effect_applied" and e.uid==uid and e.data.serial==receipt.serial),"real secondary Max effect")
			check(g.apply_snapshot(g.snapshot()),"native snapshot "+kind+" "+row[1])
	result()
func actors(w,cells:Array,species:String,owner:String)->Array:
	var uid:="";var chosen:=Vector2i.ZERO
	for at:Vector2i in cells:
		uid=w.spawn(species,at,"MALE")
		if uid!="":chosen=at;break
	if uid=="":return []
	var foe:=""
	for at:Vector2i in cells:
		if w.distance(at,chosen)<2 or w.distance(at,chosen)>4:continue
		foe=w.spawn("CHANSEY",at,"FEMALE")
		if foe!="":break
	if foe=="":return []
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for actor in [a,b]:
		actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
		if actor.held_item!="":actor.held_item=""
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,40 if "--ghost-only" in OS.get_cmdline_user_args() else 60);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,95);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	return [uid,foe]
