extends RefCounted
## Original Showdown spread moves, adapted to finite ground wave travel.
## In consensual sparring an uninvolved body in the wave prevents release.
## This is not yet unrestricted multi-actor combat ownership.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const BASE={"EARTHQUAKE":{"type":"GROUND","radius":96.0},"DISCHARGE":{"type":"ELECTRIC","radius":80.0}}
const SPEED=8.0
const MAX_AGE=16
static func radius(recipe:Dictionary)->float:
	var spec:Dictionary=BASE[recipe.base]
	return float(spec.radius)*(0.75+0.25*float(recipe.mix.get(spec.type,0))/100.0)
static func edge_distance(b:Dictionary,source:Vector2,target:Vector2)->float:
	var volume:=Body.collision_volume(b)
	var offset:Vector2=(source-target).abs()-Vector2(volume.x,volume.y)
	return Vector2(maxf(offset.x,0.0),maxf(offset.y,0.0)).length()
static func safe(w,s:Dictionary,a:Dictionary,recipe:Dictionary)->bool:
	var source:=Motor.point(a); var limit:=radius(recipe)
	for b in w.animals.values():
		if (b.uid==a.uid or (b.uid in s.ids and w.Realtime.Group.opposing(s,a.uid,b.uid))) or not b.alive or b.has("underground") or Motor.point3(w,b).z>16.0: continue
		if edge_distance(b,source,Motor.point(b))<=limit: return false
	return true
static func clear(w,a:Dictionary,b:Dictionary,move:String)->bool:
	var source:=Motor.point(a); var target:=Motor.point(b)
	if not w.Habitat.sight_clear(w,Vector3(source.x,source.y,8),Vector3(target.x,target.y,8)): return false
	if move=="EARTHQUAKE":
		var n:=maxi(1,ceili(source.distance_to(target)/8.0))
		for i in range(n+1):
			var p:=source.lerp(target,float(i)/n)
			if not w.walkable(Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))): return false
	return true
static func sweep(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->Dictionary:
	var p:Dictionary=m.attack.program
	if not safe(w,s,a,p): return {"reason":"blocked","proof":{}}
	var distance:=edge_distance(b,Motor.point(a),Motor.point(b)); var limit:=radius(p)
	var age:int=m.age
	var vertical:bool=not Motor.Jump.active(b) or Motor.point3(w,b).z<=Body.collision_volume(b).z+(0.0 if BASE[p.base].type=="GROUND" else float(age)*SPEED)
	if vertical and distance<=minf(limit,float(age)*SPEED) and not w.Realtime.SpaceSkill.phased(w,b) and clear(w,a,b,p.base):
		return {"reason":"contact","proof":{"age":age,"radius":limit,"distance":snappedf(distance,0.000001),"mix":p.mix.duplicate()}}
	return {"reason":"missed" if age>=MAX_AGE else "","proof":{}}
static func valid_contact(b:Dictionary,move:String,source:Vector2,target:Vector2,p:Variant)->bool:
	if not BASE.has(move) or not p is Dictionary or p.size()!=4 or not p.get("mix") is Dictionary or not Stamina.integer(p.get("age")) or p.age<1 or p.age>MAX_AGE: return false
	var sum:=0
	for t in p.mix:
		if not Stamina.integer(p.mix[t]) or p.mix[t]<5 or p.mix[t]>100 or int(p.mix[t])%5!=0: return false
		sum+=int(p.mix[t])
	if sum!=100 or not (p.get("radius") is int or p.get("radius") is float) or not (p.get("distance") is int or p.get("distance") is float): return false
	var d:=edge_distance(b,source,target); var limit:=radius({"base":move,"mix":p.mix})
	return absf(float(p.radius)-limit)<0.002 and absf(float(p.distance)-d)<0.002 and d<=minf(limit,float(p.age)*SPEED)+0.002
