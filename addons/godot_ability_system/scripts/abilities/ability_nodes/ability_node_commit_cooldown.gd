extends AbilityNodeBase
class_name AbilityNodeCommitCooldown 

@export var cooldown_feature_name: String = "CooldownFeature"

func _tick(instance: GAS_BTInstance, _delta: float) -> int:
	var ability: GameplayAbilityInstance = _get_var(instance, "ability_instance") as GameplayAbilityInstance
	if not is_instance_valid(ability):
		push_error("AbilityNodeCommitCooldown: ability is not valid!")
		return Status.FAILURE
	var success: bool = ability.try_commit(_get_context(instance), false, true, "CostFeature", cooldown_feature_name)
	return Status.SUCCESS if success and ability.is_active else Status.FAILURE
