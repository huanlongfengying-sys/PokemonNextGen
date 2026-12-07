extends RefCounted
const Bridge=preload("res://runtime/ecology/ecology_skill_framework.gd")
## Native effect adapter resources are executed by upstream GameplayEffect
## filters, sub-effect ordering and result aggregation. Callback index is
## exported so upstream shallow Resource.duplicate preserves the binding.
class NativeComponent extends GameplayEffect:
	@export var component_index:int=-1
	func _apply_result(_target:Node,_instigator:Node,context:Dictionary)->GameplayEffectResult:
		if component_index<0:
			return GameplayEffectResult.new(GameplayEffectResult.Status.APPLIED)
		var steps:Array=context.get("native_components",[])
		if component_index>=steps.size() or not steps[component_index] is Callable or not steps[component_index].is_valid():
			return GameplayEffectResult.new(GameplayEffectResult.Status.FAILED,GameplayEffectResult.Reason.INVALID_CONFIGURATION)
		steps[component_index].call()
		Bridge.actions+=1
		# This result acknowledges the authorized transaction callback,
		# not a claim that damage/status actually succeeded. Native proof
		# still records immunity, misses and other no-change results.
		return GameplayEffectResult.new(GameplayEffectResult.Status.APPLIED)
static func execute(metadata:Dictionary,steps:Array[Callable])->bool:
	if steps.is_empty(): return true
	var agent:=Node.new()
	var definition:=GameplayAbilityDefinition.new()
	definition.ability_id=&"ecology_paid_effects"
	var root_effect:=NativeComponent.new()
	for i in range(steps.size()):
		var component:=NativeComponent.new()
		component.component_index=i
		root_effect.sub_effects.append(component)
	var seq:=GAS_BTSequence.new()
	var node:=Bridge.node_for(func(_bb):
		var result:=root_effect.apply(agent,agent,{"native_components":steps})
		return GAS_BTNode.Status.FAILURE if result.has_failure() else GAS_BTNode.Status.SUCCESS)
	node.mutates=true
	seq.children.append(node)
	definition.execution_tree=seq
	var ability:=definition.create_instance(agent)
	if ability==null:
		agent.free()
		return false
	var box:=[false]
	ability.ability_finished.connect(func(result:AbilityResult):box[0]=result.status==AbilityResult.Status.COMPLETED)
	var accepted:=ability.try_activate_result(metadata)
	if accepted.is_accepted(): ability.update(0.0)
	var okay:bool=box[0]
	ability.dispose(); agent.free()
	if okay: Bridge.completed+=1
	return okay

## A RUNNING ability remains alive across deterministic ecology ticks.
## No references to the world or actors are kept between ticks; the
## authoritative serialized field is passed as a transient callback.
class FieldRunner extends RefCounted:
	var agent:Node
	var ability:GameplayAbilityInstance
	var ticks:int=0
	func _init()->void:
		agent=Node.new()
		var definition:=GameplayAbilityDefinition.new()
		definition.ability_id=&"ecology_live_carrier"
		var repeat:=GAS_BTRepeatUntilFailure.new()
		repeat.child=Bridge.node_for(func(bb):
			var fn:Callable=bb.get_var("native_step",Callable())
			return GAS_BTNode.Status.SUCCESS if fn.is_valid() and fn.call() else GAS_BTNode.Status.FAILURE)
		repeat.child.mutates=true
		definition.execution_tree=repeat
		ability=definition.create_instance(agent)
		if ability!=null: ability.try_activate_result({})
	func tick(step:Callable)->bool:
		if ability==null or not ability.is_active: return false
		ability.set_blackboard_var("native_step",step)
		ability.update(0.0)
		# The closure can own the world temporarily, never across frames.
		ability.get_blackboard().erase_var("native_step")
		ticks+=1
		Bridge.field_ticks+=1
		return ability.is_active
	func close()->void:
		if ability!=null:
			ability.dispose(); ability=null
		if is_instance_valid(agent):
			agent.free(); agent=null
	func _notification(what:int)->void:
		if what==NOTIFICATION_PREDELETE:
			if is_instance_valid(ability): ability.dispose()
			if is_instance_valid(agent): agent.free()

static func new_field_runner()->FieldRunner:
	return FieldRunner.new()
