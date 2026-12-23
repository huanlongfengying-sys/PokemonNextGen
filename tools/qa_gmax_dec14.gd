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


	if "BAG" in OS.get_cmdline_user_args():
		var pair:=actors(w,cells,"PIKACHU",owner)
		if pair.is_empty():check(false,"bag actor");result();return
		var uid:String=pair[0]
		var bag=w.Trainer.bag(w,owner);bag.add("MAXSOUP",2);w.trainers[owner].bag=bag.snapshot()
		g.input_enabled=true;g.player_bag_toggle()
		await process_frame
		var view=g.player_bag_view
		if not is_instance_valid(view):check(false,"formal bag opened");result();return
		view.selected="MAXSOUP";view.show_detail()
		check(view.action.visible,"soup action visible")
		view.action.pressed.emit()
		var found:=-1
		for i in range(view.item_targets.item_count):
			var d:Dictionary=view.item_targets.get_item_metadata(i)
			if d.mode=="max_soup" and d.uid==uid:found=i;break
		check(found>=0,"actual party selection")
		if found>=0:view.item_targets.id_pressed.emit(found)
		check(w.animals[uid].get("gigantamax_factor",false) and w.Trainer.bag(w,owner).quantity("MAXSOUP")==1,"formal bag consumes soup and grants factor")
		g.player_bag_close()
		check(g.apply_snapshot(g.snapshot()),"UI transaction native save")
		result();return
	var baseline:Dictionary=g.snapshot()
	var cases:Array=[
		["VENUSAUR","SEEDBOMB","GMAXVINELASH"],["CHARIZARD","EMBER","GMAXWILDFIRE"],["BLASTOISE","WATERGUN","GMAXCANNONADE"],
		["BUTTERFREE","BUGBITE","GMAXBEFUDDLE"],["PIKACHU","THUNDERSHOCK","GMAXVOLTCRASH"],["MACHAMP","LOWSWEEP","GMAXCHISTRIKE"],
		["GENGAR","SHADOWBALL","GMAXTERROR"],["EEVEE","TACKLE","GMAXCUDDLE"],["SNORLAX","TACKLE","GMAXREPLENISH"],["MEOWTH","SCRATCH","GMAXGOLDRUSH"]]
	for row in cases:
		var filter:Array=OS.get_cmdline_user_args()
		if not filter.is_empty() and row[0] not in filter:continue
		if not g.apply_snapshot(baseline):check(false,"baseline");break
		w=g.ecology
		var pair:=actors(w,cells,row[0],owner,"CHANSEY" if row[0] in ["CHARIZARD","BLASTOISE"] else "RHYDON" if row[0]=="GENGAR" else "SNORLAX" if row[0]=="BUTTERFREE" else "CATERPIE")
		if pair.is_empty():check(false,"legal native pair "+row[0]);continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		w.individual.update_level(a,25 if row[0]=="CHARIZARD" else 35);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
		if not a.moves.any(func(x):return x.id==row[1]):
			var unit=w.individual.unit(a)
			unit.learn_move(row[1],0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
		var bag=w.Trainer.bag(w,owner);bag.add("MAXSOUP",2);bag.add("DYNAMAXBANDS")
		if row[0]=="SNORLAX":bag.add("SITRUSBERRY")
		w.trainers[owner].bag=bag.snapshot()
		check(Special.max_soup(w,owner,uid).ok and a.get("gigantamax_factor",false) and w.Trainer.bag(w,owner).quantity("MAXSOUP")==1,"paid soup "+row[0])
		check(g.apply_snapshot(g.snapshot()),"factor save "+row[0])
		w=g.ecology;a=w.animals[uid];b=w.animals[foe]
		if row[0]=="SNORLAX":
			check(w.Trainer.use_party_item(w,owner,uid,"SITRUSBERRY","held").ok,"real held berry")
			a.hp=maxi(1,int(w.Vitals.maximum(a)*0.4));a.hp_residual=0.0
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		if not w.Realtime.Group.start(w,[uid,foe],true,[edge]):check(false,"group start "+row[0]);continue
		var sid:String=w.duel_of(uid)
		if row[0]=="SNORLAX":
			w.Realtime.Items.tick(w,a)
			check(a.held_item=="","native threshold berry consumed")
		var original:Array=[a.uid,a.personal_id,a.species_id,a.ability,a.iv.duplicate(true)]
		var activation:Dictionary=g.trainer_battle_action("dynamax","","","always",uid)
		print("GMAX_ACTIVATE ",row[0]," ",activation)
		check(activation.ok,"player Gmax activation "+row[0])
		if not activation.ok:continue
		check(a.get("special_form_id","")==row[0]+"_900" and a.get("dynamax_scale",0.0)>=1.5,"real form plus enlarged body "+row[0])
		check([a.uid,a.personal_id,a.species_id,w.Realtime.TransformSkill.ability(a,w),a.iv]==original,"same native individual and ability "+row[0])
		check(g.ecology_view.animator.texture(w.Profiles.asset(a))!=null,"decoded original form "+row[0])
		check(g.apply_snapshot(g.snapshot()),"active Gmax native save "+row[0])
		w=g.ecology;a=w.animals[uid];b=w.animals[foe]
		if row[0]=="SNORLAX" and OS.get_environment("NEXTGEN_QA_SEED")!="":w.rng.seed=int(OS.get_environment("NEXTGEN_QA_SEED"))
		check(g.trainer_battle_action("move",row[1],foe,"always",uid).ok,"player native move "+row[1])
		var receipt:Dictionary={};var effect:Dictionary={}
		for tick in range(1000):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.kind=="battle_action" and e.uid==uid and e.data.get("session")==sid and e.data.get("max_conversion",{}).get("move")==row[2]:receipt=e.data
				if e.kind=="dynamax_effect_applied" and e.uid==uid and e.data.session==sid and e.data.move==row[2]:effect=e.data
			if not receipt.is_empty() and not effect.is_empty():break
		var landed:bool=not receipt.is_empty() and maxi(int(receipt.get("damage",0)),int(receipt.get("area_damage",0)))>0
		check(landed,"actual exclusive attack "+row[2])
		if not landed:
			print("FAILED_ACTIONS ",w.events.filter(func(e):return e.uid==uid and e.kind=="battle_action"))
			continue
		print("GMAX_EFFECT ",row[0]," ",effect)
		check(not effect.is_empty() and Special.valid_max_effect(effect),"exclusive effect receipt "+row[2])
		if row[2] in ["GMAXVINELASH","GMAXWILDFIRE","GMAXCANNONADE"]:
			check(w.duels.has(sid) and effect.has("field") and w.Realtime.Program.EnvironmentSkill.active(w.duels[sid],w.Realtime.Program.EnvironmentSkill.condition_key(effect.field))==effect.field,"native field "+row[2])
		elif row[2]!="GMAXREPLENISH":
			check(not effect.get("special",[]).is_empty(),"native target effect "+row[2])
		else:
			check(not effect.get("special",[]).is_empty(),"real consumed berry recovery roll")
			if not effect.get("special",[]).is_empty():
				var r:Dictionary=effect.special[0]
				check(a.held_item==("SITRUSBERRY" if r.applied else "") and r.roll==effect.roll,"actual held slot matches single recovery roll")
				if OS.get_environment("NEXTGEN_QA_SEED")!="":check(r.applied,"actual successful berry recovery")
		check(g.apply_snapshot(g.snapshot()),"exclusive effect native reload "+row[2])
		w=g.ecology;a=w.animals[uid]
		if row[2] in ["GMAXVINELASH","GMAXWILDFIRE","GMAXCANNONADE"]:
			var pulse:Dictionary={}
			for tick in range(90):
				if not w.duels.has(sid):break
				w.advance_realtime(w.Motor.DT)
				for e in w.events:
					if e.kind=="skill_environment_pulse" and e.uid==foe and e.data.get("field",{}).get("move")==row[2]:pulse=e.data
				if not pulse.is_empty():break
			check(not pulse.is_empty() and pulse.before>pulse.after,"actual residual damage "+row[2])
			if not pulse.is_empty():check(g.apply_snapshot(g.snapshot()),"residual native reload "+row[2])
			w=g.ecology;a=w.animals[uid]
		if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
		w.advance_realtime(w.Motor.DT)
		check(not a.has("special_form_id") and not a.has("dynamax_scale") and a.get("gigantamax_factor",false),"native reversion retains factor "+row[0])
		if a.hp>0:check(Special.max_soup(w,owner,uid).ok and not a.has("gigantamax_factor") and w.Trainer.bag(w,owner).quantity("MAXSOUP")==0,"paid soup toggles off "+row[0])
	result()
func actors(w,cells:Array,species:String,owner:String,target_species:String="CATERPIE")->Array:
	var uid:="";var chosen:=Vector2i.ZERO
	for at:Vector2i in cells:
		uid=w.spawn(species,at,"MALE")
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
