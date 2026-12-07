extends SceneTree
const Flow=preload("res://runtime/ecology/ecology_skill_control.gd")
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Expr=preload("res://runtime/ecology/ecology_skill_expression.gd")
var count:=0
var failed:=0
func check(ok:bool,label:String)->void:
	count+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize()->void:
	var g:Dictionary={"op":"lte","left":{"metric":"target_distance"},"right":{"op":"add","left":{"metric":"material_heat"},"right":{"op":"mul","left":{"metric":"self_hp"},"right":{"const":0.5}}}}
	var extra:Dictionary=Flow.Operations.LIVE_METRICS.duplicate()
	extra["material_heat"]=100
	var c:=Flow.condition(g,0,extra)
	check(not c.is_empty(),"mixed live/material condition compiles")
	check(Flow.matches(c,{"target_distance":30,"material_heat":20,"self_hp":40}),"mixed arithmetic true")
	check(not Flow.matches(c,{"target_distance":45,"material_heat":20,"self_hp":40}),"mixed arithmetic false")
	check(Flow.live_keys(c).has("self_hp"),"live observation dependency")
	check(Flow.reactive(c),"reactive expression")
	check(VM.material_predicate(c),"material dependency")
	var lowered:=VM.lower_guard(c,{"material_heat":20})
	check(not VM.material_predicate(lowered),"material substituted")
	check(Flow.matches(lowered,{"target_distance":30,"self_hp":40}),"mixed guard retains live input")
	check(not Flow.matches(lowered,{"target_distance":30,"self_hp":10}),"live input changes decision")
	check(not Flow.matches({"op":"not","item":lowered},{"target_distance":30}),"missing observation cannot authorize negation")
	var div:=Expr.compile({"op":"div","left":{"const":1},"right":{"const":0}},extra)
	check(Expr.evaluate(div,{})==null,"division by zero rejected")
	check(Expr.compile({"metric":"invented"},extra).is_empty(),"unknown metric rejected")
	check(Expr.compile({"const":1000001},extra).is_empty(),"unbounded literal rejected")
	var mult:=Expr.compile({"op":"mul","left":{"const":1000000},"right":{"const":2}},extra)
	check(Expr.evaluate(mult,{})==null,"unbounded arithmetic rejected")
	var legacy:=Flow.condition({"op":"gte","metric":"age","value":3})
	check(Flow.matches(legacy,{"age":4}),"legacy condition retained")
	print("TYPED EXPRESSION: ",count-failed,"/",count," passed")
	quit(1 if failed else 0)
