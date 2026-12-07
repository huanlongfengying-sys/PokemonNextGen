extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
var failed:=0
func check(ok:bool,label:String)->void:
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failed+=1
func _initialize()->void:
	var w:=W.new()
	w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.setup(20261204)
	check(w.initialized,"candidate installs native species and underground geometry")
	if not w.initialized: quit(1); return
	var c:Dictionary=w.caves[C.MOUNTAIN_ID]
	check(c.portals.size()==2,"two distinct mountain entrances")
	check(not C.fits(c,Vector2i.ZERO,32),"rock wall rejects player")
	if c.portals.size()==2:
		check(not C.path(c,C.pos(c.portals[0].inside),C.pos(c.portals[1].inside),32).is_empty(),"player traverses actual connected floor")
	var home:Dictionary={}
	for v in w.caves.values():
		if v.kind=="burrow": home=v; break
	check(not home.is_empty(),"persistent burrow")
	if not home.is_empty():
		for kind in ["rest","storage","nursery"]:
			check(home.tiles.values().any(func(t):return t.room==kind),"real "+kind+" room")
		check(not C.fits(home,C.pos(home.portals[0].inside),80),"oversized animal rejected")
		var a:Dictionary={}
		for v in w.animals.values():
			if v.species_id=="RATTATA" and C.required_width(v)<=float(home.portals[0].width): a=v; break
		if not a.is_empty():
			check(not C.enter(w,a,home.id,0),"remote entrance rejected")
			a.cell=home.portals[0].surface.duplicate()
			check(C.enter(w,a,home.id,0),"actual mouth permits entry")
			check(not w.visible_body(a),"no duplicate surface body")
			check(not C.leave(w,a,1),"cannot exit at another mouth remotely")
			var local:=C.pos(a.underground.cell)
			var target:=local+Vector2i.RIGHT
			if C.fits(home,target,C.required_width(a)):
				C.request_move(w,a,target)
				check(C.pos(a.underground.cell)==target,"underground movement commits actual adjacent floor")
	var restored:=W.new()
	restored.caves_enabled=true; restored.rodent_family_enabled=true; restored.bird_family_enabled=true
	var s:Variant=JSON.parse_string(JSON.stringify(w.snapshot()))
	check(restored.restore(s),"JSON restore preserves geometry and native identities")
	if restored.initialized:
		check(JSON.parse_string(JSON.stringify(restored.caves))==JSON.parse_string(JSON.stringify(w.caves)),"cave topology roundtrip")
		check(restored.animals.size()==w.animals.size(),"no duplicate founder respawn")
		s.caves[C.MOUNTAIN_ID].portals[0].inside=[0,0]
		check(not restored.restore(s),"forged portal in solid wall rejected")
	quit(1 if failed else 0)
