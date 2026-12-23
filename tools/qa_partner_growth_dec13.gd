extends "res://tools/qa_partner_cycles_dec12.gd"
func learn(a:Dictionary,w,move:String)->void:
	var unit=w.individual.unit(a)
	unit.learn_move(move);a.merge(unit.state,true)
func prepare(w,a:Dictionary,kind:String,n:int)->void:
	w.Trainer.register(w,w.Trainer.PLAYER,10)
	w.Trainer.bind(w,a,w.Trainer.PLAYER,"POKEBALL",false)
	for i in range(n):
		w.minute+=180
		Partner.note(w,a,w.Trainer.PLAYER,kind,"controlled earned-history fixture")
	a.relationships[w.Trainer.PLAYER]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}
func result_for(w,s:Dictionary,a:Dictionary,move:String,limit:int=500)->Dictionary:
	for i in range(limit):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move and e.data.rt.reason=="contact":return e.data
	return {}
func ready(w,s:Dictionary,a:Dictionary)->void:
	for i in range(120):
		if not w.duels.has(s.id) or s.rt.motors[a.uid].phase=="ready":break
		w.advance_realtime(Motor.DT)
func solar()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"BULBASAUR","OVERGROW","LEECHSEED")
	var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","THICKFAT","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"placement");return
	learn(a,w,"SOLARBEAM");prepare(w,a,"training",10)
	w.individual.update_level(b,35);b.hp=Vitals.maximum(b)
	var s:=duel(w,a,b)
	check(not s.is_empty(),"native solar training bout")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	a.hp-=3
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","LEECHSEED",b.uid).ok,"paid seed intent")
	var d:=result_for(w,s,a,"LEECHSEED")
	check(not d.is_empty(),"native seed contact")
	if d.is_empty():return
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"tactic","defend")
	for i in range(150):
		if not w.duels.has(s.id) or s.rt.motors[a.uid].get("partner_cues",{}).has("seed"):break
		w.advance_realtime(Motor.DT)
	check(s.rt.motors[a.uid].get("partner_cues",{}).has("seed"),"actual seed pulse creates tactical cue")
	print("SOLAR CUE ",JSON.stringify(s.rt.motors[a.uid].get("partner_cues",{})))
	ready(w,s,a)
	print("BEFORE_SOLAR ",s.rt.ticks," ",s.rt.motors[a.uid].phase," ",a.energy)
	var selected:=RT.Program.native_recipe(w,"SOLARBEAM")
	var learned:=Partner.combat_specialties(w,a)
	var offer:=Partner.opportunity(w,s,a,b,s.rt.motors[a.uid],"SOLARBEAM",learned)
	check(not offer.is_empty() and offer.kind=="solar","trained individual recognizes legal follow-up")
	check(Partner.opportunity(w,s,a,b,s.rt.motors[a.uid],"SOLARBEAM",[]).is_empty(),"untrained comparison")
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","SOLARBEAM",b.uid).ok,"real follow-up command")
	var result:=result_for(w,s,a,"SOLARBEAM")
	print("SOLAR_RESULT ",JSON.stringify(result)," ",JSON.stringify(w.recent_events("partner_tactical_followup")))
	check(not result.is_empty() and result.damage>0 and w.recent_events("partner_tactical_followup").size()==1,"actual accelerated paid solar contact")
	check(Partner.opportunity(w,s,a,b,s.rt.motors[a.uid],"SOLARBEAM",learned).is_empty(),"single use per session")
	check(clone(w)!=null,"tactical cue and used state restore")
func provenance()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"BULBASAUR","OVERGROW","TACKLE")
	var b:=make(w,p+Vector2i.RIGHT,"BULBASAUR","CHLOROPHYLL","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"parents");return
	b.gender="MALE";learn(a,w,"LEECHSEED");learn(b,w,"LEECHSEED")
	var uid:String=w.spawn("BULBASAUR",p+Vector2i.RIGHT*2,"FEMALE",true,[a.uid,b.uid],true)
	if uid=="":check(false,"egg placement");return
	var egg:Dictionary=w.animals[uid]
	check(not egg.get("inherited_moves",[]).is_empty(),"native genetic egg move")
	var latent:Array=egg.get("inherited_moves",[]).duplicate()
	check(w.individual.hatch(egg),"controlled native hatch transaction")
	check(egg.get("birth_moves",{}).get("moves",[])==latent and not latent.is_empty(),"inherited origin survives hatch")
	var restored:Dictionary=w.individual.migrate(JSON.parse_string(JSON.stringify(egg)),false)
	check(not restored.is_empty() and restored.get("birth_moves",{}).get("moves",[])==latent,"birth origin survives canonical individual restore")
func run()->void:
	solar();provenance()
	print("PARTNER_GROWTH ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
