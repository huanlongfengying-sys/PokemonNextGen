extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Items=preload("res://runtime/ecology/ecology_skill_items.gd")
func run()->void:
	bite()
	pair_items("LIFEORB","ROCKYHELMET","TACKLE",["skill_item_reacted:LIFEORB","skill_item_reacted:ROCKYHELMET"])
	pair_items("SHELLBELL","SITRUSBERRY","BITE",["skill_item_reacted:SHELLBELL","skill_item_consumed:SITRUSBERRY"])
	sash()
	print("HELD064_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func learn(w:Model,a:Dictionary,move:String)->bool:
	if move=="TACKLE": return true
	var u=w.individual.unit(a); u.learn_move(move); a.merge(u.state,true)
	return P.configure(w,a,{"base":move,"carrier":P.FORMS[move],"mix":{w.individual.catalog.get_record("moves",move).type:100}})
func prepare(w:Model,a:Dictionary,b:Dictionary)->void:
	for v in [a,b]:
		v.contest.smart=255; v.iv.DEFENSE=31; v.ev.DEFENSE=252; v.sleep_pressure=0
	a.nature="JOLLY"; b.nature="TIMID"
func bite()->void:
	var w:=fixture(); var p:=pair(w); var a:Dictionary=p[0]; var b:Dictionary=p[1]
	prepare(w,a,b)
	a.held_item="SILVERPOWDER"; b.held_item="ORANBERRY"; a.hp=ceili(float(Vitals.maximum(a))*0.85)
	check(learn(w,a,"BUGBITE"),"real learned bug bite")
	var raw:=P.weighted_multiplier(w,a,b,a.skill_research.recipe)
	a.held_item=""
	var base:=P.weighted_multiplier(w,a,b,a.skill_research.recipe)
	a.held_item="SILVERPOWDER"
	check(is_equal_approx(raw,base*1.2),"actual bug share only item modifier")
	var s:=start(w,a,b)
	check(not s.is_empty(),"held items admit real spar")
	if s.is_empty(): return
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if w.events.any(func(e):return e.kind=="skill_item_consumed" and e.data.reason=="bugbite") or not w.duels.has(s.id): break
	var rows:=w.events.filter(func(e):return e.kind=="skill_item_consumed" and e.data.reason=="bugbite")
	check(rows.size()==1 and rows[0].uid==a.uid and rows[0].data.owner==b.uid and b.held_item=="","actual target berry consumed once by bug bite")
	if rows.size()==1: check(rows[0].data.after>=rows[0].data.before,"berry affects actual attacker HP")
	check(clone(w)!=null,"bug bite inventory and hit history restore")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="skill_item_consumed": e.data.hit+=100; break
	check(not Model.new().restore(bad),"forged berry source rejected")
func pair_items(x:String,y:String,move:String,wanted:Array)->void:
	var w:=fixture(); var p:=pair(w); var a:Dictionary=p[0]; var b:Dictionary=p[1]
	prepare(w,a,b); a.held_item=x; b.held_item=y; a.hp=ceili(float(Vitals.maximum(a))*0.85)
	check(learn(w,a,move),move+" native recipe")
	var s:=start(w,a,b); check(not s.is_empty(),x+" / "+y+" accepted")
	if s.is_empty(): return
	# Exercise the actual berry threshold on a real subsequent hit, without
	# assuming the current bite balance will remove half of a full HP bar.
	if y=="SITRUSBERRY":b.hp=floori(float(Vitals.maximum(b))/2.0)+1;b.hp_residual=0.0
	var copy:Model=null
	for i in range(1400):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif w.events.any(func(e):return e.kind in ["skill_item_consumed","skill_item_reacted"]): copy=clone(w)
		if not w.duels.has(s.id): break
	for expected in wanted:
		var got:=w.events.filter(func(e):return e.kind+":"+str(e.data.get("item",""))==expected)
		check(not got.is_empty(),expected+" real item reaction")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,x+" item state deterministic")
func sash()->void:
	var w:=fixture(); var p:=pair(w); var a:Dictionary=p[0]; var b:Dictionary=p[1]
	prepare(w,a,b)
	check(w.individual.update_level(a,80),"actual native level and stat growth")
	a.hp=Vitals.maximum(a); a.iv.ATTACK=31; a.ev.ATTACK=252; a.ev.DEFENSE=0
	b.held_item="FOCUSSASH"; b.iv.DEFENSE=0; b.ev.DEFENSE=0
	b.hp=Vitals.maximum(b)
	check(learn(w,a,"BITE"),"sash attack learned")
	var s:=start(w,a,b); check(not s.is_empty(),"sash spar accepted")
	if s.is_empty(): return
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if w.events.any(func(e):return e.kind=="skill_item_sash") or not w.duels.has(s.id): break
	var rows:=w.events.filter(func(e):return e.kind=="skill_item_sash")
	check(rows.size()==1 and b.hp==1 and b.held_item=="","full HP actual otherwise fatal hit leaves one HP and consumes sash")
	check(clone(w)!=null,"sash post-hit canonical snapshot")
