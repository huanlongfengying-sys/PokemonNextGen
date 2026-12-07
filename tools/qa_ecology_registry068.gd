extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/showdown_generated_recipes.json"))
	check(data.size()==8 and P.FORMS.size()==67 and P.FORMS.has(P.Capability.ID),"source registry has eight added native moves")
	for move in data: test_move(move,data[move])
	print("REGISTRY068_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_move(move:String,src:Dictionary)->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		v.contest.smart=255; v.iv.DEFENSE=31; v.ev.DEFENSE=252; v.iv.SPECIAL_DEFENSE=31; v.ev.SPECIAL_DEFENSE=252; v.sleep_pressure=0
	b.nature="TIMID"
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	var recipe={"base":move,"carrier":src.carrier,"mix":{row.type:100}}
	check(row.function_code==src.native_function and row.base_damage==src.native_power and Stamina.cost(move)==src.cost,move+" exact native data and shared budget")
	check(P.compile(P.graph_for(recipe))==recipe,move+" graph compiles")
	check(not P.configure(w,a,recipe),move+" unlearned move denied")
	var unit=w.individual.unit(a); unit.learn_move(move); a.merge(unit.state,true)
	check(P.configure(w,a,recipe),move+" learned native technique")
	var s:=start(w,a,b)
	check(not s.is_empty(),move+" accepted real spar")
	if s.is_empty(): return
	var copy:Model=null; var saved:=false
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and releases(w).any(func(e):return e.uid==a.uid and e.data.move==move):
			saved=true; copy=clone(w)
		if not w.duels.has(s.id): break
	var actual:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==move and e.data.damage>0)
	check(not actual.is_empty(),move+" physical contact and actual HP loss")
	if not actual.is_empty():
		var d:Dictionary=actual[0].data
		check(Stamina.valid_cost(d,move) and d.rt.has("body" if src.carrier=="part_contact" else "carrier"),move+" paid real contact")
		check(d.rt.has("secondary") if not RT.Secondary.rule(move).is_empty() else d.rt.has("status_effect"),move+" imported secondary executed")
	check(copy!=null and clone(w)!=null and norm(copy.snapshot())==norm(w.snapshot()),move+" exact replay")