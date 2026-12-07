extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
func _initialize()->void:
	var w:=W.new()
	w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.environment_enabled=true
	w.setup(20261204)
	var home:Dictionary={}
	for c in w.caves.values():
		if c.kind=="burrow": home=c; break
	if home.is_empty(): print("FAIL no burrow"); quit(1); return
	w.animals.clear()
	for r in w.resources.values(): r.occupants.clear()
	var p:=C.pos(home.portals[0].surface)
	var uid:=w.spawn("RATTATA",p,"FEMALE",false,[],true)
	if uid=="": print("FAIL no first resident"); quit(1); return
	var a:Dictionary=w.animals[uid]
	if not C.enter(w,a,home.id,0): print("FAIL entry"); quit(1); return
	a.hunger=60; a.thirst=60
	var bid:=w.spawn("RATTATA",p,"MALE",false,[],true)
	if bid=="": print("FAIL no blocker"); quit(1); return
	var b:Dictionary=w.animals[bid]
	var blocked:=not C.leave(w,a,0)
	var yielded:=C.yield_surface_mouth(w,b)
	var moved:=w.pos(b.cell)!=p
	var exited:=C.leave(w,a,0)
	var ok:=blocked and yielded and moved and exited and not a.has("underground")
	print("MOUTH_YIELD ",{"blocked":blocked,"yielded":yielded,"moved":moved,"exited":exited})
	print("PASS physical mouth arbitration" if ok else "FAIL physical mouth arbitration")
	quit(0 if ok else 1)
