extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const F=preload("res://runtime/ecology/ecology_skill_framework.gd")
const TYPES=["damage","bind","status","guard"]
const TECH={"bind":"STRINGSHOT","status":"POISONPOWDER","guard":"PROTECT"}
func run()->void:
	# Exercise upstream ability instances on every nonempty subset of the
	# six effect components, without writing a separate test per recipe.
	var okay:=true; var count:=0
	for mask in range(1,64):
		var expected:Array=[]; var actual:Array=[]; var steps:Array[Callable]=[]
		for i in range(6):
			if mask&(1<<i):
				expected.append(i)
				steps.append(func():actual.append(i))
		var n:=F.actions; var done:=F.completed
		okay=okay and F.execute_effects({"case":mask},steps) and actual==expected and F.actions-n==expected.size() and F.completed-done==1
		count+=1
	check(okay and count==63,"63 generated component subsets execute once in original upstream ability lifecycle")
	for mask in range(1,16):
		combat_case(mask)
	print("FRAMEWORK130_QA ",checks," failed=",failures," actual_dispatches=",F.dispatched," effect_instances=",F.completed," actions=",F.actions)
	quit(0 if failures.is_empty() else 1)
func combat_case(mask:int)->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var u=w.individual.unit(a)
	# Install known technique fixture through the native learn interface;
	# all four slots are real catalog moves, no synthetic ability or stats.
	u.learn_move("SHADOWBALL"); u.learn_move("POISONPOWDER"); u.learn_move("PROTECT",1); a.merge(u.state,true)
	var ub=w.individual.unit(b); ub.learn_move("SHADOWBALL"); b.merge(ub.state,true)
	var active:Array=[]
	for i in range(4):
		if mask&(1<<i): active.append(TYPES[i])
	var rows:Array=[]
	for i in range(active.size()):
		var kind:String=active[i]
		var share: int=(floori(20.0*(i+1)/active.size())-floori(20.0*i/active.size()))*5
		var row:Dictionary={"kind":kind,"share":share}
		if kind!="damage": row.technique=TECH[kind]
		rows.append(row)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":50,"POISON":50},"payload":rows}
	if not P.knows(w,a,recipe): print("BAD_KNOWS ",a.moves," ",P.compile(recipe))
	check(P.configure(w,a,recipe),"mask %d: canonical known recipe"%mask)
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"mask %d: real opposing recipe"%mask)
	var s:=start(w,a,b); check(not s.is_empty(),"mask %d: real spar"%mask)
	if s.is_empty(): return
	var before:=F.actions; var dispatch:=F.dispatched; var done:=F.completed
	var result:Dictionary={}
	for i in range(1100):
		w.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_budget"))
		if not found.is_empty(): result=found[0].data; break
	check(not result.is_empty(),"mask %d: actual physical contact"%mask)
	if result.is_empty(): return
	var valid:bool=result.rt.payload_budget.rows.size()==rows.size() and Stamina.valid_cost(result,recipe.base)
	for kind in active:
		if kind=="damage": valid=valid and result.rt.payload_budget.has("potential")
		else: valid=valid and result.rt.has("payload_"+kind)
	check(valid and F.actions-before==rows.size() and F.dispatched-dispatch==1 and F.completed-done==1,"mask %d: every component executed by upstream instance and paid once"%mask)
	check(clone(w)!=null,"mask %d: native receipt restore"%mask)
