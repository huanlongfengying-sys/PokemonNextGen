extends "res://tools/qa_ecology_realtime_tackle.gd"
func fixture()->Model:
	var w:=Model.new(); w.configure_kanto_test_profile(); w.environment_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.setup(); w.minute=420
	return w
func point(w:Model)->Vector2i:
	for y in range(32,42):
		for x in range(134,175):
			var p:=Vector2i(x,y); var legal:=true
			for dy in range(-2,3):
				for dx in range(-2,5):
					if not w.walkable(p+Vector2i(dx,dy)): legal=false
			if legal: return p
	return Vector2i(-1,-1)
func clone(w:Model)->Model:
	var other:=Model.new(); other.configure_kanto_test_profile(); other.environment_enabled=true; other.spatial_motion_enabled=true; other.realtime_combat_enabled=true
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.5,0.5); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var unit=w.individual.unit(a); unit.learn_move("SHADOWBALL",0); a.merge(unit.state,true)
	check(Motor.point(a).x>4096,"actual far east coordinate exceeds previous proof cap")
	var s:=start(w,a,b); check(not s.is_empty(),"far east native duel begins")
	if s.is_empty(): quit(1); return
	var c:Model=null
	for i in range(240):
		w.advance_realtime(Motor.DT)
		if not releases(w).is_empty() and c==null:
			c=clone(w); check(c!=null,"far east live release restore")
		if not hits(w).is_empty(): break
	check(not hits(w).is_empty(),"far east real damage contact")
	check(clone(w)!=null,"far east result receipt restore")
	print("FAR_EAST_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)