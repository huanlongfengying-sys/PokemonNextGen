extends "res://tools/qa_formal_ecology.gd"
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false
	game.ecology_spatial_enabled=true; game.ecology_size_enabled=true; game.ecology_realtime_enabled=true; game.ecology_continuous_ground_enabled=true; game.ecology_continuous_space_enabled=true
	root.add_child(game)
func run()->void:
	start(); await process_frame
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact(),"real Route 1 entrance")
	var w:Model=game.ecology
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear(); w.minute=420
	var a:Dictionary={}; var grass:Dictionary={}; var previous:=Vector2i(-1,-1); var threat:=Vector2i(-1,-1); var direction:=2
	for r in w.resources.values():
		if r.kind!="grass" or w.pos(r.cell).x>=w.SEAM_X-5: continue
		for d in w.DIRS:
			var g:=w.pos(r.cell); var p:=g+d; var t:=g+d*3; var prev:=g+d*4
			if not w.walkable(p) or not w.walkable(t) or not w.walkable(prev): continue
			var id:=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
			if id=="": continue
			a=w.animals[id]; a.size_value=0.5; a.hunger=5; a.thirst=5; a.energy=98; a.iv.SPEED=31; a.ev.SPEED=252; a.nature="JOLLY"
			if not w.Habitat.fits_grass(a) or not Motor.clear(w,a,Vector2(p)*32,Vector2(g)*32):
				w.animals.erase(id); a={}; continue
			grass=r; previous=prev; threat=t
			for k in game.STEPS:
				if game.STEPS[k]==-d: direction=k; break
			break
		if not a.is_empty(): break
	check(not a.is_empty(),"actual passable grass and approach route")
	if a.is_empty(): stop(); quit(1); return
	check(game.load_map(game.FOREST_ID,previous,direction),"isolated main world fixture loads actual forest map")
	var v=game.ecology_view; v.hud_canvas.hide()
	var uid:String=a.uid; var start_point:=Motor.point(a)
	var sprite:Sprite2D=v.plants[grass.id]
	var im:=sprite.texture.get_image()
	var alpha:=0
	for y in range(im.get_height()):
		for x in range(im.get_width()):
			if im.get_pixel(x,y).a<0.01: alpha+=1
	check(im.get_size()==Vector2i(32,64) and alpha==852 and not sprite.region_enabled and sprite.get_parent().z_index==1,"native tall foliage has transparent ground and separate foreground entity")
	await capture("defense_023_before")
	check(game.request_step(direction,false) and game.cell==threat and w.Defense.active(a),"actual player movement triggers threat")
	w.tick(); v.sync_actors(false); game.ecology_clock_enabled=true
	var frames:=0; var moved:=0; var last:=Motor.point(a); var aligned:=true; var mid:=false
	var deadline:=Time.get_ticks_msec()+16000
	while not w.Defense.concealed(w,a) and Time.get_ticks_msec()<deadline:
		await process_frame; frames+=1
		var p:=Motor.point(a)
		if p.distance_to(last)>0.001: moved+=1
		last=p
		if v.actors.has(uid) and v.actors[uid].position.distance_to(p+Vector2(16,32))>0.02: aligned=false
		if not mid and p.distance_to(start_point)>5:
			mid=true; await capture("defense_023_escape")
	game.ecology_clock_enabled=false
	check(mid and moved>3 and aligned,"visible real continuous escape, aligned to authoritative body")
	check(w.Defense.concealed(w,a) and w.Defense.occupant(w,a.defense.refuge)==uid,"real entry and unique refuge occupant")
	if w.Defense.concealed(w,a):
		v.sync_actors(false); await process_frame
		check(v.actors.has(uid) and v.actors[uid].visible and v.actors[uid].z_index==0 and v.plants[a.defense.refuge].get_parent().z_index==1,"actual body remains in world under transparent vegetation")
		await capture("defense_023_hidden")
		check(not w.Defense.detectable(w,game.cell,a),"distant search cannot identify concealed larva")
		var snap:Dictionary=game.snapshot()
		check(game._commit_autosave() and game.save_queue.drain(),"real hidden state saved to isolated journal")
		stop(); start(); await process_frame
		check(norm(game.snapshot())==norm(snap),"real main scene restores hidden animal and refuge")
	stop()
	for suffix in [".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_DEFENSE_QA ",checks," failed=",failures," frames=",frames," moved=",moved); quit(0 if failures.is_empty() else 1)
