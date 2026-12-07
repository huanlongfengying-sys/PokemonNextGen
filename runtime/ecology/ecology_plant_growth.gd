extends RefCounted
## Nutrient tier copied/adapted from Elliot Fontaine, untitled-farming-sim world/world.gd _compute_growth, MIT c509cab1614eab245e5bc7a4c27034cfa318f7e8.
## Existing soil fertility is the input; no separate nitrogen owner.
static func nutrient_factor(fertility:float,consumption:float)->float:
	if consumption<=0: return 1.0
	var NO3_ratio := fertility / consumption
	var NO3_factor: float
	if NO3_ratio >= 3 or NO3_ratio < 0: # negative is consumption also is
		NO3_factor = 1.0
	elif 1 <= NO3_ratio and NO3_ratio < 3:
		NO3_factor = 0.8
	else:
		NO3_factor = 0.3
	return NO3_factor
