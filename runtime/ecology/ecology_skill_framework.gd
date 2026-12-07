extends RefCounted
## Integration boundary for the complete MIT GAS addon. Tree scheduling,
## node lifecycle, selector and sequence semantics are upstream runtime.
## Ecology retains all authoritative release, collision and receipt state.
class CallbackAction extends GAS_BTAction:
	var action:Callable
	var mutates:bool=false
	func _tick(instance:GAS_BTInstance,_dt:float)->int:
		return int(action.call(instance.blackboard))
	func get_reevaluation_safety()->int:
		return ReevaluationSafety.SIDE_EFFECTS if mutates else ReevaluationSafety.SAFE
static var picks:int=0
static var dispatched:int=0
static var completed:int=0
static var actions:int=0
static var field_ticks:int=0
static var field_starts:int=0
static func node_for(fn:Callable)->GAS_BTAction:
	var n:=CallbackAction.new()
	n.action=fn
	return n
static func build(node:Dictionary,path:Array,guard:Callable,eligible:Callable)->GAS_BTNode:
	var gate:=node_for(func(_bb):return GAS_BTNode.Status.SUCCESS if guard.call(node.get("when","always")) else GAS_BTNode.Status.FAILURE)
	var body:GAS_BTNode
	if node.has("recipe"):
		body=node_for(func(bb):
			if not eligible.call(node.recipe): return GAS_BTNode.Status.FAILURE
			bb.set_var("choice",{"path":path.duplicate(),"recipe":node.recipe})
			# The actual paid motor owns the running cast. This selection
			# transaction must stop on its first eligible action.
			return GAS_BTNode.Status.RUNNING)
	else:
		var branch:GAS_BTComposite=GAS_BTSequence.new() if node.mode=="sequence" else GAS_BTSelector.new()
		for i in range(node.steps.size()):
			var next:=path.duplicate(); next.append(i)
			branch.children.append(build(node.steps[i],next,guard,eligible))
		body=branch
	var seq:=GAS_BTSequence.new()
	seq.children=[gate,body]
	return seq
static func choose(node:Dictionary,path:Array,guard:Callable,eligible:Callable)->Dictionary:
	if node.is_empty(): return {}
	var agent:=Node.new()
	var tree:=GAS_BTInstance.new(agent,build(node,path,guard,eligible))
	var status:=tree.tick(0.0)
	var result:Dictionary=tree.blackboard.get_var("choice",{}) if status==GAS_BTNode.Status.RUNNING else {}
	tree.dispose(); agent.free()
	picks+=1
	return result
## Immutable compiled selectors with transient live guards. Reuse the
## actual upstream behavior tree instance; no shortcut to chosen recipes.
static func build_reused(node:Dictionary,path:Array)->GAS_BTNode:
	var gate:=node_for(func(bb):return GAS_BTNode.Status.SUCCESS if bb.get_var("native_guard").call(node.get("when","always")) else GAS_BTNode.Status.FAILURE)
	var body:GAS_BTNode
	if node.has("recipe"):
		body=node_for(func(bb):
			if not bb.get_var("native_eligible").call(node.recipe):return GAS_BTNode.Status.FAILURE
			bb.set_var("choice",{"path":path.duplicate(),"recipe":node.recipe.duplicate(true)})
			return GAS_BTNode.Status.RUNNING)
	else:
		var branch:GAS_BTComposite=GAS_BTSequence.new() if node.mode=="sequence" else GAS_BTSelector.new()
		for i in range(node.steps.size()):
			var next:=path.duplicate();next.append(i)
			branch.children.append(build_reused(node.steps[i],next))
		body=branch
	var seq:=GAS_BTSequence.new();seq.children=[gate,body]
	return seq
