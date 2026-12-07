extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.setup()
	check(w.initialized and w.animals.size()==8 and w.animals.values().all(func(a):return a.has("size_value")),"natural new world generates persistent individual size")
	var counts:Array=[0,0,0,0,0,0,0]
	for i in range(10000):
		var a:Dictionary={"uid":"sample:%d"%i,"personal_id":i*17+1}
		a.size_value=Size.initial(a); counts[Size.tier(a)]+=1
	check(counts[0]>50 and counts[6]>50 and counts[3]>5700 and counts[3]<6300,"independent deterministic distribution includes both extremes")
	print("SIZE_DISTRIBUTION ",counts)
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear()
	# Controlled extreme profiles at legal, widely separated positions.
	var actors:Array=[]; var cells:Array=[]
	for y in range(8,36,5):
		for x in range(5,28,5):
			if w.walkable(Vector2i(x,y)): cells.append(Vector2i(x,y))
	for species in ["CATERPIE","METAPOD","BUTTERFREE"]:
		for q in [0.0,0.5,1.0]:
			var uid:=w.spawn(species,cells[actors.size()],"FEMALE")
			if uid=="": check(false,"isolated legal spawn"); quit(1); return
			var a:Dictionary=w.animals[uid]; a.size_value=q; a.activity="rest"; actors.append(a)
		var small:Dictionary=actors[actors.size()-3]; var normal:Dictionary=actors[actors.size()-2]; var big:Dictionary=actors.back()
		check(is_equal_approx(Size.scale(small),0.6) and is_equal_approx(Size.scale(normal),1.0) and is_equal_approx(Size.scale(big),1.6),species+" exact size limits")
		check(Space.volume(big).is_equal_approx(Space.volume(normal)*1.6) and Space.volume(small).is_equal_approx(Space.volume(normal)*0.6),species+" body dimensions scale together")
		var base:=Space.projection_body(normal); var large:=Space.projection_body(big)
		check(is_equal_approx(large.z,base.z*2.56) and is_equal_approx(large.x,base.x*1.6),species+" opacity area scales quadratically")
		var measure:=Size.measurements(big,w.individual.species(big),Profiles.get_profile(big))
		check(is_equal_approx(float(measure.weight),float(w.individual.species(big).weight)/10.0*4.096),species+" mass uses species base and cubic ratio")
	var larva:Dictionary=actors[2]; var before:Dictionary=w.individual.stats(larva)
	var q:float=larva.size_value; var uid:String=larva.uid
	check(w.individual.evolve(larva,"METAPOD",7) and larva.size_value==q and larva.uid==uid and w.individual.evolve(larva,"BUTTERFREE",10) and larva.size_value==q,"evolution retains percentile and UID")
	var egg_id:=w.spawn("CATERPIE",cells.back(),"FEMALE",true,[actors[6].uid,actors[8].uid]); var egg:Dictionary=w.animals[egg_id]
	check(egg.size_value==Size.inherit(egg,[actors[6],actors[8]]) and Size.valid(egg) and Size.measurements(egg,w.individual.species(egg),Profiles.get_profile(egg)).height<0.3,"egg inherits stable parental percentile and uses egg dimensions")
	var small_sum:=0.0; var large_sum:=0.0; var extremes:=0
	for i in range(2000):
		var sample:Dictionary={"uid":"child:%d"%i,"personal_id":i*23+1}
		var small_q:=Size.inherit(sample,[{"size_value":0.02},{"size_value":0.02}]); var large_q:=Size.inherit(sample,[{"size_value":0.98},{"size_value":0.98}])
		small_sum+=small_q; large_sum+=large_q
		if small_q>0.99 or large_q<0.01: extremes+=1
	check(small_sum/2000.0<0.22 and large_sum/2000.0>0.78 and extremes>0,"heredity preserves parental tendency and independent extreme mutations")
	var egg_q:float=egg.size_value
	check(w.individual.hatch(egg) and egg.size_value==egg_q,"hatch preserves individual size")
	var big:Dictionary=actors[8]; var small:Dictionary=actors[6]; var mid:Dictionary=actors[7]
	check(not Space.overlaps(small,Vector3.ZERO,small,Vector3(64,0,0)) and Space.overlaps(big,Vector3.ZERO,big,Vector3(64,0,0)),"large body cannot fit small body spacing")
	check(w.Combat.spacing(big,big,Vector2i(1,0))==4 and w.Combat.spacing(mid,mid,Vector2i(1,0))==3,"large winged sparring needs wider venue")
	var snapshot:=w.snapshot(); var clone:=Model.new(); clone.spatial_motion_enabled=true
	check(clone.restore(JSON.parse_string(JSON.stringify(snapshot))) and clone.size_variation_enabled and clone.animals[uid].size_value==q,"size and mode survive actual world restore")
	var malformed:=snapshot.duplicate(true); malformed.animals[uid].size_value=1.1
	check(not clone.restore(malformed) and clone.animals[uid].size_value==q,"malformed size rejected without mutating open world")
	check(not Model.new().restore(snapshot),"stable mode cannot silently reopen variable body save")
	var old:=Model.new(); old.setup(); var old_copy:=Model.new()
	check(old_copy.restore(old.snapshot()) and old_copy.animals.values().all(func(a):return is_equal_approx(Size.scale(a),1.0)),"legacy world does not reroll body size")
	if DisplayServer.get_name()!="headless":
		# Render the actual shared ecology scene, without text or synthetic art.
		var view=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); view.world=w; view.save_enabled=false; view.simulation_enabled=false
		root.add_child(view); await process_frame
		view.hud_canvas.hide(); view.player.hide(); view.sync_actors(false)
		view.player.position=view.feet(w.pos(mid.cell)); await create_timer(0.25).timeout
		view.animate_actors(0.1); await RenderingServer.frame_post_draw
		var ss:Sprite2D=view.actors[small.uid].get_node("Sprite"); var sb:Sprite2D=view.actors[big.uid].get_node("Sprite")
		check(sb.scale.x>ss.scale.x*2.3,"actual shared renderer displays different real sprite sizes")
		check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://size_015_actual.png"))==OK,"actual GPU size comparison screenshot")
	print("SIZE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
