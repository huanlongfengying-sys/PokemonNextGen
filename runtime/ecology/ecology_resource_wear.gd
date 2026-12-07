extends RefCounted
## Adapted from David Clutter's health.gd _damage, MIT c9d21850e6fa60a67f6a3ff0dac889bf803d06ad.
## Float health remains in the authoritative environment record; no duplicate HP.
static func damage(e:Dictionary,amount:float,killable:bool=true)->float:
	var current:float=float(e.health)
	if current<=0.0 or not is_finite(amount): return 0.0
	var applied := clampf(amount,0.0,current)
	if applied == current and not killable:
		return 0.0
	current -= applied
	e.health=current
	return applied
