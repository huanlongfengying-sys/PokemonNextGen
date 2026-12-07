extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
var fails:=0
func check(ok:bool,desc:String)->void:
	print("PASS " if ok else "FAIL ",desc)
	if not ok: fails+=1
func world()->Model:
	var w:=Model.new(); w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.realtime_combat_enabled=true
	return w
func _initialize()->void:
	var s:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://.motion-unification/skill069-rejected-save.json"))
	var w:=world()
	var r:Dictionary=s.resources["tree:04"]
	check(r.capacity==202 and r.stock==201 and w.Entities.capacity(r)==203,"actual failed day9 rounding boundary")
	check(w.restore(s),"actual rejected nine-day snapshot restores")
	if fails==0:
		check(w.resources["tree:04"].stock==201 and w.resources["tree:04"].capacity==202,"legacy inventory and capacity preserved")
		var copy:=world()
		check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"legacy replay reopens")
		w.advance_realtime(w.Motor.DT); copy.advance_realtime(copy.Motor.DT)
		check(JSON.stringify(w.snapshot(),"",true)==JSON.stringify(copy.snapshot(),"",true),"exact next step replay")
	var bad:=s.duplicate(true); bad.resources["tree:04"].capacity=201
	check(not world().restore(bad),"forged capacity two below rejected")
	bad=s.duplicate(true); bad.resources["tree:04"].stock=203
	check(not world().restore(bad),"overstock legacy rejected")
	var below:Dictionary=r.duplicate(true); below.environment.size=1.125-0.00000000000001
	check(w.Entities.capacity(below)==w.Entities.capacity(r),"binary precision crossing stable")
	print("CAPACITY069_QA failures=",fails)
	quit(0 if fails==0 else 1)
