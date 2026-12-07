extends "res://tools/qa_formal_ecology.gd"
const Dynamics=preload("res://runtime/ecology/ecology_body_dynamics.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
const Audit=preload("res://tools/qa_ecology_render_occlusion.gd")
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.ecology_spatial_enabled=true; game.ecology_size_enabled=true
	game.input_enabled=false; game.ecology_clock_enabled=false; root.add_child(game)
func make_pair(w:Model)->Array:
	var large:Dictionary={"uid":"probe_l","species_id":"CATERPIE","is_egg":false,"size_value":1.0,"attached":""}
	var small:Dictionary={"uid":"probe_s","species_id":"CATERPIE","is_egg":false,"size_value":0.0,"attached":""}
	for dy in range(-5,6):
		for dx in range(-5,6):
			var p:Vector2i=game.cell+Vector2i(dx,dy); var q:=p+Vector2i.RIGHT
			if not Space.landing_clear(w,large,p) or not Space.landing_clear(w,small,q) or not Space.landing_clear(w,small,q+Vector2i.RIGHT): continue
			if Space.overlaps(large,Vector3(p.x*32,p.y*32,0),small,Vector3(q.x*32,q.y*32,0)): continue
			var ids:Array=[]
			for item in [[p,1.0],[q,0.0]]:
				var uid:=w.spawn("CATERPIE",item[0],"FEMALE")
				if uid=="": break
				var a:Dictionary=w.animals[uid]; a.size_value=item[1]; a.hunger=5; a.thirst=5; a.energy=98; a.activity="rest"; a.entertainment=40; a.social=25; a.stress=0; a.nature="JOLLY"; ids.append(uid)
			if ids.size()!=2:
				for uid in ids: w.animals.erase(uid)
				continue
			var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
			a.iv.SPEED=31; b.iv.SPEED=0
			a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
			return ids
	return []
func run()->void:
	check(Dynamics.segment_fraction(0,1)==0 and Dynamics.segment_fraction(1,1)==1 and Dynamics.segment_fraction(0.1,1)<0.1 and Dynamics.segment_fraction(0.9,1)>0.9,"shared trajectory accelerates, brakes and lands exactly")
	check(Dynamics.segment_fraction(0.29,0.65,0.30)==0 and Dynamics.segment_fraction(0.65,0.65,0.30)==1,"windup preserves common movement clock")
	start(); await process_frame
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact(),"actual road enters physical size candidate")
	var w:Model=game.ecology; var v=game.ecology_view
	if v==null: stop(); quit(1); return
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.activities.clear(); w.duels.clear(); w.tribes.clear(); w.minute=420; w.space_segments.clear()
	var ids:=make_pair(w); check(ids.size()==2,"legal extreme pair near actual player")
	if ids.size()!=2: stop(); quit(1); return
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	var unit=w.individual.unit(a); unit.learn_move("TACKLE",0); a.merge(unit.state,true)
	v.sync_actors(false); v.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	check(Combat.start(w,a.uid,b.uid),"real mutual invitation")
	var id:=w.duel_of(a.uid)
	for i in range(12):
		w.minute+=5; w.space_segments.clear(); Combat.tick(w); v.sync_actors(false)
		if not w.duels.has(id) or w.duels[id].phase=="fight": break
	if not w.duels.has(id) or w.duels[id].phase!="fight": check(false,"actual assembly"); stop(); quit(1); return
	var s:Dictionary=w.duels[id]; check(s.first==a.uid,"actual assembly and first attacker")
	var victim:Node2D=v.actors[b.uid]; var origin:=victim.position; var hp:int=b.hp
	w.minute+=5; w.space_segments.clear()
	check(Combat.turn(w,s,a,b,"TACKLE") and b.hp<hp and s.phase=="reposition","real combat commits HP and physical displacement")
	if not w.space_segments.has(b.uid): stop(); quit(1); return
	var seg:Dictionary=w.space_segments[b.uid]; var end:=Vector2(seg.to.x+16,seg.to.y+32)
	v.sync_actors(true)
	check(victim.position.is_equal_approx(origin) and victim.has_meta("pending_hit"),"impact windup starts at authoritative pre-hit position")
	await create_timer(0.12).timeout
	check(victim.position.distance_to(origin)<0.5,"victim is not displaced before visual contact")
	await capture("size_018_impact_prepare")
	var audit:=Audit.new(); var legal:=true; var monotonic:=true; var last:=0.0; var moved:=false
	for i in range(8):
		await create_timer(0.065).timeout
		var distance:=victim.position.distance_to(origin)
		if distance+0.01<last or distance>origin.distance_to(end)+0.01: monotonic=false
		if distance>1 and distance<origin.distance_to(end)-1: moved=true
		last=distance
		var result:=audit.audit([v.actors[a.uid].get_node("Sprite"),victim.get_node("Sprite")])
		if result.violations>0: legal=false
		if i in [2,4,7]: await capture("size_018_impact_%d"%i)
	check(moved and monotonic and victim.position.is_equal_approx(end),"real framewise recoil stays on legal segment and finishes exactly")
	check(legal,"extreme battle sampled silhouettes never cover more than half")
	var snap:Dictionary=game.snapshot(); check(game._commit_autosave() and game.save_queue.drain(),"mid-reposition unified save")
	stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(snap),"saved displacement and fight restore without replay")
	stop()
	for suffix in [".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	var gallery=load("res://runtime/ecology/ecology_gallery.tscn").instantiate(); root.add_child(gallery); await process_frame
	gallery.size_picker.select(4); gallery.choose(2,"groom",2)
	check(gallery.preview_ids.size()==2 and gallery.lab.world.size_variation_enabled and not gallery.lab.save_enabled,"gallery supports actual mixed-size isolated specimens")
	if gallery.preview_ids.size()==2:
		var actors:Array=[]
		for uid in gallery.preview_ids: actors.append(gallery.lab.actors[uid].get_node("Sprite"))
		check(actors[1].scale.x>actors[0].scale.x*2.3,"gallery uses shared extreme body size renderer")
		gallery.controls.hide(); await create_timer(0.15).timeout; await capture("size_018_gallery_mixed")
	gallery.free()
	print("FORMAL_SIZE_MOTION_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
