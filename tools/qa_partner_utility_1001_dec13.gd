extends "res://tools/qa_ecology_skill_capability112.gd"
func run()->void:
	var w:=new_model();w.setup(20261203);w.animals.clear();w.tribes.clear();w.activities.clear();w.space_segments.clear()
	for r in w.resources.values():r.occupants.clear()
	var pos:=point(w)
	var a:Dictionary=w.animals[w.spawn("PIKACHU",pos,"FEMALE",false,[],true)]
	var b:Dictionary=w.animals[w.spawn("PIKACHU",pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	var p:=P.compile({"carrier":"compound","mix":{"ELECTRIC":100},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":35,"mix":{"ELECTRIC":100}},{"carrier":"line","angle":0,"share":65,"mix":{"ELECTRIC":100},"payload":[{"kind":"bind","technique":"CAPABILITY_BIND_CHARGE","share":100}]}]})
	check(not p.is_empty() and P.knows(w,a,p),"legal mixed compound")
	if p.is_empty():quit(1);return
	var hit:=P.Capability.compound_leaf(p,0);var bind:=P.Capability.compound_leaf(p,1)
	var damage:=P.decision_damage(w,a,b,p);var expected:=P.decision_damage(w,a,b,hit)*0.35
	print("UTILITY_SHARE ",JSON.stringify({"damage":damage,"expected":expected,"fraction":P.Operations.damage_fraction(p),"bind_damage":P.decision_damage(w,a,b,bind)}))
	check(is_equal_approx(P.Operations.damage_fraction(p),0.35),"damage share excludes bind")
	check(expected>0 and is_equal_approx(damage,expected) and P.decision_damage(w,a,b,bind)==0,"bind leaf not counted as damage")
	quit(0 if failures.is_empty() else 1)

