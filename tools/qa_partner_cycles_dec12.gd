extends "res://tools/qa_partner_cont_dec12.gd"
func duel(w,a:Dictionary,b:Dictionary)->Dictionary:
	var owner:String=w.Trainer.PLAYER
	w.Trainer.register(w,owner,10)
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	friendly(a,b,w)
	a.direction=6 if w.pos(a.cell).x<w.pos(b.cell).x else 4
	b.direction=4 if a.direction==6 else 6
	if not Combat.start(w,a.uid,b.uid,false,owner):return {}
	var sid:String=w.duel_of(a.uid)
	for i in range(600):
		if not w.duels.has(sid) or w.duels[sid].phase=="realtime":break
		w.advance_realtime(Motor.DT)
	return w.duels.get(sid,{})
func contact(w,s:Dictionary,a:Dictionary,field:String="")->Dictionary:
	for i in range(480):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.rt.reason=="contact" and (field=="" or e.data.rt.has(field)):return e.data
	return {}
func berries()->void:
	var w:=fresh();var a:=make(w,point(w),"EXEGGCUTE","HARVEST","ABSORB")
	w.minute=720
	a.held_item="CHERIBERRY";a.status="PARALYSIS";a.status_turns=6
	RT.Items.tick(w,a)
	check(a.held_item=="" and a.status=="NONE" and w.recent_events("skill_item_consumed").size()==1,"native item scheduler consumes real berry")
	var c:=clone(w)
	check(c!=null and c.animals[a.uid].held_berry_memory.item=="CHERIBERRY","consumed berry memory survives canonical load")
	if c==null:return
	w=c;a=w.animals[a.uid]
	var got:=false
	for i in range(12):
		w.minute+=15;RT.Items.tick(w,a)
		if a.held_item=="CHERIBERRY":got=true;break
	check(got and w.recent_events("ability_harvest").size()==1,"periodic harvest returns actual consumed berry")
	check(clone(w)!=null,"harvest proof restores")
	if not got:return
	a.status="PARALYSIS";a.status_turns=6
	RT.Items.tick(w,a)
	check(a.held_item=="" and a.status=="NONE","recovered berry can be consumed again")
	for i in range(12):
		w.minute+=15;RT.Items.tick(w,a)
		if a.held_item!="":break
	check(a.held_item=="CHERIBERRY" and w.recent_events("ability_harvest").size()==2 and clone(w)!=null,"second legitimate consumption permits second recovery")
	RT.Items.write_held(w,a,"")
	check(not RT.Items.harvest(w,a),"removal without consumption cannot replay harvest")
func force()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"NIDOQUEEN","SHEERFORCE","POISONSTING")
	var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","IMMUNITY","TACKLE")
	b.ability="THICKFAT";b.nature="BRAVE";b.contest.smart=0
	var recipe:Dictionary=RT.Program.compile({"base":"POISONSTING","carrier":"line","mix":{"POISON":100},"payload":[{"kind":"damage","share":70},{"kind":"status","technique":"CAPABILITY_POISON","share":30}]})
	print("FORCE_CONFIG ",JSON.stringify({"recipe":recipe,"profile":RT.Program.Capability.profile_for(a,w),"knows":RT.Program.knows(w,a,recipe)}))
	check(not recipe.is_empty() and RT.Program.configure(w,a,recipe,"grammar"),"legal free poison damage plus status recipe")
	var s:=duel(w,a,b)
	check(not s.is_empty(),"actual Sheer Force battle")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	var d:=contact(w,s,a,"payload_status")
	print("FORCE_TRACE ",JSON.stringify(d))
	check(not d.is_empty() and d.damage>0 and d.rt.payload_status.get("suppressed")=="SHEERFORCE" and not d.rt.payload_status.applied and Stamina.valid_cost(d,d.move),"real paid free skill damage with suppressed status")
	check(clone(w)!=null,"free-skill suppression history restores")
func flash()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"CHARMANDER","BLAZE","EMBER")
	var b:=make(w,p+Vector2i.RIGHT*2,"VULPIX","FLASHFIRE","EMBER")
	b.nature="BRAVE";b.contest.smart=0
	var s:=duel(w,a,b)
	check(not s.is_empty(),"Flash Fire actual battle")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	var hp:int=b.hp
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","EMBER",b.uid).ok,"legal explicit attack against immune target")
	var d:=contact(w,s,a)
	print("FLASH_TRACE ",JSON.stringify({"result":d,"releases":releases(w),"results":results(w)}))
	check(not d.is_empty() and d.effect=="immune" and b.hp==hp and s.rt.motors[b.uid].get("flash_fire",false),"paid flame contact charges target instead of damaging")
	check(is_equal_approx(Ability.element(w,b,a,"FIRE",0.5),1.5),"charged fire multiplier")
	check(clone(w)!=null,"flash charge restores")
	if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
	check(is_equal_approx(Ability.element(w,b,a,"FIRE",0.5),1.0),"charge expires with actual battle")
