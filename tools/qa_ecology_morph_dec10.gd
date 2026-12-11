extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
func run()->void:
	var w:=fixture();var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var raw:Dictionary={"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":125,"duration":10}}
	check(P.Morph.compile(raw.morph)==raw.morph and P.Morph.compile({"factor":500,"duration":10}).is_empty(),"bounded body size and duration")
	var p:=P.compile(raw)
	check(not p.is_empty() and P.compile(P.invention_graph(p))==p,"base-free morph graph roundtrip")
	if p.is_empty():quit(1);return
	check(not P.knows(w,a,p),"unqualified species cannot use morph")
	var u=w.individual.unit(a);u.learn_move("MINIMIZE");a.merge(u.state,true)
	check(P.configure(w,a,raw),"qualified Pokemon learns base-free morph")
	var original:=Body.collision_volume(a);var mass:=Size.mass_ratio(a);var q:float=a.size_value
	b.cell=w.xy(point(w)+Vector2i(2,0))
	var s:=start(w,a,b);check(not s.is_empty(),"real spar")
	if s.is_empty():quit(1);return
	for i in range(350):
		w.advance_realtime(Motor.DT)
		if a.has("body_shape"):break
	check(a.has("body_shape"),"actual paid growth")
	if not a.has("body_shape"):quit(1);return
	check(Body.collision_volume(a).is_equal_approx(original*1.25) and is_equal_approx(Size.mass_ratio(a),mass) and a.size_value==q,"real collision scales but mass and heredity conserved")
	var receipt:Dictionary={}
	for e in releases(w):
		if e.uid==a.uid and e.data.move==P.Capability.MORPH:receipt=e.data;break
	check(not receipt.is_empty() and Stamina.valid_cost(receipt,p.base) and receipt.stamina_cost>Stamina.cost(p.base),"shared paid size-duration cost")
	var copy:=clone(w);check(copy!=null,"active enlarged body restored")
	if copy==null:
		var ds:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var aa:Dictionary=ds.animals;var ee:Array=ds.events;var dd:Dictionary=ds.duels
		print("VALIDATORS ",Combat.valid(w,dd,aa,int(ds.minute),int(ds.next_duel))," receipts=",Combat.valid_receipts(w,ee,aa,ds.totals,int(ds.minute))," research=",P.valid_research_receipts(aa,ee)," morph=",RT.Morph.valid_history(aa,ee,int(ds.minute))," energy=",P.Energy.valid_history(w,aa,ee)," wisdom=",P.Wisdom.valid_history(w,aa,ee)," actor=",aa.values().all(func(x):return P.valid_actor(x,int(ds.totals.get("battle_serial",0)))))
	var bad:=w.snapshot();bad.animals[a.uid].body_shape.factor=180
	check(not Model.new().restore(bad),"tampered enlarged body rejected")
	Combat.finish(w,s.id,"interrupted");w.minute=int(a.body_shape.until)
	check(RT.Morph.try_restore(w,a) and Body.collision_volume(a).is_equal_approx(original),"reverts real geometry on expiration")
	check(clone(w)!=null,"reverted history restore")
	print("MORPH_DEC10 ",checks," failures=",failures);quit(0 if failures.is_empty() else 1)
