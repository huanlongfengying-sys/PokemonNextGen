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
		["NORMAL","RATTATA","TACKLE"],["FIGHTING","HITMONCHAN","VACUUMWAVE"],["FLYING","PIDGEY","GUST"],
		["POISON","WEEZING","SMOG"],["GROUND","CUBONE","MUDSLAP"],["ROCK","GEODUDE","ROCKTHROW"],
		["BUG","VENONAT","BUGBUZZ"],["GHOST","GASTLY","SHADOWBALL"],["STEEL","BLASTOISE","FLASHCANNON"],
		["FIRE","CHARMANDER","EMBER"],["WATER","SQUIRTLE","WATERGUN"],["GRASS","EXEGGUTOR","SEEDBOMB"],
		["ELECTRIC","PIKACHU","THUNDERSHOCK"],["PSYCHIC","DROWZEE","CONFUSION"],["ICE","VAPOREON","AURORABEAM"],
		["DRAGON","CHARMANDER","DRAGONBREATH"],["DARK","GASTLY","DARKPULSE"],["FAIRY","CLEFAIRY","MOONBLAST"]]
	for kind in (["z_move","dynamax"] if "--all" in OS.get_cmdline_user_args() else ["dynamax"]):
		for row in cases:
			if "--ghost-only" in OS.get_cmdline_user_args() and row[0]!="GHOST":continue
			if not g.apply_snapshot(baseline):
				check(false,"baseline restoration");result();return
			w=g.ecology
			var pair:=actors(w,cells,row[1],owner)
			if pair.is_empty():check(false,kind+" "+row[0]+" actor admission");continue
			var uid:String=pair[0];var foe:String=pair[1]
			var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
			var bag=w.Trainer.bag(w,owner)
			if kind=="z_move":
				var crystal:String=""
				for id in Special.ZData.CRYSTALS:
					var rule:Dictionary=Special.ZData.CRYSTALS[id]
					if rule.type==row[0] and not rule.has("users"):crystal=id;break
				bag.add("ZRING");bag.add(crystal)
			else:bag.add("DYNAMAXBANDS")
			w.trainers[owner].bag=bag.snapshot()
			var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
			w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
			if not w.Realtime.Group.start(w,[uid,foe],true,[edge]):
				check(false,kind+" "+row[0]+" encounter");continue
			var sid:String=w.duel_of(uid)
			if kind=="dynamax":
				var start:Dictionary=g.trainer_battle_action("dynamax","","","always",uid)
				if not start.ok:
					print("MAX_ADMISSION ",row," ",start);check(false,kind+" "+row[0]+" activation");continue
			var order:Dictionary=g.trainer_battle_action("z_move" if kind=="z_move" else "move",row[2],foe,"always",uid)
			if not order.ok:
				print("ORDER ",row," ",order);check(false,kind+" "+row[0]+" native order");continue
			var receipt:Dictionary={}
			for tick in range(900):
				if not w.duels.has(sid):break
				w.advance_realtime(w.Motor.DT)
				for e in w.events:
					if e.kind=="battle_action" and e.uid==uid and e.data.get("session")==sid and e.data.get("move")==row[2] and e.data.has("z_conversion" if kind=="z_move" else "max_conversion"):
						receipt=e.data;break
				if not receipt.is_empty():break
			var conversion:Dictionary=receipt.get("z_conversion" if kind=="z_move" else "max_conversion",{})
			var damage:int=maxi(int(receipt.get("damage",0)),int(receipt.get("area_damage",0)))
			var hit:bool=damage>0 and conversion.get("type")==row[0] and conversion.get("power",0)>0
			check(hit,kind+" "+row[0]+" actual "+row[2]+" "+str(damage))
			if kind=="dynamax" and hit:
				var effects:Array=w.events.filter(func(e):return e.kind=="dynamax_effect_applied" and e.uid==uid and e.data.serial==receipt.serial)
				check(effects.size()==1 and Special.valid_max_effect(effects[0].data) and (effects[0].data.has("field") or not effects[0].data.changes.is_empty()),"native Max effect "+row[0])
			if hit:check(g.apply_snapshot(g.snapshot()),kind+" "+row[0]+" actual receipt reload")
	# Different Z status effects use existing field ownership and actual release.
	for row in ([] if "--ghost-only" in OS.get_cmdline_user_args() else [["PIDGEY","TAILWIND","FLYINIUMZ","FOCUSENERGY"],["GENGAR","DESTINYBOND","GHOSTIUMZ","FOLLOWME"]]):
		if not g.apply_snapshot(baseline):check(false,"status baseline");break
		w=g.ecology
		var pair:=actors(w,cells,row[0],owner)
		if pair.is_empty():check(false,"status actor "+row[0]);continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid];var bag=w.Trainer.bag(w,owner)
		bag.add("ZRING");bag.add(row[2]);w.trainers[owner].bag=bag.snapshot()
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		if not w.Realtime.Group.start(w,[uid,foe],true,[edge]):check(false,"status encounter "+row[0]);continue
		var sid:String=w.duel_of(uid)
		var order:Dictionary=g.trainer_battle_action("z_move",row[1],foe,"always",uid)
		check(order.ok,"status Z order "+row[1])
		var released:Dictionary={}
		for tick in range(600):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.kind=="z_power_released" and e.uid==uid and e.data.session==sid:released=e.data;break
			if not released.is_empty():break
		var field:Dictionary=released.get("field",{})
		check(field.get("move")==row[3] and w.duels.has(sid) and w.Realtime.Program.EnvironmentSkill.active(w.duels[sid],w.Realtime.Program.EnvironmentSkill.condition_key(field))==field,"actual Z status field "+row[1])
		check(g.apply_snapshot(g.snapshot()),"status field reload "+row[1])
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
		foe=w.spawn("CATERPIE",at,"FEMALE")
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
