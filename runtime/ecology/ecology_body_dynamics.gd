extends RefCounted
## Dimensionless body dynamics. No new position/HP owner and no choice of
## the future global pixels-per-second calibration. The caller supplies
## the movement budget of its existing clock.
const Size=preload("res://runtime/ecology/ecology_size.gd")
const SPEED_REFERENCE:=548.0
static func speed_fraction(speed:float)->float:
	return clampf(speed/SPEED_REFERENCE,0.0,1.0)
static func segment_fraction(elapsed:float,duration:float,hold:float=0.0)->float:
	# All simultaneous reservations share the same time parameter, including
	# any attack wind-up. Independent easing per actor would invalidate the
	# relative swept collision proof. Physical speed is not calibrated here.
	var t:=clampf((elapsed-hold)/maxf(0.001,duration-hold),0.0,1.0)
	return t*t*(3.0-2.0*t)
static func sample_segment(from:Vector3,to:Vector3,elapsed:float,duration:float,hold:float=0.0)->Vector3:
	return from.lerp(to,segment_fraction(elapsed,duration,hold))
static func advance(a:Dictionary,velocity:Vector2,desired:Vector2,dt:float,profile:Dictionary={}) -> Vector2:
	# Acceleration in units of the caller's speed budget per time unit.
	# Force scales with cross section, while mass follows the body profile.
	var inertia:=maxf(0.01,Size.inertia(a,profile))
	var braking:=desired.length_squared()<velocity.length_squared() or velocity.dot(desired)<0.0
	var rate:float=float(profile.get("braking_rate",1.4) if braking else profile.get("acceleration_rate",0.9))/inertia
	return velocity.move_toward(desired,rate*maxf(0.0,dt))
static func displacement(a:Dictionary,impulse:float,profile:Dictionary={}) -> float:
	# Fixed-step deceleration of a received impulse over one normalized
	# collision interval. Return distance in cells, not world px/s.
	var velocity:=Size.impulse_response(a,maxf(0.0,impulse),profile)
	var distance:=0.0; var dt:=1.0/16.0
	for i in range(16):
		var next:=move_toward(velocity,0.0,2.0*dt)
		distance+=(velocity+next)*0.5*dt; velocity=next
	return distance
static func valid_velocity(value:Variant)->bool:
	if not value is Array or value.size()!=2: return false
	for n in value:
		if not (n is int or n is float) or not is_finite(float(n)): return false
	return Vector2(float(value[0]),float(value[1])).length()<=1.001
static func unpack(value:Array)->Vector2:
	return Vector2(float(value[0]),float(value[1]))
static func pack(value:Vector2)->Array:
	return [snappedf(value.x,0.000001),snappedf(value.y,0.000001)]
