extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Guard=preload("res://runtime/ecology/ecology_skill_guard_field.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); u.learn_move("PROTECT"); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("GUST"); b.merge(u.state,true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"payload":[{"kind":"guard","share":100,"technique":"PROTECT"}]}
	var attack:Dictionary={"base":"GUST","carrier":"line","mix":{"FLYING":100},"delay":20}
	check(P.configure(w,a,recipe),"learned independent guard payload")
	check(P.configure(w,b,attack),"learned incoming projectile")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	var s:=start(w,a,b); check(not s.is_empty(),"actual spar")
	if s.is_empty(): scene.free(); quit(1); return
	var copy:Model=null; var attempted:=false; var grant:Dictionary={}; var incoming:Dictionary={}; var shown:=false; var saved:=false
	var hp:int=a.hp
	for i in range(900):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.has("guard_field"):
			attempted=true; grant=m.guard_field.duplicate(true); copy=clone(w)
			check(copy!=null,"live guard grant restores")
			check(grant.capacity==1200 and grant.radius==36,"physical guard uses only paid allocation")
			if copy!=null:
				var bad:=w.snapshot(); bad.duels[s.id].rt.motors[a.uid].guard_field.remaining+=1
				check(not copy.restore(bad),"forged guard capacity rejected")
		if m.has("guard_field"):
			var node:Node2D=scene.actors[a.uid]; var sprite:Sprite2D=node.get_node("SkillShield")
			shown=shown or sprite.visible and sprite.texture!=null
			if DisplayServer.get_name()!="headless" and shown and not saved:
				await process_frame; await RenderingServer.frame_post_draw
				saved=root.get_texture().get_image().save_png("res://.motion-unification/skill098/guard-live.png")==OK
		var records:=w.events.filter(func(e):return e.kind=="skill_guard_intercepted" and e.uid==a.uid)
		if not records.is_empty(): incoming=records[0].data; break
	check(shown,"native visible shield sprite")
	check(not incoming.is_empty(),"actual incoming projectile intercepted")
	if not incoming.is_empty():
		print("GUARD_RECEIPT ",incoming)
		check(incoming.energy==840 and incoming.before==1200 and incoming.after==360 and a.hp==hp,"actual energy absorbs before HP contact")
		check(Motor.unpack(incoming.center).distance_to(Motor.unpack(incoming.at))>float(RT.Carrier.spec("line").width)+RT.BodySkill.Body.collision_volume(a).x,"intercept outside measured body")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"intercept exact replay")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_guard_intercepted": e.data.at[0]+=50; break
		check(not Model.new().restore(bad),"forged intercepted point refused")
	if DisplayServer.get_name()!="headless": check(saved,"GPU shield snapshot saved")
	scene.free()
	print("SKILL098_GUARD_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
