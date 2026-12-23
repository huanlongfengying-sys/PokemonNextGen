extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const Tactics=preload("res://runtime/ecology/ecology_combat_tactics.gd")
var checks:=0
var failures:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",msg)
func clone(w):
	var n:=W.new()
	n.configure_kanto_test_profile(true)
	n.spatial_motion_enabled=true; n.size_variation_enabled=true; n.realtime_combat_enabled=true; n.continuous_ground_enabled=true; n.continuous_space_enabled=true
	n.caves_enabled=true; n.rodent_family_enabled=true; n.bird_family_enabled=true; n.environment_enabled=true
	return n if n.restore(w.snapshot()) else null
func finish()->void:
	print("TACTICS_QA ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
func capture(game,w,a:Dictionary,b:Dictionary,name:String)->bool:
	if DisplayServer.get_name()=="headless": return false
	game.ecology_view.sync_actors(false)
	game.camera.force_update_scroll()
	await process_frame
	await RenderingServer.frame_post_draw
	if not game.ecology_view.actors.has(a.uid) or not game.ecology_view.actors.has(b.uid): return false
	var na:Node2D=game.ecology_view.actors[a.uid]; var nb:Node2D=game.ecology_view.actors[b.uid]
	var pa:Vector2=w.Motor.point(a); var pb:Vector2=w.Motor.point(b)
	var image:=root.get_texture().get_image()
	var dir:="res://.motion-unification/tactics-dec06-visual"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var rc:=image.save_png(dir+"/"+name+".png")
	var error:float=absf(na.position.distance_to(nb.position)-pa.distance_to(pb))
	print("TACTICAL FRAME ",name," actual gap ",pa.distance_to(pb)," rendered gap ",na.position.distance_to(nb.position)," error ",error," image ",image.get_size()," rc ",rc)
	return rc==OK and error<0.1
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	var w=game.ecology
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal native world")
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-12,game.cell.y+13):
		for x in range(game.cell.x-12,game.cell.x+13):
			var q:=Vector2i(x,y)
			if not w.inside(q) or w.distance(q,game.cell)<3 or w.distance(q,game.cell)>12: continue
			var ok:=true
			for yy in range(-2,3):
				for xx in range(-2,3):
					var z:=q+Vector2i(xx,yy)
					if not w.inside(z) or not w.walkable(z) or not w.SpatialMotion.player_clear(w,z,z) or w.region_id(z)!=w.region_id(q): ok=false; break
				if not ok: break
			if ok: p=q; break
		if p.x>=0: break
	check(p.x>=0,"real open combat terrain")
	if p.x<0: finish(); return
	var visual:bool="visual" in OS.get_cmdline_user_args()
	if visual: check(game.load_map(w.region_id(p),p+Vector2i.DOWN*2,2),"formal camera region loaded")
	var aid:String=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
	var bid:String=w.spawn("PINSIR",p+Vector2i.RIGHT,"MALE",false,[],true)
	check(aid!="" and bid!="","native original learnsets")
	if aid=="" or bid=="": finish(); return
	var a:Dictionary=w.animals[aid]; var b:Dictionary=w.animals[bid]
	for v in [a,b]:
		w.individual.update_level(v,40)
		v.size_value=0.5; v.activity="rest"; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.stress=0.0; v.sleep_pressure=0.0; v.social=30.0
	print("TACTICAL FIXTURE ",a.moves," ",b.moves," ",w.Motor.point(a)," ",w.Motor.point(b)," HP ",a.hp," ",b.hp)
	check(w.hit(a,b,1,false,{"hostile":true}),"native hostile contact")
	check(w.Realtime.Group.start_hostile(w,[aid,bid]),"native hostile group")
	var sid:String=w.duel_of(aid)
	if sid=="": finish(); return
	var s:Dictionary=w.duels[sid]; var m:Dictionary=s.rt.motors[aid]
	var initial_gap:float=w.Motor.point(a).distance_to(w.Motor.point(b))
	if visual: check(await capture(game,w,a,b,"before"),"GPU initial pose matches actual locations")
	var visual_gap:=false
	if "probe" in OS.get_cmdline_user_args():
		var plan:=Tactics.plan(w,s,a,b,m,"attack")
		print("PLANNER PROBE ",plan," context ",Tactics.context(w,s,a,b,m))
		check(not plan.is_empty() and plan.action=="move","isolated planner selects movement")
		if not plan.is_empty():
			check(w.Motor.unpack3(plan.goal).distance_to(w.Motor.point3(w,b))>initial_gap+8.0,"candidate endpoint really increases distance")
			check(Tactics.valid(s,m),"planner state validity")
			var bad:=m.duplicate(true); bad.tactical_plan.until=s.rt.ticks+10000
			check(not Tactics.valid(s,bad),"reject forged unbounded plan")
		game.queue_free(); await process_frame; finish(); return
	var peak_gap:=initial_gap
	var start_a:Vector2=w.Motor.point(a); var start_b:Vector2=w.Motor.point(b)
	var travel_a:=0.0; var travel_b:=0.0; var old_a:=start_a; var old_b:=start_b
	var plan_ticks:=0; var actual_plan_travel:=0.0; var same_goal_ticks:=0; var maximum_commit:=0; var prev_goal:Array=[]; var restored:=false
	var first_attack:=-1; var first_plan:=-1; var before_attack_gap:=initial_gap
	var n:int=1200
	for i in range(n):
		var prior:Dictionary=m.get("tactical_plan",{}).duplicate(true)
		w.advance_realtime(w.Motor.DT)
		var pa:Vector2=w.Motor.point(a); var pb:Vector2=w.Motor.point(b)
		var da:=pa.distance_to(old_a); var db:=pb.distance_to(old_b)
		travel_a+=da; travel_b+=db; old_a=pa; old_b=pb
		var gap:=pa.distance_to(pb); peak_gap=maxf(peak_gap,gap)
		if visual and not visual_gap and gap>initial_gap+12.0 and first_attack<0:
			visual_gap=true
			check(await capture(game,w,a,b,"reposition"),"GPU visible movement equals real separation")
		var plan:Dictionary=m.get("tactical_plan",{})
		if "trace" in OS.get_cmdline_user_args() and i%30==0 and w.duels.has(sid):
			var mb:Dictionary=s.rt.motors[bid]
			var cx:=Tactics.context(w,s,a,b,m.duplicate(true));var cb:=Tactics.context(w,s,b,a,mb.duplicate(true))
			print("WINDOW ",i," a ",cx.ready," range ",cx.range," ideal ",cx.ideal," enemy ",cx.enemy_reach," selected ",w.Realtime.Program.selected(w,s,a)," threat ",not cx.threat.is_empty()," b ",cb.ready," range ",cb.range," ideal ",cb.ideal," speed ",cx.speed,"/",cb.speed," plan ",m.get("tactical_plan",{}))
			print("MELEE T ",i," ",pa," ",pb," gap ",gap," phase ",m.phase," ",mb.phase," bplan ",mb.get("tactical_plan",{})," selected ",w.Realtime.Program.selected(w,s,b)," seen ",w.Realtime.Cognition.visible(w,b,a)," energy ",b.energy," hp ",b.hp," threat ",mb.get("threat",{}))
		if not plan.is_empty():
			if first_plan<0: first_plan=i
			plan_ticks+=1; actual_plan_travel+=da
			if prev_goal==plan.goal: same_goal_ticks+=1
			else: prev_goal=plan.goal.duplicate(); same_goal_ticks=1
			maximum_commit=maxi(maximum_commit,same_goal_ticks)
			if not restored and plan_ticks>=12:
				var copy=clone(w)
				restored=copy!=null and copy.duels[sid].rt.motors[aid].get("tactical_plan",{})==plan
			if "trace" in OS.get_cmdline_user_args() and i%30==0: print("TACTICAL T ",i," ",pa," ",pb," gap ",gap," plan ",plan)
		if first_attack<0:
			before_attack_gap=maxf(before_attack_gap,gap)
			if w.events.any(func(row):return row.kind=="rt_move_released" and row.uid==aid and row.data.get("session")==sid): first_attack=i
		if not w.duels.has(sid): break
	var actions:Array=w.events.filter(func(row):return row.kind=="battle_action" and row.data.get("session")==sid)
	var hits:Array=actions.filter(func(row):return row.data.damage>0)
	print("ACTIONS ",actions)
	print("END ",w.events.filter(func(row):return row.kind=="field_combat_end" and row.data.get("session")==sid))
	print("TACTICS TRACE gap ",initial_gap," -> ",peak_gap," before strike ",before_attack_gap," plan ticks ",plan_ticks," plan movement ",actual_plan_travel," commit ",maximum_commit," first plan ",first_plan," first attack ",first_attack," total travel ",travel_a," ",travel_b," hits ",hits.size()," HP ",a.hp," ",b.hp)
	check(first_plan>=0 and first_attack>first_plan,"autonomous movement plan precedes paid attack")
	check(before_attack_gap>initial_gap+8.0,"ranged actor actually creates separation before attack")
	check(actual_plan_travel>20.0 and maximum_commit>=12,"sustained legal movement, not jitter")
	check(travel_a>20.0 and travel_b>20.0,"both physical actors move")
	check(hits.any(func(row):return row.uid==aid),"ranged actor attacks after reposition")
	check(hits.any(func(row):return row.uid==bid),"melee actor finds actual attack opportunity")
	check(restored,"active tactic snapshot and exact committed goal restored")
	check(clone(w)!=null,"native final snapshot")
	if visual: check(visual_gap,"visible planned displacement before attack")
	game.queue_free(); await process_frame
	finish()
