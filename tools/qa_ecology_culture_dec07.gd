extends "res://tools/qa_formal_wild_end.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
func make_actor(w,p:Vector2i)->Dictionary:
	var uid:String=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	a.size_value=0.0;a.nature="JOLLY";a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.entertainment=0.0;a.social=25.0;a.stress=0.0;a.sleep_pressure=0.0
	var u=w.individual.unit(a);u.learn_move("TACKLE",0);u.learn_move("SHADOWBALL");u.learn_move("STRINGSHOT");a.merge(u.state,true)
	return a
func rest(w,a:Dictionary,b:Dictionary,p:Vector2i)->void:
	w.minute=maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0)))+5
	for x in [a,b]:
		x.activity="rest";x.energy=98.0;x.hunger=5.0;x.thirst=5.0;x.sleep_pressure=0.0;x.stress=0.0;x.entertainment=0.0
		x.hp=RT.Vitals.maximum(x);x.hp_residual=0.0
		for key in ["rt_position","rt_walk","rt_space","skill_clock","wound","bleeding"]:x.erase(key)
	a.cell=w.xy(p);b.cell=w.xy(p+Vector2i.RIGHT)
func begin(w,a:Dictionary,b:Dictionary,trainer:String="")->String:
	if not Combat.start(w,a.uid,b.uid,trainer=="",trainer):return ""
	var sid:String=w.duel_of(a.uid)
	for i in range(24):
		Combat.tick(w)
		w.advance_realtime(0.5)
		if not w.duels.has(sid):break
		if w.duels[sid].phase=="realtime":return sid
	return ""

func ready_pair(w,a:Dictionary,b:Dictionary,at:Vector2i)->void:
	w.minute=maxi(w.minute,maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0))))+5
	for x in [a,b]:
		x.activity="rest";x.energy=98.0;x.hunger=5.0;x.thirst=5.0;x.sleep_pressure=0.0;x.stress=0.0;x.entertainment=0.0
		x.hp=RT.Vitals.maximum(x);x.hp_residual=0.0;x.status="NONE"
		x.activity_saturation.exercise=0.0
		for k in ["rt_position","rt_walk","rt_space","skill_clock","ko_recover_at"]:x.erase(k)
		for k in ["wound","bleeding","impact_pain","infection_load"]:x[k]=0.0
	a.cell=w.xy(at);b.cell=w.xy(at+Vector2i.RIGHT)
func teach_rounds(w,a:Dictionary,b:Dictionary,at:Vector2i,recipe:Dictionary)->bool:
	# Both actors use native moves and the real paid battle resolver.
	# Isolated fixture resets only needs/position between demonstrations.
	if not P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}):return false
	for i in range(8):
		ready_pair(w,a,b,at)
		if a.skill_research.hits>=P.MASTERY_HITS:P.equip(w,a,true)
		if not P.mentor_offer(w,b).is_empty():return true
		var sid:=begin(w,a,b)
		if sid=="":print("CULTURE_GATE ",Combat.eligible(w,a,true)," ",Combat.eligible(w,b,true)," ",a.status," ",b.status);return false
		for j in range(1600):
			w.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid):break
			if w.recent_events("battle_action").any(func(e):return e.uid==a.uid and e.data.session==sid and P.same_recipe(e.data.get("program",{}),recipe) and P.demonstrated_damage(e.data,b.uid)):break
		if w.duels.has(sid):Combat.finish(w,sid,"interrupted")
		print("CULTURE_ROUND ",i," hits=",a.skill_research.hits," trials=",a.skill_research.trials)
	ready_pair(w,a,b,at)
	return not P.mentor_offer(w,b).is_empty()
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var at:=Vector2i(-1,-1)
	for y in range(game.cell.y-5,game.cell.y+6):
		for x in range(game.cell.x-5,game.cell.x+6):
			var q:=Vector2i(x,y)
			if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>5:continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.RIGHT+Vector2i.DOWN].all(func(t):return w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(game.cell)):at=q;break
		if at.x>=0:break
	check(at.x>=0,"formal venue")
	if at.x<0:result();return
	var a:=make_actor(w,at);var b:=make_actor(w,at+Vector2i.RIGHT)
	check(not a.is_empty() and not b.is_empty(),"actual native actors")
	if a.is_empty() or b.is_empty():result();return
	for x in [a,b]:w.individual.update_level(x,35)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"payload":[{"kind":"damage","share":100}]}
	check(P.configure(w,a,recipe),"original legal recipe")
	if not a.has("skill_research"):result();return
	check(P.mentor_offer(w,b).is_empty(),"no paid demonstration no learning")
	check(teach_rounds(w,a,b,at,recipe),"teacher earned mastery and two separate paid demonstrations")
	var offer:=P.mentor_offer(w,b)
	check(not offer.is_empty() and offer.mentor==a.uid and offer.sessions.size()>=2,"first genuine offer")
	check(P.mentor_prospect(w,b,a),"mastered compatible teacher eligible for local scheduling")
	if offer.is_empty():result();return
	P.clear_chain(b)
	check(P.wants_research(w,b) and P.prepare_autonomous(w,b,a),"autonomous research chooses actual mentor offer")
	check(P.same_recipe(b.skill_research.recipe,recipe) and b.skill_research.hits==0 and not b.skill_research.equipped,"no copied mastery")
	check(not P.mentor_prospect(w,a,b) and not P.mentor_prospect(w,b,a),"unmastered or already known technique not a teaching prospect")
	a.cell=w.xy(at+Vector2i.DOWN)
	var c:=make_actor(w,at+Vector2i.RIGHT)
	check(not c.is_empty(),"third native actor")
	if c.is_empty():result();return
	w.individual.update_level(c,35)
	b.relationships[c.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};c.relationships[b.uid]=b.relationships[c.uid].duplicate(true)
	check(P.mentor_offer(w,c).is_empty(),"mere species identity cannot transfer skill")
	check(teach_rounds(w,b,c,at,recipe),"student masters through independent actual paid practice")
	offer=P.mentor_offer(w,c)
	check(not offer.is_empty() and offer.mentor==b.uid and offer.sessions.size()>=2,"second generation genuine offer")
	if not offer.is_empty():
		P.clear_chain(c)
		check(P.wants_research(w,c) and P.prepare_autonomous(w,c,b),"autonomous second generation transmission")
		check(c.skill_research.hits==0 and not c.skill_research.equipped,"third actor has recipe not mastery")
		check(clone(w)!=null,"two generations persist in canonical snapshot")
	print("CULTURE_QA ",count-failed,"/",count)
	root.remove_child(game);game.free();result()