func escape()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p+Vector2i.RIGHT*2,"CATERPIE","RUNAWAY","TACKLE")
	var b:=make(w,p+Vector2i.RIGHT,"DIGLETT","ARENATRAP","SCRATCH")
	a.iv.SPEED=31;a.ev.SPEED=252;b.nature="BRAVE";b.contest.smart=0
	var s:=duel(w,a,b)
	check(not s.is_empty(),"Run Away versus Arena Trap native battle")
	if s.is_empty():return
	check(not RT.Secondary.escape_locked(w,s,a.uid),"wild trap bypass")
	a.ability="SHIELDDUST"
	check(RT.Secondary.escape_locked(w,s,a.uid),"ordinary grounded actor is trapped at same position")
	a.ability="RUNAWAY"
	RT.Command.bind_direct(w,b.uid)
	var start_pos:=Motor.point(a)
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"tactic","withdraw").ok,"real trainer withdraw tactic")
	for i in range(900):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
	var end_events:=w.recent_events("field_combat_end")
	print("RUNAWAY_TRACE ",JSON.stringify({"distance":Motor.point(a).distance_to(start_pos),"end":end_events}))
	check(w.duel_of(a.uid)=="" and Motor.point(a).distance_to(start_pos)>32 and end_events.any(func(e):return e.data.get("reason")=="runaway"),"physical retreat ends encounter via Run Away")
	check(clone(w)!=null,"retreat aftermath restores")
func additional()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"VULPIX","DROUGHT","WILLOWISP")
	var b:=make(w,p+Vector2i.RIGHT,"TANGELA","LEAFGUARD","ABSORB")
	var s:=duel(w,a,b)
	check(not s.is_empty(),"Leaf Guard native bout")
	if not s.is_empty():
		RT.Command.bind_direct(w,b.uid)
		RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","WILLOWISP",b.uid)
		var d:=contact(w,s,a)
		print("LEAF_TRACE ",JSON.stringify(d))
		check(not d.is_empty() and b.status=="NONE" and d.rt.get("status_effect",{}).get("field_guard",{}).get("kind")=="sun","sun prevents actual new status")
		check(clone(w)!=null,"leaf guard history restores")
	w=fresh();p=point(w)
	a=make(w,p,"CHANSEY","SERENEGRACE","ICEBEAM");b=make(w,p+Vector2i.RIGHT,"SNORLAX","THICKFAT","TACKLE")
	s=duel(w,a,b)
	if not s.is_empty():
		RT.Command.bind_direct(w,b.uid)
		RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","ICEBEAM",b.uid)
		var d:=contact(w,s,a)
		check(not d.is_empty() and d.rt.get("status_effect",{}).get("chance",0)==20 and d.rt.get("status_effect",{}).get("serene_grace",false),"Serene Grace doubles real ice status roll")
		check(clone(w)!=null,"grace history restores")
	else:check(false,"Serene Grace native bout")
	w=fresh();p=point(w)
	a=make(w,p,"CHARMANDER","BLAZE","EMBER");b=make(w,p+Vector2i.RIGHT,"GENGAR","CURSEDBODY","LICK")
	w.continuous_space_enabled=true
	w.Trainer.register(w,w.Trainer.PLAYER,10);w.Trainer.bind(w,a,w.Trainer.PLAYER,"POKEBALL",false)
	friendly(a,b,w)
	s={}
	if Combat.start_spatial(w,a,b,w.Trainer.PLAYER):s=w.duels[w.duel_of(a.uid)]
	if not s.is_empty():
		RT.Command.bind_direct(w,b.uid)
		RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","EMBER",b.uid)
		advance(w,s,600)
		var events:Array=w.recent_events("ability_cursed_body")
		print("CURSED_TRACE ",events)
		check(not events.is_empty(),"Cursed Body on actual hit")
		var copy:=Model.new()
		copy.spatial_motion_enabled=true;copy.realtime_combat_enabled=true;copy.continuous_ground_enabled=true;copy.continuous_space_enabled=true
		copy.individual.load_kanto()
		check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"cursed body restores")
	else:check(false,"Cursed Body native bout")
	w=fresh();p=point(w)
	a=make(w,p,"PORYGON","TRACE","TACKLE");b=make(w,p+Vector2i.RIGHT,"PIKACHU","STATIC","TACKLE")
	if not a.is_empty() and not b.is_empty():
		s=duel(w,a,b)
		check(not s.is_empty() and RT.TransformSkill.ability(a)=="STATIC" and a.ability=="TRACE","Trace copies real opponent without changing inherited ability")
		check(clone(w)!=null,"trace projection restores")
		if not s.is_empty() and w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
		check(RT.TransformSkill.ability(a)=="TRACE","Trace ends on departure")
	else:check(false,"Trace actor spawn")
