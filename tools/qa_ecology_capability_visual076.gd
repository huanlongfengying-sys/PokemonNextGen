extends "res://tools/qa_ecology_realtime_tackle.gd"
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
func run()->void:
	var w:=fixture(); var p:=point(w)
	var uid:=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
	var bid:=w.spawn("PIKACHU",p+Vector2i.RIGHT,"MALE",false,[],true)
	if uid=="" or bid=="": quit(1); return
	var a:Dictionary=w.animals[uid]; var b:Dictionary=w.animals[bid]
	for v in [a,b]:
		v.size_value=0.5; v.activity="rest"; v.hunger=5.0; v.thirst=5.0; v.energy=98.0; v.entertainment=45.0; v.social=25.0; v.stress=0.0; v.nature="JOLLY"; v.contest.smart=255
	a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=p+Vector2i.DOWN
	root.add_child(scene); await process_frame
	check(scene.actors.has(uid) and scene.actors[uid].get_node("Sprite").texture!=null,"native new species rendered")
	var s:=start(w,a,b); check(not s.is_empty(),"actual new species combat in live scene")
	var seen:=false; var saved:=false
	if not s.is_empty():
		for i in range(1400):
			w.advance_realtime(Motor.DT); scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
			for id in [uid,bid]:
				var node:Node2D=scene.actors.get(id)
				if node==null: continue
				var net=node.get_node_or_null("SkillNet")
				if net!=null and net.visible:
					seen=true
					await process_frame; await RenderingServer.frame_post_draw
					saved=root.get_texture().get_image().save_png("res://.motion-unification/cap076-pikachu.png")==OK
					break
			if seen: break
	check(seen,"native skill uses live inherited visual")
	check(saved,"GPU frame saved")
	scene.free(); await process_frame
	print("CAP076_VISUAL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
