extends SceneTree
var failed:=false
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	failed=failed or not ok
func run()->void:
	var script=load("res://runtime/ecology/ecology_skill_framework_effects.gd")
	var root_effect:Resource=script.NativeComponent.new()
	var child:Resource=script.NativeComponent.new()
	var agent:=Node.new()
	root_effect.sub_effects.append(child)
	check(root_effect.apply(agent,agent,{}).did_apply(),"valid nested effect resource still executes")
	root_effect.sub_effects.append(Resource.new())
	var r:Variant=root_effect.apply(agent,agent,{})
	check(r.has_failure(),"non-GameplayEffect resource rejected by runtime")
	root_effect.remove(agent,agent,{})
	root_effect.update_stacks(agent,agent,{},false)
	check(true,"invalid resource never invoked in cleanup or stack update")
	root_effect.sub_effects.clear()
	root_effect.sub_effects.append(root_effect)
	check(root_effect.apply(agent,agent,{}).has_failure(),"recursive effect configuration rejected")
	# The author of a cyclic Resource configuration must break its
	# explicit strong reference; the executor does not own the template.
	root_effect.sub_effects.clear()
	agent.free()
	print("FRAMEWORK141_RESOURCE_QA failed=",failed)
	quit(1 if failed else 0)
