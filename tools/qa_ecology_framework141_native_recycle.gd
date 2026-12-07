extends "res://tools/qa_ecology_framework134_world.gd"
func actual_field()->Array:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for p in actors:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); p.merge(u.state,true)
	var recipe_row:=recipe()
	if not P.configure(w,a,recipe_row) or not P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}): return []
	var s:=start(w,a,b)
	if s.is_empty(): return []
	var id:=await_field(w,a,s)
	if id=="" or not w.field_runners.has(id): return []
	return [w,id,s.id]
func refs(w:Model,id:String)->Array:
	var r:Variant=w.field_runners[id]
	return [weakref(r),weakref(r.ability),weakref(r.agent)]
func cleared(rows:Array)->bool:
	return rows.all(func(r):return r.get_ref()==null)
func run()->void:
	var data:=actual_field()
	check(not data.is_empty(),"actual native paid world carrier with live GAS runner")
	if data.is_empty(): quit(1); return
	var w:Model=data[0]; var id:String=data[1]; var sid:String=data[2]
	data.clear()
	var old:=refs(w,id)
	var snapshot:=w.snapshot()
	var bad:=w.snapshot(); bad.world_fields[id].field.center[0]+=100
	check(not w.restore(bad) and not cleared(old),"rejected restore does not destroy live runner")
	check(w.restore(snapshot) and w.field_runners.is_empty() and cleared(old),"successful restore disposes actual old instance, agent, runner")
	w.advance_realtime(Motor.DT)
	check(w.world_fields.has(id) and w.field_runners.has(id),"paid descriptor recreates a new live GAS runner")
	if not w.field_runners.has(id): quit(1); return
	old=refs(w,id)
	Combat.finish(w,sid,"interrupted")
	drain(w)
	check(w.world_fields.is_empty() and w.field_runners.is_empty() and cleared(old),"normal expiry releases actual agent, instance and runner")
	data=actual_field()
	check(not data.is_empty(),"second actual carrier created")
	if data.is_empty(): quit(1); return
	w=data[0]; id=data[1]; data.clear()
	old=refs(w,id)
	var world_ref:WeakRef=weakref(w)
	w=null
	check(world_ref.get_ref()==null and cleared(old),"dropping active world frees every retained GAS object")
	print("FRAMEWORK141_NATIVE_RECYCLE ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
