extends "res://tools/qa_partner_next_dec12.gd"
func fresh()->Model:
	var w:=fixture();w.individual.load_kanto();w.continuous_ground_enabled=true
	return w
func clone(w:Model)->Model:
	var other:=Model.new()
	other.spatial_motion_enabled=true;other.realtime_combat_enabled=w.realtime_combat_enabled;other.continuous_ground_enabled=w.continuous_ground_enabled
	other.individual.load_kanto()
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func friendly(a:Dictionary,b:Dictionary,w)->void:
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
func native_group(w,a:Dictionary,b:Dictionary,c:Dictionary)->Dictionary:
	var edges:Array=[{"source":a.uid,"target":b.uid,"self_intent":true},{"source":c.uid,"target":b.uid,"self_intent":true}]
	for edge in edges:w.event("actor_engagement_intent",edge.source,{"edge":edge.duplicate(true)})
	if not RT.Group.start(w,[a.uid,b.uid,c.uid],true,edges):return {}
	return w.duels[w.duel_of(a.uid)]
func advance(w,s:Dictionary,steps:int)->void:
	for i in range(steps):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
func diagnostics(w:Model)->void:
	var d:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	print("ACTOR_DIAG ",d.animals.values().map(func(a):return [a.species_id,a.ability,a.hp,not w.individual.migrate(a,false).is_empty(),Vitals.valid(a,int(d.minute)),w.Needs.validate(a),w.Realtime.Program.valid_actor(a,int(d.totals.get("battle_serial",0)),int(d.minute))]))
	print("RESTORE_DIAG ",JSON.stringify({"combat":Combat.valid(w,d.duels,d.animals,int(d.minute),int(d.next_duel)),"receipts":Combat.valid_receipts(w,d.events,d.animals,d.totals,int(d.minute)),"group":RT.Group.valid_history(d.duels,d.events),"secondary":RT.Secondary.valid_active(d.duels,d.events),"status":RT.StatusSkill.valid_new_history(w,d.animals,d.events,int(d.minute)),"items":RT.Items.valid_history(w,d.animals,d.events),"commands":d.duels.values().all(func(s):return s.ids.all(func(uid):return RT.Command.valid(w,s,d.animals[uid],s.rt.motors[uid])))}))
