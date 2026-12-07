extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var ab:=pair(w); var a:Dictionary=ab[0]
	var rng:=RandomNumberGenerator.new(); rng.seed=42421
	var kinds:Dictionary={"fusion":{},"field":{},"compound_field":{}}
	var before:=norm(w.snapshot())
	for kind in kinds:
		for i in range(24):
			var p:=P.GrammarResearch.advanced_variant(rng,w,a,P,kind)
			if p.is_empty(): continue
			kinds[kind][P.recipe_key(p)]=true
			if not P.knows(w,a,p) or not P.same_recipe(P.compile(p),p): failures.append("invalid generated candidate")
	check(kinds.fusion.size()>=4,"known capabilities generate distinct fusion hypotheses")
	check(kinds.field.size()>=4,"known capabilities generate distinct seeking fusion fields")
	check(kinds.compound_field.size()>=4,"known capabilities generate distinct compound world handoffs")
	check(norm(w.snapshot())==before,"generation neither grants mastery nor spends resources")
	print("SCOPE234_ADVANCED_GRAMMAR ",checks," distinct=",[kinds.fusion.size(),kinds.field.size(),kinds.compound_field.size()]," failed=",failures)
	quit(0 if failures.is_empty() else 1)
