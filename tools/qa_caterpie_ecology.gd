extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model = preload("res://runtime/ecology/caterpie_world.gd")
var failed: Array[String] = []
var checks:=0
func _initialize() -> void: call_deferred("run")
func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok: failed.append(label)
	print("PASS " if ok else "FAIL ",label)
func sum_stock(w,kind:String) -> int:
	var n:=0
	for r in w.resources.values():
		if r.kind==kind: n+=int(r.stock)
	return n
func run() -> void:
	var w:=Model.new(); w.setup()
	check(w.animals.size()==8 and w.resources.size()>60,"one-time population + actual plants and water")
	var initial_leaf:=sum_stock(w,"tree"); var initial_nectar:=sum_stock(w,"flower")
	var initial_ids:=w.animals.keys(); var original_personal:Dictionary={}
	for id in initial_ids: original_personal[id]=w.animals[id].personal_id
	var invalid_move:=0; var invalid_attach:=0; var phantom:=0; var pupa_fed:=0
	for i in range(288*8):
		var before:Dictionary={}; var old_leaf:int=w.totals.leaf_eaten; var old_nectar:int=w.totals.nectar_eaten
		for a in w.animals.values(): before[a.uid]={"cell":a.cell.duplicate(),"species_id":a.species_id,"food":a.leaf_eaten}
		w.tick()
		for a in w.animals.values():
			if before.has(a.uid):
				if w.distance(w.pos(a.cell),w.pos(before[a.uid].cell))>1: invalid_move+=1
				if before[a.uid].species_id=="METAPOD" and int(a.leaf_eaten)!=int(before[a.uid].food): pupa_fed+=1
			if a.attached!="" and (not w.resources.has(a.attached) or a.uid not in w.resources[a.attached].occupants or w.distance(w.pos(a.cell),w.pos(w.resources[a.attached].cell))!=1): invalid_attach+=1
			if a.alive and a.species_id!="BUTTERFREE" and not w.walkable(w.pos(a.cell)): invalid_move+=1
		if int(w.totals.leaf_eaten)<old_leaf or int(w.totals.nectar_eaten)<old_nectar: phantom+=1
	check(w.totals.leaf_eaten>0 and w.totals.nectar_eaten>0 and w.totals.water_drunk>0,"actual three resource types consumed")
	check(sum_stock(w,"tree")==initial_leaf+int(w.totals.leaf_growth)-int(w.totals.leaf_eaten)-int(w.totals.get("nest_leaf_used",0)),"leaf conservation including nursery material")
	check(sum_stock(w,"flower")==initial_nectar+int(w.totals.nectar_growth)-int(w.totals.nectar_eaten),"nectar conservation")
	check(w.totals.pollinations>0,"flower-to-flower pollination")
	check(w.totals.play_sessions>0 and w.totals.play_minutes>=w.totals.play_sessions*20,"natural social play completed through physical contact")
	check(invalid_move==0 and invalid_attach==0 and phantom==0,"every move adjacent, legal attachment and monotonic consumption")
	check(pupa_fed==0,"pupae do not eat leaves")
	var evolved:=0
	for id in initial_ids:
		if w.animals[id].species_id=="BUTTERFREE" and id not in initial_ids.slice(6): evolved+=1
	check(evolved>=5 and w.totals.evolutions>=9,"food-driven larvae complete pupation and emerge")
	var same:=true
	for id in initial_ids:
		if not w.animals.has(id) or w.animals[id].personal_id!=original_personal[id]: same=false
	check(same,"same wild identities through evolution")
	var restored:=Model.new()
	var restore_ok:=restored.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
	check(restore_ok,"snapshot JSON roundtrip")
	if not restore_ok:
		print("RESTORE_FAILED ",JSON.stringify(w.animals))
		quit(1); return
	check(restored.animals.size()==w.animals.size() and restored.minute==w.minute,"no reseeding on restore")
	w.tick(); restored.tick()
	var original_json:=JSON.stringify(w.snapshot(),"",true)
	var resumed_json:=JSON.stringify(restored.snapshot(),"",true)
	if original_json!=resumed_json:
		var x:=JSON.parse_string(original_json) as Dictionary; var y:=JSON.parse_string(resumed_json) as Dictionary
		for k in x:
			if JSON.stringify(x[k],"",true)!=JSON.stringify(y[k],"",true):
				print("DRIFT section=",k)
				if k=="animals":
					for uid in x[k]:
						for field in x[k][uid]:
							if x[k][uid][field]!=y[k][uid][field]: print(uid," ",field," ",x[k][uid][field]," vs ",y[k][uid][field])
	# JSON parses every number as float. Compare normalized serialized values,
	# not engine-specific integer/float spelling (e.g. 1 versus 1.0).
	check(JSON.stringify(JSON.parse_string(original_json),"",true)==JSON.stringify(JSON.parse_string(resumed_json),"",true),"deterministic continuation after restore")
	print("NATURAL_8D ",JSON.stringify(w.totals)," population=",w.animals.size())
	# Controlled natural-rule fixture: two eligible adults occupying adjacent tree cells.
	# No synthetic birth, hatch or resource mutation during the tested actions.
	var b:=Model.new(); b.setup(); var parent_a:Dictionary=b.animals["wild:caterpie:000007"]; var parent_b:Dictionary=b.animals["wild:caterpie:000008"]
	var tree:Dictionary={}
	for r in b.resources.values():
		if r.kind=="tree" and r.occupants.is_empty(): tree=r; break
	var access:=b.available_cells(tree,false); parent_a.cell=b.xy(access[0]); parent_b.cell=b.xy(access[1])
	for a in [parent_a,parent_b]: a.stage_age=2000; a.nectar_eaten=24; a.hunger=10; a.thirst=10; a.hp=Vitals.maximum(a); a.hp_residual=0.0; b.attach(a,str(tree.id))
	b.minute=3000
	check(not b.lay_egg(parent_a,parent_b),"pair without a constructed nursery cannot lay")
	check(not Model.Nests.build(b,parent_a,parent_b) and Model.Nests.build(b,parent_a,parent_b),"two actual nursery material transfers")
	check(not b.lay_egg(parent_a,parent_b),"complete nursery cannot bypass mutual courtship")
	for a in [parent_a,parent_b]: b.detach(a); a.activity="rest"
	check(Model.Courtship.plan(b,parent_a,parent_b),"real accepted pair plans a rendezvous")
	for i in range(24):
		if b.totals.births>0: break
		b.minute+=5
		for a in [parent_a,parent_b]: a.activity="rest"
		b.breed()
	check(b.totals.births==1,"eligible same-tree adult pair lays real egg")
	var egg:Dictionary=b.animals.get("wild:caterpie:000009",{})
	check(not egg.is_empty() and egg.is_egg and egg.parents.size()==2,"egg records exact parents and ownership")
	if not egg.is_empty():
		for i in range(288): b.tick_animal(egg)
	check(not egg.is_empty() and not egg.is_egg and b.totals.hatches==1,"egg hatches into persistent Caterpie UID")
	# Engine scene runs independently; no official save touched.
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); scene.save_enabled=false; scene.simulation_enabled=false; root.add_child(scene)
	await process_frame
	check(scene.render_ready and scene.actors.size()==8 and scene.plants.size()>60,"native scene creates living sprites and plant nodes")
	check(scene.camera.is_current(),"player camera active")
	scene.advance(); check(scene.world.minute==5,"rendered scene uses actual world tick")
	if not OS.has_feature("headless") and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		check(im!=null and not im.is_empty() and im.save_png(ProjectSettings.globalize_path("res://caterpie_ecology_preview.png"))==OK,"actual framebuffer saved")
	print("CATERPIE_QA ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
