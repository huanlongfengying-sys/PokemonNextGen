extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Release=preload("res://runtime/ecology_release.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func fixture()->Model:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.setup(); w.animals.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.space_segments.clear(); return w
func run()->void:
	var w:=fixture(); var center:=Vector2i(12,35)
	for y in range(30,42):
		for x in range(6,27):
			var p:=Vector2i(x,y)
			if w.walkable(p) and w.walkable(p+Vector2i.RIGHT) and w.resource_at(p)=="" and w.resource_at(p+Vector2i.RIGHT)=="": center=p; break
		if center!=Vector2i(12,35): break
	var ground:=w.spawn("METAPOD",center,"FEMALE",false,[],true); var support:Dictionary=w.animals[ground]; support.size_value=0.0
	var air:=w.spawn("BUTTERFREE",center+Vector2i.RIGHT*3,"FEMALE",false,[],true); var a:Dictionary=w.animals[air]; a.size_value=1.0; a.cell=w.xy(center); a.space_airborne=true; a.flight_level=3
	var before:=Space.location(w,a,center,3,true)
	check(Space.collision_count(w,a,before,true)==0,"legal high-altitude body above actual ground neighbour")
	w.die(a)
	check(not a.alive and a.corpse_height==before.z and Space.location(w,a,center,0,false)==before and Space.collision_count(w,a,before,true)==0,"death preserves actual physical height, never teleports through ground body")
	var copy:=Model.new(); copy.spatial_motion_enabled=true
	var saved:=w.snapshot(); check(copy.restore(JSON.parse_string(JSON.stringify(saved))),"airborne corpse saves at actual height")
	var bad:=saved.duplicate(true); bad.animals[air].corpse_height=99999
	check(not copy.restore(bad) and norm(copy.snapshot())==norm(saved),"forged corpse height rejected")
	var legal:=true; var max_delta:=0.0
	for i in range(8):
		var from:=Space.location(w,a,w.pos(a.cell),0,false); w.minute+=5; w.space_segments.clear(); Space.settle_corpse(w,a)
		var to:=Space.location(w,a,w.pos(a.cell),0,false)
		max_delta=maxf(max_delta,from.z-to.z)
		if Space.collision_count(w,a,to,true)>0 or to.z>from.z: legal=false
	check(legal and max_delta<=Space.HEIGHT_PX and int(w.totals.get("corpse_fall_steps",0))>0,"gravity uses bounded real swept steps without overlap")
	check(w.pos(support.cell)==center and not support.is_egg,"ground neighbour never moved to accommodate corpse")
	w=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.setup()
	var pupa:Dictionary={}
	for actor in w.animals.values():
		if actor.species_id=="METAPOD": pupa=actor; break
	var tree:String=pupa.attached; var slot:=w.branch_slot(pupa); var p:=Space.location(w,pupa,w.pos(pupa.cell),0,false)
	w.die(pupa)
	check(pupa.attached==tree and w.branch_slot(pupa)==slot and pupa.uid in w.resources[tree].occupants and Space.location(w,pupa,w.pos(pupa.cell),0,false)==p,"dead pupa remains on its actual support")
	copy=Model.new(); copy.spatial_motion_enabled=true
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"attached dead body and branch load survive save")
	w.minute=int(pupa.corpse_until)-5; w.tick()
	check(not w.visible_body(pupa) and pupa.attached=="" and pupa.uid not in w.resources[tree].occupants,"real corpse decay releases its branch and keeps UID")
	w=fixture(); w.size_variation_enabled=false
	var uid:=w.spawn("CATERPIE",Vector2i(8,35),"MALE",false,[],true); var actor:Dictionary=w.animals[uid]
	var state:=w.snapshot(); check(not Release.promote_size(w,w.pos(actor.cell)) and norm(w.snapshot())==norm(state),"size migration rejects occupied player location without touching state")
	check(Release.promote_size(w) and w.size_variation_enabled and not actor.has("size_value"),"legal legacy migration preserves nominal bodies")
	print("SIZE_CORPSE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
