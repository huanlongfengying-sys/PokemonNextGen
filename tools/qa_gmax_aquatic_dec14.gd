extends "res://tools/qa_formal_buildings_dec09.gd"
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
const X=preload("res://runtime/ecology/ecology_cave_expeditions.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	var owner:String=w.Trainer.PLAYER
	var species:String="KINGLER" if "KINGLER" in OS.get_cmdline_user_args() else "LAPRAS"
	var move:String="BUBBLEBEAM" if species=="KINGLER" else "ICEBEAM"
	var expected:String="GMAXFOAMBURST" if species=="KINGLER" else "GMAXRESONANCE"
	var mouths:Array=[]
	for c in w.caves.values():
		if X.mode(c) not in ["dynamax","adventure"] or c.portals.is_empty():continue
		var mouth:Vector2i=w.pos(c.portals[0].surface)
		var wet:=0
		for y in range(mouth.y-Special.DEN_SURFACE_REACH,mouth.y+Special.DEN_SURFACE_REACH+1):
			for x in range(mouth.x-Special.DEN_SURFACE_REACH,mouth.x+Special.DEN_SURFACE_REACH+1):
				var cell:=Vector2i(x,y)
				if w.region_id(mouth)==w.region_id(cell) and w.distance(mouth,cell)<=Special.DEN_SURFACE_REACH and w.Entities.liquid_at(w,cell):wet+=1
		print("DEN_WATER ",c.id," ",mouth," ",wet)
		if wet<6:continue
		if stand(g,mouth) and g.mountain_portal() and g.mountain_portal():mouths.append(mouth)
	check(not mouths.is_empty(),"real discovered den with water")
	if mouths.is_empty():result();return
	var bank:=Vector2i(-1,-1)
	var uid:=""
	var foe:=""
	var candidate_count:=0
	for value in w.water_cells.values():
		var t:Vector2i=w.pos(value)
		if w.Entities.water_depth(w,t)<1 or not mouths.any(func(m):return w.region_id(t)==w.region_id(m) and w.distance(t,m)<=Special.DEN_SURFACE_REACH):continue
		var broad:=true
		for dy in range(-1,2):
			for dx in range(-1,2):
				if not w.Entities.liquid_at(w,t+Vector2i(dx,dy)):broad=false
		if not broad:continue
		for d in w.DIRS:
			var n:Vector2i=t+d*4
			if not w.Entities.liquid_at(w,n) or w.region_id(t)!=w.region_id(n):continue
			for dy in range(-4,5):
				for dx in range(-4,5):
					var b:=t+Vector2i(dx,dy)
					if not w.inside(b) or not w.walkable(b) or w.region_id(b)!=w.region_id(t) or w.distance(b,n)>7 or w.distance(b,t)<3 or w.distance(b,t)>7 or not w.SpatialMotion.player_clear(w,b,b):continue
					if not [t,n].all(func(z):return w.Habitat.sight_clear(w,Vector3(b.x*32.0,b.y*32.0,16),Vector3(z.x*32.0,z.y*32.0,8.0))):continue
					candidate_count+=1
					# Spawn only using native admission, after a real legal bank is selected.
					if not stand(g,b):continue
					uid=w.spawn(species,t,"MALE")
					if uid=="":continue
					bank=b
					for step in [d*4,d*3,d*5,Vector2i(-d.y,d.x)*4,Vector2i(d.y,-d.x)*4]:
						var dest:Vector2i=t+step
						if not w.Entities.liquid_at(w,dest) or w.distance(b,dest)>7 or w.region_id(dest)!=w.region_id(t):continue
						foe=w.spawn("HORSEA",dest,"FEMALE")
						if foe!="":break
					break
				if uid!="":break
			if uid!="":break
		if uid!="" or candidate_count>=200:break
	print("AQUATIC_CANDIDATES ",candidate_count)
	check(bank.x>=0,"native shoreline")
	check(uid!="" and foe!="","native aquatic species")
	if uid=="" or foe=="":result();return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=100.0;actor.sleep_pressure=0;actor.hunger=5;actor.thirst=5;actor.stress=0;actor.social=20
		a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		b.relationships[a.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	check(w.Trainer.owned(a,owner),"real owner binding")
	a.relationships[owner]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(a,65);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
	w.individual.update_level(b,70);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	var bag=w.Trainer.bag(w,owner);bag.add("DYNAMAXBANDS");bag.add("MAXSOUP");w.trainers[owner].bag=bag.snapshot()
	check(Special.max_soup(w,owner,uid).ok,"actual max soup")
	var unit=w.individual.unit(a)
	if not a.moves.any(func(x):return x.id==move):
		unit.learn_move(move,0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
	var order:Dictionary=g.trainer_battle_action("start","",foe,"always",uid)
	check(order.ok,"native spatial encounter")
	if not order.ok:print("AQUATIC_START ",order," bank=",g.cell," body=",a.cell," foe=",b.cell," source=",w.Realtime.Command.source_at(w,g.cell,a)," target=",w.Realtime.Command.source_at(w,g.cell,b)," owner=",a.get("trainer_id")," cave=",w.cave_player);result();return
	var sid:String=w.duel_of(uid)
	var activation:Dictionary=g.trainer_battle_action("dynamax","","","always",uid)
	print("AQUATIC_GMAX ",activation," point=",w.Motor.point3(w,a)," den=",Special.near_den(w,a))
	check(activation.ok and a.get("special_form_id","")==species+"_900","native aquatic Gmax activation")
	if not activation.ok:result();return
	check(g.apply_snapshot(g.snapshot()),"native aquatic form save")
	w=g.ecology;a=w.animals[uid]
	check(g.trainer_battle_action("move",move,foe,"always",uid).ok,"native aquatic move")
	var receipt:Dictionary={};var effect:Dictionary={}
	for tick in range(1000):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		for e in w.events:
			if e.kind=="battle_action" and e.uid==uid and e.data.get("max_conversion",{}).get("move")==expected:receipt=e.data
			if e.kind=="dynamax_effect_applied" and e.uid==uid and e.data.move==expected:effect=e.data
		if not receipt.is_empty() and not effect.is_empty():break
	check(receipt.get("damage",0)>0,"actual aquatic Gmax hit")
	print("AQUATIC_EFFECT ",effect)
	if receipt.get("damage",0)>0 and w.duels.has(sid):
		if species=="KINGLER":
			check(effect.changes.any(func(x):return x.uid==foe and x.axis=="speed" and x.delta==-2),"actual speed drop")
		else:
			var env=w.Realtime.Program.EnvironmentSkill
			check(effect.has("field") and env.active(w.duels[sid],env.condition_key(effect.field)).get("kind")=="veil","actual aurora veil")
			check(env.screen(w,w.animals[foe],a,false)<1.0 and env.screen(w,w.animals[foe],a,true)<1.0,"veil protects both damage categories")
		check(g.apply_snapshot(g.snapshot()),"actual combat save")
		w=g.ecology;a=w.animals[uid]
	if w.duels.has(sid):w.Combat.finish(w,sid,"interrupted")
	w.advance_realtime(w.Motor.DT)
	check(not a.has("special_form_id") and not a.has("dynamax_scale"),"aquatic reversion")
	result()
