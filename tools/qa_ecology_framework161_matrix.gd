extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
const C=D.Collision.Chemistry
func run()->void:
	var pairs:Array=[
		["FIRE","WATER","EMBER","WATERGUN","steam"],
		["ICE","WATER","ICEBEAM","WATERGUN","ice"],
		["ELECTRIC","WATER","THUNDERSHOCK","WATERGUN","charged_water"],
		["FLYING","POISON","GUST","POISONSTING","toxic_cloud"],
		["FIRE","GRASS","EMBER","ENERGYBALL","smoke"],
		["FLYING","ROCK","GUST","ROCKTHROW","dust"],
		["ELECTRIC","STEEL","THUNDERSHOCK","IRONTAIL","charged_metal"],
		["PSYCHIC","WATER","CONFUSION","WATERGUN","bound_water"]
	]
	for data in pairs: case_of(data)
	# Exact scalar accounting for every rule, independent of caster
	# ordering, including non-dominant product and residual material.
	for rule in C.RULES:
		var left:Dictionary={}; left[rule[0]]=37
		var right:Dictionary={}; right[rule[1]]=61
		var rows:Array=[{"key":"a","units":37,"reaction_enabled":true,"materials":left},{"key":"b","units":61,"reaction_enabled":true,"materials":right}]
		var ch:=C.react(rows)
		rows.reverse()
		var reverse:=C.react(rows)
		check(not ch.is_empty() and norm(ch)==norm(reverse) and C.total(ch.sources.a)==37 and C.total(ch.sources.b)==61,"rule ledger "+rule[0]+"+"+rule[1])
	print("FRAMEWORK161_REACTION_MATRIX_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func case_of(data:Array)->void:
	var w:=fixture()
	if data[1]=="ROCK" and not w.individual.load_kanto():
		check(false,"native expanded Kanto catalog" ); return
	var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0); var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	for row in [[a,c],[b,d]]:
		row[0].relationships[row[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		row[1].relationships[row[0].uid]=row[0].relationships[row[1].uid].duplicate(true)
	for actor in [a,b,c,d]:
		var unit=w.individual.unit(actor); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); actor.merge(unit.state,true)
	for j in range(2):
		var actor:Dictionary=[a,b][j]
		var unit=w.individual.unit(actor); unit.learn_move(data[j+2],0); actor.merge(unit.state,true)
		var sign_now:=1 if j==0 else -1
		var mix:Dictionary={}; mix[data[j]]=100
		var p:Dictionary={"base":"SHADOWBALL","carrier":"line" if j==0 else "ball","mix":mix,"coalesce":true,"couple":true,"vm":[{"op":"turn","degrees":sign_now*60}],"after_fusion":[{"op":"wait","ticks":2},{"op":"turn","degrees":-sign_now*70},{"op":"velocity","percent":100},{"op":"track","rate":10}],"payload":[{"kind":"damage","share":100}]}
		if not P.configure(w,actor,p):
			print("REJECT ",data," j=",j," moves=",actor.moves," compile=",P.compile(p)," energy=",P.energy_types(w,actor)," knows=",P.knows(w,actor,p)," shapes=",P.shape_known(actor,p.carrier)); check(false,str(data[4])+" actual learned source rejected"); return
	for actor in [c,d]:
		if not P.configure(w,actor,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}):
			check(false,str(data[4])+" native target"); return
	if not Combat.start(w,a.uid,c.uid) or not Combat.start(w,b.uid,d.uid):
		check(false,str(data[4])+" native admission"); return
	var id1:=w.duel_of(a.uid); var id2:=w.duel_of(b.uid)
	Combat.tick(w)
	var s:Dictionary=w.duels[id1]; var t:Dictionary=w.duels[id2]
	if s.phase!="realtime" or t.phase!="realtime" or not RT.arm(w,s,a,c) or not RT.arm(w,t,b,d):
		check(false,str(data[4])+" genuine windup"); return
	var event:Dictionary={}; var copy:Model=null
	for i in range(150):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if event.is_empty():
			var es:=w.events.filter(func(e):return e.kind=="skill_carrier_collision_fused")
			if not es.is_empty(): event=es[0].data; copy=clone(w)
		if results(w).filter(func(e):return e.uid in [a.uid,b.uid] and not e.data.rt.get("branch_partial",false)).size()==2: break
	var label:String=data[4]
	var chemistry:Dictionary=event.get("solution",{}).get("chemistry",{})
	check(not chemistry.is_empty() and chemistry.reactions.any(func(x):return x.product==label) and event.solution.shape==C.FORMS[label],label+" actual two-session reaction and shape")
	if chemistry.is_empty(): return
	check(chemistry.sources.values().all(func(x):return x=={label:1200}),label+" each original source keeps 1200 paid units")
	var parts:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.rt.reason=="contact")
	check(not parts.is_empty() and parts.all(func(e):return e.data.rt.carrier.resume.materials=={label:1200} and e.data.rt.carrier.shape==C.FORMS[label]),label+" actual transformed contact geometry")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,label+" deterministic live and terminal restore")

func clone(w:Model)->Model:
	var other:=Model.new(); other.spatial_motion_enabled=true; other.realtime_combat_enabled=true
	if w.individual.kanto_ready and not other.individual.load_kanto(): return null
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