func reactions()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"PIDGEY","KEENEYE","TACKLE")
	var b:=make(w,p+Vector2i.RIGHT,"JIGGLYPUFF","CUTECHARM","POUND")
	a.gender="MALE"
	var s:=duel(w,a,b)
	if not s.is_empty():
		RT.Command.bind_direct(w,b.uid)
		RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","TACKLE",b.uid)
		advance(w,s,500)
		check(not w.recent_events("ability_cute_charm").is_empty(),"opposite sex contact hit applies native attraction")
		check(clone(w)!=null,"attraction receipt restores")
	else:check(false,"Cute Charm native bout")
	w=fresh();p=point(w)
	a=make(w,p,"VULPIX","FLASHFIRE","TOXIC");b=make(w,p+Vector2i.RIGHT,"KADABRA","SYNCHRONIZE","CONFUSION")
	s=duel(w,a,b)
	if not s.is_empty():
		RT.Command.bind_direct(w,b.uid)
		RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","TOXIC",b.uid)
		var d:=contact(w,s,a)
		print("SYNC_TRACE ",JSON.stringify(d)," ",w.recent_events("ability_synchronize"))
		check(not d.is_empty() and a.status=="TOXIC" and b.status=="TOXIC" and w.recent_events("ability_synchronize").size()==1,"actual paid status reflects without recursion")
		check(clone(w)!=null,"synchronized condition restores")
	else:check(false,"Synchronize native bout")
	w=fresh();p=point(w)
	a=make(w,p,"PIDGEY","KEENEYE","AIRSLASH");b=make(w,p+Vector2i.RIGHT,"MANKEY","ANGERPOINT","SCRATCH")
	s=duel(w,a,b)
	if not s.is_empty():
		RT.Command.bind_direct(w,b.uid)
		RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","AIRSLASH",b.uid)
		advance(w,s,600)
		print("ANGER_TRACE ",w.recent_events("ability_stage"))
		check(clone(w)!=null,"anger point native bout restores")
	else:check(false,"Anger Point native bout")
func costs_and_pickup()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"CHARMANDER","BLAZE","EMBER");var b:=make(w,p+Vector2i.RIGHT*2,"AERODACTYL","PRESSURE","BITE")
	var s:=duel(w,a,b)
	if not s.is_empty():
		RT.Command.bind_direct(w,b.uid)
		RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","EMBER",b.uid)
		var d:=contact(w,s,a)
		var es:Array=w.recent_events("ability_pressure")
		print("PRESSURE_TRACE ",es)
		check(not d.is_empty() and not es.is_empty() and es[0].data.cost==d.stamina_cost and es[0].data.before-es[0].data.after==d.stamina_cost,"real release pays Pressure overhead without increasing carrier energy")
		check(clone(w)!=null,"pressure receipt restores")
	else:check(false,"Pressure native bout")
	w=fresh();p=point(w)
	a=make(w,p,"MEOWTH","PICKUP","BITE");b=make(w,p+Vector2i.RIGHT,"MEOWTH","TECHNICIAN","BITE")
	w.minute=1200
	print("PICKUP_FIXTURE ",JSON.stringify({"a":a.get("uid",""),"b":b.get("uid",""),"a_moves":a.get("moves",[]),"b_moves":b.get("moves",[]),"ready":[RT.native_ready(a),RT.native_ready(b)],"climate":[w.Climate.active(w,a),w.Climate.active(w,b)],"eligible":[Combat.eligible(w,a),Combat.eligible(w,b)],"activities":[a.activity,b.activity],"hp":[a.hp,b.hp],"events":w.events.slice(-4)}))
	s=duel(w,a,b)
	if not s.is_empty():
		RT.Command.bind_direct(w,b.uid)
		RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","BITE",b.uid)
		var d:=contact(w,s,a)
		var at:=w.pos(a.cell)
		# Actual finite berry resource, controlled placement for this
		# transaction fixture, not a natural frequency observation.
		var cell:=at+Vector2i.DOWN
		var rid:String="berry:%d_%d"%[cell.x,cell.y]
		w.add_resource(rid,"berry",cell,w.Entities.Berries.STACK)
		w.resources[rid].stock=1;w.resources[rid].berry_id="ORANBERRY";w.resources[rid].picked_minute=w.minute;w.resources[rid].source="";w.resources[rid].plant_hours=0
		# Controlled offering provenance; the production validator remains intact.
		w.resources[rid].offered_by="fixture:berry_donor";w.resources[rid].offer_owner=w.Trainer.PLAYER
		if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
		check(not d.is_empty() and a.held_item=="ORANBERRY" and w.resources[rid].stock==0,"battle completion picks up actual ground berry")
		check(not Ability.pickup(w,a,s.id),"no repeat pickup while holding item")
		check(clone(w)!=null,"pickup state restores")
	else:check(false,"Pickup native bout")
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or "base" in args:
		berries();force();flash();escape()
	if args.is_empty() or "additional" in args:additional()
	if args.is_empty() or "reactions" in args:reactions()
	if args.is_empty() or "costs" in args:costs_and_pickup()
	print("PARTNER_CYCLES ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