class ChainRunner extends RefCounted:
	var source:Dictionary
	var path:Array
	var agent:Node
	var tree:GAS_BTInstance
	var busy:=false
	func _init(node:Dictionary,at:Array,root:GAS_BTNode)->void:
		source=node;path=at
		agent=Node.new();tree=GAS_BTInstance.new(agent,root)
	func select(guard:Callable,eligible:Callable)->Dictionary:
		busy=true
		tree.blackboard.set_var("native_guard",guard);tree.blackboard.set_var("native_eligible",eligible)
		var status:=tree.tick(0.0)
		var result:Dictionary=tree.blackboard.get_var("choice",{}) if status==GAS_BTNode.Status.RUNNING else {}
		tree.reset_tree();tree.clear_node_status();tree.blackboard.clear();tree.execution_history.clear()
		busy=false
		return result
	func _notification(what:int)->void:
		if what==NOTIFICATION_PREDELETE:
			if tree!=null:tree.dispose()
			if is_instance_valid(agent):agent.free()
static func choose_cached(w,uid:String,node:Dictionary,path:Array,guard:Callable,eligible:Callable)->Dictionary:
	if node.is_empty():return {}
	if not w.get_meta("exact_framework_tree_cache",true):return choose(node,path,guard,eligible)
	var cache:Dictionary=w.get_meta("framework_chain_cache",{})
	var runner:Variant=cache.get(uid)
	if runner==null or runner.source!=node or runner.path!=path:
		if cache.size()>=512 and not cache.has(uid):cache.clear()
		var source:=node.duplicate(true);var at:=path.duplicate()
		runner=ChainRunner.new(source,at,build_reused(source,at));cache[uid]=runner;w.set_meta("framework_chain_cache",cache)
	if runner.busy:return choose(node,path,guard,eligible)
	picks+=1
	return runner.select(guard,eligible)
## Full upstream ability lifecycle runs the ordered effect resources.
## The supplied callbacks are adapters, not independent game ledgers.
## No upstream Cost/Vital component is attached to ecology creatures.
# Load the actual addon bridge once during formal scene initialization,
# after autoloads exist. Holding the Script prevents lazy re-compilation
# at the first paid carrier. No simulated action or receipt is executed.
static var effects_script:Script
static func warm_effects()->int:
	var started:=Time.get_ticks_usec()
	if effects_script==null:effects_script=load("res://runtime/ecology/ecology_skill_framework_effects.gd")
	return Time.get_ticks_usec()-started
static func execute_effects(metadata:Dictionary,steps:Array[Callable])->bool:
	# SceneTree --script preloads game scripts before autoload names are
	# registered. Resolve the full AbilityInstance implementation only
	# after startup, just as the upstream regression runner loads cases.
	warm_effects()
	return effects_script.execute(metadata,steps)
## Run one synchronous, immutable native-contact event. Each invocation
## owns its local dispatcher, avoiding cross-world subscribers. Upstream
## dispatcher owns nested delivery limits; no parallel HP or SP state.
static func contact(metadata:Dictionary,apply_native:Callable)->Dictionary:
	var dispatcher:=GameplayEventDispatcher.new()
	var box:=[{}]
	dispatcher.event_delivered.connect(func(event:GameplayEvent):
		if event.get_event_id()==&"ecology_paid_contact":
			dispatched+=1
			box[0]=apply_native.call()
	)
	var accepted:=dispatcher.dispatch(GameplayEvent.new(&"ecology_paid_contact",null,null,GameplayEvent.Scope.GLOBAL,metadata))
	return box[0] if accepted else {"amount":0,"effect":"immune"}

static func step_field(w,key:String,step:Callable)->bool:
	var runner:Variant=w.field_runners.get(key)
	if runner==null:
		var started:=Time.get_ticks_usec() if w.perf_collect else 0
		warm_effects()
		if w.perf_collect:w.perf_add("combat_framework_load",started);started=Time.get_ticks_usec()
		runner=effects_script.new_field_runner()
		if w.perf_collect:w.perf_add("combat_framework_create",started)
		w.field_runners[key]=runner
		field_starts+=1
	var active:bool=runner.tick(step)
	if not active:
		runner.close(); w.field_runners.erase(key)
	return active
static func reset_fields(w)->void:
	for runner in w.field_runners.values(): runner.close()
	w.field_runners.clear()