func run()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"EKANS","INTIMIDATE","TACKLE")
	var b:=make(w,p+Vector2i.RIGHT,"JIGGLYPUFF","COMPETITIVE","TACKLE")
	if a.is_empty() or b.is_empty():quit(2);return
	friendly(a,b,w);a.direction=6;b.direction=4
	var owner:String=w.Trainer.PLAYER
	w.Trainer.register(w,owner,10);w.Trainer.bind(w,a,owner,"POKEBALL",false)
	check(Combat.start(w,a.uid,b.uid,false,owner),"Intimidate native battle")
	var sid:String=w.duel_of(a.uid)
	for i in range(600):
		if not w.duels.has(sid) or w.duels[sid].phase=="realtime":break
		w.advance_realtime(Motor.DT)
	var s:Dictionary=w.duels.get(sid,{})
	if s.get("phase")=="realtime":
		check(RT.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")==-1 and RT.Secondary.stage(s,s.rt.motors[b.uid],"SPECIAL_ATTACK")==2,"Intimidate triggers Competitive once through native entry")
		check(clone(w)!=null,"entry stages restore")
		advance(w,s,200)
		check(clone(w)!=null,"entry stages with normal fighting restore")
	else:check(false,"entry actual")
	w=fresh();p=point(w)
	a=make(w,p,"DODUO","EARLYBIRD","PECK")
	b=make(w,p+Vector2i.RIGHT*2,"EKANS","SHEDSKIN","TACKLE")
	a.status="SLEEP";a.status_turns=3;b.status="POISON";b.status_turns=12
	RT.StatusSkill.tick(w,a)
	check(a.status_turns==1 and a.status=="SLEEP","Early Bird actual status clock")
	RT.StatusSkill.tick(w,a)
	check(a.status=="NONE","Early Bird wakes after two ticks")
	for i in range(12):
		if b.status=="NONE":break
		RT.StatusSkill.tick(w,b)
	check(not w.recent_events("ability_status_cure").is_empty(),"Shed Skin natural status recovery")
	check(clone(w)!=null,"status ability history restore")
	w=fresh();p=point(w)
	a=make(w,p,"PIKACHU","STATIC","THUNDERSHOCK")
	b=make(w,p+Vector2i.RIGHT*3,"SNORLAX","IMMUNITY","TACKLE")
	var c:=make(w,p+Vector2i.RIGHT,"PIKACHU","LIGHTNINGROD","TACKLE")
	a.direction=6;b.direction=4;c.direction=6
	s=native_group(w,a,b,c)
	check(not s.is_empty(),"actual three-body hostile encounter with allied rod")
	if not s.is_empty():
		RT.Command.bind_direct(w,a.uid)
		check(clone(w)!=null,"group before redirection restores")
		check(RT.Command.issue_direct(w,a.uid,"move","THUNDERSHOCK",b.uid).ok,"legal order at enemy")
		advance(w,s,240)
		var redirected:Array=w.recent_events("combat_ability_redirect")
		var absorbed:Array=w.recent_events("ability_absorb")
		print("ROD_TRACE ",JSON.stringify({"redirects":redirected.size(),"absorbed":absorbed,"releases":releases(w).map(func(e):return [e.uid,e.data.move,e.data.get("redirect",{})]),"results":results(w).map(func(e):return [e.uid,e.data.move,e.data.target,e.data.effect,e.data.rt.reason])}))
		check(not redirected.is_empty() and redirected[0].data.redirect.target==c.uid,"ally redirects enemy-targeted order")
		check(absorbed.any(func(e):return e.uid==c.uid and e.data.source==a.uid),"actual electric trajectory reaches ally and raises special attack")
		diagnostics(w);check(clone(w)!=null,"redirect and absorption history restore")
	w=fresh();p=point(w)
	a=make(w,p,"CHANSEY","HEALER","TACKLE")
	b=make(w,p+Vector2i.RIGHT*3,"SNORLAX","IMMUNITY","TACKLE")
	c=make(w,p+Vector2i.DOWN,"CATERPIE","SHIELDDUST","TACKLE")
	a.direction=2;b.direction=4;c.direction=6
	diagnostics(w)
	check(clone(w)!=null,"healer fixture before group restores")
	s=native_group(w,a,b,c)
	check(not s.is_empty(),"native healer group")
	if not s.is_empty():
		check(clone(w)!=null,"healer group before effects restores")
		c.status="POISON";c.status_turns=12
		b.status="POISON";b.status_turns=12
		advance(w,s,600)
		var cured:Array=w.recent_events("ability_healer")
		print("HEALER_TRACE ",JSON.stringify(cured))
		check(cured.any(func(e):return e.uid==c.uid and e.data.source==a.uid) and not cured.any(func(e):return e.uid==b.uid),"native pulses heal ally, not enemy")
		diagnostics(w);check(clone(w)!=null,"healer history restore")
	# Controlled settlement-gate fixture, separate from the actual fights:
	# ordinary memory eviction cannot unlock the same recent opponent.
	w=fresh();p=point(w)
	a=make(w,p,"PIKACHU","STATIC","TACKLE")
	b=make(w,p+Vector2i.RIGHT,"CATERPIE","SHIELDDUST","TACKLE")
	w.Trainer.register(w,owner,10);w.Trainer.bind(w,a,owner,"POKEBALL",false)
	var partner=preload("res://runtime/ecology/ecology_partner.gd")
	check(partner.earned(w,a,owner,"victory","fixture",b.uid,720),"completed-event gate retains subject")
	var restored:=clone(w)
	check(restored!=null and partner.owner_row(restored.animals[a.uid],owner,"victory").get("subjects",{}).has(b.uid),"subject cooldown survives world restore")
	a.memories.clear();w.minute+=60
	check(not partner.earned(w,a,owner,"victory","fixture replay",b.uid,720) and partner.count(a,owner,"victory")==1,"memory eviction cannot replay recent opponent")
	w.minute+=660
	check(partner.earned(w,a,owner,"victory","fixture later",b.uid,720),"opponent cooldown expires normally")
	print("PARTNER_CONT ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
