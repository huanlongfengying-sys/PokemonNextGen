extends "res://tools/qa_ecology_skill_capability112.gd"
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
func new_model()->Model:
	var w:=super.new_model()
	w.configure_kanto_test_profile(false)
	w.environment_enabled=true
	return w
func run()->void:
	for row in [["MEW","PSYCHIC","MEWNIUMZ","GENESISSUPERNOVA"],["SNORLAX","GIGAIMPACT","SNORLIUMZ","PULVERIZINGPANCAKE"],["MAGIKARP","SPLASH","NORMALIUMZ","Z-SPLASH"],["SQUIRTLE","PROTECT","NORMALIUMZ","Z-PROTECT"],["WEEDLE","STRINGSHOT","BUGINIUMZ","Z-STRINGSHOT"],["ABRA","TELEPORT","NORMALIUMZ","Z-TELEPORT"]]:
		if not OS.get_cmdline_user_args().is_empty() and row[0] not in OS.get_cmdline_user_args():continue
		var w:=new_model()
		w.setup(20261203)
		w.minute=420
		var owner:String=w.Trainer.PLAYER
		if not w.trainers.has(owner):w.Trainer.register(w,owner,10)
		var uid:=""
		var foe:=""
		var stand_at:=Vector2i(-1,-1)
		var cells:Array=[]
		for y in range(3,w.map_height-3):
			for x in range(3,w.map_width-3):
				var t:=Vector2i(x,y)
				if w.walkable(t) and w.resource_at(t)=="" and w.SpatialMotion.player_clear(w,t,t):cells.append(t)
		for t:Vector2i in cells:
			if row[0]=="MAGIKARP":continue
			uid=w.spawn(row[0],t,"GENDERLESS" if row[0]=="MEW" else "MALE")
			if uid!="":
				stand_at=t
				break
		if row[0]=="MAGIKARP":
			for k in w.water_cells:
				var t:Vector2i=w.pos(w.water_cells[k])
				uid=w.spawn("MAGIKARP",t,"MALE")
				if uid!="":stand_at=t;break
		if uid=="":
			check(false,"native isolated "+row[0]);continue
		for t:Vector2i in cells:
			if w.distance(t,stand_at)<2 or w.distance(t,stand_at)>3 or w.region_id(t)!=w.region_id(stand_at):continue
			if not w.Habitat.sight_clear(w,Vector3(stand_at.x*32,stand_at.y*32,8),Vector3(t.x*32,t.y*32,8)):continue
			foe=w.spawn("CHANSEY",t,"FEMALE")
			if foe!="":break
		check(foe!="","isolated real opponent "+row[0])
		if foe=="":continue
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		for actor in [a,b]:
			actor.activity="rest";actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.energy=100.0;actor.stress=0;actor.social=20
		a.held_item="";b.held_item=""
		a.relationships[b.uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
		w.Trainer.bind(w,a,owner,"POKEBALL",false)
		a.relationships[owner]={"affinity":95,"trust":95,"contact_minutes":300,"last_contact":w.minute}
		w.individual.update_level(a,55);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
		w.individual.update_level(b,75);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
		var unit=w.individual.unit(a)
		if not a.moves.any(func(x):return x.id==row[1]):
			unit.learn_move(row[1],0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
		var bag=w.Trainer.bag(w,owner)
		check(bag.add("ZRING") and bag.add(row[2]),"canonical ring and crystal "+row[2]);w.trainers[owner].bag=bag.snapshot()
		var src:=Vector2i(-1,-1)
		for t:Vector2i in cells:
			if w.distance(t,stand_at)<2 or w.distance(t,stand_at)>5 or w.distance(t,w.pos(b.cell))>6:continue
			if w.Realtime.Command.hear(w,owner,t,a) and w.Realtime.Command.source_at(w,t,b).x>=0:src=t;break
		check(src.x>=0,"legal command position "+row[0])
		if src.x<0:continue
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		var started:bool=w.Realtime.Group.start(w,[uid,foe],true,[edge])
		check(started,"native isolated hostile encounter "+row[0])
		if not started:continue
		var sid:String=w.duel_of(uid)
		check(w.duels.has(sid) and w.duels[sid].phase=="realtime","actual realtime session "+row[0])
		if not w.duels.has(sid) or w.duels[sid].phase!="realtime":continue
		var session:Dictionary=w.duels[sid]
		if row[0]=="SQUIRTLE":w.Realtime.Secondary.adjust(session,session.rt.motors[uid],"attack",-2)
		if row[0]=="ABRA":a.hp=maxi(1,int(a.hp*0.5))
		var order:Dictionary=w.Realtime.Command.issue(w,owner,src,uid,"z_move",row[1],foe)
		check(order.ok,"real native Z order "+row[3])
		if not order.ok:print("Z_ORDER ",order);continue
		var proof:Dictionary={};var paid:Dictionary={}
		for tick in range(1200):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.uid==uid and e.kind=="z_power_released" and e.data.conversion.move==row[3]:paid=e.data
				if e.uid==uid and e.kind=="z_power_settled" and e.data.conversion.move==row[3]:proof=e.data
			if not proof.is_empty():break
		check(not paid.is_empty(),"real paid release "+row[3])
		check(not proof.is_empty(),"real terminal "+row[3])
		print("Z_REMAINING ",row[3]," ",paid," ",proof)
		if proof.is_empty():continue
		match row[0]:
			"MEW":
				check(proof.damage>0 and proof.get("field",{}).get("move")=="PSYCHICTERRAIN","Genesis Supernova damage and field")
			"SNORLAX":
				check(proof.damage>0,"Pulverizing Pancake damage")
			"MAGIKARP":
				check(paid.changes.any(func(x):return x.axis=="attack" and x.delta==3),"Splash +3")
			"SQUIRTLE":
				check(paid.get("stage_reset",{}).get("after",{}).get("ATTACK",-1)==0,"Protect removes negative stage")
			"WEEDLE":
				check(not paid.changes.is_empty(),"String Shot Z boost")
			"ABRA":
				check(paid.get("heal",{}).get("after",0)==w.Vitals.maximum(a),"Teleport Z heal")
		if row[0]!="SQUIRTLE" and row[0]!="ABRA":
			var restored:=clone(w)
			check(restored!=null,"isolated native snapshot "+row[3])
		if w.duels.has(sid):
			var again:Dictionary=w.Realtime.Command.issue(w,owner,src,uid,"z_move",row[1],foe)
			check(not again.ok,"one Z per trainer battle")
	print("Z_NATIVE_REMAINING ",checks-failures.size(),"/",checks)
	quit(0 if failures.is_empty() else 1)
