extends SceneTree
const World=preload("res://runtime/ecology/caterpie_world.gd")
const Rodents=preload("res://runtime/ecology/ecology_rodents.gd")
var checks:=0
var failed:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
func verify(w,here:Vector2i,radius:int,label:String)->void:
	var candidates:Dictionary={}
	for b in Rodents.scent_candidates(w,here,radius):candidates[b.uid]=true
	var expected:Dictionary={}
	for uid in w.animals:
		for mark in w.animals[uid].get("rodent_scent",[]).slice(-3):
			if w.distance(here,w.pos(mark.cell))<=radius:expected[uid]=true;break
	var covered:=true
	for uid in expected:
		if not candidates.has(uid):covered=false
	check(covered,label)
func _initialize()->void:
	var w:=World.new()
	w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true
	w.setup(20261204);w.minute=1440
	var rodent:Dictionary={}
	for a in w.animals.values():
		if a.species_id=="RATTATA":rodent=a;break
	if rodent.is_empty():quit(1);return
	Rodents.mark_scent(w,rodent)
	var here:Vector2i=w.pos(rodent.cell)
	verify(w,here,0,"current mark at zero radius")
	verify(w,here+Vector2i(17,0),17,"mark across bin boundary")
	w.minute+=15
	var next:=here+Vector2i(1,0)
	if w.inside(next):rodent.cell=w.xy(next)
	Rodents.mark_scent(w,rodent)
	verify(w,here,0,"incremental mark update")
	verify(w,w.pos(rodent.cell),0,"new mark position")
	var restored:=World.new()
	restored.caves_enabled=true;restored.rodent_family_enabled=true;restored.bird_family_enabled=true
	check(restored.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"snapshot restore")
	verify(restored,w.pos(rodent.cell),2,"restored index rebuild")
	print("SCENT_INDEX_QA ",checks," failed=",failed)
	quit(1 if failed else 0)
